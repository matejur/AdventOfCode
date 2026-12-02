const std = @import("std");

const Color = enum(i8) {
    red,
    orange,
    yellow,
    green,
    blue,
    violet,

    fn from_char(char: u8) Color {
        switch (char) {
            'r' => return .red,
            'o' => return .orange,
            'y' => return .yellow,
            'g' => return .green,
            'b' => return .blue,
            'v' => return .violet,
            else => unreachable,
        }
    }

    fn compare(ctx: void, lhs: Color, rhs: Color) bool {
        _ = ctx;
        if (lhs == .red) return true;
        if (rhs == .red) return false;
        return @backingInt(lhs) > @backingInt(rhs);
    }
};

const num_colors: u8 = @typeInfo(Color).@"enum".field_names.len;

fn distance(colors: []Color) usize {
    var total_distance: usize = 0;
    var current_color = Color.red;

    for (colors) |target_color| {
        total_distance += @intCast(@mod(@backingInt(target_color) - @backingInt(current_color) - 1, num_colors) + 1);
        current_color = target_color;
    }

    return total_distance;
}

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !u64 {
    var colors = std.ArrayList(Color).empty;
    defer colors.deinit(alloc);
    for (input) |char| {
        try colors.append(alloc, Color.from_char(char));
    }

    return distance(colors.items);
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !u64 {
    var colors = std.ArrayList(Color).empty;
    defer colors.deinit(alloc);
    for (input) |char| {
        try colors.append(alloc, Color.from_char(char));
    }

    std.mem.sortUnstable(Color, colors.items, {}, Color.compare);

    return distance(colors.items);
}

test "example" {
    try std.testing.expectEqual(16, part1("obbvb", std.testing.allocator));
    try std.testing.expectEqual(11, part1("roygbv", std.testing.allocator));
    try std.testing.expectEqual(30, part1("vbgyor", std.testing.allocator));
    try std.testing.expectEqual(35, part1("vvvvvv", std.testing.allocator));

    try std.testing.expectEqual(32, part2("rybryb", std.testing.allocator));
    try std.testing.expectEqual(33, part2("vrvbvg", std.testing.allocator));
    try std.testing.expectEqual(55, part2("groovyyoyo", std.testing.allocator));
    try std.testing.expectEqual(103, part2("roygbvroygbvroygbv", std.testing.allocator));
}
