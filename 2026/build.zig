const std = @import("std");

const DayFile = struct {
    index: u8,
    stem: []const u8,
    filename: []const u8,
};

pub fn build(b: *std.Build) !void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const io = b.graph.io;
    const days_dir = b.path("src/days");
    var dir = try std.Io.Dir.cwd().openDir(io, days_dir.getDisplayName(), .{ .iterate = true });

    defer dir.close(io);

    b.dependOnDirectoryContents(days_dir);

    var walker = try dir.walk(b.allocator);
    defer walker.deinit();

    var days = std.ArrayList(DayFile).empty;
    var imports = std.ArrayList(std.Build.Module.Import).empty;

    const test_step = b.step("test", "Run tests");

    const answer = b.createModule(.{
        .root_source_file = b.path("src/answer.zig"),
        .target = target,
        .optimize = optimize,
    });

    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;

        const filename = entry.basename;
        if (!std.mem.startsWith(u8, filename, "day")) continue;
        if (!std.mem.endsWith(u8, filename, ".zig")) continue;

        const stem = filename[0 .. filename.len - 4];
        const index = std.fmt.parseInt(u8, stem[3..], 10) catch continue;

        try days.append(b.allocator, .{
            .filename = try b.allocator.dupe(u8, filename),
            .stem = try b.allocator.dupe(u8, stem),
            .index = index,
        });

        const module = b.createModule(.{
            .root_source_file = b.path(b.fmt("src/days/{s}", .{filename})),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "answer", .module = answer },
            },
        });

        try imports.append(b.allocator, .{
            .name = b.fmt("{s}", .{stem}),
            .module = module,
        });

        const tests = b.addTest(.{
            .root_module = module,
        });

        const run_tests = b.addRunArtifact(tests);
        test_step.dependOn(&run_tests.step);
    }

    std.mem.sort(DayFile, days.items, {}, struct {
        fn lessThan(_: void, x: DayFile, y: DayFile) bool {
            return x.index < y.index;
        }
    }.lessThan);

    var source: std.ArrayList(u8) = .empty;
    try source.appendSlice(b.allocator, "pub const solutions = .{\n");

    for (days.items) |day| {
        try source.appendSlice(b.allocator, b.fmt(
            "    .{{ .day = {d}, .part1 = @import(\"{s}\").part1, .part2 = @import(\"{s}\").part2 }},\n",
            .{ day.index, day.stem, day.stem },
        ));
    }

    try source.appendSlice(b.allocator, "};\n");

    const days_file = b.addWriteFile("solutions.zig", source.items);

    const solutions_module = b.createModule(.{
        .root_source_file = days_file.getDirectory().path(b, "solutions.zig"),
        .target = target,
        .optimize = optimize,
        .imports = imports.items,
    });

    const exe_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "solutions", .module = solutions_module },
        },
    });

    const exe = b.addExecutable(.{
        .name = "aoc2026",
        .root_module = exe_mod,
    });
    b.installArtifact(exe);

    const run_step = b.step("run", "Run the app");

    const run_cmd = b.addRunArtifact(exe);
    run_step.dependOn(&run_cmd.step);

    run_cmd.step.dependOn(b.getInstallStep());
    run_cmd.addPassthruArgs();

    const exe_check = b.addExecutable(.{
        .name = "aoc2026",
        .root_module = exe_mod,
    });

    const check = b.step("check", "Check if aoc2026 compiles");
    check.dependOn(&exe_check.step);
}
