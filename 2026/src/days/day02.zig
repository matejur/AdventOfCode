const std = @import("std");
const Answer = @import("answer").Answer;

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

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !Answer {
    var colors = std.ArrayList(Color).empty;
    defer colors.deinit(alloc);
    for (input) |char| {
        try colors.append(alloc, Color.from_char(char));
    }

    return .{ .number = distance(colors.items) };
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !Answer {
    var colors = std.ArrayList(Color).empty;
    defer colors.deinit(alloc);
    for (input) |char| {
        try colors.append(alloc, Color.from_char(char));
    }

    std.mem.sortUnstable(Color, colors.items, {}, Color.compare);

    return .{ .number = distance(colors.items) };
}

test "example" {
    try (try part1("obbvb", std.testing.allocator)).expectNumber(16);
    try (try part1("roygbv", std.testing.allocator)).expectNumber(11);
    try (try part1("vbgyor", std.testing.allocator)).expectNumber(30);
    try (try part1("vvvvvv", std.testing.allocator)).expectNumber(35);

    try (try part2("rybryb", std.testing.allocator)).expectNumber(32);
    try (try part2("vrvbvg", std.testing.allocator)).expectNumber(33);
    try (try part2("groovyyoyo", std.testing.allocator)).expectNumber(55);
    try (try part2("roygbvroygbvroygbv", std.testing.allocator)).expectNumber(103);
}
