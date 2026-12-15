//! The command line's options: what each one sets, read the same way by
//! the program and, for a link that names options, by the viewer page
//! (`wasm.zig`).

const std = @import("std");
const zdepict = @import("zdepict");
const movie = @import("movie.zig");
const views = @import("views.zig");
const Initial = @import("initial.zig").Initial;

pub const max_chain_colors = 4096;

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
    /// Unicode half blocks in colour.
    blocks,
    /// The `ascii` look in ANSI colour.
    ascii,
};

pub const Args = struct {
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
    /// `--upright-end` was given: it implies `--upright`, unless
    /// `--upright-axis` is given, which it then turns (see `settle`).
    upright_end: bool = false,
    /// What `options.draw.style_where` points into.
    style_where: [256]zdepict.style.StyleWhere = undefined,
    style_where_count: usize = 0,
    paints: [max_chain_colors]zdepict.style.Paint = undefined,
    /// What `options.altloc_where` points into.
    altlocs: [64]zdepict.AltlocWhere = undefined,
    paint_count: usize = 0,
    /// What `options.annotations.labels` points into.
    labels: [256]zdepict.annotate.Label = undefined,
    label_count: usize = 0,
    ligand_colors: [256]zdepict.style.LigandColor = undefined,
    ligand_color_count: usize = 0,
    hidden_ligands: [256][]const u8 = undefined,
    hidden_ligand_count: usize = 0,
    /// What `options.solid` points into.
    solid: [max_chain_colors][]const u8 = undefined,
    solid_count: usize = 0,
    movie: ?movie.Kind = null,
    trajectory: ?[]const u8 = null,
    /// What is drawn together with the input (`--with`).
    with: [zdepict.models.max_models - 1][]const u8 = undefined,
    with_count: usize = 0,
    /// The list of `--views`, as given (`views.parse`).
    views: ?[]const u8 = null,
    columns: ?usize = null,
    models: bool = false,
    fps: f32 = 20,
    first: usize = 1,
    last: ?usize = null,
    stride: usize = 1,
    superpose: bool = true,
    smooth_frames: usize = 1,
    turn_frames: usize = 72,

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
    "-o",              "--output",          "--format",         "--width",            "--height",         "--background",     "--style",
    "--color",         "--palette",         "--ligands",        "--links",            "--smooth",         "--look",           "--outline",
    "--fog",           "--supersample",     "--assembly",       "--colors",           "--rotate",         "--zoom",           "--component",
    "--pan",           "--out-dir",         "--inputs",         "-j",                 "--jobs",           "-t",               "--trajectory",
    "--fps",           "--first",           "--last",           "--stride",           "--frames",         "--smooth-frames",  "--occlusion",
    "--chain-color",   "--ligand-carbon",   "--helix",          "--nucleic",          "--chain-style",    "--chain-ids",      "--pocket",
    "--sticks",        "--paint",           "--ink-tint",       "--detail",           "--contrast",       "--gloss",          "--glow",
    "--saturation",    "--scale",           "--element-color",  "--see-through",      "--within",         "--fill",           "--glass",
    "--hide-ligands",  "--solid",           "--along",          "--upright-axis",     "--ligand-color",   "--ligand-scale",   "--over",
    "--trim-margin",   "--where",           "--where-centroid", "--where-copies",     "--where-b",        "--glass-shade",    "--glass-rim",
    "--glass-ink",     "--glass-rim-color", "--over-color",     "--over-scale",       "--backbone-scale", "--surface-smooth", "--dots",
    "--hatch-lines",   "--waters-within",   "--hatch-angle",    "--hatch-color",      "--dots-color",     "--dots-angle",     "--altloc",
    "--water-scale",   "--ring-colors",     "--upright-end",    "--copy-colors",      "--hatch-paper",    "--style-where",    "--outline-color",
    "--center-on",     "--waters-where",    "--ss",             "--component-coords", "--views",          "--columns",        "--with",
    "--label",         "--label-size",      "--label-color",    "--legend",           "--scale-bar",      "--scale-bar-at",   "--camera",
    "--ascii-columns", "--terminal",
};

/// The options whose value is one colour.
pub const one_color = [_][]const u8{
    "--background",  "--ligand-carbon", "--glass",       "--glass-ink",   "--glass-rim-color",
    "--over-color",  "--dots-color",    "--hatch-color", "--hatch-paper", "--outline-color",
    "--label-color",
};

/// The options whose value is a list of `id=colour` pairs, or of colours.
pub const color_lists = [_][]const u8{ "--chain-color", "--ligand-color", "--element-color", "--paint", "--ring-colors", "--copy-colors" };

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
        if (eql(u8, name, "--paint")) {
            const at = std.mem.lastIndexOfScalar(u8, value, '=') orelse return null;
            const given = value[at + 1 ..];
            return if (zdepict.style.parseColor(given) == null) given else null;
        }
        var parts = std.mem.splitScalar(u8, value, ',');
        while (parts.next()) |part| {
            const given = if (std.mem.indexOfScalar(u8, part, '=')) |at| part[at + 1 ..] else if (std.mem.startsWith(u8, part, "#") or eql(u8, name, "--ring-colors") or eql(u8, name, "--copy-colors")) part else continue;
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
    var waiting: [256][]const u8 = undefined;
    var count: usize = 0;
    var items = std.mem.tokenizeScalar(u8, value, ',');
    while (items.next()) |item| {
        const at = std.mem.indexOfScalar(u8, item, '=') orelse {
            if (count == waiting.len) return false;
            waiting[count] = item;
            count += 1;
            continue;
        };
        const given = item[at + 1 ..];
        for (waiting[0..count]) |id| {
            if (!context.add(id, given)) return false;
        }
        count = 0;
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
    } else if (eql(u8, name, "--height")) {
        o.height = parseSize(value) orelse return false;
    } else if (eql(u8, name, "--background")) {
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
    } else if (eql(u8, name, "--component-coords")) {
        o.component_coords = std.meta.stringToEnum(zdepict.compound.Coords, value) orelse return false;
    } else if (eql(u8, name, "--ss")) {
        o.ss = std.meta.stringToEnum(zdepict.SsSource, value) orelse return false;
    } else if (eql(u8, name, "--helix")) {
        o.draw.helix = std.meta.stringToEnum(style.Helix, value) orelse return false;
    } else if (eql(u8, name, "--sticks")) {
        if (!isSelection(value)) return false;
        o.draw.sticks = value;
    } else if (eql(u8, name, "--paint")) {
        const at = std.mem.lastIndexOfScalar(u8, value, '=') orelse return false;
        if (args.paint_count == max_chain_colors or !isSelection(value[0..at])) return false;
        const rgb = style.parseColor(value[at + 1 ..]) orelse return false;
        args.paints[args.paint_count] = .{ .selection = value[0..at], .rgb = rgb };
        args.paint_count += 1;
        o.draw.paints = args.paints[0..args.paint_count];
    } else if (eql(u8, name, "--label")) {
        if (args.label_count == args.labels.len) return false;
        args.labels[args.label_count] = zdepict.annotate.Label.parse(value, isSelection) orelse return false;
        args.label_count += 1;
        o.annotations.labels = args.labels[0..args.label_count];
    } else if (eql(u8, name, "--label-size")) {
        const size = std.fmt.parseFloat(f32, value) catch return false;
        if (!(size >= 4 and size <= 400)) return false;
        o.annotations.size = size;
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
    } else if (eql(u8, name, "--ligands")) {
        o.draw.ligands = std.meta.stringToEnum(style.Ligands, value) orelse return false;
    } else if (eql(u8, name, "--hide-ligands")) {
        var ids = std.mem.tokenizeScalar(u8, value, ',');
        while (ids.next()) |id| {
            if (args.hidden_ligand_count == args.hidden_ligands.len) return false;
            args.hidden_ligands[args.hidden_ligand_count] = id;
            args.hidden_ligand_count += 1;
        }
        o.draw.hidden_ligands = args.hidden_ligands[0..args.hidden_ligand_count];
    } else if (eql(u8, name, "--colors")) {
        const n = std.fmt.parseInt(u32, value, 10) catch return false;
        if (n == 1 or n > 256) return false;
        o.colors = n;
    } else if (eql(u8, name, "--assembly")) {
        o.assembly = value;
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
        var numbers: [13]f32 = undefined;
        var parts = std.mem.splitScalar(u8, value, ',');
        for (&numbers) |*n| {
            const part = parts.next() orelse return false;
            n.* = std.fmt.parseFloat(f32, std.mem.trim(u8, part, " ")) catch return false;
        }
        if (parts.next() != null) return false;
        const camera = zdepict.Camera.fromNumbers(numbers) orelse return false;
        if (camera.scale > 1000) return false;
        o.camera = camera;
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
        .ligands = @tagName(options.draw.ligands),
        .links = @tagName(options.draw.links),
        .helix = @tagName(options.draw.helix),
        .nucleic = @tagName(options.draw.nucleic),
        .chain_ids = @tagName(options.draw.chain_ids),
        .pocket = options.draw.pocket,
        .sticks = options.draw.sticks,
        .outline = options.outline,
        .fog = options.fog,
        .shade = options.occlusion,
        .tint = options.ink_tint,
        .detail = options.detail,
        .contrast = options.contrast,
        .gloss = options.gloss,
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
        .background = if (options.background) |rgb| zdepict.style.pack(rgb) else null,
        .dots_pure = options.dots_pure,
        .hatch_invert = options.hatch_invert,
        .mirror = options.mirror,
        .hatch_angle = options.hatch_angle,
        .hatch_angles = options.draw.hatch_angles,
        .hatch_paper = if (options.hatch_paper) |rgb| zdepict.style.pack(rgb) else null,
        .outline_color = if (options.ink) |rgb| zdepict.style.pack(rgb) else null,
        .over = options.over,
        .over_color = if (options.over_color) |rgb| zdepict.style.pack(rgb) else null,
        .over_scale = options.over_scale,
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
        .hidden_ligands = options.draw.hidden_ligands,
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
    if (!args.style_hidden) return true;
    if (args.chain_style_count == max_chain_colors) return false;
    args.chain_styles[args.chain_style_count] = .{ .asym = "*", .style = null, .ligands = true };
    args.chain_style_count += 1;
    args.options.draw.chain_styles = args.chain_styles[0..args.chain_style_count];
    return true;
}

/// An angle in degrees, -360 to 360.
pub fn parseAngle(text: []const u8) ?f32 {
    const v = std.fmt.parseFloat(f32, std.mem.trim(u8, text, " ")) catch return null;
    return if (v >= -360 and v <= 360) v else null;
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
        } else if (eql(u8, arg, "--steady")) {
            args.options.steady = true;
        } else if (eql(u8, arg, "--keep-frame")) {
            args.options.keep_frame = true;
        } else if (eql(u8, arg, "--trim")) {
            args.options.trim = true;
        } else if (eql(u8, arg, "--scale-lines")) {
            args.options.scale_lines = true;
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
                return .{ .usage = if (badColor(name, value)) |bad|
                    try std.fmt.allocPrint(arena, "invalid value for {s}: {s}; '{s}' is not a colour: give one as #rgb or #rrggbb, such as #d04a4a", .{ name, value, bad })
                else if (zdepict.select.suggest(&buffer, value)) |meant|
                    try std.fmt.allocPrint(arena, "invalid value for {s}: {s}; a word and an address are joined with &, as '{s}'", .{ name, value, meant })
                else
                    try std.fmt.allocPrint(arena, "invalid value for {s}: {s}", .{ name, value }) };
            }
        } else if (arg.len > 1 and arg[0] == '-') {
            return .{ .usage = try std.fmt.allocPrint(arena, "unknown option: {s}", .{arg}) };
        } else if (!args.view and !args.show and args.inputs.items.len == 0 and eql(u8, arg, "view")) {
            args.view = true;
        } else if (!args.view and !args.show and args.inputs.items.len == 0 and eql(u8, arg, "show")) {
            args.show = true;
        } else if (at == 0 and eql(u8, arg, "mcp")) {
            args.mcp = true;
        } else {
            try args.inputs.append(arena, arg);
        }
    }
    if (args.mcp and list.len > 1) return .{ .usage = "mcp takes no options and no input: the assistant opens the structures" };
    if (!settle(args)) return .{ .usage = "too many --chain-style entries" };
    if (args.options.along != null and args.options.along == args.options.upright_axis) {
        return .{ .usage = try std.fmt.allocPrint(arena, "--along {d} and --upright-axis {d} name one axis, which cannot both point at the viewer and stand up the picture: give one of them", .{ args.options.along.?, args.options.along.? }) };
    }
    return .go;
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
    "-h",
    "--help",
    "-V",
    "--version",
    "-v",
    "--verbose",
    "--terminal",
};

/// Options the viewer page does not take: a link leaves them out and says
/// so.
pub const not_in_viewer = [_][]const u8{
    "--width",         "--height",   "--hydrogens",     "--element-color", "--smooth",     "--lengthwise",  "--scale",
    "--keep-frame",    "--trim",     "--trim-margin",   "--models",        "--fps",        "--first",       "--last",
    "--stride",        "--no-align", "--smooth-frames", "--frames",        "--saturation", "--scale-lines", "--dots-angle",
    "--hatch-lines",   "--glow",     "--supersample",   "--colors",        "--views",      "--columns",     "--camera",
    "--ascii-columns",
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

test "split takes a command line's quoting" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const words = (try split(arena_state.allocator(), "a 'b c' \"d \\\"e\\\"\" f\\ g \\\n  h ''")).?;
    const expected = [_][]const u8{ "a", "b c", "d \"e\"", "f g", "h", "" };
    try std.testing.expectEqual(expected.len, words.len);
    for (expected, words) |want, got| try std.testing.expectEqualStrings(want, got);
}
