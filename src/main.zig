const std = @import("std");
const zmolsnap = @import("zmolsnap");
const build_options = @import("build_options");

const usage =
    \\Usage: zmolsnap [options] <input.cif[.gz]>
    \\
    \\Draws a biomolecular structure as a 2D image.
    \\
    \\Output:
    \\  -o, --output <file>     Write the image here (default: standard output)
    \\      --format <name>     png or svg (default: from the output file's
    \\                          extension, else png)
    \\      --width <px>        Image width (default: 800)
    \\      --height <px>       Image height (default: 600)
    \\      --background <hex>  Background colour such as '#ffffff'
    \\                          (default: transparent)
    \\
    \\Drawing:
    \\      --style <name>      auto, cartoon, atoms or residues (default: auto;
    \\                          auto draws very large structures coarser)
    \\      --color <name>      auto, chain, entity, ss, rainbow or plddt
    \\                          (default: auto; chain for several chains,
    \\                          rainbow for one)
    \\      --palette <name>    default, pastel, vivid or earth
    \\      --ligands <name>    auto, sticks, spheres or none
    \\      --smooth <n>        Loop smoothing passes, 0-8 (default: 1)
    \\      --reassign-ss       Assign helices and strands from geometry even
    \\                          when the entry records them
    \\      --assembly <id>     Draw this biological assembly instead of the
    \\                          deposited coordinates
    \\
    \\PNG only:
    \\      --look <name>       auto, toon, flat, soft or sketch (default: auto;
    \\                          toon for cartoons, flat otherwise)
    \\      --outline <px>      Ink width; 0 for none (default: 1.4)
    \\      --no-shadow         No drop shadow
    \\      --fog <0-1>         Depth fade (default: 0.3)
    \\      --supersample <n>   Antialiasing factor, 1-4 (default: 3)
    \\      --colors <n>        Palette size, 2-256, or 0 for full colour
    \\                          (default: 256; a palette makes a smaller file)
    \\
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
    format: ?zmolsnap.Format = null,
    verbose: bool = false,
    options: zmolsnap.Options = .{},
};

fn fail(io: std.Io, comptime format: []const u8, args: anytype) void {
    var buffer: [1024]u8 = undefined;
    const text = std.fmt.bufPrint(&buffer, "zmolsnap: " ++ format ++ "\n", args) catch "zmolsnap: error\n";
    std.Io.File.stderr().writeStreamingAll(io, text) catch {};
}

const valued = [_][]const u8{
    "-o",            "--output",   "--format",  "--width",  "--height", "--background", "--style",
    "--color",       "--palette",  "--ligands", "--smooth", "--look",   "--outline",    "--fog",
    "--supersample", "--assembly", "--colors",
};

fn isValued(arg: []const u8) bool {
    for (valued) |name| {
        if (std.mem.eql(u8, arg, name)) return true;
    }
    return false;
}

/// Applies one option that takes a value; false if the value is invalid.
fn apply(args: *Args, name: []const u8, value: []const u8) bool {
    const eql = std.mem.eql;
    const style = zmolsnap.style;
    const o = &args.options;
    if (eql(u8, name, "-o") or eql(u8, name, "--output")) {
        args.output = value;
    } else if (eql(u8, name, "--format")) {
        args.format = std.meta.stringToEnum(zmolsnap.Format, value) orelse return false;
    } else if (eql(u8, name, "--width")) {
        o.width = parseSize(value) orelse return false;
    } else if (eql(u8, name, "--height")) {
        o.height = parseSize(value) orelse return false;
    } else if (eql(u8, name, "--background")) {
        o.background = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--style")) {
        o.draw.style = std.meta.stringToEnum(style.Style, value) orelse return false;
    } else if (eql(u8, name, "--color")) {
        o.draw.color = std.meta.stringToEnum(style.ColorBy, value) orelse return false;
    } else if (eql(u8, name, "--palette")) {
        o.draw.palette = std.meta.stringToEnum(style.Palette, value) orelse return false;
    } else if (eql(u8, name, "--ligands")) {
        o.draw.ligands = std.meta.stringToEnum(style.Ligands, value) orelse return false;
    } else if (eql(u8, name, "--colors")) {
        const n = std.fmt.parseInt(u32, value, 10) catch return false;
        if (n == 1 or n > 256) return false;
        o.colors = n;
    } else if (eql(u8, name, "--assembly")) {
        o.assembly = value;
    } else if (eql(u8, name, "--smooth")) {
        const n = std.fmt.parseInt(u8, value, 10) catch return false;
        if (n > 8) return false;
        o.draw.loop_smoothing = n;
    } else if (eql(u8, name, "--look")) {
        o.draw.look = std.meta.stringToEnum(style.Look, value) orelse return false;
    } else if (eql(u8, name, "--outline")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 8)) return false;
        o.outline = v;
    } else if (eql(u8, name, "--fog")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 1)) return false;
        o.fog = v;
    } else if (eql(u8, name, "--supersample")) {
        const n = std.fmt.parseInt(u32, value, 10) catch return false;
        if (n < 1 or n > 4) return false;
        o.supersample = n;
    } else unreachable;
    return true;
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
        } else if (eql(u8, arg, "--reassign-ss")) {
            args.options.reassign_ss = true;
        } else if (eql(u8, arg, "--no-shadow")) {
            args.options.shadow = false;
        } else if (isValued(arg)) {
            const value = iterator.next() orelse {
                fail(io, "{s} needs a value", .{arg});
                return Exit.usage_error;
            };
            if (!apply(&args, arg, value)) {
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
    args.options.format = args.format orelse blk: {
        const output = args.output orelse break :blk .png;
        break :blk if (std.ascii.endsWithIgnoreCase(output, ".svg")) .svg else .png;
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
        fail(io, "{d} chains, {d} residues, {d} atoms ({d} hetero), style {s}, look {s}, secondary structure {s}, {d} bytes", .{
            summary.chains,                                      summary.residues,
            summary.atoms,                                       summary.hetero_atoms,
            @tagName(summary.style),                             @tagName(summary.look),
            if (summary.assigned_ss) "assigned" else "recorded", out.written().len,
        });
    }
    return Exit.success;
}

fn parseSize(text: []const u8) ?u32 {
    const value = std.fmt.parseInt(u32, text, 10) catch return null;
    if (value == 0 or value > 8192) return null;
    return value;
}
