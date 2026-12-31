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
const motif = @import("motif.zig");
const raster = @import("raster.zig");
const surface = @import("surface.zig");
const select = @import("select.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;
const Rgb = style.Rgb;
const Target = raster.Target;

/// `auto` draws atoms instead of a cartoon above this many residues: a
/// cartoon of a ribosome is a tangle, its atoms are a shape.
pub const atoms_threshold = 3500;

/// Up to this many residues, ribbons are cut into more stations.
const fine_ribbon_residues = 2000;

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
/// Radius of a single bond's stick among the ligands.
const ligand_stick_radius: f32 = 0.22;
/// The sticks of a double or triple bond, and how far apart the two of a
/// double one lie.
const thin_stick_radius: f32 = 0.12;
const bond_gap: f32 = 0.46;
pub const tube_sides = 12;

/// How finely a tube is made, for its size in the picture: as few faces as
/// do not show.
const Detail = struct {
    /// Faces around it, a multiple of `tube_sides`.
    sides: usize = tube_sides,
    /// Multiplies the rings along it.
    along: u32 = 1,

    /// Of a tube of `radius` Angstroms, at `scale` samples to the Angstrom.
    /// A mesh is recorded at a scale of 1, and so is always coarse.
    fn of(radius: f32, scale: f32) Detail {
        const samples = radius * scale;
        // Between two corners a polygon falls short of its circle by
        // 3.4% of the radius with 12, 0.9% with 24 and 0.2% with 48.
        const finer: usize = if (samples > 120) 4 else if (samples > 30) 2 else 1;
        // The outside of a bend is as much longer than the curve as the
        // tube is thick.
        const step = scale * @max(1, radius / backbone_radius);
        return .{ .sides = tube_sides * finer, .along = if (step > 270) 4 else if (step > 90) 2 else 1 };
    }
};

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
fn ellipseSegment(t: *Target, r0: Ring, r1: Ring, sides: usize, rgb: Rgb, id: u32) void {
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

fn ellipseCap(t: *Target, r: Ring, facing: Vec3, sides: usize, rgb: Rgb, id: u32) void {
    var k: usize = 0;
    while (k < sides) : (k += 1) {
        const t0 = std.math.tau * @as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(sides));
        const t1 = std.math.tau * @as(f32, @floatFromInt(k + 1)) / @as(f32, @floatFromInt(sides));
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

/// A flat plate: the polygon `points` made `thickness` thick.
fn prism(t: *Target, points: []const Vec3, thickness: f32, rgb: Rgb, id: u32) void {
    const n = points.len;
    var center: Vec3 = .{ 0, 0, 0 };
    for (points) |p| center = vec.add(center, vec.scale(p, 1 / @as(f32, @floatFromInt(n))));
    var sum: Vec3 = .{ 0, 0, 0 };
    for (0..n) |i| sum = vec.add(sum, vec.cross(vec.sub(points[i], center), vec.sub(points[(i + 1) % n], center)));
    const normal = vec.normalizeOr(sum, .{ 0, 0, 1 });
    const up = vec.scale(normal, 0.5 * thickness);
    const down = vec.scale(normal, -0.5 * thickness);
    for (0..n) |i| {
        const a = points[i];
        const b = points[(i + 1) % n];
        t.triangle(.{ vec.add(center, up), vec.add(a, up), vec.add(b, up) }, .{ normal, normal, normal }, rgb, id);
        const under = vec.scale(normal, -1);
        t.triangle(.{ vec.add(center, down), vec.add(b, down), vec.add(a, down) }, .{ under, under, under }, rgb, id);
        const out = vec.normalizeOr(vec.cross(vec.sub(b, a), normal), normal);
        t.quad(.{ vec.add(a, down), vec.add(b, down), vec.add(b, up), vec.add(a, up) }, .{ out, out, out, out }, rgb, id);
    }
}

/// Faces around a stick. Where it enters a ball its end is a polygon of
/// this many corners, which shows as a scalloped seam when they are few.
const stick_sides = 20;

/// Half a bond: a stick from the atom at `atom` to the middle of the bond
/// at `mid`, round at the atom and open at the middle, where the other
/// half continues it.
fn halfBond(t: *Target, atom: Vec3, mid: Vec3, radius: f32, rgb: Rgb, id: u32) void {
    cylinder(t, atom, mid, radius, stick_sides, rgb, id);
    t.sphere(atom, radius, rgb, id);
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
    ellipseSegment(t, r0, r1, tube_sides, rgb, id);
    t.sphere(a, radius, rgb, id);
    t.sphere(b, radius, rgb, id);
}

const PieceDrawer = struct {
    target: *Target,
    scratch: Allocator,
    /// The chains the pieces are of, for the target's tags.
    chains: []const structure.Chain,
    view: orient.View,
    params: ribbon.Params,
    next_id: *u32,
    /// Radius of a protein's tube.
    radius: f32 = coil_radius,
    /// Multiplies the radius of the tubes of protein and nucleic acid.
    scale: f32 = 1,
    /// Multiplies the radius of the tubes of nucleic acid and the thickness
    /// of its bases, on top of `scale`.
    nucleic_scale: f32 = 1,
    nucleic: style.Nucleic = .rods,
    bases: ?*const scene.Bases = null,
    helix: style.Helix = .ribbon,
    /// The B-factors the `putty` style draws thinnest and thickest.
    putty: ?[2]f32 = null,

    /// Draws the base of nucleotide `i` of the piece, which the backbone
    /// passes at `from`.
    fn base(self: PieceDrawer, p: scene.Piece, residue: structure.Residue, i: usize, from: Vec3, id: u32) void {
        const t = self.target;
        const rgb = p.color[i];
        const thick = self.nucleic_scale;
        const found: ?scene.Base = if (self.nucleic != .rods and self.bases != null) self.bases.?.get(p.chain, p.first + i) else null;
        var six: [6]Vec3 = undefined;
        const atoms = found orelse scene.Base{};
        if (found != null and scene.Base.whole(&atoms.six, &six)) {
            var five: [5]Vec3 = undefined;
            const purine = atoms.purine() and scene.Base.whole(&atoms.five, &five);
            // The atom of the base that the sugar holds.
            const joint = if (purine) five[4] else six[0];
            const sugar_end = atoms.sugar[0] orelse residue.sugar;
            switch (self.nucleic) {
                .rods => unreachable,
                .rings => {
                    var sugar: [5]Vec3 = undefined;
                    if (scene.Base.whole(&atoms.sugar, &sugar)) {
                        rod(t, from, sugar[3], 0.2 * thick, rgb, id);
                        prism(t, &sugar, 0.36 * thick, rgb, id);
                        rod(t, sugar[0], joint, 0.2 * thick, rgb, id);
                    } else rod(t, from, joint, 0.2 * thick, rgb, id);
                    prism(t, &six, 0.36 * thick, rgb, id);
                    if (purine) prism(t, &five, 0.36 * thick, rgb, id);
                    return;
                },
                .slabs => {
                    // A box in the plane of the base, as long and as wide
                    // as its rings.
                    var center: Vec3 = .{ 0, 0, 0 };
                    for (six) |point| center = vec.add(center, vec.scale(point, 1.0 / 6.0));
                    var sum: Vec3 = .{ 0, 0, 0 };
                    for (0..6) |k| sum = vec.add(sum, vec.cross(vec.sub(six[k], center), vec.sub(six[(k + 1) % 6], center)));
                    const normal = vec.normalizeOr(sum, .{ 0, 0, 1 });
                    const tip = residue.base_tip orelse center;
                    var along = vec.sub(tip, joint);
                    along = vec.normalizeOr(vec.sub(along, vec.scale(normal, vec.dot(along, normal))), .{ 1, 0, 0 });
                    const across = vec.cross(normal, along);
                    var lo: [2]f32 = @splat(std.math.inf(f32));
                    var hi: [2]f32 = @splat(-std.math.inf(f32));
                    const rings: []const Vec3 = if (purine) &(six ++ five) else &six;
                    for (rings) |point| {
                        const d = vec.sub(point, center);
                        const q = [2]f32{ vec.dot(d, along), vec.dot(d, across) };
                        for (0..2) |k| {
                            lo[k] = @min(lo[k], q[k] - 0.25);
                            hi[k] = @max(hi[k], q[k] + 0.25);
                        }
                    }
                    const corners = [4]Vec3{
                        vec.add(center, vec.add(vec.scale(along, lo[0]), vec.scale(across, lo[1]))),
                        vec.add(center, vec.add(vec.scale(along, hi[0]), vec.scale(across, lo[1]))),
                        vec.add(center, vec.add(vec.scale(along, hi[0]), vec.scale(across, hi[1]))),
                        vec.add(center, vec.add(vec.scale(along, lo[0]), vec.scale(across, hi[1]))),
                    };
                    if (sugar_end) |c1| {
                        rod(t, from, c1, 0.3 * thick, rgb, id);
                        rod(t, c1, joint, 0.3 * thick, rgb, id);
                    } else rod(t, from, joint, 0.3 * thick, rgb, id);
                    prism(t, &corners, 0.5 * thick, rgb, id);
                    return;
                },
            }
        }
        const tip = residue.base_tip orelse return;
        rod(t, from, self.view.apply(tip), base_radius * thick, rgb, id);
    }

    pub fn piece(self: PieceDrawer, p: scene.Piece, residues: []const structure.Residue) Allocator.Error!void {
        const t = self.target;
        // One id per piece: pieces of one chain are separate bodies.
        self.next_id.* += 1;
        const id = self.next_id.*;
        t.setChain(self.chains[p.chain].ordinal, false);

        if (p.trace.len == 1) {
            t.sphere(p.trace[0], self.scale * if (p.kind == .nucleic) 1.2 * self.nucleic_scale else 0.9, p.color[0], id);
            return;
        }
        const cylinders = self.helix == .cylinder and !p.bent;
        const runs: []const scene.HelixRun = if (cylinders) try scene.straighten(self.scratch, p) else &.{};
        const tube: f32 = self.scale * if (p.kind == .nucleic) nucleic_radius * self.nucleic_scale else self.radius;
        var thickest = tube;
        if (self.putty) |range| if (p.kind != .nucleic) {
            for (residues) |residue| thickest = @max(thickest, scene.puttyRadius(style.bLevel(range, residue.b_factor)));
        };
        const detail: Detail = .of(thickest, t.scale);
        var params = self.params;
        params.subdivisions *= detail.along;
        const path = try ribbon.trace(self.scratch, p.trace, p.guide, p.ss, params.of(p.closed));
        const sub: usize = params.subdivisions;

        if (p.kind == .nucleic) {
            for (residues, 0..) |residue, i| {
                if (!p.owns(i)) continue;
                self.base(p, residue, i, path.pos[@min(i * sub, path.pos.len - 1)], id);
            }
        }
        {
            for (runs) |run| {
                const i = run.first;
                const j = run.last;
                const axis = run.axis;
                const along = vec.normalizeOr(vec.sub(axis[1], axis[0]), .{ 1, 0, 0 });
                const helper: Vec3 = if (@abs(along[2]) < 0.9) .{ 0, 0, 1 } else .{ 1, 0, 0 };
                const side = vec.normalizeOr(vec.cross(along, helper), .{ 1, 0, 0 });
                const radius = scene.helix_cylinder_radius;
                var end: Ring = .{ .center = axis[0], .side = side, .normal = vec.cross(along, side), .a = radius, .b = radius };
                ellipseCap(t, end, vec.scale(along, -1), tube_sides, p.color[i], id);
                const n: f32 = @floatFromInt(j - i + 1);
                // A piece per residue, in the residue's colour.
                for (i..j + 1) |r| {
                    const t0 = @as(f32, @floatFromInt(r - i)) / n;
                    const t1 = @as(f32, @floatFromInt(r - i + 1)) / n;
                    cylinder(t, vec.lerp(axis[0], axis[1], t0), vec.lerp(axis[0], axis[1], t1), radius, 20, p.color[r], id);
                }
                end.center = axis[1];
                ellipseCap(t, end, along, tube_sides, p.color[j], id);
            }
        }

        for (path.segments, 0..) |segment, s| {
            const rgb = p.color[segment.residue];
            const previous: ?ribbon.Segment = if (s > 0) path.segments[s - 1] else if (p.closed) path.segments[path.segments.len - 1] else null;
            const next: ?ribbon.Segment = if (s + 1 < path.segments.len) path.segments[s + 1] else if (p.closed) path.segments[0] else null;
            const tangent = vec.normalizeOr(vec.sub(path.pos[s + 1], path.pos[s]), .{ 1, 0, 0 });
            var tube0 = tube;
            var tube1 = tube;
            if (self.putty) |range| {
                if (p.kind != .nucleic) {
                    // The radius runs smoothly from each residue's to the
                    // next's.
                    const at = [2]usize{ s, s + 1 };
                    var radii: [2]f32 = undefined;
                    for (at, &radii) |station, *radius| {
                        const i = @min(station / sub, residues.len - 1);
                        const j = @min(i + 1, residues.len - 1);
                        const part = @as(f32, @floatFromInt(station % sub)) / @as(f32, @floatFromInt(sub));
                        const here = scene.puttyRadius(style.bLevel(range, residues[i].b_factor));
                        const there = scene.puttyRadius(style.bLevel(range, residues[j].b_factor));
                        radius.* = here + (there - here) * part;
                    }
                    tube0 = radii[0];
                    tube1 = radii[1];
                }
            }
            var r0: Ring = .{ .center = path.pos[s], .side = path.side[s], .normal = path.normal[s], .a = tube0, .b = tube0 };
            var r1: Ring = .{ .center = path.pos[s + 1], .side = path.side[s + 1], .normal = path.normal[s + 1], .a = tube1, .b = tube1 };

            // Inside a cylinder the curve is its axis, drawn as the tube
            // that the loops either side continue.
            const as_tube = cylinders and segment.ss == .helix;
            switch (if (as_tube) .coil else segment.ss) {
                .coil => {
                    ellipseSegment(t, r0, r1, detail.sides, rgb, id);
                    // Segments share the ring between them, so the tube is
                    // one skin; a sphere closes it only where it begins and
                    // ends. One at every joint would show through the skin
                    // on the outside of each bend.
                    const goes_on = previous != null and (previous.?.ss == .coil or (cylinders and previous.?.ss == .helix));
                    if (!goes_on and !(s == 0 and p.open_start)) t.sphere(r0.center, tube0, rgb, id);
                    if (next == null or (next.?.ss != .coil and !(cylinders and next.?.ss == .helix))) t.sphere(r1.center, tube1, rgb, id);
                },
                .helix => {
                    r0.a = segment.w0;
                    r1.a = segment.w1;
                    r0.b = helix_thickness;
                    r1.b = helix_thickness;
                    ellipseSegment(t, r0, r1, detail.sides, rgb, id);
                    if (previous == null or previous.?.ss != .helix or previous.?.run != segment.run) {
                        ellipseCap(t, r0, vec.scale(tangent, -1), detail.sides, rgb, id);
                    }
                    if (next == null or next.?.ss != .helix or next.?.run != segment.run) {
                        ellipseCap(t, r1, tangent, detail.sides, rgb, id);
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

/// The style `requested` means for `s`: `auto` is `atoms` for a large
/// structure, and for a polymer without a trace to draw a cartoon along.
/// Ligands alone are balls and sticks, as they are beside a cartoon.
pub fn resolveStyle(s: *const structure.Structure, requested: style.Style) style.Style {
    if (requested != .auto) return requested;
    if (s.chains.len > 0) return if (s.residueCount() > atoms_threshold) .atoms else .cartoon;
    if (s.atoms.len == 0 or s.hetero_count < s.atoms.len) return .atoms;
    const groups = s.atoms[s.atoms.len - 1].group - s.atoms[0].group + 1;
    return if (groups > atoms_threshold) .atoms else .cartoon;
}

test "a tube is rounder the larger it is drawn, and no finer than shows" {
    const plain: Detail = .{};
    // A cartoon's loops and a backbone in a picture of the usual size, at
    // three samples to the pixel, and a mesh.
    try std.testing.expectEqual(plain, Detail.of(coil_radius, 3 * 15));
    try std.testing.expectEqual(plain, Detail.of(backbone_radius, 3 * 15));
    try std.testing.expectEqual(plain, Detail.of(5 * backbone_radius, 1));
    // The corners stay within a third of a pixel of the circle.
    for ([_]f32{ 0.32, 0.5, 1.5, 2.5 }) |radius| for ([_]f32{ 15, 28, 60, 100 }) |scale| {
        const samples = 3 * scale;
        const detail: Detail = .of(radius, samples);
        const short = radius * samples * (1 - @cos(std.math.pi / @as(f32, @floatFromInt(detail.sides))));
        if (radius * scale < 200) try std.testing.expect(short < 1.1);
    };
}

test "ligands alone are balls and sticks in the style auto, a polymer without a trace is spheres" {
    const gpa = std.testing.allocator;
    const head =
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
    var ligand = try structure.read(gpa, head ++ "N N1 LIG A . 0 0 0\nO O1 LIG A . 1.4 0 0\n", .{});
    defer ligand.deinit();
    try std.testing.expectEqual(style.Style.cartoon, resolveStyle(&ligand, .auto));
    try std.testing.expectEqual(style.Style.surface, resolveStyle(&ligand, .surface));
    var traceless = try structure.read(gpa, head ++ "N N1 DG A 1 0 0 0\nO O1 LIG B . 1.4 0 0\n", .{});
    defer traceless.deinit();
    try std.testing.expectEqual(style.Style.atoms, resolveStyle(&traceless, .auto));
}

/// View-space extent of what `draw` will draw for `chosen`, with some room
/// around it. With `snug` what is drawn as balls, sticks or spheres ends it
/// as it is drawn; a ribbon, a tube and a surface keep their room.
pub fn extent(s: *const structure.Structure, view: orient.View, chosen: style.Style, options: style.Options, snug: bool) Box {
    // Residues in styles of their own are found as a picture finds them;
    // without the memory for that, every residue counts by its atoms.
    var arena_state = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena_state.deinit();
    const own: ?scene.Passes = if (options.byResidue())
        scene.Passes.init(arena_state.allocator(), s, options, chosen) catch null
    else
        null;
    const ligands = options.ligands;
    const some_hidden = options.chain_styles.len > 0;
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
    // Each chain in its own style: by its atoms, or along its trace.
    var any_atomic = chosen.atomic() or (options.byResidue() and own == null);
    // A chain without a trace is not among the chains.
    for (options.chain_styles) |one| {
        if (one.style != null and one.style.?.atomic()) any_atomic = true;
    }
    // A residue without a trace is in no chain's list and is drawn by its
    // atoms all the same.
    if (own) |passes| for (std.enums.values(style.Style)) |one| {
        if (one != .auto and one.atomic() and passes.present.contains(one)) any_atomic = true;
    };
    for (s.chains, 0..) |chain, chain_index| {
        const whole = options.chainStyle(chain.id(options.chain_ids), s.copyOf(chain.ordinal), chosen);
        if (own == null and whole == null) continue;
        for (chain.residues, 0..) |residue, i| {
            const style_of = if (own) |passes| passes.residueStyle(chain_index, i) orelse continue else whole.?;
            if (style_of.atomic()) {
                any_atomic = true;
                if (own == null) break;
                continue;
            }
            const pad: f32 = if (style_of == .residues) 3.6 else 2.0;
            grow(&min, &max, view.apply(residue.trace), pad);
            if (residue.base_tip) |tip| grow(&min, &max, view.apply(tip), 0.6);
        }
    }
    if (any_atomic or ligands != .none) {
        // How far the surface reaches past its atoms: a smoother surface,
        // and the coarser grid of a large structure, swell it past them.
        const surface_pad = surfacePad(s, chosen, options, own);
        var cursor: scene.ResidueCursor = .{};
        for (s.atoms, 0..) |atom, index| {
            var style_of: style.Style = chosen;
            if (atom.hetero) {
                if (options.unframed_waters and structure.isWater(atom)) continue;
                if (!chosen.atomic() and ligands == .none) continue;
                if (some_hidden and scene.heteroHiddenBy(s, options, chosen, atom.chain)) continue;
                if (own) |passes| if (passes.hides(s, index)) continue;
            } else if (own) |passes| {
                style_of = passes.atom_styles[index] orelse continue;
            } else if (options.byResidue()) {
                style_of = .atoms;
            } else style_of = chainStyleOf(s, options, chosen, &cursor, atom) orelse continue;
            if (!atom.hetero and !style_of.atomic()) continue;
            if (snug and (atom.hetero or style_of != .surface)) {
                const spheres = chosen == .atoms or (own != null and own.?.present.contains(.atoms));
                grow(&min, &max, view.apply(atom.pos), if (atom.hetero) heteroReach(s, index, options, spheres) else switch (style_of) {
                    .atoms => style.vdwRadius(atom.element),
                    .sticks => stick_radius * options.stick_scale,
                    else => ball_radius * options.stick_scale,
                });
                continue;
            }
            const pad: f32 = if (style_of == .surface) surface_pad else 1.9;
            // Large ligands reach farther: a lone ion as far as twice its
            // radius, and a sphere of `atoms` nearly as far.
            grow(&min, &max, view.apply(atom.pos), if (atom.hetero) @max(pad, 2.1 * options.heteroScale(atom)) else pad);
        }
    }
    // The side chains asked for, or within reach of a ligand, can stand out
    // farther than the ribbon they end on.
    if (!chosen.atomic() and (options.sticks.len > 0 or options.pocket > 0)) beside: {
        const scratch = arena_state.allocator();
        const passes = own orelse scene.Passes.init(scratch, s, options, chosen) catch break :beside;
        const all = scene.besides(scratch, s, options, chosen, passes) catch break :beside;
        for ((all orelse break :beside).shown) |index| {
            if (!passes.hides(s, index)) grow(&min, &max, view.apply(s.atoms[index].pos), 1.9);
        }
    }
    if (min[0] > max[0]) return .{ .min = .{ -1, -1 }, .max = .{ 1, 1 } };
    return .{ .min = min, .max = max };
}

/// How far from its centre anything of a hetero atom is drawn: its ball, or
/// the sticks of a triple bond, which lie beside its centre. `spheres` says
/// that the picture has atoms of the `atoms` style, of which it may be one.
fn heteroReach(s: *const structure.Structure, index: usize, options: style.Options, spheres: bool) f32 {
    const atom = s.atoms[index];
    const by = options.heteroScale(atom);
    if (options.ligands == .spheres or (spheres and options.ligands != .sticks)) return by * style.vdwRadius(atom.element);
    if (bonds.isLone(s.atoms, index)) return by * loneRadius(atom);
    const ball: f32 = if (options.ligands == .sticks) ligand_stick_radius else 0.45;
    return @max(by * ball, 0.7 * bond_gap + options.ligand_scale * thin_stick_radius);
}

/// The style of the chain polymer atom `atom` is in, one without a trace
/// too; `null` where it is hidden.
fn chainStyleOf(s: *const structure.Structure, options: style.Options, chosen: style.Style, cursor: *scene.ResidueCursor, atom: structure.Atom) ?style.Style {
    const id = if (cursor.chainOf(s, atom)) |index| s.chains[index].id(options.chain_ids) else s.chainId(atom.chain, options.chain_ids);
    return options.chainStyle(id, s.copyOf(atom.chain), chosen);
}

/// How far past the centres of its atoms the surface of `s` reaches in the
/// picture, in Angstroms: 2.6 A and half an Angstrom more for each step of
/// `surface_smooth` past 1, or what `surface.reachPast` finds for the
/// atoms drawn as a surface, where that is more. `own` gives residues
/// their own styles, where they have them.
fn surfacePad(s: *const structure.Structure, chosen: style.Style, options: style.Options, own: ?scene.Passes) f32 {
    var lo: Vec3 = @splat(std.math.inf(f32));
    var hi: Vec3 = @splat(-std.math.inf(f32));
    var cursor: scene.ResidueCursor = .{};
    for (s.atoms, 0..) |atom, i| {
        if (atom.hetero) continue;
        const style_of = (if (own) |passes| passes.atom_styles[i] else chainStyleOf(s, options, chosen, &cursor, atom)) orelse continue;
        if (style_of != .surface) continue;
        for (0..3) |k| {
            lo[k] = @min(lo[k], atom.pos[k]);
            hi[k] = @max(hi[k], atom.pos[k]);
        }
    }
    const usual = 2.6 + 0.5 * @max(options.surface_smooth - 1, 0);
    if (lo[0] > hi[0]) return usual;
    return @max(usual, surface.reachPast(lo, hi, options.surface_smooth));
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

    const default = resolveStyle(s, options.style);
    const params: ribbon.Params = .{
        .loop_smoothing = options.loop_smoothing,
        // A large structure's ribbons are small in the picture, and each
        // station is a ring of triangles to draw.
        .subdivisions = if (s.residueCount() > fine_ribbon_residues) 6 else 10,
    };
    const passes: scene.Passes = try .init(scratch, s, options, default);
    // The atoms `options.only` leaves out, where it is given.
    const only: []const bool = if (options.only.len > 0) try select.lenient(scratch, s, options.only, options.chain_ids) else &.{};
    const out = struct {
        fn f(kept: []const bool, index: usize) bool {
            return kept.len > 0 and !kept[index];
        }
    }.f;
    // Ids of a cartoon's pieces, kept apart from pass to pass.
    var next_id: u32 = 0;
    // Each chain's class of `options.hatch_angles`, for the target's tags.
    defer {
        target.chain_tags = &.{};
        target.ids_are_chains = false;
        target.tag = 0;
    }
    if (options.hatch_angles.len > 0) {
        var most: usize = 0;
        for (s.atoms) |atom| most = @max(most, atom.chain);
        const classes = try scratch.alloc(u8, if (s.atoms.len > 0) most + 1 else 0);
        for (classes, 0..) |*class, ordinal| class.* = options.hatchClass(s.chainId(@intCast(ordinal), options.chain_ids), s.copyOf(@intCast(ordinal)));
        target.chain_tags = classes;
    } else if (options.look == .wagara) {
        // A motif for each chain, or for each set of chains of one colour.
        var most: usize = 0;
        for (s.chains) |chain| most = @max(most, chain.ordinal + 1);
        const classes = try scratch.alloc(u8, most);
        @memset(classes, 0);
        for (s.chains, 0..) |chain, rank| {
            classes[chain.ordinal] = motif.Motif.tagOf(switch (options.color) {
                .entity => chain.entity,
                .model => s.copyOf(chain.ordinal) - 1,
                else => rank,
            });
        }
        target.chain_tags = classes;
    }

    if (target.parts) |*parts| try nameParts(parts, s, options.chain_ids);
    defer if (target.parts) |*parts| {
        parts.now = 0;
    };

    for (std.enums.values(style.Style)) |pass| {
        if (!passes.has(pass)) continue;
        if (only.len > 0 and !pass.atomic()) continue;
        const chosen = pass;
        const skip = try passes.skips(scratch, chosen);
        var scheme = style.Scheme.init(options, s, chosen);
        scheme.setMark(s, options.mark);
        scheme.painted = try scene.painted(scratch, s, options);
        switch (chosen) {
            .auto => unreachable,
            .cartoon, .backbone, .putty => {
                const bases: ?scene.Bases = if (options.nucleic != .rods) try .find(scratch, s, view) else null;
                const drawer: PieceDrawer = .{
                    .target = target,
                    .scratch = scratch,
                    .chains = s.chains,
                    .view = view,
                    .params = params,
                    .next_id = &next_id,
                    .radius = if (chosen == .backbone) backbone_radius else coil_radius,
                    .scale = if (chosen == .backbone) options.backbone_scale else 1,
                    .nucleic_scale = if (chosen == .backbone) 1 else options.nucleic_scale,
                    .nucleic = options.nucleic,
                    .bases = if (bases) |*found| found else null,
                    .helix = if (chosen == .cartoon) options.helix else .ribbon,
                    .putty = if (chosen == .putty) style.bRange(s) else null,
                };
                try scene.forEachPiece(scratch, s, view, scheme, chosen != .cartoon, skip, drawer);
            },
            .residues => for (s.chains, 0..) |chain, chain_index| {
                if (skip.chain(chain_index)) continue;
                target.setChain(chain.ordinal, false);
                for (chain.residues, 0..) |residue, i| {
                    if (skip.residue(chain_index, i)) continue;
                    target.sphere(
                        view.apply(residue.trace),
                        if (residue.kind == .nucleic) 3.6 else 2.6,
                        scheme.residue(chain, chain_index, i),
                        @intCast(chain_index + 1),
                    );
                }
            },
            .surface => {
                const colors = try scratch.alloc(Rgb, s.atoms.len);
                const left_out = try scratch.alloc(bool, s.atoms.len);
                var cursor: scene.ResidueCursor = .{};
                const by_residue = scheme.perResidue();
                for (s.atoms, colors, left_out, 0..) |atom, *color, *skipped, index| {
                    const chain_index = cursor.chainOf(s, atom);
                    skipped.* = atom.hetero or !passes.covers(chosen, s, index, chain_index);
                    if (skipped.*) continue;
                    const residue_index = if (by_residue) cursor.residueOf(s, atom) else null;
                    // One colour over a chain or a residue, without the
                    // lighter carbon that tells the spheres of `atoms` apart.
                    color.* = if (scheme.by == .element or chain_index == null)
                        scheme.atom(atom, s, chain_index, residue_index)
                    else if (residue_index) |r|
                        scheme.residueAt(atom, s.chains[chain_index.?], chain_index.?, r)
                    else
                        // A residue that could not be traced is painted
                        // by its atoms.
                        scheme.inLight(atom, scheme.painted.atom(atom) orelse scheme.chain(s.chains[chain_index.?], chain_index.?));
                }
                // A large picture of a large structure gets a finer grid
                // than the usual budget allows, where there is memory for
                // it: up to five times, as the picture's pixels grow past
                // those of 800 by 600 at three samples.
                const pixels: f32 = @floatFromInt(target.width * target.height);
                const roomy = @import("builtin").cpu.arch != .wasm32 and target.record == null;
                const budget = if (roomy) surface.max_points * std.math.clamp(pixels / (2400.0 * 1800.0), 1, 5) else surface.max_points;
                const sides = try scene.surfaceSides(scratch, s, scheme, options.one_surface);
                const painted = scheme.painted.groups.len > 0;
                const made = try surface.cached(scratch, s.atoms, left_out, sides, surface.fine, budget, options.surface_smooth);
                target.surface_spacing = @max(target.surface_spacing, made.spacing);
                // Each pixel of the surface takes its own chain's tag.
                target.ids_are_chains = !options.one_surface;
                target.tag = 0;
                defer target.ids_are_chains = false;
                target.bumpy = true;
                defer target.bumpy = false;
                const places = try scratch.alloc(Vec3, made.positions.len);
                const facing = try scratch.alloc(Vec3, made.positions.len);
                for (made.positions, made.normals, places, facing) |p, n, *place, *normal| {
                    place.* = view.apply(p);
                    normal.* = vec.apply(view.rotation, n);
                }
                for (made.quads) |quad| {
                    // Colours run smoothly from corner to corner within a
                    // chain; where two chains or a paint and what is not
                    // painted so meet, the border is where
                    // the lead of one over the other falls to zero, which
                    // is a smooth line through the grid's cells and not
                    // one that follows them.
                    for ([2][3]usize{ .{ 0, 1, 2 }, .{ 0, 2, 3 } }) |half| {
                        const a = quad[half[0]];
                        const b = quad[half[1]];
                        const c = quad[half[2]];
                        const ids: [3]u32 = if (options.one_surface)
                            .{ 1, 1, 1 }
                        else
                            .{ s.atoms[made.owners[a]].chain + 1, s.atoms[made.owners[b]].chain + 1, s.atoms[made.owners[c]].chain + 1 };
                        target.owned(
                            .{ places[a], places[b], places[c] },
                            .{ facing[a], facing[b], facing[c] },
                            .{ colors[made.owners[a]], colors[made.owners[b]], colors[made.owners[c]] },
                            ids,
                            if (options.one_surface and !painted)
                                .{ 0, 0, 0 }
                            else
                                .{ sides[made.owners[a]], sides[made.owners[b]], sides[made.owners[c]] },
                            .{ made.margins[a], made.margins[b], made.margins[c] },
                        );
                    }
                }
            },
            .atoms, .sticks, .balls => {
                const colors = try scratch.alloc(Rgb, s.atoms.len);
                const mine = try scratch.alloc(bool, s.atoms.len);
                var cursor: scene.ResidueCursor = .{};
                const by_residue = scheme.perResidue();
                for (s.atoms, colors, mine, 0..) |atom, *color, *covered, index| {
                    const chain_index = cursor.chainOf(s, atom);
                    covered.* = passes.covers(chosen, s, index, chain_index) and !out(only, index);
                    if (!covered.*) continue;
                    const residue_index = if (by_residue) cursor.residueOf(s, atom) else null;
                    color.* = scheme.atom(atom, s, chain_index, residue_index);
                    // Sticks and balls leave the hetero atoms to the
                    // ligands, and so does `atoms` when the ligands are
                    // asked for as sticks or not at all.
                    if (atom.hetero and (chosen != .atoms or options.ligands == .sticks or options.ligands == .none)) continue;
                    const polymer = !atom.hetero and chain_index != null;
                    target.setAtom(atom, chosen != .atoms);
                    target.sphere(
                        view.apply(atom.pos),
                        switch (chosen) {
                            .atoms => style.vdwRadius(atom.element) * (if (atom.hetero) options.heteroScale(atom) else 1),
                            .sticks => stick_radius * options.stick_scale,
                            else => ball_radius * options.stick_scale,
                        },
                        color.*,
                        if (polymer) atom.chain + 1 else hetero_id_base + atom.group,
                    );
                }
                if (chosen != .atoms) {
                    const radius: f32 = options.stick_scale * if (chosen == .sticks) stick_radius else ball_stick_radius;
                    // The atoms' spheres close the sticks, so these are open;
                    // a large structure gets fewer faces around each.
                    const sides: usize = if (s.atoms.len > 20000) 8 else 14;
                    for (try bonds.polymer(scratch, s)) |bond| {
                        if (!mine[bond.a] or !mine[bond.b]) continue;
                        const from = view.apply(s.atoms[bond.a].pos);
                        const to = view.apply(s.atoms[bond.b].pos);
                        const id = s.atoms[bond.a].chain + 1;
                        target.setAtom(s.atoms[bond.a], true);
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
    }

    const chosen = default;
    var scheme = style.Scheme.init(options, s, chosen);
    scheme.setMark(s, options.mark);
    scheme.painted = try scene.painted(scratch, s, options);
    if (chosen != .atoms or options.ligands == .sticks) {
        const spheres = options.ligands == .spheres;
        if (try scene.besides(scratch, s, options, chosen, passes)) |all| {
            const found = all.bonds;
            const anchors: scene.Anchors = if (chosen.traced())
                try .find(scratch, s, view, scheme, chosen != .cartoon, try passes.skips(scratch, chosen), params, all.shown)
            else
                .{};
            const sides: scene.SideColors = try .find(scratch, s, scheme, all.shown);
            for (found, 0..) |bond, bond_index| {
                const a = s.atoms[bond.a];
                const c = s.atoms[bond.b];
                if (passes.hides(s, bond.a) or passes.hides(s, bond.b) or out(only, bond.a) or out(only, bond.b)) continue;
                const pa = anchors.place(s, view, bond.a);
                const pc = anchors.place(s, view, bond.b);
                const neighbour: ?Vec3 = if (bond.order > 1)
                    (if (bonds.neighbourOf(found, bond_index)) |n| view.apply(s.atoms[n].pos) else null)
                else
                    null;
                // Side chains drawn with the ligands keep their sticks, and
                // links those of the atoms they join.
                const scale = if (a.hetero and c.hetero) options.ligand_scale else options.stick_scale;
                const radius = scale * @as(f32, if (bond.kind == .metal) 0.1 else if (bond.order == 1) ligand_stick_radius else thin_stick_radius);
                for (bonds.offsets(pa, pc, bond.order, neighbour, bond_gap).slice()) |offset| {
                    const from = vec.add(pa, offset);
                    const to = vec.add(pc, offset);
                    const mid = vec.lerp(from, to, 0.5);
                    target.setAtom(a, true);
                    halfBond(target, from, mid, radius, sides.of(scheme, s, bond.a), hetero_id_base + a.group);
                    target.setAtom(c, true);
                    halfBond(target, to, mid, radius, sides.of(scheme, s, bond.b), hetero_id_base + c.group);
                }
            }
            // Polymer atoms a link reaches. The trace atom lies in the
            // ribbon and only needs its stick closed off.
            for (all.shown, sides.colors) |index, color| {
                const atom = s.atoms[index];
                if (passes.hides(s, index) or out(only, index)) continue;
                const on_trace = for ([_][]const u8{ "CA", "P", "C4'" }) |name| {
                    if (atom.name_key == structure.nameKey(name)) break true;
                } else false;
                target.setAtom(atom, true);
                target.sphere(
                    anchors.place(s, view, index),
                    options.stick_scale * @as(f32, if (on_trace) 0.24 else 0.45),
                    color,
                    hetero_id_base + atom.group,
                );
            }
        }
        if (options.ligands != .none) for (s.atoms, 0..) |atom, i| {
            if (!atom.hetero or passes.hides(s, i) or out(only, i)) continue;
            const lone = bonds.isLone(s.atoms, i);
            // Ball and stick, or as sticks a joint as thick as a single
            // bond's stick, so that a thicker stick is not a chain of balls.
            const ball: f32 = if (options.ligands == .sticks) ligand_stick_radius else 0.45;
            const radius = options.heteroScale(atom) * if (spheres) style.vdwRadius(atom.element) else if (lone) loneRadius(atom) else ball;
            target.setAtom(atom, !spheres);
            target.sphere(view.apply(atom.pos), radius, scheme.ligand(atom), hetero_id_base + atom.group);
        };
    }
    return .{ .style = chosen };
}

/// Names the parts of `s` (`raster.Parts`): `chain-A`, `HEM-A` for the haems
/// of chain A and `water` for every water, each with `-2` and on for the
/// second and later copies of an assembly.
fn nameParts(parts: *raster.Parts, s: *const structure.Structure, which: structure.ChainIds) Allocator.Error!void {
    const arena = parts.names.allocator();
    var index: std.StringArrayHashMapUnmanaged([]const u8) = .empty;
    const Kind = union(enum) { chain, water, ligand: u32 };
    const numberOf = struct {
        fn f(a: Allocator, known: *std.StringArrayHashMapUnmanaged([]const u8), of: *const structure.Structure, ids: structure.ChainIds, ordinal: u32, kind: Kind) Allocator.Error!u16 {
            const chain = of.chainId(ordinal, ids);
            const copy = of.copyOf(ordinal);
            const comp = switch (kind) {
                .ligand => |key| if (of.componentId(key).len > 0) of.componentId(key) else "ligand",
                else => "",
            };
            const name = switch (kind) {
                .chain => try std.fmt.allocPrint(a, "chain-{s}", .{chain}),
                .water => try a.dupe(u8, "water"),
                // An id does not begin with a digit.
                .ligand => try std.fmt.allocPrint(a, "{s}{s}-{s}", .{ if (std.ascii.isDigit(comp[0])) "_" else "", comp, chain }),
            };
            // What an id in an SVG can hold.
            for (name) |*c| if (!std.ascii.isAlphanumeric(c.*) and c.* != '-') {
                c.* = '_';
            };
            const id = if (copy > 1) try std.fmt.allocPrint(a, "{s}-{d}", .{ name, copy }) else name;
            const entry = try known.getOrPut(a, id);
            if (!entry.found_existing) {
                var title: std.Io.Writer.Allocating = .init(a);
                const w = &title.writer;
                (switch (kind) {
                    .chain => w.print("Chain {s}", .{chain}),
                    .water => w.writeAll("Water"),
                    .ligand => |key| blk: {
                        const long = of.componentName(key);
                        break :blk if (long.len > 0) w.print("{s} of chain {s}: {s}", .{ comp, chain, long }) else w.print("{s} of chain {s}", .{ comp, chain });
                    },
                }) catch return error.OutOfMemory;
                if (copy > 1) w.print(" (copy {d})", .{copy}) catch return error.OutOfMemory;
                entry.value_ptr.* = title.written();
            }
            return std.math.cast(u16, entry.index + 1) orelse 0;
        }
    }.f;
    var chain_count: usize = 0;
    var group_count: usize = 0;
    for (s.atoms) |atom| {
        chain_count = @max(chain_count, atom.chain + 1);
        if (atom.hetero) group_count = @max(group_count, atom.group + 1);
    }
    for (s.chains) |chain| chain_count = @max(chain_count, chain.ordinal + 1);
    const chains = try arena.alloc(u16, chain_count);
    const groups = try arena.alloc(u16, group_count);
    @memset(chains, 0);
    @memset(groups, 0);
    for (s.chains) |chain| chains[chain.ordinal] = try numberOf(arena, &index, s, which, chain.ordinal, .chain);
    for (s.atoms) |atom| {
        if (!atom.hetero) {
            // A polymer that could not be traced has no chain of its own.
            if (chains[atom.chain] == 0) chains[atom.chain] = try numberOf(arena, &index, s, which, atom.chain, .chain);
        } else if (groups[atom.group] == 0) {
            groups[atom.group] = try numberOf(arena, &index, s, which, atom.chain, if (structure.isWater(atom)) .water else .{ .ligand = atom.comp_key });
        }
    }
    const list = try arena.alloc(raster.Parts.Name, index.count());
    for (list, index.keys(), index.values()) |*one, id, title| one.* = .{ .id = id, .title = title };
    parts.chains = chains;
    parts.groups = groups;
    parts.list = list;
}

pub const Box = struct { min: [2]f32, max: [2]f32 };

/// The radius of the ball of a hetero atom bonded to nothing: an ion, or
/// the oxygen of a water, which is drawn smaller so that a crystal's
/// waters are small beads beside the ions.
pub fn loneRadius(atom: structure.Atom) f32 {
    return if (structure.isWater(atom)) 0.55 else 1.25;
}

/// The least a picture of a component is fitted to each way, in Angstroms: a
/// lone ion would otherwise fill it.
pub const least_compound: f32 = 6;

/// View-space extent of what `drawCompound` will draw, `scale` being the
/// `ligand_scale` of its options, and `least` Angstroms each way or more.
pub fn compoundExtent(c: *const compound.Compound, view: orient.View, chosen: style.Style, scale: f32, least: f32) Box {
    var min: [2]f32 = @splat(std.math.inf(f32));
    var max: [2]f32 = @splat(-std.math.inf(f32));
    for (c.atoms) |atom| {
        const p = view.apply(atom.pos);
        const pad = scale * (if (chosen == .atoms) style.vdwRadius(atom.element) else style.ballRadius(atom.element) + 0.1);
        for (0..2) |k| {
            min[k] = @min(min[k], p[k] - pad);
            max[k] = @max(max[k], p[k] + pad);
        }
    }
    for (0..2) |k| {
        const short = least - (max[k] - min[k]);
        if (short > 0) {
            min[k] -= 0.5 * short;
            max[k] += 0.5 * short;
        }
    }
    return .{ .min = min, .max = max };
}

/// Draws a chemical component as balls and sticks, as sticks alone for the
/// `sticks` style, or as van der Waals spheres for the `atoms` style. Every atom is an object of its own, and so
/// are the first, second and third sticks of all bonds, so ink separates each
/// ball from its bonds and the sticks of a double bond from each other.
pub fn drawCompound(gpa: Allocator, target: *Target, c: *const compound.Compound, view: orient.View, options: style.Options) Allocator.Error!void {
    var scratch_arena = std.heap.ArenaAllocator.init(gpa);
    defer scratch_arena.deinit();
    const colors = try scene.compoundColors(scratch_arena.allocator(), c, options);
    const scale = options.ligand_scale;
    const spacefill = options.style == .atoms;
    target.tag = if (spacefill) 0 else raster.fine_tag;
    defer target.tag = 0;
    if (!spacefill) {
        for (c.bonds, 0..) |bond, bond_index| {
            const a = c.atoms[bond.a];
            const d = c.atoms[bond.b];
            const pa = view.apply(a.pos);
            const pd = view.apply(d.pos);
            const radius: f32 = scale * @as(f32, if (bond.order == 1) 0.15 else 0.08);
            const offsets = compound.bondOffsets(c, bond_index, view);
            for (offsets.slice(), 1..) |offset, id| {
                const from = vec.add(pa, offset);
                const to = vec.add(pd, offset);
                const mid = vec.lerp(from, to, 0.5);
                halfBond(target, from, mid, radius, colors[bond.a], @intCast(id));
                halfBond(target, to, mid, radius, colors[bond.b], @intCast(id));
            }
        }
    }
    for (c.atoms, 0..) |atom, i| {
        // As sticks an atom is only the joint its bonds meet in.
        const radius = scale * if (spacefill) style.vdwRadius(atom.element) else if (options.style == .sticks) 0.15 else style.ballRadius(atom.element);
        target.sphere(view.apply(atom.pos), radius, colors[i], @intCast(i + 4));
    }
}
