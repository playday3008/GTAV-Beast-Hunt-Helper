const std = @import("std");

const build_options = @import("build_options");
const ScriptHookZig = @import("ScriptHookZig");
const Hook = ScriptHookZig.Hook;
const Joaat = ScriptHookZig.Joaat;
const Types = ScriptHookZig.Types;
const Natives = @import("natives.zig");

const globals = @import("globals.zig");
const Leg = @import("Leg.zig");
const offsets = @import("offsets.zig");
const status_line = @import("status_line.zig");
const win32 = @import("win32.zig");

const log = std.log.scoped(.script);

const CHECKPOINT_COUNT = globals.CHECKPOINT_COUNT;
const MAX_PATH_COUNT = globals.MAX_PATH_COUNT;
const NODES_PER_PATH = globals.NODES_PER_PATH;
const CYAN = status_line.CYAN;
const ORANGE = status_line.ORANGE;

// Constants
/// Colour of the line from the start checkpoint to the first path node.
const YELLOW = [3]u8{ 255, 255, 0 };
/// Colour of the lines between path nodes.
const GREEN = [3]u8{ 0, 255, 0 };
/// Colour of the line from the last path node to the next checkpoint.
const RED = [3]u8{ 255, 0, 0 };
/// Radius of the sphere marking the start checkpoint or the next path node, kept small so it does not hide the spot.
const PATH_NODE_SPHERE_RADIUS = 4.0;
/// Font of the status line.
const STATUS_LINE_FONT = 4;
/// Text scale of the status line.
const STATUS_LINE_SCALE = 0.4;
/// Horizontal centre of the status line, as a fraction of the screen width.
const STATUS_LINE_X = 0.5;
/// Distance from the top of the status line to the bottom edge of the safe zone, as a fraction of the screen height.
/// It is about the height of one line of text at `STATUS_LINE_SCALE`.
const STATUS_LINE_HEIGHT = 0.035;
/// Size of the UTF-8 buffer that message box texts are formatted into, sentinel included.
/// The UTF-16 copy for the box has one more unit for its terminator.
const MESSAGE_BUFFER_LEN = 512;
/// Caption of every message box; the icon tells an error from a warning.
const MESSAGE_BOX_CAPTION = std.unicode.utf8ToUtf16LeStringLiteral("Beast Hunt Helper " ++ build_options.version);
/// Shown below every fatal message, so the player knows where to report the problem and what to attach.
const REPORT_HINT = "Please report it at https://github.com/playday3008/GTAV-Beast-Hunt-Helper/issues and attach BeastHuntHelper.log, which the mod writes next to BeastHuntHelper.asi.";

pub fn scriptMain() callconv(.c) void {
    log.debug("Script entry point called", .{});
    main() catch |err| {
        log.err("Script terminated due to error: {t}", .{err});
        log.info("Script will now exit", .{});
    };
}

/// Set by `onKeyboard` when F11 goes down, cleared by `update` every frame.
var legResetRequested: std.atomic.Value(bool) = .init(false);

/// Keyboard handler for ScriptHookV that requests a leg reset when F11 goes down, ignoring auto-repeat and release.
/// ScriptHookV may call it outside the script thread, so it only sets a flag for `update`.
pub fn onKeyboard(
    /// Virtual-key code of the key.
    key: win32.DWORD,
    /// Repeat count, unused.
    repeats: win32.WORD,
    /// Scan code, unused.
    scanCode: win32.BYTE,
    /// Whether the key is an extended key, unused.
    isExtended: win32.BOOL,
    /// Whether Alt is held, unused.
    isWithAlt: win32.BOOL,
    /// Whether the key was already down, as it is for auto-repeat.
    wasDownBefore: win32.BOOL,
    /// Whether the key is going up.
    isUpNow: win32.BOOL,
) callconv(.c) void {
    // The unused parameters keep their names to document the handler signature, and are discarded so Zig does not reject them as unused.
    _ = .{ repeats, scanCode, isExtended, isWithAlt };

    if (key == @intFromEnum(win32.user32.VIRTUAL_KEY.F11) and !wasDownBefore.toBool() and !isUpNow.toBool()) {
        legResetRequested.store(true, .release);
    }
}

var g_offset: globals.Offsets = undefined;
var g: globals.Globals = undefined;

fn main() Hook.Error!void {
    log.debug("Script starting...", .{});

    // ScriptHookV's version enum is informational only: it may lag behind or misname the build, so the edition and file version key the offsets.
    const scriptHookVersion = if (Hook.getGameVersion.gtav()) |gameVersion| std.enums.tagName(Hook.GameVersionGTAV, gameVersion) else |err| blk: {
        log.warn("Failed to get ScriptHookV game version due to: {t}", .{err});
        break :blk null;
    };

    const versionInfo = Hook.getGameVersionInfo.orResource() catch |err| switch (err) {
        Hook.Error.GameVersionInfoUnavailable => {
            showFatal("Could not read the game version, the script will exit.", .{});
            return;
        },
        else => |e| return e,
    };

    const edition = currentEdition();
    log.info("Detected GTA V {s} {f} (ScriptHookV: {?s})", .{ edition.name(), versionInfo, scriptHookVersion });

    // On a build missing from the tables, the offsets of the latest supported build of the same edition are tried instead
    const known = offsets.lookup(edition, versionInfo);
    const fallback = offsets.latest(edition);
    g_offset = known orelse fallback.offsets;

    log.debug("Setting up global pointers with offsets:", .{});
    log.debug("\tiSPInitBitset   = {d}", .{g_offset.iSPInitBitset});
    log.debug("\tvBHCheckpoints  = {d}", .{g_offset.vBHCheckpoints});
    log.debug("\tiBHPathIndexes  = {d}", .{g_offset.iBHPathIndexes});
    log.debug("\tbBHPathReversed = {d}", .{g_offset.bBHPathReversed});
    log.debug("\tsBHPath         = {d}", .{g_offset.sBHPath});

    var bound = try globals.Globals.bind(g_offset);

    if (known == null) {
        // The bitset has no size header of its own and can move while the arrays stay put, so it is searched for instead
        const foundBitset = if (bound != null and bound.?.layoutMatches()) try globals.findSPInitBitset(fallback.offsets.vBHCheckpoints) else null;
        const spInitBitset = foundBitset orelse {
            switch (edition) {
                inline else => |e| showFatal("Unsupported GTA V " ++ comptime e.name() ++ " version '{f}', and the offsets of the latest supported version '{f}' do not fit. The script will exit.", .{ versionInfo, fallback.version }),
            }
            return;
        };
        if (spInitBitset != fallback.offsets.iSPInitBitset) {
            log.warn("Found iSPInitBitset at global {d} instead of {d}", .{ spInitBitset, fallback.offsets.iSPInitBitset });
            g_offset.iSPInitBitset = spInitBitset;
            bound = try globals.Globals.bind(g_offset);
        }
        const tryFallback = switch (edition) {
            inline else => |e| askToContinue("GTA V " ++ comptime e.name() ++ " version '{f}' is not supported. Its Beast Hunt globals still look like those of version '{f}', so the mod can try them, but it may show wrong lines or wrong progress. Continue anyway?", .{ versionInfo, fallback.version }),
        };
        if (!tryFallback) {
            log.info("Player declined to try the offsets of version {f}, the script will exit", .{fallback.version});
            return;
        }
        log.warn("Trying the offsets of GTA V {s} {f} on unsupported version {f}", .{ edition.name(), fallback.version, versionInfo });
    }

    // Only the offsets of a known build can still be unbound here
    g = bound orelse {
        switch (edition) {
            inline else => |e| showFatal("Could not read the Beast Hunt globals of GTA V " ++ comptime e.name() ++ " version '{f}', the script will exit.", .{versionInfo}),
        }
        return;
    };

    log.debug("Global pointers initialized successfully", .{});

    // Reset visited paths nodes
    log.info("Resetting visited paths nodes...", .{});
    resetVisited();

    // Print globals for debugging
    log.debug("Dumping globals for debugging...", .{});
    g.dump(.initFull());

    const scriptWait = try Hook.scriptWait.resolve();
    log.debug("Entering main update loop", .{});
    while (true) {
        try update();
        scriptWait(0);
    }
}

/// Whether a fatal message box was already shown in this game process.
/// ScriptHookV restarts the script on every save load, and the box should not repeat.
var fatalShown = false;

/// Logs the message as an error every time, and shows it in a message box once per game process.
fn showFatal(
    /// Message format string, checked at comptime to fit the message buffer.
    comptime fmt: []const u8,
    /// Format arguments; may only hold `Hook.GameVersionInfo` values, so the message length has a comptime bound.
    args: anytype,
) void {
    const reportSuffix = "\n\n" ++ REPORT_HINT;
    var buf: [MESSAGE_BUFFER_LEN]u8 = undefined;
    // Formatted with the hint, so the comptime length check covers the whole box text
    const text = formatMessage(&buf, fmt ++ reportSuffix, args);
    log.err("{s}", .{text[0 .. text.len - reportSuffix.len]});
    if (fatalShown) return;
    fatalShown = true;
    _ = showMessageBox(text, .{
        .ICON = .ERROR,
        .SETFOREGROUND = true,
        .TOPMOST = true,
    });
}

/// Formats a message box text into `buf`.
fn formatMessage(
    /// Buffer to format into.
    buf: *[MESSAGE_BUFFER_LEN]u8,
    /// Message format string, checked at comptime to fit the message buffer.
    comptime fmt: []const u8,
    /// Format arguments; may only hold `Hook.GameVersionInfo` values, so the message length has a comptime bound.
    args: anytype,
) [:0]const u8 {
    comptime {
        const fields = @typeInfo(@TypeOf(args)).@"struct".fields;
        for (fields) |field| {
            if (field.type != Hook.GameVersionInfo) @compileError("formatMessage only formats Hook.GameVersionInfo arguments");
        }
        // Each version prints as at most "65535.65535.65535.65535", plus one byte for the sentinel.
        if (fmt.len + fields.len * "65535.65535.65535.65535".len + 1 > MESSAGE_BUFFER_LEN) {
            @compileError("formatMessage buffer too small for: " ++ fmt);
        }
    }
    return std.fmt.bufPrintSentinel(buf, fmt, args, 0) catch unreachable;
}

/// Shows `text` in a message box owned by the game window, with the mod's caption.
/// Returns the button the player picked.
fn showMessageBox(
    /// Box text from `formatMessage`.
    text: []const u8,
    /// Buttons, icon and behaviour of the box.
    style: win32.user32.MESSAGEBOX_STYLE,
) win32.user32.MESSAGEBOX_RESULT {
    var buf: [MESSAGE_BUFFER_LEN:0]win32.WCHAR = undefined;
    return win32.user32.MessageBoxW(gameWindow(), toUtf16(&buf, text), MESSAGE_BOX_CAPTION, style);
}

/// Main window of the game in this process, to own the message boxes; null if it is not found, then a box has no owner.
fn gameWindow() ?win32.HWND {
    // Read from memory dumps of Legacy 3889 and Enhanced 1158.16, where each class name appears exactly once as UTF-16
    const class = switch (currentEdition()) {
        .legacy => std.unicode.utf8ToUtf16LeStringLiteral("grcWindow"),
        .enhanced => std.unicode.utf8ToUtf16LeStringLiteral("sgaWindow"),
    };
    // Other processes, such as another RAGE game, can have top-level windows of the same class
    const processId = win32.kernel32.GetCurrentProcessId();
    var window: ?win32.HWND = null;
    while (win32.user32.FindWindowExW(null, window, class, null)) |next| : (window = next) {
        var windowProcessId: win32.DWORD = 0;
        _ = win32.user32.GetWindowThreadProcessId(next, &windowProcessId);
        if (windowProcessId == processId) return next;
    }
    return null;
}

/// Edition of the running game: Enhanced if the process has a module named `GTA5_Enhanced.exe`, which the loader matches ignoring case, else Legacy.
fn currentEdition() offsets.Edition {
    // The explicit `.exe` matters: for a name without an extension the loader looks for a `.dll`.
    const module = win32.kernel32.GetModuleHandleW(std.unicode.utf8ToUtf16LeStringLiteral("GTA5_Enhanced.exe"));
    return if (module != null) .enhanced else .legacy;
}

/// Converts a message box text into `buf` as zero-terminated UTF-16.
fn toUtf16(
    /// Buffer to convert into.
    buf: *[MESSAGE_BUFFER_LEN:0]win32.WCHAR,
    /// UTF-8 text from `formatMessage`.
    text: []const u8,
) [:0]const win32.WCHAR {
    // UTF-16 needs at most one code unit per UTF-8 byte, so text that fit the byte buffer fits here.
    // The text is valid UTF-8: the format string is Zig source and the versions print as digits.
    const len = std.unicode.utf8ToUtf16Le(buf, text) catch unreachable;
    buf[len] = 0;
    return buf[0..len :0];
}

test toUtf16 {
    const version: Hook.GameVersionInfo = .{ .major = 1, .minor = 0, .build = 3889, .revision = 0 };
    var buf: [MESSAGE_BUFFER_LEN]u8 = undefined;
    var wide: [MESSAGE_BUFFER_LEN:0]win32.WCHAR = undefined;
    const text = toUtf16(&wide, formatMessage(&buf, "Version '{f}'", .{version}));
    try std.testing.expectEqualSentinel(win32.WCHAR, 0, std.unicode.utf8ToUtf16LeStringLiteral("Version '1.0.3889.0'"), text);
}

/// The player's answer to `askToContinue`, null until asked.
/// It is kept until the game quits, because ScriptHookV restarts the script on every save load.
var continueAnswer: ?bool = null;

/// Logs the question as a warning and asks it in a Yes/No message box, once per game process.
/// Later calls show no box and return the answer given the first time.
/// Returns whether the player picked Yes.
fn askToContinue(
    /// Question format string, checked at comptime to fit the message buffer.
    comptime fmt: []const u8,
    /// Format arguments; may only hold `Hook.GameVersionInfo` values, so the message length has a comptime bound.
    args: anytype,
) bool {
    if (continueAnswer) |answer| {
        log.info("Using the earlier answer to the question: {s}", .{if (answer) "yes" else "no"});
        return answer;
    }
    var buf: [MESSAGE_BUFFER_LEN]u8 = undefined;
    const text = formatMessage(&buf, fmt, args);
    log.warn("{s}", .{text});
    const answer = showMessageBox(text, .{
        .TYPE = .YESNO,
        .ICON = .EXCLAMATION,
        // No, so a stray Enter does not opt into untested offsets
        .DEFBUTTON = .BUTTON2,
        .SETFOREGROUND = true,
        .TOPMOST = true,
    }) == .YES;
    continueAnswer = answer;
    return answer;
}

// As path state is stored here, reloading the script will reset path between checkpoints but not the checkpoints themselves.
var legProgress: Leg.Progress = .{};

/// Whether `BEAST_CALL_MADE` was set last frame, so `update` sees the frame the game clears it, which is the frame the beast calls.
var callMade = false;

fn resetVisited() void {
    legProgress.reset();
    callMade = false;
}

// Track previous state to log only on changes
var prevBeastState: struct {
    peyotesCollected: bool = false,
    huntCompleted: bool = false,
    killedAndUnlocked: bool = false,
    lastPeyoteDay: u3 = 0,
    currentCheckpoint: u4 = 0,
    nextCheckpoint: u4 = 0,
} = .{};

/// Whether the game paused the hunt for the vehicle the player is in, so a change is logged once.
var huntPaused = false;

fn update() Hook.Error!void {
    // Taken every frame, so a press while there is no leg to reset does not reset a later one
    const resetRequested = legResetRequested.swap(false, .acquire);

    // Get player ped and position
    const player = try Natives.Player.playerId();
    const playerPed = try Natives.Player.playerPedId();
    const playerModel = try Natives.Entity.getEntityModel(playerPed);
    const playerPos = try Natives.Entity.getEntityCoords(playerPed, true);

    // Log state changes
    if (prevBeastState.peyotesCollected != g.iSPInitBitset.BEAST_PEYOTES_COLLECTED) {
        log.info("State change: BEAST_PEYOTES_COLLECTED: {any} -> {any}", .{ prevBeastState.peyotesCollected, g.iSPInitBitset.BEAST_PEYOTES_COLLECTED });
        prevBeastState.peyotesCollected = g.iSPInitBitset.BEAST_PEYOTES_COLLECTED;
    }
    if (prevBeastState.huntCompleted != g.iSPInitBitset.BEAST_HUNT_COMPLETED) {
        log.info("State change: BEAST_HUNT_COMPLETED: {any} -> {any}", .{ prevBeastState.huntCompleted, g.iSPInitBitset.BEAST_HUNT_COMPLETED });
        prevBeastState.huntCompleted = g.iSPInitBitset.BEAST_HUNT_COMPLETED;
    }
    if (prevBeastState.killedAndUnlocked != g.iSPInitBitset.BEAST_KILLED_AND_UNLOCKED) {
        log.info("State change: BEAST_KILLED_AND_UNLOCKED: {any} -> {any}", .{ prevBeastState.killedAndUnlocked, g.iSPInitBitset.BEAST_KILLED_AND_UNLOCKED });
        prevBeastState.killedAndUnlocked = g.iSPInitBitset.BEAST_KILLED_AND_UNLOCKED;
    }
    if (prevBeastState.lastPeyoteDay != g.iSPInitBitset.BEAST_LAST_PEYOTE_DAY) {
        log.info("State change: BEAST_LAST_PEYOTE_DAY: {d} -> {d}", .{ prevBeastState.lastPeyoteDay, g.iSPInitBitset.BEAST_LAST_PEYOTE_DAY });
        prevBeastState.lastPeyoteDay = g.iSPInitBitset.BEAST_LAST_PEYOTE_DAY;
    }
    if (prevBeastState.currentCheckpoint != g.iSPInitBitset.BEAST_CURRENT_CHECKPOINT) {
        log.info("State change: BEAST_CURRENT_CHECKPOINT: {d} -> {d}", .{ prevBeastState.currentCheckpoint, g.iSPInitBitset.BEAST_CURRENT_CHECKPOINT });
        prevBeastState.currentCheckpoint = g.iSPInitBitset.BEAST_CURRENT_CHECKPOINT;
    }
    if (prevBeastState.nextCheckpoint != g.iSPInitBitset.BEAST_NEXT_CHECKPOINT) {
        log.info("State change: BEAST_NEXT_CHECKPOINT: {d} -> {d}", .{ prevBeastState.nextCheckpoint, g.iSPInitBitset.BEAST_NEXT_CHECKPOINT });
        prevBeastState.nextCheckpoint = g.iSPInitBitset.BEAST_NEXT_CHECKPOINT;
    }

    if (!g.iSPInitBitset.BEAST_PEYOTES_COLLECTED or
        g.iSPInitBitset.BEAST_HUNT_COMPLETED or
        g.iSPInitBitset.BEAST_KILLED_AND_UNLOCKED or
        g.iSPInitBitset.BEAST_LAST_PEYOTE_DAY != 7 or
        playerModel != comptime Joaat.atStringHash(u32, "IG_ORLEANS"))
    {
        resetVisited();
        return;
    }

    // Check if player ped exists and control is on (e.g. not in a cutscene)
    if (!try Natives.Entity.doesEntityExist(playerPed) or
        !try Natives.Player.isPlayerControlOn(player))
    {
        return;
    }

    const beastCalled = callMade and !g.iSPInitBitset.BEAST_CALL_MADE;
    callMade = g.iSPInitBitset.BEAST_CALL_MADE;

    // The game counts and resets nothing while the hunt is paused, so neither does the mod
    const paused = !try huntRunsFor(playerPed);
    if (paused != huntPaused) {
        huntPaused = paused;
        if (paused) {
            log.info("Beast Hunt paused in this vehicle", .{});
        } else {
            log.info("Beast Hunt resumed", .{});
        }
    }
    if (huntPaused) {
        try showHelp("The Beast Hunt is paused in this vehicle. Get out or switch to a bicycle to go on.");
    }

    // Path drawing and node visiting
    {
        const currentCP = g.iSPInitBitset.BEAST_CURRENT_CHECKPOINT;
        const nextCP = g.iSPInitBitset.BEAST_NEXT_CHECKPOINT;

        // Both are 4-bit fields, so they can hold values past the last checkpoint
        if (currentCP >= CHECKPOINT_COUNT or nextCP >= CHECKPOINT_COUNT) {
            warnInvalidPath(
                .{ .currentCP = currentCP, .nextCP = nextCP },
                "Invalid checkpoints {d} and {d}",
                .{ currentCP, nextCP },
            );
            return;
        }

        // Script ints only use the low 32 bits of a global slot
        const pathIndex: i32 = @truncate(g.iBHPathIndexes.data[currentCP].data[nextCP]);

        // Path index can be -1 if there's no valid path between checkpoints
        if (pathIndex < 0 or pathIndex >= MAX_PATH_COUNT) {
            warnInvalidPath(
                .{ .currentCP = currentCP, .nextCP = nextCP, .pathIndex = pathIndex },
                "Invalid path index {d} between checkpoints {d} and {d}",
                .{ pathIndex, currentCP, nextCP },
            );
            return;
        }
        const index: usize = @intCast(pathIndex);
        const path = g.sBHPath.data[index];

        const pathLength: i32 = @bitCast(@as(u32, @truncate(path.length)));
        if (pathLength < 1 or pathLength > NODES_PER_PATH) {
            warnInvalidPath(
                .{ .currentCP = currentCP, .nextCP = nextCP, .pathIndex = pathIndex, .pathLength = pathLength },
                "Invalid length {d} of path {d}",
                .{ pathLength, index },
            );
            return;
        }
        const length: usize = @intCast(pathLength);
        lastInvalidPath = null;

        const leg: Leg = .{
            .from = currentCP,
            .to = nextCP,
            // Set when the leg walks its path from the higher checkpoint to the lower one
            .reversed = @as(i32, @truncate(g.bBHPathReversed.data[currentCP].data[nextCP])) != 0,
        };
        legProgress.enter(leg, length);
        // Intentionally also while the hunt is paused: the reset is the player's own action, not a game rule
        if (resetRequested) {
            legProgress.restart();
            log.info("Leg reset by F11", .{});
        }

        const currentCheckpointPos = g.vBHCheckpoints.data[currentCP];
        const nextCheckpointPos = g.vBHCheckpoints.data[nextCP];

        // Draw path from current to next checkpoint through all nodes
        {
            // Current checkpoint to first node
            try Natives.Graphics.drawLine(
                currentCheckpointPos,
                path.nodes[leg.nodeIndex(length, 0)],
                YELLOW[0],
                YELLOW[1],
                YELLOW[2],
                255,
            );

            // Last node to next checkpoint
            try Natives.Graphics.drawLine(
                path.nodes[leg.nodeIndex(length, length - 1)],
                nextCheckpointPos,
                RED[0],
                RED[1],
                RED[2],
                255,
            );

            // Between nodes
            for (0..length - 1) |step| {
                const node1 = path.nodes[leg.nodeIndex(length, step)];
                const node2 = path.nodes[leg.nodeIndex(length, step + 1)];

                try Natives.Graphics.drawLine(
                    node1,
                    node2,
                    GREEN[0],
                    GREEN[1],
                    GREEN[2],
                    255,
                );
            }

            // Next checkpoint marker
            try Natives.Graphics.drawMarker(
                28,
                nextCheckpointPos,
                .{
                    .x = 0,
                    .y = 0,
                    .z = 0,
                },
                .{
                    .x = 0,
                    .y = 180,
                    .z = 0,
                },
                .{
                    .x = 2,
                    .y = 2,
                    .z = 2,
                },
                ORANGE[0],
                ORANGE[1],
                ORANGE[2],
                255 / 4,
                false,
                true,
                1,
                false,
                null,
                null,
                false,
            );

            // Draw line from player to next checkpoint
            try Natives.Graphics.drawLine(
                playerPos,
                nextCheckpointPos,
                ORANGE[0],
                ORANGE[1],
                ORANGE[2],
                255,
            );
        }

        // The game counts the leg's start checkpoint first, then each path node in walking order, then the end checkpoint
        const target = legProgress.target();
        const targetPos = switch (target) {
            .start => currentCheckpointPos,
            .node => |step| path.nodes[leg.nodeIndex(length, step)],
            .end => nextCheckpointPos,
        };
        // VDIST2 returns the squared distance
        const dist2 = try Natives.Builtin.vdist2(playerPos, targetPos);

        if (!huntPaused) {
            if (target.reachedAt(dist2)) {
                legProgress.advance();
                switch (target) {
                    .start => log.info("Reached start checkpoint {d}", .{leg.from}),
                    .node => |step| log.info(
                        "Visited node {d} at ({d:>8.3}, {d:>8.3}, {d:>7.3}) - {d}/{d}",
                        .{ leg.nodeIndex(length, step), targetPos.x, targetPos.y, targetPos.z, step + 1, length },
                    ),
                    .end => unreachable,
                }
            } else if (legProgress.track(dist2, beastCalled)) |limit| {
                log.info("Leg reset: {d:.1} m from target, limit {d:.1} m", .{ @sqrt(dist2), @sqrt(limit) });
            } else if (target.isCheckpoint() and dist2 < Leg.CHECKPOINT_RADIUS * Leg.CHECKPOINT_RADIUS) {
                try showHelp("Stand at the hint and look at it to reach this checkpoint.");
            }
        }

        // Draw line and sphere to the start checkpoint or the next path node; the orange line already leads to the end checkpoint
        if (target != .end) {
            try Natives.Graphics.drawMarkerSphere(
                targetPos,
                PATH_NODE_SPHERE_RADIUS,
                CYAN[0],
                CYAN[1],
                CYAN[2],
                1.0 / 3.0,
            );

            try Natives.Graphics.drawLine(
                playerPos,
                targetPos,
                CYAN[0],
                CYAN[1],
                CYAN[2],
                255,
            );
        }

        // Name the line to follow, after this frame's progress
        var statusBuf: [status_line.BUFFER_LEN]u8 = undefined;
        const state: status_line.State = if (huntPaused) .paused else status_line.stateOf(legProgress.target(), length, currentCP, nextCP);
        try drawStatusLine(status_line.format(&statusBuf, state));
    }
}

/// Whether the game runs the Beast Hunt with `ped` where it is, as the game's player_controller decides.
/// The hunt runs on foot, on a bicycle, and in a Voltic, a Dilettante or a Dilettante2.
/// The game also requires the Sasquatch model, which the IG_ORLEANS check in `update` already covers.
fn huntRunsFor(
    /// Ped of the player.
    ped: Types.Ped,
) Hook.Error!bool {
    if (!try Natives.Ped.isPedInAnyVehicle(ped, false)) return true;
    const vehicle = try Natives.Ped.getVehiclePedIsIn(ped, false);
    const model = try Natives.Entity.getEntityModel(vehicle);
    return switch (model) {
        Joaat.atStringHash(u32, "VOLTIC"),
        Joaat.atStringHash(u32, "DILETTANTE"),
        Joaat.atStringHash(u32, "DILETTANTE2"),
        => true,
        else => try Natives.Vehicle.isThisModelABicycle(model),
    };
}

/// Shows `text` in the help box for this frame.
fn showHelp(
    /// Text to show, under 100 bytes, the most one text component holds.
    text: [*:0]const u8,
) Hook.Error!void {
    try Natives.Hud.beginTextCommandDisplayHelp("STRING");
    try Natives.Hud.addTextComponentSubstringPlayerName(text);
    try Natives.Hud.endTextCommandDisplayHelp(0, false, false, -1);
}

/// Path state that `update` found invalid, up to the first invalid value; values it did not get to are null.
const InvalidPathState = struct {
    currentCP: u4,
    nextCP: u4,
    pathIndex: ?i32 = null,
    pathLength: ?i32 = null,
};

/// Last invalid path state warned about, so it is logged once instead of every frame; null once the path is valid again.
var lastInvalidPath: ?InvalidPathState = null;

/// Logs a warning about `state` unless it is the state warned about last.
fn warnInvalidPath(
    /// State the warning is about.
    state: InvalidPathState,
    /// Warning format string.
    comptime format: []const u8,
    /// Format arguments.
    args: anytype,
) void {
    if (lastInvalidPath) |last| {
        if (std.meta.eql(last, state)) return;
    }
    lastInvalidPath = state;
    log.warn(format, args);
}

/// Draws `line` for this frame, centred just above the bottom edge of the safe zone.
fn drawStatusLine(
    /// Text and colour to draw.
    line: status_line.Line,
) Hook.Error!void {
    // The safe zone size is the fraction of the screen it covers, so its margin on each side is half the rest
    const safeZoneBottom = 1.0 - (1.0 - try Natives.Graphics.getSafeZoneSize()) / 2.0;
    try Natives.Hud.setTextFont(STATUS_LINE_FONT);
    try Natives.Hud.setTextScale(STATUS_LINE_SCALE, STATUS_LINE_SCALE);
    try Natives.Hud.setTextColour(line.color[0], line.color[1], line.color[2], 255);
    try Natives.Hud.setTextCentre(true);
    try Natives.Hud.setTextOutline();
    try Natives.Hud.beginTextCommandDisplayText("STRING");
    try Natives.Hud.addTextComponentSubstringPlayerName(line.text.ptr);
    try Natives.Hud.endTextCommandDisplayText(.{ .x = STATUS_LINE_X, .y = safeZoneBottom - STATUS_LINE_HEIGHT }, 0);
}
