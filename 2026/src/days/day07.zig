const std = @import("std");
const Answer = @import("answer").Answer;

fn get_location_ids(input: []const u8, alloc: std.mem.Allocator) !std.StringHashMap(usize) {
    var lines = std.mem.splitScalar(u8, input, '\n');
    var locations = std.StringHashMap(usize).init(alloc);
    errdefer locations.deinit();

    while (lines.next()) |line| {
        var parts = std.mem.splitAny(u8, line, " ,");

        while (parts.next()) |part| {
            if (std.ascii.isUpper(part[0])) {
                _ = try locations.getOrPutValue(part, locations.count());
            }
        }
    }

    return locations;
}

const EPS = 1e-6;

const Matrix = struct {
    data: []f64,
    rows: [][]f64,
    pivot_rows: []?usize,
    location_ids: *const std.StringHashMap(usize),
    alloc: std.mem.Allocator,

    fn create(input: []const u8, location_ids: *const std.StringHashMap(usize), alloc: std.mem.Allocator) !Matrix {
        const num_vars = location_ids.count();
        const pivot_rows = try alloc.alloc(?usize, num_vars);
        errdefer alloc.free(pivot_rows);
        @memset(pivot_rows, null);

        const num_rows = std.mem.count(u8, input, "\n") + 1;
        const num_cols = num_vars + 2;

        const data = try alloc.alloc(f64, num_rows * num_cols);
        errdefer alloc.free(data);
        @memset(data, 0);

        const rows = try alloc.alloc([]f64, num_rows);
        errdefer alloc.free(rows);
        for (0..num_rows) |r| rows[r] = data[r * num_cols .. (r + 1) * num_cols];

        var mat = Matrix{
            .data = data,
            .rows = rows,
            .alloc = alloc,
            .pivot_rows = pivot_rows,
            .location_ids = location_ids,
        };

        var lines = std.mem.splitScalar(u8, input, '\n');

        var i: usize = 0;
        while (lines.next()) |line| : (i += 1) {
            try mat.fillRow(i, line);
        }

        return mat;
    }

    fn getLocationColumn(
        self: *const Matrix,
        name: []const u8,
    ) !usize {
        return self.location_ids.get(name) orelse error.MissingLocation;
    }

    fn fillRow(self: *Matrix, row_idx: usize, line: []const u8) !void {
        const row = self.rows[row_idx];
        const xCol = self.location_ids.count();
        const yCol = xCol + 1;

        var parts = std.mem.splitAny(u8, line, " ,");

        const loc1 = parts.next() orelse return error.BadInput;
        const loc1_col = try self.getLocationColumn(loc1);
        _ = parts.next() orelse return error.BadInput; // is

        const instr = parts.next() orelse return error.BadInput;
        if (std.mem.eql(u8, "at", instr)) {
            const xStr = parts.next() orelse return error.BadInput;
            const yStr = parts.next() orelse return error.BadInput;

            const x = try std.fmt.parseFloat(f64, xStr);
            const y = try std.fmt.parseFloat(f64, yStr);

            row[loc1_col] = 1;
            row[xCol] = x;
            row[yCol] = y;
            return;
        }

        if (std.mem.eql(u8, "between", instr)) {
            const loc2 = parts.next() orelse return error.BadInput;
            const loc2_col = try self.getLocationColumn(loc2);
            _ = parts.next(); // and
            const loc3 = parts.next() orelse return error.BadInput;
            const loc3_col = try self.getLocationColumn(loc3);

            row[loc1_col] = 2;
            row[loc2_col] = -1;
            row[loc3_col] = -1;
            return;
        }

        const yStr = parts.next() orelse return error.BadInput;
        _ = parts.next(); // from

        const loc2 = parts.next() orelse return error.BadInput;
        const loc2_col = try self.getLocationColumn(loc2);

        const x = try std.fmt.parseFloat(f64, instr);
        const y = try std.fmt.parseFloat(f64, yStr);

        row[loc1_col] = 1;
        row[loc2_col] = -1;
        row[xCol] = x;
        row[yCol] = y;
    }

    fn rref(self: *Matrix) void {
        const num_rows = self.rows.len;
        const num_cols = self.rows[0].len;
        const num_vars = self.pivot_rows.len;

        var pivot_row: usize = 0;
        for (0..num_vars) |col| {
            if (pivot_row >= num_rows) break;

            // Find best pivot.
            var selected = pivot_row;
            for (pivot_row..num_rows) |r| {
                if (@abs(self.rows[r][col]) > @abs(self.rows[selected][col])) {
                    selected = r;
                }
            }

            if (@abs(self.rows[selected][col]) < EPS) continue;

            // Swap rows.
            const tmp = self.rows[pivot_row];
            self.rows[pivot_row] = self.rows[selected];
            self.rows[selected] = tmp;

            const pivot = self.rows[pivot_row][col];

            // Normalize pivot row.
            for (self.rows[pivot_row]) |*v| {
                v.* /= pivot;
            }

            // Eliminate other rows.
            for (0..num_rows) |r| {
                if (r == pivot_row) continue;

                const factor = self.rows[r][col];
                if (@abs(factor) < EPS) continue;

                for (0..num_cols) |c| {
                    self.rows[r][c] -= factor * self.rows[pivot_row][c];
                }
            }

            self.pivot_rows[col] = pivot_row;
            pivot_row += 1;
        }
    }

    fn getCoords(self: *const Matrix, loc: []const u8) ![]const u8 {
        const col = try self.getLocationColumn(loc);
        const row_idx = self.pivot_rows[col] orelse return error.NoSolution;

        const row = self.rows[row_idx];
        const xCol = self.pivot_rows.len;
        const yCol = xCol + 1;

        return self.alloc.print("{},{}", .{ row[xCol], row[yCol] });
    }

    fn deinit(self: *Matrix) void {
        self.alloc.free(self.data);
        self.alloc.free(self.rows);
        self.alloc.free(self.pivot_rows);
        self.* = undefined;
    }
};

pub fn part1(input: []const u8, alloc: std.mem.Allocator) !Answer {
    var locations = try get_location_ids(input, alloc);
    defer locations.deinit();

    var mat = try Matrix.create(input, &locations, alloc);
    defer mat.deinit();

    mat.rref();

    return .{ .str = try mat.getCoords("SHOVEL") };
}

pub fn part2(input: []const u8, alloc: std.mem.Allocator) !Answer {
    var locations = try get_location_ids(input, alloc);
    defer locations.deinit();

    var mat = try Matrix.create(input, &locations, alloc);
    defer mat.deinit();

    mat.rref();

    return .{ .str = try mat.getCoords("X") };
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
