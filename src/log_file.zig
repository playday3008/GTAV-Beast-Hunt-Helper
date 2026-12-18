//! `BeastHuntHelper.log` next to the ASI, and the `Io` std writes its log, debug prints and panic messages to it through.

const std = @import("std");

const win32 = @import("win32.zig");

const Io = std.Io;

/// Creates `BeastHuntHelper.log` in the directory of this module, truncating the log of the previous game start.
/// If that fails, everything std writes to the log is dropped and the mod keeps working.
pub fn open(
    /// This module's handle, as `DllMain` receives it.
    instance: win32.HINSTANCE,
) void {
    // `DllMain` receives the module handle as an HINSTANCE, the same handle as an HMODULE; std declares them as distinct types.
    const module: win32.HMODULE = @ptrCast(instance);
    openPath(logPath(module) orelse return);
}

/// Closes the log; everything std writes to it afterwards is dropped.
pub fn close() void {
    if (stderr_writer.file.handle == win32.INVALID_HANDLE_VALUE) return;
    win32.CloseHandle(stderr_writer.file.handle);
    stderr_writer.file.handle = win32.INVALID_HANDLE_VALUE;
}

/// The `Io` std uses for `std.log`, `std.debug.print` and panic messages, installed through `std_options_debug_io` in `root.zig`.
/// Its stderr is the log; every other operation fails like `std.Io.failing`.
pub const io: Io = .{ .userdata = null, .vtable = &vtable };

/// `std.Io.failing` with the operations stderr printing needs.
const vtable: Io.VTable = vtable: {
    var v = Io.failing.vtable.*;
    v.swapCancelProtection = swapCancelProtection;
    v.fileClose = fileClose;
    v.lockStderr = lockStderr;
    v.tryLockStderr = tryLockStderr;
    v.unlockStderr = unlockStderr;
    v.operate = operate;
    break :vtable v;
};

// The log file.

/// Holds the path of this module, then of the log.
/// Static, not on the stack: `DllMain` runs on the loader's thread with little stack left, and a path can be up to `PATH_MAX_WIDE` characters long.
/// It fits any module path, but without long path support `CreateFileW` cannot open a path longer than `MAX_PATH`, and logging is then off.
var path_buffer: [win32.PATH_MAX_WIDE:0]win32.WCHAR = undefined;

/// Path of the log in the directory of `module`, built in `path_buffer`; null if the module path or the log path does not fit.
fn logPath(module: win32.HMODULE) ?[:0]const win32.WCHAR {
    const module_len = win32.kernel32.GetModuleFileNameW(module, &path_buffer, path_buffer.len);
    // A path that fills the whole buffer was cut short.
    if (module_len == 0 or module_len >= path_buffer.len) return null;
    return replaceFileName(&path_buffer, module_len);
}

/// Name of the log, created in the directory of this module.
const file_name = std.unicode.utf8ToUtf16LeStringLiteral("BeastHuntHelper.log");

/// Replaces the file name of the module path `buffer[0..module_len]` with `file_name`, in place.
/// A module path without a directory gives `file_name` alone.
/// Returns null if the log path and its terminator do not fit in `buffer`.
fn replaceFileName(buffer: []win32.WCHAR, module_len: usize) ?[:0]const win32.WCHAR {
    const dir_len = if (std.mem.lastIndexOfScalar(win32.WCHAR, buffer[0..module_len], '\\')) |separator| separator + 1 else 0;
    const len = dir_len + file_name.len;
    if (len >= buffer.len) return null;
    @memcpy(buffer[dir_len..len], file_name);
    buffer[len] = 0;
    return buffer[0..len :0];
}

test "the log path replaces the file name of the module path" {
    const testing = std.testing;
    const L = std.unicode.utf8ToUtf16LeStringLiteral;
    var buffer: [64]win32.WCHAR = undefined;

    const module = L("C:\\Games\\GTA V\\BeastHuntHelper.asi");
    @memcpy(buffer[0..module.len], module);
    try testing.expectEqualSlices(win32.WCHAR, L("C:\\Games\\GTA V\\BeastHuntHelper.log"), replaceFileName(&buffer, module.len).?);

    const bare = L("BeastHuntHelper.asi");
    @memcpy(buffer[0..bare.len], bare);
    try testing.expectEqualSlices(win32.WCHAR, file_name, replaceFileName(&buffer, bare.len).?);
}

test "the log path may be as long as the buffer holds, terminator included" {
    const testing = std.testing;
    const buffer = try testing.allocator.alloc(win32.WCHAR, win32.PATH_MAX_WIDE);
    defer testing.allocator.free(buffer);

    // A directory whose log path, terminator included, fills the buffer exactly.
    const dir_len = buffer.len - file_name.len - 1;
    @memset(buffer[0 .. dir_len - 1], 'a');
    buffer[dir_len - 1] = '\\';
    const asi = std.unicode.utf8ToUtf16LeStringLiteral("x.asi");
    @memcpy(buffer[dir_len..][0..asi.len], asi);
    const path = replaceFileName(buffer, dir_len + asi.len).?;
    try testing.expectEqual(buffer.len - 1, path.len);
    try testing.expectEqualSlices(win32.WCHAR, file_name, path[dir_len..]);

    // One more character in the directory and it no longer fits.
    buffer[dir_len - 1] = 'a';
    buffer[dir_len] = '\\';
    @memcpy(buffer[dir_len + 1 ..][0..asi.len], asi);
    try testing.expectEqual(null, replaceFileName(buffer, dir_len + 1 + asi.len));
}

/// The log: `open` and `close` set its handle, `INVALID_HANDLE_VALUE` while it is closed, so writes fail and are dropped.
/// Every `Io.LockedStderr` of `io` writes through it.
var stderr_writer: Io.File.Writer = .initStreaming(.{ .handle = win32.INVALID_HANDLE_VALUE, .flags = .{ .nonblocking = false } }, io, &.{});

/// Creates or truncates the log at `path`, readable by other processes while the game runs; the log stays closed if that fails.
fn openPath(path: [:0]const win32.WCHAR) void {
    stderr_writer.file.handle = win32.kernel32.CreateFileW(
        path,
        win32.kernel32.GENERIC_WRITE,
        .{ .READ = true },
        null,
        win32.kernel32.CREATE_ALWAYS,
        .{ .NORMAL = true },
        null,
    );
}

/// Builds `.zig-cache\tmp\<sub_path>\<name>`, the path of `name` in `tmp` relative to the working directory, as `testing.tmpDir` creates it.
fn tmpPath(buffer: []win32.WCHAR, tmp: std.testing.TmpDir, name: []const u8) ![:0]const win32.WCHAR {
    var utf8: [256]u8 = undefined;
    const path = try std.fmt.bufPrint(&utf8, ".zig-cache\\tmp\\{s}\\{s}", .{ tmp.sub_path, name });
    const len = try std.unicode.utf8ToUtf16Le(buffer, path);
    if (len >= buffer.len) return error.NoSpaceLeft;
    buffer[len] = 0;
    return buffer[0..len :0];
}

test "the log replaces the previous one and stays readable while open" {
    const testing = std.testing;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "BeastHuntHelper.log", .data = "previous game start\n" });

    var path_utf16: [256]win32.WCHAR = undefined;
    openPath(try tmpPath(&path_utf16, tmp, "BeastHuntHelper.log"));
    defer close();
    {
        var buffer: [8]u8 = undefined;
        const locked = try io.lockStderr(&buffer, null);
        defer io.unlockStderr();
        try locked.file_writer.interface.writeAll("this game start\n");
    }

    var read_buffer: [64]u8 = undefined;
    try testing.expectEqualStrings("this game start\n", try tmp.dir.readFile(testing.io, "BeastHuntHelper.log", &read_buffer));
}

test "a log that cannot be created drops what std writes" {
    const testing = std.testing;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    var path_utf16: [256]win32.WCHAR = undefined;
    openPath(try tmpPath(&path_utf16, tmp, "missing\\BeastHuntHelper.log"));
    defer close();
    try testing.expectEqual(win32.INVALID_HANDLE_VALUE, stderr_writer.file.handle);
    var buffer: [8]u8 = undefined;
    const locked = try io.lockStderr(&buffer, null);
    defer io.unlockStderr();
    // Fits the buffer, so only the flush in `unlockStderr` writes it, and drops it when that fails.
    try locked.file_writer.interface.writeAll("dropped");
}

// The `Io` implementation, in vtable order.

/// Nothing in `io` can be canceled, so cancelation is always blocked.
fn swapCancelProtection(_: ?*anyopaque, _: Io.CancelProtection) Io.CancelProtection {
    return .blocked;
}

/// Closes files std opened through its own `Io` and closes through this one.
/// std's panic trace code in Debug opens module images with its default `Io` but closes them through `std.Options.debug_io`, and `std.Io.failing` would panic again there.
fn fileClose(_: ?*anyopaque, files: []const Io.File) void {
    for (files) |file| win32.CloseHandle(file.handle);
}

test "io closes files" {
    const testing = std.testing;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const file = try tmp.dir.createFile(testing.io, "closed.txt", .{});
    file.close(io);
}

/// Held while a thread uses `stderr_writer`.
var stderr_lock: win32.SRWLOCK = .{};
/// Thread holding `stderr_lock`, or 0 while it is free; Windows never gives a thread id 0.
var stderr_lock_owner: win32.DWORD = 0;
/// How many locks `stderr_lock_owner` holds, nested ones included.
var stderr_lock_count: usize = 0;

/// Locks stderr, recursively per thread like std's default debug `Io`, so a panic raised while printing can still print.
fn lockStderr(_: ?*anyopaque, _: ?Io.Terminal.Mode) Io.Cancelable!Io.LockedStderr {
    const thread_id = win32.GetCurrentThreadId();
    if (@atomicLoad(win32.DWORD, &stderr_lock_owner, .unordered) != thread_id) {
        win32.kernel32.AcquireSRWLockExclusive(&stderr_lock);
        @atomicStore(win32.DWORD, &stderr_lock_owner, thread_id, .unordered);
    }
    stderr_lock_count += 1;
    return lockedStderr();
}

/// The log, without colours: a file never wants escape codes, whatever mode std asks for.
fn lockedStderr() Io.LockedStderr {
    return .{ .file_writer = &stderr_writer, .terminal_mode = .no_color };
}

/// `lockStderr` that returns null instead of waiting for another thread.
fn tryLockStderr(_: ?*anyopaque, _: ?Io.Terminal.Mode) Io.Cancelable!?Io.LockedStderr {
    const thread_id = win32.GetCurrentThreadId();
    if (@atomicLoad(win32.DWORD, &stderr_lock_owner, .unordered) != thread_id) {
        if (win32.kernel32.TryAcquireSRWLockExclusive(&stderr_lock) == .FALSE) return null;
        @atomicStore(win32.DWORD, &stderr_lock_owner, thread_id, .unordered);
    }
    stderr_lock_count += 1;
    return lockedStderr();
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

/// Writes the log with `WriteFile`; every other operation fails like `std.Io.failing`.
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
