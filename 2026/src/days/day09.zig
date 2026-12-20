const std = @import("std");
const Answer = @import("answer").Answer;

const Dir = enum(u4) {
    up = 1 << 3,
    right = 1 << 2,
    down = 1 << 1,
    left = 1 << 0,

    const all = [_]Dir{
        Dir.up,
        Dir.right,
        Dir.down,
        Dir.left,
    };

    fn flip(dir: Dir) Dir {
        const int = @backingInt(dir);
        const flipped = ((int << 2) | (int >> 2)) & 0b1111;
        return @fromBackingInt(flipped);
    }
};

const Conns = u4;

const Tile = enum(u4) {
    obstruction = 0b0000,
    damaged = 0b1111,
    vertical = 0b1010,
    horizontal = 0b0101,
    down_right = 0b0110,
    down_left = 0b0011,
    up_right = 0b1100,
    up_left = 0b1001,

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

    fn accept_from(self: Tile, dir: Dir) bool {
        return switch (self) {
            .obstruction => false,
            .damaged => true,
            .vertical => dir == .up or dir == .down,
            .horizontal => dir == .left or dir == .right,
            .down_right => dir == .down or dir == .right,
            .down_left => dir == .down or dir == .left,
            .up_right => dir == .up or dir == .right,
            .up_left => dir == .up or dir == .left,
        };
    }

    fn neighbor_dirs(self: Tile) [2]?Dir {
        return switch (self) {
            .obstruction => .{ null, null },
            .damaged => .{ null, null },
            .vertical => .{ .up, .down },
            .horizontal => .{ .left, .right },
            .down_right => .{ .down, .right },
            .down_left => .{ .down, .left },
            .up_right => .{ .up, .right },
            .up_left => .{ .up, .left },
        };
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

const Color = u16;
const NOT_COLORED = 0;

const Mainboard = struct {
    board: []Tile,
    colors: []Color,
    alloc: std.mem.Allocator,
    width: usize,
    height: usize,
    stride: usize,

    fn parse(input: []const u8, alloc: std.mem.Allocator) !Mainboard {
        const width = std.mem.findScalar(u8, input, '\n') orelse return error.BadInput;
        const height = std.mem.countScalar(u8, input, '\n') + 1;

        var board = try alloc.alloc(Tile, (width + 2) * (height + 2));
        @memset(board, Tile.obstruction);
        errdefer alloc.free(board);

        const colors = try alloc.alloc(Color, (width + 2) * (height + 2));
        @memset(colors, NOT_COLORED);
        errdefer alloc.free(colors);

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
            .colors = colors,
            .alloc = alloc,
            .width = width,
            .height = height,
            .stride = width + 2,
        };
    }

    fn step(self: Mainboard, idx: usize, dir: Dir) usize {
        return switch (dir) {
            .up => idx - self.stride,
            .down => idx + self.stride,
            .left => idx - 1,
            .right => idx + 1,
        };
    }

    fn top_left(self: Mainboard) usize {
        return self.stride + 1;
    }

    fn bottom_right(self: Mainboard) usize {
        return self.stride * (self.height + 2) - self.stride - 1;
    }

    fn sweep(self: *Mainboard) bool {
        var changed = false;

        for (self.top_left()..self.bottom_right()) |idx| {
            if (self.board[idx] != .damaged) continue;

            var conns: Conns = 0;
            var nonDamagedConns: Conns = 0;
            for (Dir.all) |dir| {
                const neigh = self.board[self.step(idx, dir)];

                if (neigh.accept_from(dir.flip())) {
                    if (neigh != .damaged and neigh != .obstruction) {
                        nonDamagedConns |= @backingInt(dir);
                    }

                    conns |= @backingInt(dir);
                }
            }

            if (@popCount(nonDamagedConns) == 2) {
                self.board[idx] = @fromBackingInt(nonDamagedConns);
                changed = true;
            }

            if (@popCount(conns) == 2) {
                self.board[idx] = @fromBackingInt(conns);
                changed = true;
            }
        }

        return changed;
    }

    fn deduce(self: *Mainboard) void {
        while (self.sweep()) {}
    }

    fn printing_time(self: Mainboard) u64 {
        var time: u64 = 0;

        for (self.top_left()..self.bottom_right()) |idx| {
            const tile = self.board[idx];
            if (tile == .obstruction) continue;

            const y = @divFloor(idx, self.stride) - 1;
            const x = @mod(idx, self.stride) - 1;
            time += self.board[idx].printing_time() * (1 + @as(u64, @intCast(y)) + 1000 * @as(u64, @intCast(x)));
        }

        return time;
    }

    fn display(self: Mainboard) void {
        for (0..self.board.len) |idx| {
            const color = (self.colors[idx] % 256);

            std.debug.print("\x1b[38;5;{d}m{f}\x1b[0m", .{
                color,
                self.board[idx],
            });

            if (@mod(idx + 1, self.stride) == 0) {
                std.debug.print("\n", .{});
            }
        }
        std.debug.print("\n", .{});
    }

    fn colorise(self: *Mainboard) !void {
        var queue = std.Deque(usize).empty;
        defer queue.deinit(self.alloc);

        var current_color: Color = NOT_COLORED + 1;
        for (self.top_left()..self.bottom_right()) |idx| {
            const tile = self.board[idx];
            if (tile == .obstruction or tile == .damaged) continue;

            if (self.colors[idx] != NOT_COLORED) continue;

            try queue.pushBack(self.alloc, idx);

            while (queue.popFront()) |pos| {
                const curr_tile = self.board[pos];
                self.colors[pos] = current_color;

                for (curr_tile.neighbor_dirs()) |mdir| {
                    if (mdir) |dir| {
                        const neigh = self.step(pos, dir);
                        if (self.colors[neigh] == NOT_COLORED and self.board[neigh] != .damaged) {
                            try queue.pushBack(self.alloc, neigh);
                        }
                    }
                }
            }

            current_color += 1;
        }
    }

    fn deinit(self: *Mainboard) void {
        self.alloc.free(self.board);
        self.alloc.free(self.colors);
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
    var board = try Mainboard.parse(input, alloc);
    defer board.deinit();

    board.deduce();
    try board.colorise();
    board.display();

    return .{ .number = board.printing_time() };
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
