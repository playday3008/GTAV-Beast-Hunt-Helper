//! A Beast Hunt path walked from one checkpoint to another, and the route logic for walking it.
//! It reads no game state, so its tests do not need the game.

const std = @import("std");

const Leg = @This();

/// Checkpoint the leg starts at.
from: usize,
/// Checkpoint the leg ends at.
to: usize,
/// Whether the path is walked from its last stored node to its first.
reversed: bool,

/// Index into the path's stored nodes of the `step`-th node walked.
pub fn nodeIndex(
    leg: Leg,
    /// Number of nodes in the path.
    len: usize,
    /// Position of the node in walking order, below `len`.
    step: usize,
) usize {
    std.debug.assert(step < len);
    return if (leg.reversed) len - 1 - step else step;
}

test nodeIndex {
    const testing = std.testing;

    const forward: Leg = .{ .from = 2, .to = 5, .reversed = false };
    const backward: Leg = .{ .from = 5, .to = 2, .reversed = true };

    for (0..4) |step| {
        try testing.expectEqual(step, forward.nodeIndex(4, step));
    }
    for ([_]usize{ 3, 2, 1, 0 }, 0..) |expected, step| {
        try testing.expectEqual(expected, backward.nodeIndex(4, step));
    }

    try testing.expectEqual(0, forward.nodeIndex(1, 0));
    try testing.expectEqual(0, backward.nodeIndex(1, 0));
}
