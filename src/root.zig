const std = @import("std");
const windows = std.os.windows;

const ScriptHookZig = @import("ScriptHookZig");
const Hook = ScriptHookZig.Hook;

const script = @import("script.zig");

pub const std_options: std.Options = .{
    .log_level = std.log.Level.debug,
};

/// Resolved on process attach before the script is registered, so detach can always unregister it; null if the script was never registered.
var scriptUnregister: ?Hook.scriptUnregister.Fn = null;

pub fn DllMain(
    hinstDLL: windows.HINSTANCE,
    fdwReason: windows.DWORD,
    _: windows.LPVOID,
) windows.BOOL {
    const reason: enum(windows.DWORD) {
        PROCESS_ATTACH = 1,
        PROCESS_DETACH = 0,
        THREAD_ATTACH = 2,
        THREAD_DETACH = 3,
        _,
    } = @enumFromInt(fdwReason);

    switch (reason) {
        .PROCESS_ATTACH => {
            const scriptRegister = Hook.scriptRegister.resolve() catch |err| {
                std.debug.print("Failed to register script due to error: {t}\n", .{err});
                return .FALSE;
            };
            // Resolved before registering: a script that cannot be unregistered would outlive the ASI.
            const unregister = Hook.scriptUnregister.resolve() catch |err| {
                std.debug.print("Failed to unregister script due to error: {t}\n", .{err});
                return .FALSE;
            };
            // Opened only after both resolves: if attach fails, detach would join a console thread that cannot start under the loader lock.
            console.thread = std.Thread.spawn(.{}, console.alloc, .{}) catch null;
            scriptRegister(hinstDLL, script.scriptMain);
            scriptUnregister = unregister;
        },
        .PROCESS_DETACH => {
            if (scriptUnregister) |unregister| unregister(hinstDLL);
            console.free();
        },
        else => {},
    }

    return .TRUE;
}

pub extern "user32" fn MessageBoxA(
    hWnd: ?windows.HWND,
    lpText: ?windows.LPCSTR,
    lpCaption: ?windows.LPCSTR,
    uType: packed struct(windows.UINT) {
        /// Bits 0-3: Button type
        button_type: enum(u4) {
            /// MB_OK
            ok = 0x0,
            /// MB_OKCANCEL
            ok_cancel = 0x1,
            /// MB_ABORTRETRYIGNORE
            abort_retry_ignore = 0x2,
            /// MB_YESNOCANCEL
            yes_no_cancel = 0x3,
            /// MB_YESNO
            yes_no = 0x4,
            /// MB_RETRYCANCEL
            retry_cancel = 0x5,
            /// MB_CANCELTRYCONTINUE
            cancel_try_continue = 0x6,
            _,
        } = .ok,

        /// Bits 4-7: Icon type
        icon_type: enum(u4) {
            none = 0x0,
            /// MB_ICONSTOP / MB_ICONERROR / MB_ICONHAND (0x10)
            stop = 0x1,
            /// MB_ICONQUESTION (0x20)
            question = 0x2,
            /// MB_ICONEXCLAMATION / MB_ICONWARNING (0x30)
            exclamation = 0x3,
            /// MB_ICONINFORMATION / MB_ICONASTERISK (0x40)
            information = 0x4,
            _,
        } = .none,

        /// Bits 8-11: Default button
        default_button: enum(u4) {
            /// MB_DEFBUTTON1
            button1 = 0x0,
            /// MB_DEFBUTTON2
            button2 = 0x1,
            /// MB_DEFBUTTON3
            button3 = 0x2,
            /// MB_DEFBUTTON4
            button4 = 0x3,
            _,
        } = .button1,

        /// Bits 12-13: Modality
        modality: enum(u2) {
            /// MB_APPLMODAL
            application = 0x0,
            /// MB_SYSTEMMODAL
            system = 0x1,
            /// MB_TASKMODAL
            task = 0x2,
            _,
        } = .application,

        /// Bit 14: MB_HELP (0x4000)
        help: bool = false,

        /// Bit 15: Reserved
        _reserved1: u1 = 0,

        /// Bit 16: MB_SETFOREGROUND (0x10000)
        set_foreground: bool = false,

        /// Bit 17: MB_DEFAULT_DESKTOP_ONLY (0x20000)
        default_desktop_only: bool = false,

        /// Bit 18: MB_TOPMOST (0x40000)
        topmost: bool = false,

        /// Bit 19: MB_RIGHT (0x80000)
        right: bool = false,

        /// Bit 20: MB_RTLREADING (0x100000)
        rtl_reading: bool = false,

        /// Bit 21: MB_SERVICE_NOTIFICATION (0x200000)
        service_notification: bool = false,

        /// Bits 22-31: Reserved
        _reserved2: u10 = 0,

        /// Convert to raw UINT value for Windows API
        pub fn toUint(self: @This()) windows.UINT {
            return @bitCast(self);
        }

        /// Create from raw UINT value
        pub fn fromUint(value: windows.UINT) @This() {
            return @bitCast(value);
        }
    },
) callconv(.winapi) c_int;

/// Console window the log goes to.
const console = struct {
    extern "kernel32" fn AttachConsole(
        dwProcessId: windows.DWORD,
    ) callconv(.winapi) windows.BOOL;

    extern "kernel32" fn AllocConsole() callconv(.winapi) windows.BOOL;

    extern "kernel32" fn GetStdHandle(
        nStdHandle: windows.DWORD,
    ) callconv(.winapi) ?windows.HANDLE;

    extern "kernel32" fn SetConsoleScreenBufferSize(
        hConsoleOutput: windows.HANDLE,
        dwSize: windows.COORD,
    ) callconv(.winapi) windows.BOOL;

    extern "kernel32" fn FreeConsole() callconv(.winapi) windows.BOOL;

    /// `GetStdHandle` argument for the standard output device, `(DWORD)-11`.
    const STD_OUTPUT_HANDLE: windows.DWORD = @bitCast(@as(i32, -11));

    /// Thread running `alloc`, joined by `free`.
    var thread: ?std.Thread = null;

    /// Tries to attach to an existing console, or allocates a new one.
    /// Runs in separate thread to avoid blocking the main thread.
    fn alloc() void {
        // Try to attach to an existing console.
        while (AttachConsole(windows.GetCurrentProcessId()) == .FALSE) {
            // If handle is invalid, there is no console to attach to.
            if (windows.GetLastError() != windows.Win32Error.INVALID_HANDLE) {
                break;
            }

            // Attach failed because there is no console, so allocate a new one.
            _ = AllocConsole();
        }

        // Increase the console buffer size to allow more scrollback.
        const output = GetStdHandle(STD_OUTPUT_HANDLE) orelse return;
        if (output == windows.INVALID_HANDLE_VALUE) return;
        _ = SetConsoleScreenBufferSize(
            output,
            windows.COORD{ .X = 80, .Y = 2560 },
        );
    }

    /// Detaches from the console and waits for `alloc` to finish.
    fn free() void {
        if (thread) |t| {
            _ = FreeConsole();
            t.join();
        }
    }
};

test "every declaration compiles" {
    const testing = std.testing;
    const natives = @import("natives.zig");

    // Each public declaration of natives.zig is a namespace struct; referencing its functions analyses every generated native.
    inline for (comptime std.meta.declarations(natives)) |decl| {
        testing.refAllDecls(@field(natives, decl.name));
    }
    testing.refAllDecls(@This());
    testing.refAllDecls(script);
}
