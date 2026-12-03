const std = @import("std");

const Grid = struct {
    grid: []const u8,
    width: usize,
    height: usize,
    stride: usize,

    fn new(grid: []const u8) Grid {
        const height = std.mem.count(u8, grid, "\n") + 1;
        const width = std.mem.find(u8, grid, "\n") orelse unreachable;

        return .{
            .grid = grid,
            .height = height,
            .width = width,
            .stride = width + 1, // Due to \n
        };
    }

    fn is_tree(self: *const Grid, x: usize, y: usize) bool {
        if (x >= self.width or y >= self.height) return false;
        const index = y * self.stride + x;
        return self.grid[index] == '#';
    }

    fn count_squares(grid: *const Grid, x1: usize, y1: usize, aligned: bool) usize {
        var squares: usize = 0;

        const dx_limit = grid.width - x1;
        const dy_limit = if (aligned) 1 else @min(grid.height - y1, x1 + 1);

        for (1..dx_limit) |dx| {
            for (0..dy_limit) |dy| {
                const x2 = x1 + dx;
                const y2 = y1 + dy;
                if (!grid.is_tree(x2, y2)) continue;

                const x3 = x2 - dy;
                const y3 = y2 + dx;
                if (!grid.is_tree(x3, y3)) continue;

                const x4 = x3 - dx;
                const y4 = y3 - dy;
                if (!grid.is_tree(x4, y4)) continue;

                squares += 1;
            }
        }

        return squares;
    }
};

fn solve(input: []const u8, aligned: bool) u64 {
    const grid = Grid.new(input);

    var total_squares: usize = 0;

    for (0..grid.height) |y| {
        for (0..grid.width) |x| {
            if (grid.is_tree(x, y)) {
                total_squares += grid.count_squares(x, y, aligned);
            }
        }
    }

    return total_squares;
}

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !u64 {
    _ = alloc;
    return solve(input, true);
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !u64 {
    _ = alloc;
    return solve(input, false);
}

test "example" {
    try std.testing.expectEqual(5, try part1(
        \\#.#.#
        \\.....
        \\#.#.#
        \\.....
        \\#.#.#
    , std.testing.allocator));

    try std.testing.expectEqual(5, try part2(
        \\#.###
        \\.##.#
        \\##.##
        \\.#.#.
        \\.##.#
    , std.testing.allocator));

    try std.testing.expectEqual(6, try part2(
        \\#..#..#
        \\.......
        \\.......
        \\#..#..#
        \\.......
        \\.......
        \\#..#..#
    , std.testing.allocator));
}
