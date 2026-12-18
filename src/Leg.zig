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

/// Distance within which the mod counts the start checkpoint as reached.
/// The game counts it once the player came this close with the checkpoint's hint object on screen.
/// The mod cannot see what is on screen, so it counts the start on distance alone and the player has to look at the hint for the game to agree.
pub const START_RADIUS = 5.0;
/// Distance within which the game counts a path node as reached.
pub const PATH_NODE_RADIUS = 17.0;
/// Distance within which the game counts a checkpoint as reached once the player found its hint.
pub const CHECKPOINT_RADIUS = 35.0;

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

/// What the player has to reach next on a leg.
pub const Target = union(enum) {
    /// Checkpoint the leg starts at.
    start,
    /// Path node at this position in walking order.
    node: usize,
    /// Checkpoint the leg ends at, after all path nodes.
    end,

    /// Whether the target is one of the leg's checkpoints rather than a path node.
    pub fn isCheckpoint(target: Target) bool {
        return target != .node;
    }

    /// Whether the player reached the target.
    /// Never true for the end checkpoint: the game detects that one itself, and `Progress.enter` follows it to the next leg.
    pub fn reachedAt(
        target: Target,
        /// Squared distance from the player to the target.
        dist2: f32,
    ) bool {
        const radius: f32 = switch (target) {
            .start => START_RADIUS,
            .node => PATH_NODE_RADIUS,
            .end => return false,
        };
        return dist2 < radius * radius;
    }
};

test "Target.reachedAt" {
    const testing = std.testing;

    try testing.expect(Target.reachedAt(.start, 4.9 * 4.9));
    try testing.expect(!Target.reachedAt(.start, 5.0 * 5.0));
    try testing.expect(!Target.reachedAt(.start, 6.0 * 6.0));

    try testing.expect(Target.reachedAt(.{ .node = 0 }, 16.9 * 16.9));
    try testing.expect(!Target.reachedAt(.{ .node = 2 }, 17.0 * 17.0));

    try testing.expect(!Target.reachedAt(.end, 0.0));
}

/// How far the player got along the current leg.
pub const Progress = struct {
    /// Leg being walked, null before the first one.
    leg: ?Leg = null,
    /// Number of nodes in the path of the leg being walked.
    len: usize = 0,
    /// Position of the current target along the leg.
    /// 0 is the start checkpoint, 1 to the path length are the path nodes in walking order, and one past them is the end checkpoint.
    step: usize = 0,

    /// Makes `next` the current leg, restarting progress if it or its path length differs from the leg being walked.
    /// Restarting on a new length keeps `step` within the path, which `target` and `advance` rely on.
    pub fn enter(
        self: *Progress,
        /// Leg to walk.
        next: Leg,
        /// Number of nodes in the leg's path.
        len: usize,
    ) void {
        if (self.leg) |current| {
            if (std.meta.eql(current, next) and self.len == len) return;
        }
        self.* = .{ .leg = next, .len = len };
    }

    /// Target the player has to reach next.
    pub fn target(self: Progress) Target {
        std.debug.assert(self.step <= self.len + 1);
        if (self.step == 0) return .start;
        if (self.step <= self.len) return .{ .node = self.step - 1 };
        return .end;
    }

    /// Moves on from the current target, which must be the start checkpoint or a path node.
    pub fn advance(self: *Progress) void {
        std.debug.assert(self.step <= self.len);
        self.step += 1;
    }

    /// Forgets the current leg and its progress.
    pub fn reset(self: *Progress) void {
        self.* = .{};
    }
};

test "Progress restarts when the path length changes" {
    const testing = std.testing;
    const leg: Leg = .{ .from = 2, .to = 5, .reversed = false };

    var progress: Progress = .{};
    progress.enter(leg, 3);
    progress.advance();
    progress.advance();
    progress.advance();
    progress.advance();
    try testing.expectEqual(Target.end, progress.target());

    progress.enter(leg, 3);
    try testing.expectEqual(Target.end, progress.target());

    progress.enter(leg, 1);
    try testing.expectEqual(leg, progress.leg.?);
    try testing.expectEqual(1, progress.len);
    try testing.expectEqual(Target.start, progress.target());
}

test "Progress.target walks the start checkpoint, the nodes, then the end checkpoint" {
    const testing = std.testing;

    var progress: Progress = .{};
    progress.enter(.{ .from = 2, .to = 5, .reversed = false }, 3);

    try testing.expectEqual(Target.start, progress.target());
    progress.advance();
    try testing.expectEqual(Target{ .node = 0 }, progress.target());
    progress.advance();
    try testing.expectEqual(Target{ .node = 1 }, progress.target());
    progress.advance();
    try testing.expectEqual(Target{ .node = 2 }, progress.target());
    progress.advance();
    try testing.expectEqual(Target.end, progress.target());

    progress.enter(.{ .from = 5, .to = 2, .reversed = true }, 1);
    try testing.expectEqual(Target.start, progress.target());
    progress.advance();
    try testing.expectEqual(Target{ .node = 0 }, progress.target());
    progress.advance();
    try testing.expectEqual(Target.end, progress.target());
}

test "Progress restarts when the leg changes" {
    const testing = std.testing;

    const forward: Leg = .{ .from = 2, .to = 5, .reversed = false };
    const backward: Leg = .{ .from = 5, .to = 2, .reversed = true };

    var progress: Progress = .{};

    progress.enter(forward, 4);
    try testing.expectEqual(0, progress.step);
    progress.step = 2;
    progress.enter(forward, 4);
    try testing.expectEqual(2, progress.step);

    progress.enter(backward, 4);
    try testing.expectEqual(backward, progress.leg.?);
    try testing.expectEqual(0, progress.step);
    progress.step = 3;

    progress.enter(forward, 4);
    try testing.expectEqual(forward, progress.leg.?);
    try testing.expectEqual(0, progress.step);

    progress.step = 1;
    progress.reset();
    try testing.expectEqual(null, progress.leg);
    try testing.expectEqual(0, progress.step);
}
