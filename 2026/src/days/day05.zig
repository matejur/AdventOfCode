const std = @import("std");
const Answer = @import("answer").Answer;

const Button = union(enum) {
    append: u64,
    multiply: u64,
    divide: u64,
    replace: struct { from: u64, to: u64 },
    oct: void,
    back: void,

    fn create(text: []const u8) Button {
        if (std.mem.eql(u8, text, "[oct]")) return .oct;
        if (std.mem.eql(u8, text, "[bksp]")) return .back;

        if (text[1] == '*') return .{ .multiply = text[2] - '0' };
        if (text[1] == '/') return .{ .divide = text[2] - '0' };
        if (text[2] == '-') return .{ .replace = .{
            .from = text[1] - '0',
            .to = text[4] - '0',
        } };

        return .{ .append = text[1] - '0' };
    }

    fn press(button: Button, screen: u64) u64 {
        return switch (button) {
            .append => |v| screen * 10 + v,
            .multiply => |v| screen * v,
            .divide => |v| screen / v,
            .replace => |v| replace_digit(screen, v.from, v.to),
            .oct => to_octal(screen),
            .back => screen / 10,
        };
    }
};

fn to_octal(number: u64) u64 {
    var val = number;
    var res: u64 = 0;
    var place: u64 = 1;

    while (val > 0) {
        res += (val % 8) * place;
        val /= 8;
        place *= 10;
    }

    return res;
}

fn replace_digit(number: u64, from: u64, to: u64) u64 {
    if (number == 0) return if (from == 0) to else 0;

    var place: u64 = 1;
    var result = number;
    while (number / place > 0) {
        if ((number / place) % 10 == from) {
            result = result - from * place + to * place;
        }

        place *= 10;
    }

    return result;
}

fn parse_buttons(
    input: []const u8,
    alloc: std.mem.Allocator,
) !std.ArrayList(Button) {
    var buttons = std.ArrayList(Button).empty;
    errdefer buttons.deinit(alloc);

    var iter = std.mem.tokenizeScalar(u8, input, ' ');
    while (iter.next()) |text| {
        try buttons.append(alloc, Button.create(text));
    }

    return buttons;
}

fn solve1(buttons: []const Button, screen: u64, depth: u64, seen: *[1000]bool) u64 {
    if (depth == 3) return 0;

    var res: u64 = 0;
    for (buttons) |button| {
        const after = button.press(screen);

        if (!seen[after]) {
            seen[after] = true;
            res += after;
        }

        res += solve1(buttons, after, depth + 1, seen);
    }

    return res;
}

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !Answer {
    var buttons = try parse_buttons(input, alloc);
    defer buttons.deinit(alloc);

    var seen: [1000]bool = @splat(false);
    return .{ .number = solve1(buttons.items, 0, 0, &seen) };
}

fn solve2(buttons: []const Button, screen: u64, seen: *[10000]bool) u64 {
    var res: u64 = 0;
    for (buttons) |button| {
        const after = button.press(screen);

        if (after > 9999) continue;

        if (!seen[after]) {
            seen[after] = true;
            res += after;
            res += solve2(buttons, after, seen);
        }
    }

    return res;
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !Answer {
    var buttons = try parse_buttons(input, alloc);
    defer buttons.deinit(alloc);

    var seen: [10_000]bool = @splat(false);
    return .{ .number = solve2(buttons.items, 0, &seen) };
}

test "example" {
    try (try part1(
        "[9] [*9] [/2] [1->9] [oct] [bksp]",
        std.testing.allocator,
    )).expectNumber(4268);

    try (try part2(
        "[9] [*9] [/2] [1->9] [oct] [bksp]",
        std.testing.allocator,
    )).expectNumber(35332647);
}
