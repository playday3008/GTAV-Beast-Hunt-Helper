//! Console window the log goes to, and the stderr-only `Io` std prints to it through.

const std = @import("std");

const win32 = @import("win32.zig");

const Io = std.Io;

/// Thread running `alloc`, joined by `close`.
var thread: ?std.Thread = null;

/// Starts `alloc` on its own thread; the log goes nowhere visible if the thread cannot start.
pub fn open() void {
    thread = std.Thread.spawn(.{}, alloc, .{}) catch null;
}

/// Detaches from the console and waits for `alloc` to finish.
pub fn close() void {
    if (thread) |t| {
        _ = win32.kernel32.FreeConsole();
        t.join();
    }
}

/// The `Io` std uses for `std.log` and `std.debug.print`, installed through `std_options_debug_io` in `root.zig`.
/// Only stderr works; every other operation fails like `std.Io.failing`.
pub const io: Io = .{ .userdata = null, .vtable = &vtable };

/// Tries to attach to an existing console, or allocates a new one.
/// Runs in separate thread to avoid blocking the main thread.
fn alloc() void {
    // Try to attach to an existing console.
    while (win32.kernel32.AttachConsole(win32.GetCurrentProcessId()) == .FALSE) {
        // If handle is invalid, there is no console to attach to.
        if (win32.GetLastError() != win32.Win32Error.INVALID_HANDLE) {
            break;
        }

        // Attach failed because there is no console, so allocate a new one.
        _ = win32.kernel32.AllocConsole();
    }

    // Increase the console buffer size to allow more scrollback.
    const output = win32.kernel32.GetStdHandle(win32.kernel32.STD_OUTPUT_HANDLE) orelse return;
    if (output == win32.INVALID_HANDLE_VALUE) return;
    _ = win32.kernel32.SetConsoleScreenBufferSize(
        output,
        win32.COORD{ .X = 80, .Y = 2560 },
    );
}

/// `std.Io.failing` with the operations stderr printing needs.
const vtable: Io.VTable = vtable: {
    var v = Io.failing.vtable.*;
    v.swapCancelProtection = swapCancelProtection;
    v.lockStderr = lockStderr;
    v.tryLockStderr = tryLockStderr;
    v.unlockStderr = unlockStderr;
    v.operate = operate;
    break :vtable v;
};

/// Nothing in `io` can be canceled, so cancelation is always blocked.
fn swapCancelProtection(_: ?*anyopaque, _: Io.CancelProtection) Io.CancelProtection {
    return .blocked;
}

/// Held while a thread uses `stderr_writer`.
var stderr_lock: win32.SRWLOCK = .{};
/// Thread holding `stderr_lock`, or 0 while it is free; Windows never gives a thread id 0.
var stderr_lock_owner: win32.DWORD = 0;
/// How many locks `stderr_lock_owner` holds, nested ones included.
var stderr_lock_count: usize = 0;

/// Locks stderr, recursively per thread like std's default debug `Io`, so a panic raised while printing can still print.
fn lockStderr(_: ?*anyopaque, terminal_mode: ?Io.Terminal.Mode) Io.Cancelable!Io.LockedStderr {
    const thread_id = win32.GetCurrentThreadId();
    if (@atomicLoad(win32.DWORD, &stderr_lock_owner, .unordered) != thread_id) {
        win32.kernel32.AcquireSRWLockExclusive(&stderr_lock);
        @atomicStore(win32.DWORD, &stderr_lock_owner, thread_id, .unordered);
    }
    stderr_lock_count += 1;
    return lockedStderr(terminal_mode);
}

/// Writer of every `Io.LockedStderr`; `lockedStderr` sets its handle, which cannot be read at compile time.
var stderr_writer: Io.File.Writer = .initStreaming(.{ .handle = undefined, .flags = .{ .nonblocking = false } }, io, &.{});

/// Points `stderr_writer` at the current stderr, which `alloc` replaces after the DLL loads.
fn lockedStderr(
    /// Used instead of the detected mode if not null.
    terminal_mode: ?Io.Terminal.Mode,
) Io.LockedStderr {
    stderr_writer.file = .stderr();
    return .{
        .file_writer = &stderr_writer,
        .terminal_mode = terminal_mode orelse detectTerminalMode(stderr_writer.file.handle),
    };
}

/// `.escape_codes` if `handle` is a console that accepts virtual terminal sequences, else `.no_color`.
fn detectTerminalMode(handle: win32.HANDLE) Io.Terminal.Mode {
    var mode: win32.DWORD = undefined;
    if (win32.kernel32.GetConsoleMode(handle, &mode) == .FALSE) return .no_color;
    if (mode & win32.kernel32.ENABLE_VIRTUAL_TERMINAL_PROCESSING != 0) return .escape_codes;
    if (win32.kernel32.SetConsoleMode(handle, mode | win32.kernel32.ENABLE_VIRTUAL_TERMINAL_PROCESSING) == .FALSE) return .no_color;
    return .escape_codes;
}

/// `lockStderr` that returns null instead of waiting for another thread.
fn tryLockStderr(_: ?*anyopaque, terminal_mode: ?Io.Terminal.Mode) Io.Cancelable!?Io.LockedStderr {
    const thread_id = win32.GetCurrentThreadId();
    if (@atomicLoad(win32.DWORD, &stderr_lock_owner, .unordered) != thread_id) {
        if (win32.kernel32.TryAcquireSRWLockExclusive(&stderr_lock) == .FALSE) return null;
        @atomicStore(win32.DWORD, &stderr_lock_owner, thread_id, .unordered);
    }
    stderr_lock_count += 1;
    return lockedStderr(terminal_mode);
}

/// Flushes `stderr_writer` and undoes one lock.
/// A failed write is dropped, so the next lock starts clean.
fn unlockStderr(_: ?*anyopaque) void {
    if (stderr_writer.err == null) stderr_writer.interface.flush() catch {};
    stderr_writer.err = null;
    // The buffer belongs to the caller of `lockStderr`, so bytes a failed flush left in it are dropped with it.
    stderr_writer.interface.end = 0;
    stderr_writer.interface.buffer = &.{};

    stderr_lock_count -= 1;
    if (stderr_lock_count == 0) {
        @atomicStore(win32.DWORD, &stderr_lock_owner, 0, .unordered);
        win32.kernel32.ReleaseSRWLockExclusive(&stderr_lock);
    }
}

test "the stderr lock is recursive on one thread and exclusive across threads" {
    const testing = std.testing;
    const other_thread = struct {
        /// Whether another thread can lock stderr through `io` right now.
        fn canLock() !bool {
            var locked = false;
            (try std.Thread.spawn(.{}, tryLock, .{&locked})).join();
            return locked;
        }

        // `Io.tryLockStderr` passes the vtable function an argument it does not take, so this calls the vtable directly.
        fn tryLock(locked: *bool) void {
            locked.* = (io.vtable.tryLockStderr(io.userdata, .no_color) catch null) != null;
            if (locked.*) io.unlockStderr();
        }
    };

    const outer = try io.lockStderr(&.{}, .no_color);
    const inner = try io.lockStderr(&.{}, .no_color);
    try testing.expectEqual(outer.file_writer, inner.file_writer);
    io.unlockStderr();
    try testing.expect(!try other_thread.canLock());
    io.unlockStderr();
    try testing.expect(try other_thread.canLock());
}

/// Writes stderr with `WriteFile`; every other operation fails like `std.Io.failing`.
fn operate(userdata: ?*anyopaque, operation: Io.Operation) Io.Cancelable!Io.Operation.Result {
    return switch (operation) {
        .file_write_streaming => |write| .{ .file_write_streaming = writeStreaming(write) },
        else => Io.failingOperate(userdata, operation),
    };
}

/// Writes the first non-empty slice of the stream `header ++ data[0 .. data.len - 1] ++ data[data.len - 1] ** splat` and returns how many bytes it wrote.
/// Writing less than the whole stream is allowed: the `Io.File.Writer` calling this writes the rest.
fn writeStreaming(write: Io.Operation.FileWriteStreaming) Io.Operation.FileWriteStreaming.Error!usize {
    const bytes = bytes: {
        if (write.header.len != 0) break :bytes write.header;
        for (write.data[0 .. write.data.len - 1]) |slice| {
            if (slice.len != 0) break :bytes slice;
        }
        if (write.splat == 0) return 0;
        break :bytes write.data[write.data.len - 1];
    };
    if (bytes.len == 0) return 0;

    var written: win32.DWORD = undefined;
    if (win32.kernel32.WriteFile(
        write.file.handle,
        bytes.ptr,
        std.math.lossyCast(win32.DWORD, bytes.len),
        &written,
        null,
    ) == .FALSE) return error.InputOutput;
    return written;
}

test "a writer over io writes the header, the data and every splat in order" {
    const testing = std.testing;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const file = try tmp.dir.createFile(testing.io, "stderr.txt", .{});
    var buffer: [4]u8 = undefined;
    var writer: Io.File.Writer = .initStreaming(file, io, &buffer);
    // Fits the buffer, so the next write drains it as the header.
    try writer.interface.writeAll("ab");
    var data = [_][]const u8{ "cd", "", "efg", "xy" };
    try writer.interface.writeSplatAll(&data, 3);
    try writer.interface.flush();
    file.close(testing.io);

    var read_buffer: [32]u8 = undefined;
    try testing.expectEqualStrings("abcdefgxyxyxy", try tmp.dir.readFile(testing.io, "stderr.txt", &read_buffer));
}

test "io writes no pattern bytes when splat is 0" {
    const testing = std.testing;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const file = try tmp.dir.createFile(testing.io, "stderr.txt", .{});
    try testing.expectEqual(0, try file.writeStreaming(io, "", &.{ "", "pattern" }, 0));
    try testing.expectEqual(3, try file.writeStreaming(io, "", &.{ "", "abc", "pattern" }, 0));
    file.close(testing.io);

    var read_buffer: [32]u8 = undefined;
    try testing.expectEqualStrings("abc", try tmp.dir.readFile(testing.io, "stderr.txt", &read_buffer));
}
