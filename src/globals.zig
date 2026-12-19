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

    /// Resolves the global at each of `offsets`, or returns null if ScriptHookV returns no global for any of them.
    pub fn bind(offsets: Offsets) Hook.Error!?Globals {
        const getGlobalPtr = try Hook.getGlobalPtr.resolve();
        return .{
            // Get current Single Player bitset
            .iSPInitBitset = @ptrCast(getGlobalPtr(offsets.iSPInitBitset) orelse return null),
            // Get current Beast Hunt checkpoints
            .vBHCheckpoints = @ptrCast(getGlobalPtr(offsets.vBHCheckpoints) orelse return null),
            // Get current Beast Hunt path indexes
            .iBHPathIndexes = @ptrCast(getGlobalPtr(offsets.iBHPathIndexes) orelse return null),
            // Get current Beast Hunt path directions
            .bBHPathReversed = @ptrCast(getGlobalPtr(offsets.bBHPathReversed) orelse return null),
            // Get current Beast Hunt path nodes
            .sBHPath = @ptrCast(getGlobalPtr(offsets.sBHPath) orelse return null),
        };
    }

    /// True if the array size headers the game stores in front of each array match the expected lengths, which tells offsets of another build that clearly do not fit.
    pub fn layoutMatches(self: Globals) bool {
        if (self.vBHCheckpoints.size != CHECKPOINT_COUNT) return false;
        for ([_]*const CheckpointMatrix{ self.iBHPathIndexes, self.bBHPathReversed }) |matrix| {
            if (matrix.size != CHECKPOINT_COUNT) return false;
            for (&matrix.data) |*row| {
                if (row.size != CHECKPOINT_COUNT) return false;
            }
        }
        if (self.sBHPath.size != MAX_PATH_COUNT) return false;
        for (&self.sBHPath.data) |*path| {
            if (path.size != NODES_PER_PATH) return false;
        }
        return true;
    }

    test layoutMatches {
        const testing = std.testing;
        const Fixture = struct {
            vBHCheckpoints: Checkpoints,
            iBHPathIndexes: CheckpointMatrix,
            bBHPathReversed: CheckpointMatrix,
            sBHPath: Paths,

            const no_flags: SPInitBitset = @bitCast(@as(u64, 0));

            /// Arrays with every size header right.
            fn init() @This() {
                var fixture: @This() = .{
                    .vBHCheckpoints = std.mem.zeroes(Checkpoints),
                    .iBHPathIndexes = std.mem.zeroes(CheckpointMatrix),
                    .bBHPathReversed = std.mem.zeroes(CheckpointMatrix),
                    .sBHPath = std.mem.zeroes(Paths),
                };
                fixture.vBHCheckpoints.size = CHECKPOINT_COUNT;
                for ([_]*CheckpointMatrix{ &fixture.iBHPathIndexes, &fixture.bBHPathReversed }) |matrix| {
                    matrix.size = CHECKPOINT_COUNT;
                    for (&matrix.data) |*row| row.size = CHECKPOINT_COUNT;
                }
                fixture.sBHPath.size = MAX_PATH_COUNT;
                for (&fixture.sBHPath.data) |*path| path.size = NODES_PER_PATH;
                return fixture;
            }

            fn globals(fixture: *const @This()) Globals {
                return .{
                    .iSPInitBitset = &no_flags,
                    .vBHCheckpoints = &fixture.vBHCheckpoints,
                    .iBHPathIndexes = &fixture.iBHPathIndexes,
                    .bBHPathReversed = &fixture.bBHPathReversed,
                    .sBHPath = &fixture.sBHPath,
                };
            }
        };

        const right: Fixture = .init();
        try testing.expect(right.globals().layoutMatches());

        var checkpoints: Fixture = .init();
        checkpoints.vBHCheckpoints.size = 12;
        try testing.expect(!checkpoints.globals().layoutMatches());

        var row: Fixture = .init();
        row.bBHPathReversed.data[4].size = 10;
        try testing.expect(!row.globals().layoutMatches());

        var path: Fixture = .init();
        path.sBHPath.data[63].size = 3;
        try testing.expect(!path.globals().layoutMatches());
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

/// Finds the single-player bitset near `vBHCheckpoints` and returns its global index, or null unless exactly one global fits.
/// The game saves the bitset in a struct right after five fixed-size `int[3]` arrays and right before another one.
/// Every script array keeps its size in the slot before its first element, so six slots at fixed distances around the bitset hold 3, a pattern that marks the bitset and nothing else in the searched window.
/// No script sets a bit above 22 of the bitset, so a global with a higher bit set is not taken for it.
/// It fails closed: without exactly one match it returns null rather than a guess.
pub fn findSPInitBitset(
    /// Global index of `vBHCheckpoints`, whose layout already matched.
    vBHCheckpoints: c_int,
) Hook.Error!?c_int {
    const getGlobalPtr = try Hook.getGlobalPtr.resolve();
    const firstCandidate = vBHCheckpoints + SP_INIT_BITSET_MIN_DELTA;
    var cells: [SP_INIT_BITSET_WINDOW_LEN]?u64 = undefined;
    for (&cells, 0..) |*cell, i| {
        const global = firstCandidate - SP_INIT_BITSET_CELLS_BEFORE + @as(c_int, @intCast(i));
        cell.* = if (getGlobalPtr(global)) |ptr| ptr.* else null;
    }
    const position = matchSPInitBitset(&cells) orelse return null;
    return firstCandidate + @as(c_int, @intCast(position));
}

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

/// Smallest distance from `vBHCheckpoints` at which `findSPInitBitset` looks for the single-player bitset.
const SP_INIT_BITSET_MIN_DELTA = 13250;
/// Largest distance from `vBHCheckpoints` at which `findSPInitBitset` looks for the single-player bitset.
const SP_INIT_BITSET_MAX_DELTA = 13400;
/// Distances from the single-player bitset to the size headers of the `int[3]` arrays around it, in ascending order.
const SP_INIT_BITSET_HEADER_OFFSETS = [_]comptime_int{ -25, -21, -17, -13, -9, 1 };
/// Size header value of the `int[3]` arrays around the single-player bitset.
const SP_INIT_BITSET_HEADER_VALUE = 3;
/// Bits 23..63 of the single-player bitset, which no script ever sets.
const SP_INIT_BITSET_UNUSED_BITS: u64 = ~@as(u64, 0) << 23;
/// Number of candidate positions for the single-player bitset, both ends of the window included.
const SP_INIT_BITSET_CANDIDATES = SP_INIT_BITSET_MAX_DELTA - SP_INIT_BITSET_MIN_DELTA + 1;
/// Number of globals `findSPInitBitset` reads before the first candidate, down to its first header.
const SP_INIT_BITSET_CELLS_BEFORE = -SP_INIT_BITSET_HEADER_OFFSETS[0];
/// Number of globals `findSPInitBitset` reads: every candidate plus the headers before the first one and after the last one.
const SP_INIT_BITSET_WINDOW_LEN = SP_INIT_BITSET_CELLS_BEFORE + SP_INIT_BITSET_CANDIDATES + SP_INIT_BITSET_HEADER_OFFSETS[SP_INIT_BITSET_HEADER_OFFSETS.len - 1];

/// Returns the window position of the only candidate with every header around it and bits 23..63 clear, or null if no candidate or more than one has.
/// Window position `p` stands for the global `vBHCheckpoints + SP_INIT_BITSET_MIN_DELTA + p`.
fn matchSPInitBitset(
    /// Globals from `vBHCheckpoints + SP_INIT_BITSET_MIN_DELTA + SP_INIT_BITSET_HEADER_OFFSETS[0]` on, `SP_INIT_BITSET_WINDOW_LEN` of them, null where a global could not be read.
    cells: []const ?u64,
) ?usize {
    std.debug.assert(cells.len == SP_INIT_BITSET_WINDOW_LEN);
    var found: ?usize = null;
    candidates: for (0..SP_INIT_BITSET_CANDIDATES) |position| {
        inline for (SP_INIT_BITSET_HEADER_OFFSETS) |offset| {
            const header = cells[position + (SP_INIT_BITSET_CELLS_BEFORE + offset)] orelse continue :candidates;
            if (header != SP_INIT_BITSET_HEADER_VALUE) continue :candidates;
        }
        const value = cells[position + SP_INIT_BITSET_CELLS_BEFORE] orelse continue;
        if (value & SP_INIT_BITSET_UNUSED_BITS != 0) continue;
        if (found != null) return null;
        found = position;
    }
    return found;
}

test matchSPInitBitset {
    const testing = std.testing;
    const Window = struct {
        cells: [SP_INIT_BITSET_WINDOW_LEN]?u64 = @splat(0),

        /// Sets every header around the candidate at window position `position`.
        fn mark(window: *@This(), position: usize) void {
            inline for (SP_INIT_BITSET_HEADER_OFFSETS) |offset| {
                window.cells[position + (SP_INIT_BITSET_CELLS_BEFORE + offset)] = SP_INIT_BITSET_HEADER_VALUE;
            }
        }

        /// Cell of the candidate at window position `position`.
        fn candidate(window: *@This(), position: usize) *?u64 {
            return &window.cells[position + SP_INIT_BITSET_CELLS_BEFORE];
        }
    };
    // Window position of the bitset at the distance from `vBHCheckpoints` that Legacy 3889 and Enhanced 1158 use
    const latest = 13303 - SP_INIT_BITSET_MIN_DELTA;

    var unique: Window = .{};
    unique.mark(latest);
    try testing.expectEqual(latest, matchSPInitBitset(&unique.cells));

    var shifted: Window = .{};
    shifted.mark(latest + 2);
    try testing.expectEqual(latest + 2, matchSPInitBitset(&shifted.cells));

    const none: Window = .{};
    try testing.expectEqual(null, matchSPInitBitset(&none.cells));

    var two: Window = .{};
    two.mark(latest);
    two.mark(latest + 40);
    try testing.expectEqual(null, matchSPInitBitset(&two.cells));

    var highBit: Window = .{};
    highBit.mark(latest);
    highBit.candidate(latest).* = 1 << 23;
    try testing.expectEqual(null, matchSPInitBitset(&highBit.cells));

    var missingHeader: Window = .{};
    missingHeader.mark(latest);
    missingHeader.candidate(latest + 1).* = null;
    try testing.expectEqual(null, matchSPInitBitset(&missingHeader.cells));
}
