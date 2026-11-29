const std = @import("std");

pub const checkpoint_count = 11;
const finale = checkpoint_count - 1;
const no_path = -1;
const max_path_count = 64;

pub const Row = [checkpoint_count]i64;
pub const Graph = [checkpoint_count]Row;

const Step = struct {
    previous: usize,
    current: usize,
    first: usize,
};

pub fn nextHop(graph: *const Graph, previous: usize, current: usize) ?usize {
    if (previous >= checkpoint_count or current >= checkpoint_count or current == finale) return null;

    var queue: [checkpoint_count * checkpoint_count]Step = undefined;
    var seen = [_][checkpoint_count]bool{[_]bool{false} ** checkpoint_count} ** checkpoint_count;
    queue[0] = .{ .previous = previous, .current = current, .first = current };
    seen[previous][current] = true;
    var tail: usize = 1;
    var head: usize = 0;
    while (head < tail) : (head += 1) {
        const step = queue[head];
        for (graph[step.current], 0..) |path, neighbor| {
            if (path < 0 or path >= max_path_count or neighbor == step.current or neighbor == step.previous) continue;
            const first = if (head == 0) neighbor else step.first;
            if (neighbor == finale) return first;
            if (seen[step.current][neighbor]) continue;
            seen[step.current][neighbor] = true;
            queue[tail] = .{ .previous = step.current, .current = neighbor, .first = first };
            tail += 1;
        }
    }
    return null;
}

pub const Choice = struct {
    target: usize,
    original: Row,
    hidden: [checkpoint_count]bool,

    pub fn apply(row: *Row, target: usize, preferred: usize) Choice {
        var choice = Choice{ .target = target, .original = row.*, .hidden = @splat(false) };
        for (row, 0..) |*path, neighbor| {
            if (neighbor != preferred and path.* >= 0 and path.* < max_path_count) {
                choice.hidden[neighbor] = true;
                path.* = no_path;
            }
        }
        return choice;
    }

    pub fn restore(self: Choice, row: *Row) void {
        for (row, 0..) |*path, neighbor| {
            if (self.hidden[neighbor] and path.* == no_path) path.* = self.original[neighbor];
        }
    }
};

extern "kernel32" fn GetPrivateProfileIntW(
    app_name: std.os.windows.LPCWSTR,
    key_name: std.os.windows.LPCWSTR,
    default: c_int,
    file_name: std.os.windows.LPCWSTR,
) callconv(.winapi) c_uint;

pub fn enabled() bool {
    var path: [512:0]u16 = undefined;
    const length = std.os.windows.kernel32.GetModuleFileNameW(null, &path, path.len);
    if (length == 0 or length >= path.len) return false;
    const slash = std.mem.lastIndexOfScalar(u16, path[0..length], '\\') orelse return false;
    const file_name = std.unicode.utf8ToUtf16LeStringLiteral("BeastHuntHelper.ini");
    const end = slash + 1 + file_name.len;
    if (end >= path.len) return false;
    @memcpy(path[slash + 1 .. end], file_name);
    path[end] = 0;
    return GetPrivateProfileIntW(
        std.unicode.utf8ToUtf16LeStringLiteral("BeastHuntHelper"),
        std.unicode.utf8ToUtf16LeStringLiteral("ShortRoute"),
        0,
        path[0..end :0],
    ) == 1;
}

fn gameGraph() Graph {
    const edges = [_][2]usize{
        .{ 0, 1 },  .{ 0, 3 }, .{ 0, 4 },  .{ 1, 2 },  .{ 1, 5 }, .{ 2, 3 }, .{ 3, 5 }, .{ 3, 6 },
        .{ 4, 5 },  .{ 4, 6 }, .{ 5, 6 },  .{ 5, 8 },  .{ 6, 7 }, .{ 6, 8 }, .{ 7, 8 }, .{ 7, 9 },
        .{ 7, 10 }, .{ 8, 9 }, .{ 8, 10 }, .{ 9, 10 },
    };
    var graph = [_]Row{[_]i64{no_path} ** checkpoint_count} ** checkpoint_count;
    for (edges, 0..) |edge, i| {
        graph[edge[0]][edge[1]] = @intCast(i);
        graph[edge[1]][edge[0]] = @intCast(i);
    }
    return graph;
}

test "every opening branch reaches the finale in four legs" {
    const graph = gameGraph();
    for ([_]usize{ 1, 3, 4 }) |first| {
        var previous: usize = 0;
        var current = first;
        for (0..3) |_| {
            const next = nextHop(&graph, previous, current).?;
            try std.testing.expect(next != previous and graph[current][next] >= 0);
            previous = current;
            current = next;
        }
        try std.testing.expectEqual(@as(usize, finale), current);
    }
}

test "each valid directed leg can reach the finale without reversing it" {
    const graph = gameGraph();
    for (graph, 0..) |row, from| {
        for (row, 0..) |index, to| {
            if (index < 0 or to == finale) continue;
            var visited = [_][checkpoint_count]bool{[_]bool{false} ** checkpoint_count} ** checkpoint_count;
            var previous = from;
            var current = to;
            while (current != finale) {
                try std.testing.expect(!visited[previous][current]);
                visited[previous][current] = true;
                const next = nextHop(&graph, previous, current).?;
                try std.testing.expect(next != previous and graph[current][next] >= 0);
                previous = current;
                current = next;
            }
        }
    }
}

test "only the upcoming row is restricted and that row can be restored" {
    const original = gameGraph();
    var graph = original;
    const preferred = nextHop(&graph, 6, 5).?;
    try std.testing.expectEqual(@as(usize, 8), preferred);
    const choice = Choice.apply(&graph[5], 5, preferred);
    try std.testing.expectEqual(original[6], graph[6]);
    try std.testing.expectEqual(original[10], graph[10]);
    for (graph[5], 0..) |path, i| {
        try std.testing.expectEqual(if (i == preferred) original[5][i] else no_path, path);
    }
    choice.restore(&graph[5]);
    try std.testing.expectEqual(original, graph);
    try std.testing.expectEqual(@as(?usize, null), nextHop(&graph, 8, 10));
}
