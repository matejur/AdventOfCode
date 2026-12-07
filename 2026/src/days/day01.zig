const std = @import("std");
const Answer = @import("answer").Answer;

const Candidate = struct {
    id: u32 = 0,
    count: usize = 0,
};

const Pick = enum {
    most_common,
    least_common,
};

fn put_in_top_3(
    candidates: *[3]Candidate,
    id: u32,
    count: usize,
    comptime pick: Pick,
) void {
    var replace = &candidates[0];

    for (candidates[1..]) |*candidate| {
        switch (pick) {
            .most_common => {
                if (candidate.count < replace.count) {
                    replace = candidate;
                }
            },
            .least_common => {
                if (candidate.count > replace.count) {
                    replace = candidate;
                }
            },
        }
    }

    const should_replace = switch (pick) {
        .most_common => count > replace.count,
        .least_common => count < replace.count,
    };

    if (should_replace) {
        replace.* = .{
            .id = id,
            .count = count,
        };
    }
}

fn solve(
    input: []const u8,
    alloc: std.mem.Allocator,
    comptime pick: Pick,
) !Answer {
    var ids: std.ArrayList(u32) = .empty;
    defer ids.deinit(alloc);

    var lines = std.mem.splitScalar(u8, input, '\n');
    while (lines.next()) |line| {
        try ids.append(alloc, try std.fmt.parseInt(u32, line, 10));
    }

    std.mem.sortUnstable(u32, ids.items, {}, std.sort.asc(u32));

    const initial_count: usize = switch (pick) {
        .most_common => 0,
        .least_common => std.math.maxInt(usize),
    };

    var candidates = [_]Candidate{
        .{ .count = initial_count },
        .{ .count = initial_count },
        .{ .count = initial_count },
    };

    var i: usize = 0;
    while (i < ids.items.len) {
        const id = ids.items[i];
        var count: usize = 0;

        while (i < ids.items.len and ids.items[i] == id) : (i += 1) {
            count += 1;
        }

        put_in_top_3(&candidates, id, count, pick);
    }

    var result: u64 = 1;
    for (candidates) |candidate| {
        result *= candidate.id;
    }

    return .{ .number = result };
}

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !Answer {
    return solve(input, alloc, .most_common);
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !Answer {
    return solve(input, alloc, .least_common);
}
