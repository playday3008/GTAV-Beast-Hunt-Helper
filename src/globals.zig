//! Layouts of the script globals the Beast Hunt keeps its state in, and the pointers bound to them.

const std = @import("std");

const ScriptHookZig = @import("ScriptHookZig");
const Hook = ScriptHookZig.Hook;
const Types = ScriptHookZig.Types;

/// Number of Beast Hunt checkpoints.
pub const CHECKPOINT_COUNT = 11;
/// Number of path slots in `sBHPath`.
pub const MAX_PATH_COUNT = 64;
/// Number of nodes in each path of `sBHPath`.
pub const NODES_PER_PATH = 4;
/// Global slots that `iBHPathIndexes` and `bBHPathReversed` each take, so the distance from either to the global after it.
pub const CHECKPOINT_MATRIX_SLOTS = @sizeOf(CheckpointMatrix) / @sizeOf(u64);

comptime {
    if (CHECKPOINT_MATRIX_SLOTS != 133) {
        @compileError(std.fmt.comptimePrint("CheckpointMatrix takes {d} global slots, expected 133", .{CHECKPOINT_MATRIX_SLOTS}));
    }
}

/// Global indexes of the Beast Hunt globals for one game version.
pub const Offsets = struct {
    /// Global index of the single-player bitset, see `Globals.iSPInitBitset`.
    iSPInitBitset: c_int,
    /// Global index of the checkpoint positions, see `Globals.vBHCheckpoints`.
    vBHCheckpoints: c_int,
    /// Global index of the path index matrix, see `Globals.iBHPathIndexes`.
    iBHPathIndexes: c_int,
    /// Global index of the path direction matrix, see `Globals.bBHPathReversed`.
    bBHPathReversed: c_int,
    /// Global index of the path slots, see `Globals.sBHPath`.
    sBHPath: c_int,
};

/// Pointers to the Beast Hunt globals in the running game.
/// The mod only reads these globals, so every pointer is const.
pub const Globals = struct {
    /// Single-player bitset saved with the game.
    /// It holds the Beast Hunt flags, the last peyote day and the current and next checkpoint.
    iSPInitBitset: *const SPInitBitset,
    /// Positions of the `CHECKPOINT_COUNT` Beast Hunt checkpoints.
    vBHCheckpoints: *const Checkpoints,
    /// Index into `sBHPath` of the path between each pair of checkpoints, -1 where there is none.
    iBHPathIndexes: *const CheckpointMatrix,
    /// Nonzero for each pair of checkpoints that walks its path from the last node to the first.
    /// The game keeps this matrix right after `iBHPathIndexes`.
    bBHPathReversed: *const CheckpointMatrix,
    /// Path slots, each with its number of nodes and up to `NODES_PER_PATH` nodes.
    /// The game stores each path once, from the lower checkpoint to the higher one.
    sBHPath: *const Paths,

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
            // Get current Beast Hunt path directions
            .bBHPathReversed = @ptrCast(getGlobalPtr(offsets.bBHPathReversed)),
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
            inline for (@typeInfo(SPInitBitset).@"struct".fields) |field| {
                // `_` is padding, not a flag.
                if (comptime std.mem.eql(u8, field.name, "_")) continue;
                std.debug.print("    " ++ field.name ++ ": {any},\n", .{@field(self.iSPInitBitset, field.name)});
            }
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
        if (fields.contains(.bBHPathReversed)) {
            std.debug.print("  bBHPathReversed: {{\n", .{});
            std.debug.print("    size: {any}\n", .{self.bBHPathReversed.size});
            std.debug.print("    data: {{", .{});
            for (self.bBHPathReversed.data[0].data, 0..) |_, i| {
                std.debug.print("{d:4} ", .{i});
            }
            std.debug.print("\n", .{});
            for (self.bBHPathReversed.data, 0..) |checkpoint, i| {
                std.debug.print("      {d:2}: [ ", .{i});
                for (checkpoint.data) |reversed| {
                    std.debug.print("{d:3}, ", .{
                        @as(i32, @truncate(reversed)),
                    });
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
                // Script ints only use the low 32 bits of a global slot, and a corrupt length must not index past the nodes
                const pathLength: i32 = @bitCast(@as(u32, @truncate(path.length)));
                const length: usize = @intCast(std.math.clamp(pathLength, 0, NODES_PER_PATH));
                for (0..length) |j| {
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

/// One script int for each pair of checkpoints, indexed as `data[from].data[to]`: the index into `Paths` in `iBHPathIndexes`, the direction flag in `bBHPathReversed`.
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
