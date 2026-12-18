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

/// How far the player got along the current leg.
pub const Progress = struct {
    /// Leg being walked, null before the first one.
    leg: ?Leg = null,
    /// Number of nodes reached so far, in walking order.
    reached: usize = 0,

    /// Makes `next` the current leg, restarting progress if it differs from the leg being walked.
    pub fn enter(self: *Progress, next: Leg) void {
        if (self.leg) |current| {
            if (std.meta.eql(current, next)) return;
        }
        self.* = .{ .leg = next };
    }

    /// Forgets the current leg and its progress.
    pub fn reset(self: *Progress) void {
        self.* = .{};
    }
};

test "Progress restarts when the leg changes" {
    const testing = std.testing;

    const forward: Leg = .{ .from = 2, .to = 5, .reversed = false };
    const backward: Leg = .{ .from = 5, .to = 2, .reversed = true };

    var progress: Progress = .{};

    progress.enter(forward);
    try testing.expectEqual(0, progress.reached);
    progress.reached = 2;
    progress.enter(forward);
    try testing.expectEqual(2, progress.reached);

    progress.enter(backward);
    try testing.expectEqual(backward, progress.leg.?);
    try testing.expectEqual(0, progress.reached);
    progress.reached = 3;

    progress.enter(forward);
    try testing.expectEqual(forward, progress.leg.?);
    try testing.expectEqual(0, progress.reached);

    progress.reached = 1;
    progress.reset();
    try testing.expectEqual(null, progress.leg);
    try testing.expectEqual(0, progress.reached);
}
