const std = @import("std");
const Answer = @import("answer").Answer;

const Location = []const u8;
const Vec = struct {
    x: i32,
    y: i32,

    fn from_str(input: []const u8) !Vec {
        var coords = std.mem.splitScalar(u8, input, ',');

        return .{
            .x = try std.fmt.parseInt(i32, coords.next() orelse return error.BadInput, 10),
            .y = try std.fmt.parseInt(i32, coords.next() orelse return error.BadInput, 10),
        };
    }

    fn add(self: Vec, other: Vec) Vec {
        return .{
            .x = self.x + other.x,
            .y = self.y + other.y,
        };
    }

    fn neg(self: Vec) Vec {
        return .{
            .x = -self.x,
            .y = -self.y,
        };
    }

    fn between(self: Vec, other: Vec) Vec {
        return .{
            .x = @divFloor(self.x + other.x, 2),
            .y = @divFloor(self.y + other.y, 2),
        };
    }
};

const Operation = union(enum) {
    location: Vec,
    offset: struct { vec: Vec, from: Location },
    between: struct { loc1: Location, loc2: Location },
    reflect: struct { start: Location, over: Location },

    fn parse(parts: *std.mem.SplitIterator(u8, .scalar)) !Operation {
        const part = parts.next() orelse return error.BadInput;

        if (std.mem.eql(u8, part, "at")) {
            return .{ .location = try Vec.from_str(parts.next() orelse return error.BadInput) };
        } else if (std.mem.eql(u8, part, "between")) {
            const loc1 = parts.next() orelse return error.BadInput;
            _ = parts.next(); // and
            const loc2 = parts.next() orelse return error.BadInput;

            return .{ .between = .{ .loc1 = loc1, .loc2 = loc2 } };
        } else {
            const vec = try Vec.from_str(part);
            _ = parts.next(); // from
            const loc = parts.next() orelse return error.BadInput;

            return .{
                .offset = .{
                    .vec = vec,
                    .from = loc,
                },
            };
        }

        return error.BadInput;
    }
};

const Instructions = struct {
    data: std.StringHashMap(std.ArrayList(Operation)),
    alloc: std.mem.Allocator,

    fn add(self: *Instructions, loc: Location, op: Operation) !void {
        const entry = try self.data.getOrPut(loc);

        if (!entry.found_existing) {
            entry.value_ptr.* = .empty;
        }

        try entry.value_ptr.append(self.alloc, op);
    }

    fn add_expand(self: *Instructions, loc: Location, op: Operation) !void {
        try self.add(loc, op);

        switch (op) {
            .location => return,
            .offset => |offset| {
                try self.add(
                    offset.from,
                    .{
                        .offset = .{
                            .from = loc,
                            .vec = offset.vec.neg(),
                        },
                    },
                );
            },
            .between => |locations| {
                try self.add(
                    locations.loc1,
                    .{
                        .reflect = .{
                            .start = loc,
                            .over = locations.loc2,
                        },
                    },
                );
                try self.add(
                    locations.loc2,
                    .{
                        .reflect = .{
                            .start = loc,
                            .over = locations.loc1,
                        },
                    },
                );
            },
            .reflect => unreachable,
        }
    }

    fn parse_from(input: []const u8, alloc: std.mem.Allocator, complete: bool) !Instructions {
        var self = Instructions{
            .data = std.StringHashMap(std.ArrayList(Operation)).init(alloc),
            .alloc = alloc,
        };
        errdefer self.deinit();

        var lines = std.mem.splitScalar(u8, input, '\n');
        while (lines.next()) |line| {
            var parts = std.mem.splitScalar(u8, line, ' ');

            const loc = parts.next() orelse return error.BadInput;
            _ = parts.next(); // is

            const op = try Operation.parse(&parts);
            if (complete) {
                try self.add_expand(loc, op);
            } else {
                try self.add(loc, op);
            }
        }

        return self;
    }

    fn deinit(self: *Instructions) void {
        var iter = self.data.iterator();

        while (iter.next()) |entry| {
            entry.value_ptr.deinit(self.alloc);
        }

        self.data.deinit();
    }

    fn get(self: *Instructions, loc: Location) !std.ArrayList(Operation) {
        return self.data.get(loc) orelse error.MissingInstruction;
    }
};

fn find(loc: Location, instructions: *Instructions) !Vec {
    const ops = try instructions.get(loc);

    const pos = switch (ops.items[0]) {
        .location => |vec| vec,
        .between => |locations| blk: {
            const loc1 = try find(locations.loc1, instructions);
            const loc2 = try find(locations.loc2, instructions);

            break :blk loc1.between(loc2);
        },
        .offset => |offset| blk: {
            const loc1 = try find(offset.from, instructions);

            break :blk loc1.add(offset.vec);
        },
        .reflect => unreachable,
    };

    return pos;
}

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !Answer {
    var instructions = try Instructions.parse_from(input, alloc, false);
    defer instructions.deinit();

    const pos = try find("SHOVEL", &instructions);

    return .{ .str = try alloc.print("{},{}", .{ pos.x, pos.y }) };
}

fn get_required(
    loc: Location,
    required: *std.StringHashMap(usize),
    instructions: *Instructions,
) !void {
    if (required.contains(loc)) return;

    try required.put(loc, required.count());

    const ops = instructions.get(loc) catch |err| {
        if (err == error.MissingInstruction) return;
        return err;
    };

    for (ops.items) |op| {
        switch (op) {
            .between => |locations| {
                try get_required(locations.loc1, required, instructions);
                try get_required(locations.loc2, required, instructions);
            },
            .location => {},
            .offset => |offset| {
                try get_required(offset.from, required, instructions);
            },
            .reflect => |locations| {
                try get_required(locations.start, required, instructions);
                try get_required(locations.over, required, instructions);
            },
        }
    }
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !Answer {
    _ = input;
    _ = alloc;

    return .{ .str = "Not implemented!" };
}

test "example" {
    const answer = try part1(
        \\A is at 10606,13707
        \\B is +17,-161 from A
        \\C is -91,+60 from D
        \\E is at 10379,13888
        \\G is +0,-0 from H
        \\SHOVEL is between F and C
        \\F is at 9960,13817
        \\D is between E and B
    , std.testing.allocator);
    defer answer.free(std.testing.allocator);

    try answer.expectString("10185,13797");
}
