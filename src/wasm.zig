//! The WebAssembly face of zdepict, for the HTML viewer.
//!
//! The page hands over a file's bytes once (`zs_load`) and then asks for
//! pictures of it from any direction (`zs_render`). Options live in a block
//! of 32-bit slots the page writes directly; `zs_names` tells it which
//! number stands for which style, look, colouring and palette, so the page
//! holds no copy of those lists.
//!
//! A trajectory of the loaded structure may follow (`zs_frames`), after
//! which `zs_frame` moves the atoms to any of its frames. Its bytes, which
//! `movie.pack` writes and which may be gzipped, are little-endian:
//! `"ZSF1"`, the file's number of coordinate rows, the number of atoms
//! kept, the number of frames (all u32), the origin (three f32), the step
//! (f32), the coordinate row of each kept atom (u32 each), then for every
//! frame three i16 per kept atom: x, y and z in steps from the origin,
//! minus the same of the frame before (wrapping; the first frame minus
//! nothing). Rows that are not kept are atoms the reader drops anyway.

const std = @import("std");
const zdepict = @import("zdepict");
const cli = @import("cli.zig");
const molecule = @import("molecule.zig");
const ztraj = @import("zbiokit_traj");

const gpa = @import("pages.zig").allocator;

pub const std_options: std.Options = .{ .logFn = noLog };

fn noLog(comptime _: std.log.Level, comptime _: @EnumLiteral(), comptime _: []const u8, _: anytype) void {}

/// Slots of the options block. Integers unless noted.
const Slot = enum(usize) {
    style,
    look,
    color,
    palette,
    ligands,
    links,
    helix,
    nucleic,
    supersample,
    shadow,
    has_background,
    /// 0xRRGGBB.
    background,
    smooth,
    hydrogens,
    has_ligand_carbon,
    /// 0xRRGGBB.
    ligand_carbon,
    chain_ids,
    has_see_through,
    /// 0 for nothing; otherwise one more than the style's number.
    within,
    ligands_over,
    has_glass,
    /// 0xRRGGBB.
    glass,
    has_over_color,
    /// 0xRRGGBB.
    over_color,
    has_glass_ink,
    /// 0xRRGGBB.
    glass_ink,
    has_glass_rim_color,
    /// 0xRRGGBB.
    glass_rim_color,
    /// Read when a file is loaded, as `hydrogens` is.
    upright,
    waters,
    /// Read when a file is loaded: the order of the axis to look down, or 0.
    along,
    has_dots_color,
    /// 0xRRGGBB.
    dots_color,
    has_hatch_color,
    /// 0xRRGGBB.
    hatch_color,
    has_hatch_paper,
    /// 0xRRGGBB.
    hatch_paper,
    has_outline_color,
    has_snow,
    snow,
    /// 0xRRGGBB: the ink of every look's outline (`--outline-color`).
    outline_color,
    /// Read when a file is loaded: the alternate location drawn, its one
    /// to four characters from the lowest byte up; 0 for the first.
    altloc,
    /// 1 for the comic look in two tones.
    dots_pure,
    rime,
    /// 1 to lay the hatch look's lines by the light.
    hatch_invert,
    /// 1 to flip the picture left for right (`--mirror`).
    mirror,
    /// Read when a file is loaded: 1 to keep only the buried waters.
    waters_buried,
    /// Read when a file is loaded: the order of the axis stood up the
    /// picture (`--upright-axis`), 0 for none.
    upright_axis,
    /// Read when a file is loaded: `--upright-end`, 0 for none, 1 for thin
    /// and 2 for thick.
    upright_end,
    /// Read when a file is loaded: where the secondary structure comes from
    /// (`--ss`), as `zdepict.SsSource` numbers it: 0 auto, 1 file, 2 compute.
    ss,
    /// Read when a file is loaded: a chemical component's coordinates
    /// (`--component-coords`), 0 ideal and 1 model.
    component_coords,
    /// Read when files are loaded: lay the others over the first
    /// (`--align`).
    superpose,
    has_label_color,
    /// 0xRRGGBB (`--label-color`).
    label_color,
    /// Where the legend goes: 0 for none, 1 to 4 for the corners in the
    /// order of `annotate.Corner`, 5 for (`legend_x`, `legend_y`).
    legend,
    /// 1 for a scale bar (`--scale-bar`), `scale_bar` Angstroms long.
    has_scale_bar,
    /// Where the scale bar goes, as `legend` has it, 0 for the usual place.
    scale_bar_at,
    /// 1 to paint the labels, the legend and the scale bar into the
    /// pictures of `zs_render`; the page draws its own over the view.
    annotated,
    /// The levels of contour and the sheets of papercut (`--levels`); 0
    /// for the look's own.
    levels,
    /// `coat.Metal` of the metal look.
    metal,
    /// How many strands the helix of `zs_strand_color` is seen as; 0 for as
    /// many as colours.
    strands,
    /// `style.Style` of what `over` draws, 1 for the first; 0 for sticks.
    over_style,
    /// The squares across a picture of the pixel look; 0 for its own number.
    pixel_columns,
    has_light,
    has_light_color,
    light_color,
    has_shade_color,
    shade_color,
    has_second_light,
    has_second_light_color,
    second_light_color,
    /// f32 from here on.
    outline,
    fog,
    occlusion,
    pocket,
    ink_tint,
    detail,
    contrast,
    gloss,
    see_through,
    fill,
    ligand_scale,
    glass_shade,
    over_scale,
    /// How many times as wide as high those squares are; 0 for once.
    pixel_aspect,
    glass_rim,
    dots,
    light_x,
    light_y,
    light_z,
    second_light_x,
    second_light_y,
    second_light_z,
    second_light_strength,
    backbone_scale,
    nucleic_scale,
    /// The ends of the colour scale, where the second is over the first.
    ramp_low,
    ramp_high,
    surface_smooth,
    /// Read when a file is loaded; 0 keeps every water.
    waters_within,
    /// 0 for the ligands' scale.
    water_scale,
    /// Degrees; the page writes 45 for the usual angle.
    hatch_angle,
    /// Of `zs_spotlight`: in Angstroms, and 0 to 1.
    spotlight_reach,
    spotlight_dim,
    /// The width of a character of the ascii look, in pixels; 0 for its
    /// own.
    ascii_cell,
    zoom,
    pan_x,
    pan_y,
    /// Pixels to the em, 0 for what fits the picture (`--label-size`).
    label_size,
    legend_x,
    legend_y,
    /// Angstroms, 0 for a round length.
    scale_bar,
    scale_bar_x,
    scale_bar_y,
    /// Nine slots, row by row.
    turn,
};
const slot_count = @backingInt(Slot.turn) + 9;

var slots: [slot_count]u32 = @splat(0);
var loaded: ?zdepict.Loaded = null;
/// The surfaces of what is loaded, kept from one picture to the next: the
/// drafts of a moving view see the same surface from one place after
/// another.
var surfaces: zdepict.surface.Cache = .{ .gpa = gpa };
/// Text of the loaded file, for rebuilding it in another frame.
var source: []u8 = &.{};
/// The text of the structures to be drawn together with the next file that
/// is loaded (`zs_with_add`).
var others: std.ArrayList([]u8) = .empty;
/// Which of the files `zs_load` was given could not be read.
var failed_at: usize = 0;

const Frames = struct {
    count: usize,
    rows: []u32,
    /// Absolute steps: frame, then atom, then axis.
    steps: []i16,
    origin: [3]f32,
    step: f32,
    x: []f32,
    y: []f32,
    z: []f32,

    fn deinit(self: *Frames) void {
        gpa.free(self.rows);
        gpa.free(self.steps);
        gpa.free(self.x);
        gpa.free(self.y);
        gpa.free(self.z);
    }
};
var frames: ?Frames = null;
/// The first frame, whose view, scale and secondary structure the others
/// take.
var reference: ?zdepict.Loaded = null;

fn dropFrames() void {
    if (frames) |*old| old.deinit();
    frames = null;
    if (reference) |*old| old.deinit();
    reference = null;
}

fn buildFrame(index: usize) !zdepict.Loaded {
    const f = &frames.?;
    const base = index * f.rows.len * 3;
    for (f.rows, 0..) |row, i| {
        f.x[row] = f.origin[0] + f.step * @as(f32, @floatFromInt(f.steps[base + i * 3]));
        f.y[row] = f.origin[1] + f.step * @as(f32, @floatFromInt(f.steps[base + i * 3 + 1]));
        f.z[row] = f.origin[2] + f.step * @as(f32, @floatFromInt(f.steps[base + i * 3 + 2]));
    }
    const model = try zdepict.structure.read(gpa, source, .{
        .positions = .{ .x = f.x, .y = f.y, .z = f.z },
        .solvent_names = true,
    });
    return zdepict.adopt(gpa, model, .{}, if (reference) |*first| first else null);
}

fn readFrames(bytes: []const u8) !void {
    const text = try zdepict.input.decode(gpa, bytes);
    defer gpa.free(text);
    if (text.len < 32 or !std.mem.eql(u8, text[0..4], "ZSF1")) return error.BadFrames;
    const rows_total = std.mem.readInt(u32, text[4..8], .little);
    const kept = std.mem.readInt(u32, text[8..12], .little);
    const count = std.mem.readInt(u32, text[12..16], .little);
    // The sizes are the file's word, and must not wrap where usize is 32 bits.
    if (kept == 0 or count == 0) return error.BadFrames;
    const values_wide = @as(u64, kept) * 3 * count;
    if (values_wide * 2 + @as(u64, kept) * 4 + 32 != text.len) return error.BadFrames;
    const values: usize = @intCast(values_wide);

    var f: Frames = .{
        .count = count,
        .rows = try gpa.alloc(u32, kept),
        .steps = &.{},
        .origin = undefined,
        .step = @bitCast(std.mem.readInt(u32, text[28..32], .little)),
        .x = &.{},
        .y = &.{},
        .z = &.{},
    };
    var handed = false;
    errdefer if (!handed) f.deinit();
    for (&f.origin, 0..) |*value, k| value.* = @bitCast(std.mem.readInt(u32, text[16 + k * 4 ..][0..4], .little));
    for (f.rows, 0..) |*row, i| {
        row.* = std.mem.readInt(u32, text[32 + i * 4 ..][0..4], .little);
        if (row.* >= rows_total) return error.BadFrames;
    }
    f.steps = try gpa.alloc(i16, values);
    const body = text[32 + @as(usize, kept) * 4 ..];
    const per_frame = @as(usize, kept) * 3;
    for (f.steps, 0..) |*value, i| {
        const delta = std.mem.readInt(i16, body[i * 2 ..][0..2], .little);
        value.* = if (i >= per_frame) f.steps[i - per_frame] +% delta else delta;
    }
    f.x = try gpa.alloc(f32, rows_total);
    f.y = try gpa.alloc(f32, rows_total);
    f.z = try gpa.alloc(f32, rows_total);
    @memset(f.x, 0);
    @memset(f.y, 0);
    @memset(f.z, 0);

    dropFrames();
    frames = f;
    handed = true;
    errdefer dropFrames();
    reference = try buildFrame(0);
    const first = try buildFrame(0);
    if (loaded) |*old| old.deinit();
    loaded = first;
}

/// A trajectory file as it comes from a simulation, read from memory with
/// ztraj's readers.
const Simulation = struct {
    reader: union(Kind) {
        xtc: ztraj.xtc.XtcReader,
        trr: ztraj.trr.TrrReader,
        dcd: ztraj.dcd.DcdReader,
        nc: ztraj.nc.NcReader,
    },
    atoms: usize,
    read: usize = 0,
    x: []f32 = &.{},
    y: []f32 = &.{},
    z: []f32 = &.{},
    box: ?zdepict.periodic.Box = null,

    const Kind = enum { xtc, trr, dcd, nc };

    /// Tells the format from the first bytes.
    fn kind(bytes: []const u8) ?Kind {
        if (bytes.len < 8) return null;
        const magic = std.mem.readInt(u32, bytes[0..4], .big);
        if (magic == 1995) return .xtc;
        if (magic == 1993) return .trr;
        if (std.mem.eql(u8, bytes[4..8], "CORD")) return .dcd;
        if (std.mem.startsWith(u8, bytes, "CDF")) return .nc;
        return null;
    }

    const Error = error{ UnknownTrajectoryFormat, BadTrajectory, FixedAtomsNotSupported, OutOfMemory };

    /// The readers' errors, reduced to what the page has words for.
    fn plain(err: anyerror) Error {
        return switch (err) {
            error.OutOfMemory => error.OutOfMemory,
            error.FixedAtomsNotSupported => error.FixedAtomsNotSupported,
            else => error.BadTrajectory,
        };
    }

    /// `bytes` must stay valid while the reader is used.
    fn init(bytes: []const u8) Error!Simulation {
        switch (kind(bytes) orelse return error.UnknownTrajectoryFormat) {
            .xtc => {
                const reader = ztraj.xtc.XtcReader.fromBytes(gpa, bytes) catch |err| return plain(err);
                return .{ .reader = .{ .xtc = reader }, .atoms = reader.nAtoms() };
            },
            .trr => {
                const reader = ztraj.trr.TrrReader.fromBytes(gpa, bytes) catch |err| return plain(err);
                return .{ .reader = .{ .trr = reader }, .atoms = reader.nAtoms() };
            },
            .dcd => {
                const reader = ztraj.dcd.DcdReader.fromBytes(gpa, bytes) catch |err| return plain(err);
                return .{ .reader = .{ .dcd = reader }, .atoms = reader.nAtoms() };
            },
            .nc => {
                const reader = ztraj.nc.NcReader.fromBytes(gpa, bytes) catch |err| return plain(err);
                return .{ .reader = .{ .nc = reader }, .atoms = reader.nAtoms() };
            },
        }
    }

    fn deinit(self: *Simulation) void {
        switch (self.reader) {
            inline else => |*reader| reader.deinit(),
        }
    }

    /// Reads the next frame; false at the end. A file that is cut off or
    /// damaged after its first frame ends at the last frame that reads.
    fn next(self: *Simulation) Error!bool {
        const frame = switch (self.reader) {
            inline else => |*reader| reader.next() catch |err| {
                if (self.read > 0) return false;
                return plain(err);
            },
        } orelse return false;
        self.read += 1;
        self.x = frame.x;
        self.y = frame.y;
        self.z = frame.z;
        self.box = frame.box_vectors;
        return true;
    }
};

/// Reads an XTC, TRR, DCD or AMBER NetCDF file, making its molecules whole and fitting
/// each frame onto the first as `movie.pack` does.
fn readTrajectory(bytes: []const u8) !void {
    var reader = try Simulation.init(bytes);
    defer reader.deinit();
    return play(&reader);
}

/// The models of the loaded file, one after another.
const Models = struct {
    all: zdepict.structure.Ensemble,
    at: usize = 0,
    atoms: usize,
    x: []f32 = &.{},
    y: []f32 = &.{},
    z: []f32 = &.{},
    box: ?zdepict.periodic.Box = null,

    fn next(self: *Models) !bool {
        if (self.at >= self.all.count) return false;
        const from = self.at * self.all.rows;
        self.at += 1;
        self.x = self.all.x[from..][0..self.all.rows];
        self.y = self.all.y[from..][0..self.all.rows];
        self.z = self.all.z[from..][0..self.all.rows];
        return true;
    }
};

fn readModels() !void {
    var all = try zdepict.structure.ensemble(gpa, source);
    defer all.deinit(gpa);
    if (all.count < 2) return error.OneModel;
    var models: Models = .{ .all = all, .atoms = all.rows };
    return play(&models);
}

/// Makes the frames `reader` gives the trajectory of the loaded file.
fn play(reader: anytype) !void {
    const vec = zdepict.vec;
    if (!try reader.next()) return error.NoFrames;

    var whole: ?zdepict.periodic.Whole = null;
    defer if (whole) |*w| w.deinit();
    if (reader.box != null) {
        // What is bonded is found in the frame as it is stored.
        var stored = try zdepict.structure.read(gpa, source, .{
            .positions = .{ .x = reader.x, .y = reader.y, .z = reader.z },
            .solvent_names = true,
        });
        defer stored.deinit();
        whole = try .init(gpa, &stored, reader.box);
        if (whole) |*w| try w.apply(reader.x, reader.y, reader.z, reader.box);
    }

    const model = try zdepict.structure.read(gpa, source, .{
        .positions = .{ .x = reader.x, .y = reader.y, .z = reader.z },
        .solvent_names = true,
    });
    var first = try zdepict.adopt(gpa, model, .{}, null);
    // Until the globals take them over.
    var handed = false;
    errdefer if (!handed) first.deinit();
    const entry = &first.subject.entry;
    if (entry.atoms.len == 0) return error.NoAtoms;

    var f: Frames = .{ .count = 0, .rows = &.{}, .steps = &.{}, .origin = .{ 0, 0, 0 }, .step = 0.01, .x = &.{}, .y = &.{}, .z = &.{} };
    errdefer if (!handed) f.deinit();
    f.rows = try gpa.alloc(u32, entry.atoms.len);
    for (entry.atoms, f.rows) |atom, *row| {
        row.* = atom.row;
        for (0..3) |k| f.origin[k] += atom.pos[k] / @as(f32, @floatFromInt(entry.atoms.len));
    }
    var far: f32 = 0;
    for (entry.atoms) |atom| far = @max(far, vec.distance(atom.pos, f.origin));
    f.step = @max(0.01, 3 * far / 32000);

    var fixed: []vec.Vec3 = &.{};
    defer gpa.free(fixed);
    var moving: []vec.Vec3 = &.{};
    defer gpa.free(moving);
    if (entry.trace_rows.len >= 3) {
        fixed = try gpa.alloc(vec.Vec3, entry.trace_rows.len);
        moving = try gpa.alloc(vec.Vec3, entry.trace_rows.len);
        for (entry.trace_rows, fixed) |row, *point| point.* = .{ reader.x[row], reader.y[row], reader.z[row] };
    }

    var steps: std.ArrayList(i16) = .empty;
    defer steps.deinit(gpa);
    while (true) {
        var motion: zdepict.fit.Motion = .{};
        if (f.count > 0 and fixed.len > 0) {
            for (entry.trace_rows, moving) |row, *point| point.* = .{ reader.x[row], reader.y[row], reader.z[row] };
            motion = zdepict.fit.superpose(fixed, moving);
        }
        try steps.ensureUnusedCapacity(gpa, f.rows.len * 3);
        for (f.rows) |row| {
            const p = motion.apply(.{ reader.x[row], reader.y[row], reader.z[row] });
            for (0..3) |k| {
                const q = @round((p[k] - f.origin[k]) / f.step);
                // A frame that blew up has positions that are no numbers.
                steps.appendAssumeCapacity(if (std.math.isFinite(q)) @intFromFloat(std.math.clamp(q, -32767, 32767)) else 0);
            }
        }
        f.count += 1;
        if (!try reader.next()) break;
        if (whole) |*w| try w.apply(reader.x, reader.y, reader.z, reader.box);
    }
    f.steps = try steps.toOwnedSlice(gpa);
    f.x = try gpa.alloc(f32, reader.atoms);
    f.y = try gpa.alloc(f32, reader.atoms);
    f.z = try gpa.alloc(f32, reader.atoms);
    @memset(f.x, 0);
    @memset(f.y, 0);
    @memset(f.z, 0);

    dropFrames();
    frames = f;
    reference = first;
    handed = true;
    errdefer dropFrames();
    const shown = try buildFrame(0);
    if (loaded) |*old| old.deinit();
    loaded = shown;
}

/// Takes a trajectory of the loaded structure and shows its first frame:
/// either the packed form above or an XTC, TRR, DCD or AMBER NetCDF file.
/// Returns the number of frames, or 0 with `zs_message` saying why not.
export fn zs_frames(ptr: [*]const u8, len: usize) u32 {
    if (loaded == null) return 0;
    const bytes = ptr[0..len];
    (if (Simulation.kind(bytes) != null) readTrajectory(bytes) else readFrames(bytes)) catch |err| {
        message = @errorName(err);
        return 0;
    };
    return @intCast(frames.?.count);
}

/// Makes the models of the loaded file, where it has several (an NMR
/// ensemble), its trajectory. Returns their number, or 0.
export fn zs_models() u32 {
    if (loaded == null or source.len == 0) return 0;
    if (loaded.?.subject == .entry and loaded.?.subject.entry.models.len > 0) return 0;
    readModels() catch return 0;
    return @intCast(frames.?.count);
}

/// Moves the atoms to a frame of the trajectory. Returns 1 on success.
export fn zs_frame(index: u32) u32 {
    const f = &(frames orelse return 0);
    const next = buildFrame(@min(index, f.count - 1)) catch |err| {
        message = @errorName(err);
        return 0;
    };
    if (loaded) |*old| old.deinit();
    loaded = next;
    return 1;
}
var image: []u8 = &.{};
var message: []const u8 = "";
var info_buffer: [512]u8 = undefined;
/// The atom picked out, kept across frames of a trajectory.
var mark: ?u32 = null;
var pick_buffer: [256]u8 = undefined;
var pick_len: usize = 0;

fn int(slot: Slot) u32 {
    return slots[@backingInt(slot)];
}

fn float(slot: Slot, offset: usize) f32 {
    return @bitCast(slots[@backingInt(slot) + offset]);
}

fn enumOf(comptime T: type, slot: Slot) T {
    const values = std.enums.values(T);
    return values[@min(int(slot), values.len - 1)];
}

fn rgbOf(packed_rgb: u32) zdepict.style.Rgb {
    return .{ @truncate(packed_rgb >> 16), @truncate(packed_rgb >> 8), @truncate(packed_rgb) };
}

/// Colours the page chose for single chains. The ids are copies.
var chain_colors: std.ArrayList(zdepict.style.ChainColor) = .empty;
/// The colours of the chains of a ring in turn (`style.Options.ring_colors`).
var ring_colors: std.ArrayList(zdepict.style.Rgb) = .empty;

export fn zs_ring_colors_clear() void {
    ring_colors.clearRetainingCapacity();
}

/// Adds a colour, 0xRRGGBB, to the end of the ring's. Returns 1, or 0 when
/// there is no memory for it.
export fn zs_ring_color(rgb: u32) u32 {
    ring_colors.append(gpa, rgbOf(rgb)) catch return 0;
    return 1;
}

/// The colours of the strands of a helix in turn
/// (`style.Options.strand_colors`).
var strand_colors: std.ArrayList(zdepict.style.Rgb) = .empty;

export fn zs_strand_colors_clear() void {
    strand_colors.clearRetainingCapacity();
}

/// Adds a colour, 0xRRGGBB, to the end of the strands'. Returns 1, or 0
/// when there is no memory for it.
export fn zs_strand_color(rgb: u32) u32 {
    strand_colors.append(gpa, rgbOf(rgb)) catch return 0;
    return 1;
}

/// The colours the pixel look is held to (`Options.pixel_colors`).
var pixel_colors: std.ArrayList(zdepict.style.Rgb) = .empty;

export fn zs_pixel_colors_clear() void {
    pixel_colors.clearRetainingCapacity();
}

/// Adds a colour, 0xRRGGBB, to the end of the pixel look's. Returns 1, or
/// 0 when there is no memory for it.
export fn zs_pixel_color(rgb: u32) u32 {
    pixel_colors.append(gpa, rgbOf(rgb)) catch return 0;
    return 1;
}

/// The colours of the scale of `bfactor` and `rainbow`
/// (`style.Options.ramp`).
var ramp: std.ArrayList(zdepict.style.Rgb) = .empty;

export fn zs_ramp_clear() void {
    ramp.clearRetainingCapacity();
}

/// Adds a colour, 0xRRGGBB, to the high end of the scale. Returns 1, or 0
/// when there is no memory for it.
export fn zs_ramp_color(rgb: u32) u32 {
    ramp.append(gpa, rgbOf(rgb)) catch return 0;
    return 1;
}

/// The colours of the copies of an assembly in turn
/// (`style.Options.copy_colors`).
var copy_colors: std.ArrayList(zdepict.style.Rgb) = .empty;

export fn zs_copy_colors_clear() void {
    copy_colors.clearRetainingCapacity();
}

/// Adds a colour, 0xRRGGBB, to the end of the copies'. Returns 1, or 0
/// when there is no memory for it.
export fn zs_copy_color(rgb: u32) u32 {
    copy_colors.append(gpa, rgbOf(rgb)) catch return 0;
    return 1;
}

/// The hatch look's angles the page chose for single chains. The ids are
/// copies.
var hatch_angles: std.ArrayList(zdepict.style.HatchAngle) = .empty;

/// Forgets every chain's own hatch angle.
export fn zs_hatch_angles_clear() void {
    for (hatch_angles.items) |one| gpa.free(one.asym);
    hatch_angles.clearRetainingCapacity();
}

/// Hatches the chains with this `label_asym_id` (or `*`, `A#2`, as
/// `--hatch-angle` names them) at `angle` degrees in the pictures that
/// follow. Returns 1 on success, 0 when there is no memory or no room.
export fn zs_hatch_angle(ptr: [*]const u8, len: usize, angle: f32) u32 {
    if (hatch_angles.items.len == zdepict.style.max_hatch_angles) return 0;
    const asym = gpa.dupe(u8, ptr[0..len]) catch return 0;
    hatch_angles.append(gpa, .{ .asym = asym, .angle = std.math.clamp(angle, -360, 360) }) catch {
        gpa.free(asym);
        return 0;
    };
    return 1;
}

/// Forgets every chain's own colour.
export fn zs_chain_colors_clear() void {
    for (chain_colors.items) |one| gpa.free(one.asym);
    chain_colors.clearRetainingCapacity();
}

/// Gives the chains with this `label_asym_id` the colour `rgb` (0xRRGGBB)
/// in the pictures that follow. Returns 1 on success.
export fn zs_chain_color(ptr: [*]const u8, len: usize, rgb: u32) u32 {
    const asym = gpa.dupe(u8, ptr[0..len]) catch return 0;
    chain_colors.append(gpa, .{ .asym = asym, .rgb = rgbOf(rgb) }) catch {
        gpa.free(asym);
        return 0;
    };
    return 1;
}

/// Styles the page chose for single chains. The ids are copies.
var chain_styles: std.ArrayList(zdepict.style.ChainStyle) = .empty;

/// Forgets every chain's own style.
export fn zs_chain_styles_clear() void {
    for (chain_styles.items) |one| gpa.free(one.asym);
    chain_styles.clearRetainingCapacity();
}

/// Draws the chains with this `label_asym_id` in the style numbered
/// `chosen` (as `zs_names` numbers them) in the pictures that follow; -1
/// draws nothing of them, -2 only their ligands. Returns 1 on success.
export fn zs_chain_style(ptr: [*]const u8, len: usize, chosen: i32) u32 {
    const styles = std.enums.values(zdepict.style.Style);
    const asym = gpa.dupe(u8, ptr[0..len]) catch return 0;
    chain_styles.append(gpa, .{
        .asym = asym,
        .style = if (chosen < 0) null else styles[@min(@as(usize, @intCast(chosen)), styles.len - 1)],
        .ligands = chosen == -2,
    }) catch {
        gpa.free(asym);
        return 0;
    };
    return 1;
}

/// Styles the page gave to selections of residues. The texts are copies.
var style_where: std.ArrayList(zdepict.style.StyleWhere) = .empty;

/// Forgets every selection's own style.
export fn zs_style_where_clear() void {
    for (style_where.items) |one| gpa.free(one.selection);
    style_where.clearRetainingCapacity();
}

/// Draws the residues of the selection in the style numbered `chosen` (as
/// `zs_names` numbers them) in the pictures that follow, over the styles
/// given before; -1 draws nothing of them. Returns 1 on success.
export fn zs_style_where(ptr: [*]const u8, len: usize, chosen: i32) u32 {
    const styles = std.enums.values(zdepict.style.Style);
    const text = gpa.dupe(u8, ptr[0..len]) catch return 0;
    style_where.append(gpa, .{
        .selection = text,
        .style = if (chosen < 0) null else styles[@min(@as(usize, @intCast(chosen)), styles.len - 1)],
    }) catch {
        gpa.free(text);
        return 0;
    };
    return 1;
}

/// What the page left out and brought back. The texts are copies.
var hide: std.ArrayList(zdepict.style.Hide) = .empty;

export fn zs_hide_clear() void {
    for (hide.items) |one| gpa.free(one.selection);
    hide.clearRetainingCapacity();
}

/// Leaves out the residues of the selection in the pictures that follow,
/// or (`shown` 1) brings back what an earlier one left out. Returns 1 on
/// success.
export fn zs_hide(ptr: [*]const u8, len: usize, shown: u32) u32 {
    const text = gpa.dupe(u8, ptr[0..len]) catch return 0;
    hide.append(gpa, .{ .selection = text, .shown = shown != 0 }) catch {
        gpa.free(text);
        return 0;
    };
    return 1;
}

/// Colours the page gave to selections, and the selection whose side
/// chains are drawn. The texts are copies.
var paints: std.ArrayList(zdepict.style.Paint) = .empty;
var sticks: []u8 = &.{};

export fn zs_paints_clear() void {
    for (paints.items) |one| gpa.free(one.selection);
    paints.clearRetainingCapacity();
}

/// Colours the selection `rgb` (0xRRGGBB) in the pictures that follow,
/// over those given before. Returns 1 on success.
export fn zs_paint(ptr: [*]const u8, len: usize, rgb: u32) u32 {
    const text = gpa.dupe(u8, ptr[0..len]) catch return 0;
    paints.append(gpa, .{ .selection = text, .rgb = rgbOf(rgb) }) catch {
        gpa.free(text);
        return 0;
    };
    return 1;
}

/// Draws the side chains of the selection in the pictures that follow; an
/// empty one for none. Returns 1 on success.
export fn zs_sticks(ptr: [*]const u8, len: usize) u32 {
    const text = gpa.dupe(u8, ptr[0..len]) catch return 0;
    gpa.free(sticks);
    sticks = text;
    return 1;
}

/// What keeps its colours in the pictures that follow while the rest fades;
/// empty for no spotlight. A copy.
var spotlight: []u8 = &.{};

/// Lights this selection; an empty one lights everything. Returns 1 on
/// success.
export fn zs_spotlight(ptr: [*]const u8, len: usize) u32 {
    const text = gpa.dupe(u8, ptr[0..len]) catch return 0;
    gpa.free(spotlight);
    spotlight = text;
    return 1;
}

/// The selection of the waters kept (`--waters-where`), read when a file
/// is loaded, and the selection whose centre is put at the middle of the
/// picture (`--center-on`); empty for none. Copies.
var waters_where: []u8 = &.{};
var center_on: []u8 = &.{};

/// Keeps only the waters this selection selects in the files loaded from
/// now on; an empty one keeps them all. Returns 1 on success.
export fn zs_waters_where(ptr: [*]const u8, len: usize) u32 {
    const text = gpa.dupe(u8, ptr[0..len]) catch return 0;
    gpa.free(waters_where);
    waters_where = text;
    return 1;
}

/// Puts the centre of this selection at the middle of the pictures that
/// follow; an empty one for the usual middle. Returns 1 on success.
export fn zs_center_on(ptr: [*]const u8, len: usize) u32 {
    const text = gpa.dupe(u8, ptr[0..len]) catch return 0;
    gpa.free(center_on);
    center_on = text;
    return 1;
}

/// Colours the page gave to whole ligands, by chemical component id. The
/// ids are copies.
var ligand_colors: std.ArrayList(zdepict.style.LigandColor) = .empty;

export fn zs_ligand_colors_clear() void {
    for (ligand_colors.items) |one| gpa.free(one.id);
    ligand_colors.clearRetainingCapacity();
}

/// Colours every ligand with this component id `rgb` (0xRRGGBB) in the
/// pictures that follow. Returns 1 on success.
export fn zs_ligand_color(ptr: [*]const u8, len: usize, rgb: u32) u32 {
    const id = gpa.dupe(u8, ptr[0..len]) catch return 0;
    ligand_colors.append(gpa, .{ .id = id, .rgb = rgbOf(rgb) }) catch {
        gpa.free(id);
        return 0;
    };
    return 1;
}

/// A list of ids, as a comma-separated text the page hands over: the text
/// is kept, and the ids are slices of it.
const IdList = struct {
    text: []u8 = &.{},
    ids: std.ArrayList([]const u8) = .empty,

    fn set(self: *IdList, given: []const u8) u32 {
        const text = gpa.dupe(u8, given) catch return 0;
        var ids: std.ArrayList([]const u8) = .empty;
        var each = std.mem.tokenizeAny(u8, text, ", ");
        while (each.next()) |id| {
            ids.append(gpa, id) catch {
                ids.deinit(gpa);
                gpa.free(text);
                return 0;
            };
        }
        self.ids.deinit(gpa);
        gpa.free(self.text);
        self.* = .{ .text = text, .ids = ids };
        return 1;
    }
};

/// Ids of the chains whose surface stays opaque under the glass.
var solid_chains: IdList = .{};
/// The selection drawn over the glass.
var over: []u8 = &.{};

/// With see-through: keeps the surface of these chains, such as "A,B",
/// opaque under the glass of the others; empty for none. Returns 1 on
/// success.
export fn zs_solid(ptr: [*]const u8, len: usize) u32 {
    return solid_chains.set(ptr[0..len]);
}

/// With see-through: draws the residues of this selection over the glass,
/// as sticks; empty for none. Returns 1 on success.
export fn zs_over(ptr: [*]const u8, len: usize) u32 {
    const text = gpa.dupe(u8, ptr[0..len]) catch return 0;
    gpa.free(over);
    over = text;
    return 1;
}

/// How many atoms of what is loaded the selection names, by the ids in
/// the slots; -1 when the text is not a selection.
export fn zs_selected(ptr: [*]const u8, len: usize) i32 {
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const text = ptr[0..len];
    if (!zdepict.select.valid(gpa, text)) return -1;
    const subject = &(loaded orelse return 0);
    const model = switch (subject.subject) {
        .entry => |*entry| entry,
        .compound => return 0,
    };
    const ids = enumOf(zdepict.structure.ChainIds, .chain_ids);
    const mask = zdepict.select.residues(arena.allocator(), model, text, ids) catch return -1;
    var count: i32 = 0;
    for (mask) |chosen| count += @intFromBool(chosen);
    return count;
}

/// What `zs_list` or `zs_residues` wrote, kept until the next call.
var report: std.Io.Writer.Allocating = .init(gpa);

export fn zs_report() [*]const u8 {
    return report.written().ptr;
}

/// What is loaded, as `zdepict --list` writes it. Returns the length of
/// the text at `zs_report`.
export fn zs_list() usize {
    report.clearRetainingCapacity();
    const subject = &(loaded orelse return 0);
    zdepict.list(subject, &report.writer) catch report.clearRetainingCapacity();
    return report.written().len;
}

/// At most this many residues are named by `zs_residues`.
const most_residues = 400;

/// JSON: the residues a selection names, by the ids in the slots, whole as
/// `zs_selected` counts them: `ok` (false when the text is no selection),
/// how many `residues` and `atoms` there are, the `list` of the first of
/// them, and how far the selection (`radius`) and all that is loaded
/// (`whole`) reach from their own middles, in Angstroms. Returns its
/// length; the text is at `zs_report`.
export fn zs_residues(ptr: [*]const u8, len: usize) usize {
    report.clearRetainingCapacity();
    writeResidues(ptr[0..len]) catch {
        report.clearRetainingCapacity();
        report.writer.writeAll("{\"ok\":false}") catch {};
    };
    return report.written().len;
}

/// Of several structures drawn together, which one the chain `ordinal` is
/// of, from 1; else 0.
fn modelOf(model: *const zdepict.structure.Structure, ordinal: u32) u32 {
    return if (model.models.len > 0) model.copyOf(ordinal) else 0;
}

fn writeResidues(text: []const u8) !void {
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const Named = struct { chain: []const u8, name: []const u8, number: i32, insertion: []const u8, atoms: usize, model: u32 };
    var list: std.ArrayList(Named) = .empty;
    var residues: usize = 0;
    var atoms: usize = 0;
    var radius: f32 = 0;
    var whole: f32 = 0;
    const ok = zdepict.select.valid(gpa, text);
    if (ok) if (loaded) |*subject| switch (subject.subject) {
        .compound => {},
        .entry => |*model| {
            const ids = enumOf(zdepict.structure.ChainIds, .chain_ids);
            const mask = try zdepict.select.residues(arena, model, text, ids);
            var group: ?u32 = null;
            for (model.atoms, mask) |*atom, chosen| {
                if (!chosen) continue;
                atoms += 1;
                if (group != atom.group) {
                    group = atom.group;
                    residues += 1;
                    if (list.items.len < most_residues) try list.append(arena, .{
                        .chain = model.chainId(atom.chain, ids),
                        .name = model.componentId(atom.comp_key),
                        .number = atom.number,
                        .insertion = if (atom.insertion == ' ') "" else (&atom.insertion)[0..1],
                        .atoms = 0,
                        .model = modelOf(model, atom.chain),
                    });
                }
                if (residues <= most_residues) list.items[list.items.len - 1].atoms += 1;
            }
            radius = reachOf(model.atoms, mask);
            whole = reachOf(model.atoms, null);
        },
    };
    try std.json.Stringify.value(.{
        .ok = ok,
        .residues = residues,
        .atoms = atoms,
        .radius = radius,
        .whole = whole,
        .list = list.items,
    }, .{}, &report.writer);
}

/// How far the atoms `mask` names, or all of them, lie from their middle.
fn reachOf(atoms: []const zdepict.structure.Atom, mask: ?[]const bool) f32 {
    var sum: zdepict.vec.Vec3 = .{ 0, 0, 0 };
    var count: f32 = 0;
    for (atoms, 0..) |*atom, i| {
        if (mask) |chosen| if (!chosen[i]) continue;
        for (0..3) |k| sum[k] += atom.pos[k];
        count += 1;
    }
    if (count == 0) return 0;
    var most: f32 = 0;
    for (atoms, 0..) |*atom, i| {
        if (mask) |chosen| if (!chosen[i]) continue;
        var square: f32 = 0;
        for (0..3) |k| {
            const d = atom.pos[k] - sum[k] / count;
            square += d * d;
        }
        most = @max(most, square);
    }
    return @sqrt(most);
}

var chains_text: std.ArrayList(u8) = .empty;

/// JSON: the polymer chains of what is loaded, one entry for each
/// `label_asym_id` in order, with the number of residues under that id and
/// the colour (`rrggbb`) the palette and colouring in the slots give the
/// chain when none is chosen for it. Of several structures drawn together
/// each has its own chains: their ids end in its number, `A#2`, which is
/// the entry's `model`. Its length is `zs_chains_len`.
export fn zs_chains() [*]const u8 {
    chains_text.clearRetainingCapacity();
    writeChains() catch {
        chains_text.clearRetainingCapacity();
        chains_text.appendSlice(gpa, "[]") catch {};
    };
    return chains_text.items.ptr;
}

export fn zs_chains_len() usize {
    return chains_text.items.len;
}

fn writeChains() !void {
    try chains_text.append(gpa, '[');
    const subject = &(loaded orelse return chains_text.append(gpa, ']'));
    const model = switch (subject.subject) {
        .entry => |*entry| entry,
        .compound => return chains_text.append(gpa, ']'),
    };
    var draw = options(16, 16).draw;
    draw.chain_colors = &.{};
    draw.mark = null;
    const scheme = zdepict.style.Scheme.init(draw, model, .cartoon);
    const Key = struct { u32, []const u8 };
    const Same = struct {
        pub fn hash(_: @This(), key: Key) u64 {
            return std.hash.Wyhash.hash(key[0], key[1]);
        }
        pub fn eql(_: @This(), a: Key, b: Key) bool {
            return a[0] == b[0] and std.mem.eql(u8, a[1], b[1]);
        }
    };
    var seen: std.HashMapUnmanaged(Key, usize, Same, std.hash_map.default_max_load_percentage) = .empty;
    defer seen.deinit(gpa);
    var counts: std.ArrayList(usize) = .empty;
    defer counts.deinit(gpa);
    var first: std.ArrayList(usize) = .empty;
    defer first.deinit(gpa);
    for (model.chains, 0..) |chain, index| {
        const entry = try seen.getOrPut(gpa, .{ modelOf(model, chain.ordinal), chain.id(draw.chain_ids) });
        if (!entry.found_existing) {
            entry.value_ptr.* = counts.items.len;
            try counts.append(gpa, 0);
            try first.append(gpa, index);
        }
        counts.items[entry.value_ptr.*] += chain.residues.len;
    }
    var buffer: [160]u8 = undefined;
    for (first.items, counts.items, 0..) |index, count, i| {
        const chain = model.chains[index];
        // An id with a character JSON would need escaped is left out.
        const id = chain.id(draw.chain_ids);
        if (id.len > 64 or std.mem.indexOfAny(u8, id, "\"\\") != null) continue;
        const rgb = scheme.chain(chain, index);
        const in = modelOf(model, chain.ordinal);
        var tail_buffer: [12]u8 = undefined;
        const tail = if (in > 0) try std.fmt.bufPrint(&tail_buffer, "#{d}", .{in}) else "";
        const text = try std.fmt.bufPrint(&buffer, "{s}{{\"id\":\"{s}{s}\",\"model\":{d},\"residues\":{d},\"color\":\"{x:0>2}{x:0>2}{x:0>2}\"}}", .{
            if (i > 0 and chains_text.items.len > 1) "," else "", id, tail, in, count, rgb[0], rgb[1], rgb[2],
        });
        try chains_text.appendSlice(gpa, text);
    }
    try chains_text.append(gpa, ']');
}

/// The labels (`--label`), as their values were given, and as read.
var label_texts: std.ArrayList([]u8) = .empty;
var labels: std.ArrayList(zdepict.annotate.Label) = .empty;

export fn zs_labels_clear() void {
    for (label_texts.items) |text| gpa.free(text);
    label_texts.clearRetainingCapacity();
    labels.clearRetainingCapacity();
}

/// Adds a label written as the value of `--label`, and read as that is.
/// Returns 1, or 0 where it cannot be read.
export fn zs_label(ptr: [*]const u8, len: usize) u32 {
    const text = gpa.dupe(u8, ptr[0..len]) catch return 0;
    const label = zdepict.annotate.Label.parse(text, cli.isSelection) orelse {
        gpa.free(text);
        return 0;
    };
    label_texts.append(gpa, text) catch {
        gpa.free(text);
        return 0;
    };
    labels.append(gpa, label) catch {
        gpa.free(label_texts.pop().?);
        return 0;
    };
    return 1;
}

/// A place of the legend or the scale bar from its slots.
fn placeOf(slot: Slot, x: Slot, y: Slot) ?zdepict.annotate.Place {
    const corners = std.enums.values(zdepict.annotate.Corner);
    const n = int(slot);
    if (n >= 1 and n <= corners.len) return .{ .corner = corners[n - 1] };
    if (n == corners.len + 1) return .{ .at = .{ std.math.clamp(float(x, 0), 0, 1), std.math.clamp(float(y, 0), 0, 1) } };
    return null;
}

fn annotationsAsked() zdepict.annotate.Asked {
    const size = float(.label_size, 0);
    return .{
        .labels = labels.items,
        .size = if (size > 0) std.math.clamp(size, 4, 400) else null,
        .color = if (int(.has_label_color) != 0) rgbOf(int(.label_color)) else null,
        .legend = placeOf(.legend, .legend_x, .legend_y),
        .scale_bar = if (int(.has_scale_bar) != 0) @max(float(.scale_bar, 0), 0) else null,
        .scale_bar_at = placeOf(.scale_bar_at, .scale_bar_x, .scale_bar_y),
    };
}

fn options(width: u32, height: u32) zdepict.Options {
    var turn: zdepict.vec.Mat3 = undefined;
    for (0..3) |i| {
        for (0..3) |j| turn[i][j] = float(.turn, i * 3 + j);
    }
    const bg = int(.background);
    const styles = std.enums.values(zdepict.style.Style);
    var asked: zdepict.Options = .{
        .draw = .{
            .style = enumOf(zdepict.style.Style, .style),
            .look = enumOf(zdepict.style.Look, .look),
            .color = enumOf(zdepict.style.ColorBy, .color),
            .palette = enumOf(zdepict.style.Palette, .palette),
            .ligands = enumOf(zdepict.style.Ligands, .ligands),
            .links = enumOf(zdepict.bonds.Links, .links),
            .helix = enumOf(zdepict.style.Helix, .helix),
            .nucleic = enumOf(zdepict.style.Nucleic, .nucleic),
            .loop_smoothing = @intCast(@min(int(.smooth), 8)),
            .mark = mark,
            .chain_colors = chain_colors.items,
            .hatch_angles = hatch_angles.items,
            .chain_styles = chain_styles.items,
            .style_where = style_where.items,
            .pocket = float(.pocket, 0),
            .sticks = sticks,
            .spotlight = .{
                .selection = spotlight,
                .reach = std.math.clamp(float(.spotlight_reach, 0), 0, zdepict.style.Spotlight.max_reach),
                .dim = std.math.clamp(float(.spotlight_dim, 0), 0, 1),
            },
            .paints = paints.items,
            .lighting = .{
                .from = if (int(.has_light) != 0) .{ float(.light_x, 0), float(.light_y, 0), float(.light_z, 0) } else null,
                .color = if (int(.has_light_color) != 0) rgbOf(int(.light_color)) else null,
                .shade_color = if (int(.has_shade_color) != 0) rgbOf(int(.shade_color)) else null,
                .second = if (int(.has_second_light) != 0) .{ float(.second_light_x, 0), float(.second_light_y, 0), float(.second_light_z, 0) } else null,
                .second_color = if (int(.has_second_light_color) != 0) rgbOf(int(.second_light_color)) else null,
                .second_strength = float(.second_light_strength, 0),
            },
            .chain_ids = enumOf(zdepict.structure.ChainIds, .chain_ids),
            .ligand_carbon = if (int(.has_ligand_carbon) != 0) rgbOf(int(.ligand_carbon)) else null,
            .ligand_colors = ligand_colors.items,
            // A block the page has not written yet holds 0.
            .ligand_scale = if (float(.ligand_scale, 0) > 0) std.math.clamp(float(.ligand_scale, 0), 0.2, 5) else 1,
            .hide = hide.items,
            .backbone_scale = if (float(.backbone_scale, 0) > 0) std.math.clamp(float(.backbone_scale, 0), 0.2, 5) else 1,
            .nucleic_scale = if (float(.nucleic_scale, 0) > 0) std.math.clamp(float(.nucleic_scale, 0), 0.2, 5) else 1,
            .surface_smooth = if (float(.surface_smooth, 0) > 0) std.math.clamp(float(.surface_smooth, 0), 0.5, 6) else 1,
            .water_scale = if (float(.water_scale, 0) > 0) std.math.clamp(float(.water_scale, 0), 0.2, 5) else null,
            .ring_colors = ring_colors.items,
            .copy_colors = copy_colors.items,
            .strand_colors = strand_colors.items,
            .strands = @min(int(.strands), 360),
            .ramp = if (ramp.items.len >= 2) ramp.items else &.{},
            .ramp_range = if (float(.ramp_high, 0) > float(.ramp_low, 0)) .{ float(.ramp_low, 0), float(.ramp_high, 0) } else null,
        },
        .turn = turn,
        .mirror = int(.mirror) != 0,
        .zoom = float(.zoom, 0),
        .pan = .{ float(.pan_x, 0), float(.pan_y, 0) },
        .steady = true,
        .width = width,
        .height = height,
        .background = if (int(.has_background) != 0) rgbOf(bg) else null,
        .outline = float(.outline, 0),
        .ascii_cell = if (float(.ascii_cell, 0) > 0) float(.ascii_cell, 0) else zdepict.ascii.default_cell,
        .shadow = int(.shadow) != 0,
        .fog = float(.fog, 0),
        .occlusion = float(.occlusion, 0),
        .ink_tint = float(.ink_tint, 0),
        .detail = float(.detail, 0),
        .contrast = float(.contrast, 0),
        .gloss = float(.gloss, 0),
        .fill = float(.fill, 0),
        .see_through = if (int(.has_see_through) != 0) float(.see_through, 0) else null,
        .within = if (int(.within) > 0) styles[@min(int(.within), styles.len) - 1] else null,
        .ligands_over = int(.ligands_over) != 0,
        .glass = if (int(.has_glass) != 0) rgbOf(int(.glass)) else null,
        .glass_shade = std.math.clamp(float(.glass_shade, 0), 0, 1),
        .glass_rim = std.math.clamp(float(.glass_rim, 0), 0, 1),
        .glass_ink = if (int(.has_glass_ink) != 0) rgbOf(int(.glass_ink)) else null,
        .glass_rim_color = if (int(.has_glass_rim_color) != 0) rgbOf(int(.glass_rim_color)) else null,
        .dots = if (float(.dots, 0) > 0) std.math.clamp(float(.dots, 0), 0.2, 5) else 1,
        .dots_color = if (int(.has_dots_color) != 0) rgbOf(int(.dots_color)) else null,
        .hatch_color = if (int(.has_hatch_color) != 0) rgbOf(int(.hatch_color)) else null,
        .hatch_paper = if (int(.has_hatch_paper) != 0) rgbOf(int(.hatch_paper)) else null,
        .ink = if (int(.has_outline_color) != 0) rgbOf(int(.outline_color)) else null,
        .snow = if (int(.has_snow) != 0) rgbOf(int(.snow)) else null,
        .rime = int(.rime) != 0,
        .dots_pure = int(.dots_pure) != 0,
        .hatch_invert = int(.hatch_invert) != 0,
        .metal = enumOf(zdepict.coat.Metal, .metal),
        .levels = if (int(.levels) > 0) std.math.clamp(int(.levels), 2, 40) else null,
        .hatch_angle = std.math.clamp(float(.hatch_angle, 0), -360, 360),
        .pixel_columns = if (int(.pixel_columns) > 0) std.math.clamp(int(.pixel_columns), zdepict.pixel_look.columns_range[0], zdepict.pixel_look.columns_range[1]) else null,
        .pixel_aspect = if (float(.pixel_aspect, 0) > 0) float(.pixel_aspect, 0) else 1,
        .pixel_colors = pixel_colors.items,
        .over = over,
        .over_style = if (int(.over_style) > 0) styles[@min(int(.over_style), styles.len) - 1] else .sticks,
        .over_color = if (int(.has_over_color) != 0) rgbOf(int(.over_color)) else null,
        // A block the page has not written yet holds 0.
        .over_scale = if (float(.over_scale, 0) > 0) std.math.clamp(float(.over_scale, 0), 0.2, 5) else 1,
        .solid = solid_chains.ids.items,
        .supersample = std.math.clamp(int(.supersample), 1, 4),
        .center_on = center_on,
        .annotations = annotationsAsked(),
    };
    // The centre is found once here, for the picture, the mesh and a pick
    // alike; a selection that selects nothing leaves the usual middle.
    asked.draw = asked.draw.dressed();
    const subject = &(loaded orelse return asked);
    return zdepict.centered(gpa, subject, asked) catch asked;
}

/// The characters of the ascii look for cells `cell_width` pixels wide,
/// as the graphics processor draws them: four numbers (the slot's side, the
/// baseline origin in a slot, x then y, and how far below a cell's middle
/// its baseline lies; the last a float, the rest integers), then the slots'
/// coverage, one byte a pixel, `zs_ascii_chars` slots side by side. Valid
/// until the next call.
var ascii_bytes: []u8 = &.{};
export fn zs_ascii_glyphs(cell_width: f32) ?[*]const u8 {
    gpa.free(ascii_bytes);
    ascii_bytes = &.{};
    var made = zdepict.ascii.atlas(gpa, @max(cell_width, 1)) catch return null;
    defer made.deinit(gpa);
    ascii_bytes = gpa.alloc(u8, 16 + made.cover.len) catch return null;
    std.mem.writeInt(u32, ascii_bytes[0..4], made.slot, .little);
    std.mem.writeInt(i32, ascii_bytes[4..8], made.origin[0], .little);
    std.mem.writeInt(i32, ascii_bytes[8..12], made.origin[1], .little);
    std.mem.writeInt(u32, ascii_bytes[12..16], @bitCast(made.baseline), .little);
    @memcpy(ascii_bytes[16..], made.cover);
    return ascii_bytes.ptr;
}
export fn zs_ascii_chars() usize {
    return zdepict.ascii.chars.len;
}

/// Takes the page's rows of the dictionary (`dictionary.write`), which have to
/// stay where they are.
export fn zs_orders(ptr: [*]const u8, len: usize) void {
    zdepict.dictionary.extra = ptr[0..len];
}

export fn zs_alloc(len: usize) ?[*]u8 {
    const bytes = gpa.alloc(u8, len) catch return null;
    return bytes.ptr;
}

export fn zs_free(ptr: [*]u8, len: usize) void {
    gpa.free(ptr[0..len]);
}

export fn zs_slots() [*]u32 {
    return &slots;
}

export fn zs_slot_count() usize {
    return slot_count;
}

/// How the structures drawn together are turned and moved
/// (`Options.turns`, `Options.moves`), and laid along curves
/// (`Options.bends`), for the next `zs_load`.
var turns: std.ArrayList(zdepict.models.Step) = .empty;
var moves: std.ArrayList(zdepict.models.Step) = .empty;

var bends: std.ArrayList(zdepict.bend.Bend) = .empty;

export fn zs_steps_clear() void {
    for (bends.items) |one| if (one.path == .points) gpa.free(one.path.points);
    bends.clearRetainingCapacity();
    turns.clearRetainingCapacity();
    moves.clearRetainingCapacity();
}

/// Lays structure `model`, from 1, along a curve, written as `--bend` has
/// it. Returns 1, or 0 where it is no curve.
export fn zs_bend(model: u32, ptr: [*]const u8, len: usize) u32 {
    const points = gpa.alloc(zdepict.vec.Vec3, zdepict.bend.max_points) catch return 0;
    defer gpa.free(points);
    var path = zdepict.bend.parse(ptr[0..len], points) orelse return 0;
    if (path == .points) path = .{ .points = gpa.dupe(zdepict.vec.Vec3, path.points) catch return 0 };
    bends.append(gpa, .{ .model = model, .path = path }) catch return 0;
    return 1;
}

/// Adds a turn (`turning` not 0) or a move of structure `model`, from 1.
/// Returns 1, or 0 when there is no memory for it.
export fn zs_step(turning: u32, model: u32, x: f32, y: f32, z: f32) u32 {
    for ([_]f32{ x, y, z }) |v| if (!(@abs(v) <= 1e6)) return 1;
    (if (turning != 0) &turns else &moves).append(gpa, .{ .model = model, .by = .{ x, y, z } }) catch return 0;
    return 1;
}

/// Forgets the files of `zs_with_add`.
export fn zs_with_clear() void {
    for (others.items) |text| gpa.free(text);
    others.clearRetainingCapacity();
}

/// Adds a file to be drawn together with the one `zs_load` reads next.
/// Returns 1 on success; on failure `zs_message` says why.
export fn zs_with_add(ptr: [*]const u8, len: usize) u32 {
    const text = zdepict.input.decode(gpa, ptr[0..len]) catch |err| {
        message = @errorName(err);
        return 0;
    };
    others.append(gpa, text) catch {
        gpa.free(text);
        message = "OutOfMemory";
        return 0;
    };
    return 1;
}

/// After a `zs_load` that failed: which file it was, 0 for the one given
/// to it and from 1 those added.
export fn zs_failed_at() usize {
    return failed_at;
}

/// `loadAll`, but where the structure is no helix to be bent: then without.
fn loadBent(text: []const u8, reading: *zdepict.Options, missing: *bool) zdepict.LoadError!zdepict.Loaded {
    return loadAll(text, reading.*) catch |err| {
        if (err != error.NoHelix) return err;
        missing.* = true;
        reading.bends = &.{};
        return loadAll(text, reading.*);
    };
}

/// What the page is given again and again, read with the files added.
fn loadAll(text: []const u8, reading: zdepict.Options) zdepict.LoadError!zdepict.Loaded {
    const sources = try gpa.alloc([]const u8, 1 + others.items.len);
    defer gpa.free(sources);
    sources[0] = text;
    for (sources[1..], others.items) |*to, other| to.* = other;
    return zdepict.loadSeveral(gpa, sources, reading, &failed_at);
}

/// Reads a file, and those of `zs_with_add` with it. `assembly` and `component` may be empty. Returns 1 on
/// success; on failure `zs_message` says why.
export fn zs_load(
    ptr: [*]const u8,
    len: usize,
    assembly_ptr: [*]const u8,
    assembly_len: usize,
    component_ptr: [*]const u8,
    component_len: usize,
) u32 {
    if (loaded) |*old| old.deinit();
    loaded = null;
    surfaces.clear();
    zdepict.surface.cache = &surfaces;
    mark = null;
    dropFrames();
    gpa.free(source);
    source = &.{};
    failed_at = 0;
    const text = zdepict.input.decode(gpa, ptr[0..len]) catch |err| {
        message = @errorName(err);
        return 0;
    };
    source = text;
    const within = float(.waters_within, 0);
    // The alternate location's characters, from the lowest byte up.
    const altloc_bytes: [4]u8 = @bitCast(int(.altloc));
    const altloc_len = std.mem.indexOfScalar(u8, &altloc_bytes, 0) orelse 4;
    var reading: zdepict.Options = .{
        .altloc = if (altloc_len > 0) altloc_bytes[0..altloc_len] else null,
        .assembly = if (assembly_len > 0) assembly_ptr[0..assembly_len] else null,
        .component = if (component_len > 0) component_ptr[0..component_len] else null,
        .hydrogens = int(.hydrogens) != 0,
        .superpose = int(.superpose) != 0,
        .bends = bends.items,
        .turns = turns.items,
        .moves = moves.items,
        .upright = int(.upright) != 0,
        .waters = int(.waters) != 0,
        .waters_within = if (int(.waters) != 0 and within > 0) @min(within, 100) else null,
        .waters_buried = int(.waters) != 0 and int(.waters_buried) != 0,
        .waters_where = if (int(.waters) != 0) waters_where else "",
        .along = if (int(.along) >= 2) @min(int(.along), 360) else null,
        .upright_axis = if (int(.upright_axis) >= 2) @min(int(.upright_axis), 360) else null,
        .ss = std.enums.fromInt(zdepict.SsSource, int(.ss)) orelse .auto,
        .component_coords = if (int(.component_coords) == 1) .model else .ideal,
    };
    // As the command line settles --upright-end: the end of the upright
    // axis where that is given without --upright, else --upright's end.
    if (int(.upright_end) != 0) {
        reading.stand.thick_up = int(.upright_end) == 2;
        if (reading.upright_axis != null and !reading.upright) reading.axis_end = reading.stand.thick_up else reading.upright = true;
    }
    // One axis cannot both point at the reader and stand up the picture:
    // the page then stands none up and says so.
    var upright_missing = false;
    if (reading.upright_axis != null and reading.upright_axis == reading.along) {
        reading.upright_axis = null;
        reading.axis_end = null;
        upright_missing = true;
    }
    // A structure with no axis of the order asked for is still shown, in
    // the usual view; `zs_message` says that there was none.
    var axis_missing = false;
    // Nor is one that is no helix kept back for that: it stays straight.
    var no_helix = false;
    loaded = loadBent(text, &reading, &no_helix) catch |err| retry: {
        if (err != error.NoSymmetryAxis) {
            message = @errorName(err);
            return 0;
        }
        // The upright axis first, then the one looked down.
        if (reading.upright_axis != null) {
            upright_missing = true;
            reading.upright_axis = null;
            reading.axis_end = null;
            if (loadAll(text, reading)) |found| break :retry found else |again| {
                if (again != error.NoSymmetryAxis) {
                    message = @errorName(again);
                    return 0;
                }
            }
        }
        axis_missing = true;
        reading.along = null;
        break :retry loadAll(text, reading) catch |again| {
            message = @errorName(again);
            return 0;
        };
    };
    // The text of an entry of millions of atoms is a gigabyte the drawing
    // has no use for. Without it there are no further models to play and
    // no trajectory to lay over the atoms, which at that size is no loss.
    if (source.len > 256 << 20) {
        gpa.free(source);
        source = &.{};
    }
    message = if (axis_missing and upright_missing) "NoSymmetryAxis,NoUprightAxis" else if (axis_missing) "NoSymmetryAxis" else if (upright_missing) "NoUprightAxis" else "";
    // A component drawn from the other coordinates than those asked for.
    const summary = loaded.?.summary();
    if (no_helix) message = "NoHelix";
    if (summary.coords_fallback and message.len == 0) message = if (summary.coords == .model) "CoordsFallback:model" else "CoordsFallback:ideal";
    return 1;
}

export fn zs_message() [*]const u8 {
    return message.ptr;
}

export fn zs_message_len() usize {
    return message.len;
}

/// Draws the loaded structure. Returns `width * height * 4` bytes of
/// straight-alpha RGBA that stay valid until the next call, or null.
export fn zs_render(width: u32, height: u32) ?[*]const u8 {
    const subject = &(loaded orelse return null);
    gpa.free(image);
    image = &.{};
    const asked = options(width, height);
    const made = if (int(.annotated) != 0) zdepict.rasterizeAnnotated(gpa, subject, asked, null) else zdepict.rasterize(gpa, subject, asked);
    var drawn = made catch {
        message = "OutOfMemory";
        return null;
    };
    if (drawn.width != width or drawn.height != height) {
        drawn.deinit(gpa);
        return null;
    }
    image = drawn.rgba;
    return image.ptr;
}

/// Lays out the labels, the legend and the scale bar over a `width` by
/// `height` picture made with the options now in the slots, as the
/// command line places them, and writes JSON at `zs_report`: `svg`, them as
/// SVG elements; `marks`, where each label (by `index` among those given,
/// and the `anchor` it names), the legend and the scale bar went, as
/// boxes `[left, top, right, bottom]`; `letters`, the size of the letters
/// a label's offset is counted in; `no_legend`, true where the colouring
/// has no key. Returns its length.
export fn zs_overlay(width: u32, height: u32) usize {
    report.clearRetainingCapacity();
    writeOverlay(width, height) catch {
        report.clearRetainingCapacity();
        return 0;
    };
    return report.written().len;
}

fn writeOverlay(width: u32, height: u32) !void {
    const subject = &(loaded orelse return error.NothingLoaded);
    var laid: zdepict.overlay.Overlay = .init(gpa);
    defer laid.deinit();
    const notes = try zdepict.annotationsOf(gpa, subject, options(width, height), &laid);
    var svg_text: std.Io.Writer.Allocating = .init(gpa);
    defer svg_text.deinit();
    try laid.writeSvg(&svg_text.writer);
    try std.json.Stringify.value(.{
        .svg = svg_text.written(),
        .marks = laid.marks.items,
        .letters = laid.letters,
        .no_legend = notes.no_legend,
    }, .{}, &report.writer);
}

var svg_out: ?std.Io.Writer.Allocating = null;

/// Writes the loaded structure as an SVG of `width` by `height`, as the
/// options in the slots draw it and from where they look. An SVG is always
/// fitted to the whole structure: zoom and pan do not apply. Returns its
/// length, or 0; its bytes are at `zs_svg_bytes` until the next call. With
/// `apart` each chain is a group.
export fn zs_svg(width: u32, height: u32, apart: bool) usize {
    const subject = &(loaded orelse return 0);
    if (svg_out) |*old| old.deinit();
    svg_out = .init(gpa);
    var chosen = options(width, height);
    chosen.format = .svg;
    if (apart) chosen.svg = .chains;
    chosen.steady = false;
    chosen.zoom = 1;
    chosen.pan = .{ 0, 0 };
    chosen.center = null;
    chosen.center_on = "";
    _ = zdepict.write(gpa, subject, &svg_out.?.writer, chosen) catch {
        message = "OutOfMemory";
        return 0;
    };
    return svg_out.?.written().len;
}

export fn zs_svg_bytes() [*]const u8 {
    return if (svg_out) |*out| out.written().ptr else &info_buffer;
}

var geometry: ?zdepict.Solid = null;
var geometry_info: [11]u32 = @splat(0);
/// The turn the geometry was made with.
var geometry_turn: zdepict.vec.Mat3 = zdepict.vec.identity;

/// Makes the solid geometry of what is loaded, as the options now in the
/// slots draw it and in the space of their view, for the page to draw with
/// the graphics processor (layout in `mesh.zig`). Returns eleven 32-bit
/// values, or null: where the triangle vertices are and how many, where
/// the spheres are and how many, the look and the style (as `zs_names`
/// numbers them), the radius (f32) a picture is fitted to, then 1 when
/// the picture is centred on a selection (`--center-on`) and where its
/// centre lies in the mesh's space (three f32), else 0. They stay
/// valid until `zs_mesh_free` or the next call.
export fn zs_mesh() ?[*]const u32 {
    const subject = &(loaded orelse return null);
    zs_mesh_free();
    const asked = options(16, 16);
    geometry_turn = asked.turn;
    geometry = zdepict.solidOf(gpa, subject, asked) catch {
        message = "OutOfMemory";
        return null;
    };
    const made = &geometry.?;
    geometry_info = .{
        @intCast(@intFromPtr(made.mesh.vertices.items.ptr)),
        @intCast(made.mesh.vertexCount()),
        @intCast(@intFromPtr(made.mesh.spheres.items.ptr)),
        @intCast(made.mesh.sphereCount()),
        @backingInt(made.look),
        @backingInt(made.style),
        @bitCast(made.radius),
        @intFromBool(asked.center != null),
        0,
        0,
        0,
    };
    // Where the centre the picture is put at lies in the mesh's space.
    if (asked.center) |at| {
        const p = zdepict.pictured(subject, asked, at);
        for (0..3) |k| geometry_info[8 + k] = @bitCast(p[k]);
    }
    return &geometry_info;
}

export fn zs_mesh_free() void {
    if (geometry) |*old| old.deinit();
    geometry = null;
}

/// Picks out what is drawn at pixel (`x`, `y`) of a `width` by `height`
/// picture made with the options now in the slots. Unless `hover` is set
/// it is highlighted in the pictures that follow, and a miss clears the
/// highlight. `fresh` says that the geometry of the last `zs_mesh` still
/// stands for these options, apart from their turn; otherwise it is made
/// anew, and kept. Returns the length of a JSON description at
/// `zs_pick_text`, or 0 where there is nothing.
export fn zs_pick(x: f32, y: f32, width: u32, height: u32, fresh: u32, hover: u32) usize {
    if (hover == 0) mark = null;
    pick_len = 0;
    const subject = &(loaded orelse return 0);
    if (fresh == 0 or geometry == null) {
        // The highlight is colour alone: the geometry is the same without.
        if (zs_mesh() == null) return 0;
    }
    const found = zdepict.pickOn(subject, options(width, height), &geometry.?.mesh, geometry_turn, x, y) orelse return 0;
    if (hover == 0) mark = found.atom;
    var pick_name: [48]u8 = undefined;
    var pick_chain: [48]u8 = undefined;
    var pick_code: [48]u8 = undefined;
    const text = std.fmt.bufPrint(&pick_buffer, "{{\"component\":\"{s}\",\"number\":{d},\"insertion\":\"{s}\",\"chain\":\"{s}\",\"model\":{d},\"hetero\":{},\"at\":[{d:.1},{d:.1}],\"reach\":{d:.1}}}", .{
        jsonText(&pick_name, found.component), found.number, jsonText(&pick_code, std.mem.trim(u8, &.{found.insertion}, " ")), jsonText(&pick_chain, found.chain), modelOf(&subject.subject.entry, subject.subject.entry.atoms[found.atom].chain), found.hetero, found.at[0], found.at[1], found.reach,
    }) catch return 0;
    pick_len = text.len;
    return pick_len;
}

export fn zs_pick_text() [*]const u8 {
    return &pick_buffer;
}

var gif_out: ?std.Io.Writer.Allocating = null;
var gif_encoder: zdepict.gif.Encoder = undefined;
var gif_size: [2]u32 = .{ 0, 0 };
var gif_flat: zdepict.style.Rgb = .{ 255, 255, 255 };

/// Starts an animated GIF of `width` by `height` pixels. `flat` (0xRRGGBB)
/// goes behind pictures that have no background of their own. Returns 1
/// on success.
export fn zs_gif_begin(width: u32, height: u32, frames_per_second: f32, flat: u32) u32 {
    if (gif_out) |*old| old.deinit();
    gif_out = .init(gpa);
    gif_size = .{ width, height };
    gif_flat = .{ @truncate(flat >> 16), @truncate(flat >> 8), @truncate(flat) };
    gif_encoder = zdepict.gif.Encoder.begin(&gif_out.?.writer, width, height, frames_per_second) catch {
        message = "OutOfMemory";
        return 0;
    };
    return 1;
}

fn gifFrame() !void {
    const subject = &(loaded orelse return error.NothingLoaded);
    var drawn = try zdepict.rasterize(gpa, subject, options(gif_size[0], gif_size[1]));
    defer drawn.deinit(gpa);
    if (drawn.width != gif_size[0] or drawn.height != gif_size[1]) return error.BadSize;
    zdepict.flatten(drawn.rgba, gif_flat);
    var reduced = try zdepict.quantize.reduce(gpa, drawn.rgba, 256);
    defer reduced.deinit(gpa);
    try gif_encoder.frame(reduced.indices, reduced.palette);
}

/// Adds what is loaded, drawn with the options now in the slots, as the
/// next frame. Returns 1 on success.
export fn zs_gif_add() u32 {
    if (gif_out == null) return 0;
    gifFrame() catch |err| {
        message = @errorName(err);
        return 0;
    };
    return 1;
}

/// Finishes the GIF. Returns its length; its bytes are at `zs_gif_bytes`
/// until the next `zs_gif_begin`.
export fn zs_gif_end() usize {
    const out = &(gif_out orelse return 0);
    gif_encoder.end() catch return 0;
    return out.written().len;
}

export fn zs_gif_bytes() [*]const u8 {
    return if (gif_out) |*out| out.written().ptr else &info_buffer;
}

const names = blk: {
    @setEvalBranchQuota(200000);
    var text: []const u8 = "{";
    const lists = .{
        .{ "style", zdepict.style.Style },
        .{ "look", zdepict.style.Look },
        .{ "color", zdepict.style.ColorBy },
        .{ "palette", zdepict.style.Palette },
        .{ "ligands", zdepict.style.Ligands },
        .{ "links", zdepict.bonds.Links },
        .{ "helix", zdepict.style.Helix },
        .{ "nucleic", zdepict.style.Nucleic },
        .{ "chain_ids", zdepict.structure.ChainIds },
        .{ "slot", Slot },
    };
    for (lists, 0..) |list, i| {
        text = text ++ (if (i > 0) "," else "") ++ "\"" ++ list[0] ++ "\":[";
        for (std.enums.values(list[1]), 0..) |value, j| {
            text = text ++ (if (j > 0) "," else "") ++ "\"" ++ @tagName(value) ++ "\"";
        }
        text = text ++ "]";
    }
    // Colours for the page to show beside the colourings and the palettes.
    text = text ++ ",\"swatches\":{\"color\":[";
    for (std.enums.values(zdepict.style.ColorBy), 0..) |by, i| {
        text = text ++ (if (i > 0) "," else "") ++ hexList(zdepict.style.sampleColors(by));
    }
    text = text ++ "],\"palette\":[";
    for (std.enums.values(zdepict.style.Palette), 0..) |palette, i| {
        var colors: [8]zdepict.style.Rgb = undefined;
        for (&colors, 0..) |*color, at| color.* = zdepict.style.paletteColor(palette, at);
        const fixed = colors;
        text = text ++ (if (i > 0) "," else "") ++ hexList(&fixed);
    }
    break :blk text ++ "]}}";
};

/// `["#4c8ec9", ...]`.
fn hexList(comptime colors: []const zdepict.style.Rgb) []const u8 {
    var text: []const u8 = "[";
    for (colors, 0..) |color, i| {
        text = text ++ (if (i > 0) "," else "") ++ std.fmt.comptimePrint("\"#{x:0>6}\"", .{zdepict.style.pack(color)});
    }
    return text ++ "]";
}

/// JSON: for each option, its values in slot-number order, and under
/// `swatches` some colours of each colouring and palette, in that order.
export fn zs_names() [*]const u8 {
    return names.ptr;
}

export fn zs_names_len() usize {
    return names.len;
}

/// `text` as the inside of a JSON string, cut short where `buffer` ends: a
/// title line of a file can hold quotes and be of any length.
fn jsonText(buffer: []u8, text: []const u8) []const u8 {
    var n: usize = 0;
    for (text) |c| {
        if (n + 6 > buffer.len) break;
        if (c == '"' or c == '\\') {
            buffer[n] = '\\';
            buffer[n + 1] = c;
            n += 2;
        } else if (c < 0x20 or c == 0x7f) {
            n += (std.fmt.bufPrint(buffer[n..], "\\u{x:0>4}", .{c}) catch break).len;
        } else {
            buffer[n] = c;
            n += 1;
        }
    }
    return buffer[0..n];
}

/// JSON describing what is loaded; its length is `zs_info_len`.
var info_len: usize = 0;

export fn zs_info() [*]const u8 {
    info_len = 0;
    const subject = &(loaded orelse return &info_buffer);
    const summary = subject.summary();
    var name: [320]u8 = undefined;
    const text = std.fmt.bufPrint(&info_buffer, "{{\"chains\":{d},\"residues\":{d},\"atoms\":{d},\"hetero\":{d},\"nucleic\":{},\"component\":\"{s}\"}}", .{
        summary.chains, summary.residues, summary.atoms, summary.hetero_atoms, hasNucleic(subject), jsonText(&name, summary.component orelse ""),
    }) catch return &info_buffer;
    info_len = text.len;
    return &info_buffer;
}

/// Whether anything in the file has bases to draw.
fn hasNucleic(subject: *const zdepict.Loaded) bool {
    const entry = switch (subject.subject) {
        .entry => |*entry| entry,
        .compound => return false,
    };
    for (entry.chains) |chain| {
        for (chain.residues) |residue| if (residue.kind == .nucleic) return true;
    }
    return false;
}

export fn zs_info_len() usize {
    return info_len;
}

/// JSON: of several structures drawn together, one entry for each in
/// order, with its `id`, the number of its `chains` and, where it was to be
/// laid over the first, `fit`: the chains superposed, how many `pairs` of
/// residues were aligned and how many `kept`, and the `rmsd` of these and
/// of `all`; `null` where nothing in it is like the first. Empty for one
/// structure. Returns the length; it is at `zs_report`.
export fn zs_models_json() usize {
    report.clearRetainingCapacity();
    writeModels() catch {
        report.clearRetainingCapacity();
        report.writer.writeAll("[]") catch {};
    };
    return report.written().len;
}

fn writeModels() !void {
    const w = &report.writer;
    const subject = &(loaded orelse return w.writeAll("[]"));
    const entry = switch (subject.subject) {
        .entry => |*entry| entry,
        .compound => return w.writeAll("[]"),
    };
    const ids = enumOf(zdepict.structure.ChainIds, .chain_ids);
    var json: std.json.Stringify = .{ .writer = w };
    try json.beginArray();
    for (entry.models, 1..) |one, number| {
        var chains: usize = 0;
        var first: usize = entry.chains.len;
        for (entry.chains, 0..) |chain, i| {
            if (entry.copyOf(chain.ordinal) != number) continue;
            first = @min(first, i);
            chains += 1;
        }
        try json.beginObject();
        try json.objectField("id");
        try json.write(one.id);
        try json.objectField("chains");
        try json.write(chains);
        if (number > 1 and subject.fits.len >= number - 1) {
            try json.objectField("fit");
            if (subject.fits[number - 2]) |fit| try json.write(.{
                .chain = entry.chains[first + fit.moving].id(ids),
                .on = entry.chains[fit.fixed].id(ids),
                .pairs = fit.aligned,
                .kept = fit.kept,
                .rmsd = fit.rmsd,
                .all = fit.rmsd_all,
                .identity = fit.identity,
            }) else try json.write(null);
        }
        try json.endObject();
    }
    try json.endArray();
}

/// What `zs_molecule` made or, where it made nothing, why; kept until the
/// next call.
var molecule_text: std.Io.Writer.Allocating = .init(gpa);

/// Makes a file of a molecule written as `smiles:CCO`, as the program
/// does with such an input. 1 where it did; the molfile, or the reason
/// there is none, is at `zs_molecule_text`.
export fn zs_molecule(ptr: [*]const u8, len: usize) u32 {
    molecule_text.clearRetainingCapacity();
    const one = molecule.written(ptr[0..len]) orelse return 0;
    var trouble: molecule.Trouble = .{};
    const made = molecule.molfile(gpa, one, &trouble) catch |err| {
        trouble.write(&molecule_text.writer, err) catch {};
        return 0;
    };
    defer gpa.free(made);
    molecule_text.writer.writeAll(made) catch return 0;
    return 1;
}

export fn zs_molecule_text() [*]const u8 {
    return molecule_text.written().ptr;
}

export fn zs_molecule_text_len() usize {
    return molecule_text.written().len;
}

/// What `zs_args` wrote, kept until the next call.
var link_arena: ?std.heap.ArenaAllocator = null;
var link_json: []const u8 = "";

/// Reads the options of a link to the page, written as on the command
/// line, with the command line's own parser (`cli.parseLink`), and writes
/// JSON: `ok`, the `message` of a usage error, the settings the page takes
/// (`initial`, as `INITIAL` is), and the `files` and `ignored` options
/// left out. Returns its length; `zs_args_json` is where it is.
export fn zs_args(ptr: [*]const u8, len: usize) usize {
    if (link_arena) |*arena| arena.deinit();
    link_arena = .init(gpa);
    link_json = argsJson(link_arena.?.allocator(), ptr[0..len]) catch "{\"ok\":false,\"message\":\"out of memory\"}";
    return link_json.len;
}

export fn zs_args_json() [*]const u8 {
    return link_json.ptr;
}

fn argsJson(arena: std.mem.Allocator, text: []const u8) ![]const u8 {
    const args = try arena.create(cli.Args);
    args.reset();
    const link = try cli.parseLink(args, arena, text);
    const refusal: []const u8 = switch (link.parsed) {
        .go => "",
        .usage => |why| why,
        .help, .version => "a link takes no -h or -V",
    };
    var out: std.Io.Writer.Allocating = .init(arena);
    try std.json.Stringify.value(.{
        .ok = refusal.len == 0,
        .message = refusal,
        .initial = link.initial,
        .files = link.files,
        .ignored = link.ignored,
    }, .{}, &out.writer);
    return out.written();
}
