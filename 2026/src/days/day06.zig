const std = @import("std");
const Answer = @import("answer").Answer;

const LightID = u16;
const Adjacent = struct {
    adj: [4]?LightID,
    num_adj: u8,
};
const LightMap = std.AutoHashMap(LightID, Adjacent);

fn add_pair(map: *LightMap, l1: LightID, l2: LightID) !void {
    const entry = try map.getOrPutValue(l1, .{ .num_adj = 0, .adj = @splat(null) });
    const value = entry.value_ptr;

    value.adj[value.num_adj] = l2;
    value.num_adj += 1;
}

fn parse_lights(input: []const u8, alloc: std.mem.Allocator) !LightMap {
    var lines = std.mem.splitScalar(u8, input, '\n');
    var light_map = LightMap.init(alloc);
    errdefer light_map.deinit();

    while (lines.next()) |line| {
        var parts = std.mem.splitAny(u8, line, "-,");

        const l1 = try std.fmt.parseInt(LightID, parts.next() orelse unreachable, 10);
        while (parts.next()) |light| {
            const l2 = try std.fmt.parseInt(LightID, light, 10);

            try add_pair(&light_map, l1, l2);
            try add_pair(&light_map, l2, l1);
        }
    }

    return light_map;
}

fn get_adj(lights: *const LightMap, id: LightID) !*const Adjacent {
    return lights.getPtr(id) orelse error.MissingLight;
}

fn has_neighbor(adj: *const Adjacent, id: LightID) bool {
    for (0..adj.num_adj) |i| {
        if (adj.adj[i].? == id) return true;
    }
    return false;
}

fn find_next_edge(
    lights: *const LightMap,
    current: LightID,
    previous: LightID,
) !LightID {
    const adj = try get_adj(lights, current);

    for (0..adj.num_adj) |i| {
        const candidate = adj.adj[i].?;
        if (candidate == previous) continue;

        const candidate_adj = try get_adj(lights, candidate);
        if (candidate_adj.num_adj != 4) return candidate;
    }

    return error.NoNextEdge;
}

fn find_diagonal(
    lights: *const LightMap,
    above: LightID,
    left: LightID,
    current: LightID,
) !LightID {
    const above_adj = try get_adj(lights, above);
    const left_adj = try get_adj(lights, left);

    for (0..above_adj.num_adj) |i| {
        const candidate = above_adj.adj[i].?;

        if (candidate == current) continue;

        if (has_neighbor(left_adj, candidate)) {
            return candidate;
        }
    }

    return error.NoDiagonal;
}

const Grid = struct {
    data: []LightID,
    size: usize,

    fn at(grid: *const Grid, x: usize, y: usize) LightID {
        return grid.data[y * grid.size + x];
    }

    fn coords_of(grid: *const Grid, light: LightID) struct { f64, f64 } {
        for (0..grid.size) |y| {
            for (0..grid.size) |x| {
                if (light == grid.at(x, y)) {
                    return .{ @floatFromInt(x), @floatFromInt(y) };
                }
            }
        }
        unreachable;
    }
};

fn construct_grid(
    input: []const u8,
    alloc: std.mem.Allocator,
) !Grid {
    var lights = try parse_lights(input, alloc);
    defer lights.deinit();

    const count = lights.count();
    const size = std.math.sqrt(count);

    const grid = try alloc.alloc(LightID, count);
    errdefer alloc.free(grid);

    var corner: ?LightID = null;
    var iter = lights.iterator();
    while (iter.next()) |entry| {
        if (entry.value_ptr.num_adj == 2) {
            corner = entry.key_ptr.*;
            break;
        }
    }

    const start = corner orelse return error.NoCorner;
    const start_adj = try get_adj(&lights, start);

    grid[0] = start;
    grid[1] = start_adj.adj[0].?;
    grid[size] = start_adj.adj[1].?;

    for (1..size - 1) |x| {
        grid[x + 1] = try find_next_edge(
            &lights,
            grid[x],
            grid[x - 1],
        );
    }

    for (1..size - 1) |y| {
        const index = y * size;

        grid[index + size] = try find_next_edge(
            &lights,
            grid[index],
            grid[index - size],
        );
    }

    for (1..size) |y| {
        for (1..size) |x| {
            const index = y * size + x;

            grid[index] = try find_diagonal(
                &lights,
                grid[index - size],
                grid[index - 1],
                grid[index - size - 1],
            );
        }
    }

    return .{
        .data = grid,
        .size = size,
    };
}

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !Answer {
    const grid = try construct_grid(input, alloc);
    defer alloc.free(grid.data);

    return .{ .number = grid.data[grid.data.len / 2] };
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !Answer {
    const grid = try construct_grid(input, alloc);
    defer alloc.free(grid.data);

    const x1, const y1 = grid.coords_of(1);
    const x2, const y2 = grid.coords_of(2);
    const x3, const y3 = grid.coords_of(3);

    const det = x1 * (y2 - y3) - y1 * (x2 - x3) + (x2 * y3 - x3 * y2);

    const a = (y2 - y3) / det;
    const b = (y3 - y1) / det;
    const c = (y1 - y2) / det;
    const d = (x3 - x2) / det;
    const e = (x1 - x3) / det;
    const f = (x2 - x1) / det;
    const g = (x2 * y3 - x3 * y2) / det;
    const h = (x3 * y1 - x1 * y3) / det;
    const i = (x1 * y2 - x2 * y1) / det;

    const A = a * 47 + b * 29 + c * 56;
    const B = d * 47 + e * 29 + f * 56;
    const Tx = g * 47 + h * 29 + i * 56;

    const C = a * 30 + b * 59 + c * 35;
    const D = d * 30 + e * 59 + f * 35;
    const Ty = g * 30 + h * 59 + i * 35;

    const x, const y = grid.coords_of(2026);

    const px: usize = @intFromFloat(A * x + B * y + Tx);
    const py: usize = @intFromFloat(C * x + D * y + Ty);

    return .{ .str = try std.fmt.allocPrint(alloc, "{},{}", .{ px, py }) };
}

test "example" {
    try (try part1(
        \\7-8
        \\6-9,8
        \\1-4,6
        \\5-7,6,2
        \\9-2,4
        \\3-1
        \\8-3
    , std.testing.allocator)).expectNumber(6);
}
