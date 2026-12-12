const std = @import("std");
const Answer = @import("answer").Answer;

const Dir = enum(u2) {
    up,
    right,
    down,
    left,

    fn flip(self: Dir) Dir {
        return @fromBackingInt(@backingInt(self) +% 2);
    }
};

const all_dirs: [4]Dir = .{ Dir.up, Dir.right, Dir.down, Dir.left };

const State = struct {
    dist: u64,
    pos: usize,
    from: Dir = Dir.up,

    fn compare(_: void, s1: State, s2: State) std.math.Order {
        return std.math.order(s1.dist, s2.dist);
    }
};

const Distances = [4][4]u64;

const UNREACHABLE = std.math.maxInt(u64);

const Room = struct {
    name: u8,
    recursive: []const u8,
    mundane: []const u8,
    width: usize,
    height: usize,
    entrances: [4]usize,

    fn idx_after_move(self: Room, pos: usize, dir: Dir) ?usize {
        const nidx = switch (dir) {
            .up => if (pos > self.width) pos - self.width else UNREACHABLE,
            .right => pos + 1,
            .left => if (pos > 1) pos - 1 else UNREACHABLE,
            .down => pos + self.width,
        };

        if (0 <= nidx and nidx < self.recursive.len and self.recursive[nidx] != '\n') return nidx;
        return null;
    }

    fn compact_mundane(self: Room, alloc: std.mem.Allocator) !Distances {
        var matrix: Distances = @splat(@splat(UNREACHABLE));
        var seen = try alloc.alloc(bool, self.mundane.len);
        defer alloc.free(seen);

        for (all_dirs) |entr_dir| {
            var queue = std.Deque(State).empty;
            defer queue.deinit(alloc);

            @memset(seen, false);

            const entrance = self.entrances[@backingInt(entr_dir)];
            seen[entrance] = true;

            try queue.pushBack(alloc, .{
                .dist = 2,
                .pos = self.idx_after_move(entrance, entr_dir.flip()) orelse unreachable,
            });

            outer: while (queue.popFront()) |state| {
                for (self.entrances, 0..) |entr, i| {
                    if (entr == state.pos) {
                        matrix[i][@backingInt(entr_dir)] = state.dist;
                        matrix[@backingInt(entr_dir)][i] = state.dist;
                        continue :outer;
                    }
                }

                for (all_dirs) |dir| {
                    const nidx = self.idx_after_move(state.pos, dir) orelse continue;
                    if (self.mundane[nidx] == '#') continue;
                    if (seen[nidx]) continue;

                    seen[nidx] = true;
                    try queue.pushBack(
                        alloc,
                        .{ .dist = state.dist + 1, .pos = nidx },
                    );
                }
            }
        }

        return matrix;
    }

    fn compact_recursive(self: Room, room_distances: *[256]Distances, alloc: std.mem.Allocator) !Distances {
        var matrix: Distances = @splat(@splat(UNREACHABLE));
        var seen = try alloc.alloc(bool, self.mundane.len * 4);
        defer alloc.free(seen);

        for (all_dirs) |entr_dir| {
            var queue = std.PriorityQueue(State, void, State.compare).empty;
            defer queue.deinit(alloc);

            @memset(seen, false);

            const entrance = self.entrances[@backingInt(entr_dir)];
            seen[entrance * 4 + @as(usize, @intCast(@backingInt(entr_dir)))] = true;

            try queue.push(alloc, .{
                .dist = 0,
                .pos = entrance,
                .from = entr_dir,
            });

            outer: while (queue.pop()) |state| {
                const distances_to_other = room_distances[self.recursive[state.pos]][@backingInt(state.from)];

                for (self.entrances, 0..) |entr, i| {
                    if (entr != entrance and entr == state.pos) {
                        const dist = distances_to_other[i];
                        if (dist == UNREACHABLE) continue :outer;
                        matrix[i][@backingInt(entr_dir)] = state.dist + dist;
                        matrix[@backingInt(entr_dir)][i] = state.dist + dist;
                        continue :outer;
                    }
                }

                for (all_dirs) |dir| {
                    const dist = distances_to_other[@backingInt(dir)];
                    if (dist == UNREACHABLE) continue;

                    const nidx = self.idx_after_move(state.pos, dir) orelse continue;

                    const seen_idx = nidx * 4 + @as(usize, @intCast(@backingInt(dir)));
                    if (seen[seen_idx]) continue;
                    seen[seen_idx] = true;

                    try queue.push(
                        alloc,
                        .{ .dist = state.dist + dist, .pos = nidx, .from = dir.flip() },
                    );
                }
            }
        }

        return matrix;
    }

    fn parse(str: []const u8) !Room {
        var parts = std.mem.splitSequence(u8, str, "\n\n");

        const name = parts.next() orelse return error.NoName;

        const recursive = parts.next() orelse return error.NoRecursiveRoom;
        const mundane = parts.next() orelse return error.NoMundaneRoom;

        const width = (std.mem.findScalar(u8, recursive, '\n') orelse return error.BadRecursiveRoom) + 1;
        const height = std.mem.countScalar(u8, recursive, '\n') + 1;

        var entrances: [4]usize = undefined;
        entrances[@backingInt(Dir.up)] = width / 2 - 1;
        entrances[@backingInt(Dir.left)] = (height / 2) * width;
        entrances[@backingInt(Dir.right)] = (height / 2) * width + width - 2;
        entrances[@backingInt(Dir.down)] = (height - 1) * width + width / 2 - 1;

        return .{
            .name = name[6],
            .recursive = recursive,
            .mundane = mundane,
            .width = width,
            .height = height,
            .entrances = entrances,
        };
    }
};

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !Answer {
    var rooms = std.ArrayList(Room).empty;
    defer rooms.deinit(alloc);

    var room_T: ?Room = null;

    var compacted: [256]Distances = undefined;
    var room_str_iter = std.mem.splitSequence(u8, input, "\n\n\n");
    while (room_str_iter.next()) |room_str| {
        const room = try Room.parse(room_str);
        try rooms.append(alloc, room);

        compacted[room.name] = try room.compact_mundane(alloc);

        if (room.name == 'T') room_T = room;
    }

    var next_compacted: [256]Distances = undefined;
    for (0..8) |_| {
        for (rooms.items) |room| {
            next_compacted[room.name] = try room.compact_recursive(&compacted, alloc);
        }

        std.mem.swap([256]Distances, &compacted, &next_compacted);
    }

    const final = try (room_T orelse return error.NoTRoom).compact_recursive(&compacted, alloc);
    return .{ .number = final[@backingInt(Dir.left)][@backingInt(Dir.right)] - 1 };
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !Answer {
    _ = input;
    _ = alloc;

    return .{ .str = "Only day 9 part 2 left" };
}

test "example" {
    const example =
        \\Room "T":
        \\
        \\92tt9
        \\2929t
        \\TTt2T
        \\ttt29
        \\99t9t
        \\
        \\##.##
        \\##..#
        \\..#..
        \\#...#
        \\##.##
        \\
        \\
        \\Room "t":
        \\
        \\t9tt9
        \\9t2tt
        \\t9t9t
        \\tt22t
        \\9tt29
        \\
        \\##.##
        \\##..#
        \\..#..
        \\#..##
        \\##.##
        \\
        \\
        \\Room "9":
        \\
        \\92229
        \\ttt9t
        \\t2ttt
        \\t9t29
        \\9tt9t
        \\
        \\##.##
        \\###.#
        \\..#..
        \\#.###
        \\##.##
        \\
        \\
        \\Room "2":
        \\
        \\92299
        \\222t2
        \\222t2
        \\9t222
        \\29229
        \\
        \\##.##
        \\#..##
        \\..#..
        \\##..#
        \\##.##
    ;
    try (try part1(example, std.testing.allocator)).expectNumber(19472200);
}
