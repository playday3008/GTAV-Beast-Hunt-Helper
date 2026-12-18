//! Layouts of the script globals the Beast Hunt keeps its state in, and the pointers bound to them.

const std = @import("std");

const ScriptHookZig = @import("ScriptHookZig");
const Hook = ScriptHookZig.Hook;
const Types = ScriptHookZig.Types;

/// Number of path slots in `sBHPath`.
pub const MAX_PATH_COUNT = 64;
/// Number of nodes in each path of `sBHPath`.
pub const NODES_PER_PATH = 4;

/// Global indexes of the Beast Hunt globals for one game version.
pub const Offsets = struct {
    iSPInitBitset: c_int,
    vBHCheckpoints: c_int,
    iBHPathIndexes: c_int,
    sBHPath: c_int,
};

/// Pointers to the Beast Hunt globals in the running game.
pub const Globals = struct {
    iSPInitBitset: *SPInitBitset,
    vBHCheckpoints: *Checkpoints,
    iBHPathIndexes: *CheckpointMatrix,
    sBHPath: *Paths,

    /// Resolves the global at each of `offsets`.
    pub fn bind(offsets: Offsets) Hook.Error!Globals {
        const getGlobalPtr = try Hook.getGlobalPtr.resolve();
        return .{
            // Get current Single Player bitset
            .iSPInitBitset = @ptrCast(getGlobalPtr(offsets.iSPInitBitset)),
            // Get current Beast Hunt checkpoints
            .vBHCheckpoints = @ptrCast(getGlobalPtr(offsets.vBHCheckpoints)),
            // Get current Beast Hunt path indexes
            .iBHPathIndexes = @ptrCast(getGlobalPtr(offsets.iBHPathIndexes)),
            // Get current Beast Hunt path nodes
            .sBHPath = @ptrCast(getGlobalPtr(offsets.sBHPath)),
        };
    }

    /// One of the globals in `Globals`, for choosing what `dump` prints.
    pub const Field = std.meta.FieldEnum(Globals);

    /// Prints the chosen globals to stderr for debugging.
    pub fn dump(
        self: Globals,
        /// Globals to print, in field order.
        fields: std.EnumSet(Field),
    ) void {
        std.debug.print("g = {{\n", .{});
        if (fields.contains(.iSPInitBitset)) {
            std.debug.print("  iSPInitBitset: {{\n", .{});
            std.debug.print("    INSTALL_SCREEN_FINISHED: {any},\n", .{self.iSPInitBitset.INSTALL_SCREEN_FINISHED});
            std.debug.print("    TITLE_SEQUENCE_DISPLAYED: {any},\n", .{self.iSPInitBitset.TITLE_SEQUENCE_DISPLAYED});
            std.debug.print("    TURN_ON_LOST_BIKER_GROUP: {any},\n", .{self.iSPInitBitset.TURN_ON_LOST_BIKER_GROUP});
            std.debug.print("    RESTORE_SLEEP_MODE: {any},\n", .{self.iSPInitBitset.RESTORE_SLEEP_MODE});
            std.debug.print("    LOADED_DIRECTLY_INTO_MISSION: {any},\n", .{self.iSPInitBitset.LOADED_DIRECTLY_INTO_MISSION});
            std.debug.print("    UNLOCK_SHINE_A_LIGHT: {any},\n", .{self.iSPInitBitset.UNLOCK_SHINE_A_LIGHT});
            std.debug.print("    SHRINK_SESSION_ATTENDED: {any},\n", .{self.iSPInitBitset.SHRINK_SESSION_ATTENDED});
            std.debug.print("    BEAST_PEYOTES_COLLECTED: {any},\n", .{self.iSPInitBitset.BEAST_PEYOTES_COLLECTED});
            std.debug.print("    BEAST_HUNT_COMPLETED: {any},\n", .{self.iSPInitBitset.BEAST_HUNT_COMPLETED});
            std.debug.print("    BEAST_FIGHT_FAILED: {any},\n", .{self.iSPInitBitset.BEAST_FIGHT_FAILED});
            std.debug.print("    BEAST_KILLED_AND_UNLOCKED: {any},\n", .{self.iSPInitBitset.BEAST_KILLED_AND_UNLOCKED});
            std.debug.print("    BEAST_LAST_PEYOTE_DAY: {any},\n", .{self.iSPInitBitset.BEAST_LAST_PEYOTE_DAY});
            std.debug.print("    BEAST_CURRENT_CHECKPOINT: {any},\n", .{self.iSPInitBitset.BEAST_CURRENT_CHECKPOINT});
            std.debug.print("    BEAST_NEXT_CHECKPOINT: {any},\n", .{self.iSPInitBitset.BEAST_NEXT_CHECKPOINT});
            std.debug.print("    BEAST_CALL_MADE: {any},\n", .{self.iSPInitBitset.BEAST_CALL_MADE});
            std.debug.print("  }},\n", .{});
        }
        if (fields.contains(.vBHCheckpoints)) {
            std.debug.print("  vBHCheckpoints: {{\n", .{});
            std.debug.print("    size: {any},\n", .{self.vBHCheckpoints.size});
            std.debug.print("    data: {{\n", .{});
            for (self.vBHCheckpoints.data, 0..) |checkpoint, i| {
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
        if (fields.contains(.iBHPathIndexes)) {
            std.debug.print("  iBHPathIndexes: {{\n", .{});
            std.debug.print("    size: {any}\n", .{self.iBHPathIndexes.size});
            std.debug.print("    data: {{", .{});
            for (self.iBHPathIndexes.data[0].data, 0..) |_, i| {
                std.debug.print("{d:4} ", .{i});
            }
            std.debug.print("\n", .{});
            for (self.iBHPathIndexes.data, 0..) |checkpoint, i| {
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
        if (fields.contains(.sBHPath)) {
            std.debug.print("  sBHPath: {{ ", .{});
            std.debug.print("size: {any}\n", .{self.sBHPath.size});
            std.debug.print("    data: [\n", .{});
            for (self.sBHPath.data, 0..) |path, i| {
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
};

/// Single Player init bitset, `iSPInitBitset`.
const SPInitBitset = packed struct(u64) {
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
};

/// Number of Beast Hunt checkpoints.
const CHECKPOINT_COUNT = 11;

/// Beast Hunt checkpoint positions, `vBHCheckpoints`.
const Checkpoints = extern struct {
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
};

/// Index into `Paths` for each pair of checkpoints, `iBHPathIndexes`.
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

/// Path nodes between checkpoints, `sBHPath`.
const Paths = extern struct {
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
};
