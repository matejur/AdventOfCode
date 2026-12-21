const std = @import("std");
const Answer = @import("answer").Answer;

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !Answer {
    _ = input;
    _ = alloc;

    return .{ .str = "Not implemented" };
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !Answer {
    _ = input;
    _ = alloc;

    return .{ .str = "Not implemented" };
}

test "example" {
    try (try part1(
        \\...#..
        \\......
        \\F...F.
        \\L..7..
        \\......
        \\...#..
    , std.testing.allocator)).expectNumber(290521);

    try (try part1(
        \\F-7
        \\|#|
        \\L-J
    , std.testing.allocator)).expectNumber(50104);

    try (try part1(
        \\..........
        \\.|.F..|...
        \\..|....-..
        \\...L.F-..J
        \\L...#...-.
        \\.....-...|
        \\..7#L..|..
        \\|.........
        \\..||..-.-.
        \\..........
    , std.testing.allocator)).expectNumber(1853455);

    try (try part2(
        \\...#..
        \\......
        \\F...F.
        \\L..7..
        \\......
        \\...#..
    , std.testing.allocator)).expectNumber(662985);

    try (try part2(
        \\F-7
        \\|#|
        \\L-J
    , std.testing.allocator)).expectNumber(50104);

    try (try part2(
        \\..........
        \\.|.F..|...
        \\..|....-..
        \\...L.F-..J
        \\L...#...-.
        \\.....-...|
        \\..7#L..|..
        \\|.........
        \\..||..-.-.
        \\..........
    , std.testing.allocator)).expectNumber(2663193);
}
