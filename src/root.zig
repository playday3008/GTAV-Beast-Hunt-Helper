const std = @import("std");

const build_options = @import("build_options");
const ScriptHookZig = @import("ScriptHookZig");
const Hook = ScriptHookZig.Hook;

const log_file = @import("log_file.zig");
const script = @import("script.zig");
const win32 = @import("win32.zig");

pub const std_options: std.Options = .{
    .log_level = std.log.Level.debug,
};

/// Replaces std's default debug `Io`, whose vtable links every I/O operation std implements for Windows into the ASI, with one that only writes the log, in every build.
/// Panic stack traces in the log show addresses only, in every build: symbolizing them needs the file access of std's default, so each frame in this module comes with std's note that its debug info could not be read.
/// Every build writes `BeastHuntHelper.pdb` next to the DLL; use it with a debugger or a symbolizer for symbols.
pub const std_options_debug_io: std.Io = log_file.io;

/// Resolved on process attach before the script is registered, so detach can always unregister it; null if the script was never registered.
var scriptUnregister: ?Hook.scriptUnregister.Fn = null;
/// Resolved on process attach together with the register export, so detach can always unregister the keyboard handler; null if it was never registered.
var keyboardHandlerUnregister: ?Hook.keyboardHandlerUnregister.Fn = null;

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
            // Opened first, so the log also has the failures below.
            log_file.open(hinstDLL);
            std.log.info("BeastHuntHelper {s}", .{build_options.version});
            const scriptRegister = Hook.scriptRegister.resolve() catch |err| {
                std.debug.print("Failed to register script due to error: {t}\n", .{err});
                return .FALSE;
            };
            // Resolved before registering: a script that cannot be unregistered would outlive the ASI.
            const unregister = Hook.scriptUnregister.resolve() catch |err| {
                std.debug.print("Failed to unregister script due to error: {t}\n", .{err});
                return .FALSE;
            };
            scriptRegister(hinstDLL, script.scriptMain);
            scriptUnregister = unregister;
            // Only F11 needs the keyboard handler, so the script runs without it.
            if (Hook.load(.{ .keyboardHandlerRegister, .keyboardHandlerUnregister })) |keyboard| {
                keyboard.keyboardHandlerRegister(script.onKeyboard);
                keyboardHandlerUnregister = keyboard.keyboardHandlerUnregister;
            } else {
                std.debug.print("Failed to register the keyboard handler, F11 will not reset the leg\n", .{});
            }
        },
        .PROCESS_DETACH => {
            if (keyboardHandlerUnregister) |unregister| unregister(script.onKeyboard);
            if (scriptUnregister) |unregister| unregister(hinstDLL);
            log_file.close();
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
    testing.refAllDecls(log_file);
    testing.refAllDecls(@import("globals.zig"));
    testing.refAllDecls(@import("Leg.zig"));
    testing.refAllDecls(@import("offsets.zig"));
    testing.refAllDecls(script);
    testing.refAllDecls(@import("status_line.zig"));
    testing.refAllDecls(win32);
    testing.refAllDecls(win32.kernel32);
    testing.refAllDecls(win32.user32);
}
