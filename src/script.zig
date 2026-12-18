const std = @import("std");

const ScriptHookZig = @import("ScriptHookZig");
const Hook = ScriptHookZig.Hook;
const Joaat = ScriptHookZig.Joaat;
const Natives = @import("natives.zig");

const globals = @import("globals.zig");
const Leg = @import("Leg.zig");
const offsets = @import("offsets.zig");
const win32 = @import("win32.zig");

const log = std.log.scoped(.script);

const CHECKPOINT_COUNT = globals.CHECKPOINT_COUNT;
const MAX_PATH_COUNT = globals.MAX_PATH_COUNT;
const NODES_PER_PATH = globals.NODES_PER_PATH;

// Constants
/// Distance at which the game counts a path node as reached.
const PATH_NODE_RADIUS = 17.0;
/// Radius of the sphere marking the next path node, kept small so it does not hide the spot.
const PATH_NODE_SPHERE_RADIUS = 4.0;

pub fn scriptMain() callconv(.c) void {
    log.debug("Script entry point called", .{});
    main() catch |err| {
        log.err("Script terminated due to error: {t}", .{err});
        log.info("Script will now exit", .{});
    };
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
            showFatal("Could not read the game version, the script will exit. Contact the script author for support.", .{});
            return;
        },
        else => |e| return e,
    };

    const edition = currentEdition();
    log.info("Detected GTA V {s} {f} (ScriptHookV: {?s})", .{ edition.name(), versionInfo, scriptHookVersion });

    g_offset = offsets.lookup(edition, versionInfo) orelse {
        // TODO: Scan globals for known values to auto-detect offsets
        switch (edition) {
            inline else => |e| showFatal("Unsupported GTA V " ++ comptime e.name() ++ " version '{f}', the script will exit. Contact the script author for support.", .{versionInfo}),
        }
        return;
    };

    log.debug("Setting up global pointers with offsets:", .{});
    log.debug("\tiSPInitBitset   = {d}", .{g_offset.iSPInitBitset});
    log.debug("\tvBHCheckpoints  = {d}", .{g_offset.vBHCheckpoints});
    log.debug("\tiBHPathIndexes  = {d}", .{g_offset.iBHPathIndexes});
    log.debug("\tbBHPathReversed = {d}", .{g_offset.bBHPathReversed});
    log.debug("\tsBHPath         = {d}", .{g_offset.sBHPath});

    g = try globals.Globals.bind(g_offset);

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

/// Logs the message as an error and shows it in a message box.
fn showFatal(
    /// Message format string, checked at comptime to fit the message buffer.
    comptime fmt: []const u8,
    /// Format arguments; may only hold `Hook.GameVersionInfo` values, so the message length has a comptime bound.
    args: anytype,
) void {
    var buf: [256]u8 = undefined;
    comptime {
        const fields = @typeInfo(@TypeOf(args)).@"struct".fields;
        for (fields) |field| {
            if (field.type != Hook.GameVersionInfo) @compileError("showFatal only formats Hook.GameVersionInfo arguments");
        }
        // Each version prints as at most "65535.65535.65535.65535", plus one byte for the sentinel.
        if (fmt.len + fields.len * "65535.65535.65535.65535".len + 1 > buf.len) {
            @compileError("showFatal buffer too small for: " ++ fmt);
        }
    }
    const text = std.fmt.bufPrintSentinel(&buf, fmt, args, 0) catch unreachable;
    log.err("{s}", .{text});
    _ = win32.user32.MessageBoxA(null, text, "Error", .{
        .icon_type = .stop,
    });
}

/// Edition of the running game: Enhanced if the process has a module named `GTA5_Enhanced.exe`, which the loader matches ignoring case, else Legacy.
fn currentEdition() offsets.Edition {
    // The explicit `.exe` matters: for a name without an extension the loader looks for a `.dll`.
    const module = win32.kernel32.GetModuleHandleW(std.unicode.utf8ToUtf16LeStringLiteral("GTA5_Enhanced.exe"));
    return if (module != null) .enhanced else .legacy;
}

// As path state is stored here, reloading the script will reset path between checkpoints but not the checkpoints themselves.
var visitedPathsNodes: [MAX_PATH_COUNT][NODES_PER_PATH]?bool = undefined;

fn resetVisited() void {
    // Nullify visited paths nodes
    for (&visitedPathsNodes) |*path| {
        for (path) |*node| {
            node.* = null;
        }
    }

    // Fill visited nodes paths with false where node exists
    for (g.sBHPath.data, 0..) |path, i| {
        // Script ints only use the low 32 bits of a global slot, and the length comes from game memory
        const pathLength: i32 = @bitCast(@as(u32, @truncate(path.length)));
        const length: usize = @intCast(std.math.clamp(pathLength, 0, NODES_PER_PATH));
        for (0..length) |j| {
            const node = &visitedPathsNodes[i][j];
            if (node.* == null) {
                node.* = false;
            }
        }
    }

    // Reset call made state
    if (g.iSPInitBitset.BEAST_CALL_MADE) {
        g.iSPInitBitset.BEAST_CALL_MADE = false;
    }
}

// Track previous state to log only on changes
var prevBeastState: struct {
    peyotesCollected: bool = false,
    huntCompleted: bool = false,
    killedAndUnlocked: bool = false,
    lastPeyoteDay: u3 = 0,
    currentCheckpoint: u4 = 0,
    nextCheckpoint: u4 = 0,
    callMade: bool = false,
} = .{};

fn update() Hook.Error!void {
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
    // Omit callMade as it's handled below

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

    // Make a call every time
    if (prevBeastState.callMade != g.iSPInitBitset.BEAST_CALL_MADE) {
        prevBeastState.callMade = g.iSPInitBitset.BEAST_CALL_MADE;
        if (!g.iSPInitBitset.BEAST_CALL_MADE) {
            g.iSPInitBitset.BEAST_CALL_MADE = true;
        }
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
        const visitedNodes = &visitedPathsNodes[index];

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

        // Draw path from current to next checkpoint through all nodes
        {
            const currentCheckpointPos = g.vBHCheckpoints.data[currentCP];
            const nextCheckpointPos = g.vBHCheckpoints.data[nextCP];

            // Current checkpoint to first node
            try Natives.Graphics.drawLine(
                currentCheckpointPos,
                path.nodes[leg.nodeIndex(length, 0)],
                255,
                255,
                0,
                255,
            );

            // Last node to next checkpoint
            try Natives.Graphics.drawLine(
                path.nodes[leg.nodeIndex(length, length - 1)],
                nextCheckpointPos,
                255,
                0,
                0,
                255,
            );

            // Between nodes
            for (0..length - 1) |step| {
                const node1 = path.nodes[leg.nodeIndex(length, step)];
                const node2 = path.nodes[leg.nodeIndex(length, step + 1)];

                try Natives.Graphics.drawLine(
                    node1,
                    node2,
                    0,
                    255,
                    0,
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
                255,
                255 / 2,
                0,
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
                255,
                255 / 2,
                0,
                255,
            );
        }

        // Draw line and sphere to first unvisited node
        {
            var visitedCount: usize = 0;
            var unvisitedCount: usize = 0;
            for (0..length) |j| {
                if (visitedNodes[j]) |v| {
                    if (v) visitedCount += 1 else unvisitedCount += 1;
                }
            }

            for (0..length) |step| {
                const i = leg.nodeIndex(length, step);
                const node = path.nodes[i];

                if (visitedNodes[i]) |visited| {
                    if (!visited) {

                        // Mark node as visited when player is close enough, VDIST2 returns the squared distance
                        const dist = try Natives.Builtin.vdist2(playerPos, node);
                        if (dist < PATH_NODE_RADIUS * PATH_NODE_RADIUS) {
                            visitedNodes[i] = true;
                            log.info(
                                "Visited node {d} at ({d:>8.3}, {d:>8.3}, {d:>7.3}) - {d}/{d}",
                                .{ i, node.x, node.y, node.z, visitedCount + 1, visitedCount + unvisitedCount },
                            );
                        }

                        // Draw sphere to first unvisited node
                        try Natives.Graphics.drawMarkerSphere(
                            node,
                            PATH_NODE_SPHERE_RADIUS,
                            0,
                            255,
                            255,
                            1.0 / 3.0,
                        );

                        // Draw line to first unvisited node
                        try Natives.Graphics.drawLine(
                            playerPos,
                            node,
                            0,
                            255,
                            255,
                            255,
                        );

                        // Exit after first unvisited node
                        break;
                    }
                }
            }
        }
    }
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
