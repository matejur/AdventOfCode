const std = @import("std");
const Answer = @import("answer").Answer;

const Seed = struct {
    seed: []const u8,
    start: usize,
    length: usize,

    fn parse(input: []const u8) !Seed {
        var conf = Seed{
            .seed = "",
            .start = 0,
            .length = 0,
        };

        var lines = std.mem.tokenizeScalar(u8, input, '\n');

        while (lines.next()) |line| {
            const sep = std.mem.indexOfScalar(u8, line, ':') orelse continue;

            const key = std.mem.trim(u8, line[0..sep], " ");
            const value = std.mem.trim(u8, line[sep + 1 ..], " ");

            if (std.mem.eql(u8, key, "Seed")) {
                conf.seed = value;
            } else if (std.mem.eql(u8, key, "Password start")) {
                conf.start = try std.fmt.parseInt(usize, value, 10);
            } else if (std.mem.eql(u8, key, "Password length")) {
                conf.length = try std.fmt.parseInt(usize, value, 10);
            }
        }

        return conf;
    }

    fn letter_at(self: *const Seed, loc: usize) u8 {
        const n: f64 = @floatFromInt(self.seed.len);
        var p = loc;

        while (p >= self.seed.len) {
            const pf: f64 = @floatFromInt(p);
            const i: usize = @intFromFloat((1.0 + @sqrt(1.0 + 8.0 * (pf - n))) / 2.0);
            // This took a while to derive
            // Simplified equation
            p = i * (i + 3) / 2 + self.seed.len - 2 - p;
        }

        return self.seed[p];
    }

    fn generate(self: *const Seed, alloc: std.mem.Allocator, offset: usize) ![]const u8 {
        const password = try alloc.alloc(u8, self.length);
        errdefer alloc.free(password);

        for (0..self.length) |i| {
            password[i] = self.letter_at(self.start + offset + i - 1);
        }

        return password;
    }
};

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !Answer {
    const seed = try Seed.parse(input);
    const password = try seed.generate(alloc, 0);

    return .{ .str = password };
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !Answer {
    const seed = try Seed.parse(input);
    const password = try seed.generate(alloc, 100000000000000);

    return .{ .str = password };
}

test "example" {
    const input =
        \\Seed: abcde
        \\Password start: 60
        \\Password length: 8
    ;

    const answer1 = try part1(input, std.testing.allocator);
    defer answer1.free(std.testing.allocator);

    try answer1.expectString("dceacbed");

    const answer2 = try part2(input, std.testing.allocator);
    defer answer2.free(std.testing.allocator);

    try answer2.expectString("edebcaac");
}
