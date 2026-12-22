const std = @import("std");
const Answer = @import("answer").Answer;

const Dir = enum(u2) {
    up,
    right,
    down,
    left,

    fn bit(self: Dir) u4 {
        return @as(u4, 1) << @backingInt(self);
    }

    fn flip(self: Dir) Dir {
        return @fromBackingInt(@backingInt(self) +% 2);
    }
};

const Trace = enum(u3) {
    vertical,
    horizontal,
    down_right,
    down_left,
    up_right,
    up_left,

    fn connections(self: Trace) u4 {
        return switch (self) {
            .vertical => Dir.up.bit() | Dir.down.bit(),
            .horizontal => Dir.left.bit() | Dir.right.bit(),
            .down_right => Dir.down.bit() | Dir.right.bit(),
            .down_left => Dir.down.bit() | Dir.left.bit(),
            .up_right => Dir.up.bit() | Dir.right.bit(),
            .up_left => Dir.up.bit() | Dir.left.bit(),
        };
    }

    fn char(self: Trace) u8 {
        return "|-F7LJ"[@backingInt(self)];
    }

    fn printingTime(self: Trace) u64 {
        return ([_]u64{ 2, 3, 5, 7, 11, 13 })[@backingInt(self)];
    }

    fn bit(self: Trace) Cell {
        return @as(Cell, 1) << @backingInt(self);
    }
};

const Cell = u6;
const obstruction: Cell = 0;
const damaged: Cell = 0b111111;

fn traceOf(cell: Cell) ?Trace {
    if (@popCount(cell) != 1) return null;
    return @fromBackingInt(@ctz(cell));
}

fn cellFromChar(c: u8) !Cell {
    return switch (c) {
        '#' => obstruction,
        '.' => damaged,
        else => for (std.enums.values(Trace)) |t| {
            if (t.char() == c) break t.bit();
        } else error.UnknownCharacter,
    };
}

const traces_with = blk: {
    var out: [16]Cell = undefined;

    for (std.enums.values(Dir)) |dir| {
        var set: Cell = 0;
        for (std.enums.values(Trace)) |t| {
            if (t.connections() & dir.bit() != 0) set |= t.bit();
        }
        out[@backingInt(dir)] = set;
    }

    break :blk out;
};

const cell_info = blk: {
    @setEvalBranchQuota(10000);
    var any: [64]u4 = undefined;
    var all: [64]u4 = undefined;
    for (0..64) |c| {
        var a: u4 = 0;
        var b: u4 = if (c == 0) 0 else 0b1111;
        for (std.enums.values(Trace)) |t| {
            if (c & t.bit() != 0) {
                a |= t.connections();
                b &= t.connections();
            }
        }
        any[c] = a;
        all[c] = b;
    }

    break :blk .{ .any = any, .all = all };
};

const Worklist = struct {
    stack: []usize,
    queued: []bool,
    len: usize = 0,

    fn init(alloc: std.mem.Allocator, n: usize) !Worklist {
        const stack = try alloc.alloc(usize, n);
        errdefer alloc.free(stack);
        const queued = try alloc.alloc(bool, n);
        @memset(queued, false);

        return .{
            .stack = stack,
            .queued = queued,
        };
    }

    fn deinit(self: *Worklist, alloc: std.mem.Allocator) void {
        alloc.free(self.stack);
        alloc.free(self.queued);
    }

    fn push(self: *Worklist, i: usize) void {
        if (self.queued[i]) return;
        self.queued[i] = true;
        self.stack[self.len] = i;
        self.len += 1;
    }

    fn pop(self: *Worklist) ?usize {
        if (self.len == 0) return null;
        self.len -= 1;
        const i = self.stack[self.len];
        self.queued[i] = false;
        return i;
    }

    fn clear(self: *Worklist) void {
        for (self.stack[0..self.len]) |i| self.queued[i] = false;
        self.len = 0;
    }
};

fn Trail(comptime T: type) type {
    return struct {
        const Self = @This();
        const Entry = struct { index: usize, old: T };

        entries: []Entry,
        len: usize = 0,

        fn init(alloc: std.mem.Allocator, capacity: usize) !Self {
            return .{ .entries = try alloc.alloc(Entry, capacity) };
        }

        fn deinit(self: *Self, alloc: std.mem.Allocator) void {
            alloc.free(self.entries);
        }

        fn record(self: *Self, index: usize, old: T) void {
            self.entries[self.len] = .{ .index = index, .old = old };
            self.len += 1;
        }

        fn undo(self: *Self, slots: []T, mark: usize) void {
            while (self.len > mark) {
                self.len -= 1;
                const entry = self.entries[self.len];
                slots[entry.index] = entry.old;
            }
        }
    };
}

const FillState = struct {
    seen: []bool,
    solution: []Cell,
    found: bool,
    worklist: *Worklist,
};

const Board = struct {
    cells: []Cell,
    alloc: std.mem.Allocator,
    width: usize,
    height: usize,
    stride: usize,
    total: usize,

    trail: ?*Trail(Cell) = null,

    fn parse(input: []const u8, alloc: std.mem.Allocator) !Board {
        const width = std.mem.findScalar(u8, input, '\n') orelse return error.NoNewLine;
        const height = std.mem.countScalar(u8, input, '\n') + 1;
        const stride = width + 2;

        var cells = try alloc.alloc(Cell, (width + 2) * (height + 2));
        errdefer alloc.free(cells);
        @memset(cells, obstruction);

        var x: usize = 0;
        var y: usize = 0;
        var num_obs: usize = 0;
        for (input) |char| {
            if (char == '\n') {
                y += 1;
                x = 0;
                continue;
            }

            const idx = (y + 1) * stride + x + 1;
            cells[idx] = try cellFromChar(char);
            x += 1;

            if (char == '#') {
                num_obs += 1;
            }
        }

        return .{
            .cells = cells,
            .alloc = alloc,
            .width = width,
            .height = height,
            .stride = stride,
            .total = width * height - num_obs,
        };
    }

    fn step(self: Board, i: usize, dir: Dir) usize {
        return switch (dir) {
            .up => i - self.stride,
            .down => i + self.stride,
            .left => i - 1,
            .right => i + 1,
        };
    }

    fn queueNeighbors(self: Board, worklist: *Worklist, i: usize) void {
        for (std.enums.values(Dir)) |dir| {
            const n = self.step(i, dir);
            if (self.cells[n] != obstruction) worklist.push(n);
        }
    }

    fn queueAll(self: Board, work: *Worklist) void {
        for (self.cells, 0..) |cell, i| {
            if (cell != obstruction) work.push(i);
        }
    }

    fn setCell(self: *Board, i: usize, value: Cell) void {
        if (self.trail) |t| t.record(i, self.cells[i]);
        self.cells[i] = value;
    }

    fn deduce(self: *Board, worklist: *Worklist) bool {
        while (worklist.pop()) |i| {
            const cell = self.cells[i];

            var next = cell;
            for (std.enums.values(Dir)) |dir| {
                const neigh = self.cells[self.step(i, dir)];
                const back = dir.flip().bit();
                const with = traces_with[@backingInt(dir)];

                if (cell_info.any[neigh] & back == 0) next &= ~with; // can't connect
                if (cell_info.all[neigh] & back != 0) next &= with; // must connect
            }

            if (next == cell) continue;
            if (next == 0) {
                worklist.clear();
                return false;
            }

            self.setCell(i, next);
            self.queueNeighbors(worklist, i);
        }

        return true;
    }

    fn checkLoop(self: Board, seen: []bool) bool {
        @memset(seen, false);
        for (self.cells, 0..) |cell, start| {
            const trace = traceOf(cell) orelse continue;
            if (seen[start]) continue;
            seen[start] = true;

            var out: Dir = @fromBackingInt(@intCast(@ctz(trace.connections()))); // picks the lowest dir
            var curr = start;
            var length: usize = 1;

            while (true) {
                const next = self.step(curr, out);
                if (next == start) {
                    if (length != self.total) return false; // smaller loop
                    break;
                }

                const next_trace = traceOf(self.cells[next]) orelse break;
                if (seen[next]) break;
                seen[next] = true;
                length += 1;
                out = @fromBackingInt(@intCast(@ctz(next_trace.connections() & ~out.flip().bit())));
                curr = next;
            }
        }
        return true;
    }

    fn fill(self: *Board, state: *FillState) void {
        if (!self.deduce(state.worklist) or !self.checkLoop(state.seen)) return;

        // Pick the one with lowest entropy
        var best: ?usize = null;
        var best_count: usize = 7;
        for (self.cells, 0..) |cell, i| {
            const c: usize = @popCount(cell);
            if (c > 1 and c < best_count) {
                best = i;
                best_count = c;
            }
        }

        const i = best orelse {
            @memcpy(state.solution, self.cells);
            state.found = true;
            return;
        };

        var options = self.cells[i];
        while (options != 0 and !state.found) {
            const bit = options & (~options +% 1);
            options &= ~bit;

            const mark = self.trail.?.len;
            self.setCell(i, bit);
            self.queueNeighbors(state.worklist, i);
            self.fill(state);
            self.trail.?.undo(self.cells, mark);
        }
    }

    fn solve(self: *Board) !void {
        const seen = try self.alloc.alloc(bool, self.cells.len);
        defer self.alloc.free(seen);

        const solution = try self.alloc.alloc(Cell, self.cells.len);
        defer self.alloc.free(solution);

        var worklist = try Worklist.init(self.alloc, self.cells.len);
        defer worklist.deinit(self.alloc);
        self.queueAll(&worklist);

        var trail = try Trail(Cell).init(self.alloc, 5 * self.cells.len);
        defer trail.deinit(self.alloc);
        self.trail = &trail;
        defer self.trail = null;

        var state = FillState{
            .seen = seen,
            .solution = solution,
            .found = false,
            .worklist = &worklist,
        };
        self.fill(&state);

        @memcpy(self.cells, state.solution);
    }

    fn printingTime(self: Board) u64 {
        var time: u64 = 0;
        for (self.cells, 0..) |cell, i| {
            const trace = traceOf(cell) orelse continue;
            const x = i % self.stride - 1;
            const y = i / self.stride - 1;
            time += trace.printingTime() * (1 + y + 1000 * x);
        }
        return time;
    }

    fn deinit(self: Board) void {
        self.alloc.free(self.cells);
    }
};

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !Answer {
    var board = try Board.parse(input, alloc);
    defer board.deinit();

    var work = try Worklist.init(alloc, board.cells.len);
    defer work.deinit(alloc);
    board.queueAll(&work);

    if (!board.deduce(&work)) return error.NoSolution;

    return .{ .number = board.printingTime() };
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !Answer {
    var board = try Board.parse(input, alloc);
    defer board.deinit();

    try board.solve();

    return .{ .number = board.printingTime() };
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
