const std = @import("std");
const Answer = @import("answer").Answer;

const Dir = struct {
    const up: u4 = 1 << 0;
    const right: u4 = 1 << 1;
    const down: u4 = 1 << 2;
    const left: u4 = 1 << 3;

    const all = [_]u4{
        Dir.up,
        Dir.right,
        Dir.down,
        Dir.left,
    };

    fn flip(dir: u4) u4 {
        return ((dir << 2) | (dir >> 2)) & 0b1111;
    }

    fn offset(dir: u4) struct { i32, i32 } {
        return switch (dir) {
            up => .{ 0, -1 },
            right => .{ 1, 0 },
            down => .{ 0, 1 },
            left => .{ -1, 0 },
            else => unreachable,
        };
    }
};

const Tile = enum {
    obstruction,
    damaged,
    vertical,
    horizontal,
    down_right,
    down_left,
    up_right,
    up_left,

    fn from_char(char: u8) !Tile {
        return switch (char) {
            '#' => .obstruction,
            '.' => .damaged,
            '|' => .vertical,
            '-' => .horizontal,
            'F' => .down_right,
            '7' => .down_left,
            'L' => .up_right,
            'J' => .up_left,
            else => error.UnknownCharacter,
        };
    }

    fn matching(connections: u4) Tile {
        return switch (connections) {
            Dir.up | Dir.down => .vertical,
            Dir.left | Dir.right => .horizontal,
            Dir.down | Dir.right => .down_right,
            Dir.down | Dir.left => .down_left,
            Dir.up | Dir.right => .up_right,
            Dir.up | Dir.left => .up_left,
            else => unreachable,
        };
    }

    pub fn format(
        self: Tile,
        writer: *std.Io.Writer,
    ) !void {
        const c: []const u8 = switch (self) {
            .obstruction => " ",
            .damaged => ".",
            .vertical => "│",
            .horizontal => "─",
            .down_right => "┌",
            .down_left => "┐",
            .up_right => "└",
            .up_left => "┘",
        };

        try writer.print("{s}", .{c});
    }

    fn accept_from(self: Tile, dir: u4) bool {
        const accepted: u4 = switch (self) {
            .obstruction => 0,
            .damaged => 0b1111,
            .vertical => Dir.up | Dir.down,
            .horizontal => Dir.left | Dir.right,
            .down_right => Dir.down | Dir.right,
            .down_left => Dir.down | Dir.left,
            .up_right => Dir.up | Dir.right,
            .up_left => Dir.up | Dir.left,
        };

        return accepted & dir != 0;
    }

    fn printing_time(self: Tile) u64 {
        return switch (self) {
            .obstruction => 0,
            .damaged => 0,
            .vertical => 2,
            .horizontal => 3,
            .down_right => 5,
            .down_left => 7,
            .up_right => 11,
            .up_left => 13,
        };
    }
};

const Mainboard = struct {
    board: []Tile,
    alloc: std.mem.Allocator,
    width: usize,
    height: usize,

    fn parse(input: []const u8, alloc: std.mem.Allocator) !Mainboard {
        const width = std.mem.findScalar(u8, input, '\n') orelse return error.BadInput;
        const height = std.mem.countScalar(u8, input, '\n') + 1;

        var board = try alloc.alloc(Tile, (width + 2) * (height + 2));
        @memset(board, Tile.obstruction);
        errdefer alloc.free(board);

        var newlines: usize = 0;
        for (input, 0..) |char, i| {
            if (char == '\n') {
                newlines += 1;
                continue;
            }

            board[width + 3 + i + newlines] = try Tile.from_char(char);
        }

        return .{
            .board = board,
            .alloc = alloc,
            .width = width,
            .height = height,
        };
    }

    fn get_tile(self: Mainboard, ix: i32, iy: i32) Tile {
        const x: usize = @intCast(ix + 1);
        const y: usize = @intCast(iy + 1);

        return self.board[(self.width + 2) * y + x];
    }

    fn put_tile(self: *Mainboard, ix: i32, iy: i32, tile: Tile) void {
        const x: usize = @intCast(ix + 1);
        const y: usize = @intCast(iy + 1);
        self.board[(self.width + 2) * y + x] = tile;
    }

    fn sweep(self: *Mainboard) bool {
        var changed = false;
        var y: i32 = 0;
        while (y < self.height) : (y += 1) {
            var x: i32 = 0;
            while (x < self.width) : (x += 1) {
                if (self.get_tile(x, y) != .damaged) continue;

                var conns: u4 = 0;
                var nonDamagedConns: u4 = 0;
                for (Dir.all) |dir| {
                    const dx, const dy = Dir.offset(dir);
                    const neigh = self.get_tile(x + dx, y + dy);

                    if (neigh.accept_from(Dir.flip(dir))) {
                        if (neigh != .damaged and neigh != .obstruction) {
                            nonDamagedConns |= dir;
                        }

                        conns |= dir;
                    }
                }

                if (@popCount(nonDamagedConns) == 2) {
                    self.put_tile(x, y, Tile.matching(nonDamagedConns));
                    changed = true;
                }

                if (@popCount(conns) == 2) {
                    self.put_tile(x, y, Tile.matching(conns));
                    changed = true;
                }

                if (@popCount(conns) == 1 and @popCount(nonDamagedConns) == 1) {
                    self.put_tile(x, y, Tile.matching(conns | nonDamagedConns));
                    changed = true;
                }
            }
        }

        return changed;
    }

    fn printing_time(self: Mainboard) u64 {
        var time: u64 = 0;

        var y: i32 = 0;
        while (y < self.height) : (y += 1) {
            var x: i32 = 0;
            while (x < self.width) : (x += 1) {
                time += self.get_tile(x, y).printing_time() * (1 + @as(u64, @intCast(y)) + 1000 * @as(u64, @intCast(x)));
            }
        }

        return time;
    }

    fn display(self: Mainboard) void {
        var y: i32 = 0;
        while (y < self.height) : (y += 1) {
            var x: i32 = 0;
            while (x < self.width) : (x += 1) {
                std.debug.print("{f}", .{self.get_tile(x, y)});
            }
            std.debug.print("\n", .{});
        }
        std.debug.print("\n", .{});
    }

    fn deduce(self: *Mainboard) void {
        while (self.sweep()) {}
    }

    fn deinit(self: *Mainboard) void {
        self.alloc.free(self.board);
        self.* = undefined;
    }
};

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !Answer {
    var board = try Mainboard.parse(input, alloc);
    defer board.deinit();

    board.deduce();

    return .{ .number = board.printing_time() };
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !Answer {
    _ = input;
    _ = alloc;

    return .{ .str = "Not implemented!" };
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
}
