const std = @import("std");
const w = std.os.windows;

const log = std.log.scoped(.script);

const ScriptHookZig = @import("ScriptHookZig");
const Hook = ScriptHookZig.Hook;
const Types = ScriptHookZig.Types;
const Joaat = ScriptHookZig.Joaat;
const Natives = @import("natives.zig");
const route = @import("route.zig");
const scriptCursor = @import("script_cursor.zig");
const shortRoute = @import("short_route.zig");

const root = @import("root");

// Constants
const CHECKPOINT_COUNT = shortRoute.checkpoint_count;
const MAX_PATH_COUNT = 64;
const NODES_PER_PATH = 4;
const PATH_NODE_RADIUS = 17.0;
const PATH_NODE_MARKER_RADIUS = 4.0;
const CLUE_MARKER_RADIUS = 2.5;
const CHECKPOINT_MATRIX_SLOTS = 1 + CHECKPOINT_COUNT * (1 + CHECKPOINT_COUNT);

var g_offset: struct {
    iSPInitBitset: c_int,
    vBHCheckpoints: c_int,
    iBHPathIndexes: c_int,
    sBHPath: c_int,
} = undefined;

const CheckpointMatrix = extern struct {
    size: u64,
    data: [CHECKPOINT_COUNT]extern struct {
        size: u64,
        data: [CHECKPOINT_COUNT]i64,

        comptime {
            const expected_size = @sizeOf(u64) + CHECKPOINT_COUNT * @sizeOf(i64);
            if (@sizeOf(@This()) != expected_size) {
                @compileError(std.fmt.comptimePrint(
                    "Size of {s} isn't 0x{X}, it's 0x{X}",
                    .{
                        @typeName(@This()),
                        expected_size,
                        @sizeOf(@This()),
                    },
                ));
            }
        }
    },

    comptime {
        const expected_size = @sizeOf(u64) + CHECKPOINT_COUNT * (@sizeOf(u64) + CHECKPOINT_COUNT * @sizeOf(i64));
        if (@sizeOf(@This()) != expected_size) {
            @compileError(std.fmt.comptimePrint(
                "Size of {s} isn't 0x{X}, it's 0x{X}",
                .{
                    @typeName(@This()),
                    expected_size,
                    @sizeOf(@This()),
                },
            ));
        }
    }
};

var g: struct {
    iSPInitBitset: *packed struct(u64) {
        INSTALL_SCREEN_FINISHED: bool,
        TITLE_SEQUENCE_DISPLAYED: bool,
        TURN_ON_LOST_BIKER_GROUP: bool,
        RESTORE_SLEEP_MODE: bool,
        LOADED_DIRECTLY_INTO_MISSION: bool,
        UNLOCK_SHINE_A_LIGHT: bool,
        SHRINK_SESSION_ATTENDED: bool,
        BEAST_PEYOTES_COLLECTED: bool,
        BEAST_HUNT_COMPLETED: bool,
        BEAST_FIGHT_FAILED: bool,
        BEAST_KILLED_AND_UNLOCKED: bool,
        BEAST_LAST_PEYOTE_DAY: u3,
        BEAST_CURRENT_CHECKPOINT: u4,
        BEAST_NEXT_CHECKPOINT: u4,
        BEAST_CALL_MADE: bool,
        _: u41, // Padding

        comptime {
            const expected_size = @bitSizeOf(u64);
            if (@bitSizeOf(@This()) != expected_size) {
                @compileError(std.fmt.comptimePrint(
                    "Size of {s} isn't 0x{X}, it's 0x{X} (bit size)",
                    .{
                        @typeName(@This()),
                        expected_size,
                        @bitSizeOf(@This()),
                    },
                ));
            }
        }
    },
    vBHCheckpoints: *extern struct {
        size: u64,
        data: [CHECKPOINT_COUNT]Types.Vector3,

        comptime {
            const expected_size = @sizeOf(u64) + CHECKPOINT_COUNT * 3 * @sizeOf(u64);
            if (@sizeOf(@This()) != expected_size) {
                @compileError(std.fmt.comptimePrint(
                    "Size of {s} isn't 0x{X}, it's 0x{X}",
                    .{
                        @typeName(@This()),
                        expected_size,
                        @sizeOf(@This()),
                    },
                ));
            }
        }
    },
    iBHPathIndexes: *CheckpointMatrix,
    reversePath: *CheckpointMatrix,
    sBHPath: *extern struct {
        size: u64,
        data: [MAX_PATH_COUNT]extern struct {
            length: u64,
            size: u64,
            nodes: [NODES_PER_PATH]Types.Vector3,

            comptime {
                const expected_size = 2 * @sizeOf(u64) + NODES_PER_PATH * 3 * @sizeOf(u64);
                if (@sizeOf(@This()) != expected_size) {
                    @compileError(std.fmt.comptimePrint(
                        "Size of {s} isn't 0x{X}, it's 0x{X}",
                        .{
                            @typeName(@This()),
                            expected_size,
                            @sizeOf(@This()),
                        },
                    ));
                }
            }
        },

        comptime {
            const expected_size = @sizeOf(u64) + MAX_PATH_COUNT * (2 * @sizeOf(u64) + NODES_PER_PATH * 3 * @sizeOf(u64));
            if (@sizeOf(@This()) != expected_size) {
                @compileError(std.fmt.comptimePrint(
                    "Size of {s} isn't 0x{X}, it's 0x{X}",
                    .{
                        @typeName(@This()),
                        expected_size,
                        @sizeOf(@This()),
                    },
                ));
            }
        }
    },
} = undefined;

pub fn scriptMain() callconv(.c) void {
    log.debug("Script entry point called", .{});
    main() catch |err| {
        log.err("Script terminated due to error: {t}", .{err});
        log.info("Script will now exit", .{});
    };
}

fn main() Hook.Error!void {
    log.debug("Script starting...", .{});

    const gameVersion = Hook.getGameVersionGTAV() catch |err| {
        log.err("Failed to get game version due to: {t}", .{err});
        return;
    };

    log.info("Detected game version: {t}", .{gameVersion});

    g_offset = switch (gameVersion) {
        // Legacy
        // Sources:
        // - https://github.com/calamity-inc/GTA-V-Decompiled-Scripts
        // - https://github.com/root-cause/v-decompiled-scripts
        .VER_1_0_2699_16 => .{
            .iSPInitBitset = 113386 + 10016 + 25,
            .vBHCheckpoints = 110138,
            .iBHPathIndexes = 110138 + 463,
            .sBHPath = 110138 + 463 + 266,
        },
        .VER_1_0_2802_0 => .{
            .iSPInitBitset = 113648 + 10018 + 25,
            .vBHCheckpoints = 110400,
            .iBHPathIndexes = 110400 + 463,
            .sBHPath = 110400 + 463 + 266,
        },
        .VER_1_0_2824_0 => .{
            .iSPInitBitset = 113648 + 10018 + 25,
            .vBHCheckpoints = 110400,
            .iBHPathIndexes = 110400 + 463,
            .sBHPath = 110400 + 463 + 266,
        },
        .VER_1_0_2845_0 => .{
            .iSPInitBitset = 113648 + 10018 + 25,
            .vBHCheckpoints = 110400,
            .iBHPathIndexes = 110400 + 463,
            .sBHPath = 110400 + 463 + 266,
        },
        .VER_1_0_2944_0 => .{
            .iSPInitBitset = 113810 + 10019 + 25,
            .vBHCheckpoints = 110561,
            .iBHPathIndexes = 110561 + 463,
            .sBHPath = 110561 + 463 + 266,
        },
        .VER_1_0_3095_0 => .{
            .iSPInitBitset = 114370 + 10019 + 25,
            .vBHCheckpoints = 111121,
            .iBHPathIndexes = 111121 + 463,
            .sBHPath = 111121 + 463 + 266,
        },
        .VER_1_0_3179_0 => .{
            .iSPInitBitset = 114372 + 10019 + 25,
            .vBHCheckpoints = 111121,
            .iBHPathIndexes = 111121 + 463,
            .sBHPath = 111121 + 463 + 266,
        },
        .VER_1_0_3258_0 => .{
            .iSPInitBitset = 113969 + 10019 + 25,
            .vBHCheckpoints = 110718,
            .iBHPathIndexes = 110718 + 463,
            .sBHPath = 110718 + 463 + 266,
        },
        .VER_1_0_3274_0 => .{
            .iSPInitBitset = 113969 + 10019 + 25,
            .vBHCheckpoints = 110718,
            .iBHPathIndexes = 110718 + 463,
            .sBHPath = 110718 + 463 + 266,
        },
        .VER_1_0_3323_0 => .{
            .iSPInitBitset = 113969 + 10019 + 25,
            .vBHCheckpoints = 110718,
            .iBHPathIndexes = 110718 + 463,
            .sBHPath = 110718 + 463 + 266,
        },
        .VER_1_0_3407_0 => .{
            .iSPInitBitset = 114135 + 10020 + 25,
            .vBHCheckpoints = 110884,
            .iBHPathIndexes = 110884 + 463,
            .sBHPath = 110884 + 463 + 266,
        },
        .VER_1_0_3504_0 => .{
            .iSPInitBitset = 114135 + 10020 + 25,
            .vBHCheckpoints = 110884,
            .iBHPathIndexes = 110884 + 463,
            .sBHPath = 110884 + 463 + 266,
        },
        .VER_1_0_3570_0 => .{
            .iSPInitBitset = 114344 + 10020 + 25,
            .vBHCheckpoints = 111093,
            .iBHPathIndexes = 111093 + 463,
            .sBHPath = 111093 + 463 + 266,
        },
        .VER_1_0_3586_0 => .{
            .iSPInitBitset = 114904 + 10023 + 25,
            .vBHCheckpoints = 111653,
            .iBHPathIndexes = 111653 + 463,
            .sBHPath = 111653 + 463 + 266,
        },
        .VER_1_0_3717_0 => .{
            .iSPInitBitset = 114904 + 10023 + 25,
            .vBHCheckpoints = 111653,
            .iBHPathIndexes = 111653 + 463,
            .sBHPath = 111653 + 463 + 266,
        },
        // Enhanced
        // Source: Me
        .VER_EN_1_0_814_9 => .{
            .iSPInitBitset = 114162 + 10020 + 25,
            .vBHCheckpoints = 110911,
            .iBHPathIndexes = 110911 + 463,
            .sBHPath = 110911 + 463 + 266,
        },
        .VER_EN_1_0_889_15 => .{
            .iSPInitBitset = 114370 + 10020 + 25,
            .vBHCheckpoints = 111119,
            .iBHPathIndexes = 111119 + 463,
            .sBHPath = 111119 + 463 + 266,
        },
        .VER_EN_1_0_889_19 => .{
            .iSPInitBitset = 114370 + 10020 + 25,
            .vBHCheckpoints = 111119,
            .iBHPathIndexes = 111119 + 463,
            .sBHPath = 111119 + 463 + 266,
        },
        .VER_EN_1_0_889_22 => .{
            .iSPInitBitset = 114370 + 10020 + 25,
            .vBHCheckpoints = 111119,
            .iBHPathIndexes = 111119 + 463,
            .sBHPath = 111119 + 463 + 266,
        },
        .VER_EN_1_0_1013_17 => .{
            .iSPInitBitset = 114931 + 10023 + 25,
            .vBHCheckpoints = 111680,
            .iBHPathIndexes = 111680 + 463,
            .sBHPath = 111680 + 463 + 266,
        },
        else => |version| {
            // TODO: Scan globals for known values to auto-detect offsets
            const allocator = std.heap.page_allocator;
            const text = std.fmt.allocPrintSentinel(
                allocator,
                "Unsupported game version '{any}', the script will exit. Contact the script author for support.",
                .{version},
                0,
            ) catch unreachable;
            defer allocator.free(text);
            log.err("{s}", .{text});
            _ = root.MessageBoxA(null, text, "Error", .{
                .icon_type = .stop,
            });
            return;
        },
    };

    log.debug("Setting up global pointers with offsets:", .{});
    log.debug("\tiSPInitBitset  = {d}", .{g_offset.iSPInitBitset});
    log.debug("\tvBHCheckpoints = {d}", .{g_offset.vBHCheckpoints});
    log.debug("\tiBHPathIndexes = {d}", .{g_offset.iBHPathIndexes});
    log.debug("\tsBHPath        = {d}", .{g_offset.sBHPath});

    g = .{
        // Get current Single Player bitset
        .iSPInitBitset = @ptrCast(try Hook.getGlobalPtr(g_offset.iSPInitBitset)),
        // Get current Beast Hunt checkpoints
        .vBHCheckpoints = @ptrCast(try Hook.getGlobalPtr(g_offset.vBHCheckpoints)),
        // Get current Beast Hunt path indexes
        .iBHPathIndexes = @ptrCast(try Hook.getGlobalPtr(g_offset.iBHPathIndexes)),
        // Direction flags occupy the matrix between the path indexes and the path nodes.
        .reversePath = @ptrCast(try Hook.getGlobalPtr(g_offset.iBHPathIndexes + CHECKPOINT_MATRIX_SLOTS)),
        // Get current Beast Hunt path nodes
        .sBHPath = @ptrCast(try Hook.getGlobalPtr(g_offset.sBHPath)),
    };

    log.debug("Global pointers initialized successfully", .{});

    if (gameVersion == .VER_1_0_3095_0) {
        cursorReader.threads = scriptCursor.findThreadArray();
        if (cursorReader.threads == null) {
            log.warn("Could not locate the game script table. Using proximity-based route tracking.", .{});
        }
    }
    if (shortRoute.enabled()) {
        if (gameVersion == .VER_1_0_3095_0 and cursorReader.threads != null) {
            useShortRoute = true;
        } else {
            log.warn("ShortRoute requires native target tracking on GTA V Legacy 1.0.3095.0", .{});
        }
    }
    defer restoreRouteChoices();
    resetHuntTracking();

    // Print globals for debugging
    log.debug("Dumping globals for debugging...", .{});
    dumpGlobals();

    log.debug("Entering main update loop", .{});
    while (true) {
        try update();
        try Hook.wait(0);
    }
}

var cursorReader = scriptCursor.Reader{};
var routeProgress = route.Progress{};
var lastTarget: ?route.Target = null;
var useShortRoute = false;
var shortRouteChoice: ?shortRoute.Choice = null;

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
    const playerPos = try Natives.Entity.getEntityCoords(playerPed, w.TRUE);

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
        playerModel != Joaat.atStringHash(u32, "IG_ORLEANS"))
    {
        resetHuntTracking();
        return;
    }

    // Check if player ped exists and control is on (e.g. not in a cutscene)
    if (try Natives.Entity.doesEntityExist(playerPed) == w.FALSE or
        try Natives.Player.isPlayerControlOn(player) == w.FALSE)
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

    const current = g.iSPInitBitset.BEAST_CURRENT_CHECKPOINT;
    const next = g.iSPInitBitset.BEAST_NEXT_CHECKPOINT;
    if (current >= CHECKPOINT_COUNT or next >= CHECKPOINT_COUNT or current == next) return;

    const path_index = g.iBHPathIndexes.data[current].data[next];
    if (path_index < 0 or path_index >= MAX_PATH_COUNT) return;
    const path = g.sBHPath.data[@intCast(path_index)];
    if (path.length > NODES_PER_PATH) return;
    const length: usize = @intCast(path.length);
    const reverse = g.reversePath.data[current].data[next] != 0;
    if (routeProgress.begin(current, next, reverse)) {
        restoreRouteChoices();
        lastTarget = null;
        log.info("Route {d} -> {d}: {s} ({d} intermediate nodes)", .{
            current, next, if (reverse) "reverse" else "forward", length,
        });
    }

    const target = if (cursorReader.threads != null) native: {
        const local = cursorReader.get(Joaat.atStringHash(u32, "player_controller")) orelse return;
        break :native route.fromCursor(local, length, reverse) orelse return;
    } else try proximityTarget(playerPos, path.nodes[0..length]);
    if (useShortRoute and lastTarget == null) prepareRouteChoice(current, next);
    if (lastTarget == null or !std.meta.eql(lastTarget.?, target)) {
        lastTarget = target;
        switch (target) {
            .previous_clue => log.info("Guide target: previous clue {d}", .{current}),
            .node => |index| log.info("Guide target: intermediate node {d}", .{index}),
            .next_clue => log.info("Guide target: next clue {d}", .{next}),
        }
    }

    const destination = switch (target) {
        .previous_clue => g.vBHCheckpoints.data[current],
        .node => |index| path.nodes[index],
        .next_clue => g.vBHCheckpoints.data[next],
    };
    const orange = target == .next_clue;
    const red: c_int = if (orange) 255 else 0;
    const green: c_int = if (orange) 127 else 255;
    const blue: c_int = if (orange) 0 else 255;
    const radius: f32 = if (target == .node) PATH_NODE_MARKER_RADIUS else CLUE_MARKER_RADIUS;
    try Natives.Graphics.drawLine(playerPos, destination, red, green, blue, 255);
    try Natives.Graphics.drawMarkerSphere(destination, radius, red, green, blue, 1.0 / 3.0);
}

fn proximityTarget(playerPos: Types.Vector3, nodes: []const Types.Vector3) Hook.Error!route.Target {
    const index = routeProgress.nextNode(nodes.len) orelse return .next_clue;
    if (try Natives.Builtin.vdist2(playerPos, nodes[index]) < PATH_NODE_RADIUS * PATH_NODE_RADIUS) {
        routeProgress.visited += 1;
    }
    return .{ .node = index };
}

fn prepareRouteChoice(current: u4, target: u4) void {
    if (g.iBHPathIndexes.size != CHECKPOINT_COUNT) return;
    var graph: shortRoute.Graph = undefined;
    for (g.iBHPathIndexes.data, &graph) |row, *paths| {
        if (row.size != CHECKPOINT_COUNT) return;
        paths.* = row.data;
    }
    const next = shortRoute.nextHop(&graph, current, target) orelse return;
    // Leave the active leg intact. The game selects and initializes the next one.
    shortRouteChoice = shortRoute.Choice.apply(&g.iBHPathIndexes.data[target].data, target, next);
    log.info("Short hunt: after checkpoint {d}, the game can choose checkpoint {d}", .{ target, next });
}

fn restoreRouteChoices() void {
    if (shortRouteChoice) |choice| {
        choice.restore(&g.iBHPathIndexes.data[choice.target].data);
        shortRouteChoice = null;
    }
}

fn resetHuntTracking() void {
    restoreRouteChoices();
    routeProgress = .{};
    lastTarget = null;

    // Reset call made state
    if (g.iSPInitBitset.BEAST_CALL_MADE) {
        g.iSPInitBitset.BEAST_CALL_MADE = false;
    }
}

fn dumpGlobals() void {
    const dumpSPInitBitset = true;
    const dumpBHCheckpoints = true;
    const dumpBHPathIndexes = true;
    const dumpBHPath = true;
    std.debug.print("g = {{\n", .{});
    if (dumpSPInitBitset) {
        std.debug.print("  iSPInitBitset: {{\n", .{});
        std.debug.print("    INSTALL_SCREEN_FINISHED: {any},\n", .{g.iSPInitBitset.INSTALL_SCREEN_FINISHED});
        std.debug.print("    TITLE_SEQUENCE_DISPLAYED: {any},\n", .{g.iSPInitBitset.TITLE_SEQUENCE_DISPLAYED});
        std.debug.print("    TURN_ON_LOST_BIKER_GROUP: {any},\n", .{g.iSPInitBitset.TURN_ON_LOST_BIKER_GROUP});
        std.debug.print("    RESTORE_SLEEP_MODE: {any},\n", .{g.iSPInitBitset.RESTORE_SLEEP_MODE});
        std.debug.print("    LOADED_DIRECTLY_INTO_MISSION: {any},\n", .{g.iSPInitBitset.LOADED_DIRECTLY_INTO_MISSION});
        std.debug.print("    UNLOCK_SHINE_A_LIGHT: {any},\n", .{g.iSPInitBitset.UNLOCK_SHINE_A_LIGHT});
        std.debug.print("    SHRINK_SESSION_ATTENDED: {any},\n", .{g.iSPInitBitset.SHRINK_SESSION_ATTENDED});
        std.debug.print("    BEAST_PEYOTES_COLLECTED: {any},\n", .{g.iSPInitBitset.BEAST_PEYOTES_COLLECTED});
        std.debug.print("    BEAST_HUNT_COMPLETED: {any},\n", .{g.iSPInitBitset.BEAST_HUNT_COMPLETED});
        std.debug.print("    BEAST_FIGHT_FAILED: {any},\n", .{g.iSPInitBitset.BEAST_FIGHT_FAILED});
        std.debug.print("    BEAST_KILLED_AND_UNLOCKED: {any},\n", .{g.iSPInitBitset.BEAST_KILLED_AND_UNLOCKED});
        std.debug.print("    BEAST_LAST_PEYOTE_DAY: {any},\n", .{g.iSPInitBitset.BEAST_LAST_PEYOTE_DAY});
        std.debug.print("    BEAST_CURRENT_CHECKPOINT: {any},\n", .{g.iSPInitBitset.BEAST_CURRENT_CHECKPOINT});
        std.debug.print("    BEAST_NEXT_CHECKPOINT: {any},\n", .{g.iSPInitBitset.BEAST_NEXT_CHECKPOINT});
        std.debug.print("    BEAST_CALL_MADE: {any},\n", .{g.iSPInitBitset.BEAST_CALL_MADE});
        std.debug.print("  }},\n", .{});
    }
    if (dumpBHCheckpoints) {
        std.debug.print("  vBHCheckpoints: {{\n", .{});
        std.debug.print("    size: {any},\n", .{g.vBHCheckpoints.size});
        std.debug.print("    data: {{\n", .{});
        for (g.vBHCheckpoints.data, 0..) |checkpoint, i| {
            std.debug.print("      {d:2}: ({d:>8.3}, {d:>8.3}, {d:>7.4}),\n", .{
                i,
                checkpoint.x,
                checkpoint.y,
                checkpoint.z,
            });
        }
        std.debug.print("    }},\n", .{});
        std.debug.print("  }},\n", .{});
    }
    if (dumpBHPathIndexes) {
        std.debug.print("  iBHPathIndexes: {{\n", .{});
        std.debug.print("    size: {any}\n", .{g.iBHPathIndexes.size});
        std.debug.print("    data: {{", .{});
        for (g.iBHPathIndexes.data[0].data, 0..) |_, i| {
            std.debug.print("{d:4} ", .{i});
        }
        std.debug.print("\n", .{});
        for (g.iBHPathIndexes.data, 0..) |checkpoint, i| {
            std.debug.print("      {d:2}: [ ", .{i});
            for (checkpoint.data) |pathIndex| {
                if (@as(i32, @truncate(pathIndex)) == -1) {
                    std.debug.print("  ?, ", .{});
                } else {
                    std.debug.print("{d:3}, ", .{
                        @as(i32, @truncate(pathIndex)),
                    });
                }
            }
            std.debug.print("], ({d})\n", .{checkpoint.size});
        }
        std.debug.print("    }},\n", .{});
        std.debug.print("  }},\n", .{});
    }
    if (dumpBHPath) {
        std.debug.print("  sBHPath: {{ ", .{});
        std.debug.print("size: {any}\n", .{g.sBHPath.size});
        std.debug.print("    data: [\n", .{});
        for (g.sBHPath.data, 0..) |path, i| {
            if (path.length == 0) {
                continue; // Skip empty paths
            }

            std.debug.print("      {d}: {{ ", .{i});
            std.debug.print("length: {d}, ", .{path.length});
            std.debug.print("size: {d}\n", .{path.size});
            std.debug.print("        nodes: [\n", .{});
            for (0..path.length) |j| {
                const node = path.nodes[j];
                std.debug.print("          {d}: ({d:>8.3}, {d:>8.3}, {d:>7.3}),\n", .{
                    j,
                    node.x,
                    node.y,
                    node.z,
                });
            }
            std.debug.print("        ],\n", .{});
            std.debug.print("      }},\n", .{});
        }
        std.debug.print("    ],\n", .{});
        std.debug.print("  }},\n", .{});
    }
    std.debug.print("}};\n", .{});
}

test "script" {
    const testing = std.testing;

    testing.refAllDeclsRecursive(@This());
}
