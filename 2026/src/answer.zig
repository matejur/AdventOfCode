const std = @import("std");

pub const Answer = union(enum) {
    number: u64,
    str: []const u8,

    pub fn print(self: Answer, label: []const u8) void {
        switch (self) {
            .number => |v| std.debug.print("{s}: {d}\n", .{ label, v }),
            .str => |v| std.debug.print("{s}: {s}\n", .{ label, v }),
        }
    }

    pub fn expectNumber(self: Answer, expected: u64) !void {
        switch (self) {
            .number => |actual| try std.testing.expectEqual(expected, actual),
            .str => return error.ExpectedNumber,
        }
    }

    pub fn expectString(self: Answer, expected: []const u8) !void {
        switch (self) {
            .str => |actual| try std.testing.expectEqualStrings(expected, actual),
            .number => return error.ExpectedString,
        }
    }

    pub fn free(self: Answer, alloc: std.mem.Allocator) void {
        switch (self) {
            .str => |s| alloc.free(s),
            .number => {},
        }
    }
};
