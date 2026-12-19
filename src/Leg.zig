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
    /// Squared distance from the current target past which the player strays from the leg.
    /// Null until `track` sees the distance to a new target.
    limit: ?f32 = null,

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
        self.limit = null;
    }

    /// Goes back to the start checkpoint of the current leg.
    pub fn restart(self: *Progress) void {
        self.* = .{ .leg = self.leg, .len = self.len };
    }

    /// Applies the game's rule for straying from the leg to one frame of play while the hunt runs.
    /// The first frame at a target sets the limit 70 m past the target's distance, but at least 105 m.
    /// The game shrinks it the same way only when the beast calls.
    /// Past the limit, the game restarts the leg, unless the target is the start checkpoint, where it only sets the limit anew.
    /// Returns the squared limit the player strayed past when that restarted the leg, else null.
    pub fn track(
        self: *Progress,
        /// Squared distance from the player to the current target.
        dist2: f32,
        /// Whether the beast called this frame, the only time the game shrinks the limit.
        beastCalled: bool,
    ) ?f32 {
        const current = self.target();
        const limit = self.limit orelse {
            self.limit = resetLimit(dist2);
            return null;
        };
        if (dist2 <= limit) {
            if (beastCalled) self.limit = shrinkLimit(limit, dist2, current.isCheckpoint());
            return null;
        }
        if (current == .start) {
            self.limit = resetLimit(dist2);
            return null;
        }
        self.restart();
        return limit;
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

test "Progress.track sets the limit from the first distance to each target" {
    const testing = std.testing;

    var progress: Progress = .{};
    progress.enter(.{ .from = 2, .to = 5, .reversed = false }, 3);

    try testing.expectEqual(null, progress.track(200.0 * 200.0, false));
    try testing.expectEqual(270.0 * 270.0, progress.limit.?);

    progress.advance();
    try testing.expectEqual(null, progress.limit);
    try testing.expectEqual(null, progress.track(50.0 * 50.0, false));
    try testing.expectEqual(120.0 * 120.0, progress.limit.?);

    progress.advance();
    try testing.expectEqual(null, progress.track(10.0 * 10.0, false));
    try testing.expectEqual(105.0 * 105.0, progress.limit.?);
}

test "Progress.track keeps the leg exactly at the limit and restarts it past the limit" {
    const testing = std.testing;
    const leg: Leg = .{ .from = 2, .to = 5, .reversed = false };

    var progress: Progress = .{};
    progress.enter(leg, 3);
    progress.advance();
    progress.advance();
    _ = progress.track(50.0 * 50.0, false);

    try testing.expectEqual(null, progress.track(120.0 * 120.0, true));
    try testing.expectEqual(Target{ .node = 1 }, progress.target());
    try testing.expectEqual(120.0 * 120.0, progress.limit.?);

    try testing.expectEqual(120.0 * 120.0, progress.track(120.5 * 120.5, false).?);
    try testing.expectEqual(Target.start, progress.target());
    try testing.expectEqual(leg, progress.leg.?);
    try testing.expectEqual(3, progress.len);
    try testing.expectEqual(null, progress.limit);

    try testing.expectEqual(null, progress.track(120.5 * 120.5, false));
    try testing.expectEqual(190.5 * 190.5, progress.limit.?);
}

test "Progress.track shrinks the limit as the player closes in and never grows it back" {
    const testing = std.testing;

    var progress: Progress = .{};
    progress.enter(.{ .from = 2, .to = 5, .reversed = false }, 3);
    progress.advance();
    _ = progress.track(100.0 * 100.0, false);
    try testing.expectEqual(170.0 * 170.0, progress.limit.?);

    try testing.expectEqual(null, progress.track(60.0 * 60.0, true));
    try testing.expectEqual(130.0 * 130.0, progress.limit.?);

    try testing.expectEqual(null, progress.track(100.0 * 100.0, true));
    try testing.expectEqual(130.0 * 130.0, progress.limit.?);

    try testing.expectEqual(null, progress.track(20.0 * 20.0, true));
    try testing.expectEqual(105.0 * 105.0, progress.limit.?);

    try testing.expectEqual(105.0 * 105.0, progress.track(106.0 * 106.0, false).?);
    try testing.expectEqual(Target.start, progress.target());
}

test "Progress.track only recomputes the limit past it while the target is the start checkpoint" {
    const testing = std.testing;

    var progress: Progress = .{};
    progress.enter(.{ .from = 2, .to = 5, .reversed = false }, 3);
    _ = progress.track(10.0 * 10.0, false);
    try testing.expectEqual(105.0 * 105.0, progress.limit.?);

    try testing.expectEqual(null, progress.track(106.0 * 106.0, false));
    try testing.expectEqual(Target.start, progress.target());
    try testing.expectEqual(176.0 * 176.0, progress.limit.?);

    try testing.expectEqual(null, progress.track(30.0 * 30.0, true));
    try testing.expectEqual(176.0 * 176.0, progress.limit.?);
    try testing.expectEqual(null, progress.track(36.0 * 36.0, true));
    try testing.expectEqual(106.0 * 106.0, progress.limit.?);
}

test "Progress.track restarts the leg from the end checkpoint stage" {
    const testing = std.testing;

    var progress: Progress = .{};
    progress.enter(.{ .from = 5, .to = 2, .reversed = true }, 1);
    progress.advance();
    progress.advance();
    try testing.expectEqual(Target.end, progress.target());
    _ = progress.track(200.0 * 200.0, false);

    try testing.expectEqual(null, progress.track(40.0 * 40.0, true));
    try testing.expectEqual(110.0 * 110.0, progress.limit.?);
    try testing.expectEqual(null, progress.track(30.0 * 30.0, true));
    try testing.expectEqual(110.0 * 110.0, progress.limit.?);

    try testing.expectEqual(110.0 * 110.0, progress.track(111.0 * 111.0, false).?);
    try testing.expectEqual(Target.start, progress.target());
}

test "Progress.track keeps the limit until the beast calls" {
    const testing = std.testing;

    var progress: Progress = .{};
    progress.enter(.{ .from = 2, .to = 5, .reversed = false }, 3);
    progress.advance();

    try testing.expectEqual(null, progress.track(200.0 * 200.0, false));
    try testing.expectEqual(270.0 * 270.0, progress.limit.?);
    try testing.expectEqual(null, progress.track(100.0 * 100.0, false));
    try testing.expectEqual(270.0 * 270.0, progress.limit.?);
    try testing.expectEqual(null, progress.track(100.0 * 100.0, true));
    try testing.expectEqual(170.0 * 170.0, progress.limit.?);
}

test "Progress.track does not restart past a limit the beast never shrank" {
    const testing = std.testing;

    var progress: Progress = .{};
    progress.enter(.{ .from = 2, .to = 5, .reversed = false }, 3);
    progress.advance();

    _ = progress.track(200.0 * 200.0, false);
    _ = progress.track(100.0 * 100.0, false);
    try testing.expectEqual(null, progress.track(260.0 * 260.0, false));
    try testing.expectEqual(1, progress.step);
    try testing.expectEqual(270.0 * 270.0, progress.limit.?);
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

/// Distance past the target's distance that the reset limit allows.
const LIMIT_MARGIN = 70.0;
/// Smallest reset limit.
const MIN_LIMIT = 105.0;

/// Squared reset limit for a target at squared distance `dist2`.
fn resetLimit(
    /// Squared distance from the player to the target.
    dist2: f32,
) f32 {
    const limit = @max(@sqrt(dist2) + LIMIT_MARGIN, MIN_LIMIT);
    return limit * limit;
}

test resetLimit {
    const testing = std.testing;

    try testing.expectEqual(105.0 * 105.0, resetLimit(0.0));
    try testing.expectEqual(105.0 * 105.0, resetLimit(34.0 * 34.0));
    try testing.expectEqual(105.0 * 105.0, resetLimit(35.0 * 35.0));
    try testing.expectEqual(106.0 * 106.0, resetLimit(36.0 * 36.0));
    try testing.expectEqual(270.0 * 270.0, resetLimit(200.0 * 200.0));
}

/// Squared reset limit after a beast call at squared distance `dist2` under `limit`.
/// The game makes no calls within `CHECKPOINT_RADIUS` of a checkpoint target.
/// It makes none past the limit either, which needs no check: the limit a call there sets lies farther out.
fn shrinkLimit(
    /// Squared limit before the call.
    limit: f32,
    /// Squared distance from the player to the target.
    dist2: f32,
    /// Whether the target is a checkpoint.
    checkpoint: bool,
) f32 {
    if (checkpoint and dist2 <= CHECKPOINT_RADIUS * CHECKPOINT_RADIUS) return limit;
    return @min(limit, resetLimit(dist2));
}

test shrinkLimit {
    const testing = std.testing;
    const limit = 170.0 * 170.0;

    try testing.expectEqual(130.0 * 130.0, shrinkLimit(limit, 60.0 * 60.0, false));
    try testing.expectEqual(105.0 * 105.0, shrinkLimit(limit, 30.0 * 30.0, false));
    try testing.expectEqual(limit, shrinkLimit(limit, 170.0 * 170.0, false));
    try testing.expectEqual(limit, shrinkLimit(limit, 200.0 * 200.0, false));

    try testing.expectEqual(limit, shrinkLimit(limit, 30.0 * 30.0, true));
    try testing.expectEqual(limit, shrinkLimit(limit, 35.0 * 35.0, true));
    try testing.expectEqual(106.0 * 106.0, shrinkLimit(limit, 36.0 * 36.0, true));
}
