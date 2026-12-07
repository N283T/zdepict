//! From a structure and a view to a list of flat primitives.
//!
//! A scene is everything the painter needs and nothing it has to compute:
//! primitives in view space (Angstroms, x right, y up, z toward the reader)
//! with their final colours. Geometry and painting are separate so that a
//! second painter can take the same list.
//!
//! Cartoon definitions:
//! - A chain is cut where consecutive trace atoms are further apart than a
//!   bonded pair can be (4.5 A between CA atoms, 8.5 A between P atoms). Each
//!   piece is drawn on its own; a piece of one residue is a ball.
//! - The path is a Catmull-Rom spline through the trace atoms. Strand
//!   residues are first averaged with their neighbours (1-2-1) so that a
//!   strand is a flat arrow instead of a zigzag.
//! - The ribbon's width direction at a residue is the part of CA->O
//!   perpendicular to the path (Carson & Bugg 1986), flipped where needed to
//!   keep neighbours on the same side.
//! - A helix or strand covers its residues plus half a residue at each end.
//!   The last residue of a strand is the arrowhead. A run of a single
//!   residue is drawn as coil.
//! - Nucleic acid is a tube through the P atoms. Bases are not drawn yet.

const std = @import("std");
const vec = @import("vec.zig");
const orient = @import("orient.zig");
const structure = @import("structure.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;
const Ss = structure.SecondaryStructure;

pub const Rgb = [3]u8;

pub const Style = enum { auto, cartoon, spheres };
pub const ColorBy = enum { chain, ss };

pub const Options = struct {
    style: Style = .auto,
    color: ColorBy = .chain,
    /// `auto` draws one sphere per residue above this many residues.
    sphere_threshold: usize = 6000,
};

pub const Kind = enum {
    /// Quadrilateral of a helix or strand: left0, right0, right1, left1.
    ribbon,
    /// Segment of a coil or nucleic-acid tube: two points, `size` wide.
    tube,
    /// Ink line that is not the side of a ribbon: caps and arrow barbs.
    ink,
    /// Disc: one point, radius `size`.
    ball,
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
    style: Style,

    pub fn deinit(self: *Scene, gpa: Allocator) void {
        gpa.free(self.prims);
    }
};

const subdivisions = 6;
const helix_half_width: f32 = 1.15;
const strand_half_width: f32 = 1.05;
const arrow_half_width: f32 = 1.85;
const coil_width: f32 = 0.55;
const nucleic_width: f32 = 1.3;
const protein_break: f32 = 4.5;
const nucleic_break: f32 = 8.5;
const ink_rgb: Rgb = .{ 0x26, 0x26, 0x2b };
const light: Vec3 = .{ -0.35, 0.50, 0.79 };

const chain_palette = [_]Rgb{
    .{ 0x4c, 0x8e, 0xc9 }, .{ 0xe8, 0x8a, 0x3c }, .{ 0x5d, 0xae, 0x6b }, .{ 0xd4, 0x5d, 0x79 },
    .{ 0x8e, 0x7c, 0xc3 }, .{ 0xc9, 0xa2, 0x3a }, .{ 0x45, 0xa9, 0xa5 }, .{ 0xb0, 0x6a, 0x4a },
    .{ 0x7f, 0x9b, 0x3c }, .{ 0xc8, 0x6f, 0xb5 }, .{ 0x6c, 0x7f, 0x93 }, .{ 0xd9, 0x6c, 0x4f },
};

fn ssColor(ss: Ss, kind: structure.ResidueKind) Rgb {
    if (kind == .nucleic) return .{ 0x8e, 0x7c, 0xc3 };
    return switch (ss) {
        .helix => .{ 0xd4, 0x5d, 0x79 },
        .strand => .{ 0xe2, 0xb0, 0x3c },
        .coil => .{ 0xa9, 0xb1, 0xba },
    };
}

fn elementColor(element: [2]u8) Rgb {
    const Entry = struct { []const u8, Rgb };
    const table = [_]Entry{
        .{ "C ", .{ 0x8c, 0x8c, 0x8c } }, .{ "N ", .{ 0x3f, 0x66, 0xd8 } },
        .{ "O ", .{ 0xe0, 0x43, 0x3a } }, .{ "S ", .{ 0xe3, 0xc0, 0x2f } },
        .{ "P ", .{ 0xe8, 0x8a, 0x2e } }, .{ "FE", .{ 0xd0, 0x6a, 0x2a } },
        .{ "ZN", .{ 0x7d, 0x80, 0xb0 } }, .{ "MG", .{ 0x6f, 0xc0, 0x4a } },
        .{ "CA", .{ 0x4f, 0xb0, 0x5a } }, .{ "MN", .{ 0x9c, 0x7a, 0xc7 } },
        .{ "CL", .{ 0x3f, 0xc0, 0x4f } }, .{ "NA", .{ 0xab, 0x5c, 0xf2 } },
        .{ "K ", .{ 0x8f, 0x40, 0xd4 } }, .{ "CU", .{ 0xc8, 0x80, 0x33 } },
        .{ "F ", .{ 0x7f, 0xc8, 0x4f } }, .{ "BR", .{ 0xa6, 0x29, 0x29 } },
        .{ "I ", .{ 0x94, 0x00, 0x94 } },
    };
    for (table) |entry| {
        if (std.mem.eql(u8, entry[0], &element)) return entry[1];
    }
    return .{ 0xd9, 0x7a, 0xa8 };
}

fn elementRadius(element: [2]u8) f32 {
    if (std.mem.eql(u8, &element, "C ") or std.mem.eql(u8, &element, "N ") or std.mem.eql(u8, &element, "O ")) return 0.85;
    return 1.1;
}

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

    fn inkLine(self: *Builder, a: Vec3, b: Vec3, z: f32) Allocator.Error!void {
        var prim: Prim = .{ .kind = .ink, .z = z, .strip = self.strip(), .index = 0, .base = ink_rgb };
        prim.points[0] = .{ a[0], a[1] };
        prim.points[1] = .{ b[0], b[1] };
        try self.add(prim);
    }
};

fn catmullRom(p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3, t: f32) Vec3 {
    const t2 = t * t;
    const t3 = t2 * t;
    var out: Vec3 = undefined;
    for (0..3) |k| {
        out[k] = 0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t +
            (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2 +
            (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3);
    }
    return out;
}

/// One connected piece of a chain, already in view space.
const Piece = struct {
    trace: []Vec3,
    guide: []?Vec3,
    ss: []Ss,
    kind: structure.ResidueKind,
    chain_color: Rgb,
};

fn drawPiece(b: *Builder, piece: Piece, options: Options) Allocator.Error!void {
    const n = piece.trace.len;
    const chain_base = piece.chain_color;
    if (n == 1) {
        const base = if (options.color == .ss) ssColor(.coil, piece.kind) else chain_base;
        return b.ball(piece.trace[0], 0.9, base);
    }

    // A run of one residue is too short to read as a helix or a strand.
    const ss = piece.ss;
    if (piece.kind == .nucleic) @memset(ss, .coil);
    {
        var i: usize = 0;
        while (i < n) {
            var j = i;
            while (j + 1 < n and ss[j + 1] == ss[i]) j += 1;
            if (j == i) ss[i] = .coil;
            i = j + 1;
        }
    }
    const run_start = try b.scratch.alloc(usize, n);
    const run_end = try b.scratch.alloc(usize, n);
    {
        var i: usize = 0;
        while (i < n) {
            var j = i;
            while (j + 1 < n and ss[j + 1] == ss[i]) j += 1;
            for (i..j + 1) |k| {
                run_start[k] = i;
                run_end[k] = j;
            }
            i = j + 1;
        }
    }

    // Path points: strands flattened.
    const path = try b.scratch.alloc(Vec3, n);
    for (0..n) |i| {
        path[i] = piece.trace[i];
        if (ss[i] == .strand and i > 0 and i + 1 < n) {
            path[i] = vec.scale(vec.add(vec.add(piece.trace[i - 1], vec.scale(piece.trace[i], 2)), piece.trace[i + 1]), 0.25);
        }
    }

    // Width directions.
    const side = try b.scratch.alloc(Vec3, n);
    var previous: Vec3 = .{ 0, 0, 1 };
    for (0..n) |i| {
        var d: Vec3 = previous;
        if (i + 1 < n) {
            const along = vec.sub(piece.trace[i + 1], piece.trace[i]);
            if (piece.guide[i]) |o| {
                const normal = vec.cross(along, vec.sub(o, piece.trace[i]));
                d = vec.normalizeOr(vec.cross(normal, along), previous);
            } else if (i > 0) {
                d = vec.normalizeOr(vec.cross(vec.sub(piece.trace[i], piece.trace[i - 1]), along), previous);
            }
        }
        if (i > 0 and vec.dot(d, previous) < 0) d = vec.scale(d, -1);
        side[i] = d;
        previous = d;
    }
    {
        const raw = try b.scratch.dupe(Vec3, side);
        for (1..n - 1) |i| {
            if (ss[i] != .strand) continue;
            side[i] = vec.normalizeOr(vec.add(vec.add(raw[i - 1], vec.scale(raw[i], 2)), raw[i + 1]), raw[i]);
        }
    }

    // Stations along the spline.
    const station_count = (n - 1) * subdivisions + 1;
    const pos = try b.scratch.alloc(Vec3, station_count);
    const dir = try b.scratch.alloc(Vec3, station_count);
    for (0..station_count) |s| {
        const i = @min(s / subdivisions, n - 2);
        const t = @as(f32, @floatFromInt(s - i * subdivisions)) / subdivisions;
        const p1 = path[i];
        const p2 = path[i + 1];
        const p0 = if (i > 0) path[i - 1] else vec.sub(vec.scale(p1, 2), p2);
        const p3 = if (i + 2 < n) path[i + 2] else vec.sub(vec.scale(p2, 2), p1);
        pos[s] = catmullRom(p0, p1, p2, p3, t);
        dir[s] = vec.normalizeOr(vec.lerp(side[i], side[i + 1], t), side[i]);
    }

    const strip = b.strip();
    const half_step: f32 = 0.5 / @as(f32, subdivisions);
    var previous_run: ?usize = null; // run_start of the ribbon the previous segment belonged to
    var previous_arrow = false;
    for (0..station_count - 1) |s| {
        const s0 = @as(f32, @floatFromInt(s)) / subdivisions;
        const s1 = @as(f32, @floatFromInt(s + 1)) / subdivisions;
        const mid = s0 + half_step;
        const r: usize = @min(@as(usize, @intFromFloat(@floor(mid + 0.5))), n - 1);
        const a = pos[s];
        const c = pos[s + 1];
        const z = 0.5 * (a[2] + c[2]);
        const base = if (options.color == .ss) ssColor(ss[r], piece.kind) else chain_base;

        if (ss[r] == .coil) {
            // A coil that starts or ends the piece gets a rounded, outlined
            // end; the tube itself is outlined along its sides only.
            const width: f32 = if (piece.kind == .nucleic) nucleic_width else coil_width;
            if (s == 0) try b.cap(a, 0.5 * width, base, z);
            if (s + 2 == station_count) try b.cap(c, 0.5 * width, base, z);
            previous_run = null;
            previous_arrow = false;
            var prim: Prim = .{
                .kind = .tube,
                .z = z,
                .strip = strip,
                .index = @intCast(s),
                .size = if (piece.kind == .nucleic) nucleic_width else coil_width,
                .base = base,
            };
            prim.points[0] = .{ a[0], a[1] };
            prim.points[1] = .{ c[0], c[1] };
            try b.add(prim);
            continue;
        }

        var w0: f32 = helix_half_width;
        var w1: f32 = helix_half_width;
        var in_arrow = false;
        if (ss[r] == .strand) {
            const end = @min(@as(f32, @floatFromInt(run_end[r])) + 0.5, @as(f32, @floatFromInt(n - 1)));
            const start = @max(@as(f32, @floatFromInt(run_start[r])) - 0.5, 0);
            const arrow_start = @max(end - 1.0, start);
            in_arrow = mid > arrow_start;
            if (in_arrow) {
                const span = end - arrow_start;
                w0 = arrow_half_width * (end - s0) / span;
                w1 = arrow_half_width * @max(end - s1, 0) / span;
            } else {
                w0 = strand_half_width;
                w1 = strand_half_width;
            }
        }

        const l0 = vec.sub(a, vec.scale(dir[s], w0));
        const r0 = vec.add(a, vec.scale(dir[s], w0));
        const l1 = vec.sub(c, vec.scale(dir[s + 1], w1));
        const r1 = vec.add(c, vec.scale(dir[s + 1], w1));

        // Face shading. For a helix the face turned toward the axis is the
        // inside of the ribbon and is drawn darker.
        var normal = vec.normalizeOr(vec.cross(vec.sub(c, a), vec.add(dir[s], dir[s + 1])), .{ 0, 0, 1 });
        var shade: f32 = 1;
        if (ss[r] == .helix and r > 0 and r + 1 < n) {
            const outward = vec.sub(vec.scale(piece.trace[r], 2), vec.add(piece.trace[r - 1], piece.trace[r + 1]));
            if (vec.dot(normal, outward) < 0) normal = vec.scale(normal, -1);
            if (normal[2] < 0) shade = 0.74;
        }
        if (normal[2] < 0) normal = vec.scale(normal, -1);
        shade *= 0.74 + 0.26 * @max(vec.dot(normal, vec.normalizeOr(light, light)), 0);

        var prim: Prim = .{ .kind = .ribbon, .z = z, .strip = strip, .index = @intCast(s), .base = base, .shade = shade };
        prim.points = .{ .{ l0[0], l0[1] }, .{ r0[0], r0[1] }, .{ r1[0], r1[1] }, .{ l1[0], l1[1] } };
        try b.add(prim);

        // Ink that is not a side of the ribbon. It sits just above the face
        // it belongs to.
        const above = z + 0.01;
        if (previous_run == null or previous_run.? != run_start[r]) {
            try b.inkLine(l0, r0, above);
        } else if (in_arrow and !previous_arrow) {
            const shaft = strand_half_width;
            try b.inkLine(l0, vec.sub(a, vec.scale(dir[s], shaft)), above);
            try b.inkLine(r0, vec.add(a, vec.scale(dir[s], shaft)), above);
        }
        const next_same = blk: {
            if (s + 2 > station_count - 1) break :blk false;
            const next_mid = s1 + half_step;
            const nr: usize = @min(@as(usize, @intFromFloat(@floor(next_mid + 0.5))), n - 1);
            break :blk ss[nr] != .coil and run_start[nr] == run_start[r];
        };
        if (!next_same and w1 > 0.05) try b.inkLine(l1, r1, above);

        previous_run = run_start[r];
        previous_arrow = in_arrow;
    }
}

/// Builds the scene. The caller owns the result.
pub fn build(gpa: Allocator, s: *const structure.Structure, view: orient.View, options: Options) Allocator.Error!Scene {
    var scratch_arena = std.heap.ArenaAllocator.init(gpa);
    defer scratch_arena.deinit();
    const scratch = scratch_arena.allocator();

    var b: Builder = .{ .gpa = gpa, .scratch = scratch };
    errdefer b.prims.deinit(gpa);

    const style: Style = switch (options.style) {
        .auto => if (s.residueCount() > options.sphere_threshold) .spheres else .cartoon,
        else => |chosen| chosen,
    };

    for (s.chains, 0..) |chain, chain_index| {
        const chain_color = chain_palette[chain_index % chain_palette.len];
        if (style == .spheres) {
            for (chain.residues) |residue| {
                const base = if (options.color == .ss) ssColor(residue.ss, residue.kind) else chain_color;
                try b.ball(view.apply(residue.trace), if (residue.kind == .nucleic) 3.4 else 2.3, base);
            }
            continue;
        }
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
                .kind = residues[0].kind,
                .chain_color = chain_color,
            };
            for (residues, 0..) |residue, i| {
                piece.trace[i] = view.apply(residue.trace);
                piece.guide[i] = if (residue.guide) |g| view.apply(g) else null;
                piece.ss[i] = residue.ss;
            }
            try drawPiece(&b, piece, options);
            start = end + 1;
        }
    }

    for (s.hetero) |atom| {
        try b.ball(view.apply(atom.pos), elementRadius(atom.element), elementColor(atom.element));
    }

    const prims = try b.prims.toOwnedSlice(gpa);
    var scene: Scene = .{ .prims = prims, .min = .{ 0, 0 }, .max = .{ 0, 0 }, .style = style };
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
            .ribbon => 4,
            .tube, .ink => 2,
            .ball => 1,
        };
        const pad = if (prim.kind == .ribbon or prim.kind == .ink) 0 else prim.size;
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
        const base: Rgb = if (prim.kind == .ink) ink_rgb else prim.base;
        prim.color = fade(scaleRgb(base, shade), fog);
        prim.ink = fade(ink_rgb, fog * 0.85);
    }
}

fn scaleRgb(c: Rgb, s: f32) Rgb {
    var out: Rgb = undefined;
    for (0..3) |k| out[k] = @intFromFloat(std.math.clamp(@as(f32, @floatFromInt(c[k])) * s, 0, 255));
    return out;
}

/// Mixes toward white by `amount`.
fn fade(c: Rgb, amount: f32) Rgb {
    var out: Rgb = undefined;
    for (0..3) |k| {
        const v: f32 = @floatFromInt(c[k]);
        out[k] = @intFromFloat(std.math.clamp(v + (255 - v) * amount, 0, 255));
    }
    return out;
}

test "catmullRom passes through its inner points" {
    const p = catmullRom(.{ 0, 0, 0 }, .{ 1, 0, 0 }, .{ 2, 1, 0 }, .{ 3, 1, 0 }, 0);
    try std.testing.expectEqual(@as(f32, 1), p[0]);
    const q = catmullRom(.{ 0, 0, 0 }, .{ 1, 0, 0 }, .{ 2, 1, 0 }, .{ 3, 1, 0 }, 1);
    try std.testing.expectEqual(@as(f32, 2), q[0]);
    try std.testing.expectEqual(@as(f32, 1), q[1]);
}
