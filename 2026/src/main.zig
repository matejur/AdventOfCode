const std = @import("std");
const Io = std.Io;
const solutions = @import("solutions").solutions;

const Context = struct {
    io: Io,
    alloc: std.mem.Allocator,
    http_client: std.http.Client,
    session: ?[]const u8,

    fn create(init: std.process.Init) Context {
        const alloc = init.arena.allocator();
        const io = init.io;
        const session = init.environ_map.get("AOC_SESSION");

        return .{
            .io = io,
            .alloc = alloc,
            .http_client = std.http.Client{
                .io = io,
                .allocator = alloc,
            },
            .session = session,
        };
    }
};

pub fn main(init: std.process.Init) !void {
    var args = init.minimal.args.iterate();
    _ = args.skip();

    var day_arg: ?u8 = null;

    while (args.next()) |arg| {
        // TODO: add other flags
        day_arg = try std.fmt.parseInt(u8, arg, 10);
    }

    var ctx = Context.create(init);

    if (day_arg) |day| {
        inline for (solutions) |solution| {
            if (solution.day == day) {
                try run_solution(solution, &ctx);
                return;
            }
        }

        std.debug.print("No solution for day {} found\n", .{day});
    }

    inline for (solutions) |solution| {
        try run_solution(solution, &ctx);
    }
}

fn download_day(day: u8, ctx: *Context) ![]const u8 {
    const url = try std.fmt.allocPrint(ctx.alloc, "https://adventofcode.com/2026/day/{d}/input", .{day});
    defer ctx.alloc.free(url);

    const session = ctx.session orelse return error.MissingAocSession;
    const cookie = try std.fmt.allocPrint(ctx.alloc, "session={s}", .{session});
    defer ctx.alloc.free(cookie);

    var response_body = std.Io.Writer.Allocating.init(ctx.alloc);

    const result = try ctx.http_client.fetch(
        .{
            .location = .{ .url = url },
            .headers = .{
                .user_agent = .{ .override = "matej.urbas00@gmail.com" },
            },
            .extra_headers = &.{.{
                .name = "Cookie",
                .value = cookie,
            }},
            .response_writer = &response_body.writer,
        },
    );

    if (result.status != .ok) {
        std.debug.print(
            "Download failed: HTTP {s}\n\n{s}\n",
            .{ @tagName(result.status), response_body.written() },
        );
        return error.BadDownload;
    }

    return response_body.written();
}

fn load_input(day: u8, ctx: *Context) ![]const u8 {
    const cwd = Io.Dir.cwd();
    const filename = try std.fmt.allocPrint(ctx.alloc, "input{d:0>2}.txt", .{day});
    defer ctx.alloc.free(filename);

    const inputs_dir = try cwd.createDirPathOpen(ctx.io, "inputs", .{});

    return inputs_dir.readFileAlloc(ctx.io, filename, ctx.alloc, .limited(32 * 1024 * 1024)) catch |err| switch (err) {
        error.FileNotFound => {
            const input = try download_day(day, ctx);

            try inputs_dir.writeFile(ctx.io, .{
                .data = input,
                .sub_path = filename,
            });

            return input;
        },

        else => return err,
    };
}

fn run_solution(solution: anytype, ctx: *Context) !void {
    const input = try load_input(solution.day, ctx);
    const trimmed = std.mem.trim(u8, input, " \r\t\n");

    const start = std.Io.Clock.Timestamp.now(ctx.io, .awake);
    std.debug.print("---------- Day {d} ----------\n", .{solution.day});
    std.debug.print("Part 1: {}\n", .{try solution.part1(trimmed, ctx.alloc)});
    std.debug.print("Part 2: {}\n", .{try solution.part2(trimmed, ctx.alloc)});

    const end = std.Io.Clock.Timestamp.now(ctx.io, .awake);
    const elapsed = start.durationTo(end);
    std.debug.print("Time: {f}\n", .{elapsed.raw});
}
