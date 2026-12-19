//! Text and colour of the status line that tells the player which of the drawn lines to follow.
//! It reads no game state, so its tests do not need the game.

const std = @import("std");

const Leg = @import("Leg.zig");

/// What the status line reports.
pub const State = union(enum) {
    /// The game paused the hunt for the vehicle the player is in.
    paused,
    /// The target is the start checkpoint, by its index in the game's checkpoint list.
    start: u4,
    /// The target is a path node.
    node: struct {
        /// Position of the node in walking order, from 1.
        k: usize,
        /// Number of nodes in the path.
        n: usize,
    },
    /// The target is the end checkpoint, by its index in the game's checkpoint list.
    end: u4,
};

/// Text of the status line and the colour to draw it in.
pub const Line = struct {
    /// Text to draw.
    text: [:0]const u8,
    /// Red, green and blue of the text, matching the line it names.
    color: [3]u8,
};

/// Colour of the line and sphere to the start checkpoint or the next path node, and of the status line naming them.
pub const CYAN = [3]u8{ 0, 255, 255 };
/// Colour of the line and marker to the end checkpoint, and of the status line naming it.
pub const ORANGE = [3]u8{ 255, 127, 0 };
/// Colour of the status line while the hunt is paused.
pub const GREY = [3]u8{ 160, 160, 160 };

/// Length of the buffer `format` writes into.
/// The longest text is a path node at the largest `usize` position and length, and the buffer also holds its terminating zero.
pub const BUFFER_LEN = std.fmt.comptimePrint(NODE_FORMAT, .{ std.math.maxInt(usize), std.math.maxInt(usize) }).len + 1;

/// Status line for `state`.
pub fn format(
    /// Buffer the text is written into, which the returned text may point into.
    buf: *[BUFFER_LEN]u8,
    /// What the line reports.
    state: State,
) Line {
    return switch (state) {
        .paused => .{ .text = "Paused in vehicle", .color = GREY },
        .start => |checkpoint| .{ .text = print(buf, START_FORMAT, .{checkpoint}), .color = CYAN },
        .node => |node| .{ .text = print(buf, NODE_FORMAT, .{ node.k, node.n }), .color = CYAN },
        .end => |checkpoint| .{ .text = print(buf, END_FORMAT, .{checkpoint}), .color = ORANGE },
    };
}

test format {
    const testing = std.testing;
    var buf: [BUFFER_LEN]u8 = undefined;

    const start = format(&buf, .{ .start = 3 });
    try testing.expectEqualStrings("Follow cyan: start checkpoint 3", start.text);
    try testing.expectEqual([3]u8{ 0, 255, 255 }, start.color);

    const node = format(&buf, .{ .node = .{ .k = 2, .n = 4 } });
    try testing.expectEqualStrings("Follow cyan: path node 2/4", node.text);
    try testing.expectEqual([3]u8{ 0, 255, 255 }, node.color);

    const end = format(&buf, .{ .end = 10 });
    try testing.expectEqualStrings("Follow orange: checkpoint 10", end.text);
    try testing.expectEqual([3]u8{ 255, 127, 0 }, end.color);

    const paused = format(&buf, .paused);
    try testing.expectEqualStrings("Paused in vehicle", paused.text);
    try testing.expectEqual([3]u8{ 160, 160, 160 }, paused.color);
}

test "format fits the longest text in BUFFER_LEN" {
    const testing = std.testing;
    var buf: [BUFFER_LEN]u8 = undefined;

    const max = std.math.maxInt(usize);
    const line = format(&buf, .{ .node = .{ .k = max, .n = max } });
    try testing.expectEqual(BUFFER_LEN - 1, line.text.len);
    try testing.expectEqual(0, buf[BUFFER_LEN - 1]);
}

/// State the status line shows while the player walks a leg and the hunt runs.
pub fn stateOf(
    /// Target the player has to reach next.
    target: Leg.Target,
    /// Number of nodes in the leg's path.
    len: usize,
    /// Checkpoint the leg starts at.
    from: u4,
    /// Checkpoint the leg ends at.
    to: u4,
) State {
    return switch (target) {
        .start => .{ .start = from },
        .node => |step| .{ .node = .{ .k = step + 1, .n = len } },
        .end => .{ .end = to },
    };
}

test stateOf {
    const testing = std.testing;

    try testing.expectEqual(State{ .start = 5 }, stateOf(.start, 4, 5, 2));
    try testing.expectEqual(State{ .end = 2 }, stateOf(.end, 4, 5, 2));

    // A reversed leg walks its first stored node last, but the line counts nodes in walking order.
    const leg: Leg = .{ .from = 5, .to = 2, .reversed = true };
    var progress: Leg.Progress = .{};
    progress.enter(leg, 4);
    progress.advance();
    try testing.expectEqual(3, leg.nodeIndex(4, 0));
    try testing.expectEqual(
        State{ .node = .{ .k = 1, .n = 4 } },
        stateOf(progress.target(), progress.len, 5, 2),
    );
    progress.advance();
    progress.advance();
    progress.advance();
    try testing.expectEqual(
        State{ .node = .{ .k = 4, .n = 4 } },
        stateOf(progress.target(), progress.len, 5, 2),
    );
}

/// Text of a start checkpoint target.
const START_FORMAT = "Follow cyan: start checkpoint {d}";
/// Text of a path node target, by its position in walking order and the path length.
const NODE_FORMAT = "Follow cyan: path node {d}/{d}";
/// Text of an end checkpoint target.
const END_FORMAT = "Follow orange: checkpoint {d}";

/// Formats `args` into `buf` with a terminating zero.
/// `BUFFER_LEN` fits the longest text `format` produces, so this cannot run out of space.
fn print(
    /// Buffer the text is written into.
    buf: *[BUFFER_LEN]u8,
    /// One of the text formats above.
    comptime fmt: []const u8,
    /// Format arguments.
    args: anytype,
) [:0]const u8 {
    return std.fmt.bufPrintSentinel(buf, fmt, args, 0) catch unreachable;
}
