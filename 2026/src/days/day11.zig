const std = @import("std");
const Answer = @import("answer").Answer;

const Op = union(enum) {
    plus: i64,
    minus: i64,

    fn parse(expr: []const u8) !Op {
        if (expr[0] == 'a') {
            return .{ .plus = try std.fmt.parseInt(i64, expr[6..], 10) };
        }

        const space_idx = std.mem.findScalar(u8, expr, ' ') orelse return error.BadInput;

        return .{ .minus = try std.fmt.parseInt(i64, expr[0..space_idx], 10) };
    }

    fn execute(self: Op, acc: i64) i64 {
        return switch (self) {
            .plus => |v| v + acc,
            .minus => |v| v - acc,
        };
    }
};

const Condition = union(enum) {
    gt: i64,
    lt: i64,

    fn parse(maybe_condition: ?[]const u8) !?Condition {
        const cond = maybe_condition orelse return null;

        const value = try std.fmt.parseInt(i64, cond[6..], 10);

        return switch (cond[4]) {
            '<' => .{ .lt = value },
            '>' => .{ .gt = value },
            else => error.BadInput,
        };
    }

    fn pass(self: Condition, acc: i64) bool {
        return switch (self) {
            .lt => |v| acc < v,
            .gt => |v| acc > v,
        };
    }

    fn intersect(self: Condition, interval: Interval) [2]?Interval {
        switch (self) {
            .lt => |v| {
                if (v > interval.max) return .{ interval, null };
                if (v <= interval.min) return .{ null, interval };

                return .{
                    .{ .min = interval.min, .max = v - 1 },
                    .{ .min = v, .max = interval.max },
                };
            },
            .gt => |v| {
                if (v < interval.min) return .{ interval, null };
                if (v >= interval.max) return .{ null, interval };

                return .{
                    .{ .min = v + 1, .max = interval.max },
                    .{ .min = interval.min, .max = v },
                };
            },
        }
    }
};

const Instruction = struct {
    op: Op,
    condition: ?Condition,

    fn parse(line: []const u8) !Instruction {
        var parts = std.mem.splitSequence(u8, line[6..], " if ");
        const expr = parts.next() orelse return error.BadInput;

        return .{
            .op = try Op.parse(expr),
            .condition = try Condition.parse(parts.next()),
        };
    }

    fn execute(self: Instruction, acc: i64) i64 {
        if (self.condition) |cond| {
            if (!cond.pass(acc)) return acc;
        }

        return self.op.execute(acc);
    }

    fn reverse(self: Instruction, target: Interval) [2]?Interval {
        const input = switch (self.op) {
            .plus => |v| Interval{
                .min = target.min - v,
                .max = target.max - v,
            },
            .minus => |v| Interval{
                .min = v - target.max,
                .max = v - target.min,
            },
        };

        if (self.condition) |cond| {
            const input_that_is_changed = cond.intersect(input)[0];
            const target_that_passes_through = cond.intersect(target)[1];

            return .{ input_that_is_changed, target_that_passes_through };
        }

        return .{ input, null };
    }
};

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !Answer {
    _ = alloc;

    var acc: i64 = 2026;
    var lines = std.mem.splitScalar(u8, input, '\n');
    while (lines.next()) |line| {
        const instr = try Instruction.parse(line);
        acc = instr.execute(acc);
    }

    return .{ .number = @intCast(acc) };
}

const Interval = struct {
    min: i64,
    max: i64,
};

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !Answer {
    var instructions = std.ArrayList(Instruction).empty;
    defer instructions.deinit(alloc);

    var lines = std.mem.splitScalar(u8, input, '\n');
    while (lines.next()) |line| {
        try instructions.append(alloc, try Instruction.parse(line));
    }

    var intervals = try std.ArrayList(Interval).initCapacity(alloc, 120_000);
    defer intervals.deinit(alloc);

    try intervals.append(alloc, .{ .min = 2026, .max = 2026 });

    var next_intervals = try std.ArrayList(Interval).initCapacity(alloc, 120_000);
    defer next_intervals.deinit(alloc);

    var i: usize = instructions.items.len;
    while (i > 0) {
        i -= 1;
        const instr = instructions.items[i];

        for (intervals.items) |interval| {
            const next = instr.reverse(interval);

            if (next[0]) |n| try next_intervals.append(alloc, n);
            if (next[1]) |n| try next_intervals.append(alloc, n);
        }

        if (next_intervals.items.len > 100) {
            std.mem.swap(std.ArrayList(Interval), &intervals, &next_intervals);
            next_intervals.clearRetainingCapacity();
            continue;
        }

        intervals.clearRetainingCapacity();

        std.mem.sort(Interval, next_intervals.items, {}, struct {
            fn lessThan(_: void, a: Interval, b: Interval) bool {
                return a.min < b.min;
            }
        }.lessThan);

        for (next_intervals.items) |interval| {
            if (intervals.items.len == 0) {
                try intervals.append(alloc, interval);
                continue;
            }

            const last = &intervals.items[intervals.items.len - 1];

            if (last.max == std.math.maxInt(i64) or
                interval.min <= last.max + 1)
            {
                last.max = @max(last.max, interval.max);
            } else {
                try intervals.append(alloc, interval);
            }
        }

        next_intervals.clearRetainingCapacity();
    }

    var total: i64 = 0;

    for (intervals.items) |interval| {
        total += interval.max - interval.min + 1;
    }

    return .{ .number = @intCast(total) };
}

test "example" {
    const example =
        \\acc = acc + 48 if acc < 460
        \\acc = 1538 - acc
        \\acc = 2109 - acc if acc > 1055
        \\acc = acc + 513
        \\acc = acc + -8 if acc > 1554
        \\acc = 3937 - acc
        \\acc = 4773 - acc if acc > 2385
        \\acc = acc + 1 if acc > 2380
        \\acc = 4765 - acc if acc < 2382
        \\acc = acc + -1 if acc < 2384
        \\acc = 4769 - acc if acc < 2385
        \\acc = acc + -359
    ;

    try (try part1(example, std.testing.allocator)).expectNumber(3545);
    try (try part2(example, std.testing.allocator)).expectNumber(40);
}
