//! zdepict: still images of biomolecular structures.
//!
//! `load` reads an entry (`structure`, `pdb`) or a chemical component
//! (`compound`) and `orient.principalView` picks the view. From there the two painters part:
//! the vector one builds flat primitives (`scene`) and writes SVG (`svg`);
//! the raster one draws solid bodies (`solid`) into a depth buffer
//! (`raster`), lights and inks it (`paint`) and writes PNG (`png`).
//! `render` runs either path.

const std = @import("std");

pub const bcif = @import("bcif.zig");
pub const bonds = @import("bonds.zig");
pub const fit = @import("fit.zig");
pub const dna = @import("dna.zig");
pub const bend = @import("bend.zig");
pub const Relief = @import("relief.zig").Relief;
pub const gif = @import("gif.zig");
pub const cif = @import("cif.zig");
pub const dictionary = @import("dictionary.zig");
pub const compound = @import("compound.zig");
pub const input = @import("input.zig");
pub const mesh = @import("mesh.zig");
pub const orient = @import("orient.zig");
pub const filament = @import("filament.zig");
pub const pixel_look = @import("pixel_look.zig");
pub const paint = @import("paint.zig");
pub const light = @import("light.zig");
pub const lamp = @import("lamp.zig");
pub const coat = @import("coat.zig");
pub const snow = @import("snow.zig");
pub const velvet = @import("velvet.zig");
pub const biscuit = @import("biscuit.zig");
pub const knit = @import("knit.zig");
pub const gro = @import("gro.zig");
pub const pdb = @import("pdb.zig");
pub const png = @import("png.zig");
pub const quantize = @import("quantize.zig");
pub const raster = @import("raster.zig");
pub const ribbon = @import("ribbon.zig");
pub const scene = @import("scene.zig");
pub const secondary = @import("secondary.zig");
pub const solid = @import("solid.zig");
pub const select = @import("select.zig");
pub const small = @import("small.zig");
pub const models = @import("models.zig");
pub const alignment = @import("align.zig");
pub const structure = @import("structure.zig");
pub const style = @import("style.zig");
pub const surface = @import("surface.zig");
pub const trace = @import("trace.zig");
pub const outlines = @import("outline.zig");
pub const shaded = @import("shaded.zig");
pub const svg = @import("svg.zig");
pub const shapes = @import("shapes.zig");
pub const meshfile = @import("meshfile.zig");
pub const vec = @import("vec.zig");
pub const periodic = @import("periodic.zig");
pub const perceive = @import("perceive.zig");
pub const annotate = @import("annotate.zig");
pub const overlay = @import("overlay.zig");
pub const lettering = @import("text.zig");
pub const layout = @import("layout.zig");
pub const ascii = @import("ascii.zig");
pub const braille = @import("braille.zig");

/// What a picture is written as. `text` is the characters of the `ascii`
/// look, whatever look is asked for.
pub const Format = enum { svg, png, text };

/// How an SVG is drawn (`--svg`).
pub const SvgKind = enum {
    /// As a PNG is, its light, shadows and lines as shapes (`shaded.zig`).
    /// The looks `silhouette`, `cutout` and `ascii` have a drawing of their
    /// own, whichever is asked for.
    shaded,
    /// As `shaded`, taken apart: the shapes of each chain are a group with
    /// its name, and so are those of each kind of ligand of a chain.
    chains,
    /// Flat shapes, painted far to near (`svg.zig`): a smaller file, whose
    /// ribbons and tubes are paths of their own, without a PNG's light.
    plain,
};

/// Where the secondary structure drawn comes from (`--ss`).
pub const SsSource = enum {
    /// The file's records (`struct_conf`, `struct_sheet_range`, `HELIX`,
    /// `SHEET`), and geometry for the protein chains they leave out. An
    /// entry that records helices and no strand at all is assigned from
    /// geometry where that finds strands.
    auto,
    /// The file's records alone: a chain they leave out is coil.
    file,
    /// Geometry alone, for every protein chain, whatever the file records.
    compute,
};

pub const Options = struct {
    format: Format = .png,
    svg: SvgKind = .shaded,
    draw: style.Options = .{},
    /// Where helices and strands come from (`--ss`).
    ss: SsSource = .auto,
    /// Whether a picture made keeps how near and which way what it shows is
    /// (`Image.relief`).
    keep_relief: bool = false,
    /// Of several structures (`loadSeveral`): lay each over the first
    /// (`alignment.onto`). Else they are drawn where their files have them.
    superpose: bool = false,
    /// Laid along curves: the input, or one of several structures
    /// (`bend.apply`), before anything else is done with it. Of two for one
    /// structure the last counts.
    bends: []const bend.Bend = &.{},
    /// Of several structures: each turned about its own middle, by degrees
    /// about the axes of the coordinates (x, then y, then z), in the order
    /// given, and then moved, by Angstroms along them; after `superpose`.
    turns: []const models.Step = &.{},
    moves: []const models.Step = &.{},
    /// Biological assembly to draw, or `null` for the deposited coordinates:
    /// an id, or of several structures those of `models.Assemblies`.
    assembly: ?[]const u8 = null,
    /// The alternate location drawn of a residue that has several, where
    /// it has this one; `null` draws the first of each
    /// (`structure.Options.altloc`).
    altloc: ?[]const u8 = null,
    /// The alternate location drawn of the residues a selection names, in
    /// place of `altloc`; a later one is over an earlier one.
    altloc_where: []const AltlocWhere = &.{},
    /// Look down an axis about which a turn of this part of a circle is a
    /// symmetry (5 for a five-fold axis), instead of taking the automatic
    /// view: one of the assembly's operators (`orient.symmetryAxis`), else
    /// one that relates chains of one entity (`orient.chainAxis`).
    along: ?u32 = null,
    /// Stand the axis of this order up the picture (`orient.standAxis`),
    /// found as for `along`; after `along` and `upright`, before `turn`.
    upright_axis: ?u32 = null,
    /// Turn the view about the axis toward the reader so that the longer
    /// side of the smallest box around the structure in the picture runs
    /// up it, thinner end up (`orient.upright`); after `along`, before
    /// `turn`.
    upright: bool = false,
    /// With `upright`: the thicker end up, or the extent laid across the
    /// picture (`orient.Stand`).
    stand: orient.Stand = .{},
    /// With `upright_axis`: put the end of the axis where the structure
    /// trails off up (false) or its bulk (true), in place of the end
    /// nearer the picture's top before it is stood up (null).
    axis_end: ?bool = null,
    /// Keep the water of the entry and draw it with the ligands, each
    /// oxygen a small ball.
    waters: bool = false,
    /// Keep only the waters this many Angstroms or nearer to a polymer
    /// atom (`structure.Structure.keepWatersNear`); implies `waters`.
    waters_within: ?f32 = null,
    /// Of the waters, keep only those a selection selects, such as
    /// `within 5 of :HEM`; "" for every one. Implies `waters`.
    waters_where: []const u8 = "",
    /// Of the waters, keep only the buried ones, with no surface a solvent
    /// probe can touch (`structure.Structure.keepWatersBuried`). Implies
    /// `waters`; with the two above, a water is kept when all keep it.
    waters_buried: bool = false,
    /// Which chemical component of a dictionary file to draw, or `null` for
    /// the first.
    component: ?[]const u8 = null,
    /// The coordinates of a chemical component drawn where it has them all
    /// (`--component-coords`); the other set where it has not.
    component_coords: compound.Coords = .ideal,
    /// Keep the hydrogen atoms of a chemical component.
    hydrogens: bool = false,
    /// Applied after the automatic view: rows are where the picture's x, y
    /// and z axes go.
    turn: vec.Mat3 = vec.identity,
    /// A view given outright in place of the automatic one, such as that of
    /// another program's window (`Camera`); `turn` still applies after it.
    camera: ?Camera = null,
    /// Flips the finished view left for right: a mirror image, of the
    /// opposite handedness. Applied after `turn`.
    mirror: bool = false,
    /// Enlarges the picture about its centre; what does not fit is cut off.
    zoom: f32 = 1,
    /// Moves the picture right and down, after the zoom, by these fractions
    /// of its width and height.
    pan: [2]f32 = .{ 0, 0 },
    /// A selection (see `select.zig`) whose atoms' centre is put at the
    /// picture's centre, before `pan`, at any zoom; "" for none. Of an
    /// entry only.
    center_on: []const u8 = "",
    /// Whether each line of `where` ends with the B-factor and the depth
    /// of what it places (`--where-depth`).
    where_depth: bool = false,
    /// That centre, in the structure's coordinates, once found
    /// (`centered`).
    center: ?vec.Vec3 = null,
    /// Fit the picture to the sphere around the structure instead of to its
    /// outline, so that the scale does not change as the view turns, nor as
    /// the outline, the shadow or the look changes.
    steady: bool = false,
    /// Fit the picture to this part of the view plane instead (see
    /// `extent`), so that a sequence of pictures shares one scale.
    box: ?solid.Box = null,
    width: u32 = 800,
    height: u32 = 600,
    /// Pixels per Angstrom, instead of the scale that fits the picture to
    /// its width and height; what does not fit is cut off.
    scale: ?f32 = null,
    /// Fit the picture to everything in the entry, whatever is hidden, so
    /// that pictures of parts of it lie over one another.
    keep_frame: bool = false,
    /// Fit the picture closely to the atoms drawn as balls, sticks or
    /// spheres. Set by `sized`, whose picture ends there.
    snug: bool = false,
    /// Draw the chains whose style is `surface` this opaque, 0 to 1, over
    /// the rest of the picture; `null` draws them as they are.
    see_through: ?f32 = null,
    /// With `see_through`: the style the chains of the surface are also
    /// drawn in, under it.
    within: ?style.Style = null,
    /// With `see_through`: draw the ligands over the glass, untinted.
    ligands_over: bool = false,
    /// With `see_through`: a selection (see `select.zig`) whose residues
    /// are drawn over the glass as well.
    over: []const u8 = "",
    /// The style they are drawn in there; not a surface.
    over_style: style.Style = .sticks,
    /// One colour for what `over` draws, but where it is painted.
    over_color: ?style.Rgb = null,
    /// Multiplies the radius of what `over` draws, in place of the
    /// ligands' `ligand_scale`.
    over_scale: f32 = 1,
    /// With `see_through`: one colour for the glass, whatever the chains'.
    glass: ?style.Rgb = null,
    /// With `see_through`: how far the glass is shaded, 0 to 1: 1 as a
    /// solid surface is, by light, contact shadows and the depth cue; 0
    /// not at all, in its colour alone and its outline.
    glass_shade: f32 = 1,
    /// With `see_through`: how far the glass is clearer face-on and more
    /// opaque where it turns away from the viewer, 0 to 1, as glass and
    /// water are. 0 is `see_through` everywhere; 1 leaves the middle of a
    /// face nearly clear and the colour to the silhouette and the creases.
    glass_rim: f32 = 0,
    /// With `see_through`: the colour of the glass's outline, in place of
    /// the look's own ink.
    glass_ink: ?style.Rgb = null,
    /// With `glass_rim`: the colour the glass turns to where it turns away
    /// from the viewer, as far as the rim makes it opaque there; `null`
    /// keeps the glass's own colour.
    glass_rim_color: ?style.Rgb = null,
    /// With `see_through`: ids (see `style.Options.chain_ids`) of the
    /// chains whose surface stays opaque, under the glass of the others.
    solid: []const []const u8 = &.{},
    /// Leave the drop shadow's room but draw none.
    shadowless: bool = false,
    /// Leave the room of this look around the picture, not of its own.
    room_of: ?style.Look = null,
    /// What the fog of this layer fades into, where the picture under it has
    /// a background and the layer itself none.
    far: ?style.Rgb = null,
    /// Make the picture only as large as what is drawn and its margin:
    /// the width and height are then the most it may be (see `sized`).
    trim: bool = false,
    /// Take the outline's width as that of a picture 800 pixels wide and
    /// widen it with the picture, and the dot screen of `comic` and the
    /// lines of `hatch` with it.
    scale_lines: bool = false,
    /// See `paint.Options.dot_cell`.
    dot_cell: ?f32 = null,
    /// See `paint.Options.dot_scale`.
    dots: f32 = 1,
    /// See `paint.Options.dot_color`.
    dots_color: ?style.Rgb = null,
    /// See `paint.Options.dot_angle`.
    dots_angle: f32 = 45,
    /// See `paint.Options.dots_pure`.
    dots_pure: bool = false,
    /// See `paint.Options.hatch_gap`.
    hatch_gap: ?f32 = null,
    /// See `paint.Options.hatch_scale`.
    hatch_lines: f32 = 1,
    /// See `paint.Options.levels`.
    levels: ?u32 = null,
    /// See `paint.Options.hatch_color`.
    hatch_color: ?style.Rgb = null,
    /// See `paint.Options.hatch_paper`.
    hatch_paper: ?style.Rgb = null,
    /// See `paint.Options.hatch_invert`.
    hatch_invert: bool = false,
    /// See `paint.Options.hatch_angle`.
    hatch_angle: f32 = 45,
    /// Empty margin on every side, in pixels; `null` for the usual one
    /// (`marginOf`).
    margin: ?f32 = null,
    /// With `trim`: the margin instead, there and in fitting the picture.
    trim_margin: ?f32 = null,
    /// `null` leaves the background transparent, or gives the look's own
    /// background for the looks that have one.
    background: ?style.Rgb = null,
    /// No background at all, in a look that has paper of its own too.
    transparent: bool = false,
    // The rest applies to PNG and to a shaded SVG. Of the other SVGs the
    // silhouette look has `outline`, the cutout look `outline` and
    // `detail`, and the border of a plain sticker `shadow`.
    /// Outline width in pixels; 0 draws no ink, `null` is the look's own
    /// (`paint.outlineOf`).
    outline: ?f32 = null,
    /// See `paint.Options` for these five.
    ink: ?style.Rgb = null,
    ink_tint: f32 = 0.45,
    detail: f32 = 1,
    contrast: f32 = 1,
    gloss: f32 = 1,
    /// Reach of the glow of `neon`, as a multiple of its own.
    glow: f32 = 1,
    /// Atoms that shine and light what is around them, in pictures of
    /// pixels and the looks that `paint.takesColor`.
    lamps: []const lamp.Given = &.{},
    /// See `paint.Options.snow`.
    snow: ?style.Rgb = null,
    /// A white frost along the edges of the `velvet` look.
    rime: bool = false,
    /// See `paint.Options.metal`.
    metal: coat.Metal = .gold,
    /// How far the light of `lamps` reaches, in Angstroms.
    lamp_reach: f32 = lamp.default_reach,
    /// See `paint.Options.fill`.
    fill: f32 = 1,
    /// Strength of the colours (see `paint.Options.saturation`).
    saturation: f32 = 1,
    /// The drop shadow on the background.
    shadow: bool = true,
    /// Strength of the contact shadows, 0 to 1: the darkening of what lies
    /// behind its surroundings.
    occlusion: f32 = 1,
    fog: f32 = 0.30,
    supersample: u32 = 3,
    /// Palette size of the PNG, 2 to 256, or 0 for full colour.
    colors: u32 = 256,
    /// Labels, a legend and a scale bar drawn over the picture.
    annotations: annotate.Asked = .{},
    /// Columns of characters of the `ascii` look; `null` is one for every
    /// `ascii_cell` pixels of the width. The rows follow from the
    /// height, a cell being twice as high as it is wide.
    columns: ?u32 = null,
    /// The width of a character of the `ascii` look, in pixels, where
    /// `columns` is not given.
    ascii_cell: f32 = ascii.default_cell,
    /// Of the `pixel` look: its large pixels across the picture, `null` for
    /// the look's own; how many times as wide as high each is; and the
    /// colours they are held to, in place of 28 of the picture's own.
    pixel_columns: ?u32 = null,
    pixel_aspect: f32 = 1,
    pixel_colors: []const style.Rgb = &.{},
    /// How the `text` format writes colour.
    text_color: ascii.TextColor = .none,
    /// Pixels to the inch, for the picture to be printed at its size: a
    /// PNG records it (`pHYs`) and an SVG is as wide and high in
    /// millimetres. `null` records none.
    dpi: ?f32 = null,
};

pub const Summary = struct {
    chains: usize = 0,
    residues: usize = 0,
    atoms: usize,
    hetero_atoms: usize = 0,
    style: style.Style = .auto,
    look: style.Look = .auto,
    assigned_ss: bool = false,
    /// The secondary structure was assigned because the entry records
    /// helices but no strand, and strands were found.
    strands_missing: bool = false,
    /// The entry records helices or strands.
    recorded_ss: bool = true,
    /// Of a PNG: pixels per Angstrom, and the picture's size.
    scale: f32 = 0,
    /// Of a PNG: the view it has, as `Options.camera` takes it. Its centre
    /// is at the depth of the view's own.
    camera: ?Camera = null,
    /// The PNG is a mirror image (`Options.mirror`).
    mirror: bool = false,
    width: u32 = 0,
    height: u32 = 0,
    /// Id of the chemical component, when that is what was drawn.
    component: ?[]const u8 = null,
    /// Of a chemical component read from its definition: the set of
    /// coordinates drawn, and the one asked for (`Options.component_coords`).
    coords: ?compound.Coords = null,
    /// That set is not the one asked for, which the definition lacks.
    coords_fallback: bool = false,
    /// Of a trimmed PNG that was cut down to the width and height given:
    /// the size that would have held all that is drawn.
    cut: ?[2]u32 = null,
    /// Of a PNG: the width and height, in Angstroms, of the box around
    /// what is drawn, as it is fitted to (`drawnExtent`), without the
    /// outline, the shadow and the margin.
    drawn: [2]f32 = .{ 0, 0 },
    /// Of a PNG: where that box lies in the picture, its left and top
    /// edges in pixels from the picture's left and top.
    drawn_at: [2]f32 = .{ 0, 0 },
    /// Of a PNG: the pixels the shapes cover (`Image.body`).
    body: ?[4]u32 = null,
    /// Of a PNG or a shaded SVG with a surface: the spacing in Angstroms of
    /// the grid it was sampled on (`Image.surface_spacing`), and in pixels
    /// of the picture.
    surface_spacing: f32 = 0,
    surface_cell: f32 = 0,
    /// Of a PNG or an SVG: not one shape is in the picture.
    empty: bool = false,
    /// Of a PNG: the longest distance between the centres of two atoms
    /// drawn, in Angstroms, in three dimensions.
    longest: f32 = 0,
    /// Of a PNG: where the centres of those two atoms lie in the picture,
    /// in pixels from its top left corner, as `where` gives them.
    longest_ends: [2][2]f32 = .{ .{ 0, 0 }, .{ 0, 0 } },
    /// Those two atoms named as `--where` names an atom, its fields apart
    /// by spaces: chain, residue name, number and atom name (and of an
    /// assembly, the copy after a `#`), or of a component its atom's name.
    longest_atoms: [2]AtomName = .{ .{}, .{} },
    /// The helix that the copies of the assembly, or the chains, lie on,
    /// where they do, and which of the two.
    helix: ?filament.Helix = null,
    helix_of_copies: bool = false,
    /// With `--color bfactor` or `plddt`: how the residues were coloured,
    /// and the lowest and highest B-factor of the residues.
    b_by: ?style.ColorBy = null,
    b_seen: [2]f32 = .{ 0, 0 },
    /// With `--color bfactor`: the B-factors drawn blue and red, the ends
    /// of the scale (`style.bRange`).
    b_scale: [2]f32 = .{ 0, 0 },
    /// The colours of those ends, where the scale has colours of its own
    /// (`style.Options.ramp`).
    b_ends: ?[2]style.Rgb = null,
    /// What the annotations could not do as asked.
    annotated: annotate.Notes = .{},
};

/// A short text naming an atom, kept in place so that a `Summary` owns
/// nothing.
pub const AtomName = struct {
    bytes: [48]u8 = undefined,
    len: usize = 0,

    pub fn text(self: *const AtomName) []const u8 {
        return self.bytes[0..self.len];
    }

    /// The name of atom `index` of `loaded`, with chain ids by `ids`.
    pub fn of(loaded: *const Loaded, index: usize, ids: structure.ChainIds, copies: bool) AtomName {
        var out: AtomName = .{};
        const written = switch (loaded.subject) {
            .compound => |*c| std.fmt.bufPrint(&out.bytes, "{s}", .{std.mem.trimEnd(u8, &c.atoms[index].name, " ")}),
            .entry => |*model| name: {
                const atom = model.atoms[index];
                const insertion: []const u8 = if (atom.insertion > ' ') &.{atom.insertion} else "";
                const head = std.fmt.bufPrint(&out.bytes, "{s} {s} {d}{s} {s}", .{ model.chainId(atom.chain, ids), model.componentId(atom.comp_key), atom.number, insertion, atom.nameText() }) catch break :name out.bytes[0..0];
                if (!copies or model.asym_names.len == 0) break :name head;
                const tail = std.fmt.bufPrint(out.bytes[head.len..], " #{d}", .{model.copyOf(atom.chain)}) catch break :name head;
                break :name out.bytes[0 .. head.len + tail.len];
            },
        } catch out.bytes[0..0];
        out.len = written.len;
        return out;
    }
};

/// The longest distance between the centres of two atoms of `loaded` that
/// a picture of `options` draws, in Angstroms: the hidden chains and
/// ligands left out. The extreme atoms along a few directions are paired,
/// and each end of the best pair is then moved to the atom farthest from
/// the other until that stops growing, which finds the diameter of any
/// shape a molecule takes.
pub fn longestDrawn(gpa: std.mem.Allocator, loaded: *const Loaded, options: Options) std.mem.Allocator.Error!f32 {
    return (try longestEnds(gpa, loaded, options)).length;
}

/// The longest extent of `longestDrawn`, and the centres of the two atoms
/// at its ends.
/// `at` is the two atoms' places among the atoms of the entry or the
/// component, once `longestEnds` has them.
pub const Longest = struct { length: f32 = 0, ends: [2]vec.Vec3 = .{ .{ 0, 0, 0 }, .{ 0, 0, 0 } }, at: [2]usize = .{ 0, 0 } };

/// As `longestDrawn`, with the atoms at its ends.
pub fn longestEnds(gpa: std.mem.Allocator, loaded: *const Loaded, options: Options) std.mem.Allocator.Error!Longest {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var points: std.ArrayList(vec.Vec3) = .empty;
    var indices: std.ArrayList(usize) = .empty;
    switch (loaded.subject) {
        .compound => |*c| for (c.atoms, 0..) |atom, index| {
            try points.append(arena, atom.pos);
            try indices.append(arena, index);
        },
        .entry => |*model| {
            const chosen = solid.resolveStyle(model, options.draw.style);
            const passes = try scene.Passes.init(arena, model, options.draw, chosen);
            for (model.atoms, 0..) |atom, index| {
                if (passes.hides(model, index)) continue;
                if (atom.hetero and options.draw.ligands == .none and chosen != .atoms) continue;
                try points.append(arena, atom.pos);
                try indices.append(arena, index);
            }
        },
    }
    var longest = diameter(points.items);
    if (points.items.len >= 2) longest.at = .{ indices.items[longest.at[0]], indices.items[longest.at[1]] };
    return longest;
}

/// The largest distance between two of `points` (see `longestDrawn`), and
/// those two.
fn diameter(points: []const vec.Vec3) Longest {
    if (points.len < 2) return .{};
    var a: usize = 0;
    var b: usize = 0;
    var best: f32 = 0;
    // The thirteen directions of a cube's faces, edges and corners.
    const directions = [_]vec.Vec3{
        .{ 1, 0, 0 }, .{ 0, 1, 0 },  .{ 0, 0, 1 }, .{ 1, 1, 0 },  .{ 1, -1, 0 }, .{ 1, 0, 1 },  .{ 1, 0, -1 },
        .{ 0, 1, 1 }, .{ 0, 1, -1 }, .{ 1, 1, 1 }, .{ 1, 1, -1 }, .{ 1, -1, 1 }, .{ -1, 1, 1 },
    };
    for (directions) |d| {
        var lo: usize = 0;
        var hi: usize = 0;
        for (points, 0..) |p, k| {
            if (vec.dot(p, d) < vec.dot(points[lo], d)) lo = k;
            if (vec.dot(p, d) > vec.dot(points[hi], d)) hi = k;
        }
        const length = vec.distance(points[lo], points[hi]);
        if (length > best) {
            best = length;
            a = lo;
            b = hi;
        }
    }
    for (0..16) |_| {
        var grew = false;
        inline for (.{ true, false }) |move_b| {
            const from = points[if (move_b) a else b];
            var far: usize = 0;
            for (points, 0..) |p, k| {
                if (vec.distance(p, from) > vec.distance(points[far], from)) far = k;
            }
            const length = vec.distance(points[far], from);
            if (length > best + 1e-4) {
                best = length;
                if (move_b) b = far else a = far;
                grew = true;
            }
        }
        if (!grew) break;
    }
    return .{ .length = best, .ends = .{ points[a], points[b] }, .at = .{ a, b } };
}

/// Writes `text` on one line of a listing: a tab or a line break in it
/// becomes a space.
fn writeField(w: *std.Io.Writer, text: []const u8) std.Io.Writer.Error!void {
    for (std.mem.trim(u8, text, " \t\r\n")) |c| try w.writeByte(if (c < ' ') ' ' else c);
}

/// Writes what `loaded` holds that an option can name: the entry's id and
/// title where the file gives them, a line for each chain and for each
/// kind of ligand in each chain, with both of a chain's ids and the
/// component's name where the file gives it, a line with the number of
/// waters where they were read (`Options.waters`) and there are any, and a
/// line for each biological assembly.
pub fn list(loaded: *const Loaded, w: *std.Io.Writer) std.Io.Writer.Error!void {
    const s = switch (loaded.subject) {
        .entry => |*model| model,
        .compound => |*c| {
            try w.print("component\t{s}\t{d} atoms\n", .{ loaded.summary().component orelse "", c.atoms.len });
            return;
        },
    };
    for (s.models, 1..) |one, number| {
        try w.print("model\t#{d}\t{s}\t", .{ number, one.id });
        try writeField(w, one.title);
        try w.writeByte('\n');
    }
    if (s.models.len == 0 and (s.id.len > 0 or s.title.len > 0)) {
        try w.print("entry\t{s}\t", .{s.id});
        try writeField(w, s.title);
        try w.writeByte('\n');
    }
    // In an assembly of several copies each copy of a chain is named
    // apart, as the options take it: A#2 for the second copy of A.
    const Copy = struct {
        number: u32,
        pub fn format(self: @This(), out: *std.Io.Writer) std.Io.Writer.Error!void {
            if (self.number > 0) try out.print("#{d}", .{self.number});
        }
    };
    const copied = s.copyCount() > 1;
    for (s.chains) |chain| {
        var protein: usize = 0;
        for (chain.residues) |residue| {
            if (residue.kind == .protein) protein += 1;
        }
        const kind = if (protein * 2 >= chain.residues.len) "protein" else "nucleic";
        const copy: Copy = .{ .number = if (copied) s.copyOf(chain.ordinal) else 0 };
        try w.print("chain\t{s}{f}\tauth {s}{f}\t{s}\t{d} residues", .{ chain.asym, copy, chain.id(.auth), copy, kind, chain.residues.len });
        // Its residues with alternate locations, and their letters.
        var letters: Letters = .{};
        var residues: usize = 0;
        for (s.alternates) |*one| {
            if (!one.polymer or !std.mem.eql(u8, one.asym, chain.asym)) continue;
            residues += 1;
            letters.add(one);
        }
        if (residues > 0) try w.print("\taltlocs {f} in {d} residues", .{ letters, residues });
        try w.writeByte('\n');
    }
    // Polymer chains without a trace: only the styles that draw atoms draw
    // them.
    var start: usize = 0;
    while (start < s.atoms.len) {
        const ordinal = s.atoms[start].chain;
        var residues: usize = 0;
        var group: ?u32 = null;
        var end = start;
        while (end < s.atoms.len and s.atoms[end].chain == ordinal) : (end += 1) {
            if (s.atoms[end].hetero or group == s.atoms[end].group) continue;
            group = s.atoms[end].group;
            residues += 1;
        }
        start = end;
        if (residues == 0 or scene.chainIndexOf(s, ordinal) != null) continue;
        const copy: Copy = .{ .number = if (copied) s.copyOf(ordinal) else 0 };
        try w.print("chain\t{s}{f}\tauth {s}{f}\tno trace\t{d} residues\n", .{ s.chainId(ordinal, .label), copy, s.chainId(ordinal, .auth), copy, residues });
    }
    // Hetero atoms of one residue are consecutive, and so are the residues
    // of one chain id.
    var i: usize = 0;
    var waters: usize = 0;
    while (i < s.atoms.len) {
        const first = s.atoms[i];
        if (structure.isWater(first)) waters += 1;
        if (!first.hetero or structure.isWater(first)) {
            i += 1;
            continue;
        }
        var atoms: usize = 0;
        var copies: usize = 0;
        var group: ?u32 = null;
        while (i < s.atoms.len) : (i += 1) {
            const atom = s.atoms[i];
            if (!atom.hetero or atom.chain != first.chain or atom.comp_key != first.comp_key) break;
            if (group == null or group.? != atom.group) copies += 1;
            group = atom.group;
            atoms += 1;
        }
        const copy: Copy = .{ .number = if (copied) s.copyOf(first.chain) else 0 };
        try w.print("ligand\t{s}\tchain {s}{f}\tauth {s}{f}\t{d} atoms", .{
            s.componentId(first.comp_key), s.chainId(first.chain, .label), copy, s.chainId(first.chain, .auth), copy, atoms,
        });
        if (copies > 1) try w.print(" in {d} residues", .{copies});
        const name = s.componentName(first.comp_key);
        var letters: Letters = .{};
        for (s.alternates) |*one| {
            if (one.polymer or !std.mem.eql(u8, one.asym, s.chainId(first.chain, .label))) continue;
            if (structure.nameKey(one.comp) != first.comp_key) continue;
            letters.add(one);
        }
        if (name.len > 0 or letters.count > 0) {
            try w.writeByte('\t');
            try writeField(w, name);
        }
        if (letters.count > 0) try w.print("\taltlocs {f}", .{letters});
        try w.writeByte('\n');
    }
    // The ligands at another alternate location alone, which are not
    // drawn at this one: by residue, as they are in the file.
    // Waters are counted alone.
    var other_waters: usize = 0;
    for (s.alternates) |*one| {
        if (one.polymer or isDrawn(s, one)) continue;
        if (std.mem.eql(u8, one.comp, "HOH") or std.mem.eql(u8, one.comp, "DOD")) {
            other_waters += 1;
            continue;
        }
        const kept = one.all()[0];
        try w.print("ligand\t{s}\tchain {s}\tauth {s}\t{d} atoms\t", .{ one.comp, one.asym, one.auth, kept.atoms });
        try writeField(w, s.componentName(structure.nameKey(one.comp)));
        var letters: Letters = .{};
        letters.add(one);
        try w.print("\tonly at altloc {f}\n", .{letters});
    }
    if (waters > 0 or other_waters > 0) {
        try w.print("waters\t{d}", .{waters});
        if (other_waters > 0) try w.print("\t{d} more only at another altloc", .{other_waters});
        try w.writeByte('\n');
    }
    for (s.assemblies) |assembly| {
        try w.print("assembly\t{s}\t{d} {s}\n", .{ assembly.id, assembly.copies, if (assembly.copies == 1) "copy" else "copies" });
    }
}

/// The alternate locations of some residues, in the order first seen,
/// each with the mean occupancy of its atoms over them where the file
/// gives occupancies: `A 0.60,B 0.40`, or `A,B` without.
const Letters = struct {
    letters: [8]structure.Alternate.Letter = undefined,
    count: usize = 0,

    fn add(self: *Letters, residue: *const structure.Alternate) void {
        for (residue.all()) |one| {
            const same = for (self.letters[0..self.count]) |*known| {
                if (std.mem.eql(u8, known.text(), one.text())) break known;
            } else blk: {
                if (self.count == self.letters.len) continue;
                self.letters[self.count] = .{ .bytes = one.bytes, .len = one.len };
                self.count += 1;
                break :blk &self.letters[self.count - 1];
            };
            same.atoms += one.atoms;
            same.occupancy_sum += one.occupancy_sum;
            same.occupied += one.occupied;
        }
    }

    pub fn format(self: Letters, w: *std.Io.Writer) std.Io.Writer.Error!void {
        for (self.letters[0..self.count], 0..) |*one, k| {
            if (k > 0) try w.writeByte(',');
            try w.writeAll(one.text());
            if (one.occupancy()) |occupancy| try w.print(" {d:.2}", .{occupancy});
        }
    }
};

/// Whether an atom of `residue`, a residue with alternate locations, is
/// among the atoms of `s`.
fn isDrawn(s: *const structure.Structure, residue: *const structure.Alternate) bool {
    const comp = structure.nameKey(residue.comp);
    for (s.atoms) |atom| {
        if (atom.comp_key != comp or atom.number != residue.number or atom.insertion != residue.insertion) continue;
        if (std.mem.eql(u8, s.chainId(atom.chain, .label), residue.asym)) return true;
    }
    return false;
}

/// What `where` writes a line for: each atom, each residue, or each
/// polymer residue with its B-factor.
pub const WhereBy = enum { atom, residue, b_factor, chain };

/// Writes where in the PNG `options` make of `loaded` each atom of
/// `selection` is drawn, one line an atom: its chain (by the ids
/// `options.draw.chain_ids` asks for), residue name, residue number and
/// atom name, and x and y in pixels from the picture's top left corner, so
/// that the middle of the first pixel is at 0.5. With `by` `.residue` it
/// writes a line for each residue instead, without the atom name, at the
/// centre of the residue's atoms that the selection names. With `by`
/// `.b_factor` it writes those lines for the polymer residues only, each
/// with three more fields before the copy: the B-factor of the residue's
/// trace atom (`CA`, or `P` of a nucleotide), which in a predicted model is
/// its pLDDT; the residue's colour as `#rrggbb`, the one the picture gives
/// it before light and shade; and its secondary structure, `H` for a helix,
/// `E` for a strand and `-` for the rest. Of an assembly
/// a last field gives the copy the atom is in, counted from 1 in the
/// order the assembly's operators make them. Atoms that are hidden (with
/// their chain, as a ligand left out, or under `--ligands none`) are not
/// written, nor are those, or centres, that lie outside the picture. A
/// chemical component is one residue of one hetero group, with `-` for its
/// chain and 1 for its number (see `whereCompound`).
pub fn where(gpa: std.mem.Allocator, loaded: *const Loaded, given: Options, selection: []const u8, by: WhereBy, w: *std.Io.Writer) (std.mem.Allocator.Error || std.Io.Writer.Error)!void {
    const options = try centered(gpa, loaded, given);
    const model = switch (loaded.subject) {
        .entry => |*model| model,
        .compound => |*c| return whereCompound(gpa, loaded, c, options, selection, by, w),
    };
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const chosen = try select.lenientAtoms(arena, model, selection, options.draw.chain_ids);
    const drawn = sized(loaded, options);
    const view = turned(loaded.view, turnOf(drawn));
    const style_drawn = solid.resolveStyle(model, drawn.draw.style);
    const placed = place(loaded, drawn, view, style_drawn, resolveLook(drawn.draw.look, style_drawn, false), 1);
    const passes = try scene.Passes.init(arena, model, drawn.draw, style_drawn);
    const cell = placed.cell;
    const width: f32 = @floatFromInt(drawn.width);
    const height: f32 = @floatFromInt(drawn.height);
    const copies = (models.assemblyOf(options.assembly, 1) != null or model.models.len > 0) and model.asym_names.len > 0;
    var scheme = style.Scheme.init(drawn.draw, model, style_drawn);
    scheme.painted = try scene.painted(arena, model, drawn.draw);

    // By chain ordinal (of each copy): the sum of the places of its atoms
    // and their count, and the order the chains come in.
    var chain_sums: std.AutoArrayHashMapUnmanaged(u32, @Vector(5, f32)) = .empty;
    // The residue whose atoms are being summed, with the sum of their
    // places, B-factors and depths, and their count.
    var group: ?usize = null;
    var sum: @Vector(4, f32) = .{ 0, 0, 0, 0 };
    var count: f32 = 0;
    var cursor: scene.ResidueCursor = .{};
    for (model.atoms, chosen, 0..) |*atom, picked, index| {
        if (by != .atom and group != null and model.atoms[group.?].group != atom.group) {
            try whereResidue(w, model, options, scheme, &cursor, model.atoms[group.?], by, .{ sum[0] / count, sum[1] / count }, .{ sum[2] / count, sum[3] / count }, .{ width, height }, copies);
            group = null;
        }
        if (!picked) continue;
        if (passes.hides(model, index)) continue;
        if (atom.hetero and drawn.draw.ligands == .none and style_drawn != .atoms) continue;
        const p = view.apply(atom.pos);
        const at: [2]f32 = .{ (placed.origin_x + p[0] * placed.scale) * cell, (placed.origin_y - p[1] * placed.scale) * cell };
        switch (by) {
            .atom => try wherePlace(w, model, options, atom.*, atom.nameText(), null, at, .{ atom.b_factor, p[2] }, .{ width, height }, copies),
            .chain => {
                const entry = try chain_sums.getOrPut(arena, atom.chain);
                if (!entry.found_existing) entry.value_ptr.* = .{ 0, 0, 0, 0, 0 };
                entry.value_ptr.* += @Vector(5, f32){ at[0], at[1], atom.b_factor, p[2], 1 };
            },
            .residue, .b_factor => {
                if (group == null) {
                    group = index;
                    sum = .{ 0, 0, 0, 0 };
                    count = 0;
                }
                sum += @Vector(4, f32){ at[0], at[1], atom.b_factor, p[2] };
                count += 1;
            },
        }
    }
    if (group) |first| try whereResidue(w, model, options, scheme, &cursor, model.atoms[first], by, .{ sum[0] / count, sum[1] / count }, .{ sum[2] / count, sum[3] / count }, .{ width, height }, copies);
    for (chain_sums.keys(), chain_sums.values()) |ordinal, total| {
        const at: [2]f32 = .{ total[0] / total[4], total[1] / total[4] };
        if (!(at[0] >= 0 and at[0] <= width and at[1] >= 0 and at[1] <= height)) continue;
        try w.print("{s}\t{d:.1}\t{d:.1}", .{ model.chainId(ordinal, options.draw.chain_ids), at[0], at[1] });
        if (copies) try w.print("\t{d}", .{model.copyOf(ordinal)});
        if (options.where_depth) try w.print("\t{d:.2}\t{d:.1}", .{ total[2] / total[4], total[3] / total[4] });
        try w.writeByte('\n');
    }
}

/// Whether `selection` names the waters by their id, and `loaded` has some
/// that were not read (`Options.waters`), which it then cannot select.
pub fn namesUnreadWaters(loaded: *const Loaded, selection: []const u8) bool {
    if (loaded.subject != .entry or !loaded.subject.entry.waters_left) return false;
    return std.ascii.findIgnoreCase(selection, "HOH") != null or std.ascii.findIgnoreCase(selection, "DOD") != null;
}

/// Whether `selection` selects no atom of `loaded`, of a chemical component
/// as of the entry `compound.asEntry` makes of it.
pub fn selectsNothing(gpa: std.mem.Allocator, loaded: *const Loaded, selection: []const u8, ids: structure.ChainIds) std.mem.Allocator.Error!bool {
    var arena: std.heap.ArenaAllocator = .init(gpa);
    defer arena.deinit();
    var alone: structure.Structure = undefined;
    const model = switch (loaded.subject) {
        .entry => |*model| model,
        .compound => |*c| one: {
            alone = try compound.asEntry(arena.allocator(), c, null);
            break :one &alone;
        },
    };
    const chosen = try select.lenientAtoms(arena.allocator(), model, selection, ids);
    return std.mem.indexOfScalar(bool, chosen, true) == null;
}

/// What an option that names a chain can act on.
pub const ChainReach = enum {
    /// The chains of polymer residues alone.
    polymer,
    /// Those, and what is deposited beside them: ligands with a chain id
    /// of their own.
    any,
};

/// Whether `name`, a chain as an option names it (`A`, `A#2`, `*#2`, `S*`),
/// names none of `loaded`. A lone `*` names whatever there is; a chemical
/// component has no chain.
pub fn namesNoChain(loaded: *const Loaded, name: []const u8, ids: structure.ChainIds, reach: ChainReach) bool {
    const model = switch (loaded.subject) {
        .entry => |*model| model,
        .compound => return true,
    };
    if (std.mem.eql(u8, name, "*")) return false;
    for (model.chains) |chain| {
        if (style.chainMatch(name, chain.id(ids), model.copyOf(chain.ordinal)) != .none) return false;
    }
    if (reach == .polymer) return true;
    var last: ?u32 = null;
    for (model.atoms) |atom| {
        if (last == atom.chain) continue;
        last = atom.chain;
        if (style.chainMatch(name, model.chainId(atom.chain, ids), model.copyOf(atom.chain)) != .none) return false;
    }
    return true;
}

/// Whether no ligand of `loaded`, or the chemical component it is, is the
/// component `id`, in either case.
pub fn namesNoLigand(loaded: *const Loaded, id: []const u8) bool {
    const model = switch (loaded.subject) {
        .entry => |*model| model,
        .compound => |*c| return !std.ascii.eqlIgnoreCase(compound.idOf(c), id),
    };
    for (model.components) |component| {
        if (!std.ascii.eqlIgnoreCase(component.id, id)) continue;
        for (model.atoms) |atom| {
            if (atom.hetero and atom.comp_key == component.key) return false;
        }
    }
    return true;
}

/// `where` for a chemical component: the selection is read as of the entry
/// `compound.asEntry` makes of it. With `by` `.b_factor` there is no polymer residue and nothing is written.
fn whereCompound(gpa: std.mem.Allocator, loaded: *const Loaded, c: *const compound.Compound, options: Options, selection: []const u8, by: WhereBy, w: *std.Io.Writer) (std.mem.Allocator.Error || std.Io.Writer.Error)!void {
    if (by == .b_factor or by == .chain) return;
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const id = compound.idOf(c);
    const names = try arena.alloc([]const u8, c.atoms.len);
    const model = try compound.asEntry(arena, c, names);
    const atoms = model.atoms;
    const chosen = try select.lenientAtoms(arena, &model, selection, options.draw.chain_ids);
    const drawn = sized(loaded, options);
    const view = turned(loaded.view, turnOf(drawn));
    const style_drawn = compoundStyle(drawn.draw.style);
    const placed = place(loaded, drawn, view, style_drawn, resolveLook(drawn.draw.look, style_drawn, true), 1);
    const cell = placed.cell;
    const size: [2]f32 = .{ @floatFromInt(drawn.width), @floatFromInt(drawn.height) };
    var sum: [2]f32 = .{ 0, 0 };
    var count: f32 = 0;
    for (atoms, names, chosen) |atom, name, picked| {
        if (!picked) continue;
        const p = view.apply(atom.pos);
        const at: [2]f32 = .{ (placed.origin_x + p[0] * placed.scale) * cell, (placed.origin_y - p[1] * placed.scale) * cell };
        if (by == .residue) {
            sum = .{ sum[0] + at[0], sum[1] + at[1] };
            count += 1;
            continue;
        }
        if (!(at[0] >= 0 and at[0] <= size[0] and at[1] >= 0 and at[1] <= size[1])) continue;
        try w.print("-\t{s}\t1\t{s}\t{d:.1}\t{d:.1}\n", .{ id, name, at[0], at[1] });
    }
    if (count > 0) {
        const at: [2]f32 = .{ sum[0] / count, sum[1] / count };
        if (at[0] >= 0 and at[0] <= size[0] and at[1] >= 0 and at[1] <= size[1]) try w.print("-\t{s}\t1\t{d:.1}\t{d:.1}\n", .{ id, at[0], at[1] });
    }
}

/// The line of `where` for the residue of `atom`, its first atom, at `at`;
/// with `by` `.b_factor`, none for a residue that is not in a polymer
/// chain.
fn whereResidue(w: *std.Io.Writer, model: *const structure.Structure, options: Options, scheme: style.Scheme, cursor: *scene.ResidueCursor, atom: structure.Atom, by: WhereBy, at: [2]f32, b_depth: [2]f32, size: [2]f32, copies: bool) std.Io.Writer.Error!void {
    var scored: ?Scored = null;
    if (by == .b_factor) {
        const residue = cursor.residueOf(model, atom) orelse return;
        const chain_index = cursor.chain.?;
        const chain = model.chains[chain_index];
        const r = chain.residues[residue];
        scored = .{
            .b_factor = r.b_factor,
            .rgb = scheme.residue(chain, chain_index, residue),
            .ss = switch (r.ss) {
                .helix => 'H',
                .strand => 'E',
                .coil => '-',
            },
        };
    }
    try wherePlace(w, model, options, atom, null, scored, at, b_depth, size, copies);
}

/// The fields `--where-b` adds to a residue's line.
const Scored = struct { b_factor: f32, rgb: style.Rgb, ss: u8 };

/// One line of `where`, unless `at` lies outside a picture of `size`;
/// `b_depth` is the B-factor and the depth it ends with under
/// `where_depth`.
fn wherePlace(w: *std.Io.Writer, model: *const structure.Structure, options: Options, atom: structure.Atom, name: ?[]const u8, scored: ?Scored, at: [2]f32, b_depth: [2]f32, size: [2]f32, copies: bool) std.Io.Writer.Error!void {
    if (!(at[0] >= 0 and at[0] <= size[0] and at[1] >= 0 and at[1] <= size[1])) return;
    try w.print("{s}\t{s}\t{d}", .{ model.chainId(atom.chain, options.draw.chain_ids), model.componentId(atom.comp_key), atom.number });
    // Two residues of one number differ by their insertion codes: 56, 56A.
    if (atom.insertion != ' ' and atom.insertion > ' ') try w.writeByte(atom.insertion);
    try w.writeByte('\t');
    if (name) |text| try w.print("{s}\t", .{text});
    try w.print("{d:.1}\t{d:.1}", .{ at[0], at[1] });
    if (scored) |b| try w.print("\t{d:.2}\t#{x:0>2}{x:0>2}{x:0>2}\t{c}", .{ b.b_factor, b.rgb[0], b.rgb[1], b.rgb[2], b.ss });
    if (copies) try w.print("\t{d}", .{model.copyOf(atom.chain)});
    if (options.where_depth) try w.print("\t{d:.2}\t{d:.1}", .{ b_depth[0], b_depth[1] });
    try w.writeByte('\n');
}

pub const LoadError = structure.ReadError || compound.ReadError || error{
    NoSymmetryAxis,
    /// `bends` names a structure that is neither a filament nor one helix.
    NoHelix,
    /// `loadSeveral` was given a small molecule: it takes structures.
    SmallMolecule,
    /// More than `models.max_models`.
    TooManyModels,
};
pub const RenderError = LoadError || std.Io.Writer.Error;

pub const Subject = union(enum) {
    entry: structure.Structure,
    compound: compound.Compound,
};

/// A structure read and ready to be drawn any number of times.
pub const Loaded = struct {
    subject: Subject,
    /// The automatic view.
    view: orient.View,
    /// Radius of the sphere around `view.center` that holds everything.
    radius: f32,
    assigned_ss: bool = false,
    /// See `Summary.strands_missing`.
    strands_missing: bool = false,
    /// Of an entry read at an alternate location asked for: the entry at
    /// its first, which the view and a kept frame are taken from, so that
    /// pictures of each alternate location lie over one another.
    frame: ?structure.Structure = null,
    /// Of several structures laid over the first: how each of the others
    /// was, the second's first, or `null` where nothing in it is like the
    /// first and it was left where it was. The entry's arena has them.
    fits: []const ?alignment.Fit = &.{},
    /// How the structures were bent, by model; `null` for one that was not.
    bends: []const ?bend.Report = &.{},

    /// This as `camera` sees it, for drawing it with `Options.camera` set to
    /// that without reading it again. What it holds is this one's, which
    /// alone is given up. The chains are ranked as they were.
    pub fn seenBy(self: *const Loaded, camera: Camera) Loaded {
        var out = self.*;
        out.view = .{ .center = camera.center, .rotation = camera.rotation };
        return out;
    }

    pub fn deinit(self: *Loaded) void {
        switch (self.subject) {
            inline else => |*subject| subject.deinit(),
        }
        if (self.frame) |*model| model.deinit();
    }

    /// The entry the view and a kept frame are taken from: `frame` where
    /// there is one, else the entry drawn.
    pub fn framing(self: *const Loaded) *const structure.Structure {
        if (self.frame) |*model| return model;
        return &self.subject.entry;
    }

    pub fn summary(self: *const Loaded) Summary {
        return switch (self.subject) {
            .entry => |*model| .{
                .chains = model.chains.len,
                .residues = model.residueCount(),
                .atoms = model.atoms.len,
                .hetero_atoms = model.hetero_count,
                .assigned_ss = self.assigned_ss,
                .strands_missing = self.strands_missing,
                .recorded_ss = model.recorded_ss,
            },
            .compound => |*c| .{ .atoms = c.atoms.len, .component = c.id, .coords = c.coords, .coords_fallback = c.fallback },
        };
    }
};

/// An alternate location drawn of the residues a selection names.
pub const AltlocWhere = struct {
    selection: []const u8,
    letter: []const u8,
};

/// The alternate locations `wheres` give the residues of `model`, as
/// `structure.Options.altloc_by_residue` takes them.
fn alternatesByResidue(gpa: std.mem.Allocator, model: *structure.Structure, wheres: []const AltlocWhere, options: Options) std.mem.Allocator.Error!structure.AltlocByResidue {
    var by: structure.AltlocByResidue = .empty;
    errdefer by.deinit(gpa);
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    // A selection may name helices.
    _ = try settleSs(gpa, model, options.ss);
    for (wheres) |one| {
        const chosen = try select.lenient(arena.allocator(), model, one.selection, options.draw.chain_ids);
        for (model.atoms, chosen) |atom, picked| {
            if (!picked) continue;
            try by.put(gpa, structure.alternateKey(model.asymName(atom.chain), atom.number, atom.insertion, atom.comp_key), one.letter);
        }
    }
    return by;
}

/// Whether a small molecule's atoms are laid out flat in x and y, as the
/// 2D coordinates of a molfile are.
fn isDrawing(points: []const vec.Vec3) bool {
    if (points.len < 3) return false;
    for (points) |p| if (p[2] != points[0][2]) return false;
    return true;
}

/// Reads an entry (mmCIF or PDB format) or a chemical component.
pub fn load(gpa: std.mem.Allocator, source: []const u8, options: Options) LoadError!Loaded {
    var points: std.ArrayList(vec.Vec3) = .empty;
    defer points.deinit(gpa);

    // BinaryCIF is an entry whatever its bytes happen to spell: packed
    // columns have been taken for a small molecule's text before.
    const binary = bcif.looksLike(source);
    const small_format = if (options.component == null and !binary) small.detect(source) else null;
    if (small_format != null or options.component != null or (!binary and compound.looksLike(source))) {
        var c = if (small_format) |format|
            try small.read(gpa, source, format, .{ .hydrogens = options.hydrogens })
        else
            try compound.read(gpa, source, .{ .id = options.component, .hydrogens = options.hydrogens, .coords = options.component_coords });
        errdefer c.deinit();
        try points.ensureTotalCapacity(gpa, c.atoms.len);
        for (c.atoms) |atom| points.appendAssumeCapacity(atom.pos);
        var view = orient.principalView(points.items);
        // A drawing is seen as it was drawn: from behind it would be the
        // mirror image.
        if (isDrawing(points.items)) view.rotation = vec.identity;
        if (options.upright) view = orient.stand(gpa, view, points.items, options.stand);
        if (options.camera) |camera| view = .{ .center = camera.center, .rotation = camera.rotation };
        if (options.bends.len > 0) return error.NoHelix;
        return .{ .subject = .{ .compound = c }, .view = view, .radius = radiusOf(view, points.items, 2.0) };
    }

    var reading: structure.Options = .{ .assembly = models.assemblyOf(options.assembly, 1), .waters = options.waters or options.waters_within != null or options.waters_where.len > 0 or options.waters_buried, .altloc = options.altloc };
    // The view and the kept frame are those of the first alternate
    // location, whichever is drawn; it also says which residues a
    // selection of `altloc_where` names.
    const alternates = options.altloc != null or options.altloc_where.len > 0;
    var frame: ?structure.Structure = null;
    errdefer if (frame) |*one| one.deinit();
    if (alternates) {
        var first = reading;
        first.altloc = null;
        frame = try readEntry(gpa, source, first, options);
    }
    var by_residue: structure.AltlocByResidue = .empty;
    defer by_residue.deinit(gpa);
    if (options.altloc_where.len > 0) {
        by_residue = try alternatesByResidue(gpa, &frame.?, options.altloc_where, options);
        reading.altloc_by_residue = &by_residue;
    }
    var entry = try readEntry(gpa, source, reading, options);
    var bent: ?Bent = null;
    {
        errdefer entry.deinit();
        bent = try bendOne(gpa, &entry, options, 1);
        if (frame) |*one| _ = try bendOne(gpa, one, options, 1);
    }
    var as_bent = options;
    if (bent != null) as_bent.ss = .file;
    var loaded = try adopt(gpa, entry, as_bent, null);
    errdefer loaded.deinit();
    if (bent) |one| {
        loaded.assigned_ss = one.ss.assigned;
        loaded.strands_missing = one.ss.strands_missing;
        loaded.bends = try loaded.subject.entry.arena.allocator().dupe(?bend.Report, &.{one.report});
    }
    if (alternates) {
        loaded.frame = frame;
        frame = null;
        const shape = try shapeOf(gpa, loaded.framing(), null);
        defer gpa.free(shape);
        loaded.view = automaticView(loaded.framing(), shape);
        loaded.radius = radiusOf(loaded.view, shape, 4.0);
    }
    try settleView(gpa, &loaded, options);
    return loaded;
}

const Bent = struct { ss: SsFound, report: bend.Report };

/// Bends structure `number`, from 1, where the options ask for it; its
/// helices and strands are settled first, as they are when it is straight.
fn bendOne(gpa: std.mem.Allocator, model: *structure.Structure, options: Options, number: usize) LoadError!?Bent {
    var path: ?bend.Path = null;
    for (options.bends) |one| {
        if (one.model == number) path = one.path;
    }
    const chosen = path orelse return null;
    const found = try settleSs(gpa, model, options.ss);
    model.lattice = try filament.of(gpa, model.arena.allocator(), model);
    const report = try bend.apply(gpa, model, chosen, models.middle(model)) orelse return error.NoHelix;
    return .{ .ss = found, .report = report };
}

/// The view of a structure that nothing says how to look at: what is widest
/// across, or down z at one that was laid along a curve.
fn automaticView(model: *const structure.Structure, points: []const vec.Vec3) orient.View {
    const view = orient.principalView(points);
    return if (model.bent) .{ .center = view.center, .rotation = vec.identity } else view;
}

/// Reads several structures and makes one picture's worth of them
/// (`models.merge`), each read by the same options. With
/// `Options.superpose` the others are laid over the first. `at` is left at
/// the one being read, for a caller to say which could not be.
pub fn loadSeveral(gpa: std.mem.Allocator, sources: []const []const u8, options: Options, at: *usize) LoadError!Loaded {
    at.* = 0;
    if (sources.len == 1) return load(gpa, sources[0], options);
    if (sources.len > models.max_models) return error.TooManyModels;
    for (sources, 0..) |source, i| {
        at.* = i;
        if (bcif.looksLike(source)) continue;
        if (small.detect(source) != null or compound.looksLike(source)) return error.SmallMolecule;
    }
    var read_ones: std.ArrayList(structure.Structure) = .empty;
    defer {
        for (read_ones.items) |*one| one.deinit();
        read_ones.deinit(gpa);
    }
    try read_ones.ensureTotalCapacity(gpa, sources.len);
    var fits: std.ArrayList(?alignment.Fit) = .empty;
    defer fits.deinit(gpa);
    var bends: std.ArrayList(?bend.Report) = .empty;
    defer bends.deinit(gpa);
    var assigned = false;
    var strands_missing = false;
    for (sources, 0..) |source, i| {
        at.* = i;
        var reading: structure.Options = .{ .assembly = models.assemblyOf(options.assembly, @intCast(i + 1)), .waters = options.waters or options.waters_within != null or options.waters_where.len > 0 or options.waters_buried, .altloc = options.altloc };
        var by_residue: structure.AltlocByResidue = .empty;
        defer by_residue.deinit(gpa);
        if (options.altloc_where.len > 0) {
            var first = reading;
            first.altloc = null;
            var plain = try readEntry(gpa, source, first, options);
            defer plain.deinit();
            by_residue = try alternatesByResidue(gpa, &plain, options.altloc_where, options);
            reading.altloc_by_residue = &by_residue;
        }
        read_ones.appendAssumeCapacity(try readEntry(gpa, source, reading, options));
        const model = &read_ones.items[read_ones.items.len - 1];
        const bent = try bendOne(gpa, model, options, i + 1);
        const found = if (bent) |one| one.ss else try settleSs(gpa, model, options.ss);
        try bends.append(gpa, if (bent) |one| one.report else null);
        assigned = assigned or found.assigned;
        strands_missing = strands_missing or found.strands_missing;
        if (options.superpose and read_ones.items.len > 1) {
            const how = try alignment.onto(gpa, &read_ones.items[0], model);
            if (how) |one| models.move(model, one.motion);
            try fits.append(gpa, how);
        }
    }
    at.* = 0;
    for (read_ones.items, 1..) |*model, number| {
        for (options.turns) |one| {
            if (one.model != number) continue;
            const about = models.middle(model);
            models.move(model, fit.Motion{ .rotation = turnFromDegrees(one.by), .from = about, .to = about });
        }
        for (options.moves) |one| {
            if (one.model == number) models.move(model, fit.Motion{ .to = one.by });
        }
    }
    // Their helices and strands are settled, each by its own file.
    var as_is = options;
    as_is.ss = .file;
    var loaded = try adopt(gpa, try models.merge(gpa, read_ones.items), as_is, null);
    errdefer loaded.deinit();
    loaded.assigned_ss = assigned;
    loaded.strands_missing = strands_missing;
    loaded.fits = try loaded.subject.entry.arena.allocator().dupe(?alignment.Fit, fits.items);
    loaded.bends = try loaded.subject.entry.arena.allocator().dupe(?bend.Report, bends.items);
    try settleView(gpa, &loaded, options);
    return loaded;
}

/// A view given outright: what the picture looks at, from where, and at
/// what scale, all in the structure's own coordinates.
pub const Camera = struct {
    /// Rows are the picture's x (right), y (up) and z (toward the reader)
    /// axes in the structure's coordinates: a proper rotation.
    rotation: vec.Mat3,
    /// The point drawn at the middle of the picture, in Angstroms.
    center: vec.Vec3,
    /// Pixels per Angstrom at the picture's width and height.
    scale: f32,

    /// Why 13 numbers are no camera.
    pub const Fault = enum {
        /// One is not finite, or the scale is not above 0.
        number,
        /// Of the rotation's rows one has no length, or two lie along one
        /// line.
        flat,
        /// The rows are left-handed.
        mirror,
    };

    /// The camera from 13 numbers: the rotation's rows, the centre and the
    /// scale. The rows are made orthonormal (the first kept, the second
    /// made square to it); null where they cannot be, or where they make a
    /// mirror image.
    pub fn fromNumbers(n: [13]f32) ?Camera {
        return switch (check(n)) {
            .camera => |camera| camera,
            .fault => null,
        };
    }

    /// `fromNumbers`, or what is wrong with them.
    pub fn check(n: [13]f32) union(enum) { camera: Camera, fault: Fault } {
        for (n) |v| if (!std.math.isFinite(v)) return .{ .fault = .number };
        if (!(n[12] > 0)) return .{ .fault = .number };
        const rows: [3]vec.Vec3 = .{ .{ n[0], n[1], n[2] }, .{ n[3], n[4], n[5] }, .{ n[6], n[7], n[8] } };
        for (rows) |row| if (!(vec.length(row) > 1e-3)) return .{ .fault = .flat };
        const x = vec.normalizeOr(rows[0], .{ 1, 0, 0 });
        const y_raw = vec.sub(rows[1], vec.scale(x, vec.dot(rows[1], x)));
        if (!(vec.length(y_raw) > 1e-3 * vec.length(rows[1]))) return .{ .fault = .flat };
        const y = vec.normalizeOr(y_raw, .{ 0, 1, 0 });
        const z = vec.cross(x, y);
        const along = vec.dot(z, rows[2]);
        // The third on the far side of the plane of the others, or in it.
        if (!(along > 0)) return .{ .fault = if (along < -1e-3 * vec.length(rows[2])) .mirror else .flat };
        return .{ .camera = .{ .rotation = .{ x, y, z }, .center = .{ n[9], n[10], n[11] }, .scale = n[12] } };
    }
};

/// Turns a structure just read to the axes the options ask for, and ranks
/// its chains round them.
fn settleView(gpa: std.mem.Allocator, loaded: *Loaded, options: Options) LoadError!void {
    // The axis the chains of a ring are ranked about, and whether it is
    // the one looked down.
    var ring_axis: ?vec.Vec3 = null;
    var looked_down = false;
    if (options.along) |fold| {
        const entry = loaded.framing();
        if (fold > orient.max_fold) return error.NoSymmetryAxis;
        const axis = orient.symmetryAxis(entry.rotations, fold) orelse
            (try orient.chainAxis(gpa, entry, fold)) orelse return error.NoSymmetryAxis;
        loaded.view = orient.along(loaded.view, axis);
        ring_axis = axis;
        looked_down = true;
    }
    // What stands up is what is drawn, but in a kept frame all there is, as
    // that is what the picture is fitted to.
    const standing: ?style.Options = if (options.keep_frame) null else options.draw;
    if (options.upright) {
        const shape = try shapeOf(gpa, loaded.framing(), standing);
        defer gpa.free(shape);
        loaded.view = orient.stand(gpa, loaded.view, shape, options.stand);
    }
    if (options.upright_axis) |fold| {
        const entry = loaded.framing();
        if (fold > orient.max_fold) return error.NoSymmetryAxis;
        const axis = orient.symmetryAxis(entry.rotations, fold) orelse
            (try orient.chainAxis(gpa, entry, fold)) orelse return error.NoSymmetryAxis;
        var up = axis;
        if (options.axis_end) |thick_up| {
            const shape = try shapeOf(gpa, loaded.framing(), standing);
            defer gpa.free(shape);
            up = orient.thinEnd(loaded.view.center, axis, shape);
            if (thick_up) up = vec.scale(up, -1);
        }
        loaded.view = orient.standAxis(loaded.view, up);
        if (options.axis_end != null) loaded.view = orient.facingUp(loaded.view, up);
        if (ring_axis == null) ring_axis = axis;
    }
    if (options.camera) |camera| loaded.view = .{ .center = camera.center, .rotation = camera.rotation };
    // The chains of a ring are ranked round its axis, seen down it, as the
    // finished picture turns it; without an axis, round the picture's
    // middle as it shows them.
    const finished = turned(loaded.view, turnOf(options));
    try loaded.subject.entry.rankRound(if (ring_axis) |axis| ringView(finished, axis, looked_down) else finished);
}

/// The view the chains of a ring about `axis` are ranked in
/// (`structure.Structure.rankRound`): seen down the axis, from its end
/// toward the reader where the picture looks down it (`looked_down`, as
/// `--along` does) and else from its upper end, with twelve o'clock up the
/// picture where the picture looks down it and else toward the reader. A
/// side view of a ring then starts from the chain nearest the reader and
/// goes on clockwise as seen from above. Where the axis lies nearly along
/// the direction twelve o'clock would take, the other one stands in.
pub fn ringView(view: orient.View, axis: vec.Vec3, looked_down: bool) orient.View {
    const toward: vec.Vec3 = .{ 0, 0, 1 };
    const up: vec.Vec3 = .{ 0, 1, 0 };
    // The end the ring is seen from, and twelve o'clock, in the picture.
    const first = if (looked_down) toward else up;
    const second = if (looked_down) up else toward;
    var a = vec.normalizeOr(vec.apply(view.rotation, axis), toward);
    const lead = vec.dot(a, first);
    if ((if (@abs(lead) >= 0.3) lead else vec.dot(a, second)) < 0) a = vec.scale(a, -1);
    var noon = vec.sub(second, vec.scale(a, vec.dot(second, a)));
    if (vec.length(noon) < 0.3) noon = vec.sub(first, vec.scale(a, vec.dot(first, a)));
    noon = vec.normalizeOr(noon, up);
    const three = vec.cross(noon, a);
    // Back from the picture's axes to the model's.
    const rows = [3]vec.Vec3{ three, noon, a };
    var rotation: vec.Mat3 = undefined;
    for (rows, &rotation) |row, *out| {
        out.* = vec.add(vec.add(vec.scale(view.rotation[0], row[0]), vec.scale(view.rotation[1], row[1])), vec.scale(view.rotation[2], row[2]));
    }
    return .{ .center = view.center, .rotation = rotation };
}

/// Reads an entry, with only the waters near the polymer where `waters_within`
/// asks for that.
fn readEntry(gpa: std.mem.Allocator, source: []const u8, reading: structure.Options, options: Options) LoadError!structure.Structure {
    var model = try structure.read(gpa, source, reading);
    errdefer model.deinit();
    if (options.waters_within) |reach| try model.keepWatersNear(gpa, reach);
    if (options.waters_where.len > 0) {
        var arena: std.heap.ArenaAllocator = .init(gpa);
        defer arena.deinit();
        // A selection may name helices.
        _ = try settleSs(gpa, &model, options.ss);
        try model.keepWaters(gpa, try select.lenientAtoms(arena.allocator(), &model, options.waters_where, options.draw.chain_ids));
    }
    if (options.waters_buried) try model.keepWatersBuried(gpa, structure.Structure.buried_points);
    return model;
}

/// The orders of the symmetry axes `--along` can look down in what
/// `source` and `options` make, `options.along` aside: those among the
/// assembly's operators and those between chains of one entity, as
/// `load` looks for them. A chemical component has none.
pub fn symmetryFolds(gpa: std.mem.Allocator, sources: []const []const u8, options: Options) LoadError!orient.Folds {
    var found: orient.Folds = .empty;
    var without = options;
    without.along = null;
    without.upright_axis = null;
    var at: usize = 0;
    var loaded = try loadSeveral(gpa, sources, without, &at);
    defer loaded.deinit();
    const entry = switch (loaded.subject) {
        .entry => |*model| model,
        .compound => return found,
    };
    orient.symmetryFolds(entry.rotations, &found);
    try orient.chainFolds(gpa, entry, &found);
    return found;
}

const SsFound = struct { assigned: bool, strands_missing: bool };

/// Gives `model` its helices and strands, from where `source` says.
fn settleSs(gpa: std.mem.Allocator, model: *structure.Structure, source: SsSource) std.mem.Allocator.Error!SsFound {
    var assigned = false;
    var strands_missing = false;
    switch (source) {
        // What the file records and nothing else.
        .file => {},
        .compute => {
            try secondary.assign(gpa, model);
            assigned = true;
        },
        .auto => if (!model.recorded_ss) {
            try secondary.assign(gpa, model);
            assigned = true;
        } else if (!model.recorded_strands) {
            // Predicted models (AlphaFold DB) record their helices and no
            // strand: where geometry finds strands, it assigns the whole.
            strands_missing = try secondary.assignWhereStrands(gpa, model);
            assigned = strands_missing;
            if (!strands_missing) _ = try secondary.assignMissing(gpa, model);
        } else {
            _ = try secondary.assignMissing(gpa, model);
        },
    }
    return .{ .assigned = assigned, .strands_missing = strands_missing };
}

/// Makes a structure ready to be drawn; it is freed if that fails. With
/// `like`, a structure of the same atoms in another conformation (an
/// earlier frame of a trajectory), the result takes its view, its scale
/// and its secondary structure, so that a sequence of frames holds still.
/// Without it the view is `Options.camera`'s, or the automatic one.
pub fn adopt(gpa: std.mem.Allocator, given: structure.Structure, options: Options, like: ?*const Loaded) std.mem.Allocator.Error!Loaded {
    var model = given;
    errdefer model.deinit();
    if (like) |reference| {
        if (reference.subject == .entry and sameShape(&reference.subject.entry, &model)) {
            for (reference.subject.entry.chains, model.chains) |from, to| {
                for (from.residues, to.residues) |a, *b| b.ss = a.ss;
            }
            // Nor do bonds come and go, or turn double and single, as they shake.
            model.listed_bonds = try model.arena.allocator().dupe(structure.ComponentBond, reference.subject.entry.listed_bonds);
            model.told_bonds = try model.arena.allocator().dupe(structure.ComponentBond, reference.subject.entry.told_bonds);
            // The chains keep their colours by place in a ring as they move.
            model.ring_rank = try model.arena.allocator().dupe(u32, reference.subject.entry.ring_rank);
            if (reference.subject.entry.lattice) |lattice| {
                model.lattice = lattice;
                model.lattice.?.places = try model.arena.allocator().dupe(?filament.Place, lattice.places);
            }
            return .{ .subject = .{ .entry = model }, .view = reference.view, .radius = reference.radius, .assigned_ss = reference.assigned_ss, .strands_missing = reference.strands_missing };
        }
    }
    const found = try settleSs(gpa, &model, options.ss);
    // One that was bent has kept the helix it lay on.
    if (!model.bent) model.lattice = try filament.of(gpa, model.arena.allocator(), &model);
    const points = try shapeOf(gpa, &model, null);
    defer gpa.free(points);
    const automatic = automaticView(&model, points);
    const radius = radiusOf(automatic, points, 4.0);
    const view: orient.View = if (options.camera) |camera| .{ .center = camera.center, .rotation = camera.rotation } else automatic;
    try model.rankRound(turned(view, turnOf(options)));
    return .{ .subject = .{ .entry = model }, .view = view, .radius = radius, .assigned_ss = found.assigned, .strands_missing = found.strands_missing };
}

/// The points the view is fitted to: the backbone and the ligands, which
/// is what gives a structure its shape; side chains do not change it, nor
/// does the water, so that `waters` does not turn the view. With `drawn`,
/// those of what it draws alone: a hidden chain, or ligand, is no part of
/// the shape (but where it hides everything, all is).
fn shapeOf(gpa: std.mem.Allocator, model: *const structure.Structure, drawn: ?style.Options) std.mem.Allocator.Error![]vec.Vec3 {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const passes: ?scene.Passes = if (drawn) |d| try scene.Passes.init(arena_state.allocator(), model, d, solid.resolveStyle(model, d.style)) else null;
    var points: std.ArrayList(vec.Vec3) = .empty;
    errdefer points.deinit(gpa);
    try points.ensureTotalCapacity(gpa, model.residueCount() + model.hetero_count);
    for (model.chains, 0..) |chain, index| {
        for (chain.residues, 0..) |residue, i| {
            if (passes) |p| {
                if (p.residueStyle(index, i) == null) continue;
            }
            points.appendAssumeCapacity(residue.trace);
        }
    }
    for (model.atoms, 0..) |atom, index| {
        if (!atom.hetero or structure.isWater(atom)) continue;
        if (passes) |p| {
            if (p.hides(model, index) or drawn.?.ligands == .none) continue;
        }
        points.appendAssumeCapacity(atom.pos);
    }
    if (points.items.len == 0 and passes != null) {
        points.deinit(gpa);
        return shapeOf(gpa, model, null);
    }
    return points.toOwnedSlice(gpa);
}

fn sameShape(a: *const structure.Structure, b: *const structure.Structure) bool {
    if (a.chains.len != b.chains.len) return false;
    for (a.chains, b.chains) |x, y| {
        if (x.residues.len != y.residues.len) return false;
    }
    return true;
}

fn radiusOf(view: orient.View, points: []const vec.Vec3, pad: f32) f32 {
    var far: f32 = 0;
    for (points) |p| far = @max(far, vec.distance(p, view.center));
    return far + pad;
}

/// Where a point of the structure lies in the space of the picture's
/// view (that of `solidOf`'s mesh), before it is scaled and placed.
pub fn pictured(loaded: *const Loaded, options: Options, point: vec.Vec3) vec.Vec3 {
    return turned(loaded.view, turnOf(options)).apply(point);
}

/// The turn the picture is drawn with: `options.turn`, then the mirror.
pub fn turnOf(options: Options) vec.Mat3 {
    return mirroredIf(options.turn, options.mirror);
}

/// `turn` with the picture's x axis reversed when `mirror` is set.
pub fn mirroredIf(turn: vec.Mat3, mirror: bool) vec.Mat3 {
    if (!mirror) return turn;
    return .{ vec.scale(turn[0], -1), turn[1], turn[2] };
}

fn turned(view: orient.View, turn: vec.Mat3) orient.View {
    var out = view;
    for (0..3) |i| {
        for (0..3) |j| {
            out.rotation[i][j] = turn[i][0] * view.rotation[0][j] + turn[i][1] * view.rotation[1][j] + turn[i][2] * view.rotation[2][j];
        }
    }
    return out;
}

/// The rotation that turns the picture by `degrees` about its x axis, then
/// its y axis, then its z axis (the one pointing at the reader).
pub fn turnFromDegrees(degrees: [3]f32) vec.Mat3 {
    var m = vec.identity;
    for (0..3) |axis| {
        const angle = std.math.degreesToRadians(degrees[axis]);
        const c = @cos(angle);
        const s = @sin(angle);
        const r: vec.Mat3 = switch (axis) {
            0 => .{ .{ 1, 0, 0 }, .{ 0, c, -s }, .{ 0, s, c } },
            1 => .{ .{ c, 0, s }, .{ 0, 1, 0 }, .{ -s, 0, c } },
            else => .{ .{ c, -s, 0 }, .{ s, c, 0 }, .{ 0, 0, 1 } },
        };
        var product: vec.Mat3 = undefined;
        for (0..3) |i| {
            for (0..3) |j| product[i][j] = r[i][0] * m[0][j] + r[i][1] * m[1][j] + r[i][2] * m[2][j];
        }
        m = product;
    }
    return m;
}

pub const Image = struct {
    width: u32,
    height: u32,
    /// Straight-alpha RGBA.
    rgba: []u8,
    style: style.Style,
    look: style.Look,
    /// Pixels per Angstrom.
    scale: f32 = 0,
    /// Where view-space (0, 0) lies on the picture, in its pixels: (x, y)
    /// of the view is drawn at (`origin[0] + x * scale`, `origin[1] - y *
    /// scale`).
    origin: [2]f32 = .{ 0, 0 },
    /// The pixels the shapes drawn cover, without their outline and
    /// shadow: left, top, right and bottom, the last two past the end;
    /// `null` where nothing is drawn.
    body: ?[4]u32 = null,
    /// The spacing in Angstroms of the grid the surface was sampled on: 0
    /// for none, `surface.fine`, or more for a large scene (`surface.build`).
    surface_spacing: f32 = 0,
    /// The colour of the letters drawn over the picture and of their rim,
    /// whose blends a palette keeps (`quantize.reduceAlong`).
    lettering: ?[2]style.Rgb = null,
    /// Pixels to the inch, recorded in the PNG (`Options.dpi`).
    dpi: ?f32 = null,
    /// How near what is drawn is and which way it faces, with
    /// `Options.keep_relief`.
    relief: ?Relief = null,

    pub fn deinit(self: *Image, gpa: std.mem.Allocator) void {
        gpa.free(self.rgba);
        if (self.relief) |*relief| relief.deinit(gpa);
    }
};

/// The squares a picture in `look` is made of: large ones in the `pixel`
/// look, else its pixels.
fn gridOfLook(options: Options, look: style.Look) pixel_look.Grid {
    if (look != .pixel and look != .knit) return .plain(options.width, options.height);
    const aspect = std.math.clamp(options.pixel_aspect, pixel_look.aspect_range[0], pixel_look.aspect_range[1]);
    if (look == .knit) return knit.gridOf(options.width, options.height, options.pixel_columns, aspect);
    return .init(options.width, options.height, options.pixel_columns, aspect);
}

/// How a chemical component is drawn: as spheres, as sticks alone, or as
/// balls and sticks for every other style asked for.
fn compoundStyle(asked: style.Style) style.Style {
    return switch (asked) {
        .atoms, .sticks => asked,
        else => .balls,
    };
}

fn resolveLook(requested: style.Look, chosen: style.Style, is_compound: bool) style.Look {
    return switch (requested) {
        .auto => if (chosen == .atoms or chosen == .residues) (if (is_compound) .toon else .flat) else .toon,
        else => |given| given,
    };
}

/// What `loaded` covers of the view plane, in the view's own coordinates:
/// what a picture of it is fitted to.
pub fn extent(loaded: *const Loaded, options: Options) solid.Box {
    const view = turned(loaded.view, turnOf(options));
    return switch (loaded.subject) {
        .entry => |*model| solid.extent(framedModel(loaded, options), view, framedStyle(options, solid.resolveStyle(model, options.draw.style)), framed(options), options.snug or snugOf(options)),
        .compound => |*c| solid.compoundExtent(c, view, compoundStyle(options.draw.style), framed(options).ligand_scale, if (options.trim) 0 else solid.least_compound),
    };
}

/// The entry the picture is fitted to: the one drawn, or with `keep_frame`
/// the one the frame is taken from (`Loaded.framing`).
fn framedModel(loaded: *const Loaded, options: Options) *const structure.Structure {
    return if (options.keep_frame) loaded.framing() else &loaded.subject.entry;
}

/// What `loaded` draws covers of the view plane: `extent` without
/// `keep_frame`, `steady` and `box`, whatever the picture is fitted to.
pub fn drawnExtent(loaded: *const Loaded, options: Options) solid.Box {
    var own = options;
    own.keep_frame = false;
    return extent(loaded, own);
}

/// The style the picture is fitted to: the one drawn, or with
/// `keep_frame` the surface, which reaches past every atom in any style.
fn framedStyle(options: Options, chosen: style.Style) style.Style {
    return if (options.keep_frame) .surface else chosen;
}

/// What the picture is fitted to: what is drawn, or with `keep_frame` all
/// there is.
fn framed(options: Options) style.Options {
    var draw = options.draw;
    if (options.keep_frame) {
        draw.chain_styles = &.{};
        draw.style_where = &.{};
        draw.hide = &.{};
        draw.ligand_scale = 1;
        if (draw.ligands == .none) draw.ligands = .auto;
        // Which waters are read is a choice of what to show, too.
        draw.unframed_waters = true;
    }
    return draw;
}

/// Where the view plane lies on the picture: view-space (x, y) is drawn at
/// (`origin_x + x * scale`, `origin_y - y * scale`), in samples: `ss` to
/// a pixel of the picture as it is drawn (for the `pixel` look, to one of
/// its large pixels).
const Placement = struct { scale: f32, origin_x: f32, origin_y: f32, cell: f32 };

/// The outline's width in pixels: the one asked for, else the look's own.
/// The pixel look has one width, or none.
fn outlineFor(options: Options, look: style.Look) f32 {
    const own = paint.outlineOf(look);
    if (look == .pixel) return if (options.outline == null or options.outline.? > 0) own else 0;
    const grow: f32 = if (options.scale_lines) @as(f32, @floatFromInt(options.width)) / 800 else 1;
    return (options.outline orelse own) * grow;
}

/// The width of a character of the `ascii` look in pixels: with
/// `scale_lines` that of a picture 800 pixels wide widened as the outline
/// is.
fn asciiCellFor(options: Options) f32 {
    const grow: f32 = if (options.scale_lines) @as(f32, @floatFromInt(options.width)) / 800 else 1;
    return options.ascii_cell * grow;
}

/// The cell of the dot screen of `comic` in pixels: the one asked for, with
/// `scale_lines` that of a picture 800 pixels wide widened as the outline
/// is, else (`null`) the look's own. The three differ where the picture is
/// not as wide as was asked for (`trim`), or too small for the look's own.
fn dotCellFor(options: Options) ?f32 {
    if (options.dot_cell) |given| return given;
    return if (options.scale_lines) paint.dot_cell_share * @as(f32, @floatFromInt(options.width)) else null;
}

/// The spacing of the lines of `hatch` in pixels, as `dotCellFor` finds
/// the cell of the dots of `comic`.
fn hatchGapFor(options: Options) ?f32 {
    if (options.hatch_gap) |given| return given;
    return if (options.scale_lines) paint.hatch_gap_share * @as(f32, @floatFromInt(options.width)) else null;
}

/// The empty margin on every side, in pixels: the one given, else 20, and
/// less in a picture whose shorter side is under 400, a twentieth of it, so
/// that a small picture is not mostly margin. `trim` makes the picture as
/// large as what is drawn, and keeps the 20.
pub fn marginOf(options: Options) f32 {
    if (options.margin) |given| return given;
    if (options.trim) return 20;
    return @min(20, @as(f32, @floatFromInt(@min(options.width, options.height))) / 20);
}

/// Room left around what is drawn, in pixels of the picture, as two parts:
/// one that does not depend on the picture's width and the share of the
/// width that does.
fn roomOf(options: Options, look: style.Look, cell: f32) [2]f32 {
    const shadow = options.shadow and look != .pixel and look != .knit and look != .ascii;
    // A kept frame leaves the same room in every look, with a shadow or
    // without, and its lines to the margin: pictures in it lie one over
    // another.
    const fixed = options.steady or options.keep_frame;
    var share: f32 = 0;
    if (shadow or fixed) share += 0.02;
    // The sticker's border is as wide as the shadow's blur and a quarter.
    if (((options.room_of orelse look) == .sticker or options.keep_frame) and !options.steady) share += 0.016;
    // A biscuit is larger than what is drawn on it.
    if (look == .gingerbread and !options.steady) share += biscuit.reach;
    const outline_room: f32 = if (fixed) 0 else outlineFor(options, look);
    return .{ marginOf(options) / cell + outline_room, share };
}

/// `options` with the width and height that `trim` asks for: those of
/// what is drawn at the picture's scale, with its margin, and never more
/// than the ones given. Without `trim` they are returned as they are.
pub fn sized(loaded: *const Loaded, given: Options) Options {
    if (!given.trim) return given;
    const options = centered(std.heap.page_allocator, loaded, given) catch given;
    const trimmed = trimmedOf(loaded, options) orelse return options;
    var out = options;
    out.margin = options.trim_margin orelse marginOf(options);
    out.width = @min(options.width, trimmed.width);
    out.height = @min(options.height, trimmed.height);
    if (trimmed.cropped) |cropped| {
        out.width = cropped.width;
        out.height = cropped.height;
        out.center = cropped.middle;
        out.pan = .{ 0, 0 };
    }
    // Keep the scale found for the larger picture, and its lines. The
    // zoom is in that scale already.
    out.scale = trimmed.scale;
    out.zoom = 1;
    out.snug = snugOf(options);
    const look = trimmed.look;
    if (options.scale_lines) {
        out.outline = outlineFor(options, look);
        out.dot_cell = dotCellFor(options);
        out.hatch_gap = hatchGapFor(options);
        out.ascii_cell = asciiCellFor(options);
        out.scale_lines = false;
    }
    out.trim = false;
    return out;
}

/// Whether `trim` cuts closely to the atoms: where the frame is that of what
/// is drawn.
fn snugOf(options: Options) bool {
    return options.trim and !options.keep_frame;
}

/// The size, in pixels, of what `trim` makes of `options`, before the
/// width and height given cut it down; `null` without `trim`.
pub const Trimmed = struct {
    width: u32,
    height: u32,
    scale: f32,
    look: style.Look,
    /// Where the options say what lies in the middle of the picture, or move
    /// it (`center`, `camera`, `pan`): the part of that picture that is
    /// left, and what is in the middle of it, in the structure's
    /// coordinates.
    cropped: ?struct { width: u32, height: u32, middle: vec.Vec3 } = null,
};

pub fn trimmedOf(loaded: *const Loaded, given: Options) ?Trimmed {
    if (!given.trim) return null;
    var options = centered(std.heap.page_allocator, loaded, given) catch given;
    options.margin = given.trim_margin orelse marginOf(given);
    const view = turned(loaded.view, turnOf(options));
    const is_compound = loaded.subject == .compound;
    const chosen: style.Style = switch (loaded.subject) {
        .entry => |*model| solid.resolveStyle(model, options.draw.style),
        .compound => compoundStyle(options.draw.style),
    };
    const look = resolveLook(options.draw.look, chosen, is_compound);
    if (look == .pixel or look == .knit) return null;
    const placed = place(loaded, options, view, chosen, look, 1);
    // Cut to what is drawn, however small: the least a component is fitted to
    // is for its scale, which is found.
    options.snug = snugOf(given);
    const box = boxOf(loaded, options, view, chosen, 0);
    const room = roomOf(options, look, 1);
    // The room's share of the width is of the new width: solve for it.
    const wide = ((box.max[0] - box.min[0]) * placed.scale + 2 * room[0]) / (1 - 2 * room[1]);
    const high = (box.max[1] - box.min[1]) * placed.scale + 2 * (room[0] + room[1] * wide);
    // A picture fitted to its width comes out as wide as that, give or take
    // the rounding of floats, which must not make it a pixel wider.
    const slack = 0.01;
    const whole = struct {
        fn f(pixels: f32) u32 {
            return @max(@as(u32, @intFromFloat(@min(@ceil(pixels - slack), 1e9))), 1);
        }
    }.f;
    var out: Trimmed = .{ .width = whole(wide), .height = whole(high), .scale = placed.scale, .look = look };
    const moved = options.pan[0] != 0 or options.pan[1] != 0;
    if (options.center == null and options.camera == null and !moved) return out;

    // The picture as it is without `trim`, less what is empty of it.
    const pad = room[0] + room[1] * wide;
    const size = [2]f32{ @floatFromInt(options.width), @floatFromInt(options.height) };
    const from = [2]f32{ placed.origin_x + box.min[0] * placed.scale - pad, placed.origin_y - box.max[1] * placed.scale - pad };
    const to = [2]f32{ placed.origin_x + box.max[0] * placed.scale + pad, placed.origin_y - box.min[1] * placed.scale + pad };
    var left: [2]f32 = undefined;
    var middle: [2]f32 = undefined;
    var needs: [2]f32 = undefined;
    for (0..2) |k| {
        const a = @max(from[k], 0);
        const b = @min(to[k], size[k]);
        // Nothing of it is in the picture: there is nothing to cut it to.
        if (b - a <= 2 * pad) return null;
        left[k] = b - a;
        middle[k] = 0.5 * (a + b);
        // As large as would hold it all with the same point in the middle,
        // or moved as far.
        const at = 0.5 + options.pan[k];
        const still = at * size[k];
        needs[k] = if (at > 0 and at < 1) @max((still - from[k]) / at, (to[k] - still) / (1 - at)) else to[k] - from[k];
    }
    // A fitted scale would grow with the picture, so no size is said for it.
    const fixed = options.scale != null or options.camera != null;
    out.width = whole(if (fixed) needs[0] else left[0]);
    out.height = whole(if (fixed) needs[1] else left[1]);
    const x = (middle[0] - placed.origin_x) / placed.scale;
    const y = (placed.origin_y - middle[1]) / placed.scale;
    const across = vec.add(vec.scale(view.rotation[0], x), vec.scale(view.rotation[1], y));
    out.cropped = .{
        .width = @min(whole(left[0]), options.width),
        .height = @min(whole(left[1]), options.height),
        .middle = vec.add(view.center, across),
    };
    return out;
}

test "a trimmed picture of a camera is the camera's picture without what is empty" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const base: Options = .{ .width = 420, .height = 360, .shadow = false, .outline = 0, .colors = 0, .supersample = 1, .trim_margin = 7 };
    var all: [4]Options = @splat(base);
    all[0].camera = .{ .center = .{ -6, 5, 1 }, .rotation = vec.identity, .scale = 9 };
    all[1].pan = .{ 0.2, -0.1 };
    all[1].scale = 9;
    all[2].center = .{ 5, 1, 0 };
    all[2].scale = 9;
    // Nearer than all of it fits.
    all[3].camera = .{ .center = .{ -2, 1, 0 }, .rotation = vec.identity, .scale = 60 };
    for (all, 0..) |given, i| {
        errdefer std.debug.print("case {d}\n", .{i});
        var options = given;
        // Without `trim` the margin is the picture's own, for a fitted scale.
        options.margin = 7;
        var usual = try rasterize(gpa, &loaded, options);
        defer usual.deinit(gpa);
        options.trim = true;
        const fitted = sized(&loaded, options);
        var trimmed = try rasterize(gpa, &loaded, fitted);
        defer trimmed.deinit(gpa);
        try std.testing.expectApproxEqRel(usual.scale, trimmed.scale, 1e-4);
        const before = usual.body orelse return error.NothingDrawn;
        const after = trimmed.body orelse return error.NothingDrawn;
        // As much of it is there, and where all of it is, no more round it
        // than the room of a ribbon.
        for (0..2) |k| {
            const was: f32 = @floatFromInt(before[k + 2] - before[k]);
            const is: f32 = @floatFromInt(after[k + 2] - after[k]);
            try std.testing.expectApproxEqAbs(was, is, 2);
            const sides = [2]f32{ @floatFromInt(after[k]), @floatFromInt((if (k == 0) trimmed.width else trimmed.height) - after[k + 2]) };
            if (i < 3) for (sides) |empty| try std.testing.expect(empty <= 9 + 2.1 * trimmed.scale);
        }
        if (i < 3) try std.testing.expect(trimmed.width < usual.width and trimmed.height < usual.height);
    }
    // One that shows nothing stays as large as it is.
    var away = base;
    away.trim = true;
    away.camera = .{ .center = .{ 500, 0, 0 }, .rotation = vec.identity, .scale = 9 };
    try std.testing.expectEqual(@as(u32, 420), sized(&loaded, away).width);
}

/// Pixels per Angstrom of the picture `options` draw of `loaded`, without
/// `zoom` and before `trim` cuts it down: the scale that fits it to its
/// width and height, or the one given (`Options.scale`). Pictures given
/// the least of their fitted scales share one and each still fits.
pub fn fittedScale(loaded: *const Loaded, given: Options) f32 {
    var options = given;
    options.zoom = 1;
    if (options.trim) options.margin = given.trim_margin orelse marginOf(given);
    const view = turned(loaded.view, turnOf(options));
    const chosen: style.Style = switch (loaded.subject) {
        .entry => |*model| solid.resolveStyle(model, options.draw.style),
        .compound => compoundStyle(options.draw.style),
    };
    const look = resolveLook(options.draw.look, chosen, loaded.subject == .compound);
    const placed = place(loaded, options, view, chosen, look, 1);
    return placed.scale * placed.cell;
}

/// What the picture is fitted to, at least `least` Angstroms each way for a
/// chemical component.
fn boxOf(loaded: *const Loaded, options: Options, view: orient.View, chosen: style.Style, least: f32) solid.Box {
    var box: solid.Box = switch (loaded.subject) {
        .entry => solid.extent(framedModel(loaded, options), view, framedStyle(options, chosen), framed(options), options.snug),
        .compound => |*c| solid.compoundExtent(c, view, chosen, framed(options).ligand_scale, least),
    };
    if (options.steady) box = .{ .min = .{ -loaded.radius, -loaded.radius }, .max = .{ loaded.radius, loaded.radius } };
    if (options.box) |given| box = given;
    return box;
}

fn place(loaded: *const Loaded, options: Options, view: orient.View, chosen: style.Style, look: style.Look, ss: u32) Placement {
    const grid = gridOfLook(options, look);
    const cell = grid.wide;
    const width = grid.columns;
    const w: f32 = @floatFromInt(width * ss);
    // Squares that are not square are samples of a picture that is.
    const h: f32 = if (grid.even) @as(f32, @floatFromInt(options.height)) / cell * @as(f32, @floatFromInt(ss)) else @floatFromInt(grid.rows * ss);
    const box = boxOf(loaded, options, view, chosen, solid.least_compound);
    // Leave room for the outline and the drop shadow. A steady picture
    // keeps the shadow's room and leaves the outline to the margin, whatever
    // is drawn: its scale must not change as the outline, the shadow or the
    // look does.
    const room = roomOf(options, look, cell);
    const margin = (room[0] + room[1] * @as(f32, @floatFromInt(width))) * @as(f32, @floatFromInt(ss));
    const extent_x = @max(box.max[0] - box.min[0], 1e-3);
    const extent_y = @max(box.max[1] - box.min[1], 1e-3);
    var out: Placement = .{ .scale = @min(@max(w - 2 * margin, 1) / extent_x, @max(h - 2 * margin, 1) / extent_y), .origin_x = 0, .origin_y = 0, .cell = cell };
    if (options.scale orelse if (options.camera) |camera| camera.scale else null) |asked| out.scale = asked * @as(f32, @floatFromInt(ss)) / cell;
    out.origin_x = 0.5 * w - 0.5 * (box.min[0] + box.max[0]) * out.scale;
    out.origin_y = 0.5 * h + 0.5 * (box.min[1] + box.max[1]) * out.scale;
    if (options.zoom != 1) {
        const zoom = std.math.clamp(options.zoom, 0.05, 50);
        out.origin_x = 0.5 * w + (out.origin_x - 0.5 * w) * zoom;
        out.origin_y = 0.5 * h + (out.origin_y - 0.5 * h) * zoom;
        out.scale *= zoom;
    }
    if (options.center orelse if (options.camera) |camera| camera.center else null) |at| {
        const p = view.apply(at);
        out.origin_x = 0.5 * w - p[0] * out.scale;
        out.origin_y = 0.5 * h + p[1] * out.scale;
    }
    out.origin_x += options.pan[0] * w;
    out.origin_y += options.pan[1] * h;
    return out;
}

/// `options` with `center` found from `center_on`: the mean of the
/// positions of the atoms it selects, where it selects any. What a
/// spotlight leaves out fades to the background asked for.
pub fn centered(gpa: std.mem.Allocator, loaded: *const Loaded, given: Options) std.mem.Allocator.Error!Options {
    var options = given;
    if (options.draw.spotlight.ground == null) options.draw.spotlight.ground = options.background;
    if (options.center_on.len == 0 or options.center != null) return options;
    const model = switch (loaded.subject) {
        .entry => |*model| model,
        .compound => return options,
    };
    var arena: std.heap.ArenaAllocator = .init(gpa);
    defer arena.deinit();
    const chosen = try select.lenientAtoms(arena.allocator(), model, options.center_on, options.draw.chain_ids);
    var sum: vec.Vec3 = .{ 0, 0, 0 };
    var count: f32 = 0;
    for (model.atoms, chosen) |atom, picked| {
        if (!picked) continue;
        sum = vec.add(sum, atom.pos);
        count += 1;
    }
    if (count == 0) return options;
    var out = options;
    out.center = vec.scale(sum, 1 / count);
    return out;
}

/// What is under a point of the picture.
pub const Picked = struct {
    /// Index into the entry's atoms; pass it as `style.Options.mark`.
    atom: u32,
    hetero: bool,
    /// Component id, such as `ASN` or `HEM`.
    component: []const u8,
    /// `auth_seq_id`, or `label_seq_id` where there is none.
    number: i32,
    /// The insertion code that goes with it (`structure.Atom.insertion`).
    insertion: u8 = ' ',
    /// The chain's id, of the kind `options.draw.chain_ids` asks for.
    chain: []const u8,
    /// Where in the picture the residue or group is, in pixels, and the
    /// radius of a circle around it.
    at: [2]f32 = .{ 0, 0 },
    reach: f32 = 0,
};

/// The residue or hetero group drawn at pixel (`x`, `y`) of the picture
/// `options` describes, or `null` where nothing is drawn within a few
/// pixels. It is the one that is seen there: the geometry of the picture
/// is asked what surface lies under the point, and the atom nearest that
/// spot of the surface says whose it is. So what lies in front hides what
/// is behind it, and a gap shows what is behind. Chemical components have
/// nothing to pick.
pub fn pick(gpa: std.mem.Allocator, loaded: *const Loaded, options: Options, x: f32, y: f32) ?Picked {
    if (loaded.subject != .entry) return null;
    var made = solidOf(gpa, loaded, options) catch return null;
    defer made.deinit();
    return pickOn(loaded, options, &made.mesh, options.turn, x, y);
}

/// `pick` with geometry that is already made: `geometry` is the mesh of
/// `solidOf` for these options, apart from their turn, which was
/// `made_turn` then.
pub fn pickOn(loaded: *const Loaded, options: Options, geometry: *const mesh.Mesh, made_turn: vec.Mat3, x: f32, y: f32) ?Picked {
    const model = switch (loaded.subject) {
        .entry => |*entry| entry,
        .compound => return null,
    };
    const view = turned(loaded.view, turnOf(options));
    const chosen = solid.resolveStyle(model, options.draw.style);
    const placed = place(loaded, options, view, chosen, resolveLook(options.draw.look, chosen, false), 1);
    const cell = placed.cell;
    // A point of the mesh is the point of the picture turned back by the
    // turn of now and on by the turn the mesh was made with, each with the
    // mirror (its own inverse) where there is one.
    const made = mirroredIf(made_turn, options.mirror);
    const now = turnOf(options);
    var back: vec.Mat3 = undefined;
    for (0..3) |i| {
        for (0..3) |j| {
            back[i][j] = made[i][0] * now[j][0] + made[i][1] * now[j][1] + made[i][2] * now[j][2];
        }
    }
    const toward = vec.apply(back, .{ 0, 0, 1 });
    // The point itself, then a ring around it: a thin stick is easy to miss.
    const near = 3 / placed.scale;
    const offsets = [_][2]f32{ .{ 0, 0 }, .{ near, 0 }, .{ -near, 0 }, .{ 0, near }, .{ 0, -near } };
    const spot: vec.Vec3 = for (offsets) |offset| {
        const vx = (x / cell - placed.origin_x) / placed.scale + offset[0];
        const vy = (placed.origin_y - y / cell) / placed.scale + offset[1];
        if (geometry.farthest(vec.apply(back, .{ vx, vy, 0 }), toward)) |depth| break .{ vx, vy, depth };
    } else return null;

    var best: ?usize = null;
    var best_d: f32 = 6 * 6;
    // Residues hidden in a style of their own are not picked; without the
    // memory to find them, they are.
    var arena_state = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena_state.deinit();
    const own: ?scene.Passes = if (options.draw.byResidue())
        scene.Passes.init(arena_state.allocator(), model, options.draw, chosen) catch null
    else
        null;
    for (model.atoms, 0..) |atom, index| {
        if (atom.hetero and options.draw.ligands == .none and chosen != .atoms) continue;
        if (own) |passes| {
            if (passes.hides(model, index)) continue;
        } else if (!atom.hetero and options.draw.chain_styles.len > 0 and
            options.draw.chainStyle(model.chainId(atom.chain, options.draw.chain_ids), model.copyOf(atom.chain), chosen) == null) continue;
        const d = vec.sub(view.apply(atom.pos), spot);
        const distance = vec.dot(d, d);
        if (distance < best_d) {
            best_d = distance;
            best = index;
        }
    }
    const index = best orelse return null;
    const atom = model.atoms[index];

    // The circle: around the whole group where its atoms are drawn, around
    // the residue's place in the chain where the chain is a ribbon.
    var first = index;
    while (first > 0 and model.atoms[first - 1].group == atom.group) first -= 1;
    var end = index + 1;
    while (end < model.atoms.len and model.atoms[end].group == atom.group) end += 1;
    const whole = atom.hetero or chosen == .atoms;
    var center: vec.Vec3 = .{ 0, 0, 0 };
    var backbone: ?vec.Vec3 = null;
    for (model.atoms[first..end]) |a| {
        const p = view.apply(a.pos);
        center = vec.add(center, p);
        if (a.name_key == structure.nameKey("CA") or a.name_key == structure.nameKey("P")) backbone = p;
    }
    center = vec.scale(center, 1 / @as(f32, @floatFromInt(end - first)));
    if (!whole) center = backbone orelse center;
    var spread: f32 = 0;
    if (whole) {
        for (model.atoms[first..end]) |a| {
            const d = vec.sub(view.apply(a.pos), center);
            spread = @max(spread, @sqrt(d[0] * d[0] + d[1] * d[1]));
        }
    }
    return .{
        .atom = @intCast(index),
        .hetero = atom.hetero,
        .component = model.componentId(atom.comp_key),
        .number = atom.number,
        .insertion = atom.insertion,
        .chain = model.chainId(atom.chain, options.draw.chain_ids),
        .at = .{ (placed.origin_x + center[0] * placed.scale) * cell, (placed.origin_y - center[1] * placed.scale) * cell },
        .reach = @max((spread + 2.2) * placed.scale * cell, 10),
    };
}

/// The solid geometry of `loaded` and what a picture of it needs besides.
pub const Solid = struct {
    mesh: mesh.Mesh,
    style: style.Style,
    look: style.Look,
    /// Radius of the sphere around the subject that a steady picture is
    /// fitted to.
    radius: f32,

    pub fn deinit(self: *Solid) void {
        self.mesh.deinit();
    }
};

/// The geometry `rasterize` would draw with these options, in the space of
/// their view, for something else to draw.
pub fn solidOf(gpa: std.mem.Allocator, loaded: *const Loaded, options: Options) std.mem.Allocator.Error!Solid {
    const view = turned(loaded.view, turnOf(options));
    const is_compound = loaded.subject == .compound;
    const chosen: style.Style = switch (loaded.subject) {
        .entry => |*model| solid.resolveStyle(model, options.draw.style),
        .compound => compoundStyle(options.draw.style),
    };
    var out: Solid = .{
        .mesh = mesh.Mesh.init(gpa),
        .style = chosen,
        .look = resolveLook(options.draw.look, chosen, is_compound),
        .radius = loaded.radius,
    };
    errdefer out.deinit();
    var target = raster.Target.recording(&out.mesh);
    // With glass, each of its pictures in a layer of its own, in order.
    if (options.see_through != null) {
        var arena_state: std.heap.ArenaAllocator = .init(gpa);
        defer arena_state.deinit();
        if (try glassOf(arena_state.allocator(), loaded, options)) |layers| {
            const model = &loaded.subject.entry;
            const pictures = [_]struct { mesh.Layer, ?Options }{
                .{ .under, layers.below },
                .{ .glass, layers.above },
                .{ .over, layers.lifts[0] },
                .{ .over, layers.lifts[1] },
            };
            for (pictures) |picture| {
                const layer, const drawn = picture;
                out.mesh.layer = layer;
                _ = try solid.draw(gpa, &target, model, view, (drawn orelse continue).draw);
            }
            out.mesh.layer = .whole;
            if (out.mesh.failed) return error.OutOfMemory;
            return out;
        }
    }
    var draw_options = options.draw;
    draw_options.style = chosen;
    switch (loaded.subject) {
        .entry => |*model| _ = try solid.draw(gpa, &target, model, view, draw_options),
        .compound => |*c| try solid.drawCompound(gpa, &target, c, view, draw_options),
    }
    if (out.mesh.failed) return error.OutOfMemory;
    return out;
}

/// Places `loaded` in `target`, which has `ss` samples to a pixel, as a
/// picture of `options` in `look` has it, and draws its solid geometry
/// there. Returns the style drawn.
fn drawSolid(gpa: std.mem.Allocator, loaded: *const Loaded, target: *raster.Target, options: Options, view: orient.View, look: style.Look, ss: u32) std.mem.Allocator.Error!style.Style {
    const chosen: style.Style = switch (loaded.subject) {
        .entry => |*model| solid.resolveStyle(model, options.draw.style),
        .compound => compoundStyle(options.draw.style),
    };
    const placed = place(loaded, options, view, chosen, look, ss);
    target.scale = placed.scale;
    target.origin_x = placed.origin_x;
    target.origin_y = placed.origin_y;
    var draw_options = options.draw;
    draw_options.style = chosen;
    switch (loaded.subject) {
        .entry => |*model| _ = try solid.draw(gpa, target, model, view, draw_options),
        .compound => |*c| try solid.drawCompound(gpa, target, c, view, draw_options),
    }
    return chosen;
}

/// The pictures `--see-through` lays over one another: what is under the
/// glass, the glass, and what is drawn over it. `rasterize` paints each
/// and lays them together; `solidOf` keeps the geometry of each apart for
/// the viewer's moving view.
const Glass = struct {
    /// How opaque the glass is, 0 to 1.
    opacity: f32,
    /// The options all of the pictures start from, framed alike.
    one: Options,
    /// What is under the glass: the chains of the surface in the style of
    /// `within`, and every other chain as it is.
    below: Options,
    /// The glass: the surface of the chains not kept solid.
    above: Options,
    /// Over the glass: the ligands once more, alone, then the residues
    /// `over` names, in `over_style`; laid together by depth.
    lifts: [2]?Options,
    /// Whether the look is the sticker, whose border is the glass's alone.
    sticker: bool,
};

/// The pictures of `options`' `see_through`, or `null` where it draws no
/// glass: it is not given, the subject is a compound, or nothing is drawn
/// as a surface.
fn glassOf(arena: std.mem.Allocator, loaded: *const Loaded, options: Options) std.mem.Allocator.Error!?Glass {
    const opacity = std.math.clamp(options.see_through orelse return null, 0, 1);
    const model = switch (loaded.subject) {
        .entry => |*model| model,
        .compound => return null,
    };
    const chosen = solid.resolveStyle(model, options.draw.style);

    // Two pictures in one frame: the surface alone, and all the rest with
    // the surface's chains hidden or in the style asked for within it.
    const given = options.draw.chain_styles;
    const under = try arena.alloc(style.ChainStyle, model.chains.len + given.len);
    const over = try arena.alloc(style.ChainStyle, model.chains.len + 1);
    const alone = try arena.alloc(style.ChainStyle, model.chains.len + given.len);
    const lifted = try arena.alloc(style.ChainStyle, model.chains.len + given.len);
    const tinted = try arena.alloc(style.ChainColor, model.chains.len);
    var any = false;
    const copied = model.copyCount() > 1;
    for (model.chains, 0..) |chain, i| {
        const plain = chain.id(options.draw.chain_ids);
        const copy = model.copyOf(chain.ordinal);
        const own = options.draw.chainStyle(plain, copy, chosen);
        const kept_solid = for (options.solid) |one| {
            if (style.chainMatch(one, plain, copy) != .none) break true;
        } else false;
        // In an assembly each copy of a chain is named apart.
        const id = if (copied) try std.fmt.allocPrint(arena, "{s}#{d}", .{ plain, copy }) else plain;
        const is_surface = own != null and own.? == .surface and !kept_solid;
        any = any or is_surface;
        under[i] = if (is_surface)
            .{ .asym = id, .style = options.within, .ligands = true }
        else
            .{ .asym = id, .style = own, .ligands = !options.draw.hidesLigandsOf(plain, copy) };
        over[i] = .{ .asym = id, .style = if (is_surface) .surface else null };
        alone[i] = .{ .asym = id, .style = null, .ligands = !options.draw.hidesLigandsOf(plain, copy) };
        lifted[i] = .{ .asym = id, .style = if (own == null) null else options.over_style, .ligands = alone[i].ligands };
        tinted[i] = .{ .asym = id, .rgb = options.glass orelse .{ 0, 0, 0 } };
    }
    // Residues drawn as a surface in a chain of another style.
    for (options.draw.style_where) |one| any = any or (one.style != null and one.style.? == .surface);
    if (!any) return null;
    @memcpy(under[model.chains.len..], given);
    @memcpy(alone[model.chains.len..], given);
    @memcpy(lifted[model.chains.len..], given);
    over[model.chains.len] = .{ .asym = "*", .style = null };

    var one = options;
    one.box = boxOf(loaded, options, turned(loaded.view, turnOf(options)), chosen, solid.least_compound);
    one.see_through = null;
    // The finished picture is held to the colours, not each of these.
    one.pixel_colors = &.{};
    one.far = if (options.transparent) null else options.background;
    one.draw.style = chosen;
    one.draw.layer_within = options.within;
    one.draw.layer_solid = options.solid;
    var below = one;
    below.draw.chain_styles = under;
    below.draw.layer = .under;
    below.shadowless = true;
    var above = one;
    above.draw.chain_styles = over;
    above.draw.layer = .over;
    above.draw.ligands = .none;
    above.draw.sticks = "";
    above.transparent = true;
    above.background = null;
    const shade = std.math.clamp(options.glass_shade, 0, 1);
    above.contrast *= shade;
    above.gloss *= shade;
    above.occlusion *= shade;
    above.fog *= shade;
    if (options.glass_ink) |rgb| above.ink = rgb;
    if (options.glass != null) {
        above.draw.chain_colors = tinted;
        above.draw.paints = &.{};
        above.draw.one_surface = true;
    }

    // A sticker has one border, around everything: the surface's. What
    // is under it is drawn without one.
    const sticker = resolveLook(options.draw.look, chosen, false) == .sticker;
    if (sticker) {
        below.background = null;
        below.outline = outlineFor(options, .sticker);
        below.scale_lines = false;
        below.draw.look = .toon;
        below.room_of = .sticker;
    }

    // The ligands once more, alone, over the glass, then the residues
    // `over` names, in a style, a scale and a colour of their own.
    var lifts: [2]?Options = .{ null, null };
    if (options.ligands_over and options.draw.ligands != .none) {
        var last = one;
        last.draw.chain_styles = alone;
        last.draw.layer = .bare;
        lifts[0] = last;
    }
    if (options.over.len > 0) {
        var last = one;
        last.draw.chain_styles = lifted;
        last.draw.layer = .lifted;
        last.draw.layer_over = options.over_style;
        if (options.over_style.atomic()) {
            last.draw.only = options.over;
        } else {
            // A cartoon ends where the selection does, as it does where
            // residues are hidden.
            const hide = try arena.alloc(style.Hide, options.draw.hide.len + 1);
            @memcpy(hide[0..options.draw.hide.len], options.draw.hide);
            hide[options.draw.hide.len] = .{ .selection = try std.fmt.allocPrint(arena, "~({s})", .{options.over}) };
            last.draw.hide = hide;
            last.draw.backbone_scale = options.over_scale;
        }
        last.draw.ligand_scale = options.over_scale;
        last.draw.stick_scale = options.over_scale;
        last.draw.one_color = options.over_color;
        lifts[1] = last;
    }
    for (&lifts) |*lift| {
        const last = &(lift.* orelse continue);
        last.transparent = true;
        last.background = null;
        last.shadowless = true;
        if (sticker) {
            last.outline = below.outline;
            last.scale_lines = false;
            last.draw.look = .toon;
            last.room_of = .sticker;
        }
    }
    return .{ .opacity = opacity, .one = one, .below = below, .above = above, .lifts = lifts, .sticker = sticker };
}

/// Draws `loaded` as pixels.
pub fn rasterize(gpa: std.mem.Allocator, loaded: *const Loaded, options: Options) std.mem.Allocator.Error!Image {
    // Characters have no glass to see through.
    if (options.see_through == null or options.draw.look == .ascii or options.draw.look.isWhole()) return rasterizeOnce(gpa, loaded, options);
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const layers = try glassOf(arena_state.allocator(), loaded, options) orelse return rasterizeOnce(gpa, loaded, options);
    const opacity = layers.opacity;
    const below = layers.below;
    const above = layers.above;
    const rim = std.math.clamp(options.glass_rim, 0, 1);

    // A third picture, of the surface without its border, tells a
    // sticker's border from the body, so that the border stays whole.
    const sticker = layers.sticker;
    var body: ?Image = null;
    defer if (body) |*drawn| drawn.deinit(gpa);
    // The border is whole where nothing is under it, which a background
    // under everything would hide: it is laid under the finished picture
    // instead.
    var backdrop: ?style.Rgb = null;
    if (sticker) {
        if (!options.transparent) backdrop = options.background;
        var plain = above;
        plain.outline = below.outline;
        plain.scale_lines = false;
        plain.draw.look = .toon;
        plain.room_of = .sticker;
        plain.shadowless = true;
        body = try rasterizeOnce(gpa, loaded, plain);
    }

    // The pictures fade with depth as one picture would: over the depth of
    // all of them.
    // With a rim, how squarely the glass faces the viewer at each pixel.
    var facing: ?Facing = null;
    defer if (facing) |*f| f.deinit(gpa);
    var image, var glass, const depth = paint: {
        var drawn_below = try drawOnce(gpa, loaded, below);
        defer drawn_below.deinit(gpa);
        var drawn_above = try drawOnce(gpa, loaded, above);
        defer drawn_above.deinit(gpa);
        if (rim > 0) facing = try Facing.of(gpa, &drawn_above.target, std.math.clamp(options.supersample, 1, 4), drawn_above.grid);
        const depth = unionOf(drawn_below.depthRange(), drawn_above.depthRange());
        var painted_below = try paintOnce(gpa, &drawn_below, below, depth);
        errdefer painted_below.deinit(gpa);
        break :paint .{ painted_below, try paintOnce(gpa, &drawn_above, above, depth), depth };
    };
    errdefer image.deinit(gpa);
    defer glass.deinit(gpa);
    std.debug.assert(glass.rgba.len == image.rgba.len);
    image.body = bodyUnion(image.body, glass.body);
    if (image.relief) |*relief| relief.nearer(&glass.relief.?);
    image.surface_spacing = @max(image.surface_spacing, glass.surface_spacing);
    // The rim lowers the opacity face-on, so that the middle clears.
    const face_on = glassFaceOn(opacity, rim);
    var i: usize = 0;
    while (i < image.rgba.len) : (i += 4) {
        const top = glass.rgba[i..][0..4];
        const base = image.rgba[i..][0..4];
        var through = opacity;
        if (facing) |f| {
            const p = i / 4;
            const turned_away = glassRim(f.at(p % image.width, p / image.width));
            through = face_on + (1 - face_on) * rim * turned_away;
            if (options.glass_rim_color) |edge| {
                // On the glass itself, not on its shadow or its outline,
                // and nearer the silhouette than the rim's opacity rises,
                // so that the glass keeps its colour on the turning faces.
                const toward = rim * turned_away * turned_away * f.coverAt(p % image.width, p / image.width);
                for (0..3) |k| {
                    const mixed = @as(f32, @floatFromInt(top[k])) * (1 - toward) + @as(f32, @floatFromInt(edge[k])) * toward;
                    top[k] = @intFromFloat(@round(std.math.clamp(mixed, 0, 255)));
                }
            }
        }
        if (body) |drawn| {
            // Whole where the border has nothing under it; a gap in the
            // surface that the border fills is glass like the surface.
            const inside = @as(f32, @floatFromInt(drawn.rgba[i + 3])) / 255;
            const covered = @as(f32, @floatFromInt(base[3])) / 255;
            through = 1 - (1 - opacity) * @max(inside, covered);
        }
        const a_top = @as(f32, @floatFromInt(top[3])) / 255 * through;
        const a_base = @as(f32, @floatFromInt(base[3])) / 255 * (1 - a_top);
        const a = a_top + a_base;
        if (a <= 0) continue;
        for (0..3) |k| {
            const mixed = (@as(f32, @floatFromInt(top[k])) * a_top + @as(f32, @floatFromInt(base[k])) * a_base) / a;
            base[k] = @intFromFloat(@round(std.math.clamp(mixed, 0, 255)));
        }
        base[3] = @intFromFloat(@round(std.math.clamp(a * 255, 0, 255)));
    }
    var over = try Panes.lifted(gpa, loaded, &layers);
    defer if (over) |*lifts| lifts[0].deinit(gpa);
    if (over) |*lifts| {
        var ligands = try paintOnce(gpa, &lifts[0], lifts[1], depth);
        defer ligands.deinit(gpa);
        if (image.relief) |*relief| relief.nearer(&ligands.relief.?);
        i = 0;
        while (i < image.rgba.len) : (i += 4) {
            const top = ligands.rgba[i..][0..4];
            const base = image.rgba[i..][0..4];
            const a_top = @as(f32, @floatFromInt(top[3])) / 255;
            if (a_top <= 0) continue;
            const a_base = @as(f32, @floatFromInt(base[3])) / 255 * (1 - a_top);
            const a = a_top + a_base;
            for (0..3) |k| {
                const mixed = (@as(f32, @floatFromInt(top[k])) * a_top + @as(f32, @floatFromInt(base[k])) * a_base) / a;
                base[k] = @intFromFloat(@round(std.math.clamp(mixed, 0, 255)));
            }
            base[3] = @intFromFloat(@round(std.math.clamp(a * 255, 0, 255)));
        }
    }
    if (resolveLook(options.draw.look, layers.one.draw.style, false) == .pixel) pixel_look.hold(image.rgba, options.pixel_colors, options.background);
    if (backdrop) |paper| {
        i = 0;
        while (i < image.rgba.len) : (i += 4) {
            const p = image.rgba[i..][0..4];
            const a = @as(f32, @floatFromInt(p[3])) / 255;
            for (0..3) |k| {
                const mixed = @as(f32, @floatFromInt(p[k])) * a + @as(f32, @floatFromInt(paper[k])) * (1 - a);
                p[k] = @intFromFloat(@round(std.math.clamp(mixed, 0, 255)));
            }
            p[3] = 255;
        }
    }
    return image;
}

/// How much of the face-on opacity of glass a full rim takes away, at
/// `--see-through` 0.25 and below.
const glass_rim_clearing = 0.85;

/// The opacity of glass face-on, for its `--see-through` and its rim: the
/// rim clears the face by `glass_rim_clearing` of it up to a see-through
/// of 0.25, and by less above, down to nothing for opaque glass, so that
/// denser glass stays denser with a rim as well.
fn glassFaceOn(opacity: f32, rim: f32) f32 {
    const clearing = glass_rim_clearing * @min(1, (1 - opacity) / 0.75);
    return opacity * (1 - clearing * rim);
}

/// How far glass is turned away from the viewer, 0 face-on to 1 edge-on,
/// for its normal's component towards the viewer: a Fresnel-like falloff,
/// the cube of (1 - n.v), that stays low over most of a face and rises
/// steeply near its silhouette. It is full a little before edge-on, at
/// n.v = 0.15, since a pixel at the silhouette averages normals that are
/// not quite edge-on.
fn glassRim(toward: f32) f32 {
    const away = std.math.clamp((1 - toward) / 0.85, 0, 1);
    return away * away * away;
}

/// The mean component towards the viewer of the normals drawn in each
/// pixel of a picture, from its supersampled target; 0 where nothing is
/// drawn, as the silhouette is edge-on.
const Facing = struct {
    values: []f32,
    /// The part of each pixel the glass covers, 0 to 1.
    cover: []f32,
    grid: pixel_look.Grid,

    fn of(gpa: std.mem.Allocator, target: *const raster.Target, ss: usize, grid: pixel_look.Grid) std.mem.Allocator.Error!Facing {
        const width = target.width / ss;
        const height = target.height / ss;
        const values = try gpa.alloc(f32, width * height);
        errdefer gpa.free(values);
        const cover = try gpa.alloc(f32, width * height);
        const samples: f32 = @floatFromInt(ss * ss);
        for (0..height) |y| {
            for (0..width) |x| {
                var sum: f32 = 0;
                var count: f32 = 0;
                for (0..ss) |sy| {
                    for (0..ss) |sx| {
                        const j = (y * ss + sy) * target.width + x * ss + sx;
                        if (target.id[j] == raster.background) continue;
                        sum += @abs(target.normal[j][2]);
                        count += 1;
                    }
                }
                values[y * width + x] = if (count > 0) sum / count else 0;
                cover[y * width + x] = count / samples;
            }
        }
        return .{ .values = values, .cover = cover, .grid = grid };
    }

    fn deinit(self: *Facing, gpa: std.mem.Allocator) void {
        gpa.free(self.values);
        gpa.free(self.cover);
    }

    /// At pixel (`x`, `y`) of the finished picture.
    fn at(self: Facing, x: usize, y: usize) f32 {
        return self.values[self.grid.at(x, y)];
    }

    /// The part of pixel (`x`, `y`) of the finished picture the glass covers.
    fn coverAt(self: Facing, x: usize, y: usize) f32 {
        return self.cover[self.grid.at(x, y)];
    }
};

fn rasterizeOnce(gpa: std.mem.Allocator, loaded: *const Loaded, options: Options) std.mem.Allocator.Error!Image {
    var drawn = try drawOnce(gpa, loaded, options);
    defer drawn.deinit(gpa);
    return paintOnce(gpa, &drawn, options, null);
}

/// The geometry of one picture, drawn and not yet painted.
const Drawn = struct {
    target: raster.Target,
    chosen: style.Style,
    look: style.Look,
    /// The large pixels of the `pixel` look, else the picture's own.
    grid: pixel_look.Grid,
    lamps: ?lamp.Placed = null,
    place: snow.Place,
    /// The cartoon of what is drawn as a surface, for a look that `folds`.
    fold: ?raster.Target = null,

    fn deinit(self: *Drawn, gpa: std.mem.Allocator) void {
        self.target.deinit(gpa);
        if (self.lamps) |*lamps| lamps.deinit(gpa);
        if (self.fold) |*fold| fold.deinit(gpa);
    }

    /// The nearest and the farthest depth drawn, or `null` if nothing is.
    fn depthRange(self: *const Drawn) ?[2]f32 {
        var range: [2]f32 = .{ std.math.inf(f32), -std.math.inf(f32) };
        for (self.target.depth, self.target.id) |d, id| {
            if (id == raster.background) continue;
            range = .{ @min(range[0], d), @max(range[1], d) };
        }
        return if (range[0] <= range[1]) range else null;
    }
};

/// The smallest range that holds both, where either is given.
fn unionOf(a: ?[2]f32, b: ?[2]f32) ?[2]f32 {
    const x = a orelse return b;
    const y = b orelse return a;
    return .{ @min(x[0], y[0]), @max(x[1], y[1]) };
}

fn drawOnce(gpa: std.mem.Allocator, loaded: *const Loaded, asked: Options) std.mem.Allocator.Error!Drawn {
    var options = asked;
    const view = turned(loaded.view, turnOf(options));
    const is_compound = loaded.subject == .compound;
    // The colours of chains that the look brings (`style.Options.dressed`)
    // are not for a molecule by itself, whose carbon is grey.
    if (is_compound and options.draw.look == .gingerbread and options.draw.color == .chain) options.draw.color = .auto;
    const chosen: style.Style = switch (loaded.subject) {
        .entry => |*model| solid.resolveStyle(model, options.draw.style),
        .compound => compoundStyle(options.draw.style),
    };
    const look = resolveLook(options.draw.look, chosen, is_compound);

    // The pixel look is an ordinary picture drawn small and shown large.
    const grid = gridOfLook(options, look);
    const ss = std.math.clamp(options.supersample, 1, 4);
    const size = grid.fineSize(ss);
    var target = try raster.Target.init(gpa, size[0], size[1]);
    errdefer target.deinit(gpa);
    // The hatch look tells chains of their own angles apart, and inverted
    // the balls and sticks of atoms from broad shapes, by the tags.
    if (look == .hatch and (options.hatch_invert or options.draw.hatch_angles.len > 0) or look == .wagara) try target.keepTags(gpa);
    if (look == .glaze) try target.keepBumps(gpa);
    if ((options.format == .svg and options.svg == .chains or look.folds()) and !is_compound) try target.keepParts(gpa);
    _ = try drawSolid(gpa, loaded, &target, options, view, look, ss * grid.finer());
    var lamps: ?lamp.Placed = null;
    if (options.lamps.len > 0 and loaded.subject == .entry)
        lamps = try .of(gpa, &loaded.subject.entry, view, options.lamps, options.lamp_reach, options.draw.chain_ids, grid.wide / grid.high);
    errdefer if (lamps) |*placed| placed.deinit(gpa);
    var fold: ?raster.Target = if (look.folds()) try foldOf(gpa, loaded, options, view, chosen, look, ss * grid.finer(), &target) else null;
    errdefer if (fold) |*one| one.deinit(gpa);
    return .{ .fold = fold, .target = try grid.sample(gpa, &target, ss), .chosen = chosen, .look = look, .grid = grid, .lamps = lamps, .place = .{ .view = view, .aspect = grid.wide / grid.high } };
}

/// The cartoon of the chains of `loaded` that `options` draws as a surface,
/// alone and where the surface is, its loops in `style.coil_color`; `null`
/// where there is none. `skin` is the drawing of the surface.
fn foldOf(gpa: std.mem.Allocator, loaded: *const Loaded, options: Options, view: orient.View, chosen: style.Style, look: style.Look, ss: u32, skin: *const raster.Target) std.mem.Allocator.Error!?raster.Target {
    const model = switch (loaded.subject) {
        .entry => |*model| model,
        .compound => return null,
    };
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const styles = try arena.alloc(style.ChainStyle, model.chains.len);
    var any = false;
    const copied = model.copyCount() > 1;
    for (model.chains, styles) |chain, *one| {
        const plain = chain.id(options.draw.chain_ids);
        const copy = model.copyOf(chain.ordinal);
        const own = options.draw.chainStyle(plain, copy, chosen);
        const is_surface = own != null and own.? == .surface;
        any = any or is_surface;
        one.* = .{ .asym = if (copied) try std.fmt.allocPrint(arena, "{s}#{d}", .{ plain, copy }) else plain, .style = if (is_surface) .cartoon else null, .ligands = true };
    }
    for (options.draw.style_where) |one| any = any or (one.style != null and one.style.? == .surface);
    if (!any) return null;

    var only = options;
    only.box = boxOf(loaded, options, view, chosen, solid.least_compound);
    only.draw.style = chosen;
    only.draw.chain_styles = styles;
    only.draw.layer = .under;
    only.draw.layer_within = .cartoon;
    only.draw.layer_solid = &.{};
    only.draw.ligands = .none;
    only.draw.sticks = "";
    only.draw.pocket = 0;
    only.draw.color = .ss;
    only.draw.chain_colors = &.{};
    only.draw.paints = &.{};
    only.draw.one_color = null;
    only.draw.spotlight = .{};
    var target = try raster.Target.init(gpa, skin.width, skin.height);
    errdefer target.deinit(gpa);
    try target.keepParts(gpa);
    // In velvet the fold of a body is not hidden by that of another, which
    // lies under its skin too.
    if (look == .velvet) target.parts.?.under = skin.parts.?.of;
    _ = try drawSolid(gpa, loaded, &target, only, view, look, ss);
    target.parts.?.under = &.{};
    return target;
}

/// What `paint.zig` is asked for by `options` in `look`. `depth` is the range
/// the depth fade spans, where it is not that of what was drawn.
fn paintingOf(options: Options, look: style.Look, depth: ?[2]f32) paint.Options {
    return .{
        .depth = depth,
        .look = look,
        .supersample = std.math.clamp(options.supersample, 1, 4),
        .outline = outlineFor(options, look),
        .background = options.background,
        .transparent = options.transparent,
        .shadow = options.shadow and look != .pixel and !options.shadowless,
        .lighting = .of(options.draw.lighting),
        .occlusion = std.math.clamp(options.occlusion, 0, 1),
        .fog = options.fog,
        .far = options.far,
        .ink_tint = std.math.clamp(options.ink_tint, 0, 1),
        .detail = options.detail,
        .contrast = std.math.clamp(options.contrast, 0, 4),
        .gloss = std.math.clamp(options.gloss, 0, 2),
        .glow = std.math.clamp(options.glow, 0, 8),
        .fill = std.math.clamp(options.fill, 0, 8),
        .saturation = std.math.clamp(options.saturation, 0, 5),
        .dot_cell = dotCellFor(options),
        .dot_scale = options.dots,
        .dot_color = options.dots_color,
        .dot_angle = options.dots_angle,
        .dots_pure = options.dots_pure,
        .hatch_scale = options.hatch_lines,
        .hatch_gap = hatchGapFor(options),
        .hatch_color = options.hatch_color,
        .hatch_paper = options.hatch_paper,
        .hatch_invert = options.hatch_invert,
        .hatch_angle = options.hatch_angle,
        .hatch_angles = options.draw.hatch_angles,
        .ink = options.ink,
        .levels = options.levels,
        .metal = options.metal,
        .snow = options.snow,
    };
}

/// Paints what `drawOnce` drew with the same options. `depth` is the range
/// the depth fade spans, where it is not that of what was drawn.
fn paintOnce(gpa: std.mem.Allocator, drawn: *const Drawn, options: Options, depth: ?[2]f32) std.mem.Allocator.Error!Image {
    var image = try painted(gpa, drawn, options, depth);
    errdefer image.deinit(gpa);
    if (options.keep_relief) image.relief = try .of(gpa, &drawn.target, std.math.clamp(options.supersample, 1, 4), drawn.grid);
    return image;
}

fn painted(gpa: std.mem.Allocator, drawn: *const Drawn, options: Options, depth: ?[2]f32) std.mem.Allocator.Error!Image {
    const look = drawn.look;
    const chosen = drawn.chosen;
    const grid = drawn.grid;
    const target = &drawn.target;
    const width = grid.columns;
    const height = grid.rows;
    const ss = std.math.clamp(options.supersample, 1, 4);
    if (look == .ascii) {
        // The characters, set on the paper.
        var letters = try gridOf(gpa, target, options);
        defer letters.deinit(gpa);
        const pixels = try gpa.alloc(u8, @as(usize, width) * height * 4);
        errdefer gpa.free(pixels);
        const ground = paperOf(options, .ascii);
        for (0..pixels.len / 4) |i| pixels[i * 4 ..][0..4].* = if (ground) |g| .{ g[0], g[1], g[2], 255 } else .{ 0, 0, 0, 0 };
        try ascii.paintOver(gpa, pixels, &letters);
        const drawn_scale = target.scale / @as(f32, @floatFromInt(ss));
        const per_sample = 1 / @as(f32, @floatFromInt(ss));
        return .{ .width = width, .height = height, .rgba = pixels, .style = chosen, .look = look, .scale = drawn_scale, .origin = .{ target.origin_x * per_sample, target.origin_y * per_sample }, .body = bodyOf(target, ss, .{ 1, 1 }), .surface_spacing = target.surface_spacing };
    }

    var painting = paintingOf(options, look, depth);
    if (drawn.lamps) |*lamps| painting.lamps = lamps;
    painting.place = drawn.place;
    if (look == .knit) return knitted(gpa, drawn, options, painting);
    const pixels = if (look == .velvet)
        try velvet.finish(gpa, target, if (drawn.fold) |*fold| fold else null, painting, options.rime)
    else if (look == .gingerbread)
        try biscuit.finish(gpa, target, if (drawn.fold) |*fold| fold else null, painting)
    else
        try paint.finish(gpa, target, painting);
    const drawn_scale = target.scale / @as(f32, @floatFromInt(ss)) * grid.wide;
    const per_sample = grid.wide / @as(f32, @floatFromInt(ss));
    const origin: [2]f32 = .{ target.origin_x * per_sample, target.origin_y * per_sample };
    const body = bodyOf(target, ss, .{ grid.wide, grid.high });
    if (!grid.large()) return .{ .width = width, .height = height, .rgba = pixels, .style = chosen, .look = look, .scale = drawn_scale, .origin = origin, .body = body, .surface_spacing = target.surface_spacing };

    defer gpa.free(pixels);
    try fewColors(gpa, pixels, options);
    const big = try grid.enlarge(gpa, pixels);
    return .{ .width = options.width, .height = options.height, .rgba = big, .style = chosen, .look = look, .scale = drawn_scale, .origin = origin, .body = body, .surface_spacing = target.surface_spacing };
}

/// The `knit` look of what `drawOnce` drew: flat tones without lines, a few
/// colours, one to a stitch.
fn knitted(gpa: std.mem.Allocator, drawn: *const Drawn, options: Options, asked: paint.Options) std.mem.Allocator.Error!Image {
    const target = &drawn.target;
    const grid = drawn.grid;
    const ss = asked.supersample;
    var painting = asked;
    painting.look = .pixel;
    painting.supersample = 1;
    painting.outline = 0;
    painting.gloss = 0;
    painting.shadow = false;
    painting.transparent = true;
    painting.background = null;
    // Into the yarn of the ground, or white where the ground is left out.
    painting.far = options.far orelse paperOf(options, .knit);
    const samples = try paint.finish(gpa, target, painting);
    defer gpa.free(samples);
    if (options.pixel_colors.len > 0) {
        pixel_look.hold(samples, options.pixel_colors, null);
    } else {
        var reduced = try quantize.reduce(gpa, samples, knit.yarns);
        defer reduced.deinit(gpa);
        for (reduced.indices, 0..) |index, i| samples[i * 4 ..][0..4].* = reduced.palette[index];
    }
    const stitches = try knit.majority(gpa, samples, grid.columns, grid.rows, ss);
    defer gpa.free(stitches);
    const cloth = try knit.work(gpa, grid, stitches, paperOf(options, .knit));
    const per_sample = grid.wide / @as(f32, @floatFromInt(ss));
    return .{ .width = options.width, .height = options.height, .rgba = cloth, .style = drawn.chosen, .look = .knit, .scale = target.scale * per_sample, .origin = .{ target.origin_x * per_sample, target.origin_y * per_sample }, .body = bodyOf(target, ss, .{ grid.wide, grid.high }), .surface_spacing = target.surface_spacing };
}

/// Pixel art has no soft edges and few colours: hardens the alpha of
/// `pixels` and cuts their colours down, to those asked for if any are.
fn fewColors(gpa: std.mem.Allocator, pixels: []u8, options: Options) std.mem.Allocator.Error!void {
    for (0..pixels.len / 4) |i| pixels[i * 4 + 3] = if (pixels[i * 4 + 3] >= 128) 255 else 0;
    if (options.pixel_colors.len > 0) return pixel_look.hold(pixels, options.pixel_colors, options.background);
    var reduced = try quantize.reduce(gpa, pixels, 28);
    defer reduced.deinit(gpa);
    for (reduced.indices, 0..) |index, i| pixels[i * 4 ..][0..4].* = reduced.palette[index];
}

/// The characters of the `ascii` look of what `target` holds, drawn with
/// `options`.
fn gridOf(gpa: std.mem.Allocator, target: *const raster.Target, options: Options) std.mem.Allocator.Error!ascii.Grid {
    return ascii.cells(gpa, target, options.width, options.height, .{
        .columns = options.columns,
        .cell = asciiCellFor(options),
        .supersample = std.math.clamp(options.supersample, 1, 4),
        .edges = (options.outline orelse 1) > 0,
        .lighting = light.Lighting.of(options.draw.lighting).grey(),
        .detail = options.detail,
        .fog = options.fog,
        .occlusion = std.math.clamp(options.occlusion, 0, 1),
        .contrast = std.math.clamp(options.contrast, 0, 4),
        .gloss = std.math.clamp(options.gloss, 0, 2),
        .saturation = std.math.clamp(options.saturation, 0, 5),
        .paper = paperOf(options, .ascii),
        .ink = options.ink,
    });
}

/// The pixels of the picture, `cell` of them to a block of `ss` samples a
/// side, that the shapes in `target` cover: see `Image.body`.
fn bodyOf(target: *const raster.Target, ss: u32, cell: [2]f32) ?[4]u32 {
    var lo: [2]usize = .{ std.math.maxInt(usize), std.math.maxInt(usize) };
    var hi: [2]usize = .{ 0, 0 };
    for (0..target.height) |y| {
        for (0..target.width) |x| {
            if (target.id[y * target.width + x] == raster.background) continue;
            lo = .{ @min(lo[0], x), @min(lo[1], y) };
            hi = .{ @max(hi[0], x + 1), @max(hi[1], y + 1) };
        }
    }
    if (hi[0] == 0) return null;
    const s: usize = ss;
    var box: [4]u32 = undefined;
    for (0..2) |axis| {
        box[axis] = @intFromFloat(@floor(@as(f32, @floatFromInt(lo[axis] / s)) * cell[axis]));
        box[axis + 2] = @intFromFloat(@round(@as(f32, @floatFromInt((hi[axis] + s - 1) / s)) * cell[axis]));
    }
    return box;
}

/// The smallest box holding both.
fn bodyUnion(a: ?[4]u32, b: ?[4]u32) ?[4]u32 {
    const x = a orelse return b;
    const y = b orelse return a;
    return .{ @min(x[0], y[0]), @min(x[1], y[1]), @max(x[2], y[2]), @max(x[3], y[3]) };
}

/// Writes `image` as a PNG of `colors` colours, or of all it has for 0.
pub fn writePng(gpa: std.mem.Allocator, w: *std.Io.Writer, image: *const Image, colors: u32) (std.mem.Allocator.Error || std.Io.Writer.Error)!void {
    if (colors == 0) return png.writeAt(gpa, w, image.width, image.height, image.rgba, image.dpi);
    var reduced = try quantize.reduceAlong(gpa, image.rgba, std.math.clamp(colors, 2, 256), image.lettering);
    defer reduced.deinit(gpa);
    try png.writeIndexedAt(gpa, w, image.width, image.height, reduced.indices, reduced.palette, image.dpi);
}

/// Writes the shapes an SVG of `given` is painted from, for a page to paint
/// them at any angle (`shapes.zig`): `error.Surface` where a surface is
/// among them. They turn about the picture's vertical axis, through the
/// centre asked for where there is one. Returns whether there are none.
pub fn writeShapes(gpa: std.mem.Allocator, loaded: *const Loaded, w: *std.Io.Writer, given: Options) shapes.Error!bool {
    const options = try centered(gpa, loaded, given);
    const view = turned(loaded.view, turnOf(options));
    var drawn = switch (loaded.subject) {
        .entry => |*model| try scene.build(gpa, model, view, options.draw),
        .compound => |*c| try scene.buildCompound(gpa, c, view, options.draw),
    };
    defer drawn.deinit(gpa);
    try shapes.write(gpa, w, &drawn, .{
        .width = options.width,
        .height = options.height,
        .margin = marginOf(options),
        .background = if (options.transparent) null else options.background,
        .center = if (options.center) |at| view.apply(at) else null,
        .light = scene.sunOf(options.draw),
    });
    return drawn.prims.len == 0;
}

/// What `meshFile` makes.
pub const MeshFile = struct {
    /// The caller owns them.
    bytes: []u8,
    /// Nothing is drawn.
    empty: bool,
};

/// The solid geometry of a picture of `given` and how it is painted, as a
/// file for a page to draw it at any angle (`meshfile.zig`). It turns about
/// the picture's vertical axis, through the centre asked for where there is
/// one; `given.box` is what the whole turn covers.
///
/// The page's painter has no `pixel` and `ascii` looks, no glass in the
/// `sticker` look, and not `fill`, `glow`, `saturation`, `dots_angle` and
/// `hatch_lines`: these are left out.
pub fn meshFile(gpa: std.mem.Allocator, loaded: *const Loaded, given: Options) std.mem.Allocator.Error!MeshFile {
    const options = try centered(gpa, loaded, given);
    var made = try solidOf(gpa, loaded, options);
    defer made.deinit();
    const look = made.look;
    const placed = place(loaded, options, turned(loaded.view, turnOf(options)), made.style, look, 1);
    const pivot: vec.Vec3 = if (options.center) |at| pictured(loaded, options, at) else .{ 0, 0, 0 };
    var angles: [style.max_hatch_angles]f32 = undefined;
    const own_angles = options.draw.hatch_angles[0..@min(options.draw.hatch_angles.len, angles.len)];
    for (own_angles, angles[0..own_angles.len]) |one, *angle| angle.* = one.angle;
    const color = meshfile.colorOf;
    const bytes = try meshfile.write(gpa, &made.mesh, .{
        .width = options.width,
        .height = options.height,
        .scale = placed.scale,
        .pivot = pivot,
        .at = .{ placed.origin_x + pivot[0] * placed.scale, placed.origin_y - pivot[1] * placed.scale },
    }, .{
        // As `paintOnce` has them.
        .look = @tagName(look),
        .outline = outlineFor(options, look),
        .detail = options.detail,
        .tint = std.math.clamp(options.ink_tint, 0, 1),
        .shade = std.math.clamp(options.occlusion, 0, 1),
        .contrast = std.math.clamp(options.contrast, 0, 4),
        .gloss = std.math.clamp(options.gloss, 0, 2),
        .light = lightFile(options.draw.lighting),
        .fog = options.fog,
        .shadow = options.shadow and !options.shadowless,
        .paper = color(options.background orelse paint.defaultBackground(look)),
        .transparent = options.transparent,
        .ink = color(options.ink),
        .dots = std.math.clamp(options.dots, 0.2, 5),
        .dotsColor = color(options.dots_color),
        .dotsPure = options.dots_pure,
        .hatchInvert = options.hatch_invert,
        .hatchAngle = options.hatch_angle,
        .hatchAngles = angles[0..own_angles.len],
        .hatchColor = color(options.hatch_color),
        .hatchPaper = color(options.hatch_paper),
        .levels = options.levels orelse 0,
        .glass = if (options.see_through) |opacity| .{
            .opacity = std.math.clamp(opacity, 0, 1),
            .rim = std.math.clamp(options.glass_rim, 0, 1),
            .shade = std.math.clamp(options.glass_shade, 0, 1),
            .ink = color(options.glass_ink),
            .rimColor = color(options.glass_rim_color),
        } else null,
    });
    return .{ .bytes = bytes, .empty = made.mesh.vertexCount() == 0 and made.mesh.sphereCount() == 0 };
}

/// The light, for a page that paints with it.
fn lightFile(given: light.Options) ?meshfile.Paint.Light {
    if (given.from == null and given.color == null and given.shade_color == null and given.second == null) return null;
    return .{
        .from = given.from,
        .color = meshfile.colorOf(given.color),
        .shade = meshfile.colorOf(given.shade_color),
        .second = if (given.second) |from| .{ .from = from, .color = meshfile.colorOf(given.second_color), .strength = std.math.clamp(given.second_strength orelse light.default_second_strength, 0, 1) } else null,
    };
}

/// What is behind a picture drawn in `look`, once it is drawn: the
/// background asked for, else the look's own paper, else nothing.
pub fn paperOf(options: Options, look: style.Look) ?style.Rgb {
    if (options.transparent) return null;
    return options.background orelse paint.defaultBackground(look);
}

/// `options` with the samples a shaded SVG is traced from: at least two to
/// a pixel, and in a large picture, whose shapes span many pixels, no more
/// than `traced_samples` in all.
fn sampledForTrace(options: Options) Options {
    var out = options;
    out.supersample = std.math.clamp(options.supersample, 2, 4);
    const pixels = @as(u64, options.width) * options.height;
    // Three pictures are held at once for glass.
    const most: u64 = if (options.see_through != null) traced_samples / 2 else traced_samples;
    while (out.supersample > 1 and pixels * out.supersample * out.supersample > most) out.supersample -= 1;
    return out;
}

const traced_samples = 48 << 20;

/// Whether an SVG of `options` is drawn as a PNG is (`shaded.zig`), and not
/// of flat shapes.
fn isShaded(loaded: *const Loaded, options: Options) bool {
    if (options.svg == .plain) return false;
    const chosen: style.Style = switch (loaded.subject) {
        .entry => |*model| solid.resolveStyle(model, options.draw.style),
        .compound => compoundStyle(options.draw.style),
    };
    return shaded.draws(resolveLook(options.draw.look, chosen, loaded.subject == .compound));
}

/// Writes what `drawOnce` drew with the same options as a shaded SVG.
fn writeShaded(gpa: std.mem.Allocator, w: *std.Io.Writer, drawn: *const Drawn, options: Options) shaded.Error!void {
    const painting = paintingOf(options, drawn.look, null);
    if (drawn.look != .pixel) return shaded.write(gpa, w, &drawn.target, painting, options.dpi, options.svg == .chains);
    // The squares of the finished picture.
    const grid = drawn.grid;
    const pixels = try paint.finish(gpa, &drawn.target, painting);
    defer gpa.free(pixels);
    try fewColors(gpa, pixels, options);
    const squares = try grid.extend(gpa, pixels);
    defer gpa.free(squares);
    const count = grid.drawn();
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const parts: ?shaded.PixelParts = if (drawn.target.parts != null and drawn.target.parts.?.list.len > 0)
        try .find(arena_state.allocator(), &drawn.target, options.supersample, count[0], count[1])
    else
        null;
    try writeSquares(gpa, w, squares, grid, options, parts);
}

/// Writes `squares`, the large pixels of a finished picture of `options`,
/// those of `grid`, as an SVG.
fn writeSquares(gpa: std.mem.Allocator, w: *std.Io.Writer, squares: []const u8, grid: pixel_look.Grid, options: Options, parts: ?shaded.PixelParts) shaded.Error!void {
    const ground: ?style.Rgb = if (options.transparent) null else options.background;
    try svg.writeOpen(w, options.width, options.height, options.dpi);
    if (ground) |rgb| try shaded.writeBackground(w, rgb);
    try shaded.writePixels(gpa, w, squares, grid.drawn()[0], .{ grid.wide, grid.high }, ground, parts);
    try shaded.close(w);
}

/// What `Glass` asks for, drawn and not yet painted.
const Panes = struct {
    layers: *const Glass,
    below: Drawn,
    glass: Drawn,
    /// Over the glass, laid together by depth; and the options it is
    /// painted with.
    over: ?struct { Drawn, Options },
    /// The depths of all of it, over which they fade as one picture.
    depth: ?[2]f32,

    fn of(gpa: std.mem.Allocator, loaded: *const Loaded, layers: *const Glass) std.mem.Allocator.Error!Panes {
        var below = try drawOnce(gpa, loaded, layers.below);
        errdefer below.deinit(gpa);
        var glass = try drawOnce(gpa, loaded, layers.above);
        errdefer glass.deinit(gpa);
        return .{
            .layers = layers,
            .below = below,
            .glass = glass,
            .over = try lifted(gpa, loaded, layers),
            .depth = unionOf(below.depthRange(), glass.depthRange()),
        };
    }

    /// What is drawn over the glass: both are one layer, drawn each in its
    /// own way and then laid together by depth, so that what is nearer
    /// covers what is farther whichever it is.
    fn lifted(gpa: std.mem.Allocator, loaded: *const Loaded, layers: *const Glass) std.mem.Allocator.Error!?struct { Drawn, Options } {
        var out: ?struct { Drawn, Options } = null;
        errdefer if (out) |*first| first[0].deinit(gpa);
        for (layers.lifts) |lift| {
            const last = lift orelse continue;
            var drawn = try drawOnce(gpa, loaded, last);
            if (out) |*first| {
                defer drawn.deinit(gpa);
                first[0].target.layOver(&drawn.target);
                first[1] = last;
            } else out = .{ drawn, last };
        }
        return out;
    }

    fn deinit(self: *Panes, gpa: std.mem.Allocator) void {
        self.below.deinit(gpa);
        self.glass.deinit(gpa);
        if (self.over) |*over| over[0].deinit(gpa);
    }
};

/// Writes a picture with glass as a shaded SVG: its pictures over one
/// another as in `rasterize`, the glass in a group of its opacity.
fn writeGlass(gpa: std.mem.Allocator, w: *std.Io.Writer, loaded: *const Loaded, panes: *const Panes, options: Options) shaded.Error!void {
    const grid = panes.glass.grid;
    if (grid.large()) {
        // The squares of the finished picture.
        var image = try rasterize(gpa, loaded, options);
        defer image.deinit(gpa);
        const squares = try grid.read(gpa, image.rgba);
        defer gpa.free(squares);
        return writeSquares(gpa, w, squares, grid, options, null);
    }
    const layers = panes.layers;
    const below = paintingOf(layers.below, panes.below.look, panes.depth);
    const glass = paintingOf(layers.above, panes.glass.look, panes.depth);
    const rim = std.math.clamp(options.glass_rim, 0, 1);
    const face_on = glassFaceOn(layers.opacity, rim);
    // The shadow of glass is as faint as the glass, at its edge. The border
    // of a sticker, and its shadow, are whole.
    const behind: shaded.Part = .{ .prefix = "glass-", .bodies = false, .ring = true, .shadow = if (layers.sticker) 1 else face_on + (1 - face_on) * rim };
    try shaded.open(w, &panes.glass.target, glass, options.dpi);
    if (layers.sticker) {
        if (paperOf(options, .sticker)) |paper| try shaded.writeBackground(w, paper);
        try shaded.writePart(gpa, w, &panes.glass.target, glass, behind);
    }
    try shaded.writePart(gpa, w, &panes.below.target, below, .{ .prefix = "under-", .apart = options.svg == .chains });
    if (!layers.sticker) try shaded.writePart(gpa, w, &panes.glass.target, glass, behind);
    try w.print("<g id=\"glass\" opacity=\"{d:.3}\">\n", .{face_on});
    try shaded.writePart(gpa, w, &panes.glass.target, glass, .{ .prefix = "glass-", .behind = false, .apart = options.svg == .chains });
    try w.writeAll("</g>\n");
    if (rim > 0) try shaded.writeRim(gpa, w, &panes.glass.target, glass, .{ .prefix = "glass-" }, .{ .face_on = face_on, .amount = rim, .color = options.glass_rim_color, .away = glassRim });
    if (panes.over) |*over| {
        try shaded.writePart(gpa, w, &over[0].target, paintingOf(over[1], over[0].look, panes.depth), .{ .prefix = "over-", .behind = false, .apart = options.svg == .chains });
    }
    try shaded.close(w);
}

/// The scene of the vector painter (`scene.zig`) for `options`: what an
/// SVG draws, and what `braille.zig` draws in a terminal. The caller owns
/// it.
pub fn sceneOf(gpa: std.mem.Allocator, loaded: *const Loaded, options: Options) std.mem.Allocator.Error!scene.Scene {
    const view = turned(loaded.view, turnOf(options));
    var drawn = switch (loaded.subject) {
        .entry => |*model| try scene.build(gpa, model, view, options.draw),
        .compound => |*c| try scene.buildCompound(gpa, c, view, options.draw),
    };
    if (options.background) |paper| drawn.fade(paper);
    if (options.box) |box| {
        drawn.min = box.min;
        drawn.max = box.max;
    }
    return drawn;
}

/// Writes `loaded` as an image in `options.format`.
pub fn write(gpa: std.mem.Allocator, loaded: *const Loaded, w: *std.Io.Writer, given: Options) (std.mem.Allocator.Error || std.Io.Writer.Error)!Summary {
    return writeKeeping(gpa, loaded, w, given, null);
}

/// `write`, putting into `relief` the caller's own of a PNG
/// (`Image.relief`); it is left as it was for another format.
pub fn writeKeeping(gpa: std.mem.Allocator, loaded: *const Loaded, w: *std.Io.Writer, given: Options, relief: ?*?Relief) (std.mem.Allocator.Error || std.Io.Writer.Error)!Summary {
    const options = try centered(gpa, loaded, given);
    var summary = loaded.summary();
    if (options.format == .text or (options.format == .svg and options.draw.look == .ascii)) {
        // The characters of the ascii look.
        var asked = sized(loaded, options);
        asked.draw.look = .ascii;
        var drawn = try drawOnce(gpa, loaded, asked);
        defer drawn.deinit(gpa);
        var grid = try gridOf(gpa, &drawn.target, asked);
        defer grid.deinit(gpa);
        summary.style = drawn.chosen;
        summary.look = .ascii;
        summary.width = asked.width;
        summary.height = asked.height;
        if (options.format == .text) {
            try ascii.writeText(w, &grid, options.text_color);
            return summary;
        }
        const ground = paperOf(asked, .ascii);
        if (!options.annotations.any()) {
            try ascii.writeSvgAt(w, &grid, ground, options.dpi);
        } else {
            var over: overlay.Overlay = .init(gpa);
            defer over.deinit();
            const k: f32 = @floatFromInt(std.math.clamp(asked.supersample, 1, 4));
            summary.annotated = try annotate.build(gpa, pictureOf(loaded, asked, drawn.chosen, drawn.target.scale / k, .{ drawn.target.origin_x / k, drawn.target.origin_y / k }, asked.width, asked.height, ground), options.annotations, &over);
            try writeOver(gpa, w, &over, struct {
                fn draw(_: std.mem.Allocator, out: *std.Io.Writer, g: *const ascii.Grid, bg: ?style.Rgb, dpi: ?f32) std.Io.Writer.Error!void {
                    try ascii.writeSvgAt(out, g, bg, dpi);
                }
            }.draw, .{ &grid, ground, options.dpi });
        }
        return summary;
    }
    switch (options.format) {
        .text => unreachable,
        .svg => {
            const view = turned(loaded.view, turnOf(options));
            if (isShaded(loaded, options)) {
                const sampled = sampledForTrace(options);
                if (options.see_through != null) {
                    var arena_state: std.heap.ArenaAllocator = .init(gpa);
                    defer arena_state.deinit();
                    if (try glassOf(arena_state.allocator(), loaded, sampled)) |layers| {
                        var panes: Panes = try .of(gpa, loaded, &layers);
                        defer panes.deinit(gpa);
                        const target = &panes.glass.target;
                        const look = resolveLook(options.draw.look, panes.glass.chosen, false);
                        if (!options.annotations.any()) {
                            try writeGlass(gpa, w, loaded, &panes, sampled);
                        } else {
                            var over: overlay.Overlay = .init(gpa);
                            defer over.deinit();
                            const k = @as(f32, @floatFromInt(sampled.supersample)) / panes.glass.grid.wide;
                            summary.annotated = try annotate.build(gpa, pictureOf(loaded, options, panes.glass.chosen, target.scale / k, .{ target.origin_x / k, target.origin_y / k }, options.width, options.height, paperOf(options, look)), options.annotations, &over);
                            try writeOver(gpa, w, &over, writeGlass, .{ loaded, &panes, sampled });
                        }
                        summary.empty = panes.over == null and bodyOf(target, 1, .{ 1, 1 }) == null and bodyOf(&panes.below.target, 1, .{ 1, 1 }) == null;
                        summary.surface_spacing = target.surface_spacing;
                        summary.surface_cell = target.surface_spacing * target.scale * panes.glass.grid.wide / @as(f32, @floatFromInt(sampled.supersample));
                        summary.style = panes.glass.chosen;
                        summary.look = look;
                        return summary;
                    }
                }
                var drawn = try drawOnce(gpa, loaded, sampled);
                defer drawn.deinit(gpa);
                if (!options.annotations.any()) {
                    try writeShaded(gpa, w, &drawn, sampled);
                } else {
                    var over: overlay.Overlay = .init(gpa);
                    defer over.deinit();
                    const target = &drawn.target;
                    const k = @as(f32, @floatFromInt(sampled.supersample)) / drawn.grid.wide;
                    summary.annotated = try annotate.build(gpa, pictureOf(loaded, options, drawn.chosen, target.scale / k, .{ target.origin_x / k, target.origin_y / k }, options.width, options.height, paperOf(options, drawn.look)), options.annotations, &over);
                    try writeOver(gpa, w, &over, writeShaded, .{ &drawn, sampled });
                }
                summary.empty = bodyOf(&drawn.target, 1, .{ 1, 1 }) == null;
                summary.surface_spacing = drawn.target.surface_spacing;
                summary.surface_cell = drawn.target.surface_spacing * drawn.target.scale * drawn.grid.wide / @as(f32, @floatFromInt(sampled.supersample));
                summary.style = drawn.chosen;
                summary.look = drawn.look;
                return summary;
            }
            if (options.draw.look == .silhouette or options.draw.look == .cutout) {
                const look = options.draw.look;
                // Shapes traced from the picture a PNG would be made of.
                const n = outlines.samples;
                var target = try raster.Target.init(gpa, options.width * n, options.height * n);
                defer target.deinit(gpa);
                var plain = options;
                plain.shadow = false;
                const chosen = try drawSolid(gpa, loaded, &target, plain, view, look, n);
                const outline = outlineFor(options, look);
                const cut: []const bool = if (look == .cutout)
                    try paint.gaps(gpa, &target, .{ .look = look, .supersample = n, .outline = outline, .detail = options.detail })
                else
                    &.{};
                defer gpa.free(cut);
                const silhouette_options: outlines.Options = .{
                    .width = options.width,
                    .height = options.height,
                    .background = options.background,
                    .outline = outline,
                    .cut = cut,
                    .dpi = options.dpi,
                };
                if (!options.annotations.any()) {
                    try outlines.writeSilhouette(gpa, w, &target, silhouette_options);
                } else {
                    var over: overlay.Overlay = .init(gpa);
                    defer over.deinit();
                    const k: f32 = @floatFromInt(n);
                    summary.annotated = try annotate.build(gpa, pictureOf(loaded, options, chosen, target.scale / k, .{ target.origin_x / k, target.origin_y / k }, options.width, options.height, options.background), options.annotations, &over);
                    try writeOver(gpa, w, &over, outlines.writeSilhouette, .{ &target, silhouette_options });
                }
                summary.style = chosen;
                summary.look = look;
                return summary;
            }
            var drawn = switch (loaded.subject) {
                .entry => |*model| try scene.build(gpa, model, view, options.draw),
                .compound => |*c| try scene.buildCompound(gpa, c, view, options.draw),
            };
            defer drawn.deinit(gpa);
            if (options.background) |paper| drawn.fade(paper);
            if (options.box) |box| {
                drawn.min = box.min;
                drawn.max = box.max;
            }
            var svg_options: svg.Options = .{
                .width = options.width,
                .height = options.height,
                .margin = marginOf(options),
                .background = options.background,
                .shadow = options.shadow,
                .scale = options.scale,
                .dpi = options.dpi,
            };
            var arena_state = std.heap.ArenaAllocator.init(gpa);
            defer arena_state.deinit();
            if (options.draw.look == .sticker) {
                // The border is found on a rasterized copy of the picture,
                // laid exactly over the SVG's own drawing.
                const arena = arena_state.allocator();
                const width_f: f32 = @floatFromInt(options.width);
                svg_options.margin += (if (options.shadow) @as(f32, 0.032) else 0.018) * width_f;
                const t = svg.transformOf(&drawn, svg_options);
                const n = outlines.samples;
                var target = try raster.Target.init(gpa, options.width * n, options.height * n);
                defer target.deinit(gpa);
                target.scale = t.scale * n;
                target.origin_x = t.x(0) * n;
                target.origin_y = t.y(0) * n;
                var draw_options = options.draw;
                draw_options.style = drawn.style;
                switch (loaded.subject) {
                    .entry => |*model| _ = try solid.draw(gpa, &target, model, view, draw_options),
                    .compound => |*c| try solid.drawCompound(gpa, &target, c, view, draw_options),
                }
                const loops = try outlines.border(arena, &target);
                for (loops) |loop| {
                    for (@constCast(loop)) |*point| point.* = .{ point[0] / n, point[1] / n };
                }
                svg_options.border = loops;
            }
            svg_options.edges = try svg.edgesOf(arena_state.allocator(), &drawn, svg_options);
            if (!options.annotations.any()) {
                try svg.write(gpa, w, &drawn, svg_options);
            } else {
                var over: overlay.Overlay = .init(gpa);
                defer over.deinit();
                const t = svg.transformOf(&drawn, svg_options);
                summary.annotated = try annotate.build(gpa, pictureOf(loaded, options, drawn.style, t.scale, .{ t.half_w - t.cx * t.scale, t.half_h + t.cy * t.scale }, options.width, options.height, options.background), options.annotations, &over);
                try writeOver(gpa, w, &over, struct {
                    fn draw(g: std.mem.Allocator, out: *std.Io.Writer, d: *scene.Scene, o: svg.Options) (std.mem.Allocator.Error || std.Io.Writer.Error)!void {
                        try svg.write(g, out, d, o);
                    }
                }.draw, .{ &drawn, svg_options });
            }
            summary.style = drawn.style;
            summary.empty = drawn.prims.len == 0;
        },
        .png => {
            if (trimmedOf(loaded, options)) |trimmed| {
                if (trimmed.width > options.width or trimmed.height > options.height) summary.cut = .{ trimmed.width, trimmed.height };
            }
            var fitted = sized(loaded, options);
            fitted.keep_relief = relief != null;
            var image = try rasterizeAnnotated(gpa, loaded, fitted, &summary.annotated);
            defer image.deinit(gpa);
            const box = drawnExtent(loaded, options);
            summary.drawn = .{ box.max[0] - box.min[0], box.max[1] - box.min[1] };
            summary.drawn_at = .{ image.origin[0] + box.min[0] * image.scale, image.origin[1] - box.max[1] * image.scale };
            summary.body = image.body;
            summary.empty = image.body == null and options.over.len == 0;
            summary.surface_spacing = image.surface_spacing;
            summary.surface_cell = image.surface_spacing * image.scale;
            const longest = try longestEnds(gpa, loaded, options);
            summary.longest = longest.length;
            const view = turned(loaded.view, turnOf(sized(loaded, options)));
            for (longest.ends, longest.at, &summary.longest_ends, &summary.longest_atoms) |end, index, *at, *named| {
                const p = view.apply(end);
                at.* = .{ image.origin[0] + p[0] * image.scale, image.origin[1] - p[1] * image.scale };
                if (longest.length > 0) named.* = .of(loaded, index, options.draw.chain_ids, models.assemblyOf(options.assembly, 1) != null or (loaded.subject == .entry and loaded.subject.entry.models.len > 0));
            }
            if (loaded.subject == .entry) {
                const model = &loaded.subject.entry;
                if (model.lattice) |lattice| {
                    summary.helix = lattice.helix;
                    summary.helix_of_copies = lattice.copies;
                }
                const scheme = style.Scheme.init(options.draw, model, image.style);
                if (scheme.by == .bfactor or scheme.by == .plddt) {
                    summary.b_by = scheme.by;
                    summary.b_scale = .{ scheme.b_low, scheme.b_high };
                    if (scheme.by == .bfactor and scheme.ramp.len >= 2) summary.b_ends = .{ scheme.onRamp(0), scheme.onRamp(1) };
                    summary.b_seen = .{ std.math.inf(f32), -std.math.inf(f32) };
                    for (model.chains) |chain| {
                        for (chain.residues) |r| summary.b_seen = .{ @min(summary.b_seen[0], r.b_factor), @max(summary.b_seen[1], r.b_factor) };
                    }
                    if (summary.b_seen[0] > summary.b_seen[1]) summary.b_by = null;
                }
            }
            summary.scale = image.scale;
            {
                // The middle of the picture, back in the structure's
                // coordinates. A camera is never a mirror image.
                const seen = turned(loaded.view, options.turn);
                const x = (0.5 * @as(f32, @floatFromInt(image.width)) - image.origin[0]) / image.scale;
                const y = (image.origin[1] - 0.5 * @as(f32, @floatFromInt(image.height))) / image.scale;
                const across = vec.scale(seen.rotation[0], if (options.mirror) -x else x);
                summary.camera = .{ .rotation = seen.rotation, .center = vec.add(seen.center, vec.add(across, vec.scale(seen.rotation[1], y))), .scale = image.scale };
            }
            summary.mirror = options.mirror;
            summary.width = image.width;
            summary.height = image.height;
            image.dpi = options.dpi;
            try writePng(gpa, w, &image, options.colors);
            if (relief) |to| {
                to.* = image.relief;
                image.relief = null;
            }
            summary.style = image.style;
            summary.look = image.look;
        },
    }
    return summary;
}

/// `rasterize`, with the labels, legend and scale bar that
/// `options.annotations` asks for painted over the picture; `notes`, where
/// given, has what they could not do.
pub fn rasterizeAnnotated(gpa: std.mem.Allocator, loaded: *const Loaded, options: Options, notes: ?*annotate.Notes) std.mem.Allocator.Error!Image {
    var image = try rasterize(gpa, loaded, options);
    errdefer image.deinit(gpa);
    if (!options.annotations.any()) return image;
    var over: overlay.Overlay = .init(gpa);
    defer over.deinit();
    const said = try annotate.build(gpa, pictureOf(loaded, options, image.style, image.scale, image.origin, image.width, image.height, paperOf(options, image.look)), options.annotations, &over);
    if (notes) |n| n.* = said;
    try over.paint(gpa, image.rgba, image.width, image.height);
    image.lettering = over.lettering;
    return image;
}

/// Lays out into `over` the labels, legend and scale bar that
/// `options.annotations` asks for, where `rasterizeAnnotated` paints them,
/// without drawing the picture: for a page that draws them over its own.
pub fn annotationsOf(gpa: std.mem.Allocator, loaded: *const Loaded, options: Options, over: *overlay.Overlay) std.mem.Allocator.Error!annotate.Notes {
    const view = turned(loaded.view, turnOf(options));
    const chosen: style.Style = switch (loaded.subject) {
        .entry => |*model| solid.resolveStyle(model, options.draw.style),
        .compound => compoundStyle(options.draw.style),
    };
    const look = resolveLook(options.draw.look, chosen, loaded.subject == .compound);
    // As `rasterize` places the picture, with one sample to a pixel.
    const placed = place(loaded, options, view, chosen, look, 1);
    const cell = placed.cell;
    const origin: [2]f32 = .{ placed.origin_x * cell, placed.origin_y * cell };
    return annotate.build(gpa, pictureOf(loaded, options, chosen, placed.scale * cell, origin, options.width, options.height, paperOf(options, look)), options.annotations, over);
}

/// What `annotate.build` lays its overlay over: `loaded` drawn with
/// `options` in the style `chosen`, at `scale` pixels per Angstrom with
/// view-space (0, 0) at `origin`.
fn pictureOf(loaded: *const Loaded, options: Options, chosen: style.Style, scale: f32, origin: [2]f32, width: u32, height: u32, paper: ?style.Rgb) annotate.Picture {
    const model: ?*const structure.Structure = switch (loaded.subject) {
        .entry => |*m| m,
        .compound => null,
    };
    return .{
        .model = model,
        .draw = options.draw,
        .chosen = chosen,
        .view = turned(loaded.view, turnOf(options)),
        .scale = scale,
        .origin = origin,
        .width = width,
        .height = height,
        .paper = paper,
        .copies = if (model) |m| (models.assemblyOf(options.assembly, 1) != null or m.models.len > 0) and m.asym_names.len > 0 else false,
    };
}

/// Writes the SVG that `draw` writes with `args`, with `over` laid on top
/// before it ends.
fn writeOver(gpa: std.mem.Allocator, w: *std.Io.Writer, over: *const overlay.Overlay, comptime draw: anytype, args: anytype) (std.mem.Allocator.Error || std.Io.Writer.Error)!void {
    var buffer: std.Io.Writer.Allocating = .init(gpa);
    defer buffer.deinit();
    @call(.auto, draw, .{ gpa, &buffer.writer } ++ args) catch |err| switch (err) {
        error.WriteFailed => return error.OutOfMemory,
        else => |e| return e,
    };
    const written = buffer.written();
    const end = std.mem.lastIndexOf(u8, written, "</svg>") orelse written.len;
    try w.writeAll(written[0..end]);
    try over.writeSvg(w);
    try w.writeAll(written[end..]);
}

/// Reads `source` and writes it as an image in `options.format`. The
/// summary's `component` does not outlive this call.
pub fn render(gpa: std.mem.Allocator, source: []const u8, w: *std.Io.Writer, options: Options) RenderError!Summary {
    var loaded = try load(gpa, source, options);
    defer loaded.deinit();
    var summary = try write(gpa, &loaded, w, options);
    summary.component = null;
    return summary;
}

test {
    std.testing.refAllDecls(@This());
}

const tiny_head =
    \\data_T
    \\loop_
    \\_atom_site.type_symbol
    \\_atom_site.label_atom_id
    \\_atom_site.label_comp_id
    \\_atom_site.label_asym_id
    \\_atom_site.label_seq_id
    \\_atom_site.Cartn_x
    \\_atom_site.Cartn_y
    \\_atom_site.Cartn_z
    \\
;

const tiny =
    \\data_T
    \\loop_
    \\_atom_site.type_symbol
    \\_atom_site.label_atom_id
    \\_atom_site.label_comp_id
    \\_atom_site.label_asym_id
    \\_atom_site.label_seq_id
    \\_atom_site.Cartn_x
    \\_atom_site.Cartn_y
    \\_atom_site.Cartn_z
    \\C CA ALA A 1 0.0 0.0 0.0
    \\C CA ALA A 2 3.8 0.0 0.0
    \\C CA ALA A 3 7.0 2.0 0.5
    \\ZN ZN ZN B . 3.0 4.0 1.0
    \\
;

test "a camera puts its centre at the picture's middle, at its scale and turned its way" {
    const gpa = std.testing.allocator;
    // The picture's x axis along the structure's y, its y along z.
    const camera = Camera.fromNumbers(.{ 0, 1, 0, 0, 0, 1, 1, 0, 0, 1.9, 0.5, 0.25, 20 }).?;
    var loaded = try load(gpa, tiny, .{ .camera = camera });
    defer loaded.deinit();
    try std.testing.expectEqual(camera.rotation, loaded.view.rotation);
    var image = try rasterize(gpa, &loaded, .{ .width = 300, .height = 200, .camera = camera });
    defer image.deinit(gpa);
    try std.testing.expectApproxEqAbs(@as(f32, 20), image.scale, 1e-3);
    const middle = turned(loaded.view, vec.identity).apply(camera.center);
    try std.testing.expectApproxEqAbs(@as(f32, 150), image.origin[0] + middle[0] * image.scale, 1e-3);
    try std.testing.expectApproxEqAbs(@as(f32, 100), image.origin[1] - middle[1] * image.scale, 1e-3);
    // --scale and --center-on, where given, are over the camera's.
    var scaled = try rasterize(gpa, &loaded, .{ .width = 300, .height = 200, .camera = camera, .scale = 5 });
    defer scaled.deinit(gpa);
    try std.testing.expectApproxEqAbs(@as(f32, 5), scaled.scale, 1e-3);
}

test "a camera's rows are made orthonormal, and a mirror or a flat one is refused" {
    const bent = Camera.fromNumbers(.{ 2, 0, 0, 0.1, 1, 0, 0, 0, 3, 0, 0, 0, 1 }).?;
    try std.testing.expectApproxEqAbs(@as(f32, 1), bent.rotation[0][0], 1e-6);
    try std.testing.expectApproxEqAbs(@as(f32, 0), vec.dot(bent.rotation[0], bent.rotation[1]), 1e-6);
    try std.testing.expectApproxEqAbs(@as(f32, 1), bent.rotation[2][2], 1e-6);
    try std.testing.expect(Camera.fromNumbers(.{ 1, 0, 0, 0, 1, 0, 0, 0, -1, 0, 0, 0, 1 }) == null);
    try std.testing.expectEqual(Camera.Fault.mirror, Camera.check(.{ 1, 0, 0, 0, 1, 0, 0, 0, -1, 0, 0, 0, 1 }).fault);
    try std.testing.expectEqual(Camera.Fault.flat, Camera.check(.{ 1, 0, 0, 0, 1, 0, 1, 1, 0, 0, 0, 0, 1 }).fault);
    try std.testing.expect(Camera.fromNumbers(.{ 1, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 1 }) == null);
    try std.testing.expect(Camera.fromNumbers(.{ 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0 }) == null);
    try std.testing.expect(Camera.fromNumbers(.{ 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, std.math.nan(f32), 1 }) == null);
}

test "a trimmed picture is no larger than what is drawn, at the same scale" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const given: Options = .{ .width = 400, .height = 400, .scale = 12, .trim = true };
    const fitted = sized(&loaded, given);
    try std.testing.expect(fitted.width < 400 and fitted.height < 400);
    try std.testing.expect(fitted.width > fitted.height);
    var image = try rasterize(gpa, &loaded, fitted);
    defer image.deinit(gpa);
    try std.testing.expectApproxEqAbs(@as(f32, 12), image.scale, 1e-3);
    // Something is drawn near both sides: within the margin, the shadow's
    // room and the padding of the extent.
    var left = image.width;
    var right: u32 = 0;
    for (0..image.height) |y| {
        for (0..image.width) |x| {
            if (image.rgba[(y * image.width + x) * 4 + 3] < 255) continue;
            left = @min(left, @as(u32, @intCast(x)));
            right = @max(right, @as(u32, @intCast(x)));
        }
    }
    try std.testing.expect(left < 70 and image.width - right < 70);
}

test "a trimmed picture of atoms alone ends where they do" {
    const gpa = std.testing.allocator;
    // A ligand of a nitrile, whose triple bond lies along one edge, beside
    // an ion, whose ball is the larger.
    const text = "data_T\nloop_\n_atom_site.type_symbol\n_atom_site.label_atom_id\n_atom_site.label_comp_id\n_atom_site.label_asym_id\n" ++
        "_atom_site.label_seq_id\n_atom_site.Cartn_x\n_atom_site.Cartn_y\n_atom_site.Cartn_z\n_atom_site.group_PDB\n" ++
        "C C1 LIG A . 0.0 0.0 0.0 HETATM\nC C2 LIG A . 1.46 0.0 0.0 HETATM\nN N1 LIG A . 2.6 0.0 0.0 HETATM\n" ++
        "ZN ZN ZN B . 6.0 5.0 0.5 HETATM\nC CA GLY C 1 40.0 0.0 0.0 ATOM\nC CA GLY C 2 43.8 0.0 0.0 ATOM\n";
    var loaded = try load(gpa, text, .{});
    defer loaded.deinit();
    for ([_]style.Options{
        .{ .look = .flat },
        .{ .look = .flat, .ligands = .sticks },
        .{ .look = .flat, .ligands = .spheres },
        .{ .look = .flat, .style = .atoms },
        .{ .look = .flat, .ligand_scale = 0.4 },
        .{ .look = .flat, .ligand_scale = 2.5 },
    }) |draw| {
        var options: Options = .{ .width = 900, .height = 900, .trim = true, .trim_margin = 6, .shadow = false, .outline = 0, .draw = draw };
        options.draw.hide = &.{.{ .selection = "/C" }};
        var image = try rasterize(gpa, &loaded, sized(&loaded, options));
        defer image.deinit(gpa);
        const body = image.body.?;
        // No nearer to an edge than the margin, and no farther than it by
        // more than the slack of the sticks beside a centre.
        const slack: f32 = if (draw.ligands == .sticks or draw.ligand_scale < 1) 0.3 else 0.05;
        const most: u32 = 7 + @as(u32, @intFromFloat(@ceil(slack * image.scale)));
        for ([_]u32{ body[0], body[1], image.width - body[2], image.height - body[3] }) |left| {
            try std.testing.expect(left >= 5 and left <= most);
        }
    }
}

test "a trimmed picture too small for its scale says what size would hold it" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    const roomy = try write(gpa, &loaded, &out.writer, .{ .width = 400, .height = 400, .scale = 12, .trim = true, .colors = 0 });
    try std.testing.expect(roomy.cut == null);
    const narrow = try write(gpa, &loaded, &out.writer, .{ .width = 100, .height = 400, .scale = 12, .trim = true, .colors = 0 });
    const needs = narrow.cut.?;
    try std.testing.expectEqual(@as(u32, 100), narrow.width);
    try std.testing.expectEqual(roomy.width, needs[0]);
    try std.testing.expectEqual(roomy.height, needs[1]);
}

test "a trimmed picture fitted by its own scale is never too small for it" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    for ([_]style.Look{ .toon, .sticker, .flat }) |look| {
        var size: u32 = 300;
        while (size <= 1800) : (size += 37) {
            var options: Options = .{ .width = size, .height = size, .trim = true };
            options.draw.look = look;
            const trimmed = trimmedOf(&loaded, options).?;
            try std.testing.expect(trimmed.width <= size and trimmed.height <= size);
        }
    }
}

test "a zoomed picture has the same scale trimmed as not" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const given: Options = .{ .width = 400, .height = 400, .zoom = 1.5, .colors = 0 };
    var whole = try rasterize(gpa, &loaded, given);
    defer whole.deinit(gpa);
    var trimmed_options = given;
    trimmed_options.trim = true;
    var trimmed = try rasterize(gpa, &loaded, sized(&loaded, trimmed_options));
    defer trimmed.deinit(gpa);
    try std.testing.expectApproxEqRel(whole.scale, trimmed.scale, 1e-4);
}

test "a picture with nothing in it is told" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny_head ++ "\nC CA ALA A 1 0.0 0.0 0.0\nC CB ALA A 1 0.0 1.5 0.0\nC CA ALA A 2 3.8 0.0 0.0\n", .{});
    defer loaded.deinit();
    for ([_]Options{ .{ .format = .png }, .{ .format = .svg }, .{ .format = .svg, .svg = .plain } }) |given| {
        for ([_]bool{ false, true }) |hidden| {
            var options = given;
            options.width = 80;
            options.height = 60;
            options.draw.sticks = ":1";
            if (hidden) options.draw.chain_styles = &.{.{ .asym = "*", .style = null }};
            var out: std.Io.Writer.Allocating = .init(gpa);
            defer out.deinit();
            const summary = try write(gpa, &loaded, &out.writer, options);
            try std.testing.expectEqual(hidden, summary.empty);
        }
    }
}

/// Two residues, the first with a side chain that reaches far to the side,
/// and a zinc ion.
const long_side_chain = tiny_head ++
    \\
    \\C CA LYS A 1 0.0 0.0 0.0
    \\C CB LYS A 1 0.0 1.5 0.0
    \\C CG LYS A 1 0.0 3.0 0.0
    \\C CD LYS A 1 0.0 4.5 0.0
    \\C CE LYS A 1 0.0 6.0 0.0
    \\N NZ LYS A 1 0.0 7.5 0.0
    \\C CA ALA A 2 3.8 0.0 0.0
    \\C CA ALA A 3 7.6 0.0 0.0
    \\ZN ZN ZN B . 3.8 1.0 0.0
    \\
;

test "the side chains asked for are drawn whatever is made of the ligands" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, long_side_chain, .{});
    defer loaded.deinit();
    const model = &loaded.subject.entry;
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    for (std.enums.values(style.Ligands)) |ligands| {
        for ([_]style.Style{ .cartoon, .surface }) |chosen| {
            const draw: style.Options = .{ .ligands = ligands, .sticks = ":1" };
            const passes: scene.Passes = try .init(arena, model, draw, chosen);
            const found = try scene.besides(arena, model, draw, chosen, passes);
            const count = if (found) |all| all.shown.len else 0;
            try std.testing.expectEqual(@as(usize, if (chosen == .cartoon) 6 else 0), count);
        }
    }
}

test "the fog goes into the background, and into white where there is none" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny_head ++
        \\
        \\C CA ALA A 1 0.0 0.0 0.0
        \\C CA ALA A 2 3.0 0.0 -2.3
        \\C CA ALA A 3 6.0 0.0 -4.6
        \\C C1 LIG B . 8.0 3.0 -9.0
        \\C C2 LIG B . 9.0 4.0 -9.0
        \\
    , .{ .camera = .{ .center = .{ 4, 1, -4 }, .rotation = vec.identity, .scale = 8 } });
    defer loaded.deinit();
    const Written = struct {
        fn of(g: std.mem.Allocator, l: *const Loaded, options: Options) ![]u8 {
            var out: std.Io.Writer.Allocating = .init(g);
            errdefer out.deinit();
            _ = try write(g, l, &out.writer, options);
            return out.toOwnedSlice();
        }
    };
    const white: style.Rgb = .{ 255, 255, 255 };
    const navy: style.Rgb = .{ 0x10, 0x20, 0x50 };
    // The looks that fade with depth, each layer of glass among them.
    for (std.enums.values(style.Look)) |look| {
        for ([_]?f32{ null, 0.4 }) |see_through| {
            var options: Options = .{ .width = 96, .height = 72, .supersample = 1, .colors = 0, .fog = 1, .see_through = see_through, .ligands_over = see_through != null, .draw = .{ .style = if (see_through != null) .surface else .backbone, .look = look } };
            for ([_]Format{ .png, .svg }) |format| {
                options.format = format;
                // White, over nothing and over white, as it was before the
                // background had a part in it.
                if (!paint.isDark(look) and look != .ascii) for ([_]?style.Rgb{ null, white }) |background| {
                    options.background = background;
                    options.far = null;
                    const own = try Written.of(gpa, &loaded, options);
                    defer gpa.free(own);
                    // The ground of `knit` is there without being asked for.
                    options.far = if (look == .knit and background == null) paint.defaultBackground(look) else white;
                    const faded = try Written.of(gpa, &loaded, options);
                    defer gpa.free(faded);
                    try std.testing.expectEqualSlices(u8, faded, own);
                };
                options.far = null;
            }
        }
    }
    // Over a colour the farthest thing is lost in it, whatever is over what.
    for ([_]style.Look{ .toon, .soft, .flat, .sketch, .wagara, .origami, .contour, .papercut }) |look| {
        for ([_]bool{ false, true }) |glass| {
            var options: Options = .{ .width = 96, .height = 72, .supersample = 1, .shadow = false, .fog = 1, .outline = 0, .background = navy, .draw = .{ .look = look, .ligands = .spheres } };
            if (glass) {
                options.see_through = 0.4;
                options.ligands_over = true;
                options.draw.style = .surface;
            } else options.draw.style = .backbone;
            var image = try rasterize(gpa, &loaded, options);
            defer image.deinit(gpa);
            var palest: u32 = 0;
            // The ligand is alone in the upper right.
            for (0..24) |y| for (64..96) |x| {
                const p = image.rgba[(y * image.width + x) * 4 ..][0..3];
                palest = @max(palest, @as(u32, p[0]) + p[1] + p[2]);
            };
            try std.testing.expect(palest < 330);
        }
    }
}

test "every triangle of the geometry is wound round its own normals" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny_head ++
        \\
        \\C CA ALA A 1 0.0 0.0 0.0
        \\C CB ALA A 1 0.0 1.5 0.4
        \\C CA ALA A 2 3.0 1.0 -2.3
        \\C CA ALA A 3 6.0 0.0 -4.6
        \\C CA ALA A 4 7.0 -3.0 -6.6
        \\C C1 LIG B . 8.0 3.0 -9.0
        \\C C2 LIG B . 9.0 4.0 -9.0
        \\
    , .{});
    defer loaded.deinit();
    const size = mesh.element_size;
    for ([_]style.Style{ .surface, .cartoon, .backbone, .sticks }) |one| {
        var geometry = try solidOf(gpa, &loaded, .{ .draw = .{ .style = one } });
        defer geometry.deinit();
        const bytes = geometry.mesh.vertices.items;
        try std.testing.expect(bytes.len > 0);
        var against: usize = 0;
        for (0..geometry.mesh.vertexCount() / 3) |i| {
            var p: [3]vec.Vec3 = undefined;
            var facing: vec.Vec3 = .{ 0, 0, 0 };
            for (&p, 0..) |*point, corner| {
                const v = bytes[(i * 3 + corner) * size ..][0..size];
                for (point, 0..) |*x, k| x.* = @bitCast(std.mem.readInt(u32, v[k * 4 ..][0..4], .little));
                for (&facing, 0..) |*x, k| x.* += @floatFromInt(@as(i8, @bitCast(v[12 + k])));
            }
            const wound = vec.cross(vec.sub(p[1], p[0]), vec.sub(p[2], p[0]));
            // Rounded normals say nothing of a sliver.
            if (vec.dot(wound, facing) < -1e-3 * vec.length(facing)) against += 1;
        }
        try std.testing.expectEqual(@as(usize, 0), against);
    }
}

test "the picture is fitted to the side chains asked for" {
    var loaded = try load(std.testing.allocator, long_side_chain, .{ .camera = .{ .center = .{ 0, 0, 0 }, .rotation = vec.identity, .scale = 10 } });
    defer loaded.deinit();
    const without = extent(&loaded, .{});
    for ([_]style.Ligands{ .auto, .none }) |ligands| {
        const with = extent(&loaded, .{ .draw = .{ .sticks = ":1", .ligands = ligands } });
        try std.testing.expectApproxEqAbs(7.5 + 1.9, with.max[1], 1e-3);
    }
    try std.testing.expect(without.max[1] < 5);
    try std.testing.expectEqual(without, extent(&loaded, .{ .draw = .{ .sticks = ":2" } }));
    // A side chain near the zinc comes with the pocket; a hidden one is
    // no part of the picture, nor of a kept frame.
    try std.testing.expect(extent(&loaded, .{ .draw = .{ .pocket = 4 } }).max[1] > 9);
    try std.testing.expect(extent(&loaded, .{ .draw = .{ .sticks = ":1", .hide = &.{.{ .selection = ":1" }} } }).max[1] < 5);
    try std.testing.expectEqual(extent(&loaded, .{ .keep_frame = true }), extent(&loaded, .{ .keep_frame = true, .draw = .{ .sticks = ":1" } }));
}

test "the margin of a small picture is a share of it" {
    try std.testing.expectEqual(20, marginOf(.{ .width = 800, .height = 600 }));
    try std.testing.expectEqual(20, marginOf(.{ .width = 400, .height = 400 }));
    try std.testing.expectEqual(4, marginOf(.{ .width = 800, .height = 80 }));
    try std.testing.expectEqual(20, marginOf(.{ .width = 80, .height = 80, .trim = true }));
    try std.testing.expectEqual(30, marginOf(.{ .width = 80, .height = 80, .margin = 30 }));
}

test "a trimmed picture leaves the margin asked for" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const usual = sized(&loaded, .{ .width = 400, .height = 400, .scale = 12, .trim = true, .shadow = false });
    const none = sized(&loaded, .{ .width = 400, .height = 400, .scale = 12, .trim = true, .shadow = false, .trim_margin = 0 });
    const wide = sized(&loaded, .{ .width = 400, .height = 400, .scale = 12, .trim = true, .shadow = false, .trim_margin = 50 });
    try std.testing.expectEqual(usual.width - 40, none.width);
    try std.testing.expectEqual(usual.height - 40, none.height);
    try std.testing.expectEqual(usual.width + 60, wide.width);
}

test "the size of what is drawn is reported without trimming, as trimming finds it" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var options: Options = .{ .width = 400, .height = 400, .scale = 12, .shadow = false, .colors = 0 };
    var sink: std.Io.Writer.Allocating = .init(gpa);
    defer sink.deinit();
    const summary = try write(gpa, &loaded, &sink.writer, options);
    try std.testing.expectEqual(@as(u32, 400), summary.width);
    options.trim = true;
    options.trim_margin = 0;
    const trimmed = sized(&loaded, options);
    // The trimmed picture holds the outline besides, on either side.
    const across = summary.drawn[0] * summary.scale;
    try std.testing.expect(across > 50);
    try std.testing.expectApproxEqAbs(@as(f32, @floatFromInt(trimmed.width)), across + 2 * outlineFor(options, .toon), 1);
}

test "hiding a chain hides the hetero atoms that carry its id" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const hidden = [_]style.ChainStyle{.{ .asym = "B", .style = null }};
    var with = try rasterize(gpa, &loaded, .{ .width = 120, .height = 90, .box = .{ .min = .{ -8, -8 }, .max = .{ 8, 8 } } });
    defer with.deinit(gpa);
    var without = try rasterize(gpa, &loaded, .{ .width = 120, .height = 90, .box = .{ .min = .{ -8, -8 }, .max = .{ 8, 8 } }, .draw = .{ .chain_styles = &hidden } });
    defer without.deinit(gpa);
    var covered = [2]usize{ 0, 0 };
    for ([_]*const Image{ &with, &without }, &covered) |image, *count| {
        for (0..image.rgba.len / 4) |i| {
            if (image.rgba[i * 4 + 3] == 255) count.* += 1;
        }
    }
    try std.testing.expect(covered[1] > 0 and covered[1] < covered[0]);
}

test "ligands hidden by selection are not drawn and not fitted to, and shown again" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const box: solid.Box = .{ .min = .{ -8, -8 }, .max = .{ 8, 8 } };
    // An id the entry lacks does nothing.
    const ids = [_]style.Hide{.{ .selection = ":OLA,ZN" }};
    for ([_]style.Style{ .cartoon, .sticks, .atoms, .surface }) |chosen| {
        var with = try rasterize(gpa, &loaded, .{ .width = 120, .height = 90, .box = box, .draw = .{ .style = chosen } });
        defer with.deinit(gpa);
        var without = try rasterize(gpa, &loaded, .{ .width = 120, .height = 90, .box = box, .draw = .{ .style = chosen, .hide = &ids } });
        defer without.deinit(gpa);
        try std.testing.expect(opaqueCount(&without) > 0 and opaqueCount(&without) < opaqueCount(&with));
    }
    const whole = extent(&loaded, .{});
    const fitted = extent(&loaded, .{ .draw = .{ .hide = &ids } });
    const kept = extent(&loaded, .{ .keep_frame = true, .draw = .{ .hide = &ids } });
    try std.testing.expect(fitted.max[1] - fitted.min[1] < whole.max[1] - whole.min[1]);
    try std.testing.expectEqual(extent(&loaded, .{ .keep_frame = true }).max, kept.max);

    var plain: std.Io.Writer.Allocating = .init(gpa);
    defer plain.deinit();
    _ = try render(gpa, tiny, &plain.writer, .{ .format = .svg, .svg = .plain });
    var bare: std.Io.Writer.Allocating = .init(gpa);
    defer bare.deinit();
    _ = try render(gpa, tiny, &bare.writer, .{ .format = .svg, .svg = .plain, .draw = .{ .hide = &ids } });
    try std.testing.expect(std.mem.count(u8, bare.written(), "<circle") < std.mem.count(u8, plain.written(), "<circle"));

    // A later --show brings back what an earlier --hide left out.
    const back = [_]style.Hide{ .{ .selection = "all" }, .{ .selection = ":OLA,ZN", .shown = true } };
    var again: std.Io.Writer.Allocating = .init(gpa);
    defer again.deinit();
    _ = try render(gpa, tiny, &again.writer, .{ .format = .svg, .svg = .plain, .draw = .{ .style = .sticks, .hide = &back } });
    var only: std.Io.Writer.Allocating = .init(gpa);
    defer only.deinit();
    _ = try render(gpa, tiny, &only.writer, .{ .format = .svg, .svg = .plain, .draw = .{ .style = .sticks, .hide = &.{.{ .selection = "~(:OLA,ZN)" }} } });
    try std.testing.expectEqualStrings(only.written(), again.written());
}

test "a camera gives a frame its whole view, the turn with it" {
    const gpa = std.testing.allocator;
    const rotation: vec.Mat3 = .{ .{ 0, 1, 0 }, .{ -1, 0, 0 }, .{ 0, 0, 1 } };
    const options: Options = .{ .camera = .{ .rotation = rotation, .center = .{ 1, 2, 3 }, .scale = 10 } };
    var first = try adopt(gpa, try structure.read(gpa, tiny, .{}), options, null);
    defer first.deinit();
    try std.testing.expectEqual(rotation, first.view.rotation);
    try std.testing.expectEqual(vec.Vec3{ 1, 2, 3 }, first.view.center);
    // And so to the frames after it.
    var next = try adopt(gpa, try structure.read(gpa, tiny, .{}), options, &first);
    defer next.deinit();
    try std.testing.expectEqual(rotation, next.view.rotation);
    // What a steady picture is fitted to is measured as without one.
    var plain = try adopt(gpa, try structure.read(gpa, tiny, .{}), .{}, null);
    defer plain.deinit();
    try std.testing.expectEqual(plain.radius, first.radius);
}

test "a residue without a trace that is drawn is fitted to, with no ligands beside it" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny_head ++
        \\C CA ALA A 1 0.0 0.0 0.0
        \\C CA ALA A 2 3.8 0.0 0.0
        \\C C1 CH6 A 3 7.0 0.0 0.0
        \\C C2 CH6 A 3 17.0 0.0 0.0
        \\C C3 CH6 A 3 27.0 9.0 0.0
        \\
    , .{});
    defer loaded.deinit();
    const only = [_]style.StyleWhere{.{ .selection = ":CH6", .style = .sticks }};
    const every = [_]style.ChainStyle{.{ .asym = "*", .style = null, .ligands = true }};
    const box = extent(&loaded, .{ .draw = .{ .style = .cartoon, .ligands = .none, .chain_styles = &every, .style_where = &only } });
    try std.testing.expect(box.max[0] - box.min[0] > 20);
}

test "the grid of a surface is told, and is coarser for parts far apart" {
    const gpa = std.testing.allocator;
    var spacings: [2]f32 = undefined;
    for ([_][]const u8{ "4.0", "900.0" }, &spacings) |far, *spacing| {
        const text = try std.mem.concat(gpa, u8, &.{ tiny_head, "C CA ALA A 1 0.0 0.0 0.0\nC CA ALA A 2 ", far, " ", far, " ", far, "\n" });
        defer gpa.free(text);
        var loaded = try load(gpa, text, .{});
        defer loaded.deinit();
        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        const summary = try write(gpa, &loaded, &out.writer, .{ .width = 80, .height = 60, .scale = 2, .draw = .{ .style = .surface } });
        try std.testing.expectApproxEqAbs(summary.surface_spacing * 2, summary.surface_cell, 1e-4);
        spacing.* = summary.surface_spacing;
    }
    try std.testing.expectEqual(surface.fine, spacings[0]);
    try std.testing.expect(spacings[1] > 4);
}

test "a chain without a trace takes the style given to it, and is listed" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny_head ++
        \\C CA ALA A 1 0.0 0.0 0.0
        \\C CA ALA A 2 3.8 0.0 0.0
        \\N N1 DG C 1 7.0 20.0 0.0
        \\C C2 DG C 1 8.3 20.0 0.0
        \\
    , .{});
    defer loaded.deinit();
    const pixels = struct {
        fn f(one: *const Loaded, chosen: style.Style, styles: []const style.ChainStyle) !usize {
            var image = try rasterize(gpa, one, .{ .width = 120, .height = 90, .shadow = false, .draw = .{ .style = chosen, .chain_styles = styles } });
            defer image.deinit(gpa);
            return opaqueCount(&image);
        }
    }.f;
    const atoms = try pixels(&loaded, .atoms, &.{});
    try std.testing.expectEqual(atoms, try pixels(&loaded, .cartoon, &.{.{ .asym = "*", .style = .atoms }}));
    // By name, over a cartoon that has none of it, and hidden.
    try std.testing.expect(try pixels(&loaded, .cartoon, &.{.{ .asym = "C", .style = .atoms }}) > 0);
    const alone = [_]style.ChainStyle{ .{ .asym = "A", .style = null }, .{ .asym = "C", .style = null } };
    try std.testing.expectEqual(@as(usize, 0), try pixels(&loaded, .atoms, &alone));
    const box = extent(&loaded, .{ .draw = .{ .style = .cartoon, .chain_styles = &.{.{ .asym = "C", .style = .sticks }} } });
    try std.testing.expect(box.max[0] - box.min[0] > 15 or box.max[1] - box.min[1] > 15);
    // Residues in styles of their own leave it its own.
    const where_ = [_]style.StyleWhere{.{ .selection = "/A:1", .style = .sticks }};
    var image = try rasterize(gpa, &loaded, .{ .width = 120, .height = 90, .shadow = false, .draw = .{ .style = .cartoon, .chain_styles = &.{ .{ .asym = "A", .style = null }, .{ .asym = "C", .style = .atoms } }, .style_where = &where_ } });
    defer image.deinit(gpa);
    try std.testing.expect(opaqueCount(&image) > 0);
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    try list(&loaded, &out.writer);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "chain\tC\tauth C\tno trace\t1 residues\n") != null);
}

test "ligands drawn larger cover more and are fitted to" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const box: solid.Box = .{ .min = .{ -8, -8 }, .max = .{ 8, 8 } };
    var covered: [2]usize = undefined;
    for ([_]f32{ 1, 2 }, &covered) |scale, *count| {
        var image = try rasterize(gpa, &loaded, .{ .width = 120, .height = 90, .box = box, .draw = .{ .ligand_scale = scale } });
        defer image.deinit(gpa);
        count.* = opaqueCount(&image);
    }
    try std.testing.expect(covered[1] > covered[0]);
    const usual = extent(&loaded, .{});
    const large = extent(&loaded, .{ .draw = .{ .ligand_scale = 3 } });
    try std.testing.expect(large.max[1] - large.min[1] > usual.max[1] - usual.min[1]);
    const kept = extent(&loaded, .{ .keep_frame = true });
    const kept_large = extent(&loaded, .{ .keep_frame = true, .draw = .{ .ligand_scale = 3 } });
    try std.testing.expectEqual(kept.max, kept_large.max);
}

test "ligands as sticks thicken as sticks, without the balls of ball and stick" {
    const gpa = std.testing.allocator;
    const chain =
        \\data_T
        \\loop_
        \\_atom_site.group_PDB
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\HETATM C C1 LIG B . 0.0 0.0 0.0
        \\HETATM C C2 LIG B . 1.5 0.0 0.0
        \\HETATM C C3 LIG B . 2.3 1.3 0.0
        \\HETATM C C4 LIG B . 3.8 1.3 0.0
        \\HETATM C C5 LIG B . 4.6 0.0 0.0
        \\
    ;
    var loaded = try load(gpa, chain, .{});
    defer loaded.deinit();
    const box: solid.Box = .{ .min = .{ -6, -6 }, .max = .{ 6, 6 } };
    // Ball and stick, then sticks, at twice the size, and sticks as they are.
    var covered: [3]usize = undefined;
    for ([_]style.Ligands{ .auto, .sticks, .sticks }, [_]f32{ 2, 2, 1 }, &covered) |ligands, scale, *count| {
        var image = try rasterize(gpa, &loaded, .{ .width = 160, .height = 160, .box = box, .shadow = false, .outline = 0, .draw = .{ .ligands = ligands, .ligand_scale = scale } });
        defer image.deinit(gpa);
        count.* = opaqueCount(&image);
    }
    try std.testing.expect(covered[1] < covered[0] * 3 / 4);
    try std.testing.expect(covered[1] > covered[2] * 3 / 2);
}

test "the backbone's tube is scaled, and the cartoon's is not" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const box: solid.Box = .{ .min = .{ -8, -8 }, .max = .{ 8, 8 } };
    var covered: [2][2]usize = undefined;
    for ([_]style.Style{ .backbone, .cartoon }, &covered) |chosen, *counts| {
        for ([_]f32{ 1, 0.3 }, counts) |scale, *count| {
            var image = try rasterize(gpa, &loaded, .{ .width = 160, .height = 120, .box = box, .shadow = false, .draw = .{ .style = chosen, .ligands = .none, .backbone_scale = scale } });
            defer image.deinit(gpa);
            count.* = opaqueCount(&image);
        }
    }
    try std.testing.expect(covered[0][1] < covered[0][0] / 2);
    try std.testing.expectEqual(covered[1][0], covered[1][1]);
}

test "the nucleic acid of a cartoon is scaled, and its protein and backbone are not" {
    const gpa = std.testing.allocator;
    const strand = tiny_head ++
        \\P P DT A 1 0.0 0.0 0.0
        \\C "C1'" DT A 1 1.0 3.0 0.0
        \\N N3 DT A 1 1.0 8.0 0.0
        \\P P DT A 2 6.0 0.0 0.0
        \\C "C1'" DT A 2 7.0 3.0 0.0
        \\N N3 DT A 2 7.0 8.0 0.0
        \\P P DT A 3 12.0 0.0 0.0
        \\C "C1'" DT A 3 13.0 3.0 0.0
        \\N N3 DT A 3 13.0 8.0 0.0
        \\
    ;
    const box: solid.Box = .{ .min = .{ -8, -8 }, .max = .{ 8, 8 } };
    for ([_]struct { []const u8, style.Style, bool }{ .{ strand, .cartoon, true }, .{ strand, .backbone, false }, .{ tiny, .cartoon, false } }) |case| {
        const text, const chosen, const scaled = case;
        var loaded = try load(gpa, text, .{});
        defer loaded.deinit();
        var covered: [2]usize = undefined;
        var plain: [2]std.Io.Writer.Allocating = @splat(.init(gpa));
        defer for (&plain) |*one| one.deinit();
        for ([_]f32{ 1, 2 }, &covered, &plain) |scale, *count, *svg_text| {
            const draw: style.Options = .{ .style = chosen, .ligands = .none, .nucleic_scale = scale };
            var image = try rasterize(gpa, &loaded, .{ .width = 160, .height = 160, .box = box, .shadow = false, .outline = 0, .draw = draw });
            defer image.deinit(gpa);
            count.* = opaqueCount(&image);
            _ = try write(gpa, &loaded, &svg_text.writer, .{ .format = .svg, .svg = .plain, .box = box, .draw = draw });
        }
        if (scaled) {
            // Tubes and rods twice as thick; where they meet they share.
            try std.testing.expect(covered[1] > covered[0] * 3 / 2);
        } else try std.testing.expectEqual(covered[0], covered[1]);
        try std.testing.expectEqual(!scaled, std.mem.eql(u8, plain[0].written(), plain[1].written()));
    }
}

fn opaqueCount(image: *const Image) usize {
    var count: usize = 0;
    for (0..image.rgba.len / 4) |i| {
        if (image.rgba[i * 4 + 3] == 255) count += 1;
    }
    return count;
}

test "every chain can be hidden with the ligands left, in the frame of the whole" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const all = [_]style.ChainStyle{.{ .asym = "*", .style = null }};
    const left = [_]style.ChainStyle{.{ .asym = "*", .style = null, .ligands = true }};
    var none = try rasterize(gpa, &loaded, .{ .width = 120, .height = 90, .keep_frame = true, .draw = .{ .chain_styles = &all } });
    defer none.deinit(gpa);
    var ligands = try rasterize(gpa, &loaded, .{ .width = 120, .height = 90, .keep_frame = true, .draw = .{ .chain_styles = &left } });
    defer ligands.deinit(gpa);
    try std.testing.expectEqual(@as(usize, 0), opaqueCount(&none));
    try std.testing.expect(opaqueCount(&ligands) > 0);

    const whole = extent(&loaded, .{});
    const kept = extent(&loaded, .{ .keep_frame = true, .draw = .{ .chain_styles = &left } });
    const fitted = extent(&loaded, .{ .draw = .{ .chain_styles = &left } });
    const all_kept = extent(&loaded, .{ .keep_frame = true });
    try std.testing.expectEqual(all_kept.min, kept.min);
    try std.testing.expectEqual(all_kept.max, kept.max);
    try std.testing.expect(fitted.max[0] - fitted.min[0] < whole.max[0] - whole.min[0]);
}

test "a kept frame is the same whichever waters are shown" {
    const gpa = std.testing.allocator;
    // A water far out, and one near the chain.
    const wet = tiny ++
        \\O O HOH C . 40.0 0.0 0.0
        \\O O HOH C . 3.0 2.0 0.0
        \\
    ;
    var dry = try load(gpa, tiny, .{});
    defer dry.deinit();
    var all = try load(gpa, wet, .{ .waters = true });
    defer all.deinit();
    var near = try load(gpa, wet, .{ .waters_within = 3 });
    defer near.deinit();
    const kept = extent(&dry, .{ .keep_frame = true });
    try std.testing.expectEqual(kept, extent(&all, .{ .keep_frame = true }));
    try std.testing.expectEqual(kept, extent(&near, .{ .keep_frame = true }));
    // Without it the picture is fitted to the waters.
    const fitted = extent(&all, .{});
    const bare = extent(&dry, .{});
    try std.testing.expect(fitted.max[0] - fitted.min[0] + fitted.max[1] - fitted.min[1] > bare.max[0] - bare.min[0] + bare.max[1] - bare.min[1] + 10);
}

test "waters that were not read are told from waters that are not there" {
    const gpa = std.testing.allocator;
    for ([_][]const u8{ "", "O O HOH B . 9.0 0.0 0.0\n" }, [_]bool{ false, true }) |water, there| {
        const text = try std.mem.concat(gpa, u8, &.{ tiny_head, "\nC CA ALA A 1 0.0 0.0 0.0\n", water });
        defer gpa.free(text);
        for ([_]bool{ false, true }) |read| {
            var loaded = try load(gpa, text, .{ .waters = read });
            defer loaded.deinit();
            try std.testing.expectEqual(!(there and read), try selectsNothing(gpa, &loaded, ":HOH", .label));
            try std.testing.expectEqual(there and !read, namesUnreadWaters(&loaded, ":hoh"));
            try std.testing.expect(!namesUnreadWaters(&loaded, ":SO4"));
        }
    }
}

test "waters where a selection selects them are kept, the rest left out" {
    const gpa = std.testing.allocator;
    // Each water a residue of its own, as in a file, here by chain.
    const wet = tiny ++
        \\O O HOH D . 40.0 0.0 0.0
        \\O O HOH C . 3.0 2.0 0.0
        \\
    ;
    for ([_]struct { selection: []const u8, waters: usize }{
        .{ .selection = "within 3 of :ZN", .waters = 1 },
        .{ .selection = "/C,D", .waters = 2 },
        .{ .selection = "protein", .waters = 0 },
    }) |one| {
        var loaded = try load(gpa, wet, .{ .waters_where = one.selection });
        defer loaded.deinit();
        var waters: usize = 0;
        for (loaded.subject.entry.atoms) |atom| {
            if (structure.isWater(atom)) {
                waters += 1;
                try std.testing.expect(one.waters == 2 or atom.pos[0] < 20);
            }
        }
        try std.testing.expectEqual(one.waters, waters);
        // The rest stay.
        try std.testing.expectEqual(@as(usize, 4 + one.waters), loaded.subject.entry.atoms.len);
    }
}

test "a water closed in by other atoms is buried, one closed in by waters alone is not" {
    const gpa = std.testing.allocator;
    // The twelve corners of an icosahedron, 3.4 Angstrom from its middle.
    const g: f64 = (1 + @sqrt(5.0)) / 2.0;
    const unit = 3.4 / @sqrt(1 + g * g);
    var corners: [12][3]f64 = undefined;
    var at: usize = 0;
    for ([_]f64{ -1, 1 }) |a| {
        for ([_]f64{ -g, g }) |b| {
            corners[at] = .{ 0, a * unit, b * unit };
            corners[at + 1] = .{ a * unit, b * unit, 0 };
            corners[at + 2] = .{ b * unit, 0, a * unit };
            at += 3;
        }
    }
    var text: std.Io.Writer.Allocating = .init(gpa);
    defer text.deinit();
    const w = &text.writer;
    try w.writeAll(tiny);
    // A cage of carbon round a water at 20,0,0, and a cage of waters round
    // one at 40,0,0.
    for (corners, 1..) |c, n| try w.print("C C{d} CGE E . {d:.3} {d:.3} {d:.3}\n", .{ n, 20 + c[0], c[1], c[2] });
    try w.writeAll("O O HOH F . 20.0 0.0 0.0\nO O HOH G . 40.0 0.0 0.0\n");
    for (corners, 0..) |c, n| try w.print("O O HOH {c} . {d:.3} {d:.3} {d:.3}\n", .{ @as(u8, 'H') + @as(u8, @intCast(n)), 40 + c[0], c[1], c[2] });
    for ([_]struct { options: Options, waters: usize }{
        .{ .options = .{ .waters = true }, .waters = 14 },
        .{ .options = .{ .waters_buried = true }, .waters = 1 },
        // Both apply.
        .{ .options = .{ .waters_buried = true, .waters_where = "/F,G" }, .waters = 1 },
        .{ .options = .{ .waters_buried = true, .waters_where = "/G" }, .waters = 0 },
    }) |one| {
        var loaded = try load(gpa, text.written(), one.options);
        defer loaded.deinit();
        var waters: usize = 0;
        for (loaded.subject.entry.atoms) |atom| {
            if (structure.isWater(atom)) {
                waters += 1;
                if (one.options.waters_buried) try std.testing.expectApproxEqAbs(@as(f32, 20), atom.pos[0], 1e-3);
            }
        }
        try std.testing.expectEqual(one.waters, waters);
    }
}

test "the view and a kept frame are the same at every alternate location" {
    const gpa = std.testing.allocator;
    // A ligand whose B position lies far from its A one.
    const alternates =
        \\data_T
        \\loop_
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_alt_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\C CA . ALA A 1 0.0 0.0 0.0
        \\C CA . ALA A 2 3.8 0.0 0.0
        \\C CA . ALA A 3 7.0 2.0 0.5
        \\C CA . ALA A 4 10.0 0.0 1.0
        \\C C1 A LIG B . 3.0 4.0 1.0
        \\C C2 A LIG B . 4.0 5.0 1.0
        \\C C1 B LIG B . 3.0 -9.0 6.0
        \\C C2 B LIG B . 4.0 -10.0 6.0
        \\
    ;
    var first = try load(gpa, alternates, .{});
    defer first.deinit();
    var second = try load(gpa, alternates, .{ .altloc = "B" });
    defer second.deinit();
    try std.testing.expectEqual(first.view, second.view);
    const kept = extent(&first, .{ .keep_frame = true });
    try std.testing.expectEqual(kept, extent(&second, .{ .keep_frame = true }));
    // What is drawn is the B position all the same.
    try std.testing.expect(extent(&second, .{}).min[1] < kept.min[1] - 3 or extent(&second, .{}).max[1] > kept.max[1] + 3);

    // B for the ligand alone, by a selection.
    const ligand_b = [_]AltlocWhere{.{ .selection = ":LIG", .letter = "B" }};
    var third = try load(gpa, alternates, .{ .altloc_where = &ligand_b });
    defer third.deinit();
    try std.testing.expectEqual(first.view, third.view);
    const model = &third.subject.entry;
    for (model.atoms) |atom| {
        if (atom.hetero) try std.testing.expect(atom.pos[1] < -8);
    }
    // And A for it again, over B for everything.
    const ligand_a = [_]AltlocWhere{.{ .selection = ":LIG", .letter = "A" }};
    var fourth = try load(gpa, alternates, .{ .altloc = "B", .altloc_where = &ligand_a });
    defer fourth.deinit();
    for (fourth.subject.entry.atoms) |atom| {
        if (atom.hetero) try std.testing.expect(atom.pos[1] > 3);
    }
}

test "a kept frame puts every atom at the same pixel whatever the style and look" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const ligands = [_]style.ChainStyle{.{ .asym = "*", .style = null, .ligands = true }};
    const shots = [_]Options{
        .{ .keep_frame = true, .draw = .{ .style = .surface } },
        .{ .keep_frame = true, .draw = .{ .chain_styles = &ligands } },
        .{ .keep_frame = true, .shadow = false, .draw = .{ .style = .sticks, .look = .sticker } },
        .{ .keep_frame = true, .outline = 4, .draw = .{ .style = .atoms, .look = .comic } },
    };
    const view = turned(loaded.view, .{ .{ 1, 0, 0 }, .{ 0, 1, 0 }, .{ 0, 0, 1 } });
    const first = place(&loaded, shots[0], view, .surface, .toon, 1);
    for (shots[1..]) |shot| {
        const chosen = solid.resolveStyle(&loaded.subject.entry, shot.draw.style);
        const placed = place(&loaded, shot, view, chosen, resolveLook(shot.draw.look, chosen, false), 1);
        try std.testing.expectEqual(first.scale, placed.scale);
        try std.testing.expectEqual(first.origin_x, placed.origin_x);
        try std.testing.expectEqual(first.origin_y, placed.origin_y);
    }
}

test "a see-through surface covers what the surface does, less than wholly" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const base: Options = .{ .width = 120, .height = 90, .shadow = false, .draw = .{ .style = .surface } };
    var solid_one = try rasterize(gpa, &loaded, base);
    defer solid_one.deinit(gpa);
    var glass = base;
    glass.see_through = 0.4;
    var through = try rasterize(gpa, &loaded, glass);
    defer through.deinit(gpa);
    try std.testing.expect(opaqueCount(&through) < opaqueCount(&solid_one));
    var covered = [2]usize{ 0, 0 };
    for ([_]*const Image{ &solid_one, &through }, &covered) |image, *count| {
        for (0..image.rgba.len / 4) |i| {
            if (image.rgba[i * 4 + 3] > 0) count.* += 1;
        }
    }
    try std.testing.expectEqual(covered[0], covered[1]);
    // With the chains drawn within, there is more that is opaque.
    glass.within = .sticks;
    var filled = try rasterize(gpa, &loaded, glass);
    defer filled.deinit(gpa);
    try std.testing.expect(opaqueCount(&filled) > opaqueCount(&through));
}

test "a chain kept solid is opaque under the glass of the others" {
    const gpa = std.testing.allocator;
    const two =
        \\data_T
        \\loop_
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\C CA ALA A 1 0.0 0.0 0.0
        \\C CA ALA A 2 3.8 0.0 0.0
        \\C CA ALA A 3 7.0 2.0 0.5
        \\C CA ALA B 1 20.0 0.0 0.0
        \\C CA ALA B 2 23.8 0.0 0.0
        \\C CA ALA B 3 27.0 2.0 0.5
        \\
    ;
    var loaded = try load(gpa, two, .{});
    defer loaded.deinit();
    var options: Options = .{ .width = 160, .height = 90, .shadow = false, .see_through = 0.4, .draw = .{ .style = .surface } };
    var glass = try rasterize(gpa, &loaded, options);
    defer glass.deinit(gpa);
    options.solid = &.{"B"};
    var half = try rasterize(gpa, &loaded, options);
    defer half.deinit(gpa);
    options.solid = &.{ "A", "B" };
    var both = try rasterize(gpa, &loaded, options);
    defer both.deinit(gpa);
    options.see_through = null;
    var plain = try rasterize(gpa, &loaded, options);
    defer plain.deinit(gpa);
    try std.testing.expectEqual(@as(usize, 0), opaqueCount(&glass));
    try std.testing.expect(opaqueCount(&half) > 0 and opaqueCount(&half) < opaqueCount(&both));
    // With every chain solid nothing is glass: the picture without it.
    try std.testing.expectEqualSlices(u8, plain.rgba, both.rgba);
}

test "the geometry of glass comes in its layers: under it, the glass, over it" {
    const gpa = std.testing.allocator;
    const two =
        \\data_T
        \\loop_
        \\_atom_site.group_PDB
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\ATOM C CA ALA A 1 0.0 0.0 0.0
        \\ATOM C CA ALA A 2 3.8 0.0 0.0
        \\ATOM C CA ALA A 3 7.0 2.0 0.5
        \\ATOM C CA ALA B 1 20.0 0.0 0.0
        \\ATOM C CA ALA B 2 23.8 0.0 0.0
        \\ATOM C CA ALA B 3 27.0 2.0 0.5
        \\HETATM C C1 LIG C . 3.0 6.0 0.0
        \\HETATM C C2 LIG C . 4.5 6.0 0.0
        \\HETATM C C3 LIG C . 5.3 7.3 0.0
        \\
    ;
    var loaded = try load(gpa, two, .{});
    defer loaded.deinit();
    // How many elements of each layer, and that they come in order.
    const Count = struct {
        vertices: [4]usize = @splat(0),
        spheres: [4]usize = @splat(0),
        fn of(options: Options, l: *const Loaded) !@This() {
            var made = try solidOf(std.testing.allocator, l, options);
            defer made.deinit();
            var count: @This() = .{};
            var last: u8 = 0;
            for (0..made.mesh.vertexCount()) |i| {
                const layer = @backingInt(made.mesh.vertexLayer(i));
                try std.testing.expect(layer >= last);
                last = layer;
                count.vertices[layer] += 1;
            }
            last = 0;
            for (0..made.mesh.sphereCount()) |i| {
                const layer = @backingInt(made.mesh.sphereLayer(i));
                try std.testing.expect(layer >= last);
                last = layer;
                count.spheres[layer] += 1;
            }
            return count;
        }
    };
    var options: Options = .{ .see_through = 0.4, .within = .sticks, .ligands_over = true, .draw = .{ .style = .surface } };
    const glass = try Count.of(options, &loaded);
    // Under the glass the chains as sticks and the ligand; the glass is
    // the surface alone; over it the ligand once more.
    try std.testing.expect(glass.vertices[1] > 0 and glass.spheres[1] > 0);
    try std.testing.expect(glass.vertices[2] > 0 and glass.spheres[2] == 0);
    try std.testing.expect(glass.spheres[3] > 0);
    try std.testing.expectEqual(@as(usize, 0), glass.vertices[0] + glass.spheres[0]);
    // A chain kept solid is under the glass: the glass is smaller.
    options.solid = &.{"B"};
    const half = try Count.of(options, &loaded);
    try std.testing.expect(half.vertices[2] > 0 and half.vertices[2] < glass.vertices[2]);
    // Every chain solid is no glass: one picture, as without it.
    options.solid = &.{ "A", "B" };
    const none = try Count.of(options, &loaded);
    options.see_through = null;
    const plain = try Count.of(options, &loaded);
    try std.testing.expectEqual(plain, none);
    try std.testing.expect(plain.vertices[0] > 0);
    try std.testing.expectEqual(@as(usize, 0), plain.vertices[1] + plain.vertices[2] + plain.vertices[3]);
}

test "a glass of one colour has no ink where two chains meet" {
    const gpa = std.testing.allocator;
    const touching =
        \\data_T
        \\loop_
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\C CA ALA A 1 0.0 0.0 0.0
        \\C CA ALA A 2 3.8 0.0 0.0
        \\C CA ALA A 3 7.0 2.0 0.5
        \\C CA ALA B 1 10.0 0.0 0.0
        \\C CA ALA B 2 13.8 0.0 0.0
        \\C CA ALA B 3 17.0 2.0 0.5
        \\
    ;
    var loaded = try load(gpa, touching, .{});
    defer loaded.deinit();
    const white = [_]style.ChainColor{ .{ .asym = "A", .rgb = .{ 255, 255, 255 } }, .{ .asym = "B", .rgb = .{ 255, 255, 255 } } };
    var options: Options = .{ .width = 160, .height = 90, .shadow = false, .draw = .{ .style = .surface, .look = .silhouette, .chain_colors = &white } };
    var plain = try rasterize(gpa, &loaded, options);
    defer plain.deinit(gpa);
    options.see_through = 1;
    options.glass = .{ 255, 255, 255 };
    var glass = try rasterize(gpa, &loaded, options);
    defer glass.deinit(gpa);
    var inked = [2]usize{ 0, 0 };
    for ([_]*const Image{ &plain, &glass }, &inked) |image, *count| {
        for (0..image.rgba.len / 4) |i| {
            const p = image.rgba[i * 4 ..][0..4];
            if (p[3] == 255 and @as(u32, p[0]) + p[1] + p[2] < 500) count.* += 1;
        }
    }
    try std.testing.expect(inked[1] < inked[0]);
}

test "what over draws takes its own colour and scale, not the ligands'" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    // In one frame and without the depth fade: larger ligands would widen
    // the one and deepen the other.
    var options: Options = .{ .width = 160, .height = 120, .keep_frame = true, .shadow = false, .fog = 0, .see_through = 0.3, .glass = .{ 255, 255, 255 }, .over = "/A | :ZN", .over_color = .{ 0, 200, 0 }, .colors = 0, .draw = .{ .style = .surface } };
    var greens: [3]usize = undefined;
    for ([_][2]f32{ .{ 1, 1 }, .{ 1, 4 }, .{ 3, 1 } }, &greens) |scales, *count| {
        options.over_scale = scales[0];
        options.draw.ligand_scale = scales[1];
        var image = try rasterize(gpa, &loaded, options);
        defer image.deinit(gpa);
        count.* = 0;
        for (0..image.rgba.len / 4) |i| {
            const p = image.rgba[i * 4 ..][0..4];
            if (p[3] == 255 and p[1] > 2 * @as(u32, p[0]) + 40 and p[1] > 2 * @as(u32, p[2]) + 40) count.* += 1;
        }
    }
    try std.testing.expect(greens[0] > 0);
    try std.testing.expectEqual(greens[0], greens[1]);
    try std.testing.expect(greens[2] > 2 * greens[0]);
}

test "what over draws scales the links between its residues too" {
    const gpa = std.testing.allocator;
    const bridge =
        \\data_SS
        \\loop_
        \\_struct_conn.id
        \\_struct_conn.conn_type_id
        \\_struct_conn.ptnr1_label_asym_id
        \\_struct_conn.ptnr1_label_comp_id
        \\_struct_conn.ptnr1_label_seq_id
        \\_struct_conn.ptnr1_label_atom_id
        \\_struct_conn.ptnr2_label_asym_id
        \\_struct_conn.ptnr2_label_comp_id
        \\_struct_conn.ptnr2_label_seq_id
        \\_struct_conn.ptnr2_label_atom_id
        \\disulf1 disulf A CYS 1 SG A CYS 2 SG
        \\loop_
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\C CA CYS A 1 0.0 0.0 0.0
        \\S SG CYS A 1 1.8 0.0 0.0
        \\S SG CYS A 2 3.8 0.0 0.0
        \\C CA CYS A 2 5.6 0.0 0.0
        \\
    ;
    var loaded = try load(gpa, bridge, .{});
    defer loaded.deinit();
    for ([_]style.Style{ .sticks, .balls, .backbone }) |over_style| {
        var options: Options = .{ .width = 320, .height = 120, .keep_frame = true, .shadow = false, .outline = 0, .fog = 0, .see_through = 0, .over = "/A", .over_style = over_style, .draw = .{ .style = .surface } };
        var yellows: [2]usize = undefined;
        for ([_]f32{ 1, 0.3 }, &yellows) |scale, *count| {
            options.over_scale = scale;
            var image = try rasterize(gpa, &loaded, options);
            defer image.deinit(gpa);
            count.* = 0;
            for (0..image.rgba.len / 4) |i| {
                const p = image.rgba[i * 4 ..][0..4];
                if (p[3] == 255 and @min(p[0], p[1]) > @as(u32, p[2]) + 40) count.* += 1;
            }
        }
        try std.testing.expect(yellows[1] > 0);
        try std.testing.expect(2 * yellows[1] < yellows[0]);
    }
}

test "the sticker's border stays white over a background, glass or not" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var options: Options = .{ .width = 480, .height = 360, .background = .{ 0x20, 0x40, 0x60 }, .see_through = 0.5, .glass = .{ 255, 171, 46 }, .colors = 0, .draw = .{ .style = .surface, .look = .sticker } };
    var image = try rasterize(gpa, &loaded, options);
    defer image.deinit(gpa);
    var white: usize = 0;
    for (0..image.rgba.len / 4) |i| {
        const p = image.rgba[i * 4 ..][0..4];
        try std.testing.expectEqual(@as(u8, 255), p[3]);
        if (p[0] == 255 and p[1] == 255 and p[2] == 255) white += 1;
    }
    try std.testing.expect(white > 50);
    // Transparent, it stays so where nothing is drawn.
    options.transparent = true;
    var clear = try rasterize(gpa, &loaded, options);
    defer clear.deinit(gpa);
    try std.testing.expectEqual(@as(u8, 0), clear.rgba[3]);
}

test "unshaded glass is one even colour inside its outline" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var options: Options = .{ .width = 160, .height = 120, .shadow = false, .see_through = 1, .glass = .{ 160, 200, 255 }, .draw = .{ .style = .surface, .ligands = .none } };
    var tones = [2]usize{ 0, 0 };
    for ([_]f32{ 1, 0 }, &tones) |shade, *count| {
        options.glass_shade = shade;
        var image = try rasterize(gpa, &loaded, options);
        defer image.deinit(gpa);
        // The pale shades: the glass, not its ink.
        var seen: std.AutoHashMapUnmanaged(u32, void) = .empty;
        defer seen.deinit(gpa);
        for (0..image.rgba.len / 4) |i| {
            const p = image.rgba[i * 4 ..][0..4];
            if (p[3] == 255 and p[2] > 200) try seen.put(gpa, std.mem.readInt(u32, p, .little), {});
        }
        count.* = seen.count();
    }
    // Shaded, hundreds of tones; unshaded, one and the few the outline's
    // smoothed edge mixes.
    try std.testing.expect(tones[0] > 100);
    try std.testing.expect(tones[1] < 10);
}

test "glass with a rim is clearer face-on and opaque edge-on, in the ink asked for" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var options: Options = .{ .width = 160, .height = 120, .shadow = false, .see_through = 0.5, .glass = .{ 160, 200, 255 }, .glass_shade = 0, .draw = .{ .style = .surface, .ligands = .none } };
    // The least and the most alpha of what is drawn, and the pixels of
    // the ink asked for.
    var least = [2]u8{ 255, 255 };
    var most = [2]u8{ 0, 0 };
    var red = [2]usize{ 0, 0 };
    for ([_]f32{ 0, 1 }, 0..) |rim, k| {
        options.glass_rim = rim;
        options.glass_ink = if (rim > 0) .{ 255, 0, 0 } else null;
        var image = try rasterize(gpa, &loaded, options);
        defer image.deinit(gpa);
        for (0..image.rgba.len / 4) |i| {
            const p = image.rgba[i * 4 ..][0..4];
            if (p[3] == 0) continue;
            least[k] = @min(least[k], p[3]);
            most[k] = @max(most[k], p[3]);
            if (p[0] > 200 and p[1] < 60 and p[2] < 60) red[k] += 1;
        }
    }
    try std.testing.expect(most[0] <= 128);
    try std.testing.expect(most[1] > 240);
    try std.testing.expect(least[1] < 40);
    try std.testing.expect(red[0] == 0 and red[1] > 20);
}

test "the body of a picture is where its pixels are, outline and shadow aside" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    for ([_]?f32{ null, 0.4 }) |see_through| {
        var image = try rasterize(gpa, &loaded, .{ .width = 160, .height = 120, .shadow = false, .outline = 0, .transparent = true, .background = null, .see_through = see_through, .pan = .{ 0.1, 0.05 }, .draw = .{ .style = .surface } });
        defer image.deinit(gpa);
        var lo: [2]u32 = .{ image.width, image.height };
        var hi: [2]u32 = .{ 0, 0 };
        for (0..image.height) |y| {
            for (0..image.width) |x| {
                if (image.rgba[(y * image.width + x) * 4 + 3] < 3) continue;
                lo = .{ @min(lo[0], @as(u32, @intCast(x))), @min(lo[1], @as(u32, @intCast(y))) };
                hi = .{ @max(hi[0], @as(u32, @intCast(x + 1))), @max(hi[1], @as(u32, @intCast(y + 1))) };
            }
        }
        const body = image.body.?;
        for (0..2) |k| {
            try std.testing.expect(@abs(@as(i64, body[k]) - lo[k]) <= 1);
            try std.testing.expect(@abs(@as(i64, body[k + 2]) - hi[k]) <= 1);
        }
    }
}

test "a rim colour colours the glass where it turns away and not face-on" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var options: Options = .{ .width = 160, .height = 120, .shadow = false, .see_through = 0.5, .glass = .{ 200, 20, 40 }, .glass_shade = 0, .glass_rim = 1, .glass_ink = .{ 200, 20, 40 }, .draw = .{ .style = .surface, .ligands = .none } };
    var plain = try rasterize(gpa, &loaded, options);
    defer plain.deinit(gpa);
    options.glass_rim_color = .{ 255, 255, 255 };
    var white = try rasterize(gpa, &loaded, options);
    defer white.deinit(gpa);
    var whiter: usize = 0;
    var same: usize = 0;
    for (0..plain.rgba.len / 4) |i| {
        const a = plain.rgba[i * 4 ..][0..4];
        const b = white.rgba[i * 4 ..][0..4];
        if (a[3] == 0) continue;
        try std.testing.expectEqual(a[3], b[3]);
        if (@as(u32, b[1]) > @as(u32, a[1]) + 60) whiter += 1;
        if (a[1] == b[1]) same += 1;
    }
    try std.testing.expect(whiter > 20);
    try std.testing.expect(same > 20);
}

test "the listing gives the alternate locations of chains and ligands, and the ligands of another alone" {
    const gpa = std.testing.allocator;
    const file =
        \\data_ALT
        \\loop_
        \\_atom_site.group_PDB
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_alt_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\_atom_site.occupancy
        \\ATOM C CA A ALA A 1 1.0 0.0 0.0 0.6
        \\ATOM C CA B ALA A 1 1.0 2.0 0.0 0.4
        \\ATOM C CA . GLY A 2 4.0 0.0 0.0 1.0
        \\ATOM C CA . GLY A 3 7.0 0.0 0.0 1.0
        \\HETATM C C1 A LIG B . 0.0 9.0 0.0 0.5
        \\HETATM C C1 B LIG B . 0.0 9.0 3.0 0.5
        \\HETATM S S B SO4 C . 5.0 9.0 0.0 0.3
        \\HETATM O O1 B SO4 C . 6.0 9.0 0.0 0.3
        \\HETATM O O B HOH D . 6.0 5.0 5.0 0.5
        \\
    ;
    var loaded = try load(gpa, file, .{ .waters = true });
    defer loaded.deinit();
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    try list(&loaded, &out.writer);
    try std.testing.expectEqualStrings("chain\tA\tauth A\tprotein\t3 residues\taltlocs A 0.60,B 0.40 in 1 residues\n" ++
        "ligand\tLIG\tchain B\tauth B\t1 atoms\t\taltlocs A 0.50,B 0.50\n" ++
        "ligand\tSO4\tchain C\tauth C\t2 atoms\t\tonly at altloc B 0.30\n" ++
        "waters\t0\t1 more only at another altloc\n", out.written());
}

test "the listing names each chain and ligand by the ids the options take" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    try list(&loaded, &out.writer);
    try std.testing.expect(std.mem.startsWith(u8, out.written(), "chain\tA\tauth A\t"));
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "\nligand\t") != null);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "\tchain B\t") != null);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "waters") == null);
    // Waters are counted, and not listed as ligands.
    var wet = try load(gpa, tiny ++
        \\O O HOH C . 9.0 0.0 0.0
        \\O O HOH C . 9.0 3.0 0.0
        \\
    , .{ .waters = true });
    defer wet.deinit();
    var counted: std.Io.Writer.Allocating = .init(gpa);
    defer counted.deinit();
    try list(&wet, &counted.writer);
    try std.testing.expect(std.mem.endsWith(u8, counted.written(), "\nwaters\t2\n"));
    try std.testing.expect(std.mem.indexOf(u8, counted.written(), "HOH") == null);

    // With what a deposited entry has besides: a title, names, assemblies.
    const described = tiny ++
        \\_entry.id T
        \\_struct.title
        \\;A title
        \\of two lines
        \\;
        \\_chem_comp.id ZN
        \\_chem_comp.name 'ZINC ION'
        \\_pdbx_struct_oper_list.id 1
        \\_pdbx_struct_oper_list.matrix[1][1] 1
        \\_pdbx_struct_oper_list.matrix[1][2] 0
        \\_pdbx_struct_oper_list.matrix[1][3] 0
        \\_pdbx_struct_oper_list.vector[1] 0
        \\_pdbx_struct_oper_list.matrix[2][1] 0
        \\_pdbx_struct_oper_list.matrix[2][2] 1
        \\_pdbx_struct_oper_list.matrix[2][3] 0
        \\_pdbx_struct_oper_list.vector[2] 0
        \\_pdbx_struct_oper_list.matrix[3][1] 0
        \\_pdbx_struct_oper_list.matrix[3][2] 0
        \\_pdbx_struct_oper_list.matrix[3][3] 1
        \\_pdbx_struct_oper_list.vector[3] 0
        \\_pdbx_struct_assembly_gen.assembly_id 1
        \\_pdbx_struct_assembly_gen.oper_expression 1
        \\_pdbx_struct_assembly_gen.asym_id_list A,B
        \\
    ;
    var full = try load(gpa, described, .{});
    defer full.deinit();
    var all: std.Io.Writer.Allocating = .init(gpa);
    defer all.deinit();
    try list(&full, &all.writer);
    try std.testing.expectEqualStrings(
        "entry\tT\tA title of two lines\n" ++
            "chain\tA\tauth A\tprotein\t3 residues\n" ++
            "ligand\tZN\tchain B\tauth B\t1 atoms\tZINC ION\n" ++
            "assembly\t1\t1 copy\n",
        all.written(),
    );
}

test "with a rim, denser glass is still denser face-on" {
    try std.testing.expectApproxEqAbs(@as(f32, 0.25 * 0.15), glassFaceOn(0.25, 1), 1e-6);
    try std.testing.expectApproxEqAbs(@as(f32, 0.8), glassFaceOn(0.8, 0), 1e-6);
    try std.testing.expect(glassFaceOn(0.8, 1) > 4 * glassFaceOn(0.25, 1));
    try std.testing.expect(glassFaceOn(0.8, 1) > glassFaceOn(0.5, 1) + 0.2);
    try std.testing.expectEqual(@as(f32, 1), glassFaceOn(1, 1));
}

test "the hatch look's lines are spaced as asked" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var hatch: Options = .{ .width = 800, .height = 600, .supersample = 1, .draw = .{ .look = .hatch, .style = .surface } };
    var plain = try rasterize(gpa, &loaded, hatch);
    defer plain.deinit(gpa);
    hatch.hatch_lines = 0.5;
    var fine = try rasterize(gpa, &loaded, hatch);
    defer fine.deinit(gpa);
    try std.testing.expect(!std.mem.eql(u8, plain.rgba, fine.rgba));
    // The look's own spacing at 800 pixels is 4.96.
    hatch.hatch_lines = 1;
    hatch.hatch_gap = 0.5 * 4.96;
    var given = try rasterize(gpa, &loaded, hatch);
    defer given.deinit(gpa);
    try std.testing.expectEqualSlices(u8, given.rgba, fine.rgba);
}

test "the hatch look's lines take the colour asked for, and --contrast" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var hatch: Options = .{ .width = 400, .height = 300, .supersample = 1, .outline = 0, .draw = .{ .look = .hatch, .style = .surface } };
    hatch.hatch_color = .{ 0xff, 0x00, 0x00 };
    var red = try rasterize(gpa, &loaded, hatch);
    defer red.deinit(gpa);
    var reds: usize = 0;
    var i: usize = 0;
    while (i < red.rgba.len) : (i += 4) {
        if (red.rgba[i] > 150 and red.rgba[i + 1] < 120 and red.rgba[i + 2] < 120) reds += 1;
    }
    try std.testing.expect(reds > 20);
    // With no contrast there is no shade, and so no line.
    hatch.contrast = 0;
    var flat = try rasterize(gpa, &loaded, hatch);
    defer flat.deinit(gpa);
    i = 0;
    while (i < flat.rgba.len) : (i += 4) {
        try std.testing.expect(!(flat.rgba[i] > 150 and flat.rgba[i + 1] < 120 and flat.rgba[i + 2] < 120));
    }
    // The outline takes the lines' colour too.
    hatch.outline = 2;
    var outlined = try rasterize(gpa, &loaded, hatch);
    defer outlined.deinit(gpa);
    reds = 0;
    i = 0;
    while (i < outlined.rgba.len) : (i += 4) {
        if (outlined.rgba[i] > 150 and outlined.rgba[i + 1] < 120 and outlined.rgba[i + 2] < 120) reds += 1;
    }
    try std.testing.expect(reds > 20);
}

test "the hatch look's shapes are printed on the paper asked for" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var hatch: Options = .{ .width = 400, .height = 300, .supersample = 1, .outline = 0, .contrast = 0, .draw = .{ .look = .hatch, .style = .surface } };
    hatch.background = .{ 0xff, 0xff, 0xff };
    hatch.hatch_paper = .{ 0x00, 0x00, 0xff };
    var blue = try rasterize(gpa, &loaded, hatch);
    defer blue.deinit(gpa);
    var blues: usize = 0;
    var whites: usize = 0;
    var i: usize = 0;
    while (i < blue.rgba.len) : (i += 4) {
        if (blue.rgba[i] < 120 and blue.rgba[i + 2] > 150) blues += 1;
        if (blue.rgba[i] == 0xff and blue.rgba[i + 1] == 0xff and blue.rgba[i + 2] == 0xff) whites += 1;
    }
    try std.testing.expect(blues > 100 and whites > 100);
}

test "the comic look's dots take the colour asked for" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var comic: Options = .{ .width = 400, .height = 300, .supersample = 1, .outline = 0, .draw = .{ .look = .comic, .style = .surface } };
    var counts: [2]usize = .{ 0, 0 };
    for ([_]?style.Rgb{ null, .{ 0xff, 0x00, 0xff } }, &counts) |given, *count| {
        comic.dots_color = given;
        var picture = try rasterize(gpa, &loaded, comic);
        defer picture.deinit(gpa);
        var i: usize = 0;
        while (i < picture.rgba.len) : (i += 4) {
            if (picture.rgba[i] > 200 and picture.rgba[i + 1] < 60 and picture.rgba[i + 2] > 200) count.* += 1;
        }
    }
    try std.testing.expectEqual(@as(usize, 0), counts[0]);
    try std.testing.expect(counts[1] > 20);
}

test "the comic look's dots are scaled as a cell that much larger would make them" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var comic: Options = .{ .width = 800, .height = 600, .supersample = 1, .draw = .{ .look = .comic, .style = .surface } };
    var plain = try rasterize(gpa, &loaded, comic);
    defer plain.deinit(gpa);
    comic.dots = 2;
    var doubled = try rasterize(gpa, &loaded, comic);
    defer doubled.deinit(gpa);
    try std.testing.expect(!std.mem.eql(u8, plain.rgba, doubled.rgba));
    // The look's own cell at 800 pixels is 8.8.
    comic.dots = 1;
    comic.dot_cell = 2 * 8.8;
    var wide = try rasterize(gpa, &loaded, comic);
    defer wide.deinit(gpa);
    try std.testing.expectEqualSlices(u8, wide.rgba, doubled.rgba);
}

test "scaled lines bring the comic look's dots along, in a trimmed picture too" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const comic: Options = .{ .width = 800, .height = 600, .supersample = 1, .draw = .{ .look = .comic, .style = .surface } };
    var plain = try rasterize(gpa, &loaded, comic);
    defer plain.deinit(gpa);
    // At 800 pixels the scaled lines and dots are the look's own.
    var scaled = comic;
    scaled.scale_lines = true;
    var same = try rasterize(gpa, &loaded, scaled);
    defer same.deinit(gpa);
    try std.testing.expectEqualSlices(u8, plain.rgba, same.rgba);
    // A trimmed picture keeps the dots of the width that was asked for.
    scaled.width = 1600;
    scaled.scale = 12;
    scaled.trim = true;
    const fitted = sized(&loaded, scaled);
    try std.testing.expect(fitted.width < 1600);
    try std.testing.expectApproxEqAbs(@as(f32, 17.6), fitted.dot_cell.?, 1e-3);
    var large = try rasterize(gpa, &loaded, fitted);
    defer large.deinit(gpa);
    var own = fitted;
    own.dot_cell = null;
    var fine = try rasterize(gpa, &loaded, own);
    defer fine.deinit(gpa);
    try std.testing.expect(!std.mem.eql(u8, large.rgba, fine.rgba));
}

test "scaled lines bring the hatch look's spacing along, in a trimmed picture too" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const hatch: Options = .{ .width = 800, .height = 600, .supersample = 1, .draw = .{ .look = .hatch, .style = .surface } };
    var plain = try rasterize(gpa, &loaded, hatch);
    defer plain.deinit(gpa);
    var scaled = hatch;
    scaled.scale_lines = true;
    var same = try rasterize(gpa, &loaded, scaled);
    defer same.deinit(gpa);
    try std.testing.expectEqualSlices(u8, plain.rgba, same.rgba);
    scaled.width = 1600;
    scaled.scale = 12;
    scaled.trim = true;
    const fitted = sized(&loaded, scaled);
    try std.testing.expect(fitted.width < 1600);
    try std.testing.expectApproxEqAbs(@as(f32, 9.92), fitted.hatch_gap.?, 1e-3);
    var wide = try rasterize(gpa, &loaded, fitted);
    defer wide.deinit(gpa);
    var own = fitted;
    own.hatch_gap = null;
    var narrow = try rasterize(gpa, &loaded, own);
    defer narrow.deinit(gpa);
    try std.testing.expect(!std.mem.eql(u8, wide.rgba, narrow.rgba));
}

// Two copies, the second a half turn about the x axis from the first.
const dimer = tiny ++
    \\loop_
    \\_pdbx_struct_oper_list.id
    \\_pdbx_struct_oper_list.matrix[1][1]
    \\_pdbx_struct_oper_list.matrix[1][2]
    \\_pdbx_struct_oper_list.matrix[1][3]
    \\_pdbx_struct_oper_list.vector[1]
    \\_pdbx_struct_oper_list.matrix[2][1]
    \\_pdbx_struct_oper_list.matrix[2][2]
    \\_pdbx_struct_oper_list.matrix[2][3]
    \\_pdbx_struct_oper_list.vector[2]
    \\_pdbx_struct_oper_list.matrix[3][1]
    \\_pdbx_struct_oper_list.matrix[3][2]
    \\_pdbx_struct_oper_list.matrix[3][3]
    \\_pdbx_struct_oper_list.vector[3]
    \\1 1 0 0 0 0 1 0 0 0 0 1 0
    \\2 1 0 0 0 0 -1 0 12 0 0 -1 0
    \\_pdbx_struct_assembly_gen.assembly_id 1
    \\_pdbx_struct_assembly_gen.oper_expression 1,2
    \\_pdbx_struct_assembly_gen.asym_id_list A,B
    \\
;

test "each copy of a chain in an assembly can be named apart" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, dimer, .{ .assembly = "1" });
    defer loaded.deinit();
    const model = &loaded.subject.entry;
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    try list(&loaded, &out.writer);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "chain\tA#1\tauth A#1\t") != null);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "chain\tA#2\tauth A#2\t") != null);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "chain B#2\t") != null);

    const red: style.Rgb = .{ 255, 0, 0 };
    const blue: style.Rgb = .{ 0, 0, 255 };
    const colors = [_]style.ChainColor{ .{ .asym = "A", .rgb = blue }, .{ .asym = "A#2", .rgb = red } };
    const scheme = style.Scheme.init(.{ .chain_colors = &colors }, model, .cartoon);
    try std.testing.expectEqual(blue, scheme.chain(model.chains[0], 0));
    try std.testing.expectEqual(red, scheme.chain(model.chains[1], 1));

    // Hiding one copy hides that copy alone, of a chain or a ligand.
    const hidden = [_]style.ChainStyle{ .{ .asym = "A#2", .style = null }, .{ .asym = "B#2", .style = null } };
    const passes = try scene.Passes.init(gpa, model, .{ .chain_styles = &hidden }, .cartoon);
    defer gpa.free(passes.per_chain);
    defer gpa.free(passes.hetero_hidden);
    try std.testing.expectEqual(@as(?style.Style, .cartoon), passes.per_chain[0]);
    try std.testing.expectEqual(@as(?style.Style, null), passes.per_chain[1]);
    var ligands: [2]bool = undefined;
    var seen: usize = 0;
    for (model.atoms, 0..) |atom, index| {
        if (!atom.hetero) continue;
        ligands[seen] = passes.hides(model, index);
        seen += 1;
    }
    try std.testing.expectEqual(@as(usize, 2), seen);
    try std.testing.expect(!ligands[0] and ligands[1]);
}

test "where gives one centre for each chain of each copy" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, dimer, .{ .assembly = "1" });
    defer loaded.deinit();
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    const options: Options = .{ .assembly = "1", .width = 400, .height = 300 };
    try where(gpa, &loaded, options, "protein", .chain, &out.writer);
    var lines = std.mem.tokenizeScalar(u8, out.written(), '\n');
    var copy: u8 = '1';
    var centres: [2][2]f32 = undefined;
    for (&centres) |*centre| {
        const line = lines.next().?;
        var fields = std.mem.splitScalar(u8, line, '\t');
        try std.testing.expectEqualStrings("A", fields.next().?);
        centre.* = .{ try std.fmt.parseFloat(f32, fields.next().?), try std.fmt.parseFloat(f32, fields.next().?) };
        try std.testing.expectEqualStrings(&.{copy}, fields.next().?);
        copy += 1;
    }
    try std.testing.expectEqual(@as(?[]const u8, null), lines.next());
    // The two copies lie apart.
    try std.testing.expect(@abs(centres[0][0] - centres[1][0]) > 10 or @abs(centres[0][1] - centres[1][1]) > 10);
}

test "the chains of a ring take the ring's colours in turn, under a chain's own" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, dimer, .{ .assembly = "1", .along = 2 });
    defer loaded.deinit();
    const model = &loaded.subject.entry;
    const red: style.Rgb = .{ 255, 0, 0 };
    const blue: style.Rgb = .{ 0, 0, 255 };
    const ring = [_]style.Rgb{ red, blue };
    const scheme = style.Scheme.init(.{ .ring_colors = &ring }, model, .cartoon);
    const first = scheme.chain(model.chains[0], 0);
    const second = scheme.chain(model.chains[1], 1);
    try std.testing.expect(!std.meta.eql(first, second));
    try std.testing.expect(std.meta.eql(first, red) or std.meta.eql(first, blue));
    const own = [_]style.ChainColor{.{ .asym = "A#2", .rgb = .{ 0, 0, 0 } }};
    const over = style.Scheme.init(.{ .ring_colors = &ring, .chain_colors = &own }, model, .cartoon);
    try std.testing.expectEqual(first, over.chain(model.chains[0], 0));
    try std.testing.expectEqual(style.Rgb{ 0, 0, 0 }, over.chain(model.chains[1], 1));

    // Turned half round, the picture puts the other chain at the top.
    var turned_round = try load(gpa, dimer, .{ .assembly = "1", .along = 2, .turn = turnFromDegrees(.{ 0, 0, 180 }) });
    defer turned_round.deinit();
    const turned_model = &turned_round.subject.entry;
    try std.testing.expectEqual(1 - model.ring_rank[model.chains[0].ordinal], turned_model.ring_rank[turned_model.chains[0].ordinal]);

    // By copy: the second copy takes the second colour.
    const by_copy = style.Scheme.init(.{ .copy_colors = &ring }, model, .cartoon);
    try std.testing.expectEqual(red, by_copy.chain(model.chains[0], 0));
    try std.testing.expectEqual(blue, by_copy.chain(model.chains[1], 1));
    const both = style.Scheme.init(.{ .copy_colors = &ring, .chain_colors = &own }, model, .cartoon);
    try std.testing.expectEqual(style.Rgb{ 0, 0, 0 }, both.chain(model.chains[1], 1));
}

test "the depth of a picture is that of its atoms, where the picture has them" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    for ([_]Options{
        .{ .width = 300, .height = 200, .draw = .{ .style = .atoms }, .trim = true },
        .{ .width = 300, .height = 200, .draw = .{ .style = .surface }, .see_through = 0.4 },
    }) |options| {
        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        var kept: ?Relief = null;
        const summary = try writeKeeping(gpa, &loaded, &out.writer, options, &kept);
        defer kept.?.deinit(gpa);
        try std.testing.expectEqual([2]u32{ summary.width, summary.height }, [2]u32{ kept.?.width, kept.?.height });
        // Without it the picture is the same.
        var plain: std.Io.Writer.Allocating = .init(gpa);
        defer plain.deinit();
        _ = try write(gpa, &loaded, &plain.writer, options);
        try std.testing.expectEqualSlices(u8, plain.written(), out.written());
        // The nearest atom is in front, by about its radius.
        const view = turned(loaded.view, turnOf(options));
        var nearest: vec.Vec3 = .{ 0, 0, -std.math.inf(f32) };
        for (loaded.subject.entry.atoms) |atom| {
            const p = view.apply(atom.pos);
            if (p[2] > nearest[2]) nearest = p;
        }
        const image = try rasterize(gpa, &loaded, sized(&loaded, options));
        defer gpa.free(image.rgba);
        const x: usize = @intFromFloat(image.origin[0] + nearest[0] * image.scale);
        const y: usize = @intFromFloat(image.origin[1] - nearest[1] * image.scale);
        const depth = kept.?.depth[y * kept.?.width + x];
        try std.testing.expect(depth > nearest[2] + 0.5 and depth < nearest[2] + 3);
        try std.testing.expect(kept.?.normal[y * kept.?.width + x][2] > 0.7);
        try std.testing.expectEqual(Relief.nothing, kept.?.depth[0]);
    }
}

test "the camera a picture says it has draws it again, and a list of them as one by one" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    for ([_]Options{
        .{ .width = 300, .height = 200, .turn = turnFromDegrees(.{ 20, 40, 0 }), .zoom = 1.5, .pan = .{ 0.1, -0.05 } },
        .{ .width = 240, .height = 200, .mirror = true },
    }) |options| {
        var plain: std.Io.Writer.Allocating = .init(gpa);
        defer plain.deinit();
        const said = (try write(gpa, &loaded, &plain.writer, options)).camera.?;
        const there: Options = .{ .width = options.width, .height = options.height, .mirror = options.mirror, .camera = said };
        var alone = try load(gpa, tiny, there);
        defer alone.deinit();
        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        const again = (try write(gpa, &alone, &out.writer, there)).camera.?;
        for (said.center, again.center) |a, b| try std.testing.expectApproxEqAbs(a, b, 1e-3);
        for (said.rotation, again.rotation) |a, b| for (a, b) |p, q| try std.testing.expectApproxEqAbs(p, q, 1e-5);
        try std.testing.expectApproxEqRel(said.scale, again.scale, 1e-5);
        // The one read once is seen as the one read for it.
        const seen = loaded.seenBy(said);
        var other: std.Io.Writer.Allocating = .init(gpa);
        defer other.deinit();
        _ = try write(gpa, &seen, &other.writer, there);
        try std.testing.expectEqualSlices(u8, out.written(), other.written());
    }
}

test "a structure is bent before it is drawn, and keeps its strands" {
    const gpa = std.testing.allocator;
    var text: std.Io.Writer.Allocating = .init(gpa);
    defer text.deinit();
    try dna.write(&text.writer, "GATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACA");
    const source = text.written();
    var ring = try load(gpa, source, .{ .bends = &.{.{ .path = .ring }} });
    defer ring.deinit();
    try std.testing.expect(ring.bends[0].?.closed);
    try std.testing.expectEqual(vec.identity, ring.view.rotation);
    try std.testing.expect(ring.subject.entry.chains[0].closed);
    // Every bond along the strands is there, the closing one too.
    const straight_bonds = straight: {
        var plain = try load(gpa, source, .{});
        defer plain.deinit();
        const all = try bonds.polymer(gpa, &plain.subject.entry);
        defer gpa.free(all);
        break :straight all.len;
    };
    const found = try bonds.polymer(gpa, &ring.subject.entry);
    defer gpa.free(found);
    try std.testing.expectEqual(straight_bonds + 2, found.len);
    var at: usize = 0;
    var both = try loadSeveral(gpa, &.{ source, source }, .{ .bends = &.{.{ .model = 2, .path = .{ .arc = 90 } }} }, &at);
    defer both.deinit();
    try std.testing.expect(both.bends[0] == null and both.bends[1] != null);
    try std.testing.expect(!both.subject.entry.chains[0].bent and both.subject.entry.chains[2].bent);
    try std.testing.expectError(error.NoHelix, load(gpa, tiny, .{ .bends = &.{.{ .path = .ring }} }));
}

test "one of several structures is drawn as an assembly" {
    const gpa = std.testing.allocator;
    var at: usize = 0;
    var counts: [4]usize = undefined;
    for ([_]?[]const u8{ null, "1", "#1=1", "#2=1" }, &counts) |assembly, *count| {
        var loaded = try loadSeveral(gpa, &.{ dimer, dimer }, .{ .assembly = assembly }, &at);
        defer loaded.deinit();
        const model = &loaded.subject.entry;
        count.* = model.atoms.len;
        var of: [2]usize = @splat(0);
        for (model.atoms) |atom| of[model.copyOf(atom.chain) - 1] += 1;
        const alone = counts[0] / 2;
        const first: usize = if (models.assemblyOf(assembly, 1) != null) 2 else 1;
        const second: usize = if (models.assemblyOf(assembly, 2) != null) 2 else 1;
        try std.testing.expectEqual([2]usize{ alone * first, alone * second }, of);
    }
    try std.testing.expectEqual(counts[0] * 2, counts[1]);
    // One alone is the first, and which file lacks the assembly is told.
    var one = try load(gpa, dimer, .{ .assembly = "#1=1" });
    defer one.deinit();
    try std.testing.expectEqual(counts[0], one.subject.entry.atoms.len);
    try std.testing.expectError(error.AssemblyNotFound, loadSeveral(gpa, &.{ dimer, dimer }, .{ .assembly = "#2=7" }, &at));
    try std.testing.expectEqual(@as(usize, 1), at);
}

test "one of several structures is turned about its own middle, then moved" {
    const gpa = std.testing.allocator;
    var at: usize = 0;
    var plain = try loadSeveral(gpa, &.{ tiny, tiny }, .{}, &at);
    defer plain.deinit();
    const turns = [_]models.Step{.{ .model = 2, .by = .{ 0, 0, 90 } }};
    const moves = [_]models.Step{ .{ .model = 2, .by = .{ 10, 0, 0 } }, .{ .model = 2, .by = .{ 0, 5, 0 } } };
    var placed = try loadSeveral(gpa, &.{ tiny, tiny }, .{ .turns = &turns, .moves = &moves }, &at);
    defer placed.deinit();
    const was = plain.subject.entry.atoms;
    const now = placed.subject.entry.atoms;
    const half = was.len / 2;
    var mean: [2][3]f32 = @splat(@splat(0));
    for (was[half..], now[half..]) |a, b| {
        for (0..3) |k| {
            mean[0][k] += a.pos[k] / @as(f32, @floatFromInt(half));
            mean[1][k] += b.pos[k] / @as(f32, @floatFromInt(half));
        }
    }
    for (was[0..half], now[0..half]) |a, b| try std.testing.expectEqual(a.pos, b.pos);
    for (was[half..], now[half..]) |a, b| {
        // A quarter turn about z takes (x, y) to (-y, x).
        try std.testing.expectApproxEqAbs(mean[0][0] + 10 - (a.pos[1] - mean[0][1]), b.pos[0], 1e-3);
        try std.testing.expectApproxEqAbs(mean[0][1] + 5 + (a.pos[0] - mean[0][0]), b.pos[1], 1e-3);
        try std.testing.expectApproxEqAbs(a.pos[2], b.pos[2], 1e-3);
    }
}

test "the pixel look has as many squares as asked for, in the colours given" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const red: style.Rgb = .{ 200, 20, 40 };
    const green: style.Rgb = .{ 20, 120, 60 };
    var options: Options = .{
        .width = 160,
        .height = 120,
        .background = .{ 250, 250, 240 },
        .draw = .{ .style = .atoms, .look = .pixel },
        .pixel_columns = 20,
        .pixel_aspect = 2,
        .pixel_colors = &.{ red, green },
    };
    var image = try rasterize(gpa, &loaded, options);
    defer image.deinit(gpa);
    try std.testing.expectEqual([2]u32{ 160, 120 }, [2]u32{ image.width, image.height });
    // Squares of 8 by 4 pixels, each of one colour.
    var body = false;
    for (0..image.rgba.len / 4) |i| {
        const x = i % 160;
        const y = i / 160;
        const p = image.rgba[i * 4 ..][0..4];
        try std.testing.expectEqualSlices(u8, image.rgba[(y / 4 * 4 * 160 + x / 8 * 8) * 4 ..][0..4], p);
        const paper = std.mem.eql(u8, p[0..3], &options.background.?);
        try std.testing.expect(paper or std.mem.eql(u8, p[0..3], &red) or std.mem.eql(u8, p[0..3], &green));
        body = body or !paper;
    }
    try std.testing.expect(body);
    // An SVG has the same squares, and nothing in another colour.
    options.format = .svg;
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    _ = try write(gpa, &loaded, &out.writer, options);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "scale(8 4)") != null);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "#c81428") != null or std.mem.indexOf(u8, out.written(), "#14783c") != null);
}

test "a cartoon laid over an opaque surface shows, of the residues named alone" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const green: style.Rgb = .{ 0, 255, 0 };
    var options: Options = .{
        .width = 160,
        .height = 120,
        .supersample = 1,
        .see_through = 1,
        .glass = .{ 200, 0, 0 },
        .over_style = .cartoon,
        .over_color = green,
        .draw = .{ .style = .surface, .look = .silhouette },
    };
    const greens = struct {
        fn count(image: *const Image) usize {
            var n: usize = 0;
            var i: usize = 0;
            while (i < image.rgba.len) : (i += 4) n += @intFromBool(image.rgba[i + 1] > 200 and image.rgba[i] < 60);
            return n;
        }
    }.count;
    var plain = try rasterize(gpa, &loaded, options);
    defer plain.deinit(gpa);
    try std.testing.expectEqual(@as(usize, 0), greens(&plain));
    options.over = "polymer";
    var whole = try rasterize(gpa, &loaded, options);
    defer whole.deinit(gpa);
    options.over = "/A:1-2";
    var part = try rasterize(gpa, &loaded, options);
    defer part.deinit(gpa);
    try std.testing.expect(greens(&part) > 0);
    try std.testing.expect(greens(&whole) > greens(&part));
}

test "the chains of a filament take the colours of its strands, under a chain's own" {
    const gpa = std.testing.allocator;
    var text: std.Io.Writer.Allocating = .init(gpa);
    defer text.deinit();
    try text.writer.writeAll(
        \\data_T
        \\loop_
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_entity_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\
    );
    // Five chains on a screw of 100 degrees and 6 Angstrom; one level
    // is missing, and they are not in order.
    const levels = [_]f32{ 0, 5, 1, 4, 3 };
    for (levels, 0..) |level, c| {
        for ([_]vec.Vec3{ .{ 20, 0, 0 }, .{ 23, 2, 0 }, .{ 25, 0, 2 }, .{ 27, 1, 5 }, .{ 24, 3, 7 } }, 1..) |p, seq| {
            const a = std.math.degreesToRadians(100 * level);
            try text.writer.print("C CA ALA {c} 1 {d} {d:.4} {d:.4} {d:.4}\n", .{
                @as(u8, @intCast('A' + c)), seq, p[0] * @cos(a) - p[1] * @sin(a), p[0] * @sin(a) + p[1] * @cos(a), p[2] + 6 * level,
            });
        }
    }
    var loaded = try load(gpa, text.written(), .{});
    defer loaded.deinit();
    const model = &loaded.subject.entry;
    const helix = model.lattice.?.helix;
    try std.testing.expectApproxEqAbs(@as(f32, 100), helix.twist, 0.1);
    try std.testing.expectApproxEqAbs(@as(f32, 6), helix.rise, 0.01);
    const red: style.Rgb = .{ 255, 0, 0 };
    const blue: style.Rgb = .{ 0, 0, 255 };
    // Two colours for four strands: every other one.
    const own = [_]style.ChainColor{ .{ .asym = "D", .rgb = .{ 0, 0, 0 } }, .{ .asym = "*", .rgb = .{ 1, 1, 1 } } };
    const scheme = style.Scheme.init(.{ .strand_colors = &.{ red, blue }, .strands = 4, .copy_colors = &.{red}, .chain_colors = &own }, model, .cartoon);
    for ([_]style.Rgb{ red, blue, blue, .{ 0, 0, 0 }, blue }, model.chains, 0..) |wanted, chain, i| {
        try std.testing.expectEqual(wanted, scheme.chain(chain, i));
    }
}

test "a ring stood up is ranked round its axis from the chain nearest the reader, clockwise from above" {
    // Four chains round the picture's y axis: in front, to the right,
    // behind and to the left.
    var residues: [4][1]structure.Residue = undefined;
    var chains: [4]structure.Chain = undefined;
    const places = [_]vec.Vec3{ .{ 0, 0, 5 }, .{ 5, 0, 0 }, .{ 0, 0, -5 }, .{ -5, 0, 0 } };
    for (&residues, &chains, places, 0..) |*one, *chain, at, i| {
        one[0] = .{ .seq = 1, .kind = .protein, .trace = at, .guide = null };
        chain.* = .{ .asym = "A", .entity = 0, .ordinal = @intCast(i), .residues = one };
    }
    var s: structure.Structure = .{ .arena = .init(std.testing.allocator), .chains = &chains };
    defer s.deinit();
    const view: orient.View = .{ .center = .{ 0, 0, 0 }, .rotation = vec.identity };
    // The picture alone cannot tell front from back.
    try s.rankRound(ringView(view, .{ 0, 1, 0 }, false));
    // Front, then left, behind, right: clockwise seen from above.
    try std.testing.expectEqualSlices(u32, &.{ 0, 3, 2, 1 }, s.ring_rank[0..4]);
    // Looked down, the axis toward the reader, the picture's rule.
    try s.rankRound(ringView(view, .{ 0, 0, 1 }, true));
    var plain: structure.Structure = .{ .arena = .init(std.testing.allocator), .chains = &chains };
    defer plain.deinit();
    try plain.rankRound(view);
    try std.testing.expectEqualSlices(u32, plain.ring_rank[0..4], s.ring_rank[0..4]);
}

test "an assembly is looked at along its symmetry axis when asked to" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, dimer, .{ .assembly = "1", .along = 2 });
    defer loaded.deinit();
    try std.testing.expectApproxEqAbs(@as(f32, 1), @abs(loaded.view.rotation[2][0]), 1e-5);
    try std.testing.expectError(error.NoSymmetryAxis, load(gpa, dimer, .{ .assembly = "1", .along = 3 }));
    // What there is instead: the half turn.
    const found = try symmetryFolds(gpa, &.{dimer}, .{ .assembly = "1", .along = 3 });
    try std.testing.expectEqual(@as(usize, 1), found.count());
    try std.testing.expect(found.isSet(2));
    try std.testing.expectError(error.NoSymmetryAxis, load(gpa, dimer, .{ .along = 2 }));

    // The same, with one operator to a row.
    const split = comptime dimer[0..std.mem.indexOf(u8, dimer, "_pdbx_struct_assembly_gen").?] ++
        \\loop_
        \\_pdbx_struct_assembly_gen.assembly_id
        \\_pdbx_struct_assembly_gen.oper_expression
        \\_pdbx_struct_assembly_gen.asym_id_list
        \\1 1 A,B
        \\1 2 A,B
        \\
    ;
    var rows = try load(gpa, split, .{ .assembly = "1", .along = 2 });
    defer rows.deinit();
    try std.testing.expectApproxEqAbs(@as(f32, 1), @abs(rows.view.rotation[2][0]), 1e-5);
}

test "chalk fills more heavily when asked to" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var sums = [2]u64{ 0, 0 };
    for ([_]f32{ 1, 2 }, &sums) |fill, *sum| {
        var image = try rasterize(gpa, &loaded, .{ .width = 120, .height = 90, .fill = fill, .draw = .{ .look = .chalk, .style = .surface } });
        defer image.deinit(gpa);
        for (image.rgba) |byte| sum.* += byte;
    }
    try std.testing.expect(sums[1] > sums[0]);
}

test "hiding every other chain leaves a chain the ligands deposited with it" {
    const gpa = std.testing.allocator;
    const with_auth =
        \\data_T
        \\loop_
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.auth_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\C CA ALA A A 1 0.0 0.0 0.0
        \\C CA ALA A A 2 3.8 0.0 0.0
        \\C CA ALA A A 3 7.0 2.0 0.5
        \\ZN ZN ZN B A . 3.0 4.0 1.0
        \\
    ;
    var loaded = try load(gpa, with_auth, .{});
    defer loaded.deinit();
    // The ligand has an id of its own, B, and the authors' id of chain A.
    const kept = [_]style.ChainStyle{ .{ .asym = "*", .style = null }, .{ .asym = "A", .style = .cartoon } };
    const alone = [_]style.ChainStyle{.{ .asym = "A", .style = .cartoon }};
    var with_star = try rasterize(gpa, &loaded, .{ .width = 120, .height = 90, .draw = .{ .chain_styles = &kept } });
    defer with_star.deinit(gpa);
    var without = try rasterize(gpa, &loaded, .{ .width = 120, .height = 90, .draw = .{ .chain_styles = &alone } });
    defer without.deinit(gpa);
    try std.testing.expectEqualSlices(u8, without.rgba, with_star.rgba);
}

test "ligands drawn over a see-through surface are not dimmed by it" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var options: Options = .{ .width = 120, .height = 90, .shadow = false, .see_through = 0.5, .glass = .{ 255, 255, 255 }, .draw = .{ .style = .surface, .ligands = .spheres } };
    var under = try rasterize(gpa, &loaded, options);
    defer under.deinit(gpa);
    options.ligands_over = true;
    var over = try rasterize(gpa, &loaded, options);
    defer over.deinit(gpa);
    try std.testing.expect(opaqueCount(&over) > opaqueCount(&under));
}

test "residues named to be over a see-through surface are drawn on it" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var options: Options = .{ .width = 120, .height = 90, .shadow = false, .see_through = 0.5, .glass = .{ 255, 255, 255 }, .draw = .{ .style = .surface, .ligands = .none } };
    var under = try rasterize(gpa, &loaded, options);
    defer under.deinit(gpa);
    options.over = ":1-2";
    var over = try rasterize(gpa, &loaded, options);
    defer over.deinit(gpa);
    try std.testing.expect(opaqueCount(&over) > opaqueCount(&under));
    // A selection that names nothing draws nothing more.
    options.over = ":99";
    var none = try rasterize(gpa, &loaded, options);
    defer none.deinit(gpa);
    try std.testing.expectEqualSlices(u8, under.rgba, none.rgba);
}

test "where an atom is said to be is the middle of its sphere in the picture" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const zinc = [_]style.ChainStyle{ .{ .asym = "*", .style = null }, .{ .asym = "B", .style = null, .ligands = true } };
    const options: Options = .{ .width = 160, .height = 120, .shadow = false, .keep_frame = true, .turn = turnFromDegrees(.{ 10, 30, 0 }), .draw = .{ .ligands = .spheres, .chain_styles = &zinc } };
    var image = try rasterize(gpa, &loaded, options);
    defer image.deinit(gpa);
    var sum = [3]f64{ 0, 0, 0 };
    for (0..image.height) |y| {
        for (0..image.width) |x| {
            const a: f64 = @floatFromInt(image.rgba[(y * image.width + x) * 4 + 3]);
            sum[0] += a * (@as(f64, @floatFromInt(x)) + 0.5);
            sum[1] += a * (@as(f64, @floatFromInt(y)) + 0.5);
            sum[2] += a;
        }
    }
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    try where(gpa, &loaded, options, ":ZN", .atom, &out.writer);
    var fields = std.mem.splitScalar(u8, std.mem.trimEnd(u8, out.written(), "\n"), '\t');
    try std.testing.expectEqualStrings("B", fields.next().?);
    try std.testing.expectEqualStrings("ZN", fields.next().?);
    _ = fields.next();
    try std.testing.expectEqualStrings("ZN", fields.next().?);
    const x = try std.fmt.parseFloat(f64, fields.next().?);
    const y = try std.fmt.parseFloat(f64, fields.next().?);
    try std.testing.expectApproxEqAbs(sum[0] / sum[2], x, 0.1);
    try std.testing.expectApproxEqAbs(sum[1] / sum[2], y, 0.1);
}

test "a mirror image flips the picture and where its atoms are left for right" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const zinc = [_]style.ChainStyle{ .{ .asym = "*", .style = null }, .{ .asym = "B", .style = null, .ligands = true } };
    var found: [2][3]f64 = undefined;
    for ([_]bool{ false, true }, &found) |mirror, *at| {
        const options: Options = .{ .width = 160, .height = 120, .shadow = false, .keep_frame = true, .mirror = mirror, .turn = turnFromDegrees(.{ 10, 30, 0 }), .draw = .{ .ligands = .spheres, .chain_styles = &zinc } };
        var image = try rasterize(gpa, &loaded, options);
        defer image.deinit(gpa);
        var sum = [3]f64{ 0, 0, 0 };
        for (0..image.height) |y| {
            for (0..image.width) |x| {
                const a: f64 = @floatFromInt(image.rgba[(y * image.width + x) * 4 + 3]);
                sum[0] += a * (@as(f64, @floatFromInt(x)) + 0.5);
                sum[1] += a * (@as(f64, @floatFromInt(y)) + 0.5);
                sum[2] += a;
            }
        }
        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        try where(gpa, &loaded, options, ":ZN", .atom, &out.writer);
        var fields = std.mem.splitScalar(u8, std.mem.trimEnd(u8, out.written(), "\n"), '\t');
        for (0..4) |_| _ = fields.next();
        const x = try std.fmt.parseFloat(f64, fields.next().?);
        // Where says where the sphere is drawn, mirrored or not.
        try std.testing.expectApproxEqAbs(sum[0] / sum[2], x, 0.1);
        at.* = .{ x, try std.fmt.parseFloat(f64, fields.next().?), sum[0] / sum[2] };
    }
    // Off the middle, so that the flip moves it.
    try std.testing.expect(@abs(found[0][0] - 80) > 1);
    try std.testing.expectApproxEqAbs(160 - found[0][0], found[1][0], 0.05);
    try std.testing.expectApproxEqAbs(found[0][1], found[1][1], 0.05);
}

test "a mirrored turn reverses x alone and is its own inverse" {
    const t = turnFromDegrees(.{ 10, 30, 50 });
    const m = turnOf(.{ .turn = t, .mirror = true });
    for (0..3) |j| {
        try std.testing.expectEqual(-t[0][j], m[0][j]);
        try std.testing.expectEqual(t[1][j], m[1][j]);
    }
    try std.testing.expectEqual(t, turnOf(.{ .turn = t }));
}

test "where with depth ends each line with the B-factor and the depth of the atoms it places" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const options: Options = .{ .width = 400, .height = 300, .where_depth = true };
    const atoms = loaded.subject.entry.atoms;
    const z_of = struct {
        fn at(view: orient.View, p: vec.Vec3) f32 {
            return view.apply(p)[2];
        }
    }.at;
    const zinc = z_of(loaded.view, atoms[3].pos);
    const chain = (z_of(loaded.view, atoms[0].pos) + z_of(loaded.view, atoms[1].pos) + z_of(loaded.view, atoms[2].pos)) / 3;
    for ([_]struct { by: WhereBy, selection: []const u8, fields: usize, z: f32 }{
        .{ .by = .atom, .selection = ":ZN", .fields = 8, .z = zinc },
        .{ .by = .residue, .selection = ":ZN", .fields = 7, .z = zinc },
        .{ .by = .chain, .selection = "/A", .fields = 5, .z = chain },
    }) |one| {
        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        try where(gpa, &loaded, options, one.selection, one.by, &out.writer);
        var fields: std.ArrayList([]const u8) = .empty;
        defer fields.deinit(gpa);
        var split = std.mem.splitScalar(u8, std.mem.trimEnd(u8, out.written(), "\n"), '\t');
        while (split.next()) |field| try fields.append(gpa, field);
        try std.testing.expectEqual(one.fields, fields.items.len);
        try std.testing.expectEqualStrings("0.00", fields.items[one.fields - 2]);
        try std.testing.expectApproxEqAbs(one.z, try std.fmt.parseFloat(f32, fields.items[one.fields - 1]), 0.051);
    }
}

test "a selection centred on is at the middle of the picture at any zoom, and pan moves it from there" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    for ([_]f32{ 1, 3 }) |zoom| {
        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        const options: Options = .{ .width = 200, .height = 100, .zoom = zoom, .center_on = ":ZN", .pan = .{ 0.1, 0 } };
        try where(gpa, &loaded, options, ":ZN", .atom, &out.writer);
        var fields = std.mem.splitScalar(u8, std.mem.trimEnd(u8, out.written(), "\n"), '\t');
        for (0..4) |_| _ = fields.next();
        try std.testing.expectApproxEqAbs(@as(f32, 120), try std.fmt.parseFloat(f32, fields.next().?), 0.05);
        try std.testing.expectApproxEqAbs(@as(f32, 50), try std.fmt.parseFloat(f32, fields.next().?), 0.05);
    }
}

test "where leaves out hidden atoms and writes a residue's centre when asked to" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    const hidden = [_]style.ChainStyle{.{ .asym = "A", .style = null }};
    try where(gpa, &loaded, .{ .draw = .{ .chain_styles = &hidden } }, "/A", .atom, &out.writer);
    try std.testing.expectEqualStrings("", out.written());
    // Three residues of one atom each: their centres are the atoms.
    try where(gpa, &loaded, .{}, "/A", .residue, &out.writer);
    var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, out.written(), "\n"), '\n');
    var count: usize = 0;
    while (lines.next()) |line| : (count += 1) {
        try std.testing.expectEqual(@as(usize, 4), std.mem.count(u8, line, "\t"));
    }
    try std.testing.expectEqual(@as(usize, 3), count);
}

test "where writes each polymer residue's B-factor last when asked to" {
    const gpa = std.testing.allocator;
    const scored =
        \\data_T
        \\loop_
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\_atom_site.B_iso_or_equiv
        \\N N ALA A 1 -1.0 0.5 0.0 90.5
        \\C CA ALA A 1 0.0 0.0 0.0 90.5
        \\C CA ALA A 2 3.8 0.0 0.0 71.25
        \\C CA ALA A 3 7.0 2.0 0.5 42.0
        \\ZN ZN ZN B . 3.0 4.0 1.0 20.0
        \\
    ;
    var loaded = try load(gpa, scored, .{});
    defer loaded.deinit();
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    // The ion is no polymer residue and has no line.
    try where(gpa, &loaded, .{}, "all", .b_factor, &out.writer);
    var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, out.written(), "\n"), '\n');
    for ([_][]const u8{ "90.50", "71.25", "42.00" }) |b| {
        const line = lines.next().?;
        var fields = std.mem.splitScalar(u8, line, '\t');
        for (0..5) |_| _ = fields.next().?;
        try std.testing.expectEqualStrings(b, fields.next().?);
        const rgb = fields.next().?;
        try std.testing.expectEqual(@as(usize, 7), rgb.len);
        try std.testing.expectEqual('#', rgb[0]);
        _ = try std.fmt.parseInt(u24, rgb[1..], 16);
        const ss = fields.next().?;
        try std.testing.expect(ss.len == 1 and std.mem.indexOfScalar(u8, "HE-", ss[0]) != null);
        try std.testing.expectEqual(@as(?[]const u8, null), fields.next());
    }
    try std.testing.expectEqual(@as(?[]const u8, null), lines.next());

    // The colour is the one the picture gives the residue: here, of pLDDT.
    out.clearRetainingCapacity();
    try where(gpa, &loaded, .{ .draw = .{ .color = .plddt } }, "all", .b_factor, &out.writer);
    const first = std.mem.sliceTo(out.written(), '\n');
    const rgb = style.plddt(90.5);
    var expected: [7]u8 = undefined;
    _ = try std.fmt.bufPrint(&expected, "#{x:0>2}{x:0>2}{x:0>2}", .{ rgb[0], rgb[1], rgb[2] });
    try std.testing.expect(std.mem.indexOf(u8, first, &expected) != null);
}

/// An ideal alpha helix of twelve CA atoms (radius 2.3 A, rise 1.5 A,
/// 100 degrees a residue), with `records` before it.
fn helixEntry(gpa: std.mem.Allocator, records: []const u8) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(gpa);
    errdefer out.deinit();
    try out.writer.print("data_SS\n{s}loop_\n_atom_site.type_symbol\n_atom_site.label_atom_id\n_atom_site.label_comp_id\n_atom_site.label_asym_id\n_atom_site.label_seq_id\n_atom_site.Cartn_x\n_atom_site.Cartn_y\n_atom_site.Cartn_z\n", .{records});
    for (0..12) |k| {
        const angle = @as(f32, @floatFromInt(k)) * std.math.degreesToRadians(100.0);
        try out.writer.print("C CA ALA A {d} {d:.3} {d:.3} {d:.3}\n", .{ k + 1, 2.3 * @cos(angle), 2.3 * @sin(angle), 1.5 * @as(f32, @floatFromInt(k)) });
    }
    return out.toOwnedSlice();
}

/// The secondary structure `where` gives each residue, H, E or -, in turn.
fn ssLetters(gpa: std.mem.Allocator, source: []const u8, ss: SsSource) ![12]u8 {
    var loaded = try load(gpa, source, .{ .ss = ss });
    defer loaded.deinit();
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    try where(gpa, &loaded, .{ .ss = ss }, "all", .b_factor, &out.writer);
    var letters: [12]u8 = undefined;
    var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, out.written(), "\n"), '\n');
    for (&letters) |*letter| {
        const line = lines.next().?;
        letter.* = line[line.len - 1];
    }
    try std.testing.expectEqual(@as(?[]const u8, null), lines.next());
    return letters;
}

test "--ss takes the file's records, geometry, or the records and geometry where they are missing" {
    const gpa = std.testing.allocator;
    // The file calls the helix a strand: the records and geometry differ.
    const recorded = try helixEntry(gpa,
        \\_struct_sheet_range.sheet_id A
        \\_struct_sheet_range.id 1
        \\_struct_sheet_range.beg_label_asym_id A
        \\_struct_sheet_range.beg_label_seq_id 3
        \\_struct_sheet_range.end_label_asym_id A
        \\_struct_sheet_range.end_label_seq_id 10
        \\
    );
    defer gpa.free(recorded);
    try std.testing.expectEqualStrings("--EEEEEEEE--", &try ssLetters(gpa, recorded, .auto));
    try std.testing.expectEqualStrings("--EEEEEEEE--", &try ssLetters(gpa, recorded, .file));
    const computed = try ssLetters(gpa, recorded, .compute);
    try std.testing.expect(std.mem.indexOfScalar(u8, &computed, 'E') == null);
    for (computed[2..10]) |letter| try std.testing.expectEqual('H', letter);

    // A file that records nothing: coil with file, a helix otherwise.
    const bare = try helixEntry(gpa, "");
    defer gpa.free(bare);
    try std.testing.expectEqualStrings("------------", &try ssLetters(gpa, bare, .file));
    try std.testing.expectEqualStrings(&computed, &try ssLetters(gpa, bare, .auto));
    try std.testing.expectEqualStrings(&computed, &try ssLetters(gpa, bare, .compute));
    var loaded = try load(gpa, bare, .{ .ss = .file });
    defer loaded.deinit();
    try std.testing.expect(!loaded.summary().assigned_ss);
}

test "render writes a deterministic SVG" {
    var first: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer first.deinit();
    const summary = try render(std.testing.allocator, tiny, &first.writer, .{ .format = .svg, .width = 400, .height = 300 });
    try std.testing.expectEqual(@as(usize, 3), summary.residues);
    try std.testing.expectEqual(@as(usize, 1), summary.hetero_atoms);
    try std.testing.expect(summary.assigned_ss);
    try std.testing.expect(std.mem.startsWith(u8, first.written(), "<svg "));
    try std.testing.expect(std.mem.endsWith(u8, first.written(), "</svg>\n"));
    for ([_][]const u8{ "shadow", "fill", "shade", "gloss", "ink", "fog" }) |layer| {
        var buffer: [32]u8 = undefined;
        const group = try std.fmt.bufPrint(&buffer, "<g id=\"{s}\">", .{layer});
        try std.testing.expectEqual(@as(usize, 1), std.mem.count(u8, first.written(), group));
    }

    var second: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer second.deinit();
    _ = try render(std.testing.allocator, tiny, &second.writer, .{ .format = .svg, .width = 400, .height = 300 });
    try std.testing.expectEqualStrings(first.written(), second.written());
}

test "a plain SVG has shapes of its own in every look, and no glass" {
    const gpa = std.testing.allocator;
    const cases = [_]Options{
        .{ .format = .svg, .svg = .plain, .width = 200, .height = 150 },
        .{ .format = .svg, .svg = .plain, .width = 200, .height = 150, .draw = .{ .look = .soft } },
        .{ .format = .svg, .svg = .plain, .width = 200, .height = 150, .see_through = 0.4 },
    };
    for (cases) |options| {
        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        _ = try render(gpa, tiny, &out.writer, options);
        try std.testing.expect(std.mem.indexOf(u8, out.written(), "<circle") != null);
        try std.testing.expect(std.mem.indexOf(u8, out.written(), "<g id=\"fill\">") == null);
    }
}

/// Whether `text` has a group of layers named `id`.
fn hasLayer(text: []const u8, id: []const u8) !bool {
    var buffer: [40]u8 = undefined;
    return std.mem.indexOf(u8, text, try std.fmt.bufPrint(&buffer, "<g id=\"{s}\"", .{id})) != null;
}

test "the light has a direction in the looks that are shaded, and colours in some" {
    const gpa = std.testing.allocator;
    for (std.enums.values(style.Look)) |look| {
        if (look == .auto) continue;
        // Characters are coarse.
        const side: u32 = if (look == .ascii) 5 else 1;
        const base: Options = .{ .width = 80 * side, .height = 60 * side, .colors = 0, .supersample = 1, .shadow = false, .draw = .{ .look = look, .style = .surface } };
        var moved = base;
        moved.draw.lighting.from = .{ 0.8, -0.6, 0.1 };
        var colored = base;
        colored.draw.lighting.color = .{ 255, 160, 60 };
        colored.draw.lighting.shade_color = .{ 60, 80, 200 };
        var two = base;
        two.draw.lighting.second = .{ 0.8, -0.6, 0.1 };
        const unlit = switch (look) {
            .flat, .silhouette, .cutout, .line, .contour, .papercut => true,
            else => false,
        };
        for ([_]Options{ moved, colored, two }, [_]bool{ !unlit, paint.takesColor(.{ .look = look }), !unlit and look != .gingerbread }) |given, changes| {
            var plain: std.Io.Writer.Allocating = .init(gpa);
            defer plain.deinit();
            var other: std.Io.Writer.Allocating = .init(gpa);
            defer other.deinit();
            _ = try render(gpa, tiny, &plain.writer, base);
            _ = try render(gpa, tiny, &other.writer, given);
            // A flat colour is lit a little by a second light.
            if (look == .flat and given.draw.lighting.second != null) continue;
            errdefer std.debug.print("{t}\n", .{look});
            try std.testing.expectEqual(changes, !std.mem.eql(u8, plain.written(), other.written()));
        }
    }
}

test "a lamp shines, lights what is near it, and is nothing in a look without colours of the light" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const base: Options = .{ .width = 80, .height = 60, .supersample = 1, .shadow = false, .background = .{ 0, 0, 0 }, .draw = .{ .style = .surface } };
    for ([_]style.Look{ .soft, .toon, .hatch }) |look| {
        var plain = base;
        plain.draw.look = look;
        var lit = plain;
        lit.lamps = &.{.{ .selection = "~:NOT", .rgb = .{ 255, 0, 0 } }};
        var none = lit;
        none.lamps = &.{.{ .selection = ":NOT", .rgb = .{ 255, 0, 0 } }};
        var images: [3]Image = undefined;
        for (&images, [_]Options{ plain, lit, none }) |*image, given| image.* = try rasterize(gpa, &loaded, given);
        defer for (&images) |*image| image.deinit(gpa);
        try std.testing.expectEqualSlices(u8, images[0].rgba, images[2].rgba);
        try std.testing.expectEqual(look == .hatch, std.mem.eql(u8, images[0].rgba, images[1].rgba));
        if (look == .hatch) continue;
        // The halo reaches past the shapes, in the lamp's own colour.
        var red: usize = 0;
        for (0..images[0].rgba.len / 4) |i| {
            const before = images[0].rgba[i * 4 ..][0..3];
            const after = images[1].rgba[i * 4 ..][0..3];
            if (before[0] == 0 and before[1] == 0 and before[2] == 0 and after[0] > 20 and after[1] == 0) red += 1;
        }
        try std.testing.expect(red > 10);
    }
}

test "an SVG lit in colours by two lights has layers for the second" {
    const gpa = std.testing.allocator;
    for ([_]style.Look{ .toon, .soft }) |look| {
        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        _ = try render(gpa, tiny, &out.writer, .{ .format = .svg, .width = 200, .height = 150, .draw = .{ .look = look, .style = .surface, .lighting = .{
            .from = .{ 0, 1, 0.5 },
            .shade_color = .{ 60, 80, 200 },
            .second = .{ 0, -1, 0.3 },
            .second_color = .{ 255, 0, 0 },
        } } });
        for ([_][]const u8{ "fill", "shade", "light-2", "gloss-2" }) |layer| {
            errdefer std.debug.print("{t} {s}\n", .{ look, layer });
            try std.testing.expect(try hasLayer(out.written(), layer));
        }
    }
}

test "an SVG has every look in layers of its own" {
    const gpa = std.testing.allocator;
    const cases = [_]struct { style.Look, []const []const u8, []const []const u8 }{
        .{ .toon, &.{ "shadow", "fill", "shade", "gloss", "ink", "fog" }, &.{ "border", "dots", "lines", "glow", "grain" } },
        .{ .soft, &.{ "shadow", "fill", "shade", "gloss", "fog" }, &.{"ink"} },
        .{ .sticker, &.{ "shadow", "border", "fill", "ink" }, &.{"glow"} },
        .{ .sketch, &.{ "shadow", "fill", "shade", "ink" }, &.{"gloss"} },
        .{ .comic, &.{ "fill", "shade", "dots", "contact", "ink" }, &.{"lines"} },
        .{ .hatch, &.{ "fill", "lines", "ink" }, &.{ "shadow", "shade", "fog" } },
        .{ .blueprint, &.{ "paper", "fill", "ink" }, &.{ "shadow", "glow" } },
        .{ .chalk, &.{ "fill", "ink", "grain" }, &.{"shadow"} },
        .{ .neon, &.{ "fill", "glow", "ink" }, &.{ "shadow", "scan" } },
        .{ .cyber, &.{ "paper", "fill", "scan", "gloss", "glow", "ink" }, &.{"shadow"} },
        .{ .line, &.{"outline"}, &.{ "shadow", "fill", "ink", "contour" } },
        .{ .contour, &.{ "shadow", "fill", "contour", "outline" }, &.{ "shade", "ink", "fog" } },
        .{ .papercut, &.{ "sheet-1", "sheet-2" }, &.{ "fill", "ink", "outline" } },
        .{ .stained, &.{ "shadow", "panes", "lead" }, &.{ "fill", "shade", "ink" } },
        .{ .engraving, &.{ "fill", "lines", "ink" }, &.{ "shadow", "shade", "fog" } },
        .{ .origami, &.{ "shadow", "faces", "outline" }, &.{ "fill", "shade", "ink" } },
        .{ .wagara, &.{ "shadow", "fill", "figures", "shade", "ink" }, &.{ "lines", "gloss" } },
        .{ .pixel, &.{"pixels"}, &.{ "fill", "ink" } },
    };
    for (cases) |case| {
        const look, const has, const lacks = case;
        var texts: [2]std.Io.Writer.Allocating = .{ .init(gpa), .init(gpa) };
        defer for (&texts) |*text| text.deinit();
        for (&texts) |*text| {
            const summary = try render(gpa, tiny, &text.writer, .{ .format = .svg, .width = 200, .height = 150, .draw = .{ .look = look } });
            try std.testing.expectEqual(look, summary.look);
        }
        const text = texts[0].written();
        try std.testing.expectEqualStrings(text, texts[1].written());
        for (has) |id| try std.testing.expect(try hasLayer(text, id));
        for (lacks) |id| try std.testing.expect(!try hasLayer(text, id));
        try std.testing.expectEqual(std.mem.count(u8, text, "<g"), std.mem.count(u8, text, "</g>"));
        try std.testing.expect(std.mem.indexOf(u8, text, "nan") == null);
        try std.testing.expect(std.mem.endsWith(u8, text, "</svg>\n"));
    }
}

test "an SVG taken apart has a group for each chain and ligand" {
    const gpa = std.testing.allocator;
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    for (std.enums.values(style.Look)) |look| {
        if (!shaded.draws(look)) continue;
        for ([2]?f32{ null, 0.4 }) |glass| {
            if (glass != null and look != .toon and look != .soft and look != .pixel) continue;
            const options: Options = .{ .format = .svg, .svg = .chains, .width = 120, .height = 90, .see_through = glass, .draw = .{ .look = look, .style = if (glass != null) .surface else .cartoon } };
            var texts: [2]std.Io.Writer.Allocating = .{ .init(arena), .init(arena) };
            for (&texts) |*text| _ = try render(gpa, tiny, &text.writer, options);
            const text = texts[0].written();
            try std.testing.expectEqualStrings(text, texts[1].written());
            try std.testing.expectEqual(std.mem.count(u8, text, "<g"), std.mem.count(u8, text, "</g>"));
            // No id is given twice.
            var ids: std.StringHashMapUnmanaged(void) = .empty;
            var rest = std.mem.splitSequence(u8, text, " id=\"");
            _ = rest.next();
            while (rest.next()) |after| {
                const entry = try ids.getOrPut(arena, after[0..std.mem.indexOfScalar(u8, after, '"').?]);
                try std.testing.expect(!entry.found_existing);
            }
            if (glass != null) {
                try std.testing.expect(look == .pixel or ids.contains("glass-chain-A"));
                continue;
            }
            const sheet = look == .papercut;
            try std.testing.expect(ids.contains(if (sheet) "sheet-1-chain-A" else "chain-A"));
            try std.testing.expect(!ids.contains("fill") and !ids.contains("rest"));
        }
    }
}

test "an SVG in pixels has the squares of the PNG" {
    const gpa = std.testing.allocator;
    // A width that is no whole number of large pixels.
    const options: Options = .{ .width = 203, .height = 150, .shadow = false, .draw = .{ .look = .pixel } };
    var loaded = try load(gpa, tiny, options);
    defer loaded.deinit();
    var image = try rasterize(gpa, &loaded, options);
    defer image.deinit(gpa);
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    var vector = options;
    vector.format = .svg;
    _ = try write(gpa, &loaded, &out.writer, vector);

    // Paint the rectangles of each path again.
    const cell: u32 = @intFromFloat(gridOfLook(options, .pixel).wide);
    const again = try gpa.alloc(u8, image.rgba.len);
    defer gpa.free(again);
    @memset(again, 0);
    var paths = std.mem.splitSequence(u8, out.written(), "<path fill=\"#");
    _ = paths.next();
    while (paths.next()) |path| {
        const rgb = try std.fmt.parseInt(u24, path[0..6], 16);
        const from = std.mem.indexOf(u8, path, " d=\"").? + 4;
        var squares = std.mem.tokenizeAny(u8, path[from..std.mem.indexOfScalarPos(u8, path, from, '"').?], "Mhvz -");
        while (squares.next()) |first| {
            const x = try std.fmt.parseInt(usize, first, 10);
            const y = try std.fmt.parseInt(usize, squares.next().?, 10);
            const wide = try std.fmt.parseInt(usize, squares.next().?, 10);
            const high = try std.fmt.parseInt(usize, squares.next().?, 10);
            try std.testing.expectEqual(wide, try std.fmt.parseInt(usize, squares.next().?, 10));
            for (y * cell..@min((y + high) * cell, image.height)) |py| for (x * cell..@min((x + wide) * cell, image.width)) |px| {
                const pixel = again[(py * image.width + px) * 4 ..][0..4];
                try std.testing.expectEqual(@as(u8, 0), pixel[3]);
                pixel.* = .{ @intCast(rgb >> 16), @truncate(rgb >> 8), @truncate(rgb), 255 };
            };
        }
    }
    try std.testing.expectEqualSlices(u8, image.rgba, again);
}

test "glass in an SVG lies between what is under and over it" {
    const gpa = std.testing.allocator;
    const base: Options = .{ .format = .svg, .width = 200, .height = 150, .see_through = 0.4, .within = .cartoon, .over = ":ZN", .draw = .{ .style = .surface } };
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    _ = try render(gpa, tiny, &out.writer, base);
    var last: usize = 0;
    for ([_][]const u8{ "<g id=\"under-fill\">", "<g id=\"glass-shadow\">", "<g id=\"glass\" opacity=\"0.400\">", "<g id=\"glass-fill\">", "<g id=\"over-fill\">" }) |layer| {
        const at = std.mem.indexOf(u8, out.written(), layer) orelse return error.TestUnexpectedResult;
        try std.testing.expect(at >= last);
        last = at;
    }
    try std.testing.expect(!try hasLayer(out.written(), "glass-rim"));

    var rimmed: std.Io.Writer.Allocating = .init(gpa);
    defer rimmed.deinit();
    var options = base;
    options.glass_rim = 1;
    options.glass_rim_color = .{ 255, 255, 255 };
    _ = try render(gpa, tiny, &rimmed.writer, options);
    try std.testing.expect(try hasLayer(rimmed.written(), "glass-rim"));

    // The one border of a sticker is behind it all; pixels are squares.
    for ([_]struct { style.Look, []const u8 }{ .{ .sticker, "glass-border" }, .{ .pixel, "pixels" }, .{ .cyber, "glass-glow" } }) |case| {
        var other: std.Io.Writer.Allocating = .init(gpa);
        defer other.deinit();
        options = base;
        options.draw.look = case[0];
        _ = try render(gpa, tiny, &other.writer, options);
        try std.testing.expect(try hasLayer(other.written(), case[1]));
        try std.testing.expectEqual(std.mem.count(u8, other.written(), "<g"), std.mem.count(u8, other.written(), "</g>"));
    }
}

test "a shaded SVG takes the options of a PNG" {
    const gpa = std.testing.allocator;
    const base: Options = .{ .format = .svg, .width = 200, .height = 150 };
    var usual: std.Io.Writer.Allocating = .init(gpa);
    defer usual.deinit();
    _ = try render(gpa, tiny, &usual.writer, base);
    var cases: [9]Options = @splat(base);
    cases[0].zoom = 2;
    cases[1].pan = .{ 0.2, 0 };
    cases[2].outline = 3;
    cases[3].contrast = 2;
    cases[4].saturation = 0;
    cases[5].fog = 0;
    cases[6].occlusion = 0;
    cases[7].ink = .{ 200, 0, 0 };
    cases[8].draw.look = .flat;
    for (cases) |options| {
        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        _ = try render(gpa, tiny, &out.writer, options);
        try std.testing.expect(!std.mem.eql(u8, usual.written(), out.written()));
    }
    // What is turned off has no shapes, and what is given is used as it is.
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    var bare = base;
    bare.shadow = false;
    bare.gloss = 0;
    bare.outline = 0;
    bare.fog = 0;
    bare.background = .{ 1, 2, 3 };
    _ = try render(gpa, tiny, &out.writer, bare);
    for ([_][]const u8{ "shadow", "gloss", "ink" }) |layer| {
        var buffer: [32]u8 = undefined;
        try std.testing.expect(std.mem.indexOf(u8, out.written(), try std.fmt.bufPrint(&buffer, "id=\"{s}\"", .{layer})) == null);
    }
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "<rect width=\"100%\" height=\"100%\" fill=\"#010203\"/>") != null);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "nan") == null);
}

test "the labels laid out alone are where the picture paints them" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const labels = [_]annotate.Label{ .{ .selection = "/A:2" }, .{ .selection = "/A:1", .offset = .{ 2, -1 } } };
    const options: Options = .{ .width = 300, .height = 200, .zoom = 1.3, .pan = .{ 0.1, 0 }, .steady = true, .annotations = .{ .labels = &labels, .legend = .{ .at = .{ 0.5, 0.5 } }, .scale_bar = 0, .scale_bar_at = .{ .corner = .@"top-left" } } };
    var alone: overlay.Overlay = .init(gpa);
    defer alone.deinit();
    _ = try annotationsOf(gpa, &loaded, options, &alone);
    var image = try rasterize(gpa, &loaded, options);
    defer image.deinit(gpa);
    var drawn: overlay.Overlay = .init(gpa);
    defer drawn.deinit();
    _ = try annotate.build(gpa, pictureOf(&loaded, options, image.style, image.scale, image.origin, image.width, image.height, paperOf(options, image.look)), options.annotations, &drawn);
    try std.testing.expectEqual(drawn.marks.items.len, alone.marks.items.len);
    try std.testing.expectEqual(@as(usize, 4), alone.marks.items.len);
    for (drawn.marks.items, alone.marks.items) |a, b| {
        try std.testing.expectEqual(a.role, b.role);
        for (a.box, b.box) |x, y| try std.testing.expectApproxEqAbs(x, y, 0.01);
    }
    // The label with an offset has its middle that many letters away.
    for (alone.marks.items) |m| {
        if (m.role != .label or m.index != 1) continue;
        try std.testing.expectApproxEqAbs(m.anchor[0] + 2 * alone.letters, (m.box[0] + m.box[2]) / 2, 0.01);
        try std.testing.expectApproxEqAbs(m.anchor[1] - alone.letters, (m.box[1] + m.box[3]) / 2, 0.01);
    }
}

test "labels, a legend and a scale bar are written into an SVG and painted into a PNG" {
    const gpa = std.testing.allocator;
    const labels = [_]annotate.Label{ .{ .selection = "/A:2" }, .{ .selection = "/A", .text = "chain <A>" }, .{ .selection = ":ZN", .offset = .{ 2, -1 } } };
    const asked: annotate.Asked = .{ .labels = &labels, .legend = .{ .corner = .@"top-left" }, .scale_bar = 0 };
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    _ = try render(gpa, tiny, &out.writer, .{ .format = .svg, .annotations = asked });
    const written = out.written();
    for ([_][]const u8{ "<g id=\"labels\"", ">Ala2</text>", ">chain &lt;A&gt;</text>", ">ZN</text>", "<g id=\"legend\"", "<g id=\"scale-bar\"", " Å</text>" }) |part| {
        if (std.mem.indexOf(u8, written, part) == null) {
            std.debug.print("missing {s}\n", .{part});
            return error.TestUnexpectedResult;
        }
    }
    try std.testing.expect(std.mem.endsWith(u8, written, "</g>\n</svg>\n"));

    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const options = sized(&loaded, .{ .width = 300, .height = 200 });
    var plain = try rasterize(gpa, &loaded, options);
    defer plain.deinit(gpa);
    var with = options;
    with.annotations = asked;
    var labelled = try rasterizeAnnotated(gpa, &loaded, with, null);
    defer labelled.deinit(gpa);
    try std.testing.expectEqual(plain.width, labelled.width);
    var changed: usize = 0;
    for (0..plain.rgba.len / 4) |i| {
        if (!std.mem.eql(u8, plain.rgba[i * 4 ..][0..4], labelled.rgba[i * 4 ..][0..4])) changed += 1;
    }
    try std.testing.expect(changed > 300);
}

test "an SVG has the silhouette look and the border of a plain sticker" {
    const gpa = std.testing.allocator;
    var flat: std.Io.Writer.Allocating = .init(gpa);
    defer flat.deinit();
    const summary = try render(gpa, tiny, &flat.writer, .{ .format = .svg, .draw = .{ .look = .silhouette } });
    try std.testing.expectEqual(style.Look.silhouette, summary.look);
    try std.testing.expect(std.mem.startsWith(u8, flat.written(), "<svg "));
    try std.testing.expect(std.mem.endsWith(u8, flat.written(), "</svg>\n"));
    // The chain and the zinc: a path each, and nothing else.
    try std.testing.expectEqual(@as(usize, 2), std.mem.count(u8, flat.written(), "<path "));

    var plain: std.Io.Writer.Allocating = .init(gpa);
    defer plain.deinit();
    _ = try render(gpa, tiny, &plain.writer, .{ .format = .svg, .svg = .plain });
    var sticker: std.Io.Writer.Allocating = .init(gpa);
    defer sticker.deinit();
    _ = try render(gpa, tiny, &sticker.writer, .{ .format = .svg, .svg = .plain, .draw = .{ .look = .sticker } });
    // The border and its shadow go behind the same drawing.
    try std.testing.expectEqual(@as(usize, 0), std.mem.count(u8, plain.written(), "fill=\"#fff\""));
    try std.testing.expectEqual(@as(usize, 1), std.mem.count(u8, sticker.written(), "<path fill=\"#fff\""));
    try std.testing.expectEqual(@as(usize, 1), std.mem.count(u8, sticker.written(), "fill-opacity=\".2\""));
    try std.testing.expectEqual(
        std.mem.count(u8, plain.written(), "<path ") + 2,
        std.mem.count(u8, sticker.written(), "<path "),
    );
}

test "an SVG has the cutout look, shapes without a line" {
    const gpa = std.testing.allocator;
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    const summary = try render(gpa, tiny, &out.writer, .{ .format = .svg, .draw = .{ .look = .cutout } });
    try std.testing.expectEqual(style.Look.cutout, summary.look);
    try std.testing.expectEqual(@as(usize, 2), std.mem.count(u8, out.written(), "<path "));
    try std.testing.expectEqual(@as(usize, 0), std.mem.count(u8, out.written(), " stroke=\""));
}

test "render writes a deterministic PNG in every style and look" {
    const gpa = std.testing.allocator;
    for (std.enums.values(style.Style)) |chosen| {
        for (std.enums.values(style.Look)) |look| {
            var first: std.Io.Writer.Allocating = .init(gpa);
            defer first.deinit();
            const options: Options = .{
                .format = .png,
                .width = 64,
                .height = 48,
                .supersample = 2,
                .colors = if (look == .soft or look == .neon) 0 else 64,
                .draw = .{ .style = chosen, .look = look },
            };
            _ = try render(gpa, tiny, &first.writer, options);
            try std.testing.expectEqualStrings("\x89PNG", first.written()[0..4]);
            var second: std.Io.Writer.Allocating = .init(gpa);
            defer second.deinit();
            _ = try render(gpa, tiny, &second.writer, options);
            try std.testing.expectEqualSlices(u8, first.written(), second.written());
        }
    }
}

const carbon_dioxide =
    \\data_CO2
    \\_chem_comp.id CO2
    \\loop_
    \\_chem_comp_atom.atom_id
    \\_chem_comp_atom.type_symbol
    \\_chem_comp_atom.pdbx_model_Cartn_x_ideal
    \\_chem_comp_atom.pdbx_model_Cartn_y_ideal
    \\_chem_comp_atom.pdbx_model_Cartn_z_ideal
    \\C C 0.0 0.0 0.0
    \\O1 O 1.16 0.0 0.0
    \\O2 O -1.16 0.0 0.0
    \\loop_
    \\_chem_comp_bond.atom_id_1
    \\_chem_comp_bond.atom_id_2
    \\_chem_comp_bond.value_order
    \\C O1 DOUB
    \\C O2 DOUB
    \\
;

test "a trimmed picture of a small molecule is as small as it" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, carbon_dioxide, .{});
    defer loaded.deinit();
    const options: Options = .{ .width = 400, .height = 400, .scale = 40, .trim = true, .trim_margin = 0, .shadow = false, .outline = 0, .transparent = true };
    var image = try rasterize(gpa, &loaded, sized(&loaded, options));
    defer image.deinit(gpa);
    // No more than a tenth of an Angstrom is empty on any side.
    const body = image.body.?;
    for ([_]u32{ body[0], body[1], image.width - body[2], image.height - body[3] }) |empty| try std.testing.expect(empty <= 5);
    try std.testing.expect(image.height < image.width / 2);
    // The scale is still that of a picture six Angstroms wide or more.
    const fitted: Options = .{ .width = 400, .height = 400, .trim = true, .trim_margin = 0, .shadow = false, .outline = 0 };
    try std.testing.expectApproxEqAbs(400.0 / 6.0, sized(&loaded, fitted).scale.?, 0.1);
}

test "the options for ligands reach a chemical component" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, carbon_dioxide, .{});
    defer loaded.deinit();
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const c = &loaded.subject.compound;
    const red: style.Rgb = .{ 255, 0, 0 };
    const plain = try scene.compoundColors(arena, c, .{});
    const ligand = try scene.compoundColors(arena, c, .{ .ligand_colors = &.{.{ .id = "co2", .rgb = red }} });
    for (ligand) |rgb| try std.testing.expectEqual(red, rgb);
    const whole = try scene.compoundColors(arena, c, .{ .paints = &.{.{ .selection = "all", .rgb = red }} });
    try std.testing.expectEqual(red, whole[0]);
    try std.testing.expectEqual(plain[1], whole[1]);
    const one = try scene.compoundColors(arena, c, .{ .paints = &.{.{ .selection = "@O2", .rgb = red }} });
    try std.testing.expectEqualSlices(style.Rgb, &.{ plain[0], plain[1], red }, one);
    // What names nothing of it is said to.
    try std.testing.expect(!try selectsNothing(gpa, &loaded, ":CO2", .label));
    try std.testing.expect(try selectsNothing(gpa, &loaded, ":HEM", .label));
    try std.testing.expect(!namesNoLigand(&loaded, "co2") and namesNoLigand(&loaded, "HEM"));
    try std.testing.expect(namesNoChain(&loaded, "*", .label, .polymer));

    // Larger, in the space it takes too.
    const usual = extent(&loaded, .{});
    const large = extent(&loaded, .{ .draw = .{ .ligand_scale = 4 } });
    try std.testing.expect(large.max[0] - large.min[0] > usual.max[0] - usual.min[0]);
    try std.testing.expectEqual(usual, extent(&loaded, .{ .keep_frame = true, .draw = .{ .ligand_scale = 4 } }));
    var covered: [2]usize = .{ 0, 0 };
    for ([_]f32{ 1, 2 }, &covered) |scale, *count| {
        var image = try rasterize(gpa, &loaded, .{ .width = 80, .height = 60, .scale = 10, .shadow = false, .outline = 0, .transparent = true, .draw = .{ .ligand_scale = scale } });
        defer image.deinit(gpa);
        for (0..80 * 60) |k| count.* += @intFromBool(image.rgba[4 * k + 3] > 0);
    }
    try std.testing.expect(covered[1] > 2 * covered[0]);
}

test "a paint of whole residues colours an ion, which has no carbon" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny_head ++
        \\
        \\C CA ALA A 1 0.0 0.0 0.0
        \\CA CA CA B . 9.0 0.0 0.0
        \\S S SO4 C . 0.0 9.0 0.0
        \\O O1 SO4 C . 1.5 9.0 0.0
        \\
    , .{});
    defer loaded.deinit();
    const model = &loaded.subject.entry;
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const red: style.Rgb = .{ 255, 0, 0 };
    const draw: style.Options = .{ .paints = &.{.{ .selection = ":CA | :SO4", .rgb = red }} };
    for ([_]style.Style{ .cartoon, .atoms }) |chosen| {
        var scheme = style.Scheme.init(draw, model, chosen);
        scheme.painted = try scene.painted(arena_state.allocator(), model, draw);
        for (model.atoms[1..]) |atom| try std.testing.expectEqual(red, scheme.ligand(atom));
    }
}

test "a chemical component is drawn in both formats" {
    const gpa = std.testing.allocator;
    for ([_]Format{ .png, .svg }) |format| {
        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        const summary = try render(gpa, carbon_dioxide, &out.writer, .{ .format = format, .width = 80, .height = 60 });
        try std.testing.expectEqual(@as(usize, 3), summary.atoms);
        try std.testing.expect(out.written().len > 100);
    }

    // Where its atoms are: one line each by name, one at their centre.
    var loaded = try load(gpa, carbon_dioxide, .{});
    defer loaded.deinit();
    var places: std.Io.Writer.Allocating = .init(gpa);
    defer places.deinit();
    try where(gpa, &loaded, .{ .width = 80, .height = 60 }, "all", .atom, &places.writer);
    try where(gpa, &loaded, .{ .width = 80, .height = 60 }, "@O2", .atom, &places.writer);
    try where(gpa, &loaded, .{ .width = 80, .height = 60 }, "ligand", .residue, &places.writer);
    var lines = std.mem.tokenizeScalar(u8, places.written(), '\n');
    for ([_][]const u8{ "-\tCO2\t1\tC\t40.0\t30.0", "-\tCO2\t1\tO1\t", "-\tCO2\t1\tO2\t", "-\tCO2\t1\tO2\t", "-\tCO2\t1\t40.0\t30.0" }) |start| {
        try std.testing.expect(std.mem.startsWith(u8, lines.next().?, start));
    }
    try std.testing.expect(lines.next() == null);
}

test "turning the view by a full circle changes nothing" {
    const m = turnFromDegrees(.{ 360, 360, 360 });
    for (0..3) |i| {
        for (0..3) |j| try std.testing.expectApproxEqAbs(vec.identity[i][j], m[i][j], 1e-5);
    }
    const quarter = turnFromDegrees(.{ 0, 0, 90 });
    // The picture's x axis now takes what was along -y.
    try std.testing.expectApproxEqAbs(@as(f32, -1), vec.apply(quarter, .{ 0, 1, 0 })[0], 1e-5);
}

/// Lays a picture with transparency onto a plain background, in place.
pub fn flatten(rgba: []u8, background: style.Rgb) void {
    var i: usize = 0;
    while (i + 4 <= rgba.len) : (i += 4) {
        const alpha: u32 = rgba[i + 3];
        if (alpha == 255) continue;
        for (0..3) |k| {
            rgba[i + k] = @intCast((@as(u32, rgba[i + k]) * alpha + @as(u32, background[k]) * (255 - alpha) + 127) / 255);
        }
        rgba[i + 3] = 255;
    }
}

test "the recorded geometry covers the same pixels as the drawn picture" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    const model = &loaded.subject.entry;
    for ([_]style.Style{ .cartoon, .atoms, .residues }) |chosen| {
        const options: Options = .{ .width = 96, .height = 72, .draw = .{ .style = chosen } };
        const view = turned(loaded.view, turnOf(options));
        const placed = place(&loaded, options, view, chosen, .toon, 1);

        var drawn = try raster.Target.init(gpa, 96, 72);
        defer drawn.deinit(gpa);
        var replayed = try raster.Target.init(gpa, 96, 72);
        defer replayed.deinit(gpa);
        for ([_]*raster.Target{ &drawn, &replayed }) |target| {
            target.scale = placed.scale;
            target.origin_x = placed.origin_x;
            target.origin_y = placed.origin_y;
        }
        _ = try solid.draw(gpa, &drawn, model, view, options.draw);

        var geometry = try solidOf(gpa, &loaded, options);
        defer geometry.deinit();
        try std.testing.expectEqual(chosen, geometry.style);
        const float = struct {
            fn at(bytes: []const u8, offset: usize) f32 {
                return @bitCast(std.mem.readInt(u32, bytes[offset..][0..4], .little));
            }
        }.at;
        const size = mesh.element_size;
        for (0..geometry.mesh.sphereCount()) |i| {
            const e = geometry.mesh.spheres.items[i * size ..][0..size];
            replayed.sphere(.{ float(e, 0), float(e, 4), float(e, 8) }, float(e, 12), e[16..19].*, std.mem.readInt(u32, e[20..24], .little));
        }
        for (0..geometry.mesh.vertexCount() / 3) |i| {
            var p: [3]vec.Vec3 = undefined;
            var n: [3]vec.Vec3 = undefined;
            const first = geometry.mesh.vertices.items[i * 3 * size ..];
            for (0..3) |corner| {
                const e = first[corner * size ..][0..size];
                p[corner] = .{ float(e, 0), float(e, 4), float(e, 8) };
                for (0..3) |k| n[corner][k] = @floatFromInt(@as(i8, @bitCast(e[12 + k])));
            }
            replayed.triangle(p, n, first[16..19].*, std.mem.readInt(u32, first[20..24], .little));
        }

        var covered: usize = 0;
        for (drawn.id, replayed.id, drawn.depth, replayed.depth) |a, b, da, db| {
            try std.testing.expectEqual(a == raster.background, b == raster.background);
            if (a == raster.background) continue;
            covered += 1;
            try std.testing.expectApproxEqAbs(da, db, 1e-4);
        }
        try std.testing.expect(covered > 20);
    }
}

test "the longest extent is the largest distance between two atoms drawn" {
    // A bent rod whose ends are farthest apart along no axis of a cube.
    var points: [30]vec.Vec3 = undefined;
    for (&points, 0..) |*p, k| {
        const t: f32 = @floatFromInt(k);
        p.* = .{ 0.9 * t, 0.4 * t + @sin(t), -0.7 * t + 0.1 * t * t / 30 };
    }
    var best: f32 = 0;
    for (points) |a| {
        for (points) |b| best = @max(best, vec.distance(a, b));
    }
    try std.testing.expectApproxEqAbs(best, diameter(&points).length, 1e-4);
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    // From the first CA to the last, which are farther apart than either
    // is from the zinc.
    try std.testing.expectApproxEqAbs(@sqrt(7.0 * 7.0 + 2.0 * 2.0 + 0.5 * 0.5), try longestDrawn(gpa, &loaded, .{}), 1e-3);
    // Without the ligands it is the same: the zinc is at neither end.
    try std.testing.expectApproxEqAbs(@sqrt(7.0 * 7.0 + 2.0 * 2.0 + 0.5 * 0.5), try longestDrawn(gpa, &loaded, .{ .draw = .{ .ligands = .none } }), 1e-3);

    // A PNG says where its ends are, where --where puts those atoms.
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    const options: Options = .{ .width = 200, .height = 150, .turn = turnFromDegrees(.{ 0, 0, 30 }) };
    const summary = try write(gpa, &loaded, &out.writer, options);
    var places: std.Io.Writer.Allocating = .init(gpa);
    defer places.deinit();
    try where(gpa, &loaded, options, ":1,3", .atom, &places.writer);
    for (summary.longest_ends) |end| {
        var buffer: [64]u8 = undefined;
        const text = try std.fmt.bufPrint(&buffer, "\t{d:.1}\t{d:.1}\n", .{ end[0], end[1] });
        try std.testing.expect(std.mem.indexOf(u8, places.written(), text) != null);
    }
    // And names them.
    var names = [_][]const u8{ summary.longest_atoms[0].text(), summary.longest_atoms[1].text() };
    std.mem.sort([]const u8, &names, {}, struct {
        fn less(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.less);
    try std.testing.expectEqualStrings("A ALA 1 CA", names[0]);
    try std.testing.expectEqualStrings("A ALA 3 CA", names[1]);
}

test "the contrast tells over all its range, in the comic look too" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    for ([_]style.Look{ .comic, .toon }) |look| {
        var pictures: [2]Image = undefined;
        for (&pictures, [_]f32{ 2, 4 }) |*picture, contrast| {
            picture.* = try rasterize(gpa, &loaded, .{ .width = 240, .height = 180, .shadow = false, .contrast = contrast, .colors = 0, .draw = .{ .style = .surface, .look = look } });
        }
        defer for (&pictures) |*picture| picture.deinit(gpa);
        try std.testing.expect(!std.mem.eql(u8, pictures[0].rgba, pictures[1].rgba));
    }
}

test "upright and lengthwise stand what is drawn, not a hidden chain" {
    const gpa = std.testing.allocator;
    // Chain A runs along x; chain B, longer, along y beside it.
    var text: std.Io.Writer.Allocating = .init(gpa);
    defer text.deinit();
    try text.writer.writeAll("data_T\nloop_\n_atom_site.type_symbol\n_atom_site.label_atom_id\n_atom_site.label_comp_id\n" ++
        "_atom_site.label_asym_id\n_atom_site.label_seq_id\n_atom_site.Cartn_x\n_atom_site.Cartn_y\n_atom_site.Cartn_z\n");
    for (0..10) |k| try text.writer.print("C CA ALA A {d} {d:.1} {d:.1} 0.0\n", .{ k + 1, 3.8 * @as(f32, @floatFromInt(k)), if (k % 2 == 0) @as(f32, 0) else 1 });
    for (0..30) |k| try text.writer.print("C CA ALA B {d} {d:.1} {d:.1} 2.0\n", .{ k + 1, 50 + @as(f32, if (k % 2 == 0) 0 else 1), 3.8 * @as(f32, @floatFromInt(k)) - 40 });
    const hidden = [_]style.ChainStyle{.{ .asym = "B", .style = null }};
    for ([_]bool{ false, true }) |lengthwise| {
        var loaded = try load(gpa, text.written(), .{ .upright = true, .stand = .{ .lengthwise = lengthwise }, .draw = .{ .chain_styles = &hidden } });
        defer loaded.deinit();
        const a = loaded.view.apply(.{ 0, 0, 0 });
        const b = loaded.view.apply(.{ 34.2, 1, 0 });
        const across = @abs(a[0] - b[0]);
        const up = @abs(a[1] - b[1]);
        try std.testing.expect(if (lengthwise) across > 5 * up else up > 5 * across);
        // In a kept frame a part stands as the whole does.
        var whole = try load(gpa, text.written(), .{ .keep_frame = true, .upright = true, .stand = .{ .lengthwise = lengthwise } });
        defer whole.deinit();
        var part = try load(gpa, text.written(), .{ .keep_frame = true, .upright = true, .stand = .{ .lengthwise = lengthwise }, .draw = .{ .chain_styles = &hidden } });
        defer part.deinit();
        try std.testing.expectEqual(whole.view, part.view);
    }
}

test "paint naming some atoms of a residue colours those atoms alone" {
    const gpa = std.testing.allocator;
    const chain =
        \\data_T
        \\loop_
        \\_atom_site.group_PDB
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\ATOM C CA ALA A 1 0.0 0.0 0.0
        \\ATOM C CB ALA A 1 0.0 1.5 0.0
        \\ATOM C CA ALA A 2 3.8 0.0 0.0
        \\HETATM C C1 LIG B . 0.0 9.0 0.0
        \\HETATM C C2 LIG B . 1.5 9.0 0.0
        \\
    ;
    var loaded = try load(gpa, chain, .{});
    defer loaded.deinit();
    const model = &loaded.subject.entry;
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const red: style.Rgb = .{ 255, 0, 0 };
    for ([_][]const u8{ "@CB | @C1", ":1 | :LIG" }, [_]bool{ true, false }) |selection, apart| {
        const paints = [_]style.Paint{.{ .selection = selection, .rgb = red }};
        const draw: style.Options = .{ .paints = &paints, .color = .chain };
        var scheme = style.Scheme.init(draw, model, .sticks);
        scheme.painted = try scene.painted(arena, model, draw);
        const atoms = model.atoms;
        try std.testing.expectEqual(red, scheme.atom(atoms[1], model, 0, 0));
        try std.testing.expectEqual(red, scheme.ligand(atoms[3]));
        try std.testing.expectEqual(!apart, std.mem.eql(u8, &red, &scheme.atom(atoms[0], model, 0, 0)));
        try std.testing.expectEqual(!apart, std.mem.eql(u8, &red, &scheme.ligand(atoms[4])));
        // A cartoon colours the whole residue either way.
        try std.testing.expectEqual(red, scheme.residue(model.chains[0], 0, 0));
        // On a surface the paint is a side of its own, within a chain and
        // where the surface is one object.
        for ([_]bool{ false, true }) |whole| {
            const sides = try scene.surfaceSides(arena, model, scheme, whole);
            try std.testing.expect(sides[1] != sides[2]);
            try std.testing.expectEqual(!apart, sides[0] == sides[1]);
        }
    }
}

test "a spotlight keeps the colour of what it names, less of what is near and none of what is far" {
    const gpa = std.testing.allocator;
    const chain =
        \\data_T
        \\loop_
        \\_atom_site.group_PDB
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\ATOM C CA ALA A 1 0.0 0.0 0.0
        \\ATOM C CB ALA A 1 0.0 1.5 0.0
        \\ATOM C CA ALA A 2 3.8 0.0 0.0
        \\ATOM C CA ALA A 3 7.6 0.0 0.0
        \\ATOM C CA ALA A 4 11.4 0.0 0.0
        \\HETATM C C1 LIG B . 0.0 3.0 0.0
        \\HETATM C C2 LIG B . 0.0 30.0 0.0
        \\
    ;
    var loaded = try load(gpa, chain, .{});
    defer loaded.deinit();
    const model = &loaded.subject.entry;
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const of = struct {
        fn of(a: std.mem.Allocator, m: *const structure.Structure, draw: style.Options) !style.Scheme {
            var scheme = style.Scheme.init(draw, m, .cartoon);
            scheme.painted = try scene.painted(a, m, draw);
            return scheme;
        }
        fn chroma(rgb: style.Rgb) u8 {
            return @max(rgb[0], rgb[1], rgb[2]) - @min(rgb[0], rgb[1], rgb[2]);
        }
    };
    const c = model.chains[0];
    const plain = try of.of(arena, model, .{ .color = .chain });
    const own = plain.residue(c, 0, 0);
    const lit = try of.of(arena, model, .{ .color = .chain, .spotlight = .{ .selection = ":1" } });
    // A cartoon takes a colour a residue once some have faded.
    try std.testing.expect(!plain.perResidue() and lit.perResidue());
    try std.testing.expectEqual(own, lit.residue(c, 0, 0));
    try std.testing.expect(of.chroma(own) > of.chroma(lit.residue(c, 0, 1)));
    try std.testing.expect(of.chroma(lit.residue(c, 0, 1)) > of.chroma(lit.residue(c, 0, 2)));
    try std.testing.expect(of.chroma(lit.residue(c, 0, 2)) > of.chroma(lit.residue(c, 0, 3)));
    // One atom near is enough for the whole of a ligand.
    try std.testing.expectEqual(lit.ligand(model.atoms[5]), lit.ligand(model.atoms[6]));
    // By itself, and by nothing.
    const edge = try of.of(arena, model, .{ .color = .chain, .spotlight = .{ .selection = ":1", .reach = 0 } });
    try std.testing.expectEqual(own, edge.residue(c, 0, 0));
    try std.testing.expectEqual(lit.residue(c, 0, 3), edge.residue(c, 0, 1));
    const none = try of.of(arena, model, .{ .color = .chain, .spotlight = .{ .selection = ":99" } });
    try std.testing.expectEqual(own, none.residue(c, 0, 3));
    // On a dark ground what is out of the light turns dark.
    const dark = try of.of(arena, model, .{ .color = .chain, .look = .neon, .spotlight = .{ .selection = ":1" } });
    try std.testing.expect(dark.residue(c, 0, 3)[1] < 90 and lit.residue(c, 0, 3)[1] > 150);
}

test "paint that names atoms colours them whatever their element, and paint of residues their carbon alone" {
    const gpa = std.testing.allocator;
    const chain =
        \\data_T
        \\loop_
        \\_atom_site.group_PDB
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\ATOM N N SER A 1 -1.0 0.0 0.0
        \\ATOM C CA SER A 1 0.0 0.0 0.0
        \\ATOM O OG SER A 1 0.0 1.5 0.0
        \\ATOM C CA SER A 2 3.8 0.0 0.0
        \\HETATM C C1 LIG B . 0.0 9.0 0.0
        \\HETATM O O1 LIG B . 1.5 9.0 0.0
        \\
    ;
    var loaded = try load(gpa, chain, .{});
    defer loaded.deinit();
    const model = &loaded.subject.entry;
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const red: style.Rgb = .{ 255, 0, 0 };
    const blue: style.Rgb = .{ 0, 0, 255 };
    const atoms = model.atoms;
    const cases = [_]struct { paints: []const style.Paint, og: ?style.Rgb, o1: ?style.Rgb }{
        // By name or element: the oxygens themselves.
        .{ .paints = &.{.{ .selection = "@OG | :LIG & element O", .rgb = red }}, .og = red, .o1 = red },
        // By residue: the carbons, the oxygens keep their element.
        .{ .paints = &.{.{ .selection = ":1 | :LIG", .rgb = red }}, .og = null, .o1 = null },
        // A later paint of the whole residue is over the atom's.
        .{ .paints = &.{ .{ .selection = "@O*", .rgb = red }, .{ .selection = ":1", .rgb = blue } }, .og = null, .o1 = red },
    };
    const oxygen = style.Scheme.init(.{ .color = .chain }, model, .sticks).ligand(atoms[5]);
    for (cases) |one| {
        const draw: style.Options = .{ .paints = one.paints, .color = .chain };
        var scheme = style.Scheme.init(draw, model, .sticks);
        scheme.painted = try scene.painted(arena, model, draw);
        try std.testing.expectEqual(one.og orelse oxygen, scheme.atom(atoms[2], model, 0, 0));
        try std.testing.expectEqual(one.o1 orelse oxygen, scheme.ligand(atoms[5]));
    }
}

/// Eight residues of one chain, in a gentle zigzag, with pLDDT-like
/// B-factors: low at the ends, high in the middle.
const eight =
    \\data_E
    \\loop_
    \\_atom_site.group_PDB
    \\_atom_site.type_symbol
    \\_atom_site.label_atom_id
    \\_atom_site.label_comp_id
    \\_atom_site.label_asym_id
    \\_atom_site.label_seq_id
    \\_atom_site.Cartn_x
    \\_atom_site.Cartn_y
    \\_atom_site.Cartn_z
    \\_atom_site.B_iso_or_equiv
    \\ATOM C CA ALA A 1 0.0 0.0 0.0 30
    \\ATOM C CA ALA A 2 3.8 0.5 0.0 40
    \\ATOM C CA ALA A 3 7.6 0.0 0.0 80
    \\ATOM C CA ALA A 4 11.4 0.5 0.0 90
    \\ATOM C CA ALA A 5 15.2 0.0 0.0 90
    \\ATOM C CA ALA A 6 19.0 0.5 0.0 80
    \\ATOM C CA ALA A 7 22.8 0.0 0.0 40
    \\ATOM C CA ALA A 8 26.6 0.5 0.0 30
    \\
;

test "residues a selection names take its style over their chain's, a later one over an earlier one" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, eight, .{});
    defer loaded.deinit();
    const model = &loaded.subject.entry;
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const given = [_]style.StyleWhere{
        .{ .selection = "b>=70", .style = .surface },
        .{ .selection = ":5", .style = .sticks },
    };
    const hide = [_]style.Hide{.{ .selection = ":8" }};
    const passes = try scene.Passes.init(arena, model, .{ .style_where = &given, .hide = &hide }, .backbone);
    const wanted = [_]?style.Style{ .backbone, .backbone, .surface, .surface, .sticks, .surface, .backbone, null };
    try std.testing.expectEqualSlices(?style.Style, &wanted, passes.residue_styles[0]);
    try std.testing.expect(passes.has(.surface) and passes.has(.sticks) and passes.has(.backbone));
    try std.testing.expect(!passes.has(.cartoon));
    try std.testing.expect(passes.hides(model, 7) and !passes.hides(model, 0));
    try std.testing.expect(passes.covers(.sticks, model, 4, 0) and !passes.covers(.surface, model, 4, 0));

    // Under the glass of `--see-through`, the residues of the surface are
    // drawn as `--within` asks; in the glass, they alone.
    const under = try scene.Passes.init(arena, model, .{ .style_where = &given, .hide = &hide, .layer = .under, .layer_within = .cartoon }, .backbone);
    try std.testing.expectEqual(@as(?style.Style, .cartoon), under.residue_styles[0][2]);
    try std.testing.expectEqual(@as(?style.Style, .sticks), under.residue_styles[0][4]);
    const over = try scene.Passes.init(arena, model, .{ .style_where = &given, .hide = &hide, .layer = .over }, .backbone);
    try std.testing.expectEqual(@as(?style.Style, .surface), over.residue_styles[0][2]);
    try std.testing.expectEqual(@as(?style.Style, null), over.residue_styles[0][0]);

    // A hidden stretch is drawn and fitted to no more.
    const ends = [_]style.StyleWhere{.{ .selection = ":1-3 | :6-8", .style = null }};
    const whole = extent(&loaded, .{ .draw = .{ .style = .backbone } });
    const middle = extent(&loaded, .{ .draw = .{ .style = .backbone, .style_where = &ends } });
    try std.testing.expect(middle.max[0] - middle.min[0] < 0.6 * (whole.max[0] - whole.min[0]));

    // Both painters draw every style, and the glass, without a fault.
    for ([_]Format{ .png, .svg }) |format| {
        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        _ = try render(gpa, eight, &out.writer, .{ .width = 160, .height = 120, .format = format, .see_through = 0.4, .draw = .{ .style = .backbone, .style_where = &given, .hide = &hide } });
        try std.testing.expect(out.written().len > 0);
    }
}

test "a molecule drawn flat is not seen from behind" {
    // Laid out anticlockwise, and its first atom where the usual view
    // would turn it over.
    const drawn =
        \\three
        \\
        \\
        \\  3  2  0  0  0  0  0  0  0  0999 V2000
        \\    3.0000   -0.5000    0.0000 N   0  0
        \\    0.0000    1.0000    0.0000 C   0  0
        \\   -3.0000   -0.5000    0.0000 O   0  0
        \\  1  2  1  0
        \\  2  3  1  0
        \\M  END
        \\
    ;
    var loaded = try load(std.testing.allocator, drawn, .{});
    defer loaded.deinit();
    try std.testing.expectEqual(vec.identity, loaded.view.rotation);
}

test "the ascii look as text, as SVG and as pixels" {
    const gpa = std.testing.allocator;
    var loaded = try load(gpa, tiny, .{});
    defer loaded.deinit();
    // Text: the characters alone, in as many columns as asked for at most.
    var plain: std.Io.Writer.Allocating = .init(gpa);
    defer plain.deinit();
    const summary = try write(gpa, &loaded, &plain.writer, .{ .format = .text, .width = 400, .height = 300, .columns = 40 });
    try std.testing.expectEqual(style.Look.ascii, summary.look);
    var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, plain.written(), "\n"), '\n');
    var count: usize = 0;
    while (lines.next()) |line| {
        try std.testing.expect(line.len <= 40);
        for (line) |c| try std.testing.expect(c == ' ' or std.mem.indexOfScalar(u8, ascii.ramp ++ ascii.edge_chars, c) != null);
        count += 1;
    }
    try std.testing.expect(count > 3 and count <= 15);
    // In colour, the same characters with escapes between them.
    var colored: std.Io.Writer.Allocating = .init(gpa);
    defer colored.deinit();
    _ = try write(gpa, &loaded, &colored.writer, .{ .format = .text, .width = 400, .height = 300, .columns = 40, .text_color = .truecolor });
    try std.testing.expect(std.mem.indexOf(u8, colored.written(), "\x1b[38;2;") != null);

    // SVG: rows of text on the look's paper.
    var svg_out: std.Io.Writer.Allocating = .init(gpa);
    defer svg_out.deinit();
    _ = try write(gpa, &loaded, &svg_out.writer, .{ .format = .svg, .width = 400, .height = 300, .draw = .{ .look = .ascii } });
    try std.testing.expect(std.mem.indexOf(u8, svg_out.written(), "<text x=") != null);
    try std.testing.expect(std.mem.indexOf(u8, svg_out.written(), "fill=\"#121418\"") != null);

    // Pixels: the paper, and characters on it in the colours of the chain.
    var image = try rasterize(gpa, &loaded, .{ .width = 400, .height = 300, .draw = .{ .look = .ascii } });
    defer image.deinit(gpa);
    try std.testing.expectEqual(style.Look.ascii, image.look);
    var paper: usize = 0;
    var bright: usize = 0;
    for (0..image.rgba.len / 4) |i| {
        const p = image.rgba[i * 4 ..][0..4];
        if (std.mem.eql(u8, p[0..3], &paint.ascii_paper)) paper += 1;
        if (@as(u32, p[0]) + p[1] + p[2] > 300) bright += 1;
        try std.testing.expectEqual(@as(u8, 255), p[3]);
    }
    try std.testing.expect(paper > image.rgba.len / 4 / 2);
    try std.testing.expect(bright > 50);
}

test "a later frame keeps the double bonds of the first" {
    const gpa = std.testing.allocator;
    const row = "HETATM{d:>5}  {s:<3} LIG A   1    {d:>8.3}{d:>8.3}{d:>8.3}  1.00  0.00           {c}\n";
    var pair: [2]structure.Structure = undefined;
    // An amide, then its C=O and C-N as long as each other's.
    for (&pair, [_][2]f32{ .{ 1.22, 1.35 }, .{ 1.40, 1.25 } }) |*model, long| {
        var text: std.Io.Writer.Allocating = .init(gpa);
        defer text.deinit();
        try text.writer.print(row ++ row ++ row ++ row, .{
            1, "C1", 0.0,           0.0,              0.0, 'C',
            2, "O1", 0.5 * long[0], 0.866 * long[0],  0.0, 'O',
            3, "N1", 0.5 * long[1], -0.866 * long[1], 0.0, 'N',
            4, "C2", -1.5,          0.0,              0.0, 'C',
        });
        model.* = try structure.read(gpa, text.written(), .{});
    }
    const first = pair[0].atoms;
    const key = dictionary.shape(first);
    try std.testing.expectEqual(@as(u8, 2), pair[0].toldOrder(key, first[0], first[1]));
    try std.testing.expectEqual(@as(u8, 1), pair[1].toldOrder(key, first[0], first[1]));
    var one = try adopt(gpa, pair[0], .{}, null);
    defer one.deinit();
    var two = try adopt(gpa, pair[1], .{}, &one);
    defer two.deinit();
    const later = two.subject.entry;
    try std.testing.expectEqual(@as(u8, 2), later.toldOrder(key, later.atoms[0], later.atoms[1]));
    try std.testing.expectEqual(@as(u8, 1), later.toldOrder(key, later.atoms[0], later.atoms[2]));
}

test "a later frame keeps the dictionary's bonds of the first" {
    const gpa = std.testing.allocator;
    const row = "HETATM{d:>5}  {s:<3} ACT A   1    {d:>8.3}{d:>8.3}{d:>8.3}  1.00  0.00           {c}\n";
    var pair: [2]structure.Structure = undefined;
    // An acetate, then one that has come apart.
    for (&pair, [_]f32{ 1.0, 2.0 }) |*model, by| {
        var text: std.Io.Writer.Allocating = .init(gpa);
        defer text.deinit();
        try text.writer.print(row ++ row ++ row ++ row, .{
            1, "C",   0.0,       0.0,        0.0, 'C',
            2, "O",   0.62 * by, 1.05 * by,  0.0, 'O',
            3, "OXT", 0.62 * by, -1.05 * by, 0.0, 'O',
            4, "CH3", -1.5 * by, 0.0,        0.0, 'C',
        });
        model.* = try structure.read(gpa, text.written(), .{});
    }
    try std.testing.expectEqual(@as(usize, 0), pair[1].listed_bonds.len);
    var one = try adopt(gpa, pair[0], .{}, null);
    defer one.deinit();
    var two = try adopt(gpa, pair[1], .{}, &one);
    defer two.deinit();
    try std.testing.expectEqual(@as(usize, 3), two.subject.entry.listed_bonds.len);
}
