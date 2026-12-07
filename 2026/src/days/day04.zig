const std = @import("std");
const Answer = @import("answer").Answer;

fn solve(input: []const u8) Answer {
    var lines = std.mem.splitScalar(u8, input, '\n');

    var total: u64 = 0;

    while (lines.next()) |line| {
        outer: for (1..line.len + 1) |period| {
            for (0..period) |i| {
                var color: u8 = '?';

                var j = i;
                while (j < line.len) : (j += period) {
                    const c = line[j];

                    if (c == '?') continue;

                    if (color == '?') {
                        color = c;
                    } else if (color != c) {
                        continue :outer;
                    }
                }
            }

            total += period;
            break;
        }
    }

    return .{ .number = total };
}

pub fn part1(input: []const u8, _: std.mem.Allocator) !Answer {
    return solve(input);
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !Answer {
    const barcode = try std.mem.replaceOwned(u8, alloc, input, "\n", "");
    defer alloc.free(barcode);

    return solve(barcode);
}

test "example" {
    try (try part1(
        \\rgbrgbrgbr
        \\?rv
        \\o??v???y
        \\??bg?v??
        \\??b?????
        \\???
    , std.testing.allocator)).expectNumber(16);

    try (try part2(
        \\rro??
        \\?g
        \\?g???
        \\??r?????
        \\??g?
        \\??
        \\yy?v?o
        \\???v
        \\b?g??
        \\?y??v?or
        \\????r?o
        \\??
        \\?????
        \\?r??v?r
    , std.testing.allocator)).expectNumber(16);
}
