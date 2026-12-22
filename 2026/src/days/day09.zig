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

const Link = struct { partner: usize, len: usize };

const Chains = struct {
    links: []Link,
    trail: Trail(Link),

    fn init(alloc: std.mem.Allocator, n: usize) !Chains {
        const links = try alloc.alloc(Link, n);
        errdefer alloc.free(links);
        for (links, 0..) |*l, i| l.* = .{ .partner = i, .len = 0 };
        return .{
            .links = links,
            .trail = try Trail(Link).init(alloc, 5 * n),
        };
    }

    fn deinit(self: *Chains, alloc: std.mem.Allocator) void {
        alloc.free(self.links);
        self.trail.deinit(alloc);
    }

    fn write(self: *Chains, i: usize, link: Link) void {
        self.trail.record(i, self.links[i]);
        self.links[i] = link;
    }

    fn join(self: *Chains, board: Board, c: usize) bool {
        self.write(c, .{ .partner = c, .len = 1 });
        const trace = traceOf(board.cells[c]).?;

        for (std.enums.values(Dir)) |dir| {
            if (trace.connections() & dir.bit() == 0) continue;
            const n = board.step(c, dir);
            if (self.links[n].len == 0) continue;

            const a = self.links[c].partner;
            const b = self.links[n].partner;
            if (b == c) {
                return self.links[c].len == board.total;
            }
            const len = self.links[c].len + self.links[n].len;
            self.write(a, .{ .partner = b, .len = len });
            self.write(b, .{ .partner = a, .len = len });
        }

        return true;
    }
};

const IndexList = struct {
    buf: []usize,
    len: usize = 0,

    fn push(self: *IndexList, i: usize) void {
        self.buf[self.len] = i;
        self.len += 1;
    }

    fn items(self: IndexList) []const usize {
        return self.buf[0..self.len];
    }
};

const FillState = struct {
    solution: []Cell,
    found: bool,
    worklist: *Worklist,
    twoOptions: IndexList,
};

const Board = struct {
    cells: []Cell,
    alloc: std.mem.Allocator,
    width: usize,
    height: usize,
    stride: usize,
    total: usize,

    trail: ?*Trail(Cell) = null,
    chains: ?*Chains = null,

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

    fn setCell(self: *Board, i: usize, value: Cell) bool {
        if (self.trail) |t| t.record(i, self.cells[i]);
        self.cells[i] = value;

        if (@popCount(value) == 1) {
            if (self.chains) |ch| return ch.join(self.*, i);
        }

        return true;
    }

    fn deduce(self: *Board, worklist: *Worklist, twoOptions: ?*IndexList) bool {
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

            if (!self.setCell(i, next)) {
                worklist.clear();
                return false;
            }

            if (@popCount(next) == 2) {
                if (twoOptions) |t| t.push(i);
            }

            self.queueNeighbors(worklist, i);
        }

        return true;
    }

    const Mark = struct { cells: usize, links: usize };

    fn mark(self: Board) Mark {
        return .{ .cells = self.trail.?.len, .links = self.chains.?.trail.len };
    }

    fn undo(self: *Board, m: Mark) void {
        self.trail.?.undo(self.cells, m.cells);
        self.chains.?.trail.undo(self.chains.?.links, m.links);
    }

    fn fewestOptions(self: Board) ?usize {
        var best: ?usize = null;
        var best_count: usize = 7;
        for (self.cells, 0..) |cell, i| {
            const c: usize = @popCount(cell);
            if (c > 1 and c < best_count) {
                best = i;
                best_count = c;
                if (c == 2) break;
            }
        }
        return best;
    }

    fn pickGuess(self: Board, twos: IndexList) ?usize {
        for (twos.items()) |i| {
            if (@popCount(self.cells[i]) == 2) return i;
        }
        return self.fewestOptions();
    }

    fn fill(self: *Board, state: *FillState) void {
        state.twoOptions.len = 0;
        if (!self.deduce(state.worklist, &state.twoOptions)) return;

        const i = self.pickGuess(state.twoOptions) orelse {
            @memcpy(state.solution, self.cells);
            state.found = true;
            return;
        };

        var options = self.cells[i];
        while (options != 0 and !state.found) {
            const bit = options & (~options +% 1);
            options &= ~bit;

            const m = self.mark();
            if (self.setCell(i, bit)) {
                self.queueNeighbors(state.worklist, i);
                self.fill(state);
            }
            self.undo(m);
        }
    }

    fn solve(self: *Board) !void {
        const solution = try self.alloc.alloc(Cell, self.cells.len);
        defer self.alloc.free(solution);

        var worklist = try Worklist.init(self.alloc, self.cells.len);
        defer worklist.deinit(self.alloc);
        self.queueAll(&worklist);

        var trail = try Trail(Cell).init(self.alloc, 5 * self.cells.len);
        defer trail.deinit(self.alloc);
        self.trail = &trail;
        defer self.trail = null;

        var chains = try Chains.init(self.alloc, self.cells.len);
        defer chains.deinit(self.alloc);
        self.chains = &chains;
        defer self.chains = null;

        for (self.cells, 0..) |cell, i| {
            if (@popCount(cell) == 1 and !chains.join(self.*, i)) return error.NoSolution;
        }

        const twoOptions = try self.alloc.alloc(usize, self.cells.len);
        defer self.alloc.free(twoOptions);

        var state = FillState{
            .solution = solution,
            .found = false,
            .worklist = &worklist,
            .twoOptions = .{ .buf = twoOptions },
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

    if (!board.deduce(&work, null)) return error.NoSolution;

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
