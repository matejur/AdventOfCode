const std = @import("std");
const Answer = @import("answer").Answer;

const Vec = struct {
    x: i8,
    y: i8,
};

fn AStarState(comptime N: usize) type {
    return struct {
        total_estimated: u16,
        cost: u16,
        pos: [N]Vec,

        const Self = @This();

        fn compare(_: void, a: Self, b: Self) std.math.Order {
            const order = std.math.order(a.total_estimated, b.total_estimated);
            if (order != .eq) return order;

            return std.math.order(b.cost, a.cost);
        }
    };
}

const SimpleState = struct {
    cost: u16,
    pos: Vec,
};

const directions = [4]Vec{
    .{ .x = -1, .y = 0 },
    .{ .x = 1, .y = 0 },
    .{ .x = 0, .y = -1 },
    .{ .x = 0, .y = 1 },
};

const Region = struct {
    grid: []const u8,
    num_robots: usize,
    full_width: usize,
    single_width: usize,
    height: usize,

    fn create(grid: []const u8) !Region {
        const full_width = std.mem.indexOfScalar(u8, grid, '\n') orelse return error.NoNewLine;
        const height = std.mem.countScalar(u8, grid, '\n') + 1;

        // all robots are at y = 1
        var num_robots: usize = 0;
        for (1..full_width) |x| {
            if (grid[full_width + x] == '@') {
                num_robots += 1;
            }
        }

        return .{
            .height = height,
            .full_width = full_width + 1, // Due to the \n
            .single_width = (full_width - num_robots - 1) / num_robots,
            .grid = grid,
            .num_robots = num_robots,
        };
    }

    fn get_tile(self: Region, ix: i32, iy: i32) u8 {
        const index = self.full_width * @as(usize, @intCast(iy)) + @as(usize, @intCast(ix));
        return self.grid[index];
    }

    fn compute_heuristic(self: *const Region, alloc: std.mem.Allocator) ![]u16 {
        const unvisited = std.math.maxInt(u16);
        const heuristics = try alloc.alloc(u16, self.grid.len);
        @memset(heuristics, unvisited);
        errdefer alloc.free(heuristics);

        var queue = std.Deque(SimpleState).empty;
        defer queue.deinit(alloc);
        for (0..self.num_robots) |i| {
            const sx = @as(i8, @intCast(self.single_width + i * (self.single_width + 1)));
            const sy = @as(i8, @intCast(self.height - 2));

            try queue.pushBack(alloc, .{
                .pos = .{ .x = sx, .y = sy },
                .cost = 0,
            });
        }

        while (queue.popFront()) |state| {
            const pos = state.pos;
            const index = self.full_width * @as(usize, @intCast(pos.y)) + @as(usize, @intCast(pos.x));

            if (heuristics[index] != unvisited) continue;
            heuristics[index] = state.cost;

            for (directions) |dir| {
                const nx = pos.x + dir.x;
                const ny = pos.y + dir.y;
                if (self.get_tile(nx, ny) != '#') {
                    try queue.pushBack(alloc, .{
                        .cost = state.cost + 1,
                        .pos = .{ .x = nx, .y = ny },
                    });
                }
            }
        }

        return heuristics;
    }

    fn next_move_map(self: Region, alloc: std.mem.Allocator) ![][4]usize {
        var move_map = try alloc.alloc([4]usize, self.grid.len);
        errdefer alloc.free(move_map);

        for (1..self.height - 1) |y| {
            for (1..self.full_width - 1) |x| {
                const idx = y * self.full_width + x;

                for (directions, 0..) |dir, d| {
                    const nx = @as(i8, @intCast(x)) + dir.x;
                    const ny = @as(i8, @intCast(y)) + dir.y;

                    move_map[idx][d] = if (get_tile(self, nx, ny) != '#')
                        @as(usize, @intCast(ny)) * self.full_width + @as(usize, @intCast(nx))
                    else
                        idx;
                }
            }
        }

        return move_map;
    }

    fn search(
        self: Region,
        comptime N: usize,
        start: [N]Vec,
        heuristic_map: []const u16,
        alloc: std.mem.Allocator,
    ) !u64 {
        var queue = std.PriorityQueue(
            AStarState(N),
            void,
            AStarState(N).compare,
        ).empty;
        defer queue.deinit(alloc);

        var seen = std.AutoHashMap([N]Vec, void).init(alloc);
        defer seen.deinit();

        const next_move = try self.next_move_map(alloc);
        defer alloc.free(next_move);

        try queue.push(alloc, .{
            .total_estimated = 0,
            .cost = 0,
            .pos = start,
        });

        while (queue.pop()) |state| {
            const cost = state.cost;

            if (seen.contains(state.pos)) continue;
            try seen.put(state.pos, {});

            for (directions, 0..) |_, dir_idx| {
                var moved = false;
                var next: [N]Vec = undefined;

                for (state.pos, 0..) |pos, i| {
                    const idx = self.full_width * @as(usize, @intCast(pos.y)) + @as(usize, @intCast(pos.x));

                    const next_idx = next_move[idx][dir_idx];

                    if (next_idx != idx) {
                        moved = true;
                    }

                    next[i] = .{
                        .x = @intCast(next_idx % self.full_width),
                        .y = @intCast(next_idx / self.full_width),
                    };
                }

                if (!moved) continue;

                var heuristic: u16 = 0;
                for (next) |pos| {
                    const idx = self.full_width * @as(usize, @intCast(pos.y)) + @as(usize, @intCast(pos.x));

                    heuristic = @max(heuristic, heuristic_map[idx]);
                }

                // I think this breaks some A* guarantees, but it works on this problem since all edges are 1
                if (heuristic == 0) return cost + 1;
                if (seen.contains(next)) continue;

                try queue.push(alloc, .{
                    .total_estimated = cost + 1 + heuristic,
                    .cost = cost + 1,
                    .pos = next,
                });
            }
        }

        unreachable;
    }

    fn search_dispatch(
        self: Region,
        positions: []const Vec,
        heuristic_map: []const u16,
        alloc: std.mem.Allocator,
    ) !u64 {
        inline for (2..17) |n| {
            if (positions.len == n) {
                return search(self, n, positions[0..n].*, heuristic_map, alloc);
            }
        }

        return error.TooManyRobots;
    }

    fn num_instructions(
        self: Region,
        alloc: std.mem.Allocator,
        broadcast: bool,
    ) !u64 {
        const heuristic_map = try self.compute_heuristic(alloc);
        defer alloc.free(heuristic_map);

        if (broadcast) {
            var positions: [16]Vec = undefined;

            for (0..self.num_robots) |i| {
                positions[i] = .{
                    .x = @intCast(1 + (self.single_width + 1) * i),
                    .y = 1,
                };
            }

            return search_dispatch(
                self,
                positions[0..self.num_robots],
                heuristic_map,
                alloc,
            );
        }

        var num_ins: u64 = 0;

        var x: usize = 1;
        while (x < self.full_width - self.single_width) : (x += self.single_width + 1) {
            const index = self.full_width + x;
            num_ins += heuristic_map[index];
        }

        return num_ins;
    }
};

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !Answer {
    var regions = std.mem.splitSequence(u8, input, "\n\n");

    var result: u64 = 1;
    while (regions.next()) |region_str| {
        const region = try Region.create(region_str);

        result *= try region.num_instructions(alloc, false);
    }

    return .{ .number = result };
}

fn work(region_str: []const u8, alloc: std.mem.Allocator, result: *u64) !void {
    const region = try Region.create(region_str);
    result.* = try region.num_instructions(alloc, true);
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !Answer {
    var regions = std.mem.splitSequence(u8, input, "\n\n");

    var threads: [10]std.Thread = undefined;
    var thread_out: [10]u64 = undefined;
    var i: usize = 0;
    while (regions.next()) |region_str| : (i += 1) {
        threads[i] = try std.Thread.spawn(.{}, work, .{ region_str, alloc, &thread_out[i] });
    }

    for (threads[0..i]) |thread| thread.join();

    var result: u64 = 1;
    for (thread_out[0..i]) |res| result *= res;

    return .{ .number = result };
}

test "example" {
    const example =
        \\###################
        \\#@#...#@....#@....#
        \\#.#.#.#.###.#.#####
        \\#...#.#.#.#.#.#...#
        \\#.#####.#.#.#.#.#.#
        \\#....S#...#S#...#S#
        \\###################
        \\
        \\#########################
        \\#@..#.#@....#@..#.#@....#
        \\#.###.#.#####.#.#.#####.#
        \\#.....#.#...#.#.#.#.#...#
        \\#####.#.#.###.###.#.#.###
        \\#....S#....S#....S#....S#
        \\#########################
        \\
        \\#########################
        \\#@..#...#@....#.#@......#
        \\#.#.#.#.#.#####.#.#.#####
        \\#.#...#.#.#.....#.#.....#
        \\#.#######.#.###.#.#####.#
        \\#...#...#.#...#.#.#...#.#
        \\#.#.#.###.###.#.#.###.#.#
        \\#.#....S#.....#S#...#..S#
        \\#########################
    ;

    try (try part1(example, std.testing.allocator)).expectNumber(48384);
    try (try part2(example, std.testing.allocator)).expectNumber(11424);
}
