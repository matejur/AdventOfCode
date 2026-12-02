const std = @import("std");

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

    var source: std.ArrayList(u8) = .empty;
    try source.appendSlice(b.allocator, "pub const solutions = .{\n");

    var imports = std.ArrayList(std.Build.Module.Import).empty;

    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;

        const filename = entry.basename;
        if (!std.mem.startsWith(u8, filename, "day")) continue;
        if (!std.mem.endsWith(u8, filename, ".zig")) continue;

        const stem = filename[0 .. filename.len - 4];
        const index = std.fmt.parseInt(u8, stem[3..], 10) catch continue;

        const module = b.createModule(.{
            .root_source_file = b.path(b.fmt("src/days/{s}", .{filename})),
            .target = target,
            .optimize = optimize,
        });

        try imports.append(b.allocator, .{
            .name = b.fmt("{s}", .{stem}),
            .module = module,
        });

        try source.appendSlice(b.allocator, b.fmt(
            "    .{{ .day = {d}, .part1 = @import(\"{s}\").part1, .part2 = @import(\"{s}\").part2 }},\n",
            .{ index, stem, stem },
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

    const exe_check = b.addExecutable(.{
        .name = "aoc2026",
        .root_module = exe_mod,
    });

    const check = b.step("check", "Check if aoc2026 compiles");
    check.dependOn(&exe_check.step);

    // By making the run step depend on the default step, it will be run from the
    // installation directory rather than directly from within the cache directory.
    run_cmd.step.dependOn(b.getInstallStep());

    // This allows the user to pass arguments to the application in the build
    // command itself, like this: `zig build run -- arg1 arg2 etc`
    run_cmd.addPassthruArgs();

    // Creates an executable that will run `test` blocks from the executable's
    // root module. Note that test executables only test one module at a time,
    // hence why we have to create two separate ones.
    const exe_tests = b.addTest(.{
        .root_module = exe.root_module,
    });

    // A run step that will run the second test executable.
    const run_exe_tests = b.addRunArtifact(exe_tests);

    // A top level step for running all tests. dependOn can be called multiple
    // times and since the two run steps do not depend on one another, this will
    // make the two of them run in parallel.
    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_exe_tests.step);
}
