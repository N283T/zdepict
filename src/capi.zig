//! The shared library (`zig build lib`): the program, run with the command
//! line's arguments, writing into memory instead of standard output and
//! standard error. The Python package (`python/`) loads it with ctypes.
//!
//! In C:
//!
//!     int zdepict_run(size_t argc, const char *const *argv,
//!                     uint8_t **out, size_t *out_len,
//!                     uint8_t **messages, size_t *messages_len);
//!     void zdepict_free(uint8_t *bytes, size_t len);
//!     const char *zdepict_version(void);
//!
//! `argv` holds the arguments after the program's name, as on the command
//! line. `zdepict_run` returns the program's exit status (0, 1 for a
//! failure, 2 for a usage error) and sets `out` to what the program would
//! have written to standard output (a PNG, an SVG, a viewer page, the text
//! of `--list` or `--help`) and `messages` to what it would have written to
//! standard error. Each is freed with `zdepict_free`, and is null where it
//! is empty. Runs are taken one at a time.

const std = @import("std");
const build_options = @import("build_options");
const cli = @import("cli.zig");
const console = @import("console.zig");
const program = @import("main.zig");

const gpa = std.heap.smp_allocator;

/// The capture is the program's one place for output: one run at a time.
var running: std.Io.Mutex = .init;

export fn zdepict_version() [*:0]const u8 {
    return build_options.version ++ "";
}

export fn zdepict_free(bytes: ?[*]u8, len: usize) void {
    if (bytes) |b| gpa.free(b[0..len]);
}

export fn zdepict_run(
    argc: usize,
    argv: [*]const [*:0]const u8,
    out: *?[*]u8,
    out_len: *usize,
    messages: *?[*]u8,
    messages_len: *usize,
) c_int {
    out.* = null;
    out_len.* = 0;
    messages.* = null;
    messages_len.* = 0;
    var threaded: std.Io.Threaded = .init_single_threaded;
    const io = threaded.io();
    running.lockUncancelable(io);
    defer running.unlock(io);
    var stdout: std.Io.Writer.Allocating = .init(gpa);
    defer stdout.deinit();
    var stderr: std.Io.Writer.Allocating = .init(gpa);
    defer stderr.deinit();
    var capture: console.Capture = .{ .out = &stdout.writer, .err = &stderr.writer };
    console.capture = &capture;
    defer console.capture = null;

    const status = run(io, argv[0..argc]) catch |err| status: {
        if (err != error.Reported) stderr.writer.print("zdepict: {s}\n", .{@errorName(err)}) catch {};
        break :status program.Exit.failure;
    };
    out.* = hand(&stdout, out_len);
    messages.* = hand(&stderr, messages_len);
    return status;
}

/// What `w` holds, as the caller's to free with `zdepict_free`.
fn hand(w: *std.Io.Writer.Allocating, len: *usize) ?[*]u8 {
    if (w.written().len == 0) return null;
    const bytes = w.toOwnedSlice() catch return null;
    len.* = bytes.len;
    return bytes.ptr;
}

fn run(io: std.Io, argv: []const [*:0]const u8) !u8 {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const list = try arena.alloc([]const u8, argv.len);
    for (list, argv) |*one, arg| one.* = std.mem.span(arg);
    // Too large for the stack of a thread that is not the main one.
    const args = try arena.create(cli.Args);
    args.reset();
    args.help = program.usage;
    switch (try cli.parse(args, arena, list)) {
        .go => {},
        .help => {
            try console.out(io, program.usage);
            return program.Exit.success;
        },
        .version => {
            try console.out(io, "zdepict " ++ build_options.version ++ "\n");
            return program.Exit.success;
        },
        .usage => |message| {
            console.err(io, try std.fmt.allocPrint(arena, "zdepict: {s}\n", .{message}));
            return program.Exit.usage_error;
        },
    }
    if (args.mcp or args.view or args.show) {
        console.err(io, "zdepict: view, show and mcp open a browser or draw in a terminal: in the library, ask for --format html or --format text\n");
        return program.Exit.usage_error;
    }
    // No terminal is asked about: the output is captured.
    var environ: std.process.Environ.Map = .init(arena);
    return program.run(io, gpa, arena, args, &environ);
}

fn runForTest(argv: []const [*:0]const u8) !struct { c_int, []u8, []u8 } {
    var out: ?[*]u8 = null;
    var out_len: usize = 0;
    var messages: ?[*]u8 = null;
    var messages_len: usize = 0;
    const status = zdepict_run(argv.len, argv.ptr, &out, &out_len, &messages, &messages_len);
    return .{ status, if (out) |o| o[0..out_len] else &.{}, if (messages) |m| m[0..messages_len] else &.{} };
}

test "the library writes the picture into memory, and a usage error as a message" {
    const drawn = try runForTest(&.{ "test_data/1crn.cif.gz", "--width", "64", "--height", "48" });
    defer zdepict_free(drawn[1].ptr, drawn[1].len);
    try std.testing.expectEqual(@as(c_int, 0), drawn[0]);
    try std.testing.expect(std.mem.startsWith(u8, drawn[1], "\x89PNG"));
    try std.testing.expectEqual(@as(usize, 0), drawn[2].len);

    const refused = try runForTest(&.{"--bogus"});
    defer zdepict_free(refused[2].ptr, refused[2].len);
    try std.testing.expectEqual(@as(c_int, 2), refused[0]);
    try std.testing.expectEqual(@as(usize, 0), refused[1].len);
    try std.testing.expectEqualStrings("zdepict: unknown option: --bogus\n", refused[2]);
}

test "an option that names a chain or a ligand that is not there is warned of" {
    const drawn = try runForTest(&.{ "test_data/1crn.cif.gz", "--width", "64", "--height", "48", "--chain-color", "A=#ff0000,Q=#00ff00", "--chain-style", "*=cartoon,A#9=atoms", "--ligand-color", "XYZ=#0000ff", "--hatch-angle", "*=30,Q=10", "--solid", "Q" });
    defer zdepict_free(drawn[1].ptr, drawn[1].len);
    defer zdepict_free(drawn[2].ptr, drawn[2].len);
    try std.testing.expectEqual(@as(c_int, 0), drawn[0]);
    try std.testing.expectEqualStrings(
        \\zdepict: 1crn: warning: --chain-color 'Q' names no polymer chain
        \\zdepict: 1crn: warning: --chain-style 'A#9' names no chain
        \\zdepict: 1crn: warning: --hatch-angle 'Q' names no chain
        \\zdepict: 1crn: warning: --solid 'Q' names no polymer chain
        \\zdepict: 1crn: warning: --ligand-color 'XYZ' names no ligand
        \\
    , drawn[2]);
}
