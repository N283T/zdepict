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
};

pub const Scene = struct {
    prims: []Prim,
    /// Extent of everything drawn, in view space.
    min: [2]f32,
    max: [2]f32,
    style: style.Style,

    pub fn deinit(self: *Scene, gpa: Allocator) void {
        gpa.free(self.prims);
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
const light: Vec3 = .{ -0.35, 0.50, 0.79 };

const Builder = struct {
    gpa: Allocator,
    scratch: Allocator,
    prims: std.ArrayList(Prim) = .empty,
    next_strip: u32 = 0,

    fn strip(self: *Builder) u32 {
        defer self.next_strip += 1;
        return self.next_strip;
    }

    fn add(self: *Builder, prim: Prim) Allocator.Error!void {
        try self.prims.append(self.gpa, prim);
    }

    fn ball(self: *Builder, p: Vec3, radius: f32, base: Rgb) Allocator.Error!void {
        var prim: Prim = .{ .kind = .ball, .z = p[2], .strip = self.strip(), .index = 0, .size = radius, .base = base };
        prim.points[0] = .{ p[0], p[1] };
        try self.add(prim);
    }

    /// Rounded end of a tube, painted just under the segment it finishes.
    fn cap(self: *Builder, p: Vec3, radius: f32, base: Rgb, z: f32) Allocator.Error!void {
        var prim: Prim = .{ .kind = .ball, .z = z - 0.01, .strip = self.strip(), .index = 0, .size = radius, .base = base };
        prim.points[0] = .{ p[0], p[1] };
        try self.add(prim);
    }

    fn stick(self: *Builder, a: Vec3, b: Vec3, width: f32, base: Rgb) Allocator.Error!void {
        var prim: Prim = .{ .kind = .tube, .z = 0.5 * (a[2] + b[2]), .strip = self.strip(), .index = 0, .size = width, .base = base };
        prim.points[0] = .{ a[0], a[1] };
        prim.points[1] = .{ b[0], b[1] };
        try self.add(prim);
    }

    fn inkLine(self: *Builder, a: Vec3, b: Vec3, z: f32) Allocator.Error!void {
        var prim: Prim = .{ .kind = .ink, .z = z, .strip = self.strip(), .index = 0, .base = style.ink };
        prim.points[0] = .{ a[0], a[1] };
        prim.points[1] = .{ b[0], b[1] };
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
    var closest: u2 = 0;
    for (options.chain_styles) |one| {
        const how = style.chainMatch(one.asym, own, copy);
        if (how > closest) {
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
/// style. Atoms that belong to no chain, and all hetero atoms, go with the
/// picture's own style. A hetero atom is hidden when its own chain id is,
/// and with the hidden chain whose author id it shares: the chain a ligand
/// was deposited with. A chain may be hidden with its ligands left drawn
/// (`style.ChainStyle.ligands`). A hetero atom is hidden too when its
/// component is one of `style.Options.hidden_ligands`.
pub const Passes = struct {
    default: style.Style,
    /// Per chain; `null` for a hidden one.
    per_chain: []?style.Style,
    /// By the ordinal of an atom's chain (in an assembly, of its copy),
    /// modulo the length: whether the hetero atoms that carry it are
    /// hidden.
    hetero_hidden: []bool = &.{},
    /// `comp_key` of the components whose hetero atoms are hidden.
    hidden_comps: []const u32 = &.{},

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
        var hidden_comps: std.ArrayList(u32) = .empty;
        if (options.hidden_ligands.len > 0) {
            for (s.components) |component| {
                if (options.hidesLigand(component.id)) try hidden_comps.append(scratch, component.key);
            }
        }
        return .{ .default = default, .per_chain = per_chain, .hetero_hidden = hetero_hidden, .hidden_comps = hidden_comps.items };
    }

    fn heteroHidden(self: Passes, atom: structure.Atom) bool {
        if (std.mem.indexOfScalar(u32, self.hidden_comps, atom.comp_key) != null) return true;
        if (self.hetero_hidden.len == 0) return false;
        return self.hetero_hidden[atom.chain % self.hetero_hidden.len];
    }

    pub fn has(self: Passes, chosen: style.Style) bool {
        if (chosen == .auto) return false;
        if (chosen == self.default) return true;
        for (self.per_chain) |one| {
            if (one != null and one.? == chosen) return true;
        }
        return false;
    }

    /// Whether the pass for `chosen` draws this atom.
    pub fn covers(self: Passes, chosen: style.Style, atom: structure.Atom, chain_index: ?usize) bool {
        if (atom.hetero) return chosen == self.default and !self.heteroHidden(atom);
        const index = chain_index orelse return chosen == self.default;
        const one = self.per_chain[index] orelse return false;
        return one == chosen;
    }

    /// By atom, whether `hides` it; empty where nothing is hidden.
    pub fn hiddenAtoms(self: Passes, scratch: Allocator, s: *const structure.Structure) Allocator.Error![]const bool {
        const any = self.hetero_hidden.len > 0 or self.hidden_comps.len > 0 or
            for (self.per_chain) |one| {
                if (one == null) break true;
            } else false;
        if (!any) return &.{};
        const out = try scratch.alloc(bool, s.atoms.len);
        for (s.atoms, out) |atom, *hidden| hidden.* = self.hides(s, atom);
        return out;
    }

    /// Whether this atom's chain is hidden.
    pub fn hides(self: Passes, s: *const structure.Structure, atom: structure.Atom) bool {
        if (atom.hetero) return self.heteroHidden(atom);
        const index = chainIndexOf(s, atom.chain) orelse return false;
        return self.per_chain[index] == null;
    }

    /// For each chain, whether the pass for `chosen` leaves it out.
    pub fn skips(self: Passes, scratch: Allocator, chosen: style.Style) Allocator.Error![]bool {
        const out = try scratch.alloc(bool, self.per_chain.len);
        for (self.per_chain, out) |one, *skip| skip.* = one == null or one.? != chosen;
        return out;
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

/// Calls `context.piece(Piece, residues)` for every connected piece of every
/// chain, with positions already in view space. Slices are scratch memory.
pub fn forEachPiece(
    scratch: Allocator,
    s: *const structure.Structure,
    view: orient.View,
    scheme: style.Scheme,
    /// Draw helices and strands as coil too: the `backbone` style.
    coil_only: bool,
    /// Chains to leave out, by index; empty for none.
    skip: []const bool,
    context: anytype,
) !void {
    for (s.chains, 0..) |chain, chain_index| {
        if (skip.len > 0 and skip[chain_index]) continue;
        var start: usize = 0;
        while (start < chain.residues.len) {
            var end = start;
            while (end + 1 < chain.residues.len) : (end += 1) {
                const here = chain.residues[end];
                const there = chain.residues[end + 1];
                const limit = if (here.kind == .protein and there.kind == .protein) protein_break else nucleic_break;
                if (here.kind != there.kind or vec.distance(here.trace, there.trace) > limit) break;
            }
            const residues = chain.residues[start .. end + 1];
            const piece: Piece = .{
                .trace = try scratch.alloc(Vec3, residues.len),
                .guide = try scratch.alloc(?Vec3, residues.len),
                .ss = try scratch.alloc(Ss, residues.len),
                .color = try scratch.alloc(Rgb, residues.len),
                .kind = residues[0].kind,
                .chain = chain_index,
                .first = start,
            };
            for (residues, 0..) |residue, i| {
                piece.trace[i] = view.apply(residue.trace);
                piece.guide[i] = if (residue.guide) |g| view.apply(g) else null;
                piece.ss[i] = if (coil_only or residue.kind == .nucleic) .coil else residue.ss;
                piece.color[i] = scheme.residue(chain, chain_index, start + i);
            }
            try context.piece(piece, residues);
            start = end + 1;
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
        skip: []const bool,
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
                    const index = self.wanted.get(@bitCast(residue.trace)) orelse continue;
                    if (path == null) path = try ribbon.curve(self.scratch, p.trace, p.ss, self.params);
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
    helix: style.Helix = .ribbon,
    /// The B-factors the `putty` style draws thinnest and thickest.
    putty: ?[2]f32 = null,

    pub fn piece(self: PieceDrawer, p: Piece, residues: []const structure.Residue) Allocator.Error!void {
        const b = self.b;
        if (p.kind == .nucleic) {
            for (residues, 0..) |residue, i| {
                const to = residue.base_tip orelse continue;
                try b.stick(p.trace[i], self.view.apply(to), 0.7, p.color[i]);
            }
        }
        if (p.trace.len == 1) return b.ball(p.trace[0], 0.9 * self.scale, p.color[0]);

        const cylinders: []const HelixRun = if (self.helix == .cylinder) try straighten(b.scratch, p) else &.{};
        const path = try ribbon.trace(b.scratch, p.trace, p.guide, p.ss, self.params);
        const strip = b.strip();
        var width: f32 = self.scale * if (p.kind == .nucleic) nucleic_width else self.width;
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
                    prim.points[0] = .{ from[0], from[1] };
                    prim.points[1] = .{ to[0], to[1] };
                    try b.add(prim);
                }
            }
        }
        for (path.segments, 0..) |segment, s| {
            const a = path.pos[s];
            const c = path.pos[s + 1];
            const z = 0.5 * (a[2] + c[2]);
            const base = p.color[segment.residue];
            if (self.putty) |range| {
                if (p.kind != .nucleic) width = 2 * puttyRadius(style.bLevel(range, residues[segment.residue].b_factor));
            }

            // Inside a cylinder the curve is its axis, drawn as the tube
            // that the loops either side continue.
            if (segment.ss == .coil or (segment.ss == .helix and self.helix == .cylinder)) {
                // A coil that starts or ends the piece gets a rounded,
                // outlined end; the tube is outlined along its sides only.
                if (s == 0) try b.cap(a, 0.5 * width, base, z);
                if (s + 1 == path.segments.len) try b.cap(c, 0.5 * width, base, z);
                previous_run = null;
                previous_arrow = false;
                var prim: Prim = .{ .kind = .tube, .z = z, .strip = strip, .index = @intCast(s), .size = width, .base = base };
                prim.points[0] = .{ a[0], a[1] };
                prim.points[1] = .{ c[0], c[1] };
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
            const r = segment.residue;
            if (segment.ss == .helix and r > 0 and r + 1 < p.trace.len) {
                const outward = vec.sub(vec.scale(p.trace[r], 2), vec.add(p.trace[r - 1], p.trace[r + 1]));
                if (vec.dot(normal, outward) < 0) normal = vec.scale(normal, -1);
                if (normal[2] < 0) shade = 0.74;
            }
            if (normal[2] < 0) normal = vec.scale(normal, -1);
            shade *= 0.74 + 0.26 * @max(vec.dot(normal, vec.normalizeOr(light, light)), 0);

            var prim: Prim = .{ .kind = .ribbon, .z = z, .strip = strip, .index = @intCast(s), .base = base, .shade = shade };
            prim.points = .{ .{ l0[0], l0[1] }, .{ r0[0], r0[1] }, .{ r1[0], r1[1] }, .{ l1[0], l1[1] } };
            try b.add(prim);

            // Ink that is not a side of the ribbon sits just above its face.
            const above = z + 0.01;
            if (previous_run == null or previous_run.? != segment.run) {
                try b.inkLine(l0, r0, above);
            } else if (segment.in_arrow and !previous_arrow) {
                const shaft = self.params.strand_half_width;
                try b.inkLine(l0, vec.sub(a, vec.scale(path.side[s], shaft)), above);
                try b.inkLine(r0, vec.add(a, vec.scale(path.side[s], shaft)), above);
            }
            const next_same = s + 1 < path.segments.len and path.segments[s + 1].ss != .coil and
                path.segments[s + 1].run == segment.run;
            if (!next_same and segment.w1 > 0.05) try b.inkLine(l1, r1, above);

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
            color.* = if (cursor.residueOf(s, atom)) |r| scheme.residueAt(atom, s.chains[chain], chain, r) else scheme.painted.atom(atom) orelse scheme.chain(s.chains[chain], chain);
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

/// Resolves the colours the options give to selections.
pub fn painted(scratch: Allocator, s: *const structure.Structure, options: style.Options) Allocator.Error!style.Painted {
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
    for (options.paints) |paint| {
        const mask = try select.lenientAtoms(scratch, s, paint.selection, options.chain_ids);
        var cursor: ResidueCursor = .{};
        for (s.atoms, mask, own) |atom, chosen, *rgb| {
            if (!chosen) continue;
            rgb.* = paint.rgb;
            groups[atom.group] = paint.rgb;
            const chain = cursor.chainOf(s, atom) orelse continue;
            if (cursor.residueOf(s, atom)) |r| chains[chain][r] = paint.rgb;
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
    return .{ .groups = groups, .chains = chains, .split = split, .atoms = atoms };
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
                .view = view,
                .params = params,
                .width = if (chosen == .backbone) backbone_width else coil_width,
                .scale = if (chosen == .backbone) options.backbone_scale else 1,
                .helix = if (chosen == .cartoon) options.helix else .ribbon,
                .putty = if (chosen == .putty) style.bRange(s) else null,
            };
            try forEachPiece(scratch, s, view, scheme, chosen != .cartoon, skip, drawer);
        },
        .residues => for (s.chains, 0..) |chain, chain_index| {
            if (skip[chain_index]) continue;
            for (chain.residues, 0..) |residue, i| {
                try b.ball(view.apply(residue.trace), if (residue.kind == .nucleic) 3.4 else 2.3, scheme.residue(chain, chain_index, i));
            }
        },
        .surface => {
            const colors = try scratch.alloc(Rgb, s.atoms.len);
            const left_out = try scratch.alloc(bool, s.atoms.len);
            var cursor: ResidueCursor = .{};
            const by_residue = scheme.perResidue();
            for (s.atoms, colors, left_out) |atom, *color, *skipped| {
                const chain_index = cursor.chainOf(s, atom);
                skipped.* = atom.hetero or !passes.covers(chosen, atom, chain_index);
                if (skipped.*) continue;
                const residue_index = if (by_residue) cursor.residueOf(s, atom) else null;
                color.* = if (scheme.by == .element or chain_index == null)
                    scheme.atom(atom, s, chain_index, residue_index)
                else if (residue_index) |r|
                    scheme.residueAt(atom, s.chains[chain_index.?], chain_index.?, r)
                else
                    scheme.chain(s.chains[chain_index.?], chain_index.?);
            }
            // Coarser than for pixels, and coarser the larger the structure:
            // every face is written into the file.
            const thousands = @as(f32, @floatFromInt(s.atoms.len)) / 1000;
            const made = try surface.build(scratch, s.atoms, left_out, @max(1.2, 0.73 * std.math.cbrt(thousands)), surface.max_points, options.surface_smooth);
            const places = try scratch.alloc(Vec3, made.positions.len);
            for (made.positions, places) |p, *place| place.* = view.apply(p);

            // The faces turned to the reader, in two tones. An edge is inked
            // where the surface turns away behind it (the silhouette) and
            // where two chains meet.
            const Side = struct { front: u8 = 0, back: u8 = 0, chain: u32 = 0, mixed: bool = false };
            var edges: std.AutoHashMapUnmanaged(u64, Side) = .empty;
            const sun = vec.normalizeOr(light, light);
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
                var prim: Prim = .{
                    .kind = .face,
                    .z = z,
                    .strip = group,
                    .index = @intCast(index),
                    .base = colors[owner],
                    .shade = if (vec.dot(normal, sun) > 0.3) 1.0 else 0.8,
                };
                for (quad, &prim.points) |corner, *point| point.* = .{ places[corner][0], places[corner][1] };
                try b.add(prim);
            }
            var it = edges.iterator();
            while (it.next()) |entry| {
                const side = entry.value_ptr.*;
                if (side.front == 0) continue;
                if (side.back == 0 and !side.mixed) continue;
                const from = places[@intCast(entry.key_ptr.* >> 32)];
                const to = places[@intCast(entry.key_ptr.* & 0xffffffff)];
                try b.inkLine(from, to, @max(from[2], to[2]) + 0.05);
            }
        },
        .atoms, .sticks, .balls => {
            const spheres = chosen == .atoms;
            const colors = try scratch.alloc(Rgb, s.atoms.len);
            const mine = try scratch.alloc(bool, s.atoms.len);
            var cursor: ResidueCursor = .{};
            const by_residue = scheme.perResidue();
            for (s.atoms, colors, mine) |atom, *color, *covered| {
                const chain_index = cursor.chainOf(s, atom);
                covered.* = passes.covers(chosen, atom, chain_index);
                if (!covered.*) continue;
                const residue_index = if (by_residue) cursor.residueOf(s, atom) else null;
                color.* = scheme.atom(atom, s, chain_index, residue_index);
                if (chosen != .atoms and atom.hetero) continue;
                const radius: f32 = switch (chosen) {
                    .atoms => style.vdwRadius(atom.element) * 0.92 * (if (atom.hetero) options.heteroScale(atom) else 1),
                    .sticks => 0.5 * stick_width,
                    else => ball_radius,
                };
                try b.ball(view.apply(atom.pos), radius, color.*);
            }
            if (!spheres) {
                const width: f32 = if (chosen == .sticks) stick_width else ball_stick_width;
                for (try bonds.polymer(scratch, s)) |bond| {
                    if (!mine[bond.a] or !mine[bond.b]) continue;
                    const from = view.apply(s.atoms[bond.a].pos);
                    const to = view.apply(s.atoms[bond.b].pos);
                    const mid = vec.lerp(from, to, 0.5);
                    try b.stick(from, mid, width, colors[bond.a]);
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

    if (chosen != .atoms and options.ligands != .none) {
        const spheres = options.ligands == .spheres;
        if (!spheres) {
            const all = try bonds.findWith(scratch, s, options.links, !chosen.atomic(), options.pocket, try sticksOf(scratch, s, options), try passes.hiddenAtoms(scratch, s));
            const found = all.bonds;
            const anchors: Anchors = if (chosen.traced())
                try .find(scratch, s, view, scheme, chosen != .cartoon, try passes.skips(scratch, chosen), params, all.shown)
            else
                .{};
            const sides: SideColors = try .find(scratch, s, scheme, all.shown);
            for (all.shown, sides.colors) |index, color| {
                const atom = s.atoms[index];
                if (passes.hides(s, atom)) continue;
                try b.ball(anchors.place(s, view, index), 0.3, color);
            }
            for (found, 0..) |bond, bond_index| {
                const a = s.atoms[bond.a];
                const c = s.atoms[bond.b];
                if (passes.hides(s, a) or passes.hides(s, c)) continue;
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
                    try b.stick(from, mid, width, sides.of(scheme, s, bond.a));
                    try b.stick(mid, to, width, sides.of(scheme, s, bond.b));
                }
            }
        }
        for (s.atoms, 0..) |atom, i| {
            if (!atom.hetero or passes.hides(s, atom)) continue;
            const lone = bonds.isLone(s.atoms, i);
            // As sticks, a joint as wide as a single bond's stick.
            const ball: f32 = if (options.ligands == .sticks) 0.21 else 0.36;
            const radius = options.heteroScale(atom) * if (spheres) style.vdwRadius(atom.element) * 0.92 else if (lone) (if (structure.isWater(atom)) @as(f32, 0.5) else 1.15) else ball;
            try b.ball(view.apply(atom.pos), radius, scheme.ligand(atom));
        }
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
                const width: f32 = if (bond.order == 1) 0.30 else 0.17;
                try b.stick(from, mid, width, style.compoundColor(a.element, options));
                try b.stick(mid, to, width, style.compoundColor(d.element, options));
            }
        }
    }
    for (c.atoms) |atom| {
        const radius = if (spacefill) style.vdwRadius(atom.element) * 0.92 else if (options.style == .sticks) 0.15 else style.ballRadius(atom.element);
        try b.ball(view.apply(atom.pos), radius, style.compoundColor(atom.element, options));
    }
    const prims = try b.prims.toOwnedSlice(gpa);
    var scene: Scene = .{ .prims = prims, .min = .{ 0, 0 }, .max = .{ 0, 0 }, .style = if (spacefill) .atoms else .cartoon };
    finish(&scene);
    return scene;
}

/// Resolves colours against the scene's depth range and measures its extent.
fn finish(scene: *Scene) void {
    if (scene.prims.len == 0) return;
    var z_min = std.math.inf(f32);
    var z_max = -std.math.inf(f32);
    var min: [2]f32 = @splat(std.math.inf(f32));
    var max: [2]f32 = @splat(-std.math.inf(f32));
    for (scene.prims) |prim| {
        z_min = @min(z_min, prim.z);
        z_max = @max(z_max, prim.z);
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

    // Depth cue: far things fade toward the paper. Both the fade and the face
    // shade are quantised, so neighbouring faces share a colour and the
    // painter can merge them.
    const fog_levels = 6;
    const fog_strength: f32 = 0.55;
    const range = z_max - z_min;
    for (scene.prims) |*prim| {
        const nearness: f32 = if (range > 1e-3) (prim.z - z_min) / range else 1;
        const level = @round(nearness * fog_levels) / fog_levels;
        const fog = fog_strength * (1 - level);
        const shade = @round(prim.shade * 10) / 10;
        prim.color = style.mix(style.scaled(prim.base, shade), .{ 255, 255, 255 }, fog);
        prim.ink = style.mix(style.ink, .{ 255, 255, 255 }, fog * 0.85);
    }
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
    const anchors = try Anchors.find(arena, &s, view, scheme, false, &.{}, .{}, &.{2});
    // 1-2-1 with the neighbours at y = -1: (-1 + 2 - 1) / 4.
    const at = anchors.place(&s, view, 2);
    try std.testing.expectApproxEqAbs(@as(f32, 6.6), at[0], 1e-5);
    try std.testing.expectApproxEqAbs(@as(f32, 0), at[1], 1e-5);
    // An atom the cartoon does not pass stays where it is.
    try std.testing.expectEqual(atoms[1].pos, anchors.place(&s, view, 1));
}
