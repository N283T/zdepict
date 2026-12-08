//! Solid geometry for the raster painter.
//!
//! The same structure and the same `ribbon.Path` as the vector scene, drawn
//! as bodies with thickness into a `raster.Target`:
//! - coil and nucleic backbone are round tubes,
//! - a helix is a ribbon with an elliptical cross-section,
//! - a strand is a slab with a rectangular cross-section and an arrowhead,
//! - a nucleic base is a rod from the backbone to the far end of the base,
//! - ligands are balls and sticks, lone ions and `atoms` style are spheres,
//! - `sticks` and `balls` draw the polymer's atoms and bonds the same way.
//!
//! Object ids separate things an outline should be drawn between: one per
//! polymer chain, one per hetero group.

const std = @import("std");
const vec = @import("vec.zig");
const orient = @import("orient.zig");
const structure = @import("structure.zig");
const style = @import("style.zig");
const ribbon = @import("ribbon.zig");
const bonds = @import("bonds.zig");
const scene = @import("scene.zig");
const compound = @import("compound.zig");
const raster = @import("raster.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;
const Rgb = style.Rgb;
const Target = raster.Target;

/// `auto` draws atoms instead of a cartoon above this many residues: a
/// cartoon of a ribosome is a tangle, its atoms are a shape.
pub const atoms_threshold = 3500;

const hetero_id_base: u32 = 1 << 20;
const coil_radius: f32 = 0.32;
const nucleic_radius: f32 = 0.62;
const helix_thickness: f32 = 0.30;
const strand_thickness: f32 = 0.24;
const base_radius: f32 = 0.42;
const backbone_radius: f32 = 0.5;
const stick_radius: f32 = 0.27;
const ball_stick_radius: f32 = 0.15;
const ball_radius: f32 = 0.42;
const tube_sides = 12;

const Ring = struct {
    center: Vec3,
    side: Vec3,
    normal: Vec3,
    /// Half-extent along `side` and along `normal`.
    a: f32,
    b: f32,
};

fn ringPoint(r: Ring, cos: f32, sin: f32) Vec3 {
    return vec.add(r.center, vec.add(vec.scale(r.side, r.a * cos), vec.scale(r.normal, r.b * sin)));
}

fn ringNormal(r: Ring, cos: f32, sin: f32) Vec3 {
    const a = @max(r.a, 1e-3);
    const b = @max(r.b, 1e-3);
    return vec.normalizeOr(vec.add(vec.scale(r.side, cos / a), vec.scale(r.normal, sin / b)), r.normal);
}

/// Joins two rings with an elliptical skin.
fn ellipseSegment(t: *Target, r0: Ring, r1: Ring, rgb: Rgb, id: u32) void {
    const sides = tube_sides;
    var k: usize = 0;
    while (k < sides) : (k += 1) {
        const t0 = std.math.tau * @as(f32, @floatFromInt(k)) / sides;
        const t1 = std.math.tau * @as(f32, @floatFromInt(k + 1)) / sides;
        const c0 = @cos(t0);
        const s0 = @sin(t0);
        const c1 = @cos(t1);
        const s1 = @sin(t1);
        t.quad(
            .{ ringPoint(r0, c0, s0), ringPoint(r0, c1, s1), ringPoint(r1, c1, s1), ringPoint(r1, c0, s0) },
            .{ ringNormal(r0, c0, s0), ringNormal(r0, c1, s1), ringNormal(r1, c1, s1), ringNormal(r1, c0, s0) },
            rgb,
            id,
        );
    }
}

fn ellipseCap(t: *Target, r: Ring, facing: Vec3, rgb: Rgb, id: u32) void {
    const sides = tube_sides;
    var k: usize = 0;
    while (k < sides) : (k += 1) {
        const t0 = std.math.tau * @as(f32, @floatFromInt(k)) / sides;
        const t1 = std.math.tau * @as(f32, @floatFromInt(k + 1)) / sides;
        t.triangle(
            .{ r.center, ringPoint(r, @cos(t0), @sin(t0)), ringPoint(r, @cos(t1), @sin(t1)) },
            .{ facing, facing, facing },
            rgb,
            id,
        );
    }
}

fn corner(r: Ring, x: f32, y: f32) Vec3 {
    return vec.add(r.center, vec.add(vec.scale(r.side, r.a * x), vec.scale(r.normal, r.b * y)));
}

/// Joins two rings with four flat faces.
fn slabSegment(t: *Target, r0: Ring, r1: Ring, rgb: Rgb, id: u32) void {
    const faces = [_]struct { x0: f32, y0: f32, x1: f32, y1: f32 }{
        .{ .x0 = -1, .y0 = 1, .x1 = 1, .y1 = 1 }, // top
        .{ .x0 = 1, .y0 = -1, .x1 = -1, .y1 = -1 }, // bottom
        .{ .x0 = 1, .y0 = 1, .x1 = 1, .y1 = -1 }, // right
        .{ .x0 = -1, .y0 = -1, .x1 = -1, .y1 = 1 }, // left
    };
    for (faces, 0..) |f, index| {
        const n0: Vec3 = switch (index) {
            0 => r0.normal,
            1 => vec.scale(r0.normal, -1),
            2 => r0.side,
            else => vec.scale(r0.side, -1),
        };
        const n1: Vec3 = switch (index) {
            0 => r1.normal,
            1 => vec.scale(r1.normal, -1),
            2 => r1.side,
            else => vec.scale(r1.side, -1),
        };
        t.quad(
            .{ corner(r0, f.x0, f.y0), corner(r0, f.x1, f.y1), corner(r1, f.x1, f.y1), corner(r1, f.x0, f.y0) },
            .{ n0, n0, n1, n1 },
            rgb,
            id,
        );
    }
}

fn slabCap(t: *Target, r: Ring, facing: Vec3, rgb: Rgb, id: u32) void {
    t.quad(
        .{ corner(r, -1, -1), corner(r, 1, -1), corner(r, 1, 1), corner(r, -1, 1) },
        .{ facing, facing, facing, facing },
        rgb,
        id,
    );
}

/// A straight rod with open ends, of `sides` faces around.
fn cylinder(t: *Target, a: Vec3, b: Vec3, radius: f32, sides: usize, rgb: Rgb, id: u32) void {
    const axis = vec.normalizeOr(vec.sub(b, a), .{ 0, 0, 1 });
    const helper: Vec3 = if (@abs(axis[2]) < 0.9) .{ 0, 0, 1 } else .{ 1, 0, 0 };
    const side = vec.normalizeOr(vec.cross(axis, helper), .{ 1, 0, 0 });
    const normal = vec.cross(axis, side);
    const r0: Ring = .{ .center = a, .side = side, .normal = normal, .a = radius, .b = radius };
    var r1 = r0;
    r1.center = b;
    var k: usize = 0;
    while (k < sides) : (k += 1) {
        const t0 = std.math.tau * @as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(sides));
        const t1 = std.math.tau * @as(f32, @floatFromInt(k + 1)) / @as(f32, @floatFromInt(sides));
        const c0 = @cos(t0);
        const s0 = @sin(t0);
        const c1 = @cos(t1);
        const s1 = @sin(t1);
        t.quad(
            .{ ringPoint(r0, c0, s0), ringPoint(r0, c1, s1), ringPoint(r1, c1, s1), ringPoint(r1, c0, s0) },
            .{ ringNormal(r0, c0, s0), ringNormal(r0, c1, s1), ringNormal(r1, c1, s1), ringNormal(r1, c0, s0) },
            rgb,
            id,
        );
    }
}

/// A straight rod with round ends.
fn rod(t: *Target, a: Vec3, b: Vec3, radius: f32, rgb: Rgb, id: u32) void {
    const axis = vec.normalizeOr(vec.sub(b, a), .{ 0, 0, 1 });
    const helper: Vec3 = if (@abs(axis[2]) < 0.9) .{ 0, 0, 1 } else .{ 1, 0, 0 };
    const side = vec.normalizeOr(vec.cross(axis, helper), .{ 1, 0, 0 });
    const normal = vec.cross(axis, side);
    const r0: Ring = .{ .center = a, .side = side, .normal = normal, .a = radius, .b = radius };
    var r1 = r0;
    r1.center = b;
    ellipseSegment(t, r0, r1, rgb, id);
    t.sphere(a, radius, rgb, id);
    t.sphere(b, radius, rgb, id);
}

const PieceDrawer = struct {
    target: *Target,
    scratch: Allocator,
    view: orient.View,
    params: ribbon.Params,
    next_id: *u32,
    /// Radius of a protein's tube.
    radius: f32 = coil_radius,

    pub fn piece(self: PieceDrawer, p: scene.Piece, residues: []const structure.Residue) Allocator.Error!void {
        const t = self.target;
        // One id per piece: pieces of one chain are separate bodies.
        self.next_id.* += 1;
        const id = self.next_id.*;

        if (p.trace.len == 1) {
            t.sphere(p.trace[0], if (p.kind == .nucleic) 1.2 else 0.9, p.color[0], id);
            return;
        }
        const path = try ribbon.trace(self.scratch, p.trace, p.guide, p.ss, self.params);
        const tube: f32 = if (p.kind == .nucleic) nucleic_radius else self.radius;

        if (p.kind == .nucleic) {
            for (residues, 0..) |residue, i| {
                const tip = residue.base_tip orelse continue;
                const from = path.pos[@min(i * @as(usize, self.params.subdivisions), path.pos.len - 1)];
                rod(t, from, self.view.apply(tip), base_radius, p.color[i], id);
            }
        }

        for (path.segments, 0..) |segment, s| {
            const rgb = p.color[segment.residue];
            const previous: ?ribbon.Segment = if (s > 0) path.segments[s - 1] else null;
            const next: ?ribbon.Segment = if (s + 1 < path.segments.len) path.segments[s + 1] else null;
            const tangent = vec.normalizeOr(vec.sub(path.pos[s + 1], path.pos[s]), .{ 1, 0, 0 });
            var r0: Ring = .{ .center = path.pos[s], .side = path.side[s], .normal = path.normal[s], .a = tube, .b = tube };
            var r1: Ring = .{ .center = path.pos[s + 1], .side = path.side[s + 1], .normal = path.normal[s + 1], .a = tube, .b = tube };

            switch (segment.ss) {
                .coil => {
                    ellipseSegment(t, r0, r1, rgb, id);
                    // A sphere at every joint closes the tube at its ends and
                    // rounds the bends between segments.
                    t.sphere(r0.center, tube, rgb, id);
                    if (next == null or next.?.ss != .coil) t.sphere(r1.center, tube, rgb, id);
                },
                .helix => {
                    r0.a = segment.w0;
                    r1.a = segment.w1;
                    r0.b = helix_thickness;
                    r1.b = helix_thickness;
                    ellipseSegment(t, r0, r1, rgb, id);
                    if (previous == null or previous.?.ss != .helix or previous.?.run != segment.run) {
                        ellipseCap(t, r0, vec.scale(tangent, -1), rgb, id);
                    }
                    if (next == null or next.?.ss != .helix or next.?.run != segment.run) {
                        ellipseCap(t, r1, tangent, rgb, id);
                    }
                },
                .strand => {
                    r0.a = segment.w0;
                    r1.a = @max(segment.w1, 0.02);
                    r0.b = strand_thickness;
                    r1.b = strand_thickness;
                    slabSegment(t, r0, r1, rgb, id);
                    const starts = previous == null or previous.?.ss != .strand or previous.?.run != segment.run;
                    const arrow_base = !starts and segment.in_arrow and !previous.?.in_arrow;
                    if (starts or arrow_base) slabCap(t, r0, vec.scale(tangent, -1), rgb, id);
                    const ends = next == null or next.?.ss != .strand or next.?.run != segment.run;
                    if (ends and segment.w1 > 0.05) slabCap(t, r1, tangent, rgb, id);
                },
            }
        }
    }
};

/// What was drawn, for the caller's report.
pub const Result = struct { style: style.Style };

pub fn resolveStyle(s: *const structure.Structure, requested: style.Style) style.Style {
    if (requested != .auto) return requested;
    return if (s.residueCount() > atoms_threshold or s.chains.len == 0) .atoms else .cartoon;
}

/// View-space extent of what `draw` will draw for `chosen`.
pub fn extent(s: *const structure.Structure, view: orient.View, chosen: style.Style, ligands: style.Ligands) Box {
    var min: [2]f32 = @splat(std.math.inf(f32));
    var max: [2]f32 = @splat(-std.math.inf(f32));
    const grow = struct {
        fn f(lo: *[2]f32, hi: *[2]f32, p: Vec3, pad: f32) void {
            for (0..2) |k| {
                lo[k] = @min(lo[k], p[k] - pad);
                hi[k] = @max(hi[k], p[k] + pad);
            }
        }
    }.f;
    if (chosen.atomic()) {
        for (s.atoms) |atom| grow(&min, &max, view.apply(atom.pos), 1.9);
    } else {
        const pad: f32 = if (chosen == .residues) 3.6 else 2.0;
        for (s.chains) |chain| {
            for (chain.residues) |residue| {
                grow(&min, &max, view.apply(residue.trace), pad);
                if (residue.base_tip) |tip| grow(&min, &max, view.apply(tip), 0.6);
            }
        }
        if (ligands != .none) {
            for (s.atoms) |atom| {
                if (atom.hetero) grow(&min, &max, view.apply(atom.pos), 1.9);
            }
        }
    }
    if (min[0] > max[0]) return .{ .min = .{ -1, -1 }, .max = .{ 1, 1 } };
    return .{ .min = min, .max = max };
}

/// Draws the structure into `target`, whose camera is already placed.
pub fn draw(
    gpa: Allocator,
    target: *Target,
    s: *const structure.Structure,
    view: orient.View,
    options: style.Options,
) Allocator.Error!Result {
    var scratch_arena = std.heap.ArenaAllocator.init(gpa);
    defer scratch_arena.deinit();
    const scratch = scratch_arena.allocator();

    const chosen = resolveStyle(s, options.style);
    var scheme = style.Scheme.init(options, s, chosen);
    scheme.setMark(s, options.mark);
    const params: ribbon.Params = .{ .loop_smoothing = options.loop_smoothing };

    switch (chosen) {
        .auto => unreachable,
        .cartoon, .backbone => {
            var next_id: u32 = 0;
            const drawer: PieceDrawer = .{
                .target = target,
                .scratch = scratch,
                .view = view,
                .params = params,
                .next_id = &next_id,
                .radius = if (chosen == .backbone) backbone_radius else coil_radius,
            };
            try scene.forEachPiece(scratch, s, view, scheme, chosen == .backbone, drawer);
        },
        .residues => for (s.chains, 0..) |chain, chain_index| {
            for (chain.residues, 0..) |residue, i| {
                target.sphere(
                    view.apply(residue.trace),
                    if (residue.kind == .nucleic) 3.6 else 2.6,
                    scheme.residue(chain, chain_index, i),
                    @intCast(chain_index + 1),
                );
            }
        },
        .atoms, .sticks, .balls => {
            const colors = try scratch.alloc(Rgb, s.atoms.len);
            var cursor: scene.ResidueCursor = .{};
            const by_residue = scheme.by.perResidue();
            for (s.atoms, colors) |atom, *color| {
                const chain_index = cursor.chainOf(s, atom);
                const residue_index = if (by_residue) cursor.residueOf(s, atom) else null;
                color.* = scheme.atom(atom, s, chain_index, residue_index);
                // Sticks and balls leave the hetero atoms to the ligands.
                if (chosen != .atoms and atom.hetero) continue;
                const polymer = !atom.hetero and chain_index != null;
                target.sphere(
                    view.apply(atom.pos),
                    switch (chosen) {
                        .atoms => style.vdwRadius(atom.element),
                        .sticks => stick_radius,
                        else => ball_radius,
                    },
                    color.*,
                    if (polymer) atom.chain + 1 else hetero_id_base + atom.group,
                );
            }
            if (chosen != .atoms) {
                const radius: f32 = if (chosen == .sticks) stick_radius else ball_stick_radius;
                // The atoms' spheres close the sticks, so these are open;
                // a large structure gets fewer faces around each.
                const sides: usize = if (s.atoms.len > 20000) 6 else 8;
                for (try bonds.polymer(scratch, s)) |bond| {
                    const from = view.apply(s.atoms[bond.a].pos);
                    const to = view.apply(s.atoms[bond.b].pos);
                    const id = s.atoms[bond.a].chain + 1;
                    if (std.mem.eql(u8, &colors[bond.a], &colors[bond.b])) {
                        cylinder(target, from, to, radius, sides, colors[bond.a], id);
                    } else {
                        const mid = vec.lerp(from, to, 0.5);
                        cylinder(target, from, mid, radius, sides, colors[bond.a], id);
                        cylinder(target, mid, to, radius, sides, colors[bond.b], id);
                    }
                }
            }
        },
    }

    if (chosen != .atoms and options.ligands != .none) {
        const spheres = options.ligands == .spheres;
        if (!spheres) {
            const all = try bonds.findWith(scratch, s, options.links, !chosen.atomic());
            const found = all.bonds;
            const anchors: scene.Anchors = if (chosen.traced())
                try .find(scratch, s, view, scheme, chosen == .backbone, params, all.shown)
            else
                .{};
            for (found, 0..) |bond, bond_index| {
                const a = s.atoms[bond.a];
                const c = s.atoms[bond.b];
                const pa = anchors.place(s, view, bond.a);
                const pc = anchors.place(s, view, bond.b);
                const neighbour: ?Vec3 = if (bond.order > 1)
                    (if (bonds.neighbourOf(found, bond_index)) |n| view.apply(s.atoms[n].pos) else null)
                else
                    null;
                const radius: f32 = if (bond.kind == .metal) 0.1 else if (bond.order == 1) 0.22 else 0.12;
                for (bonds.offsets(pa, pc, bond.order, neighbour, 0.46).slice()) |offset| {
                    const from = vec.add(pa, offset);
                    const to = vec.add(pc, offset);
                    const mid = vec.lerp(from, to, 0.5);
                    rod(target, from, mid, radius, scheme.ligand(a), hetero_id_base + a.group);
                    rod(target, mid, to, radius, scheme.ligand(c), hetero_id_base + c.group);
                }
            }
            // Polymer atoms a link reaches. The trace atom lies in the
            // ribbon and only needs its stick closed off.
            for (all.shown) |index| {
                const atom = s.atoms[index];
                const on_trace = for ([_][]const u8{ "CA", "P", "C4'" }) |name| {
                    if (atom.name_key == structure.nameKey(name)) break true;
                } else false;
                target.sphere(
                    anchors.place(s, view, index),
                    if (on_trace) 0.24 else 0.45,
                    scheme.ligand(atom),
                    hetero_id_base + atom.group,
                );
            }
        }
        for (s.atoms, 0..) |atom, i| {
            if (!atom.hetero) continue;
            const lone = bonds.isLone(s.atoms, i);
            const radius: f32 = if (spheres) style.vdwRadius(atom.element) else if (lone) 1.25 else 0.45;
            target.sphere(view.apply(atom.pos), radius, scheme.ligand(atom), hetero_id_base + atom.group);
        }
    }
    return .{ .style = chosen };
}

pub const Box = struct { min: [2]f32, max: [2]f32 };

/// View-space extent of what `drawCompound` will draw.
pub fn compoundExtent(c: *const compound.Compound, view: orient.View, chosen: style.Style) Box {
    var min: [2]f32 = @splat(std.math.inf(f32));
    var max: [2]f32 = @splat(-std.math.inf(f32));
    for (c.atoms) |atom| {
        const p = view.apply(atom.pos);
        const pad = if (chosen == .atoms) style.vdwRadius(atom.element) else style.ballRadius(atom.element) + 0.1;
        for (0..2) |k| {
            min[k] = @min(min[k], p[k] - pad);
            max[k] = @max(max[k], p[k] + pad);
        }
    }
    // A lone ion would otherwise fill the whole picture.
    for (0..2) |k| {
        const short = 6 - (max[k] - min[k]);
        if (short > 0) {
            min[k] -= 0.5 * short;
            max[k] += 0.5 * short;
        }
    }
    return .{ .min = min, .max = max };
}

/// Draws a chemical component as balls and sticks, or as van der Waals
/// spheres for the `atoms` style. Every atom is an object of its own, and so
/// are the first, second and third sticks of all bonds, so ink separates each
/// ball from its bonds and the sticks of a double bond from each other.
pub fn drawCompound(target: *Target, c: *const compound.Compound, view: orient.View, options: style.Options) void {
    const spacefill = options.style == .atoms;
    if (!spacefill) {
        for (c.bonds, 0..) |bond, bond_index| {
            const a = c.atoms[bond.a];
            const d = c.atoms[bond.b];
            const pa = view.apply(a.pos);
            const pd = view.apply(d.pos);
            const radius: f32 = if (bond.order == 1) 0.15 else 0.08;
            const offsets = compound.bondOffsets(c, bond_index, view);
            for (offsets.slice(), 1..) |offset, id| {
                const from = vec.add(pa, offset);
                const to = vec.add(pd, offset);
                const mid = vec.lerp(from, to, 0.5);
                rod(target, from, mid, radius, style.compoundColor(a.element, options), @intCast(id));
                rod(target, mid, to, radius, style.compoundColor(d.element, options), @intCast(id));
            }
        }
    }
    for (c.atoms, 0..) |atom, i| {
        const radius = if (spacefill) style.vdwRadius(atom.element) else style.ballRadius(atom.element);
        target.sphere(view.apply(atom.pos), radius, style.compoundColor(atom.element, options), @intCast(i + 4));
    }
}
