const std = @import("std");

fn solve(input: []const u8) u64 {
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

    return total;
}

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !u64 {
    _ = alloc;
    return solve(input);
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !u64 {
    const barcode = try std.mem.replaceOwned(u8, alloc, input, "\n", "");
    defer alloc.free(barcode);

    return solve(barcode);
}

test "example" {
    try std.testing.expectEqual(16, try part1(
        \\rgbrgbrgbr
        \\?rv
        \\o??v???y
        \\??bg?v??
        \\??b?????
        \\???
    , std.testing.allocator));

    try std.testing.expectEqual(16, try part2(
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
    , std.testing.allocator));
}
