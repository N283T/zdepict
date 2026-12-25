//! The command line's options: what each one sets, read the same way by
//! the program and, for a link that names options, by the viewer page
//! (`wasm.zig`).

const std = @import("std");
const zdepict = @import("zdepict");
const movie = @import("movie.zig");
const views = @import("views.zig");
const cameras = @import("cameras.zig");
const Initial = @import("initial.zig").Initial;

pub const max_chain_colors = 4096;
pub const max_lamps = 256;

/// How a picture is shown in a terminal (`--terminal`, see `terminal.zig`).
pub const Terminal = enum {
    /// The best the terminal has, told from its environment.
    auto,
    /// An image through the kitty graphics protocol.
    kitty,
    /// An inline image of iTerm2.
    iterm,
    /// An image as sixel.
    sixel,
    /// Lines of Unicode Braille dots in colour (`braille.zig`).
    braille,
    /// Unicode half blocks in colour.
    blocks,
    /// The `ascii` look in ANSI colour.
    ascii,
};

/// The most panels of a figure: one for each letter.
pub const max_panels = 26;

/// What a length on the page is given in: pixels of the picture, or a
/// length that the resolution (`--dpi`) makes pixels of.
pub const Unit = enum {
    px,
    pt,
    mm,
    cm,
    in,

    /// Inches in one, or `null` for pixels.
    fn inches(self: Unit) ?f32 {
        return switch (self) {
            .px => null,
            .pt => 1.0 / 72.0,
            .mm => 1.0 / 25.4,
            .cm => 1.0 / 2.54,
            .in => 1,
        };
    }
};

/// A length such as `12`, `12px`, `8pt` or `85mm`.
pub const Length = struct {
    value: f32,
    unit: Unit = .px,

    /// Reads a number and a unit after it, pixels where there is none;
    /// `null` where it is not one, or not more than 0.
    pub fn parse(text: []const u8) ?Length {
        const trimmed = std.mem.trim(u8, text, " ");
        var end = trimmed.len;
        while (end > 0 and std.ascii.isAlphabetic(trimmed[end - 1])) end -= 1;
        const unit = if (end == trimmed.len) Unit.px else std.meta.stringToEnum(Unit, trimmed[end..]) orelse return null;
        for (trimmed[0..end]) |c| {
            if (!std.ascii.isDigit(c) and c != '.') return null;
        }
        const value = std.fmt.parseFloat(f32, trimmed[0..end]) catch return null;
        if (!(value > 0 and value <= 1e6)) return null;
        return .{ .value = value, .unit = unit };
    }

    /// In pixels at `dpi`; `null` for a length on paper and no `dpi`.
    pub fn pixels(self: Length, dpi: ?f32) ?f32 {
        const inches = self.unit.inches() orelse return self.value;
        return self.value * inches * (dpi orelse return null);
    }
};

/// `--size`: a width, and a height or none, in one unit.
pub const Size = struct {
    width: Length,
    height: ?Length = null,

    /// Reads `85mm`, `85x60mm`, `3.5in` or `1200x900`: the unit is
    /// written once, after the last number.
    pub fn parse(text: []const u8) ?Size {
        const at = std.mem.indexOfScalar(u8, text, 'x') orelse return .{ .width = Length.parse(text) orelse return null };
        const height = Length.parse(text[at + 1 ..]) orelse return null;
        const width = Length.parse(text[0..at]) orelse return null;
        if (width.unit != .px) return null;
        return .{ .width = .{ .value = width.value, .unit = height.unit }, .height = height };
    }

    pub fn onPaper(self: Size) bool {
        return self.width.unit != .px;
    }
};

/// The resolution taken for a size on paper given without `--dpi`.
pub const default_dpi = 300;

/// The size of the labels' letters on paper where none is given, in
/// points.
pub const print_label_points = 7;

/// One panel of a figure: an input with its options, as one argument
/// (`--panel`), or an input alone.
pub const Panel = struct {
    text: []const u8,
    /// `text` is an input and options, to be split as a shell would.
    spec: bool,
};

pub const Args = struct {
    /// What `--help` prints, where the program has it: a message that
    /// refuses a number takes the option's range from it.
    help: []const u8 = "",
    inputs: std.ArrayList([]const u8) = .empty,
    output: ?[]const u8 = null,
    out_dir: ?[]const u8 = null,
    input_list: ?[]const u8 = null,
    jobs: ?usize = null,
    format: ?zdepict.Format = null,
    html: bool = false,
    /// `zdepict view`: the viewer, opened in the browser.
    view: bool = false,
    /// `zdepict mcp`: the viewer, driven by an AI assistant as well.
    mcp: bool = false,
    /// `zdepict show`: the picture in the terminal.
    show: bool = false,
    /// How a picture is shown in the terminal; `null` is `auto`.
    terminal: ?Terminal = null,
    /// `zdepict show -i`: turned and zoomed with keys until quit.
    interactive: bool = false,
    verbose: bool = false,
    /// Write what the entry holds instead of a picture.
    list: bool = false,
    /// A selection whose atoms' places in the picture are written.
    where: ?[]const u8 = null,
    where_centroid: ?[]const u8 = null,
    where_copies: ?[]const u8 = null,
    where_b: ?[]const u8 = null,
    all_components: bool = false,
    options: zdepict.Options = .{},
    /// What `options.draw.chain_colors` points into.
    chain_colors: [max_chain_colors]zdepict.style.ChainColor = undefined,
    chain_color_count: usize = 0,
    /// What `options.draw.ring_colors` points into.
    ring_colors: [64]zdepict.style.Rgb = undefined,
    /// What `options.draw.strand_colors` points into.
    strand_colors: [64]zdepict.style.Rgb = undefined,
    /// What `options.pixel_colors` points into.
    pixel_colors: [64]zdepict.style.Rgb = undefined,
    /// What `options.draw.ramp` points into.
    ramp: [32]zdepict.style.Rgb = undefined,
    /// What `options.draw.copy_colors` points into.
    copy_colors: [64]zdepict.style.Rgb = undefined,
    /// What `options.draw.hatch_angles` points into.
    hatch_angles: [zdepict.style.max_hatch_angles]zdepict.style.HatchAngle = undefined,
    hatch_angle_count: usize = 0,
    element_colors: [32]zdepict.style.ElementColor = undefined,
    element_color_count: usize = 0,
    chain_styles: [max_chain_colors]zdepict.style.ChainStyle = undefined,
    chain_style_count: usize = 0,
    /// `--style hidden`: every chain not named in `--chain-style` is
    /// `ligands-only` (see `settle`).
    style_hidden: bool = false,
    /// Lights by name, under those given one by one.
    lighting: ?zdepict.light.Named = null,
    /// Whether --background was given, be it `none`.
    background_given: bool = false,
    /// `--upright-end` was given: it implies `--upright`, unless
    /// `--upright-axis` is given, which it then turns (see `settle`).
    upright_end: bool = false,
    /// What `options.draw.style_where` points into.
    style_where: [256]zdepict.style.StyleWhere = undefined,
    style_where_count: usize = 0,
    paints: [max_chain_colors]zdepict.style.Paint = undefined,
    lamps: [max_lamps]zdepict.lamp.Given = undefined,
    lamp_count: usize = 0,
    /// What `options.altloc_where` points into.
    altlocs: [64]zdepict.AltlocWhere = undefined,
    paint_count: usize = 0,
    /// What `options.annotations.labels` points into.
    labels: [256]zdepict.annotate.Label = undefined,
    label_count: usize = 0,
    ligand_colors: [256]zdepict.style.LigandColor = undefined,
    ligand_color_count: usize = 0,
    /// What `options.draw.hide` points into.
    hide: [256]zdepict.style.Hide = undefined,
    hide_count: usize = 0,
    /// What `options.solid` points into.
    solid: [max_chain_colors][]const u8 = undefined,
    solid_count: usize = 0,
    movie: ?movie.Kind = null,
    trajectory: ?[]const u8 = null,
    /// What is drawn together with the input (`--with`).
    with: [zdepict.models.max_models - 1][]const u8 = undefined,
    with_count: usize = 0,
    /// What `options.turns` and `options.moves` point into.
    turns: [max_steps]zdepict.models.Step = undefined,
    moves: [max_steps]zdepict.models.Step = undefined,
    /// What `options.bends` points into, and the points of its paths.
    bends: [zdepict.models.max_models]zdepict.bend.Bend = undefined,
    bend_points: [zdepict.bend.max_points]zdepict.vec.Vec3 = undefined,
    bend_points_count: usize = 0,
    /// What `options.assembly` points into where it was put together from
    /// several `--assembly`.
    assemblies: [1024]u8 = undefined,
    /// Whether the depth and the normals are written beside the picture
    /// (`--depth`, `--normals`).
    depth: bool = false,
    normals: bool = false,
    /// The file of `--cameras`.
    cameras: ?[]const u8 = null,
    /// The list of `--views`, as given (`views.parse`).
    views: ?[]const u8 = null,
    columns: ?usize = null,
    /// `--size`, made pixels of in `settle`.
    size: ?Size = null,
    /// Pixels to the inch (`--dpi`); in `settle`, also the one a size on
    /// paper is taken at where none is given.
    dpi: ?f32 = null,
    /// `--label-size` given as a length on paper, made pixels of in
    /// `settle`.
    label_length: ?Length = null,
    /// Whether the width and the height were given, by `--width`,
    /// `--height` or `--size`: those of a figure are then its own, else
    /// its panels'.
    sized: [2]bool = .{ false, false },
    /// `zdepict figure`: one picture of several panels.
    figure: bool = false,
    panels: [max_panels]Panel = undefined,
    panel_count: usize = 0,
    /// The space between panels, and their letters (`--letters`): how
    /// one is written, its size, its corner, and whether it is bold.
    gap: ?Length = null,
    letters: ?[]const u8 = null,
    letter_size: ?Length = null,
    letter_place: zdepict.annotate.Corner = .@"top-left",
    letter_bold: bool = true,
    /// Every panel at one scale, the largest at which each one fits.
    same_scale: bool = false,
    models: bool = false,
    fps: f32 = 20,
    first: usize = 1,
    last: ?usize = null,
    stride: usize = 1,
    superpose: bool = true,
    whole: bool = true,
    smooth_frames: usize = 1,
    turn_frames: usize = 72,
    spin_fine: u32 = 45,

    /// Sets `args` as `.{}` would, field by field, leaving the arrays
    /// undefined: `.{}` copies the whole default, arrays and all, which
    /// in the WebAssembly build is a constant of some hundreds of KB.
    pub fn reset(args: *Args) void {
        const info = @typeInfo(Args).@"struct";
        inline for (info.field_names, info.field_types, info.field_attrs) |name, Type, attrs| {
            if (@typeInfo(Type) != .array) @field(args, name) = attrs.defaultValue(Type).?;
        }
    }
};

pub const valued = [_][]const u8{
    "-o",               "--output",        "--format",          "--width",           "--height",        "--background",         "--style",
    "--color",          "--palette",       "--ligands",         "--links",           "--smooth",        "--look",               "--outline",
    "--fog",            "--supersample",   "--assembly",        "--colors",          "--rotate",        "--zoom",               "--component",
    "--pan",            "--out-dir",       "--inputs",          "-j",                "--jobs",          "-t",                   "--trajectory",
    "--fps",            "--first",         "--last",            "--stride",          "--frames",        "--smooth-frames",      "--occlusion",
    "--spin-fine",      "--chain-color",   "--ligand-carbon",   "--helix",           "--nucleic",       "--chain-style",        "--chain-ids",
    "--pocket",         "--sticks",        "--paint",           "--ink-tint",        "--detail",        "--contrast",           "--gloss",
    "--glow",           "--saturation",    "--scale",           "--element-color",   "--see-through",   "--within",             "--fill",
    "--glass",          "--hide",          "--solid",           "--along",           "--upright-axis",  "--ligand-color",       "--ligand-scale",
    "--over",           "--trim-margin",   "--where",           "--where-centroid",  "--where-copies",  "--where-b",            "--glass-shade",
    "--glass-rim",      "--glass-ink",     "--glass-rim-color", "--over-color",      "--over-style",    "--over-scale",         "--backbone-scale",
    "--surface-smooth", "--dots",          "--hatch-lines",     "--waters-within",   "--hatch-angle",   "--hatch-color",        "--dots-color",
    "--dots-angle",     "--altloc",        "--water-scale",     "--ring-colors",     "--upright-end",   "--copy-colors",        "--hatch-paper",
    "--style-where",    "--outline-color", "--center-on",       "--waters-where",    "--ss",            "--component-coords",   "--views",
    "--columns",        "--with",          "--label",           "--label-size",      "--label-color",   "--legend",             "--scale-bar",
    "--scale-bar-at",   "--camera",        "--cameras",         "--ascii-columns",   "--terminal",      "--size",               "--dpi",
    "--panel",          "--gap",           "--letters",         "--letter-size",     "--letter-place",  "--letter-style",       "--show",
    "--svg",            "--levels",        "--spotlight",       "--spotlight-reach", "--spotlight-dim", "--nucleic-scale",      "--ramp",
    "--ramp-range",     "--pixel-columns", "--pixel-aspect",    "--pixel-colors",    "--move",          "--turn",               "--strand-colors",
    "--bend",           "--light",         "--light-color",     "--shade-color",     "--second-light",  "--second-light-color", "--second-light-strength",
    "--lighting",       "--lamp",          "--lamp-reach",      "--metal",           "--snow",
};

/// The options whose value is one colour.
pub const one_color = [_][]const u8{
    "--snow",
    "--background",
    "--ligand-carbon",
    "--glass",
    "--glass-ink",
    "--glass-rim-color",
    "--over-color",
    "--dots-color",
    "--hatch-color",
    "--hatch-paper",
    "--outline-color",
    "--label-color",
    "--light-color",
    "--shade-color",
    "--second-light-color",
};

/// The options whose value is a list of `id=colour` pairs, or of colours.
pub const color_lists = [_][]const u8{ "--chain-color", "--ligand-color", "--element-color", "--paint", "--ring-colors", "--copy-colors", "--ramp", "--strand-colors", "--pixel-colors", "--lamp" };

/// What option `name` takes, for the message that refuses its value;
/// `null` where the name and the help say enough.
fn takes(name: []const u8) ?[]const u8 {
    const eql = std.mem.eql;
    if (eql(u8, name, "--ramp")) return "2 to 32 colours, such as '#ffe98a,#d8280c'";
    if (eql(u8, name, "--strand-colors")) return "colours, or how many strands there are (1 to 360), a colon and colours, such as '5:#d3142a,#ffffff'";
    if (eql(u8, name, "--assembly")) return "an assembly's id, or with the number of a structure before it that of one alone, such as '#2=1'";
    if (eql(u8, name, "--bend")) return "ring, an angle of up to 360 degrees, or two or more points such as '0,0 50,20 100,0'; with '#2=' before it, for the second structure";
    if (eql(u8, name, "--lighting")) return "usual, dusk, candle or night";
    if (eql(u8, name, "--lamp")) return "a selection and a colour, such as ':HEM=#ff9a3c'";
    if (eql(u8, name, "--metal")) return "gold, silver, copper or bronze";
    if (eql(u8, name, "--lamp-reach")) return "Angstroms, 1 to 500";
    if (eql(u8, name, "--light") or eql(u8, name, "--second-light")) return "where the light comes from: x,y,z (right, up, toward the reader), or left or right, top or bottom, front or back, joined as in top-left";
    if (eql(u8, name, "--second-light-strength")) return "a number from 0 to 1";
    if (eql(u8, name, "--move")) return "the number of a structure and Angstroms along x, y and z, such as '#2=40,0,0'";
    if (eql(u8, name, "--turn")) return "the number of a structure and degrees about x, y and z, such as '#2=0,0,90'";
    if (eql(u8, name, "--pixel-columns")) return "a whole number from 4 to 2000";
    if (eql(u8, name, "--pixel-aspect")) return "a number from 0.25 to 4: how many times as wide as high a square is";
    if (eql(u8, name, "--pixel-colors")) return "up to 64 colours, parted by commas";
    if (eql(u8, name, "--ramp-range")) return "a low and a higher number, such as 10,60";
    return null;
}

/// The first colour in the value of option `name` that is not one, for
/// the message that refuses it; `null` where every colour is one or the
/// option takes none.
pub fn badColor(name: []const u8, value: []const u8) ?[]const u8 {
    const eql = std.mem.eql;
    for (one_color) |one| {
        if (!eql(u8, one, name)) continue;
        if (eql(u8, name, "--background") and eql(u8, value, "none")) return null;
        return if (zdepict.style.parseColor(value) == null) value else null;
    }
    for (color_lists) |list| {
        if (!eql(u8, list, name)) continue;
        // A selection may hold commas: its colour is after the last '='.
        if (eql(u8, name, "--paint") or eql(u8, name, "--lamp")) {
            const at = std.mem.lastIndexOfScalar(u8, value, '=') orelse return null;
            const given = value[at + 1 ..];
            return if (zdepict.style.parseColor(given) == null) given else null;
        }
        const colors = if (eql(u8, name, "--strand-colors")) value[if (std.mem.indexOfScalar(u8, value, ':')) |at| at + 1 else 0..] else value;
        var parts = std.mem.splitScalar(u8, colors, ',');
        while (parts.next()) |part| {
            const given = if (std.mem.indexOfScalar(u8, part, '=')) |at| part[at + 1 ..] else if (std.mem.startsWith(u8, part, "#") or eql(u8, name, "--ring-colors") or eql(u8, name, "--copy-colors") or eql(u8, name, "--ramp") or eql(u8, name, "--strand-colors") or eql(u8, name, "--pixel-colors")) part else continue;
            if (zdepict.style.parseColor(given) == null) return given;
        }
        return null;
    }
    return null;
}

pub fn isValued(arg: []const u8) bool {
    for (valued) |name| {
        if (std.mem.eql(u8, arg, name)) return true;
    }
    return false;
}

/// The option's name in `arg`: all of it, or of `--name=value` what is
/// before the first `=`.
pub fn nameOf(arg: []const u8) []const u8 {
    if (!std.mem.startsWith(u8, arg, "--")) return arg;
    const at = std.mem.indexOfScalar(u8, arg, '=') orelse return arg;
    return arg[0..at];
}

/// Whether `text` names something: a selection, and not an empty one.
pub fn isSelection(text: []const u8) bool {
    if (std.mem.trim(u8, text, " \t").len == 0) return false;
    var buffer: [4096]u8 = undefined;
    var fixed: std.heap.FixedBufferAllocator = .init(&buffer);
    return zdepict.select.valid(fixed.allocator(), text);
}

/// Calls `context.add(id, value)` for each id of a list of pairs such as
/// `A=surface,B=hidden`, where several ids may share one value: as
/// `A+B=surface`, or as `A,B=surface`, an id without a value taking that of
/// the next pair. False if `add` is, or if the list ends with ids and no
/// value, or a pair names no id.
pub fn forEachPair(value: []const u8, context: anytype) bool {
    // Reads from the first id still without a value, once one is found.
    var waiting = std.mem.tokenizeScalar(u8, value, ',');
    var count: usize = 0;
    var items = waiting;
    while (items.next()) |item| {
        const at = std.mem.indexOfScalar(u8, item, '=') orelse {
            count += 1;
            continue;
        };
        const given = item[at + 1 ..];
        for (0..count) |_| {
            if (!context.add(waiting.next().?, given)) return false;
        }
        count = 0;
        waiting = items;
        var ids = std.mem.tokenizeScalar(u8, item[0..at], '+');
        var any = false;
        while (ids.next()) |id| {
            any = true;
            if (!context.add(id, given)) return false;
        }
        if (!any) return false;
    }
    return count == 0;
}

/// The least and the greatest number option `name` takes, as `help` gives
/// them after its name: `<0-8>` or `<0..1>`; `null` where it gives none.
pub fn rangeIn(help: []const u8, name: []const u8) ?[2][]const u8 {
    var lines = std.mem.splitScalar(u8, help, '\n');
    while (lines.next()) |line| {
        const text = std.mem.trimStart(u8, line, " ");
        if (!std.mem.startsWith(u8, text, name) or !std.mem.startsWith(u8, text[name.len..], " <")) continue;
        const from = name.len + 2;
        const to = std.mem.indexOfScalarPos(u8, text, from, '>') orelse return null;
        const range = text[from..to];
        const dots = std.mem.indexOf(u8, range, "..");
        const at = dots orelse std.mem.indexOfScalar(u8, range, '-') orelse return null;
        const ends = [2][]const u8{ range[0..at], range[at + @as(usize, if (dots == null) 1 else 2) ..] };
        for (ends) |end| _ = std.fmt.parseFloat(f32, end) catch return null;
        return ends;
    }
    return null;
}

/// How many numbers `value` gives `--camera`, where that is not the count it
/// takes; `null` for another option.
fn cameraCount(name: []const u8, value: []const u8) ?usize {
    if (!std.mem.eql(u8, name, "--camera")) return null;
    return switch (cameras.read(value, false)) {
        .count => |count| count,
        else => null,
    };
}

/// What is wrong with 13 numbers given to `--camera`; `null` where that is
/// not a matter of what they mean together.
fn cameraFault(name: []const u8, value: []const u8) ?[]const u8 {
    if (!std.mem.eql(u8, name, "--camera")) return null;
    return switch (cameras.read(value, false)) {
        .bad => |wrong| wrong,
        else => null,
    };
}

/// `value` for a message: a long one is cut in the middle.
fn excerpt(arena: std.mem.Allocator, value: []const u8) std.mem.Allocator.Error![]const u8 {
    const head = 120;
    const tail = 40;
    if (value.len <= head + tail + 40) return value;
    // Not in the middle of a letter of several bytes.
    var from: usize = head;
    while (from > 0 and value[from] & 0xc0 == 0x80) from -= 1;
    var to = value.len - tail;
    while (to < value.len and value[to] & 0xc0 == 0x80) to += 1;
    return std.fmt.allocPrint(arena, "{s} ... {s} ({d} characters)", .{ value[0..from], value[to..], value.len });
}

/// Applies one option that takes a value; false if the value is invalid.
pub fn apply(args: *Args, name: []const u8, value: []const u8) bool {
    const eql = std.mem.eql;
    const style = zdepict.style;
    const o = &args.options;
    if (eql(u8, name, "-o") or eql(u8, name, "--output")) {
        args.output = value;
    } else if (eql(u8, name, "--out-dir")) {
        args.out_dir = value;
    } else if (eql(u8, name, "--inputs")) {
        args.input_list = value;
    } else if (eql(u8, name, "-j") or eql(u8, name, "--jobs")) {
        const n = std.fmt.parseInt(usize, value, 10) catch return false;
        if (n == 0 or n > 1024) return false;
        args.jobs = n;
    } else if (eql(u8, name, "-t") or eql(u8, name, "--trajectory")) {
        args.trajectory = value;
    } else if (eql(u8, name, "--with")) {
        if (value.len == 0 or args.with_count == args.with.len) return false;
        args.with[args.with_count] = value;
        args.with_count += 1;
    } else if (eql(u8, name, "--fps")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.1 and v <= 120)) return false;
        args.fps = v;
    } else if (eql(u8, name, "--smooth-frames")) {
        const n = std.fmt.parseInt(usize, value, 10) catch return false;
        if (n == 0 or n > 1001) return false;
        args.smooth_frames = n;
    } else if (eql(u8, name, "--spin-fine")) {
        const n = std.fmt.parseInt(u32, value, 10) catch return false;
        if (n > 180) return false;
        args.spin_fine = n;
    } else if (eql(u8, name, "--first") or eql(u8, name, "--last") or eql(u8, name, "--stride") or eql(u8, name, "--frames")) {
        const n = std.fmt.parseInt(usize, value, 10) catch return false;
        if (n == 0) return false;
        if (eql(u8, name, "--first")) args.first = n else if (eql(u8, name, "--last")) args.last = n else if (eql(u8, name, "--stride")) args.stride = n else {
            if (n > 100000) return false;
            args.turn_frames = n;
        }
    } else if (eql(u8, name, "--format")) {
        if (eql(u8, value, "html")) {
            args.html = true;
        } else if (std.meta.stringToEnum(movie.Kind, value)) |kind| {
            if (kind == .frames) return false;
            args.movie = kind;
        } else {
            args.format = std.meta.stringToEnum(zdepict.Format, value) orelse return false;
        }
    } else if (eql(u8, name, "--width")) {
        o.width = parseSize(value) orelse return false;
        args.sized[0] = true;
    } else if (eql(u8, name, "--height")) {
        o.height = parseSize(value) orelse return false;
        args.sized[1] = true;
    } else if (eql(u8, name, "--size")) {
        args.size = Size.parse(value) orelse return false;
    } else if (eql(u8, name, "--dpi")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 10 and v <= 10000)) return false;
        args.dpi = v;
    } else if (eql(u8, name, "--panel")) {
        if (args.panel_count == max_panels or std.mem.trim(u8, value, " ").len == 0) return false;
        args.panels[args.panel_count] = .{ .text = value, .spec = true };
        args.panel_count += 1;
    } else if (eql(u8, name, "--gap")) {
        args.gap = Length.parse(value) orelse if (eql(u8, std.mem.trim(u8, value, " "), "0")) Length{ .value = 0 } else return false;
    } else if (eql(u8, name, "--letters")) {
        if (!lettersValid(value)) return false;
        args.letters = value;
    } else if (eql(u8, name, "--letter-size")) {
        args.letter_size = Length.parse(value) orelse return false;
    } else if (eql(u8, name, "--letter-place")) {
        args.letter_place = zdepict.annotate.Corner.parse(value) orelse return false;
    } else if (eql(u8, name, "--letter-style")) {
        args.letter_bold = if (eql(u8, value, "bold")) true else if (eql(u8, value, "plain")) false else return false;
    } else if (eql(u8, name, "--background")) {
        args.background_given = true;
        if (eql(u8, value, "none")) {
            o.background = null;
            o.transparent = true;
        } else {
            o.background = style.parseColor(value) orelse return false;
            o.transparent = false;
        }
    } else if (eql(u8, name, "--style")) {
        args.style_hidden = eql(u8, value, "hidden");
        if (!args.style_hidden) o.draw.style = std.meta.stringToEnum(style.Style, value) orelse return false;
    } else if (eql(u8, name, "--color")) {
        o.draw.color = std.meta.stringToEnum(style.ColorBy, value) orelse return false;
    } else if (eql(u8, name, "--palette")) {
        o.draw.palette = std.meta.stringToEnum(style.Palette, value) orelse return false;
    } else if (eql(u8, name, "--chain-color")) {
        const Add = struct {
            args: *Args,
            fn add(self: @This(), id: []const u8, given: []const u8) bool {
                const a = self.args;
                if (a.chain_color_count == max_chain_colors) return false;
                a.chain_colors[a.chain_color_count] = .{ .asym = id, .rgb = style.parseColor(given) orelse return false };
                a.chain_color_count += 1;
                return true;
            }
        };
        if (!forEachPair(value, Add{ .args = args })) return false;
        o.draw.chain_colors = args.chain_colors[0..args.chain_color_count];
    } else if (eql(u8, name, "--ligand-color")) {
        const Add = struct {
            args: *Args,
            fn add(self: @This(), id: []const u8, given: []const u8) bool {
                const a = self.args;
                if (a.ligand_color_count == a.ligand_colors.len) return false;
                a.ligand_colors[a.ligand_color_count] = .{ .id = id, .rgb = style.parseColor(given) orelse return false };
                a.ligand_color_count += 1;
                return true;
            }
        };
        if (!forEachPair(value, Add{ .args = args })) return false;
        o.draw.ligand_colors = args.ligand_colors[0..args.ligand_color_count];
    } else if (eql(u8, name, "--element-color")) {
        const Add = struct {
            args: *Args,
            fn add(self: @This(), id: []const u8, given: []const u8) bool {
                const a = self.args;
                if (a.element_color_count == a.element_colors.len) return false;
                const rgb = style.parseColor(given) orelse return false;
                a.element_colors[a.element_color_count] = style.ElementColor.parse(id, rgb) orelse return false;
                a.element_color_count += 1;
                return true;
            }
        };
        if (!forEachPair(value, Add{ .args = args })) return false;
        o.draw.element_colors = args.element_colors[0..args.element_color_count];
    } else if (eql(u8, name, "--svg")) {
        o.svg = std.meta.stringToEnum(zdepict.SvgKind, value) orelse return false;
    } else if (eql(u8, name, "--component-coords")) {
        o.component_coords = std.meta.stringToEnum(zdepict.compound.Coords, value) orelse return false;
    } else if (eql(u8, name, "--ss")) {
        o.ss = std.meta.stringToEnum(zdepict.SsSource, value) orelse return false;
    } else if (eql(u8, name, "--helix")) {
        o.draw.helix = std.meta.stringToEnum(style.Helix, value) orelse return false;
    } else if (eql(u8, name, "--sticks")) {
        if (!isSelection(value)) return false;
        o.draw.sticks = value;
    } else if (eql(u8, name, "--spotlight")) {
        if (!isSelection(value)) return false;
        o.draw.spotlight.selection = value;
    } else if (eql(u8, name, "--spotlight-reach")) {
        const reach = std.fmt.parseFloat(f32, value) catch return false;
        if (!(reach >= 0 and reach <= style.Spotlight.max_reach)) return false;
        o.draw.spotlight.reach = reach;
    } else if (eql(u8, name, "--spotlight-dim")) {
        const dim = std.fmt.parseFloat(f32, value) catch return false;
        if (!(dim >= 0 and dim <= 1)) return false;
        o.draw.spotlight.dim = dim;
    } else if (eql(u8, name, "--paint")) {
        const at = std.mem.lastIndexOfScalar(u8, value, '=') orelse return false;
        if (args.paint_count == max_chain_colors or !isSelection(value[0..at])) return false;
        const rgb = style.parseColor(value[at + 1 ..]) orelse return false;
        args.paints[args.paint_count] = .{ .selection = value[0..at], .rgb = rgb };
        args.paint_count += 1;
        o.draw.paints = args.paints[0..args.paint_count];
    } else if (eql(u8, name, "--lamp")) {
        const at = std.mem.lastIndexOfScalar(u8, value, '=') orelse return false;
        if (args.lamp_count == max_lamps or !isSelection(value[0..at])) return false;
        const rgb = style.parseColor(value[at + 1 ..]) orelse return false;
        args.lamps[args.lamp_count] = .{ .selection = value[0..at], .rgb = rgb };
        args.lamp_count += 1;
        o.lamps = args.lamps[0..args.lamp_count];
    } else if (eql(u8, name, "--snow")) {
        o.snow = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--metal")) {
        o.metal = std.meta.stringToEnum(zdepict.coat.Metal, value) orelse return false;
    } else if (eql(u8, name, "--lamp-reach")) {
        o.lamp_reach = std.fmt.parseFloat(f32, value) catch return false;
        if (!(o.lamp_reach >= 1 and o.lamp_reach <= zdepict.lamp.max_reach)) return false;
    } else if (eql(u8, name, "--label")) {
        if (args.label_count == args.labels.len) return false;
        args.labels[args.label_count] = zdepict.annotate.Label.parse(value, isSelection) orelse return false;
        args.label_count += 1;
        o.annotations.labels = args.labels[0..args.label_count];
    } else if (eql(u8, name, "--label-size")) {
        const length = Length.parse(value) orelse return false;
        if (length.unit != .px) {
            args.label_length = length;
        } else {
            if (!(length.value >= 4 and length.value <= 400)) return false;
            o.annotations.size = length.value;
            args.label_length = null;
        }
    } else if (eql(u8, name, "--label-color")) {
        o.annotations.color = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--legend")) {
        o.annotations.legend = zdepict.annotate.Place.parse(value) orelse return false;
    } else if (eql(u8, name, "--scale-bar-at")) {
        o.annotations.scale_bar_at = zdepict.annotate.Place.parse(value) orelse return false;
        if (o.annotations.scale_bar == null) o.annotations.scale_bar = 0;
    } else if (eql(u8, name, "--scale-bar")) {
        if (eql(u8, value, "auto")) {
            o.annotations.scale_bar = 0;
        } else {
            const length = std.fmt.parseFloat(f32, value) catch return false;
            if (!(length > 0 and length <= 100000)) return false;
            o.annotations.scale_bar = length;
        }
    } else if (eql(u8, name, "--pocket")) {
        const reach = std.fmt.parseFloat(f32, value) catch return false;
        if (!(reach >= 0 and reach <= 20)) return false;
        o.draw.pocket = reach;
    } else if (eql(u8, name, "--chain-ids")) {
        o.draw.chain_ids = std.meta.stringToEnum(zdepict.structure.ChainIds, value) orelse return false;
    } else if (eql(u8, name, "--nucleic")) {
        o.draw.nucleic = std.meta.stringToEnum(style.Nucleic, value) orelse return false;
    } else if (eql(u8, name, "--chain-style")) {
        const Add = struct {
            args: *Args,
            fn add(self: @This(), id: []const u8, wanted: []const u8) bool {
                const a = self.args;
                if (a.chain_style_count == max_chain_colors) return false;
                const ligands_only = std.mem.eql(u8, wanted, "ligands-only");
                const chosen: ?style.Style = if (std.mem.eql(u8, wanted, "hidden") or ligands_only) null else std.meta.stringToEnum(style.Style, wanted) orelse return false;
                a.chain_styles[a.chain_style_count] = .{ .asym = id, .style = chosen, .ligands = ligands_only };
                a.chain_style_count += 1;
                return true;
            }
        };
        if (!forEachPair(value, Add{ .args = args })) return false;
        o.draw.chain_styles = args.chain_styles[0..args.chain_style_count];
    } else if (eql(u8, name, "--style-where")) {
        const one = style.StyleWhere.parse(value) orelse return false;
        if (args.style_where_count == args.style_where.len or !isSelection(one.selection)) return false;
        args.style_where[args.style_where_count] = one;
        args.style_where_count += 1;
        o.draw.style_where = args.style_where[0..args.style_where_count];
    } else if (eql(u8, name, "--see-through")) {
        const opacity = std.fmt.parseFloat(f32, value) catch return false;
        if (!(opacity >= 0 and opacity <= 1)) return false;
        o.see_through = opacity;
    } else if (eql(u8, name, "--where")) {
        if (!isSelection(value)) return false;
        args.where = value;
    } else if (eql(u8, name, "--where-b")) {
        if (!isSelection(value)) return false;
        args.where_b = value;
    } else if (eql(u8, name, "--where-centroid")) {
        if (!isSelection(value)) return false;
        args.where_centroid = value;
    } else if (eql(u8, name, "--where-copies")) {
        if (!isSelection(value)) return false;
        args.where_copies = value;
    } else if (eql(u8, name, "--center-on")) {
        if (!isSelection(value)) return false;
        o.center_on = value;
    } else if (eql(u8, name, "--over")) {
        if (!isSelection(value)) return false;
        o.over = value;
    } else if (eql(u8, name, "--over-style")) {
        const chosen = std.meta.stringToEnum(style.Style, value) orelse return false;
        if (chosen == .surface or chosen == .auto) return false;
        o.over_style = chosen;
    } else if (eql(u8, name, "--over-color")) {
        o.over_color = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--over-scale")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.2 and v <= 5)) return false;
        o.over_scale = v;
    } else if (eql(u8, name, "--glass")) {
        o.glass = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--glass-shade")) {
        const shade = std.fmt.parseFloat(f32, value) catch return false;
        if (!(shade >= 0 and shade <= 1)) return false;
        o.glass_shade = shade;
    } else if (eql(u8, name, "--glass-rim")) {
        const rim = std.fmt.parseFloat(f32, value) catch return false;
        if (!(rim >= 0 and rim <= 1)) return false;
        o.glass_rim = rim;
    } else if (eql(u8, name, "--glass-ink")) {
        o.glass_ink = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--glass-rim-color")) {
        o.glass_rim_color = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--solid")) {
        var ids = std.mem.tokenizeScalar(u8, value, ',');
        while (ids.next()) |id| {
            if (args.solid_count == max_chain_colors) return false;
            args.solid[args.solid_count] = id;
            args.solid_count += 1;
        }
        o.solid = args.solid[0..args.solid_count];
    } else if (eql(u8, name, "--within")) {
        const chosen = std.meta.stringToEnum(style.Style, value) orelse return false;
        if (chosen == .surface or chosen == .auto) return false;
        o.within = chosen;
    } else if (eql(u8, name, "--ligand-carbon")) {
        o.draw.ligand_carbon = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--links")) {
        o.draw.links = std.meta.stringToEnum(zdepict.bonds.Links, value) orelse return false;
    } else if (eql(u8, name, "--ligand-scale")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.2 and v <= 5)) return false;
        o.draw.ligand_scale = v;
    } else if (eql(u8, name, "--upright-end")) {
        if (eql(u8, value, "thick")) o.stand.thick_up = true else if (eql(u8, value, "thin")) o.stand.thick_up = false else return false;
        args.upright_end = true;
    } else if (eql(u8, name, "--water-scale")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.2 and v <= 5)) return false;
        o.draw.water_scale = v;
    } else if (eql(u8, name, "--waters-within")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v > 0 and v <= 100)) return false;
        o.waters_within = v;
    } else if (eql(u8, name, "--waters-where")) {
        if (!isSelection(value)) return false;
        o.waters_where = value;
    } else if (eql(u8, name, "--surface-smooth")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.5 and v <= 6)) return false;
        o.draw.surface_smooth = v;
    } else if (eql(u8, name, "--backbone-scale")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.2 and v <= 5)) return false;
        o.draw.backbone_scale = v;
    } else if (eql(u8, name, "--nucleic-scale")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.2 and v <= 5)) return false;
        o.draw.nucleic_scale = v;
    } else if (eql(u8, name, "--ligands")) {
        o.draw.ligands = std.meta.stringToEnum(style.Ligands, value) orelse return false;
    } else if (eql(u8, name, "--hide") or eql(u8, name, "--show")) {
        const selection = std.mem.trim(u8, value, " ");
        if (args.hide_count == args.hide.len or !isSelection(selection)) return false;
        args.hide[args.hide_count] = .{ .selection = selection, .shown = eql(u8, name, "--show") };
        args.hide_count += 1;
        o.draw.hide = args.hide[0..args.hide_count];
    } else if (eql(u8, name, "--colors")) {
        const n = std.fmt.parseInt(u32, value, 10) catch return false;
        if (n == 1 or n > 256) return false;
        o.colors = n;
    } else if (eql(u8, name, "--assembly")) {
        o.assembly = joinAssembly(&args.assemblies, o.assembly, value) orelse return false;
    } else if (eql(u8, name, "--altloc")) {
        if (std.mem.indexOfScalar(u8, value, '=') == null) {
            if (value.len == 0 or value.len > 4) return false;
            o.altloc = value;
            return true;
        }
        // Pairs `<selection>=<letter>`, split at the comma after a letter.
        var count: usize = 0;
        var start: usize = 0;
        var at: usize = 0;
        while (at < value.len) : (at += 1) {
            if (value[at] != '=') continue;
            var end = at + 1;
            while (end < value.len and std.ascii.isAlphanumeric(value[end])) end += 1;
            if (end - at - 1 == 0 or end - at - 1 > 4 or (end < value.len and value[end] != ',')) continue;
            if (count == args.altlocs.len or !isSelection(value[start..at])) return false;
            args.altlocs[count] = .{ .selection = value[start..at], .letter = value[at + 1 .. end] };
            count += 1;
            start = end + 1;
            at = end;
        }
        if (count == 0 or start < value.len) return false;
        o.altloc_where = args.altlocs[0..count];
    } else if (eql(u8, name, "--along")) {
        const n = std.fmt.parseInt(u32, value, 10) catch return false;
        if (n < 2 or n > 360) return false;
        o.along = n;
    } else if (eql(u8, name, "--upright-axis")) {
        const n = std.fmt.parseInt(u32, value, 10) catch return false;
        if (n < 2 or n > 360) return false;
        o.upright_axis = n;
    } else if (eql(u8, name, "--component")) {
        if (eql(u8, value, "all")) args.all_components = true else o.component = value;
    } else if (eql(u8, name, "--bend")) {
        if (o.bends.len == args.bends.len) return false;
        const one = parseBend(value, args.bend_points[args.bend_points_count..]) orelse return false;
        if (one.path == .points) args.bend_points_count += one.path.points.len;
        args.bends[o.bends.len] = one;
        o.bends = args.bends[0 .. o.bends.len + 1];
    } else if (eql(u8, name, "--move") or eql(u8, name, "--turn")) {
        const step = parseStep(value) orelse return false;
        const turning = eql(u8, name, "--turn");
        const kept = if (turning) &args.turns else &args.moves;
        const list = if (turning) &o.turns else &o.moves;
        if (list.len == kept.len) return false;
        kept[list.len] = step;
        list.* = kept[0 .. list.len + 1];
    } else if (eql(u8, name, "--rotate")) {
        var degrees: [3]f32 = .{ 0, 0, 0 };
        var parts = std.mem.splitScalar(u8, value, ',');
        for (&degrees) |*d| {
            const part = parts.next() orelse break;
            d.* = std.fmt.parseFloat(f32, std.mem.trim(u8, part, " ")) catch return false;
            if (!std.math.isFinite(d.*)) return false;
        }
        if (parts.next() != null) return false;
        o.turn = zdepict.turnFromDegrees(degrees);
    } else if (eql(u8, name, "--camera")) {
        switch (cameras.read(value, false)) {
            .shot => |one| o.camera = one.camera,
            else => return false,
        }
    } else if (eql(u8, name, "--cameras")) {
        if (value.len == 0) return false;
        args.cameras = value;
    } else if (eql(u8, name, "--views")) {
        if (!views.valid(value)) return false;
        args.views = value;
    } else if (eql(u8, name, "--ascii-columns")) {
        const n = std.fmt.parseInt(u32, value, 10) catch return false;
        if (n < 8 or n > 2000) return false;
        o.columns = n;
    } else if (eql(u8, name, "--terminal")) {
        args.terminal = std.meta.stringToEnum(Terminal, value) orelse return false;
    } else if (eql(u8, name, "--columns")) {
        const n = std.fmt.parseInt(usize, value, 10) catch return false;
        if (n < 1 or n > views.max_views) return false;
        args.columns = n;
    } else if (eql(u8, name, "--pan")) {
        var parts = std.mem.splitScalar(u8, value, ',');
        for (&o.pan) |*p| {
            const part = parts.next() orelse return false;
            p.* = std.fmt.parseFloat(f32, std.mem.trim(u8, part, " ")) catch return false;
            if (!(p.* >= -10 and p.* <= 10)) return false;
        }
        if (parts.next() != null) return false;
    } else if (eql(u8, name, "--zoom")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.1 and v <= 20)) return false;
        o.zoom = v;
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
    } else if (eql(u8, name, "--outline-color")) {
        o.ink = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--ink-tint")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 1)) return false;
        o.ink_tint = v;
    } else if (eql(u8, name, "--detail")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.1 and v <= 10)) return false;
        o.detail = v;
    } else if (eql(u8, name, "--contrast")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 4)) return false;
        o.contrast = v;
    } else if (eql(u8, name, "--gloss")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 5)) return false;
        o.gloss = v;
    } else if (eql(u8, name, "--lighting")) {
        args.lighting = std.meta.stringToEnum(zdepict.light.Named, value) orelse return false;
    } else if (eql(u8, name, "--light")) {
        o.draw.lighting.from = zdepict.light.parse(value) orelse return false;
    } else if (eql(u8, name, "--light-color")) {
        o.draw.lighting.color = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--shade-color")) {
        o.draw.lighting.shade_color = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--second-light")) {
        o.draw.lighting.second = zdepict.light.parse(value) orelse return false;
    } else if (eql(u8, name, "--second-light-color")) {
        o.draw.lighting.second_color = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--second-light-strength")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 1)) return false;
        o.draw.lighting.second_strength = v;
    } else if (eql(u8, name, "--saturation")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 5)) return false;
        o.saturation = v;
    } else if (eql(u8, name, "--scale")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v > 0 and v <= 1000)) return false;
        o.scale = v;
    } else if (eql(u8, name, "--trim-margin")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 1000)) return false;
        o.trim_margin = v;
    } else if (eql(u8, name, "--fill")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 8)) return false;
        o.fill = v;
    } else if (eql(u8, name, "--dots-color")) {
        o.dots_color = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--dots-angle")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= -360 and v <= 360)) return false;
        o.dots_angle = v;
    } else if (eql(u8, name, "--hatch-color")) {
        o.hatch_color = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--hatch-paper")) {
        o.hatch_paper = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--ring-colors")) {
        var count: usize = 0;
        var parts = std.mem.splitScalar(u8, value, ',');
        while (parts.next()) |part| {
            if (count == args.ring_colors.len) return false;
            args.ring_colors[count] = style.parseColor(std.mem.trim(u8, part, " ")) orelse return false;
            count += 1;
        }
        o.draw.ring_colors = args.ring_colors[0..count];
    } else if (eql(u8, name, "--strand-colors")) {
        const colon = std.mem.indexOfScalar(u8, value, ':');
        var strands: u32 = 0;
        if (colon) |at| {
            strands = std.fmt.parseInt(u32, std.mem.trim(u8, value[0..at], " "), 10) catch return false;
            if (strands < 1 or strands > 360) return false;
        }
        var count: usize = 0;
        var parts = std.mem.splitScalar(u8, if (colon) |at| value[at + 1 ..] else value, ',');
        while (parts.next()) |part| {
            if (count == args.strand_colors.len) return false;
            args.strand_colors[count] = style.parseColor(std.mem.trim(u8, part, " ")) orelse return false;
            count += 1;
        }
        o.draw.strand_colors = args.strand_colors[0..count];
        o.draw.strands = strands;
    } else if (eql(u8, name, "--ramp")) {
        var count: usize = 0;
        var parts = std.mem.splitScalar(u8, value, ',');
        while (parts.next()) |part| {
            if (count == args.ramp.len) return false;
            args.ramp[count] = style.parseColor(std.mem.trim(u8, part, " ")) orelse return false;
            count += 1;
        }
        if (count < 2) return false;
        o.draw.ramp = args.ramp[0..count];
    } else if (eql(u8, name, "--ramp-range")) {
        const at = std.mem.indexOfScalar(u8, value, ',') orelse return false;
        const low = std.fmt.parseFloat(f32, std.mem.trim(u8, value[0..at], " ")) catch return false;
        const high = std.fmt.parseFloat(f32, std.mem.trim(u8, value[at + 1 ..], " ")) catch return false;
        if (!(low < high and @abs(low) <= 1e6 and @abs(high) <= 1e6)) return false;
        o.draw.ramp_range = .{ low, high };
    } else if (eql(u8, name, "--copy-colors")) {
        var count: usize = 0;
        var parts = std.mem.splitScalar(u8, value, ',');
        while (parts.next()) |part| {
            if (count == args.copy_colors.len) return false;
            args.copy_colors[count] = style.parseColor(std.mem.trim(u8, part, " ")) orelse return false;
            count += 1;
        }
        o.draw.copy_colors = args.copy_colors[0..count];
    } else if (eql(u8, name, "--hatch-angle")) {
        if (std.mem.indexOfScalar(u8, value, '=') == null) {
            o.hatch_angle = parseAngle(value) orelse return false;
            return true;
        }
        // By chain, as `--chain-color` names them.
        const Add = struct {
            args: *Args,
            fn add(self: @This(), id: []const u8, given: []const u8) bool {
                const a = self.args;
                if (a.hatch_angle_count == a.hatch_angles.len) return false;
                a.hatch_angles[a.hatch_angle_count] = .{ .asym = id, .angle = parseAngle(given) orelse return false };
                a.hatch_angle_count += 1;
                return true;
            }
        };
        if (!forEachPair(value, Add{ .args = args })) return false;
        o.draw.hatch_angles = args.hatch_angles[0..args.hatch_angle_count];
    } else if (eql(u8, name, "--hatch-lines")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.2 and v <= 5)) return false;
        o.hatch_lines = v;
    } else if (eql(u8, name, "--pixel-columns")) {
        const n = std.fmt.parseInt(u32, value, 10) catch return false;
        if (n < zdepict.pixel_look.columns_range[0] or n > zdepict.pixel_look.columns_range[1]) return false;
        o.pixel_columns = n;
    } else if (eql(u8, name, "--pixel-aspect")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= zdepict.pixel_look.aspect_range[0] and v <= zdepict.pixel_look.aspect_range[1])) return false;
        o.pixel_aspect = v;
    } else if (eql(u8, name, "--pixel-colors")) {
        var count: usize = 0;
        var parts = std.mem.splitScalar(u8, value, ',');
        while (parts.next()) |part| {
            if (count == args.pixel_colors.len) return false;
            args.pixel_colors[count] = style.parseColor(std.mem.trim(u8, part, " ")) orelse return false;
            count += 1;
        }
        o.pixel_colors = args.pixel_colors[0..count];
    } else if (eql(u8, name, "--levels")) {
        const v = std.fmt.parseInt(u32, value, 10) catch return false;
        if (v < 2 or v > 40) return false;
        o.levels = v;
    } else if (eql(u8, name, "--dots")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.2 and v <= 5)) return false;
        o.dots = v;
    } else if (eql(u8, name, "--glow")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 8)) return false;
        o.glow = v;
    } else if (eql(u8, name, "--occlusion")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 3)) return false;
        o.occlusion = v;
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

pub fn initialOf(options: *const zdepict.Options, name: []const u8) Initial {
    return .{
        .name = name,
        .style = @tagName(options.draw.style),
        .look = @tagName(options.draw.look),
        .color = @tagName(options.draw.color),
        .palette = @tagName(options.draw.palette),
        .superpose = options.superpose,
        .bends = options.bends,
        .turns = options.turns,
        .moves = options.moves,
        .ligands = @tagName(options.draw.ligands),
        .links = @tagName(options.draw.links),
        .helix = @tagName(options.draw.helix),
        .nucleic = @tagName(options.draw.nucleic),
        .chain_ids = @tagName(options.draw.chain_ids),
        .pocket = options.draw.pocket,
        .sticks = options.draw.sticks,
        .spotlight = options.draw.spotlight.selection,
        .spotlight_reach = options.draw.spotlight.reach,
        .spotlight_dim = options.draw.spotlight.dim,
        .outline = options.outline,
        .fog = options.fog,
        .shade = options.occlusion,
        .tint = options.ink_tint,
        .detail = options.detail,
        .contrast = options.contrast,
        .gloss = options.gloss,
        .light = options.draw.lighting.from,
        .light_color = if (options.draw.lighting.color) |rgb| zdepict.style.pack(rgb) else null,
        .shade_color = if (options.draw.lighting.shade_color) |rgb| zdepict.style.pack(rgb) else null,
        .second_light = options.draw.lighting.second,
        .second_light_color = if (options.draw.lighting.second_color) |rgb| zdepict.style.pack(rgb) else null,
        .second_light_strength = options.draw.lighting.second_strength orelse zdepict.light.default_second_strength,
        .fill = options.fill,
        .see_through = options.see_through,
        .within = if (options.within) |chosen| @tagName(chosen) else "",
        .ligands_over = options.ligands_over,
        .glass = if (options.glass) |rgb| zdepict.style.pack(rgb) else null,
        .glass_shade = options.glass_shade,
        .glass_rim = options.glass_rim,
        .glass_ink = if (options.glass_ink) |rgb| zdepict.style.pack(rgb) else null,
        .glass_rim_color = if (options.glass_rim_color) |rgb| zdepict.style.pack(rgb) else null,
        .upright = options.upright,
        .waters = options.waters,
        .surface_smooth = options.draw.surface_smooth,
        .backbone_scale = options.draw.backbone_scale,
        .nucleic_scale = options.draw.nucleic_scale,
        .dots = options.dots,
        .dots_color = if (options.dots_color) |rgb| zdepict.style.pack(rgb) else null,
        .hatch_color = if (options.hatch_color) |rgb| zdepict.style.pack(rgb) else null,
        .along = options.along orelse 0,
        .waters_within = options.waters_within orelse 0,
        .waters_buried = options.waters_buried,
        .water_scale = options.draw.water_scale orelse 0,
        .altloc = options.altloc orelse "",
        .waters_where = options.waters_where,
        .center_on = options.center_on,
        .upright_axis = options.upright_axis orelse 0,
        .ss = @tagName(options.ss),
        .component_coords = @tagName(options.component_coords),
        .turn = .{
            options.turn[0][0], options.turn[0][1], options.turn[0][2],
            options.turn[1][0], options.turn[1][1], options.turn[1][2],
            options.turn[2][0], options.turn[2][1], options.turn[2][2],
        },
        .zoom = options.zoom,
        .pan = options.pan,
        .shadow = options.shadow,
        // Settled: the axis's end, or that of --upright where it differs
        // from the usual thin one.
        .upright_end = if (options.axis_end) |thick| (if (thick) "thick" else "thin") else if (options.upright and options.stand.thick_up) "thick" else "",
        .ring_colors = .{ .list = options.draw.ring_colors },
        .copy_colors = .{ .list = options.draw.copy_colors },
        .strand_colors = .{ .list = options.draw.strand_colors },
        .strands = options.draw.strands,
        .ramp = .{ .list = options.draw.ramp },
        .ramp_range = options.draw.ramp_range,
        .background = if (options.background) |rgb| zdepict.style.pack(rgb) else null,
        .dots_pure = options.dots_pure,
        .rime = options.rime,
        .hatch_invert = options.hatch_invert,
        .mirror = options.mirror,
        .hatch_angle = options.hatch_angle,
        .metal = options.metal,
        .levels = options.levels orelse 0,
        .pixel_columns = options.pixel_columns orelse 0,
        .pixel_aspect = options.pixel_aspect,
        .pixel_colors = .{ .list = options.pixel_colors },
        .hatch_angles = options.draw.hatch_angles,
        .hatch_paper = if (options.hatch_paper) |rgb| zdepict.style.pack(rgb) else null,
        .snow = if (options.snow) |rgb| zdepict.style.pack(rgb) else null,
        .outline_color = if (options.ink) |rgb| zdepict.style.pack(rgb) else null,
        .over = options.over,
        .over_color = if (options.over_color) |rgb| zdepict.style.pack(rgb) else null,
        .over_scale = options.over_scale,
        .over_style = options.over_style,
        .solid = options.solid,
        .paints = options.draw.paints,
        .style_where = options.draw.style_where,
        .assembly = options.assembly orelse "",
        .component = options.component orelse "",
        .chain_colors = options.draw.chain_colors,
        .chain_styles = options.draw.chain_styles,
        .ligand_carbon = if (options.draw.ligand_carbon) |rgb| zdepict.style.pack(rgb) else null,
        .ligand_colors = options.draw.ligand_colors,
        .ligand_scale = options.draw.ligand_scale,
        .hide = options.draw.hide,
        .labels = options.annotations.labels,
        .label_size = options.annotations.size,
        .label_color = if (options.annotations.color) |rgb| zdepict.style.pack(rgb) else null,
        .legend = options.annotations.legend,
        .scale_bar = options.annotations.scale_bar,
        .scale_bar_at = options.annotations.scale_bar_at,
    };
}

/// Completes `args` once every option is read: `--upright-end` stands
/// the axis of `--upright-axis` end up where that is given without
/// `--upright`, and else implies `--upright`; `--style hidden` becomes
/// `--chain-style '*=ligands-only'` after the chains given, so that a `*`
/// of theirs comes first. False where there is no room for it.
pub fn settle(args: *Args) bool {
    const o = &args.options;
    if (args.upright_end) {
        if (o.upright_axis != null and !o.upright) o.axis_end = o.stand.thick_up else o.upright = true;
    }
    // A lamp is lit at night.
    const by_lamp: ?zdepict.light.Named = if (o.lamps.len > 0) .night else null;
    if (args.lighting orelse by_lamp) |named| {
        o.draw.lighting = o.draw.lighting.over(named.options());
        if (!args.background_given) o.background = named.background();
    }
    if (!args.style_hidden) return true;
    if (args.chain_style_count == max_chain_colors) return false;
    args.chain_styles[args.chain_style_count] = .{ .asym = "*", .style = null, .ligands = true };
    args.chain_style_count += 1;
    args.options.draw.chain_styles = args.chain_styles[0..args.chain_style_count];
    return true;
}

/// `value` of `--assembly` with what was given `before` it: an id for all the
/// structures takes the place of the one before, and those of one structure
/// (`#2=1`) are added. `null` where it is none, or there are too many.
fn joinAssembly(buffer: []u8, before: ?[]const u8, value: []const u8) ?[]const u8 {
    if (std.mem.trim(u8, value, " ").len == 0) return null;
    var parts: zdepict.models.Assemblies = .{ .text = value };
    // Whether it says an id for all of them.
    var all = false;
    while (parts.next()) |one| {
        if (one.id.len == 0 or one.id[0] == '#') return null;
        if (one.model == null) all = true;
    }
    const had = before orelse return value;
    // Put together apart from `buffer`, which `before` may lie in.
    var text: [1024]u8 = undefined;
    var w: std.Io.Writer = .fixed(&text);
    // The id for all comes first: after another it would be read as its.
    for ([_][]const u8{ value, had }, [_]bool{ true, !all }) |from, taken| {
        var those: zdepict.models.Assemblies = .{ .text = from };
        while (those.next()) |one| {
            if (one.model == null and taken) w.print("{s}", .{one.id}) catch return null;
        }
    }
    for ([_][]const u8{ had, value }) |from| {
        var those: zdepict.models.Assemblies = .{ .text = from };
        while (those.next()) |one| {
            const model = one.model orelse continue;
            w.print("{s}#{d}={s}", .{ if (w.end > 0) "," else "", model, one.id }) catch return null;
        }
    }
    if (w.end > buffer.len) return null;
    @memcpy(buffer[0..w.end], w.buffered());
    return buffer[0..w.end];
}

test "several --assembly are one for all and one for each named" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    for ([_]struct { []const []const u8, []const u8 }{
        .{ &.{ "--assembly", "1" }, "1" },
        .{ &.{ "--assembly", "1", "--assembly", "2" }, "2" },
        .{ &.{ "--assembly", "#2=1", "--assembly", "#3=2" }, "#2=1,#3=2" },
        .{ &.{ "--assembly", "#2=1", "--assembly", "1, 2", "--assembly", "#3=2" }, "1, 2,#2=1,#3=2" },
        .{ &.{ "--assembly", "1,#2=3", "--assembly", "2" }, "2,#2=3" },
    }) |case| {
        var args: Args = .{};
        _ = try parse(&args, arena.allocator(), case[0]);
        try std.testing.expectEqualStrings(case[1], args.options.assembly.?);
    }
    for ([_][]const u8{ "#2", "#2=", "#0=1", "#65=1", "#x=1", "1,#2", "" }) |bad| {
        var args: Args = .{};
        try std.testing.expect((try parse(&args, arena.allocator(), &.{ "--assembly", bad })) == .usage);
    }
}

/// `ring`, or `#2=ring` for another structure than the first.
pub fn parseBend(value: []const u8, points: []zdepict.vec.Vec3) ?zdepict.bend.Bend {
    var how = std.mem.trim(u8, value, " ");
    var model: u32 = 1;
    if (how.len > 0 and how[0] == '#') {
        const equals = std.mem.indexOfScalar(u8, how, '=') orelse return null;
        model = std.fmt.parseInt(u32, std.mem.trim(u8, how[1..equals], " "), 10) catch return null;
        if (model < 1 or model > zdepict.models.max_models) return null;
        how = std.mem.trim(u8, how[equals + 1 ..], " ");
    }
    return .{ .model = model, .path = zdepict.bend.parse(how, points) orelse return null, .text = how };
}

/// The most `--move` and `--turn` options there can be, of each.
const max_steps = 256;

/// `#2=40,0,0`: the number of a structure and three numbers for it.
fn parseStep(value: []const u8) ?zdepict.models.Step {
    const equals = std.mem.indexOfScalar(u8, value, '=') orelse return null;
    const of = std.mem.trim(u8, value[0..equals], " ");
    if (of.len < 2 or of[0] != '#') return null;
    const model = std.fmt.parseInt(u32, of[1..], 10) catch return null;
    if (model < 1 or model > zdepict.models.max_models) return null;
    var by: [3]f32 = undefined;
    var parts = std.mem.splitScalar(u8, value[equals + 1 ..], ',');
    for (&by) |*one| {
        one.* = std.fmt.parseFloat(f32, std.mem.trim(u8, parts.next() orelse return null, " ")) catch return null;
        if (!(@abs(one.*) <= 1e6)) return null;
    }
    if (parts.next() != null) return null;
    return .{ .model = model, .by = by };
}

/// An angle in degrees, -360 to 360.
pub fn parseAngle(text: []const u8) ?f32 {
    const v = std.fmt.parseFloat(f32, std.mem.trim(u8, text, " ")) catch return null;
    return if (v >= -360 and v <= 360) v else null;
}

/// Whether `form` writes panel letters: `none`, or text of up to 16
/// characters with an `A` or an `a` in it, the first of which is the
/// letter, such as `A`, `a` or `(a)`.
pub fn lettersValid(form: []const u8) bool {
    if (std.mem.eql(u8, form, "none")) return true;
    return form.len > 0 and form.len <= 16 and std.mem.indexOfAny(u8, form, "Aa") != null;
}

/// Makes pixels of the lengths on paper: `--size` at `--dpi`, or at
/// `default_dpi` where that is not given; and, at a known resolution, the
/// labels at `print_label_points` and the lines widened with the picture
/// (`scale_lines`), so that the picture prints alike at any resolution.
/// The message that refuses them, or `null`.
pub fn settlePrint(args: *Args) ?[]const u8 {
    const o = &args.options;
    if (args.size) |size| {
        if (size.onPaper() and args.dpi == null) args.dpi = default_dpi;
        const wide = size.width.pixels(args.dpi).?;
        const high = if (size.height) |h| h.pixels(args.dpi).? else wide * 0.75;
        if (!(wide >= 1 and wide <= 8192.5 and high >= 1 and high <= 8192.5)) return "--size is more than 8192 pixels at this --dpi";
        o.width = @max(1, @as(u32, @intFromFloat(@round(wide))));
        o.height = @max(1, @as(u32, @intFromFloat(@round(high))));
        args.sized = .{ true, size.height != null };
    }
    if (args.label_length) |length| {
        const px = length.pixels(args.dpi) orelse return "--label-size in pt, mm, cm or in needs --dpi, or a --size in mm, cm or in";
        if (!(px >= 4 and px <= 400)) return "--label-size is under 4 or over 400 pixels at this --dpi";
        o.annotations.size = px;
    }
    for ([_]?Length{ args.gap, args.letter_size }, [_][]const u8{ "--gap", "--letter-size" }) |given, name| {
        const length = given orelse continue;
        if (length.pixels(args.dpi) == null) return if (std.mem.eql(u8, name, "--gap")) "--gap in pt, mm, cm or in needs --dpi, or a --size in mm, cm or in" else "--letter-size in pt, mm, cm or in needs --dpi, or a --size in mm, cm or in";
    }
    const dpi = args.dpi orelse return null;
    o.dpi = dpi;
    o.scale_lines = true;
    if (o.annotations.size == null) o.annotations.size = print_label_points * dpi / 72;
    return null;
}

pub fn parseSize(text: []const u8) ?u32 {
    const value = std.fmt.parseInt(u32, text, 10) catch return null;
    if (value == 0 or value > 8192) return null;
    return value;
}

/// What reading the arguments came to.
pub const Parsed = union(enum) {
    /// Go on and do what they ask.
    go,
    /// `-h` or `--help`: write the usage.
    help,
    /// `-V` or `--version`.
    version,
    /// A usage error, and what to say of it.
    usage: []const u8,
};

/// Reads `list`, the arguments after the program's name, into `args`,
/// and settles them. Stops at the first of `-h`, `-V` or a usage error.
/// Inputs, and the messages, are in `arena`.
pub fn parse(args: *Args, arena: std.mem.Allocator, list: []const []const u8) std.mem.Allocator.Error!Parsed {
    const eql = std.mem.eql;
    var at: usize = 0;
    while (at < list.len) : (at += 1) {
        const arg = list[at];
        if (eql(u8, arg, "-h") or eql(u8, arg, "--help")) {
            return .help;
        } else if (eql(u8, arg, "-V") or eql(u8, arg, "--version")) {
            return .version;
        } else if (eql(u8, arg, "-v") or eql(u8, arg, "--verbose")) {
            args.verbose = true;
        } else if (eql(u8, arg, "-i") or eql(u8, arg, "--interactive")) {
            args.interactive = true;
        } else if (eql(u8, arg, "--waters-buried")) {
            args.options.waters_buried = true;
        } else if (eql(u8, arg, "--waters")) {
            args.options.waters = true;
        } else if (eql(u8, arg, "--upright")) {
            args.options.upright = true;
        } else if (eql(u8, arg, "--lengthwise")) {
            args.options.upright = true;
            args.options.stand.lengthwise = true;
        } else if (eql(u8, arg, "--reassign-ss")) {
            args.options.ss = .compute;
        } else if (eql(u8, arg, "--list")) {
            args.list = true;
        } else if (eql(u8, arg, "--ligands-over")) {
            args.options.ligands_over = true;
        } else if (eql(u8, arg, "--where-depth")) {
            args.options.where_depth = true;
        } else if (eql(u8, arg, "--depth")) {
            args.depth = true;
        } else if (eql(u8, arg, "--normals")) {
            args.normals = true;
        } else if (eql(u8, arg, "--steady")) {
            args.options.steady = true;
        } else if (eql(u8, arg, "--keep-frame")) {
            args.options.keep_frame = true;
        } else if (eql(u8, arg, "--trim")) {
            args.options.trim = true;
        } else if (eql(u8, arg, "--scale-lines")) {
            args.options.scale_lines = true;
        } else if (eql(u8, arg, "--same-scale")) {
            args.same_scale = true;
        } else if (eql(u8, arg, "--rime")) {
            args.options.rime = true;
        } else if (eql(u8, arg, "--dots-pure")) {
            args.options.dots_pure = true;
        } else if (eql(u8, arg, "--hatch-invert")) {
            args.options.hatch_invert = true;
        } else if (eql(u8, arg, "--mirror")) {
            args.options.mirror = true;
        } else if (eql(u8, arg, "--no-shadow")) {
            args.options.shadow = false;
        } else if (eql(u8, arg, "--align")) {
            args.options.superpose = true;
        } else if (eql(u8, arg, "--no-align")) {
            args.superpose = false;
        } else if (eql(u8, arg, "--no-whole")) {
            args.whole = false;
        } else if (eql(u8, arg, "--models")) {
            args.models = true;
        } else if (eql(u8, arg, "--hydrogens")) {
            args.options.hydrogens = true;
        } else if (isValued(arg) or isValued(nameOf(arg))) {
            // `--name value`, or `--name=value` in one argument.
            const name = nameOf(arg);
            const value = if (name.len < arg.len) arg[name.len + 1 ..] else if (at + 1 < list.len) next: {
                at += 1;
                break :next list[at];
            } else return .{ .usage = try std.fmt.allocPrint(arena, "{s} needs a value", .{arg}) };
            if (!apply(args, name, value)) {
                var buffer: [512]u8 = undefined;
                const shown = try excerpt(arena, value);
                return .{ .usage = if (badColor(name, value)) |bad|
                    try std.fmt.allocPrint(arena, "invalid value for {s}: {s}; '{s}' is not a colour: give one as #rgb or #rrggbb, such as #d04a4a", .{ name, shown, try excerpt(arena, bad) })
                else if (zdepict.select.suggest(&buffer, value)) |meant|
                    try std.fmt.allocPrint(arena, "invalid value for {s}: {s}; a word and an address are joined with &, as '{s}'", .{ name, shown, meant })
                else if (cameraCount(name, value)) |given|
                    try std.fmt.allocPrint(arena, "invalid value for --camera: it takes 13 numbers (a rotation row by row, the point in the middle, pixels per Angstrom), and {d} {s} given", .{ given, if (given == 1) "is" else "are" })
                else if (cameraFault(name, value)) |wrong|
                    try std.fmt.allocPrint(arena, "invalid value for --camera: {s}; {s}", .{ shown, wrong })
                else if (takes(name)) |what|
                    try std.fmt.allocPrint(arena, "invalid value for {s}: {s}; it takes {s}", .{ name, shown, what })
                else if (rangeIn(args.help, name)) |ends|
                    try std.fmt.allocPrint(arena, "invalid value for {s}: {s}; it takes a number from {s} to {s}", .{ name, shown, ends[0], ends[1] })
                else
                    try std.fmt.allocPrint(arena, "invalid value for {s}: {s}", .{ name, shown }) };
            }
        } else if (arg.len > 1 and arg[0] == '-') {
            return .{ .usage = try std.fmt.allocPrint(arena, "unknown option: {s}", .{arg}) };
        } else if (!args.view and !args.show and args.inputs.items.len == 0 and eql(u8, arg, "view")) {
            args.view = true;
        } else if (!args.view and !args.show and args.inputs.items.len == 0 and eql(u8, arg, "show")) {
            args.show = true;
        } else if (at == 0 and eql(u8, arg, "mcp")) {
            args.mcp = true;
        } else if (at == 0 and eql(u8, arg, "figure")) {
            args.figure = true;
        } else if (args.figure) {
            // An input alone is a panel drawn with the options all share.
            if (args.panel_count == max_panels) return .{ .usage = std.fmt.comptimePrint("a figure has {d} panels at most", .{max_panels}) };
            args.panels[args.panel_count] = .{ .text = arg, .spec = false };
            args.panel_count += 1;
        } else {
            try args.inputs.append(arena, arg);
        }
    }
    if (settlePrint(args)) |message| return .{ .usage = message };
    if (args.mcp and list.len > 1) return .{ .usage = "mcp takes no options and no input: the assistant opens the structures" };
    if (!settle(args)) return .{ .usage = "too many --chain-style entries" };
    // The viewer does this itself, and shows what was asked for.
    if (!args.html and !args.view and args.options.svg != .plain) args.options.draw = args.options.draw.dressed();
    if (args.options.along != null and args.options.along == args.options.upright_axis) {
        return .{ .usage = try std.fmt.allocPrint(arena, "--along {d} and --upright-axis {d} name one axis, which cannot both point at the viewer and stand up the picture: give one of them", .{ args.options.along.?, args.options.along.? }) };
    }
    return .go;
}

/// The options of a figure as a whole, which are not given to its panels.
pub const figure_only = [_][]const u8{
    "-o",           "--output", "--format",  "--size",    "--width",       "--height",       "--dpi",
    "--panel",      "--gap",    "--columns", "--letters", "--letter-size", "--letter-place", "--letter-style",
    "--same-scale", "-v",       "--verbose", "-j",        "--jobs",
};

/// Of `list`, the arguments of `zdepict figure`, the options that every
/// panel is drawn with: all but `figure_only`, the inputs and `figure`.
pub fn sharedOf(arena: std.mem.Allocator, list: []const []const u8) std.mem.Allocator.Error![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var at: usize = 0;
    while (at < list.len) : (at += 1) {
        const arg = list[at];
        const name = nameOf(arg);
        if (isValued(arg) or isValued(name)) {
            const own = among(&figure_only, name);
            if (!own) try out.append(arena, arg);
            if (name.len == arg.len and at + 1 < list.len) {
                at += 1;
                if (!own) try out.append(arena, list[at]);
            }
        } else if (arg.len > 1 and arg[0] == '-') {
            if (!among(&figure_only, arg)) try out.append(arena, arg);
        }
    }
    return out.items;
}

/// The first option of `figure_only` in `list`, a panel's arguments, or
/// `null`.
pub fn figureOnlyIn(list: []const []const u8) ?[]const u8 {
    var at: usize = 0;
    while (at < list.len) : (at += 1) {
        const name = nameOf(list[at]);
        if (among(&figure_only, name)) return name;
        if ((isValued(list[at]) or isValued(name)) and name.len == list[at].len) at += 1;
    }
    return null;
}

/// What a link to the viewer page may not set: files, output, and what is
/// written in place of a picture. A link leaves them out and says so.
pub const about_files = [_][]const u8{
    "--with",
    "-o",
    "--output",
    "--out-dir",
    "--inputs",
    "--format",
    "-t",
    "--trajectory",
    "--component",
    "-j",
    "--jobs",
    "--list",
    "--where",
    "--where-centroid",
    "--where-copies",
    "--where-b",
    "--where-depth",
    "--depth",
    "--normals",
    "-h",
    "--help",
    "-V",
    "--version",
    "-v",
    "--verbose",
    "--terminal",
    "-i",
    "--interactive",
};

/// Options the viewer page does not take: a link leaves them out and says
/// so.
pub const not_in_viewer = [_][]const u8{
    "--width",      "--height",      "--hydrogens",     "--element-color", "--smooth",     "--lengthwise", "--scale",
    "--keep-frame", "--trim",        "--trim-margin",   "--models",        "--fps",        "--first",      "--last",
    "--stride",     "--no-align",    "--no-whole",      "--smooth-frames", "--frames",     "--saturation", "--scale-lines",
    "--dots-angle", "--hatch-lines", "--glow",          "--supersample",   "--colors",     "--views",      "--columns",
    "--camera",     "--cameras",     "--ascii-columns", "--size",          "--dpi",        "--panel",      "--gap",
    "--letters",    "--letter-size", "--letter-place",  "--letter-style",  "--same-scale", "--spin-fine",  "--svg",
    "--lamp",       "--lamp-reach",
};

fn among(names: []const []const u8, name: []const u8) bool {
    for (names) |one| {
        if (std.mem.eql(u8, one, name)) return true;
    }
    return false;
}

/// Splits `text` into arguments as a POSIX shell would, for the quoting a
/// command line uses: blanks part them, and single quotes, double quotes
/// and a backslash keep what they hold together. Nothing is expanded.
/// Null where a quote is left open.
pub fn split(arena: std.mem.Allocator, text: []const u8) std.mem.Allocator.Error!?[]const []const u8 {
    var list: std.ArrayList([]const u8) = .empty;
    var word: std.ArrayList(u8) = .empty;
    var in_word = false;
    var i: usize = 0;
    while (i < text.len) : (i += 1) {
        const c = text[i];
        switch (c) {
            ' ', '\t', '\n', '\r' => if (in_word) {
                try list.append(arena, try word.toOwnedSlice(arena));
                in_word = false;
            },
            '\'' => {
                const end = std.mem.indexOfScalarPos(u8, text, i + 1, '\'') orelse return null;
                try word.appendSlice(arena, text[i + 1 .. end]);
                i = end;
                in_word = true;
            },
            '"' => {
                i += 1;
                while (i < text.len and text[i] != '"') : (i += 1) {
                    // Within double quotes a backslash keeps only these.
                    if (text[i] == '\\' and i + 1 < text.len and std.mem.indexOfScalar(u8, "\"\\$`", text[i + 1]) != null) i += 1;
                    try word.append(arena, text[i]);
                }
                if (i == text.len) return null;
                in_word = true;
            },
            '\\' => {
                i += 1;
                // A backslash before a line's end joins the lines.
                if (i < text.len and text[i] != '\n') {
                    try word.append(arena, text[i]);
                    in_word = true;
                }
            },
            else => {
                try word.append(arena, c);
                in_word = true;
            },
        }
    }
    if (in_word) try list.append(arena, try word.toOwnedSlice(arena));
    return list.items;
}

/// What the options of a link come to: the page's settings, or why there
/// are none, and what was left out.
pub const Link = struct {
    parsed: Parsed,
    initial: Initial = .{},
    /// Of `about_files`, and inputs, as given.
    files: []const []const u8 = &.{},
    /// Of `not_in_viewer`.
    ignored: []const []const u8 = &.{},
};

/// Reads the options of a link to the viewer page, written as on the
/// command line, with the parser the command line uses. What
/// `about_files` and `not_in_viewer` name, and inputs, are left out.
/// `args` must be fresh.
pub fn parseLink(args: *Args, arena: std.mem.Allocator, text: []const u8) std.mem.Allocator.Error!Link {
    const list = try split(arena, text) orelse return .{ .parsed = .{ .usage = "a quote is not closed" } };
    var kept: std.ArrayList([]const u8) = .empty;
    var files: std.ArrayList([]const u8) = .empty;
    var ignored: std.ArrayList([]const u8) = .empty;
    var at: usize = 0;
    while (at < list.len) : (at += 1) {
        const arg = list[at];
        const name = nameOf(arg);
        // A value given apart goes with its option, whatever it looks like.
        const apart = arg.len > 1 and arg[0] == '-' and isValued(name) and name.len == arg.len and at + 1 < list.len;
        const left: ?*std.ArrayList([]const u8) = if (arg.len < 2 or arg[0] != '-')
            &files
        else if (among(&about_files, name)) &files else if (among(&not_in_viewer, name)) &ignored else null;
        if (left) |into| {
            try into.append(arena, arg);
            if (apart) at += 1;
            continue;
        }
        try kept.append(arena, arg);
        if (apart) {
            at += 1;
            try kept.append(arena, list[at]);
        }
    }
    const parsed = try parse(args, arena, kept.items);
    return .{
        .parsed = parsed,
        .initial = if (parsed == .go) initialOf(&args.options, "") else .{},
        .files = files.items,
        .ignored = ignored.items,
    };
}

test "a link's options are read as the command line reads them, files and output left out" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const args = try arena.create(Args);
    args.* = .{};
    const link = try parseLink(args, arena, "--style surface --look=hatch -o /tmp/x.png --width 300 --paint '/A:10-20=#d04a4a' --rotate 10,-20,30 4hhb.cif --zoom 2 --where-b :HEM");
    try std.testing.expect(link.parsed == .go);
    try std.testing.expectEqualStrings("surface", link.initial.style);
    try std.testing.expectEqualStrings("hatch", link.initial.look);
    try std.testing.expectEqual(@as(usize, 1), link.initial.paints.len);
    try std.testing.expectEqualStrings("/A:10-20", link.initial.paints[0].selection);
    try std.testing.expectEqual(@as(f32, 2), link.initial.zoom);
    // The turn is the command line's: x, then y, then z.
    const turn = zdepict.turnFromDegrees(.{ 10, -20, 30 });
    try std.testing.expectEqual(turn[1][2], link.initial.turn[5]);
    try std.testing.expectEqual(@as(usize, 3), link.files.len);
    for ([_][]const u8{ "-o", "4hhb.cif", "--where-b" }, link.files) |want, got| try std.testing.expectEqualStrings(want, got);
    try std.testing.expectEqual(@as(usize, 1), link.ignored.len);
    try std.testing.expectEqualStrings("--width", link.ignored[0]);
}

test "a link carries the labels, the legend and the scale bar to the page" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const args = try arena.create(Args);
    args.* = .{};
    const link = try parseLink(args, arena, "--steady --label '/A:87=proximal His@1.5,-2' --label :HEM --label-size 20 --legend 0.1,0.4 --scale-bar-at top-left");
    try std.testing.expect(link.parsed == .go);
    try std.testing.expectEqual(@as(usize, 0), link.ignored.len);
    try std.testing.expectEqual(@as(usize, 2), link.initial.labels.len);
    try std.testing.expectEqualStrings("proximal His", link.initial.labels[0].text.?);
    try std.testing.expectEqual([2]f32{ 1.5, -2 }, link.initial.labels[0].offset.?);
    try std.testing.expectEqual(@as(?f32, 20), link.initial.label_size);
    try std.testing.expectEqual(zdepict.annotate.Place{ .at = .{ 0.1, 0.4 } }, link.initial.legend.?);
    // A place for the scale bar asks for one.
    try std.testing.expectEqual(@as(?f32, 0), link.initial.scale_bar);
    try std.testing.expectEqual(zdepict.annotate.Place{ .corner = .@"top-left" }, link.initial.scale_bar_at.?);
    var out: std.Io.Writer.Allocating = .init(arena);
    try std.json.Stringify.value(link.initial, .{}, &out.writer);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "\"scale_bar_at\":\"top-left\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "\"legend\":[0.1") != null);
}

test "--camera takes thirteen numbers and refuses a mirror" {
    const args = try std.testing.allocator.create(Args);
    defer std.testing.allocator.destroy(args);
    args.* = .{};
    try std.testing.expect(apply(args, "--camera", "1,0,0,0,1,0,0,0,1,10,5,20,8"));
    const camera = args.options.camera.?;
    try std.testing.expectEqual(@as(f32, 8), camera.scale);
    try std.testing.expectEqual(@as(f32, 20), camera.center[2]);
    try std.testing.expect(!apply(args, "--camera", "1,0,0,0,1,0,0,0,-1,10,5,20,8"));
    try std.testing.expect(!apply(args, "--camera", "1,0,0,0,1,0,0,0,1,10,5,20"));
    try std.testing.expect(!apply(args, "--camera", "1,0,0,0,1,0,0,0,1,10,5,20,8,1"));
}

test "a link with a bad value, an unknown option or an open quote is refused" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    for ([_]struct { []const u8, []const u8 }{
        .{ "--style nonsense", "invalid value for --style: nonsense" },
        .{ "--bogus", "unknown option: --bogus" },
        .{ "--paint '/A:10=red", "a quote is not closed" },
        .{ "--zoom", "--zoom needs a value" },
        .{ "--background #12", "invalid value for --background: #12; '#12' is not a colour: give one as #rgb or #rrggbb, such as #d04a4a" },
    }) |case| {
        const args = try arena.create(Args);
        args.* = .{};
        const link = try parseLink(args, arena, case[0]);
        try std.testing.expectEqualStrings(case[1], link.parsed.usage);
    }
}

test "lengths and sizes are read with their units" {
    const mm = Size.parse("85mm").?;
    try std.testing.expectEqual(Unit.mm, mm.width.unit);
    try std.testing.expectEqual(@as(?Length, null), mm.height);
    try std.testing.expectApproxEqAbs(@as(f32, 2007.87), mm.width.pixels(600).?, 0.01);
    const both = Size.parse("85x60mm").?;
    try std.testing.expectEqual(Unit.mm, both.width.unit);
    try std.testing.expectEqual(@as(f32, 60), both.height.?.value);
    try std.testing.expect(!Size.parse("1200x900").?.onPaper());
    try std.testing.expectApproxEqAbs(@as(f32, 100), Length.parse("12pt").?.pixels(600).?, 0.01);
    try std.testing.expectEqual(@as(?f32, null), Length.parse("12pt").?.pixels(null));
    for ([_][]const u8{ "", "mm", "-3mm", "3 furlongs", "85mmx60", "85cmx60mm", "0", "1e3mm" }) |bad| {
        try std.testing.expect(Size.parse(bad) == null);
    }
}

test "a size on paper is made pixels at its resolution, with letters in points" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const args = try arena.create(Args);
    args.reset();
    try std.testing.expectEqual(Parsed.go, try parse(args, arena, &.{ "--size", "85mm", "--dpi", "600", "x.cif" }));
    try std.testing.expectEqual(@as(u32, 2008), args.options.width);
    try std.testing.expectEqual(@as(u32, 1506), args.options.height);
    try std.testing.expect(args.options.scale_lines);
    try std.testing.expectApproxEqAbs(@as(f32, 7.0 * 600.0 / 72.0), args.options.annotations.size.?, 0.01);
    args.reset();
    try std.testing.expectEqual(Parsed.go, try parse(args, arena, &.{ "--size=3.5x2in", "--label-size", "9pt", "x.cif" }));
    try std.testing.expectEqual(@as(?f32, 300), args.options.dpi);
    try std.testing.expectEqual(@as(u32, 1050), args.options.width);
    try std.testing.expectEqual(@as(u32, 600), args.options.height);
    try std.testing.expectApproxEqAbs(@as(f32, 37.5), args.options.annotations.size.?, 0.01);
    args.reset();
    try std.testing.expectEqual(Parsed.go, try parse(args, arena, &.{ "--size", "1000x500", "x.cif" }));
    try std.testing.expectEqual(@as(?f32, null), args.options.dpi);
    try std.testing.expect(!args.options.scale_lines);
    args.reset();
    try std.testing.expect(try parse(args, arena, &.{ "--label-size", "8pt", "x.cif" }) == .usage);
    args.reset();
    try std.testing.expect(try parse(args, arena, &.{ "--size", "1m", "x.cif" }) == .usage);
    args.reset();
    try std.testing.expect(try parse(args, arena, &.{ "--size", "500mm", "--dpi", "600", "x.cif" }) == .usage);
}

test "a figure's own options are kept from its panels" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const list = [_][]const u8{ "figure", "a.cif", "--style", "surface", "-o", "f.png", "--panel", "b.cif --look comic", "--size=85mm", "--same-scale", "--no-shadow", "--letters", "(a)" };
    const shared = try sharedOf(arena, &list);
    try std.testing.expectEqual(@as(usize, 3), shared.len);
    try std.testing.expectEqualStrings("--style", shared[0]);
    try std.testing.expectEqualStrings("surface", shared[1]);
    try std.testing.expectEqualStrings("--no-shadow", shared[2]);
    const args = try arena.create(Args);
    args.reset();
    try std.testing.expectEqual(Parsed.go, try parse(args, arena, &list));
    try std.testing.expect(args.figure);
    try std.testing.expectEqual(@as(usize, 2), args.panel_count);
    try std.testing.expect(!args.panels[0].spec and args.panels[1].spec);
    try std.testing.expectEqual(@as(usize, 0), args.inputs.items.len);
    try std.testing.expectEqualStrings("--width", figureOnlyIn(&.{ "x.cif", "--rotate", "-o", "--width=3" }).?);
    try std.testing.expectEqual(@as(?[]const u8, null), figureOnlyIn(&.{ "x.cif", "--label", "-o" }));
    try std.testing.expect(lettersValid("(a)") and lettersValid("none") and !lettersValid("1") and !lettersValid(""));
}

test "split takes a command line's quoting" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const words = (try split(arena_state.allocator(), "a 'b c' \"d \\\"e\\\"\" f\\ g \\\n  h ''")).?;
    const expected = [_][]const u8{ "a", "b c", "d \"e\"", "f g", "h", "" };
    try std.testing.expectEqual(expected.len, words.len);
    for (expected, words) |want, got| try std.testing.expectEqualStrings(want, got);
}
