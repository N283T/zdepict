//! From a structure and a view to a list of flat primitives.
//!
//! This is the vector painter's geometry. A scene is everything `svg.zig`
//! needs and nothing it has to compute: primitives in view space (Angstroms,
//! x right, y up, z toward the reader) with their final colours. The raster
//! painter does not use it; it builds solid geometry in `solid.zig` from the
//! same `ribbon.Path`.
//!
//! - A chain is cut where consecutive trace atoms are further apart than a
//!   bonded pair can be (4.5 A between CA atoms, 8.5 A between P atoms). Each
//!   piece is drawn on its own; a piece of one residue is a ball.
//! - Helices and strands are flat ribbons, coil and nucleic backbone are
//!   tubes, a nucleic base is a rod from C1' to the far end of the base.
//! - Ligands are balls and sticks, lone ions are larger balls.

const std = @import("std");
const vec = @import("vec.zig");
const orient = @import("orient.zig");
const paint = @import("paint.zig");
const select = @import("select.zig");
const structure = @import("structure.zig");
const style = @import("style.zig");
const ribbon = @import("ribbon.zig");
const bonds = @import("bonds.zig");
const compound = @import("compound.zig");
const surface = @import("surface.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;
const Ss = structure.SecondaryStructure;

pub const Rgb = style.Rgb;

pub const Kind = enum {
    /// Quadrilateral of a helix or strand: left0, right0, right1, left1.
    ribbon,
    /// Segment of a tube or stick: two points, `size` wide.
    tube,
    /// Ink line that is not the side of a ribbon: caps and arrow barbs.
    ink,
    /// Disc: one point, radius `size`.
    ball,
    /// Quadrilateral of a surface: filled, without ink.
    face,
};

pub const Prim = struct {
    kind: Kind,
    /// Depth of the primitive's middle; larger is nearer.
    z: f32,
    /// Primitives of one strip with consecutive `index` continue each other.
    strip: u32,
    index: u32,
    points: [4][2]f32 = @splat(.{ 0, 0 }),
    size: f32 = 0,
    color: Rgb = .{ 0, 0, 0 },
    ink: Rgb = .{ 0, 0, 0 },
    // Colour inputs, resolved into `color` and `ink` once the depth range of
    // the whole scene is known.
    base: Rgb = .{ 0, 0, 0 },
    shade: f32 = 1,
    /// What the primitive is part of: a polymer chain or a hetero group,
    /// as `bodyOf` numbers them. The SVG draws heavier lines between
    /// bodies than within one.
    body: u32 = 0,
    // What `shapes.zig` needs to paint the primitive from another angle.
    /// The z of each of `points`.
    depths: [4]f32 = @splat(0),
    /// The normal of a ribbon's face; for a helix, the one that points
    /// away from its axis.
    normal: Vec3 = .{ 0, 0, 1 },
    /// Whether the face is darker where `normal` points away from the
    /// reader: the inside of a helix.
    lined: bool = false,
    /// The middle of the segment whose depth, and not its own, the
    /// primitive is painted at: just under it for a tube's cap, just over
    /// it for ink.
    anchor: ?Vec3 = null,

    fn place(self: *Prim, corners: []const Vec3) void {
        for (corners, self.points[0..corners.len], self.depths[0..corners.len]) |p, *point, *depth| {
            point.* = .{ p[0], p[1] };
            depth.* = p[2];
        }
    }
};

/// The body of an atom: its chain for a polymer atom (the chain's
/// ordinal plus one), its residue for a hetero atom.
pub fn bodyOf(atom: structure.Atom) u32 {
    return if (atom.hetero) hetero_body + atom.group else atom.chain + 1;
}

const hetero_body: u32 = 1 << 20;

pub const Scene = struct {
    prims: []Prim,
    /// Extent of everything drawn, in view space.
    min: [2]f32,
    max: [2]f32,
    style: style.Style,

    pub fn deinit(self: *Scene, gpa: Allocator) void {
        gpa.free(self.prims);
    }

    /// Depth cue: colours the shapes as they are over `paper`, which the far
    /// ones fade toward; a scene is built for white. Both the fade and the
    /// face shade are quantised, so neighbouring faces share a colour and the
    /// painter can merge them.
    pub fn fade(self: *Scene, paper: Rgb) void {
        var z_min = std.math.inf(f32);
        var z_max = -std.math.inf(f32);
        for (self.prims) |prim| {
            z_min = @min(z_min, prim.z);
            z_max = @max(z_max, prim.z);
        }
        const fog_levels = 6;
        const range = z_max - z_min;
        for (self.prims) |*prim| {
            const nearness: f32 = if (range > 1e-3) (prim.z - z_min) / range else 1;
            const level = @round(nearness * fog_levels) / fog_levels;
            const fog = fog_strength * (1 - level);
            const shade = @round(prim.shade * 10) / 10;
            prim.color = style.mix(style.scaled(prim.base, shade), paper, fog);
            prim.ink = style.mix(style.ink, paper, fog * ink_fog);
        }
    }
};

/// `auto` draws one sphere per residue above this many residues.
pub const residue_threshold = 6000;

const coil_width: f32 = 0.55;
const backbone_width: f32 = 0.9;
const stick_width: f32 = 0.5;
const ball_stick_width: f32 = 0.3;
const ball_radius: f32 = 0.4;
const nucleic_width: f32 = 1.3;
pub const protein_break: f32 = 4.5;
pub const nucleic_break: f32 = 8.5;
/// Where the light on the ribbons comes from, and how dark they are where
/// it grazes them and on the inside of a helix.
pub const light: Vec3 = .{ -0.35, 0.50, 0.79 };

/// The same for a picture drawn with `options`.
pub fn sunOf(options: style.Options) Vec3 {
    return vec.normalizeOr(options.lighting.from orelse light, light);
}
pub const grazed: f32 = 0.74;
pub const inside: f32 = 0.74;
/// The colour of each atom of a chemical component: `style.compoundColor`,
/// but where a paint or a `ligand_colors` names it, which colour it as they
/// do a ligand of an entry.
pub fn compoundColors(scratch: Allocator, c: *const compound.Compound, options: style.Options) Allocator.Error![]const style.Rgb {
    const colors = try scratch.alloc(style.Rgb, c.atoms.len);
    for (c.atoms, colors) |atom, *color| color.* = style.compoundColor(atom.element, options);
    if (options.paints.len == 0 and options.ligand_colors.len == 0) return colors;
    const model = try compound.asEntry(scratch, c, null);
    var scheme = style.Scheme.init(options, &model, .balls);
    scheme.painted = try paintedOnly(scratch, &model, options);
    for (model.atoms, colors) |atom, *color| {
        if (scheme.painted.atom(atom) != null or scheme.ligandColor(atom) != null) color.* = scheme.ligand(atom);
    }
    return colors;
}

/// What the surface tells its atoms apart by: their chain, and the colour a
/// paint gives them, so that a paint ends in a line of its own and the
/// colours of a gradient still blend. `whole`, for a surface that is one
/// object, leaves the chains out where anything is painted.
pub fn surfaceSides(scratch: Allocator, s: *const structure.Structure, scheme: style.Scheme, whole: bool) Allocator.Error![]const u64 {
    const sides = try scratch.alloc(u64, s.atoms.len);
    const chains = !whole or scheme.painted.groups.len == 0;
    for (s.atoms, sides) |atom, *side| {
        side.* = if (chains) @as(u64, atom.chain) << 25 else 0;
        if (scheme.painted.atom(atom)) |rgb| side.* |= 1 << 24 | @as(u64, rgb[0]) << 16 | @as(u64, rgb[1]) << 8 | rgb[2];
    }
    return sides;
}

/// How far under its segment a cap is painted, and ink over it.
pub const cap_under: f32 = 0.01;
pub const ink_over: f32 = 0.01;
/// How far the farthest things fade toward the paper, and their ink of
/// that.
pub const fog_strength: f32 = 0.55;
pub const ink_fog: f32 = 0.85;

const Builder = struct {
    gpa: Allocator,
    scratch: Allocator,
    prims: std.ArrayList(Prim) = .empty,
    next_strip: u32 = 0,
    /// The body of what is added next.
    body: u32 = 1,

    fn strip(self: *Builder) u32 {
        defer self.next_strip += 1;
        return self.next_strip;
    }

    fn add(self: *Builder, prim: Prim) Allocator.Error!void {
        var stamped = prim;
        stamped.body = self.body;
        try self.prims.append(self.gpa, stamped);
    }

    fn ball(self: *Builder, p: Vec3, radius: f32, base: Rgb) Allocator.Error!void {
        var prim: Prim = .{ .kind = .ball, .z = p[2], .strip = self.strip(), .index = 0, .size = radius, .base = base };
        prim.place(&.{p});
        try self.add(prim);
    }

    /// Rounded end of a tube, painted just under the segment it finishes.
    fn cap(self: *Builder, p: Vec3, radius: f32, base: Rgb, middle: Vec3) Allocator.Error!void {
        var prim: Prim = .{ .kind = .ball, .z = middle[2] - cap_under, .strip = self.strip(), .index = 0, .size = radius, .base = base, .anchor = middle };
        prim.place(&.{p});
        try self.add(prim);
    }

    fn stick(self: *Builder, a: Vec3, b: Vec3, width: f32, base: Rgb) Allocator.Error!void {
        var prim: Prim = .{ .kind = .tube, .z = 0.5 * (a[2] + b[2]), .strip = self.strip(), .index = 0, .size = width, .base = base };
        prim.place(&.{ a, b });
        try self.add(prim);
    }

    /// A line of ink just above the segment that has its middle at
    /// `middle`.
    fn inkLine(self: *Builder, a: Vec3, b: Vec3, middle: Vec3) Allocator.Error!void {
        var prim: Prim = .{ .kind = .ink, .z = middle[2] + ink_over, .strip = self.strip(), .index = 0, .base = style.ink, .anchor = middle };
        prim.place(&.{ a, b });
        try self.add(prim);
    }
};

/// Whether the hetero atoms of the chain with this ordinal are hidden (see
/// `Passes`).
pub fn heteroHiddenBy(s: *const structure.Structure, options: style.Options, default: style.Style, ordinal: u32) bool {
    if (options.chain_styles.len == 0) return false;
    _ = default;
    // What is said of the ligand's own id by name comes first; then the
    // chain it was deposited with; `*` speaks for a ligand only when it
    // was deposited with no chain.
    const own = s.chainId(ordinal, options.chain_ids);
    const copy = s.copyOf(ordinal);
    var named: ?style.ChainStyle = null;
    var closest: style.Match = .none;
    for (options.chain_styles) |one| {
        const how = style.chainMatch(one.asym, own, copy);
        // A pattern is of polymer chains, as `*` is.
        if (how == .pattern or how == .pattern_copy) continue;
        if (how.over(closest)) {
            named = one;
            closest = how;
        }
    }
    if (named) |one| return one.style == null and !one.ligands;
    // The chains of its own copy that it was deposited with.
    const auth = s.chainId(ordinal, .auth);
    var with_chain = false;
    if (auth.len > 0) {
        for (s.chains) |chain| {
            if (!std.mem.eql(u8, chain.auth, auth) or s.copyOf(chain.ordinal) != copy) continue;
            with_chain = true;
            if (options.hidesLigandsOf(chain.id(options.chain_ids), copy)) return true;
        }
    }
    return if (with_chain) false else options.hidesLigandsOf(own, copy);
}

/// The styles a picture is drawn in. Chains may each have their own, so a
/// picture is drawn in passes, one per style, each over the chains of that
/// style. All hetero atoms go with the
/// picture's own style; so do those of a polymer chain without a trace,
/// unless a style was given to it. A hetero atom is hidden when its own chain id is,
/// and with the hidden chain whose author id it shares: the chain a ligand
/// was deposited with. A chain may be hidden with its ligands left drawn
/// (`style.ChainStyle.ligands`). Any residue, polymer or hetero, is hidden
/// too where `style.Options.hide` leaves it out.
///
/// Residues may have styles of their own (`style.Options.style_where`):
/// then a pass draws the runs of a chain's residues in its style, each as
/// a chain of its own (see `forEachPiece`), and the chain keeps its
/// colours, its secondary structure and its place in a rainbow.
pub const Passes = struct {
    default: style.Style,
    /// Per chain; `null` for a hidden one.
    per_chain: []?style.Style,
    /// By the ordinal of an atom's chain: the style of a polymer chain that
    /// has no trace and so is not among the chains, such as nucleotides
    /// that are bases alone. Empty where there is none, or the options
    /// give no chain a style.
    untraced: []const ?style.Style = &.{},
    /// By the ordinal of an atom's chain (in an assembly, of its copy),
    /// modulo the length: whether the hetero atoms that carry it are
    /// hidden.
    hetero_hidden: []bool = &.{},
    /// By atom, whether `style.Options.hide` leaves it out; empty where it
    /// names nothing.
    left_out: []const bool = &.{},
    /// Where residues have styles of their own: by atom, the style of each
    /// polymer atom's residue (`null` for hidden; for a hetero atom,
    /// unused). Empty where chains are drawn whole.
    atom_styles: []const ?style.Style = &.{},
    /// The same by chain, then by residue of that chain.
    residue_styles: []const []const ?style.Style = &.{},
    /// With `atom_styles`: the styles some residue is drawn in.
    present: std.EnumSet(style.Style) = .{},

    pub fn init(scratch: Allocator, s: *const structure.Structure, options: style.Options, default: style.Style) Allocator.Error!Passes {
        const per_chain = try scratch.alloc(?style.Style, s.chains.len);
        for (s.chains, per_chain) |chain, *one| one.* = options.chainStyle(chain.id(options.chain_ids), s.copyOf(chain.ordinal), default);
        var hetero_hidden: []bool = &.{};
        if (options.chain_styles.len > 0 and s.asym_names.len > 0) {
            // One for each chain of each copy of an assembly.
            hetero_hidden = try scratch.alloc(bool, s.asym_names.len * s.copyCount());
            for (hetero_hidden, 0..) |*hidden, ordinal| {
                hidden.* = heteroHiddenBy(s, options, default, @intCast(ordinal));
            }
        }
        var left_out: []bool = &.{};
        if (options.hide.len > 0) {
            left_out = try scratch.alloc(bool, s.atoms.len);
            @memset(left_out, false);
            for (options.hide) |one| {
                const mask = try select.lenient(scratch, s, one.selection, options.chain_ids);
                for (mask, left_out) |chosen, *out| {
                    if (chosen) out.* = !one.shown;
                }
            }
        }
        var passes: Passes = .{ .default = default, .per_chain = per_chain, .hetero_hidden = hetero_hidden, .left_out = left_out };
        if (options.chain_styles.len > 0) passes.untraced = try untracedStyles(scratch, s, options, default);
        if (options.byResidue()) try passes.resolveResidues(scratch, s, options);
        return passes;
    }

    fn untracedStyles(scratch: Allocator, s: *const structure.Structure, options: style.Options, default: style.Style) Allocator.Error![]const ?style.Style {
        var styles: []?style.Style = &.{};
        var last: ?u32 = null;
        for (s.atoms) |atom| {
            if (atom.hetero or last == atom.chain) continue;
            last = atom.chain;
            if (chainIndexOf(s, atom.chain) != null) continue;
            if (styles.len == 0) {
                var top: u32 = 0;
                for (s.atoms) |one| top = @max(top, one.chain);
                styles = try scratch.alloc(?style.Style, @as(usize, top) + 1);
                @memset(styles, default);
            }
            styles[atom.chain] = options.chainStyle(s.chainId(atom.chain, options.chain_ids), s.copyOf(atom.chain), default);
        }
        return styles;
    }

    /// The style of the polymer chain with this ordinal, one without a
    /// trace; `null` where it is hidden.
    fn untracedStyle(self: Passes, ordinal: u32) ?style.Style {
        return if (ordinal < self.untraced.len) self.untraced[ordinal] else self.default;
    }

    /// Fills `atom_styles`, `residue_styles` and `present`.
    fn resolveResidues(self: *Passes, scratch: Allocator, s: *const structure.Structure, options: style.Options) Allocator.Error!void {
        const own = try scratch.alloc(?style.Style, s.atoms.len);
        var cursor: ResidueCursor = .{};
        for (s.atoms, own) |atom, *chosen| {
            chosen.* = self.default;
            if (atom.hetero) continue;
            chosen.* = if (cursor.chainOf(s, atom)) |index| self.per_chain[index] else self.untracedStyle(atom.chain);
        }
        for (options.style_where) |one| {
            const mask = try select.lenient(scratch, s, one.selection, options.chain_ids);
            const given: ?style.Style = if (one.style) |named| (if (named == .auto) self.default else named) else null;
            for (s.atoms, mask, own) |atom, chosen, *to| {
                if (chosen and !atom.hetero) to.* = given;
            }
        }
        if (self.left_out.len > 0) {
            for (self.left_out, own) |out, *to| {
                if (out) to.* = null;
            }
        }
        for (s.atoms, own) |atom, *chosen| {
            if (atom.hetero) continue;
            const layered = options.layered(chosen.*, s.chainId(atom.chain, options.chain_ids), s.copyOf(atom.chain));
            chosen.* = if (layered) |named| (if (named == .auto) self.default else named) else null;
        }
        const by_residue = try scratch.alloc([]?style.Style, s.chains.len);
        for (s.chains, by_residue, self.per_chain) |chain, *styles, whole| {
            styles.* = try scratch.alloc(?style.Style, chain.residues.len);
            @memset(styles.*, options.layered(whole, chain.id(options.chain_ids), s.copyOf(chain.ordinal)));
        }
        cursor = .{};
        for (s.atoms, own) |atom, chosen| {
            if (atom.hetero) continue;
            const chain = cursor.chainOf(s, atom) orelse continue;
            const residue = cursor.residueOf(s, atom) orelse continue;
            by_residue[chain][residue] = chosen;
        }
        self.present = .{};
        for (s.atoms, own) |atom, chosen| {
            if (!atom.hetero and chosen != null) self.present.insert(chosen.?);
        }
        self.atom_styles = own;
        self.residue_styles = by_residue;
    }

    fn heteroHidden(self: Passes, atom: structure.Atom, index: usize) bool {
        if (self.left_out.len > 0 and self.left_out[index]) return true;
        if (self.hetero_hidden.len == 0) return false;
        return self.hetero_hidden[atom.chain % self.hetero_hidden.len];
    }

    pub fn has(self: Passes, chosen: style.Style) bool {
        if (chosen == .auto) return false;
        if (chosen == self.default) return true;
        if (self.atom_styles.len > 0) return self.present.contains(chosen);
        for (self.per_chain) |one| {
            if (one != null and one.? == chosen) return true;
        }
        for (self.untraced) |one| {
            if (one != null and one.? == chosen) return true;
        }
        return false;
    }

    /// Whether the pass for `chosen` draws atom `index`.
    pub fn covers(self: Passes, chosen: style.Style, s: *const structure.Structure, index: usize, chain_index: ?usize) bool {
        const atom = s.atoms[index];
        if (atom.hetero) return chosen == self.default and !self.heteroHidden(atom, index);
        if (self.atom_styles.len > 0) {
            const one = self.atom_styles[index] orelse return false;
            return one == chosen;
        }
        const own = if (chain_index) |chain| self.per_chain[chain] else self.untracedStyle(atom.chain);
        return own != null and own.? == chosen;
    }

    /// The style residue `residue` of chain `chain` is drawn in; `null`
    /// where it is hidden.
    pub fn residueStyle(self: Passes, chain: usize, residue: usize) ?style.Style {
        if (self.residue_styles.len > 0) return self.residue_styles[chain][residue];
        return self.per_chain[chain];
    }

    /// By atom, whether `hides` it; empty where nothing is hidden.
    pub fn hiddenAtoms(self: Passes, scratch: Allocator, s: *const structure.Structure) Allocator.Error![]const bool {
        const chain_hidden = std.mem.indexOfScalar(?style.Style, self.per_chain, null) != null or std.mem.indexOfScalar(?style.Style, self.untraced, null) != null;
        const residue_hidden = std.mem.indexOfScalar(?style.Style, self.atom_styles, null) != null;
        if (!(self.hetero_hidden.len > 0 or self.left_out.len > 0 or chain_hidden or residue_hidden)) return &.{};
        const out = try scratch.alloc(bool, s.atoms.len);
        for (out, 0..) |*hidden, index| hidden.* = self.hides(s, index);
        return out;
    }

    /// Whether atom `index` is hidden: with its chain, its residue or as a
    /// ligand left out.
    pub fn hides(self: Passes, s: *const structure.Structure, index: usize) bool {
        const atom = s.atoms[index];
        if (atom.hetero) return self.heteroHidden(atom, index);
        if (self.atom_styles.len > 0) return self.atom_styles[index] == null;
        const chain = chainIndexOf(s, atom.chain) orelse return self.untracedStyle(atom.chain) == null;
        return self.per_chain[chain] == null;
    }

    /// What the pass for `chosen` leaves out.
    pub fn skips(self: Passes, scratch: Allocator, chosen: style.Style) Allocator.Error!Skip {
        if (self.residue_styles.len > 0) return .{ .styles = self.residue_styles, .chosen = chosen };
        const out = try scratch.alloc(bool, self.per_chain.len);
        for (self.per_chain, out) |one, *skip| skip.* = one == null or one.? != chosen;
        return .{ .chains = out };
    }
};

/// The chains, or the residues, a pass leaves out (see `Passes.skips`).
pub const Skip = struct {
    /// By chain index; empty for none.
    chains: []const bool = &.{},
    /// Where residues have styles of their own: by chain, by residue, the
    /// style each is drawn in (`null` for hidden); the pass draws those
    /// in `chosen`.
    styles: []const []const ?style.Style = &.{},
    chosen: style.Style = .auto,

    pub fn chain(self: Skip, index: usize) bool {
        return self.chains.len > 0 and self.chains[index];
    }

    pub fn residue(self: Skip, chain_index: usize, index: usize) bool {
        if (self.styles.len == 0) return false;
        const own = self.styles[chain_index][index] orelse return true;
        return own != self.chosen;
    }

    /// The style of a residue the pass leaves out that is drawn in another
    /// (`null` where it is hidden, or chains are drawn whole).
    fn other(self: Skip, chain_index: usize, index: usize) ?style.Style {
        if (self.styles.len == 0) return null;
        const own = self.styles[chain_index][index] orelse return null;
        return if (own == self.chosen) null else own;
    }
};

/// One connected piece of a chain, in view space.
pub const Piece = struct {
    trace: []Vec3,
    guide: []?Vec3,
    ss: []Ss,
    color: []Rgb,
    kind: structure.ResidueKind,
    /// Index of the chain, and of the piece's first residue in it.
    chain: usize,
    first: usize,
    /// Whether the first residue, or the last, is not the piece's own but
    /// its neighbour's, drawn in another style: the piece is carried on to
    /// its trace atom so as to meet it.
    lead: bool = false,
    tail: bool = false,
    /// Whether the piece goes on from one in another traced style, which
    /// was carried on to its first trace atom and closes the joint: the
    /// piece's own end there is left open.
    open_start: bool = false,
    /// Whether its chain is laid along a curve, where a helix has no
    /// straight axis.
    bent: bool = false,
    /// Whether it goes round: its last residue is its first, once more.
    closed: bool = false,

    /// Whether residue `i` of the piece is the piece's own.
    pub fn owns(self: Piece, i: usize) bool {
        return !(self.lead and i == 0) and !((self.tail or self.closed) and i + 1 == self.trace.len);
    }
};

/// Radius of the tube of the `putty` style at a B-factor `level` of 0 to 1.
pub fn puttyRadius(level: f32) f32 {
    return 0.22 + 1.25 * level * level;
}

/// The straight line a helix of residues `a` to `b` (inclusive) of a piece
/// winds around, from beside its first trace atom to beside its last.
pub fn helixAxis(trace: []const Vec3, a: usize, b: usize) [2]Vec3 {
    const n = b - a + 1;
    // One turn is 3.6 residues: the mean of four is near the axis.
    const span = @min(n, 4);
    var head: Vec3 = .{ 0, 0, 0 };
    var tail: Vec3 = .{ 0, 0, 0 };
    for (0..span) |k| {
        head = vec.add(head, vec.scale(trace[a + k], 1 / @as(f32, @floatFromInt(span))));
        tail = vec.add(tail, vec.scale(trace[b - k], 1 / @as(f32, @floatFromInt(span))));
    }
    const along = vec.normalizeOr(vec.sub(tail, head), vec.normalizeOr(vec.sub(trace[b], trace[a]), .{ 1, 0, 0 }));
    return .{
        vec.add(head, vec.scale(along, vec.dot(vec.sub(trace[a], head), along))),
        vec.add(head, vec.scale(along, vec.dot(vec.sub(trace[b], head), along))),
    };
}

pub const helix_cylinder_radius: f32 = 2.1;

/// A helix drawn as a cylinder: its residues in the piece and its axis.
pub const HelixRun = struct { first: usize, last: usize, axis: [2]Vec3 };

/// Prepares a piece for helices as cylinders: finds the helices and moves
/// their trace points onto their axes, so that the curve through the piece
/// runs down the middle of each cylinder and the loops either side arrive
/// at the middle of its ends.
pub fn straighten(scratch: Allocator, p: Piece) Allocator.Error![]HelixRun {
    var runs: std.ArrayList(HelixRun) = .empty;
    var i: usize = 0;
    while (i < p.ss.len) {
        var j = i;
        while (j + 1 < p.ss.len and p.ss[j + 1] == p.ss[i]) j += 1;
        defer i = j + 1;
        if (p.ss[i] != .helix) continue;
        // A run of one is drawn as coil, as `ribbon.curve` has it.
        if (j == i) {
            p.ss[i] = .coil;
            continue;
        }
        const axis = helixAxis(p.trace, i, j);
        for (i..j + 1) |r| {
            p.trace[r] = vec.lerp(axis[0], axis[1], @as(f32, @floatFromInt(r - i)) / @as(f32, @floatFromInt(j - i)));
        }
        try runs.append(scratch, .{ .first = i, .last = j, .axis = axis });
    }
    return runs.items;
}

/// The atoms of a nucleotide that its sugar and base are drawn from, in
/// view space; `null` where the entry lacks one.
pub const Base = struct {
    /// C1', C2', C3', C4', O4'.
    sugar: [5]?Vec3 = @splat(null),
    /// N1, C2, N3, C4, C5, C6.
    six: [6]?Vec3 = @splat(null),
    /// C4, C5, N7, C8, N9: a purine's second ring.
    five: [5]?Vec3 = @splat(null),

    pub fn whole(ring: []const ?Vec3, out: []Vec3) bool {
        for (ring, out) |point, *to| to.* = point orelse return false;
        return true;
    }

    pub fn purine(self: *const Base) bool {
        return self.five[2] != null and self.five[3] != null and self.five[4] != null;
    }
};

pub const Bases = struct {
    at: std.AutoHashMapUnmanaged(u64, Base) = .empty,

    fn key(chain: usize, residue: usize) u64 {
        return (@as(u64, chain) << 32) | residue;
    }

    pub fn get(self: *const Bases, chain: usize, residue: usize) ?Base {
        return self.at.get(key(chain, residue));
    }

    pub fn find(scratch: Allocator, s: *const structure.Structure, view: orient.View) Allocator.Error!Bases {
        const k = structure.nameKey;
        const sugar = comptime [_]u32{ k("C1'"), k("C2'"), k("C3'"), k("C4'"), k("O4'") };
        const six = comptime [_]u32{ k("N1"), k("C2"), k("N3"), k("C4"), k("C5"), k("C6") };
        const five = comptime [_]u32{ k("C4"), k("C5"), k("N7"), k("C8"), k("N9") };
        var out: Bases = .{};
        var cursor: ResidueCursor = .{};
        for (s.atoms) |atom| {
            if (atom.hetero) continue;
            const chain = cursor.chainOf(s, atom) orelse continue;
            const residue = cursor.residueOf(s, atom) orelse continue;
            if (s.chains[chain].residues[residue].kind != .nucleic) continue;
            const entry = try out.at.getOrPut(scratch, key(chain, residue));
            if (!entry.found_existing) entry.value_ptr.* = .{};
            const p = view.apply(atom.pos);
            inline for (.{ sugar, six, five }, .{ "sugar", "six", "five" }) |names, field| {
                for (names, 0..) |name, i| {
                    if (atom.name_key == name) @field(entry.value_ptr.*, field)[i] = p;
                }
            }
        }
        return out;
    }
};

/// Whether residue `there` follows `here` in one connected piece.
fn joined(here: structure.Residue, there: structure.Residue) bool {
    const limit = if (here.kind == .protein and there.kind == .protein) protein_break else nucleic_break;
    return here.kind == there.kind and vec.distance(here.trace, there.trace) <= limit;
}

/// The steps of a chain from a residue to the one numbered next to it, and
/// how many are longer than such a pair can be bonded, so that the chain is
/// drawn in pieces there. A step over residues missing from the numbering is
/// none of these.
pub const Steps = struct {
    all: usize = 0,
    long: usize = 0,

    /// Whether the chain falls to pieces, rather than having a break or two.
    pub fn many(self: Steps) bool {
        return self.long > 0 and self.long * 10 >= self.all;
    }
};

pub fn stepsOf(chain: structure.Chain) Steps {
    var steps: Steps = .{};
    if (chain.residues.len < 2) return steps;
    for (chain.residues[0 .. chain.residues.len - 1], chain.residues[1..]) |here, there| {
        if (here.kind != there.kind or there.seq < here.seq or there.seq - here.seq > 1) continue;
        steps.all += 1;
        if (!joined(here, there)) steps.long += 1;
    }
    return steps;
}

/// One piece of a chain: residues `first` to `last`, inclusive, of which
/// the first and the last may be borrowed (`Piece.lead`, `Piece.tail`).
pub const Span = struct { first: usize, last: usize, lead: bool = false, tail: bool = false, open_start: bool = false };

/// The pieces of chain `chain_index` a pass draws: its runs of connected
/// residues that `skip` leaves in. Where residues have styles of their
/// own, a run that meets a residue drawn in another style is carried on to
/// that residue's trace atom, so that the two meet without a gap: at its
/// end always, at its start where that residue is not drawn along the
/// trace (two traced runs meet once, where the first ends).
pub fn spans(scratch: Allocator, chain: structure.Chain, chain_index: usize, skip: Skip) Allocator.Error![]Span {
    var out: std.ArrayList(Span) = .empty;
    const residues = chain.residues;
    var start: usize = 0;
    while (start < residues.len) {
        if (skip.residue(chain_index, start)) {
            start += 1;
            continue;
        }
        var end = start;
        while (end + 1 < residues.len and joined(residues[end], residues[end + 1]) and !skip.residue(chain_index, end + 1)) end += 1;
        defer start = end + 1;
        var span: Span = .{ .first = start, .last = end };
        if (start > 0 and joined(residues[start - 1], residues[start])) {
            if (skip.other(chain_index, start - 1)) |before| {
                if (before.traced()) span.open_start = true else span.lead = true;
            }
        }
        if (end + 1 < residues.len and joined(residues[end], residues[end + 1]) and skip.other(chain_index, end + 1) != null) span.tail = true;
        if (span.lead) span.first -= 1;
        if (span.tail) span.last += 1;
        try out.append(scratch, span);
    }
    return out.items;
}

/// Calls `context.piece(Piece, residues)` for every connected piece of every
/// chain, with positions already in view space. Slices are scratch memory.
pub fn forEachPiece(
    scratch: Allocator,
    s: *const structure.Structure,
    view: orient.View,
    scheme: style.Scheme,
    /// Draw helices and strands as coil too: the `backbone` style.
    coil_only: bool,
    /// Chains, or residues, to leave out.
    skip: Skip,
    context: anytype,
) !void {
    for (s.chains, 0..) |chain, chain_index| {
        if (skip.chain(chain_index)) continue;
        for (try spans(scratch, chain, chain_index, skip)) |span| {
            const start = span.first;
            const n = chain.residues.len;
            const at_seam = chain.closed and n > 2 and !span.tail and span.last + 1 == n and joined(chain.residues[n - 1], chain.residues[0]);
            const closed = at_seam and !span.lead and start == 0;
            // Where a part of a closed chain is left out, its last piece is
            // carried on to the first residue, if that is drawn.
            const onward = at_seam and start > 0 and (!skip.residue(chain_index, 0) or skip.other(chain_index, 0) != null);
            const residues = if (closed or onward) try std.mem.concat(scratch, structure.Residue, &.{ chain.residues[start..], chain.residues[0..1] }) else chain.residues[start .. span.last + 1];
            const piece: Piece = .{
                .trace = try scratch.alloc(Vec3, residues.len),
                .guide = try scratch.alloc(?Vec3, residues.len),
                .ss = try scratch.alloc(Ss, residues.len),
                .color = try scratch.alloc(Rgb, residues.len),
                .kind = residues[0].kind,
                .chain = chain_index,
                .first = start,
                .lead = span.lead,
                .tail = span.tail or onward,
                .open_start = span.open_start,
                .bent = chain.bent,
                .closed = closed,
            };
            for (residues, 0..) |residue, i| {
                piece.trace[i] = view.apply(residue.trace);
                piece.guide[i] = if (residue.guide) |g| view.apply(g) else null;
                // A borrowed residue is the joint to the next style: coil.
                piece.ss[i] = if (coil_only or residue.kind == .nucleic or !(closed or piece.owns(i))) .coil else residue.ss;
                piece.color[i] = scheme.residue(chain, chain_index, (start + i) % n);
            }
            try context.piece(piece, residues);
        }
    }
}

/// Where the cartoon passes each trace atom among `shown`, in view space, by
/// atom index. A link's side chain is drawn up to its trace atom, and the
/// cartoon of a strand or a loop does not pass through that atom: the stick
/// ends here instead, so that it reaches the ribbon.
pub const Anchors = struct {
    at: std.AutoHashMapUnmanaged(u32, Vec3) = .empty,

    pub fn find(
        scratch: Allocator,
        s: *const structure.Structure,
        view: orient.View,
        scheme: style.Scheme,
        coil_only: bool,
        skip: Skip,
        params: ribbon.Params,
        shown: []const u32,
    ) Allocator.Error!Anchors {
        var wanted: std.AutoHashMapUnmanaged([3]u32, u32) = .empty;
        for (shown) |index| {
            const atom = s.atoms[index];
            if (atom.hetero) continue;
            try wanted.put(scratch, @bitCast(atom.pos), index);
        }
        var anchors: Anchors = .{};
        if (wanted.count() == 0) return anchors;
        const Collector = struct {
            scratch: Allocator,
            params: ribbon.Params,
            wanted: *const std.AutoHashMapUnmanaged([3]u32, u32),
            out: *Anchors,

            pub fn piece(self: @This(), p: Piece, residues: []const structure.Residue) Allocator.Error!void {
                if (p.trace.len < 2) return;
                var path: ?[]Vec3 = null;
                for (residues, 0..) |residue, i| {
                    if (!p.owns(i)) continue;
                    const index = self.wanted.get(@bitCast(residue.trace)) orelse continue;
                    if (path == null) path = try ribbon.curve(self.scratch, p.trace, p.ss, self.params.of(p.closed));
                    try self.out.at.put(self.scratch, index, path.?[i]);
                }
            }
        };
        try forEachPiece(scratch, s, view, scheme, coil_only, skip, Collector{ .scratch = scratch, .params = params, .wanted = &wanted, .out = &anchors });
        return anchors;
    }

    /// The atom's place in the picture.
    pub fn place(self: *const Anchors, s: *const structure.Structure, view: orient.View, index: u32) Vec3 {
        return self.at.get(index) orelse view.apply(s.atoms[index].pos);
    }
};

const PieceDrawer = struct {
    b: *Builder,
    view: orient.View,
    params: ribbon.Params,
    /// Width of a protein's tube.
    width: f32 = coil_width,
    /// Multiplies the width of the tubes of protein and nucleic acid.
    scale: f32 = 1,
    /// Multiplies the width of the tubes and the rods of nucleic acid, on
    /// top of `scale`.
    nucleic_scale: f32 = 1,
    helix: style.Helix = .ribbon,
    /// The B-factors the `putty` style draws thinnest and thickest.
    putty: ?[2]f32 = null,
    chains: []const structure.Chain = &.{},
    /// Where the light comes from.
    sun: Vec3,

    pub fn piece(self: PieceDrawer, p: Piece, residues: []const structure.Residue) Allocator.Error!void {
        const b = self.b;
        b.body = if (p.chain < self.chains.len) self.chains[p.chain].ordinal + 1 else 1;
        if (p.kind == .nucleic) {
            for (residues, 0..) |residue, i| {
                if (!p.owns(i)) continue;
                const to = residue.base_tip orelse continue;
                try b.stick(p.trace[i], self.view.apply(to), 0.7 * self.nucleic_scale, p.color[i]);
            }
        }
        if (p.trace.len == 1) return b.ball(p.trace[0], 0.9 * self.scale * (if (p.kind == .nucleic) self.nucleic_scale else 1), p.color[0]);

        const cylinders: []const HelixRun = if (self.helix == .cylinder and !p.bent) try straighten(b.scratch, p) else &.{};
        const path = try ribbon.trace(b.scratch, p.trace, p.guide, p.ss, self.params.of(p.closed));
        const strip = b.strip();
        var width: f32 = self.scale * if (p.kind == .nucleic) nucleic_width * self.nucleic_scale else self.width;
        var previous_run: ?usize = null;
        var previous_arrow = false;
        {
            // A stick along the axis of every helix, a piece per residue.
            for (cylinders) |run| {
                const i = run.first;
                const j = run.last;
                const axis = run.axis;
                const n: f32 = @floatFromInt(j - i + 1);
                // One strip, so that the pieces are outlined as one body.
                const body = b.strip();
                for (i..j + 1) |r| {
                    const from = vec.lerp(axis[0], axis[1], @as(f32, @floatFromInt(r - i)) / n);
                    const to = vec.lerp(axis[0], axis[1], @as(f32, @floatFromInt(r - i + 1)) / n);
                    var prim: Prim = .{
                        .kind = .tube,
                        .z = 0.5 * (from[2] + to[2]),
                        .strip = body,
                        .index = @intCast(r - i),
                        .size = 2 * helix_cylinder_radius,
                        .base = p.color[r],
                    };
                    prim.place(&.{ from, to });
                    try b.add(prim);
                }
            }
        }
        for (path.segments, 0..) |segment, s| {
            const a = path.pos[s];
            const c = path.pos[s + 1];
            const middle = vec.lerp(a, c, 0.5);
            const z = 0.5 * (a[2] + c[2]);
            const base = p.color[segment.residue];
            if (self.putty) |range| {
                if (p.kind != .nucleic) width = 2 * puttyRadius(style.bLevel(range, residues[segment.residue].b_factor));
            }

            // Inside a cylinder the curve is its axis, drawn as the tube
            // that the loops either side continue.
            if (segment.ss == .coil or (segment.ss == .helix and self.helix == .cylinder and !p.bent)) {
                // A coil that starts or ends the piece gets a rounded,
                // outlined end; the tube is outlined along its sides only.
                if (s == 0 and !p.open_start and !p.closed) try b.cap(a, 0.5 * width, base, middle);
                if (s + 1 == path.segments.len and !p.closed) try b.cap(c, 0.5 * width, base, middle);
                previous_run = null;
                previous_arrow = false;
                var prim: Prim = .{ .kind = .tube, .z = z, .strip = strip, .index = @intCast(s), .size = width, .base = base };
                prim.place(&.{ a, c });
                try b.add(prim);
                continue;
            }

            const l0 = vec.sub(a, vec.scale(path.side[s], segment.w0));
            const r0 = vec.add(a, vec.scale(path.side[s], segment.w0));
            const l1 = vec.sub(c, vec.scale(path.side[s + 1], segment.w1));
            const r1 = vec.add(c, vec.scale(path.side[s + 1], segment.w1));

            // Face shading. For a helix the face turned toward the axis is
            // the inside of the ribbon and is drawn darker.
            var normal = vec.normalizeOr(vec.add(path.normal[s], path.normal[s + 1]), .{ 0, 0, 1 });
            var shade: f32 = 1;
            var lined = false;
            const r = segment.residue;
            if (segment.ss == .helix and r > 0 and r + 1 < p.trace.len) {
                const outward = vec.sub(vec.scale(p.trace[r], 2), vec.add(p.trace[r - 1], p.trace[r + 1]));
                if (vec.dot(normal, outward) < 0) normal = vec.scale(normal, -1);
                if (normal[2] < 0) shade = inside;
                lined = true;
            }
            const outer = normal;
            if (normal[2] < 0) normal = vec.scale(normal, -1);
            shade *= grazed + (1 - grazed) * @max(vec.dot(normal, self.sun), 0);

            var prim: Prim = .{ .kind = .ribbon, .z = z, .strip = strip, .index = @intCast(s), .base = base, .shade = shade, .normal = outer, .lined = lined };
            prim.place(&.{ l0, r0, r1, l1 });
            try b.add(prim);

            // Ink that is not a side of the ribbon sits just above its face.
            if (previous_run == null or previous_run.? != segment.run) {
                try b.inkLine(l0, r0, middle);
            } else if (segment.in_arrow and !previous_arrow) {
                const shaft = self.params.strand_half_width;
                try b.inkLine(l0, vec.sub(a, vec.scale(path.side[s], shaft)), middle);
                try b.inkLine(r0, vec.add(a, vec.scale(path.side[s], shaft)), middle);
            }
            const next_same = s + 1 < path.segments.len and path.segments[s + 1].ss != .coil and
                path.segments[s + 1].run == segment.run;
            if (!next_same and segment.w1 > 0.05) try b.inkLine(l1, r1, middle);

            previous_run = segment.run;
            previous_arrow = segment.in_arrow;
        }
    }
};

/// Finds the residue an atom belongs to while walking atoms in file order.
pub const ResidueCursor = struct {
    chain: ?usize = null,
    ordinal: ?u32 = null,
    residue: usize = 0,

    /// Index of `atom`'s chain among the polymer chains.
    pub fn chainOf(self: *ResidueCursor, s: *const structure.Structure, atom: structure.Atom) ?usize {
        if (self.ordinal == null or self.ordinal.? != atom.chain) {
            self.ordinal = atom.chain;
            self.chain = chainIndexOf(s, atom.chain);
            self.residue = 0;
        }
        return self.chain;
    }

    /// Index of `atom`'s residue in its chain, or `null` when the residue
    /// could not be traced and so is not in the chain.
    pub fn residueOf(self: *ResidueCursor, s: *const structure.Structure, atom: structure.Atom) ?usize {
        const chain = self.chainOf(s, atom) orelse return null;
        if (atom.hetero) return null;
        const residues = s.chains[chain].residues;
        if (self.residue < residues.len and residues[self.residue].seq == atom.seq) return self.residue;
        // Atoms and residues are in the same order, so look ahead first.
        for (self.residue..residues.len) |i| {
            if (residues[i].seq == atom.seq) {
                self.residue = i;
                return i;
            }
        }
        for (0..@min(self.residue, residues.len)) |i| {
            if (residues[i].seq == atom.seq) {
                self.residue = i;
                return i;
            }
        }
        return null;
    }
};

/// Colours of the polymer atoms drawn beside a cartoon (a link's side
/// chain, a pocket's): carbon in the colour of its residue, so that the
/// side chain is seen to belong to its chain and apart from the ligand,
/// every other atom by element.
pub const SideColors = struct {
    /// Atom indices, ascending, and the colour of each.
    shown: []const u32 = &.{},
    colors: []const style.Rgb = &.{},

    pub fn find(scratch: Allocator, s: *const structure.Structure, scheme: style.Scheme, shown: []const u32) Allocator.Error!SideColors {
        const colors = try scratch.alloc(style.Rgb, shown.len);
        var cursor: ResidueCursor = .{};
        for (shown, colors) |index, *color| {
            const atom = s.atoms[index];
            color.* = scheme.ligand(atom);
            if (!std.mem.eql(u8, &atom.element, "C ")) continue;
            const chain = cursor.chainOf(s, atom) orelse continue;
            color.* = if (cursor.residueOf(s, atom)) |r| scheme.residueAt(atom, s.chains[chain], chain, r) else scheme.inLight(atom, scheme.painted.atom(atom) orelse scheme.chain(s.chains[chain], chain));
        }
        return .{ .shown = shown, .colors = colors };
    }

    /// The colour of atom `index`: a ligand's own, or a side chain's.
    pub fn of(self: SideColors, scheme: style.Scheme, s: *const structure.Structure, index: u32) style.Rgb {
        const atom = s.atoms[index];
        if (!atom.hetero) {
            if (std.sort.binarySearch(u32, self.shown, index, struct {
                fn order(key: u32, item: u32) std.math.Order {
                    return std.math.order(key, item);
                }
            }.order)) |at| return self.colors[at];
        }
        return scheme.ligand(atom);
    }
};

/// The atoms of the residues whose side chains the options ask for, or
/// nothing when they ask for none.
pub fn sticksOf(scratch: Allocator, s: *const structure.Structure, options: style.Options) Allocator.Error![]const bool {
    if (options.sticks.len == 0) return &.{};
    return select.lenient(scratch, s, options.sticks, options.chain_ids);
}

/// What the spotlight leaves of the colour of each residue. A selection of
/// nothing lights everything.
/// The bonds drawn as sticks beside the polymer, with the polymer atoms
/// they show: those of the ligands with their links and the pocket, and the
/// side chains `options.sticks` asks for, which are there whatever is made of
/// the ligands. `null` where there is none to look for.
pub fn besides(scratch: Allocator, s: *const structure.Structure, options: style.Options, chosen: style.Style, passes: Passes) Allocator.Error!?bonds.Found {
    const traced = !chosen.atomic();
    if (options.ligands != .none and options.ligands != .spheres)
        return try bonds.findWith(scratch, s, options.links, traced, options.pocket, try sticksOf(scratch, s, options), try passes.hiddenAtoms(scratch, s));
    if (!traced or options.sticks.len == 0) return null;
    const all = try bonds.findWith(scratch, s, .none, true, 0, try sticksOf(scratch, s, options), try passes.hiddenAtoms(scratch, s));
    var kept: usize = 0;
    for (all.bonds) |bond| {
        if (s.atoms[bond.a].hetero) continue;
        all.bonds[kept] = bond;
        kept += 1;
    }
    return .{ .bonds = all.bonds[0..kept], .shown = all.shown };
}

fn litBy(scratch: Allocator, s: *const structure.Structure, options: style.Options) Allocator.Error!style.Lit {
    const given = options.spotlight;
    if (given.selection.len == 0 or given.dim <= 0) return .{};
    const chosen = try select.lenient(scratch, s, given.selection, options.chain_ids);
    if (std.mem.indexOfScalar(bool, chosen, true) == null) return .{};
    const reach = std.math.clamp(given.reach, 0, style.Spotlight.max_reach);
    const away = try select.distances(scratch, s.atoms, chosen, reach);
    var top: u32 = 0;
    for (s.atoms) |atom| top = @max(top, atom.group);
    const groups = try scratch.alloc(f32, @as(usize, top) + 1);
    @memset(groups, 0);
    for (s.atoms, chosen, away) |atom, lit, d| groups[atom.group] = @max(groups[atom.group], if (lit) 1 else style.Lit.kept(@max(d, 1e-3), reach));
    const chains = try scratch.alloc([]f32, s.chains.len);
    for (chains, s.chains) |*of_chain, chain| {
        of_chain.* = try scratch.alloc(f32, chain.residues.len);
        @memset(of_chain.*, 0);
    }
    var cursor: ResidueCursor = .{};
    for (s.atoms) |atom| {
        const chain = cursor.chainOf(s, atom) orelse continue;
        if (cursor.residueOf(s, atom)) |r| chains[chain][r] = groups[atom.group];
    }
    return .{
        .groups = groups,
        .chains = chains,
        .dim = given.dim,
        .ground = given.ground orelse paint.defaultBackground(options.look) orelse .{ 255, 255, 255 },
    };
}

/// Resolves the colours the options give to selections, and the spotlight.
pub fn painted(scratch: Allocator, s: *const structure.Structure, options: style.Options) Allocator.Error!style.Painted {
    var out = try paintedOnly(scratch, s, options);
    out.lit = try litBy(scratch, s, options);
    return out;
}

fn paintedOnly(scratch: Allocator, s: *const structure.Structure, options: style.Options) Allocator.Error!style.Painted {
    if (options.paints.len == 0) return .{};
    var top: u32 = 0;
    for (s.atoms) |atom| top = @max(top, atom.group);
    const groups = try scratch.alloc(?style.Rgb, @as(usize, top) + 1);
    @memset(groups, null);
    const chains = try scratch.alloc([]?style.Rgb, s.chains.len);
    for (chains, s.chains) |*of_chain, chain| {
        of_chain.* = try scratch.alloc(?style.Rgb, chain.residues.len);
        @memset(of_chain.*, null);
    }
    // Each atom's own paint, the last that names it.
    const own = try scratch.alloc(?style.Rgb, s.atoms.len);
    @memset(own, null);
    // The atoms a paint names by name or element take it whatever their
    // element; a later paint of whole residues gives them back theirs.
    var exact: std.AutoHashMapUnmanaged(u64, style.Rgb) = .empty;
    for (options.paints) |one| {
        const mask = try select.lenientAtoms(scratch, s, one.selection, options.chain_ids);
        const by_atom = select.namesAtoms(scratch, one.selection);
        var cursor: ResidueCursor = .{};
        for (s.atoms, mask, own) |atom, chosen, *rgb| {
            if (!chosen) continue;
            rgb.* = one.rgb;
            if (by_atom) try exact.put(scratch, style.Painted.atomKey(atom), one.rgb) else _ = exact.remove(style.Painted.atomKey(atom));
            groups[atom.group] = one.rgb;
            const chain = cursor.chainOf(s, atom) orelse continue;
            if (cursor.residueOf(s, atom)) |r| chains[chain][r] = one.rgb;
        }
    }
    // A residue whose atoms are not all painted alike is painted atom by
    // atom where its atoms are drawn.
    const split = try scratch.alloc(bool, groups.len);
    @memset(split, false);
    var atoms: std.AutoHashMapUnmanaged(u64, style.Rgb) = .empty;
    var start: usize = 0;
    while (start < s.atoms.len) {
        var end = start + 1;
        while (end < s.atoms.len and s.atoms[end].group == s.atoms[start].group) end += 1;
        defer start = end;
        // A ligand without carbon, such as an ion or a sulfate, has none for
        // the paint of its residue to show on: it takes it whole.
        const carbon = for (s.atoms[start..end]) |atom| {
            if (!atom.hetero or std.mem.eql(u8, &atom.element, "C ")) break true;
        } else false;
        if (!carbon) for (s.atoms[start..end], own[start..end]) |atom, rgb| {
            if (rgb) |chosen| try exact.put(scratch, style.Painted.atomKey(atom), chosen);
        };
        const first = own[start];
        const alike = for (own[start + 1 .. end]) |rgb| {
            if ((rgb == null) != (first == null) or (rgb != null and !std.mem.eql(u8, &rgb.?, &first.?))) break false;
        } else true;
        if (alike) continue;
        split[s.atoms[start].group] = true;
        for (s.atoms[start..end], own[start..end]) |atom, rgb| {
            if (rgb) |chosen| try atoms.put(scratch, style.Painted.atomKey(atom), chosen);
        }
    }
    return .{ .groups = groups, .chains = chains, .split = split, .atoms = atoms, .exact = exact };
}

/// Index of the polymer chain with asym ordinal `ordinal`, if any.
pub fn chainIndexOf(s: *const structure.Structure, ordinal: u32) ?usize {
    for (s.chains, 0..) |chain, i| {
        if (chain.ordinal == ordinal) return i;
    }
    return null;
}

/// Draws the polymer of the chains whose style is `chosen`.
fn drawPass(
    b: *Builder,
    scratch: Allocator,
    s: *const structure.Structure,
    view: orient.View,
    options: style.Options,
    passes: Passes,
    chosen: style.Style,
    params: ribbon.Params,
) Allocator.Error!void {
    const skip = try passes.skips(scratch, chosen);
    var scheme = style.Scheme.init(options, s, chosen);
    scheme.setMark(s, options.mark);
    scheme.painted = try painted(scratch, s, options);
    switch (chosen) {
        .auto => unreachable,
        .cartoon, .backbone, .putty => {
            const drawer: PieceDrawer = .{
                .b = b,
                .chains = s.chains,
                .sun = sunOf(options),
                .view = view,
                .params = params,
                .width = if (chosen == .backbone) backbone_width else coil_width,
                .scale = if (chosen == .backbone) options.backbone_scale else 1,
                .nucleic_scale = if (chosen == .backbone) 1 else options.nucleic_scale,
                .helix = if (chosen == .cartoon) options.helix else .ribbon,
                .putty = if (chosen == .putty) style.bRange(s) else null,
            };
            try forEachPiece(scratch, s, view, scheme, chosen != .cartoon, skip, drawer);
        },
        .residues => for (s.chains, 0..) |chain, chain_index| {
            if (skip.chain(chain_index)) continue;
            for (chain.residues, 0..) |residue, i| {
                if (skip.residue(chain_index, i)) continue;
                b.body = chain.ordinal + 1;
                try b.ball(view.apply(residue.trace), if (residue.kind == .nucleic) 3.4 else 2.3, scheme.residue(chain, chain_index, i));
            }
        },
        .surface => {
            const colors = try scratch.alloc(Rgb, s.atoms.len);
            const left_out = try scratch.alloc(bool, s.atoms.len);
            var cursor: ResidueCursor = .{};
            const by_residue = scheme.perResidue();
            for (s.atoms, colors, left_out, 0..) |atom, *color, *skipped, index| {
                const chain_index = cursor.chainOf(s, atom);
                skipped.* = atom.hetero or !passes.covers(chosen, s, index, chain_index);
                if (skipped.*) continue;
                const residue_index = if (by_residue) cursor.residueOf(s, atom) else null;
                color.* = if (scheme.by == .element or chain_index == null)
                    scheme.atom(atom, s, chain_index, residue_index)
                else if (residue_index) |r|
                    scheme.residueAt(atom, s.chains[chain_index.?], chain_index.?, r)
                else
                    scheme.inLight(atom, scheme.chain(s.chains[chain_index.?], chain_index.?));
            }
            // Coarser than for pixels, and coarser the larger the structure:
            // every face is written into the file.
            const thousands = @as(f32, @floatFromInt(s.atoms.len)) / 1000;
            const made = try surface.build(scratch, s.atoms, left_out, try surfaceSides(scratch, s, scheme, false), @max(1.2, 0.73 * std.math.cbrt(thousands)), surface.max_points, options.surface_smooth);
            const places = try scratch.alloc(Vec3, made.positions.len);
            for (made.positions, places) |p, *place| place.* = view.apply(p);

            // The faces turned to the reader, in two tones. An edge is inked
            // where the surface turns away behind it (the silhouette) and
            // where two chains meet.
            const Side = struct { front: u8 = 0, back: u8 = 0, chain: u32 = 0, mixed: bool = false };
            var edges: std.AutoHashMapUnmanaged(u64, Side) = .empty;
            const sun = sunOf(options);
            const group = b.strip();
            for (made.quads, 0..) |quad, index| {
                var normal: Vec3 = .{ 0, 0, 0 };
                var z: f32 = 0;
                for (quad) |corner| {
                    normal = vec.add(normal, vec.apply(view.rotation, made.normals[corner]));
                    z += 0.25 * places[corner][2];
                }
                normal = vec.normalizeOr(normal, .{ 0, 0, 1 });
                const front = normal[2] > 0;
                const owner = made.owners[quad[0]];
                const chain = s.atoms[owner].chain;
                for (0..4) |k| {
                    const from = quad[k];
                    const to = quad[(k + 1) % 4];
                    const entry = try edges.getOrPut(scratch, (@as(u64, @min(from, to)) << 32) | @max(from, to));
                    if (!entry.found_existing) entry.value_ptr.* = .{ .chain = chain };
                    if (front) entry.value_ptr.front += 1 else entry.value_ptr.back += 1;
                    if (entry.value_ptr.chain != chain) entry.value_ptr.mixed = true;
                }
                if (!front) continue;
                b.body = chain + 1;
                var prim: Prim = .{
                    .kind = .face,
                    .z = z,
                    .strip = group,
                    .index = @intCast(index),
                    .base = colors[owner],
                    .shade = if (vec.dot(normal, sun) > 0.3) 1.0 else 0.8,
                };
                prim.place(&.{ places[quad[0]], places[quad[1]], places[quad[2]], places[quad[3]] });
                try b.add(prim);
            }
            var it = edges.iterator();
            while (it.next()) |entry| {
                const side = entry.value_ptr.*;
                if (side.front == 0) continue;
                if (side.back == 0 and !side.mixed) continue;
                const from = places[@intCast(entry.key_ptr.* >> 32)];
                const to = places[@intCast(entry.key_ptr.* & 0xffffffff)];
                try b.inkLine(from, to, .{ 0, 0, @max(from[2], to[2]) + 0.05 - ink_over });
            }
        },
        .atoms, .sticks, .balls => {
            const spheres = chosen == .atoms;
            const colors = try scratch.alloc(Rgb, s.atoms.len);
            const mine = try scratch.alloc(bool, s.atoms.len);
            var cursor: ResidueCursor = .{};
            const by_residue = scheme.perResidue();
            for (s.atoms, colors, mine, 0..) |atom, *color, *covered, index| {
                const chain_index = cursor.chainOf(s, atom);
                covered.* = passes.covers(chosen, s, index, chain_index);
                if (!covered.*) continue;
                const residue_index = if (by_residue) cursor.residueOf(s, atom) else null;
                color.* = scheme.atom(atom, s, chain_index, residue_index);
                if (chosen != .atoms and atom.hetero) continue;
                const radius: f32 = switch (chosen) {
                    .atoms => style.vdwRadius(atom.element) * 0.92 * (if (atom.hetero) options.heteroScale(atom) else 1),
                    .sticks => 0.5 * stick_width,
                    else => ball_radius,
                };
                b.body = bodyOf(atom);
                try b.ball(view.apply(atom.pos), radius, color.*);
            }
            if (!spheres) {
                const width: f32 = if (chosen == .sticks) stick_width else ball_stick_width;
                for (try bonds.polymer(scratch, s)) |bond| {
                    if (!mine[bond.a] or !mine[bond.b]) continue;
                    const from = view.apply(s.atoms[bond.a].pos);
                    const to = view.apply(s.atoms[bond.b].pos);
                    const mid = vec.lerp(from, to, 0.5);
                    b.body = bodyOf(s.atoms[bond.a]);
                    try b.stick(from, mid, width, colors[bond.a]);
                    b.body = bodyOf(s.atoms[bond.b]);
                    try b.stick(mid, to, width, colors[bond.b]);
                }
            }
        },
    }
}

/// Builds the scene. The caller owns the result.
pub fn build(gpa: Allocator, s: *const structure.Structure, view: orient.View, options: style.Options) Allocator.Error!Scene {
    var scratch_arena = std.heap.ArenaAllocator.init(gpa);
    defer scratch_arena.deinit();
    const scratch = scratch_arena.allocator();

    var b: Builder = .{ .gpa = gpa, .scratch = scratch };
    errdefer b.prims.deinit(gpa);

    const chosen: style.Style = switch (options.style) {
        .auto => if (s.residueCount() > residue_threshold) .residues else .cartoon,
        else => |given| given,
    };
    const params: ribbon.Params = .{ .loop_smoothing = options.loop_smoothing };
    const passes: Passes = try .init(scratch, s, options, chosen);

    for (std.enums.values(style.Style)) |pass| {
        if (!passes.has(pass)) continue;
        try drawPass(&b, scratch, s, view, options, passes, pass, params);
    }
    var scheme = style.Scheme.init(options, s, chosen);
    scheme.setMark(s, options.mark);
    scheme.painted = try painted(scratch, s, options);

    if (chosen != .atoms) {
        const spheres = options.ligands == .spheres;
        if (try besides(scratch, s, options, chosen, passes)) |all| {
            const found = all.bonds;
            const anchors: Anchors = if (chosen.traced())
                try .find(scratch, s, view, scheme, chosen != .cartoon, try passes.skips(scratch, chosen), params, all.shown)
            else
                .{};
            const sides: SideColors = try .find(scratch, s, scheme, all.shown);
            for (all.shown, sides.colors) |index, color| {
                if (passes.hides(s, index)) continue;
                b.body = bodyOf(s.atoms[index]);
                try b.ball(anchors.place(s, view, index), 0.3, color);
            }
            for (found, 0..) |bond, bond_index| {
                const a = s.atoms[bond.a];
                const c = s.atoms[bond.b];
                if (passes.hides(s, bond.a) or passes.hides(s, bond.b)) continue;
                const pa = anchors.place(s, view, bond.a);
                const pc = anchors.place(s, view, bond.b);
                const neighbour: ?Vec3 = if (bond.order > 1)
                    (if (bonds.neighbourOf(found, bond_index)) |n| view.apply(s.atoms[n].pos) else null)
                else
                    null;
                const scale = if (a.hetero and c.hetero) options.ligand_scale else 1;
                const width = scale * @as(f32, if (bond.kind == .metal) 0.18 else if (bond.order == 1) 0.42 else 0.22);
                for (bonds.offsets(pa, pc, bond.order, neighbour, 0.44).slice()) |offset| {
                    const from = vec.add(pa, offset);
                    const to = vec.add(pc, offset);
                    const mid = vec.lerp(from, to, 0.5);
                    b.body = bodyOf(a);
                    try b.stick(from, mid, width, sides.of(scheme, s, bond.a));
                    b.body = bodyOf(c);
                    try b.stick(mid, to, width, sides.of(scheme, s, bond.b));
                }
            }
        }
        if (options.ligands != .none) for (s.atoms, 0..) |atom, i| {
            if (!atom.hetero or passes.hides(s, i)) continue;
            const lone = bonds.isLone(s.atoms, i);
            // As sticks, a joint as wide as a single bond's stick.
            const ball: f32 = if (options.ligands == .sticks) 0.21 else 0.36;
            const radius = options.heteroScale(atom) * if (spheres) style.vdwRadius(atom.element) * 0.92 else if (lone) (if (structure.isWater(atom)) @as(f32, 0.5) else 1.15) else ball;
            b.body = bodyOf(atom);
            try b.ball(view.apply(atom.pos), radius, scheme.ligand(atom));
        };
    }

    const prims = try b.prims.toOwnedSlice(gpa);
    var scene: Scene = .{ .prims = prims, .min = .{ 0, 0 }, .max = .{ 0, 0 }, .style = chosen };
    finish(&scene);
    return scene;
}

/// Builds the scene of a chemical component: balls and sticks, or
/// van der Waals discs for `atoms`. A double bond is two thin sticks.
pub fn buildCompound(gpa: Allocator, c: *const compound.Compound, view: orient.View, options: style.Options) Allocator.Error!Scene {
    var scratch_arena = std.heap.ArenaAllocator.init(gpa);
    defer scratch_arena.deinit();
    var b: Builder = .{ .gpa = gpa, .scratch = scratch_arena.allocator() };
    errdefer b.prims.deinit(gpa);

    const colors = try compoundColors(b.scratch, c, options);
    const scale = options.ligand_scale;
    const spacefill = options.style == .atoms;
    if (!spacefill) {
        for (c.bonds, 0..) |bond, bond_index| {
            const a = c.atoms[bond.a];
            const d = c.atoms[bond.b];
            const pa = view.apply(a.pos);
            const pd = view.apply(d.pos);
            const offsets = compound.bondOffsets(c, bond_index, view);
            for (offsets.slice()) |offset| {
                const from = vec.add(pa, offset);
                const to = vec.add(pd, offset);
                const mid = vec.lerp(from, to, 0.5);
                const width: f32 = scale * @as(f32, if (bond.order == 1) 0.30 else 0.17);
                try b.stick(from, mid, width, colors[bond.a]);
                try b.stick(mid, to, width, colors[bond.b]);
            }
        }
    }
    for (c.atoms, colors) |atom, color| {
        const radius = scale * if (spacefill) style.vdwRadius(atom.element) * 0.92 else if (options.style == .sticks) 0.15 else style.ballRadius(atom.element);
        try b.ball(view.apply(atom.pos), radius, color);
    }
    const prims = try b.prims.toOwnedSlice(gpa);
    var scene: Scene = .{ .prims = prims, .min = .{ 0, 0 }, .max = .{ 0, 0 }, .style = if (spacefill) .atoms else .cartoon };
    finish(&scene);
    return scene;
}

/// Resolves colours against the scene's depth range and measures its extent.
fn finish(scene: *Scene) void {
    if (scene.prims.len == 0) return;
    var min: [2]f32 = @splat(std.math.inf(f32));
    var max: [2]f32 = @splat(-std.math.inf(f32));
    for (scene.prims) |prim| {
        const count: usize = switch (prim.kind) {
            .ribbon, .face => 4,
            .tube, .ink => 2,
            .ball => 1,
        };
        const pad = if (prim.kind == .ribbon or prim.kind == .ink or prim.kind == .face) 0 else prim.size;
        for (prim.points[0..count]) |p| {
            for (0..2) |k| {
                min[k] = @min(min[k], p[k] - pad);
                max[k] = @max(max[k], p[k] + pad);
            }
        }
    }
    scene.min = min;
    scene.max = max;

    scene.fade(.{ 255, 255, 255 });
}

test "far shapes fade toward the paper they are on" {
    const grey: Rgb = .{ 100, 100, 100 };
    var prims = [_]Prim{
        .{ .kind = .ball, .strip = 0, .index = 0, .z = 0, .base = grey, .size = 1 },
        .{ .kind = .ball, .strip = 1, .index = 0, .z = 10, .base = grey, .size = 1 },
    };
    var scene: Scene = .{ .prims = &prims, .min = .{ 0, 0 }, .max = .{ 0, 0 }, .style = .atoms };
    finish(&scene);
    const white = [_]Rgb{ prims[0].color, prims[0].ink, prims[1].color };
    try std.testing.expect(white[0][0] > 150);
    scene.fade(.{ 0, 0, 80 });
    try std.testing.expect(prims[0].color[0] < 60);
    try std.testing.expectEqual(grey, prims[1].color);
    // Over white it is as it was built.
    scene.fade(.{ 255, 255, 255 });
    try std.testing.expectEqual(white, [_]Rgb{ prims[0].color, prims[0].ink, prims[1].color });
}

test "a link's side chain ends on the ribbon, not on the trace atom" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    // A zigzag strand of five residues; the cartoon runs down its middle.
    var residues: [5]structure.Residue = undefined;
    var atoms: [5]structure.Atom = undefined;
    for (0..5) |i| {
        const pos: Vec3 = .{ 3.3 * @as(f32, @floatFromInt(i)), if (i % 2 == 0) 1 else -1, 0 };
        residues[i] = .{ .seq = @intCast(i + 1), .kind = .protein, .trace = pos, .guide = null, .ss = .strand };
        atoms[i] = .{
            .pos = pos,
            .element = "C ".*,
            .chain = 0,
            .entity = 0,
            .hetero = false,
            .group = @intCast(i + 1),
            .seq = @intCast(i + 1),
            .name_key = structure.nameKey("CA"),
        };
    }
    var chains = [_]structure.Chain{.{ .asym = "A", .entity = 0, .ordinal = 0, .residues = &residues }};
    var s: structure.Structure = .{ .arena = std.heap.ArenaAllocator.init(std.testing.allocator) };
    defer s.deinit();
    s.atoms = &atoms;
    s.chains = &chains;
    const view: orient.View = .{ .center = .{ 0, 0, 0 }, .rotation = vec.identity };
    const scheme = style.Scheme.init(.{ .color = .chain }, &s, .cartoon);
    const anchors = try Anchors.find(arena, &s, view, scheme, false, .{}, .{}, &.{2});
    // 1-2-1 with the neighbours at y = -1: (-1 + 2 - 1) / 4.
    const at = anchors.place(&s, view, 2);
    try std.testing.expectApproxEqAbs(@as(f32, 6.6), at[0], 1e-5);
    try std.testing.expectApproxEqAbs(@as(f32, 0), at[1], 1e-5);
    // An atom the cartoon does not pass stays where it is.
    try std.testing.expectEqual(atoms[1].pos, anchors.place(&s, view, 1));
}

test "steps too long to be bonded are told from residues that are missing" {
    var residues: [21]structure.Residue = undefined;
    for (&residues, 0..) |*residue, i| {
        residue.* = .{ .seq = @intCast(i + 1), .kind = .protein, .trace = .{ 3.8 * @as(f32, @floatFromInt(i)), 0, 0 }, .guide = null };
    }
    const chain: structure.Chain = .{ .asym = "A", .entity = 0, .ordinal = 0, .residues = &residues };
    try std.testing.expectEqual(Steps{ .all = 20, .long = 0 }, stepsOf(chain));
    // One break is a break.
    for (residues[10..]) |*residue| residue.trace[0] += 1;
    try std.testing.expectEqual(Steps{ .all = 20, .long = 1 }, stepsOf(chain));
    try std.testing.expect(!stepsOf(chain).many());
    // Residues that the file leaves out are none.
    for (residues[10..]) |*residue| residue.seq += 5;
    try std.testing.expectEqual(Steps{ .all = 19, .long = 0 }, stepsOf(chain));
    // A chain stretched all along falls to pieces.
    for (&residues) |*residue| residue.trace[0] *= 1.25;
    try std.testing.expectEqual(Steps{ .all = 19, .long = 19 }, stepsOf(chain));
    try std.testing.expect(stepsOf(chain).many());
}

test "a chain is cut into runs of one style that meet their neighbours without a gap" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    // Ten residues in a line, close enough to be one piece.
    var residues: [10]structure.Residue = undefined;
    for (&residues, 0..) |*residue, i| {
        residue.* = .{ .seq = @intCast(i + 1), .kind = .protein, .trace = .{ 3.8 * @as(f32, @floatFromInt(i)), 0, 0 }, .guide = null };
    }
    const chain: structure.Chain = .{ .asym = "A", .entity = 0, .ordinal = 0, .residues = &residues };
    const styles = [_]?style.Style{ .cartoon, .cartoon, .cartoon, .surface, .surface, .cartoon, .cartoon, .backbone, .backbone, null };
    const by_chain = [_][]const ?style.Style{&styles};

    // The cartoon: residues 0-2 carried on to the surface's first residue;
    // 5-6 carried back to the surface's last and on to the backbone's
    // first.
    const cartoon = try spans(arena, chain, 0, .{ .styles = &by_chain, .chosen = .cartoon });
    try std.testing.expectEqualSlices(Span, &.{
        .{ .first = 0, .last = 3, .tail = true },
        .{ .first = 4, .last = 7, .lead = true, .tail = true },
    }, cartoon);
    // The backbone goes on from where the cartoon ends, with its own end
    // left open there, and stops short of the hidden residue.
    const backbone = try spans(arena, chain, 0, .{ .styles = &by_chain, .chosen = .backbone });
    try std.testing.expectEqualSlices(Span, &.{.{ .first = 7, .last = 8, .open_start = true }}, backbone);
    // No style has pieces where it draws nothing.
    try std.testing.expectEqual(@as(usize, 0), (try spans(arena, chain, 0, .{ .styles = &by_chain, .chosen = .putty })).len);

    // Without styles of its own the chain is cut where it breaks alone.
    residues[6].trace = .{ 100, 0, 0 };
    try std.testing.expectEqualSlices(Span, &.{
        .{ .first = 0, .last = 5 },
        .{ .first = 6, .last = 6 },
        .{ .first = 7, .last = 9 },
    }, try spans(arena, chain, 0, .{}));
    // Nor is a run carried across a break.
    try std.testing.expectEqualSlices(Span, &.{
        .{ .first = 0, .last = 3, .tail = true },
        .{ .first = 4, .last = 5, .lead = true },
        .{ .first = 6, .last = 6 },
    }, try spans(arena, chain, 0, .{ .styles = &by_chain, .chosen = .cartoon }));
}

test "a closed chain is one piece, and what is left of it meets where it closes" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var residues: [6]structure.Residue = undefined;
    for (&residues, 0..) |*residue, i| {
        const turn = std.math.tau * @as(f32, @floatFromInt(i)) / 6;
        residue.* = .{ .seq = @intCast(i + 1), .kind = .protein, .trace = .{ 3.8 * @cos(turn), 3.8 * @sin(turn), 0 }, .guide = null };
    }
    var chains = [_]structure.Chain{.{ .asym = "A", .entity = 0, .ordinal = 0, .residues = &residues, .closed = true }};
    var s: structure.Structure = .{ .arena = std.heap.ArenaAllocator.init(std.testing.allocator) };
    defer s.deinit();
    s.chains = &chains;
    const Found = struct { first: usize, len: usize, tail: bool, closed: bool };
    const Collector = struct {
        arena: Allocator,
        out: *std.ArrayList(Found),

        pub fn piece(self: @This(), p: Piece, of: []const structure.Residue) !void {
            try std.testing.expectEqual(p.trace.len, of.len);
            try self.out.append(self.arena, .{ .first = p.first, .len = p.trace.len, .tail = p.tail, .closed = p.closed });
        }
    };
    const c: ?style.Style = .cartoon;
    const b: ?style.Style = .backbone;
    const cases = [_]struct { styles: [6]?style.Style, found: []const Found }{
        .{ .styles = .{ c, c, c, c, c, c }, .found = &.{.{ .first = 0, .len = 7, .tail = false, .closed = true }} },
        // One left out in the middle: the last piece ends on the first.
        .{ .styles = .{ c, c, null, c, c, c }, .found = &.{ .{ .first = 0, .len = 2, .tail = false, .closed = false }, .{ .first = 3, .len = 4, .tail = true, .closed = false } } },
        // The first left out, or drawn in another style.
        .{ .styles = .{ null, c, c, c, c, c }, .found = &.{.{ .first = 1, .len = 5, .tail = false, .closed = false }} },
        .{ .styles = .{ b, c, c, c, c, c }, .found = &.{.{ .first = 1, .len = 6, .tail = true, .closed = false }} },
    };
    for (cases) |case| {
        var out: std.ArrayList(Found) = .empty;
        const by_chain = [_][]const ?style.Style{&case.styles};
        const options: style.Options = .{};
        try forEachPiece(arena, &s, .{ .center = .{ 0, 0, 0 }, .rotation = vec.identity }, .init(options, &s, .cartoon), false, .{ .styles = &by_chain, .chosen = .cartoon }, Collector{ .arena = arena, .out = &out });
        try std.testing.expectEqualSlices(Found, case.found, out.items);
    }
}

test "a scene turned is the scene of the turned view" {
    // What a vector spin rests on (`shapes.zig`): the corners, the depths
    // and the shades of the shapes at an angle follow from those at none.
    // (Without its guides a chain's first ribbon would lie as it is seen.)
    const gpa = std.testing.allocator;
    var residues: [24]structure.Residue = undefined;
    for (&residues, 0..) |*residue, i| {
        const t: f32 = @floatFromInt(i);
        // A helix, a loop, a strand and an end with a cap.
        const pos: Vec3 = if (i < 12)
            .{ 2.3 * @cos(1.745 * t), 1.5 * t, 2.3 * @sin(1.745 * t) }
        else
            .{ 3.3 * (t - 11), 17, if (i % 2 == 0) 0.9 else -0.9 };
        residue.* = .{ .seq = @intCast(i + 1), .kind = .protein, .trace = pos, .guide = vec.add(pos, .{ 0, 0, 1.2 }), .ss = if (i < 11) .helix else if (i > 14 and i < 21) .strand else .coil };
    }
    var chains = [_]structure.Chain{.{ .asym = "A", .entity = 0, .ordinal = 0, .residues = &residues }};
    var s: structure.Structure = .{ .arena = std.heap.ArenaAllocator.init(gpa) };
    defer s.deinit();
    s.chains = &chains;
    var still = try build(gpa, &s, .{ .center = .{ 0, 0, 0 }, .rotation = vec.identity }, .{ .style = .cartoon });
    defer still.deinit(gpa);
    const turn: vec.Mat3 = .{ .{ @cos(0.7), 0, @sin(0.7) }, .{ 0, 1, 0 }, .{ -@sin(0.7), 0, @cos(0.7) } };
    var turned = try build(gpa, &s, .{ .center = .{ 0, 0, 0 }, .rotation = turn }, .{ .style = .cartoon });
    defer turned.deinit(gpa);

    try std.testing.expectEqual(still.prims.len, turned.prims.len);
    const sun = vec.normalizeOr(light, light);
    var seen: std.EnumSet(Kind) = .{};
    var lined: usize = 0;
    for (still.prims, turned.prims) |a, b| {
        try std.testing.expectEqual(a.kind, b.kind);
        seen.insert(a.kind);
        const count: usize = switch (a.kind) {
            .ribbon, .face => 4,
            .tube, .ink => 2,
            .ball => 1,
        };
        var middle: f32 = 0;
        for (0..count) |i| {
            const p = vec.apply(turn, .{ a.points[i][0], a.points[i][1], a.depths[i] });
            try std.testing.expectApproxEqAbs(p[0], b.points[i][0], 1e-3);
            try std.testing.expectApproxEqAbs(p[1], b.points[i][1], 1e-3);
            try std.testing.expectApproxEqAbs(p[2], b.depths[i], 1e-3);
            middle += p[2] / @as(f32, @floatFromInt(count));
        }
        if (a.anchor) |at| middle = vec.apply(turn, at)[2] + if (a.kind == .ink) ink_over else -cap_under;
        try std.testing.expectApproxEqAbs(middle, b.z, 1e-3);
        if (a.kind != .ribbon) continue;
        const normal = vec.apply(turn, a.normal);
        var shade = grazed + (1 - grazed) * @max(vec.dot(normal, sun) * @as(f32, if (normal[2] < 0) -1 else 1), 0);
        if (a.lined) lined += 1;
        if (a.lined and normal[2] < 0) shade *= inside;
        try std.testing.expectApproxEqAbs(shade, b.shade, 1e-3);
    }
    for ([_]Kind{ .ribbon, .tube, .ink, .ball }) |kind| try std.testing.expect(seen.contains(kind));
    try std.testing.expect(lined > 0);
}
