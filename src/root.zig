const std = @import("std");

const ScriptHookZig = @import("ScriptHookZig");
const Hook = ScriptHookZig.Hook;

const console = @import("console.zig");
const script = @import("script.zig");
const win32 = @import("win32.zig");

pub const std_options: std.Options = .{
    .log_level = std.log.Level.debug,
};

/// Resolved on process attach before the script is registered, so detach can always unregister it; null if the script was never registered.
var scriptUnregister: ?Hook.scriptUnregister.Fn = null;

pub fn DllMain(
    hinstDLL: win32.HINSTANCE,
    fdwReason: win32.DWORD,
    _: win32.LPVOID,
) win32.BOOL {
    const reason: enum(win32.DWORD) {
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
            console.open();
            scriptRegister(hinstDLL, script.scriptMain);
            scriptUnregister = unregister;
        },
        .PROCESS_DETACH => {
            if (scriptUnregister) |unregister| unregister(hinstDLL);
            console.close();
        },
        else => {},
    }

    return .TRUE;
}

test "every declaration compiles" {
    const testing = std.testing;
    const natives = @import("natives.zig");

    // Each public declaration of natives.zig is a namespace struct; referencing its functions analyses every generated native.
    inline for (comptime std.meta.declarations(natives)) |decl| {
        testing.refAllDecls(@field(natives, decl.name));
    }
    testing.refAllDecls(@This());
    testing.refAllDecls(console);
    testing.refAllDecls(@import("globals.zig"));
    testing.refAllDecls(@import("offsets.zig"));
    testing.refAllDecls(script);
    testing.refAllDecls(win32);
    testing.refAllDecls(win32.kernel32);
    testing.refAllDecls(win32.user32);
}
