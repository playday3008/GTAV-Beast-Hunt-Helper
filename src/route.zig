const std = @import("std");

pub const Target = union(enum) {
    previous_clue,
    node: usize,
    next_clue,
};

pub fn fromCursor(local: u32, length: usize, reverse: bool) ?Target {
    const cursor = (local >> 17) & 0xff;
    if (cursor > length + 1) return null;
    if (cursor == (if (reverse) length + 1 else 0)) return .previous_clue;
    if (cursor == (if (reverse) 0 else length + 1)) return .next_clue;
    return .{ .node = cursor - 1 };
}

const Direction = struct {
    from: u4,
    to: u4,
    reverse: bool,
};

pub const Progress = struct {
    direction: ?Direction = null,
    visited: usize = 0,

    pub fn begin(self: *Progress, from: u4, to: u4, reverse: bool) bool {
        const direction = Direction{ .from = from, .to = to, .reverse = reverse };
        if (self.direction) |previous| {
            if (std.meta.eql(previous, direction)) return false;
        }
        self.* = .{ .direction = direction };
        return true;
    }

    pub fn nextNode(self: Progress, length: usize) ?usize {
        const direction = self.direction orelse return null;
        if (self.visited >= length) return null;
        return nodeIndex(length, self.visited, direction.reverse);
    }
};

fn nodeIndex(length: usize, step: usize, reverse: bool) usize {
    return if (reverse) length - 1 - step else step;
}

test "6 to 5 visits the stored nodes in reverse order" {
    var progress = Progress{};
    try std.testing.expect(progress.begin(6, 5, true));
    for ([_]usize{ 2, 1, 0 }) |index| {
        try std.testing.expectEqual(@as(?usize, index), progress.nextNode(3));
        progress.visited += 1;
    }
    try std.testing.expectEqual(@as(?usize, null), progress.nextNode(3));
}

test "a repeated path starts fresh when the directed checkpoint pair changes" {
    var progress = Progress{};
    try std.testing.expect(progress.begin(5, 6, false));
    for ([_]usize{ 0, 1, 2 }) |index| {
        try std.testing.expectEqual(@as(?usize, index), progress.nextNode(3));
        progress.visited += 1;
    }
    try std.testing.expect(!progress.begin(5, 6, false));
    try std.testing.expectEqual(@as(?usize, null), progress.nextNode(3));
    try std.testing.expect(progress.begin(6, 5, true));
    try std.testing.expectEqual(@as(?usize, 2), progress.nextNode(3));
    try std.testing.expect(progress.begin(5, 6, false));
    try std.testing.expectEqual(@as(?usize, 0), progress.nextNode(3));
    try std.testing.expectEqual(@as(?usize, null), progress.nextNode(0));
}

test "game cursor is the only source of the guide target in both directions" {
    const expect = std.testing.expectEqual;
    try expect(Target.previous_clue, fromCursor(0, 3, false).?);
    try expect(@as(usize, 0), fromCursor(1 << 17, 3, false).?.node);
    try expect(@as(usize, 2), fromCursor(3 << 17, 3, false).?.node);
    try expect(Target.next_clue, fromCursor((4 << 17) | 0x10, 3, false).?);
    try expect(Target.previous_clue, fromCursor(4 << 17, 3, true).?);
    try expect(@as(usize, 2), fromCursor(3 << 17, 3, true).?.node);
    try expect(@as(usize, 1), fromCursor(2 << 17, 3, true).?.node);
    try expect(@as(usize, 0), fromCursor(1 << 17, 3, true).?.node);
    try expect(Target.next_clue, fromCursor(0, 3, true).?);
    try expect(@as(?Target, null), fromCursor(8 << 17, 3, true));
}
