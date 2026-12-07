const std = @import("std");
const zmolsnap = @import("zmolsnap");
const build_options = @import("build_options");

const usage =
    \\Usage: zmolsnap [options] <input.cif[.gz]>
    \\
    \\Draws a biomolecular structure as a 2D SVG image.
    \\
    \\Options:
    \\  -o, --output <file>     Write the SVG here (default: standard output)
    \\      --width <px>        Image width (default: 800)
    \\      --height <px>       Image height (default: 600)
    \\      --style <name>      auto, cartoon or spheres (default: auto;
    \\                          auto draws spheres for very large structures)
    \\      --color <name>      chain or ss (default: chain)
    \\      --background <hex>  Background colour such as '#ffffff'
    \\                          (default: transparent)
    \\  -v, --verbose           Report what was drawn on standard error
    \\  -h, --help              Show this help
    \\  -V, --version           Show the version
    \\
    \\Exit status: 0 on success, 1 if the input cannot be read or drawn,
    \\2 on a usage error.
    \\
;

const Exit = struct {
    const success: u8 = 0;
    const failure: u8 = 1;
    const usage_error: u8 = 2;
};

const Args = struct {
    input: ?[]const u8 = null,
    output: ?[]const u8 = null,
    verbose: bool = false,
    options: zmolsnap.Options = .{},
};

fn fail(io: std.Io, comptime format: []const u8, args: anytype) void {
    var buffer: [1024]u8 = undefined;
    const text = std.fmt.bufPrint(&buffer, "zmolsnap: " ++ format ++ "\n", args) catch "zmolsnap: error\n";
    std.Io.File.stderr().writeStreamingAll(io, text) catch {};
}

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const gpa = init.gpa;

    var args: Args = .{};
    var iterator = std.process.Args.Iterator.init(init.minimal.args);
    _ = iterator.next();
    while (iterator.next()) |arg| {
        const eql = std.mem.eql;
        if (eql(u8, arg, "-h") or eql(u8, arg, "--help")) {
            try std.Io.File.stdout().writeStreamingAll(io, usage);
            return Exit.success;
        } else if (eql(u8, arg, "-V") or eql(u8, arg, "--version")) {
            try std.Io.File.stdout().writeStreamingAll(io, "zmolsnap " ++ build_options.version ++ "\n");
            return Exit.success;
        } else if (eql(u8, arg, "-v") or eql(u8, arg, "--verbose")) {
            args.verbose = true;
        } else if (eql(u8, arg, "-o") or eql(u8, arg, "--output") or eql(u8, arg, "--width") or
            eql(u8, arg, "--height") or eql(u8, arg, "--style") or eql(u8, arg, "--color") or
            eql(u8, arg, "--background"))
        {
            const value = iterator.next() orelse {
                fail(io, "{s} needs a value", .{arg});
                return Exit.usage_error;
            };
            const ok = if (eql(u8, arg, "-o") or eql(u8, arg, "--output")) blk: {
                args.output = value;
                break :blk true;
            } else if (eql(u8, arg, "--width")) blk: {
                args.options.svg.width = parseSize(value) orelse break :blk false;
                break :blk true;
            } else if (eql(u8, arg, "--height")) blk: {
                args.options.svg.height = parseSize(value) orelse break :blk false;
                break :blk true;
            } else if (eql(u8, arg, "--style")) blk: {
                args.options.scene.style = std.meta.stringToEnum(zmolsnap.scene.Style, value) orelse break :blk false;
                break :blk true;
            } else if (eql(u8, arg, "--color")) blk: {
                args.options.scene.color = std.meta.stringToEnum(zmolsnap.scene.ColorBy, value) orelse break :blk false;
                break :blk true;
            } else blk: {
                args.options.svg.background = zmolsnap.svg.parseColor(value) orelse break :blk false;
                break :blk true;
            };
            if (!ok) {
                fail(io, "invalid value for {s}: {s}", .{ arg, value });
                return Exit.usage_error;
            }
        } else if (arg.len > 1 and arg[0] == '-') {
            fail(io, "unknown option: {s}", .{arg});
            return Exit.usage_error;
        } else if (args.input == null) {
            args.input = arg;
        } else {
            fail(io, "more than one input: {s}", .{arg});
            return Exit.usage_error;
        }
    }
    const path = args.input orelse {
        fail(io, "no input file (see --help)", .{});
        return Exit.usage_error;
    };

    const source = zmolsnap.input.readFile(gpa, io, path) catch |err| {
        fail(io, "cannot read {s}: {s}", .{ path, @errorName(err) });
        return Exit.failure;
    };
    defer gpa.free(source);

    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    const summary = zmolsnap.render(gpa, source, &out.writer, args.options) catch |err| {
        fail(io, "cannot draw {s}: {s}", .{ path, @errorName(err) });
        return Exit.failure;
    };

    if (args.output) |output| {
        const file = std.Io.Dir.cwd().createFile(io, output, .{}) catch |err| {
            fail(io, "cannot write {s}: {s}", .{ output, @errorName(err) });
            return Exit.failure;
        };
        defer file.close(io);
        file.writeStreamingAll(io, out.written()) catch |err| {
            fail(io, "cannot write {s}: {s}", .{ output, @errorName(err) });
            return Exit.failure;
        };
    } else {
        try std.Io.File.stdout().writeStreamingAll(io, out.written());
    }

    if (args.verbose) {
        fail(io, "{d} chains, {d} residues, {d} hetero atoms, {d} primitives, style {s}, {d} bytes", .{
            summary.chains,     summary.residues,        summary.hetero_atoms,
            summary.primitives, @tagName(summary.style), out.written().len,
        });
    }
    return Exit.success;
}

fn parseSize(text: []const u8) ?u32 {
    const value = std.fmt.parseInt(u32, text, 10) catch return null;
    if (value == 0 or value > 16384) return null;
    return value;
}
