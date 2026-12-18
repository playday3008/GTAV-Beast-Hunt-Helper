//! Console window the log goes to.

const std = @import("std");

const win32 = @import("win32.zig");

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
