//! The path of a cartoon: where it runs and which way it faces.
//!
//! Both painters draw the same cartoon; this is the part they share. A piece
//! of chain goes in, and a `Path` comes out: stations along a smooth curve,
//! each with the direction the ribbon is wide in and the direction its face
//! points, plus what each segment between two stations is (coil, helix or
//! strand) and how wide.
//!
//! Definitions:
//! - The curve is the natural cubic spline through one point per residue:
//!   it turns as evenly as it can, so a helix is round and not a polygon
//!   with a corner at every residue. That
//!   point is the trace atom, except that strand residues are averaged with
//!   their neighbours (1-2-1) so a strand is a flat arrow and not a zigzag,
//!   and coil residues are averaged the same way `loop_smoothing` times so
//!   that loops flow. Helix residues are never moved.
//! - The width direction at a residue is the part of CA->O perpendicular to
//!   the path (Carson & Bugg 1986), flipped where needed so that neighbours
//!   face the same side. Without a guide atom it is the local binormal.
//! - A helix or strand covers its residues plus half a residue at each end.
//!   The last residue of a strand is the arrowhead. A run of a single
//!   residue is drawn as coil.

const std = @import("std");
const vec = @import("vec.zig");
const structure = @import("structure.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;
const Ss = structure.SecondaryStructure;

pub const Params = struct {
    /// Stations per residue; must be even so that the half-residue points
    /// where a helix or strand begins and ends are stations.
    subdivisions: u32 = 6,
    loop_smoothing: u8 = 1,
    helix_half_width: f32 = 1.15,
    strand_half_width: f32 = 1.05,
    arrow_half_width: f32 = 1.85,
    /// The piece goes round: its last point is its first, and the curve
    /// goes over the two as over any other.
    closed: bool = false,

    pub fn of(self: Params, closed: bool) Params {
        var out = self;
        out.closed = closed;
        return out;
    }
};

pub const Segment = struct {
    ss: Ss,
    /// Residue the segment belongs to.
    residue: usize,
    /// First residue of the helix or strand; identifies the run.
    run: usize,
    /// Half-widths at the segment's two ends. They differ along an arrowhead
    /// and jump at its base.
    w0: f32,
    w1: f32,
    in_arrow: bool,
};

pub const Path = struct {
    residues: usize,
    /// Per station; `(residues - 1) * subdivisions + 1` of them.
    pos: []Vec3,
    side: []Vec3,
    normal: []Vec3,
    /// Per segment; one fewer than stations.
    segments: []Segment,
};

/// The second derivatives, at each point, of the natural cubic spline
/// through `points` at unit steps: the curve that passes through every
/// point with no jump in direction or in curvature.
fn secondDerivatives(arena: Allocator, points: []const Vec3) Allocator.Error![]Vec3 {
    const n = points.len;
    const m = try arena.alloc(Vec3, n);
    @memset(m, .{ 0, 0, 0 });
    if (n < 3) return m;
    // The system is tridiagonal, 1 4 1; solved by elimination.
    const upper = try arena.alloc(f32, n);
    upper[0] = 0;
    for (1..n - 1) |i| {
        const rhs = vec.scale(vec.add(vec.sub(points[i - 1], vec.scale(points[i], 2)), points[i + 1]), 6);
        const pivot = 4 - upper[i - 1];
        upper[i] = 1 / pivot;
        m[i] = vec.scale(vec.sub(rhs, m[i - 1]), 1 / pivot);
    }
    var i = n - 2;
    while (i >= 1) : (i -= 1) m[i] = vec.sub(m[i], vec.scale(m[i + 1], upper[i]));
    return m;
}

/// The spline between points `a` and `b`, a fraction `t` of the way.
fn splinePoint(a: Vec3, b: Vec3, ma: Vec3, mb: Vec3, t: f32) Vec3 {
    const u = 1 - t;
    const ca = (u * u * u - u) / 6;
    const cb = (t * t * t - t) / 6;
    return vec.add(vec.lerp(a, b, t), vec.add(vec.scale(ma, ca), vec.scale(mb, cb)));
}

/// How many residues a closed piece is carried on by past its ends.
const around = 8;

/// `items`, whose last is its first, with those that come before and after
/// them on the way round: more than once round, where there are few.
fn goneRound(comptime T: type, arena: Allocator, items: []const T) Allocator.Error![]T {
    const n = items.len - 1;
    const out = try arena.alloc(T, items.len + 2 * around);
    for (out, 0..) |*one, i| one.* = items[(i + around * n - around) % n];
    return out;
}

/// The point the curve passes through at each residue of a piece of at least
/// two: where the cartoon is, which for strand and coil residues is not
/// where the trace atom is. `ss` is modified as by `trace`.
pub fn curve(arena: Allocator, points: []const Vec3, ss: []Ss, params: Params) Allocator.Error![]Vec3 {
    const n = points.len;
    std.debug.assert(n >= 2);
    if (params.closed and n > 2) {
        const longer = try goneRound(Ss, arena, ss);
        const out = try curve(arena, try goneRound(Vec3, arena, points), longer, params.of(false));
        @memcpy(ss, longer[around..][0..n]);
        return out[around..][0..n];
    }
    {
        var i: usize = 0;
        while (i < n) {
            var j = i;
            while (j + 1 < n and ss[j + 1] == ss[i]) j += 1;
            if (j == i) ss[i] = .coil;
            i = j + 1;
        }
    }
    const path = try arena.dupe(Vec3, points);
    const scratch = try arena.alloc(Vec3, n);
    for (0..params.loop_smoothing) |_| {
        @memcpy(scratch, path);
        for (1..n - 1) |i| {
            if (ss[i] != .coil) continue;
            path[i] = vec.scale(vec.add(vec.add(scratch[i - 1], vec.scale(scratch[i], 2)), scratch[i + 1]), 0.25);
        }
    }
    for (1..n - 1) |i| {
        if (ss[i] != .strand) continue;
        path[i] = vec.scale(vec.add(vec.add(points[i - 1], vec.scale(points[i], 2)), points[i + 1]), 0.25);
    }
    return path;
}

/// Traces a piece of at least two residues. `ss` is modified: runs too short
/// to draw become coil. Everything returned is allocated from `arena`.
pub fn trace(
    arena: Allocator,
    points: []const Vec3,
    guides: []const ?Vec3,
    ss: []Ss,
    params: Params,
) Allocator.Error!Path {
    const n = points.len;
    std.debug.assert(n >= 2);
    const sub: usize = params.subdivisions;
    if (params.closed and n > 2) {
        const longer = try goneRound(Ss, arena, ss);
        const whole = try trace(arena, try goneRound(Vec3, arena, points), try goneRound(?Vec3, arena, guides), longer, params.of(false));
        @memcpy(ss, longer[around..][0..n]);
        const stations = (n - 1) * sub + 1;
        const segments = whole.segments[around * sub ..][0 .. stations - 1];
        for (segments) |*segment| {
            segment.residue -= around;
            segment.run -|= around;
        }
        return .{
            .residues = n,
            .pos = whole.pos[around * sub ..][0..stations],
            .side = whole.side[around * sub ..][0..stations],
            .normal = whole.normal[around * sub ..][0..stations],
            .segments = segments,
        };
    }

    const path = try curve(arena, points, ss, params);
    const run_start = try arena.alloc(usize, n);
    const run_end = try arena.alloc(usize, n);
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

    // Width directions per residue.
    const side = try arena.alloc(Vec3, n);
    var previous: Vec3 = .{ 0, 0, 1 };
    for (0..n) |i| {
        var d: Vec3 = previous;
        if (i + 1 < n) {
            const along = vec.sub(points[i + 1], points[i]);
            if (guides[i]) |o| {
                const normal = vec.cross(along, vec.sub(o, points[i]));
                d = vec.normalizeOr(vec.cross(normal, along), previous);
            } else if (i > 0) {
                d = vec.normalizeOr(vec.cross(vec.sub(points[i], points[i - 1]), along), previous);
            }
        }
        if (i > 0 and vec.dot(d, previous) < 0) d = vec.scale(d, -1);
        side[i] = d;
        previous = d;
    }
    {
        const raw = try arena.dupe(Vec3, side);
        for (1..n - 1) |i| {
            side[i] = vec.normalizeOr(vec.add(vec.add(raw[i - 1], vec.scale(raw[i], 2)), raw[i + 1]), raw[i]);
        }
    }

    const station_count = (n - 1) * sub + 1;
    const result: Path = .{
        .residues = n,
        .pos = try arena.alloc(Vec3, station_count),
        .side = try arena.alloc(Vec3, station_count),
        .normal = try arena.alloc(Vec3, station_count),
        .segments = try arena.alloc(Segment, station_count - 1),
    };
    const sub_f: f32 = @floatFromInt(sub);
    const bend = try secondDerivatives(arena, path);
    for (0..station_count) |s| {
        const i = @min(s / sub, n - 2);
        const t = @as(f32, @floatFromInt(s - i * sub)) / sub_f;
        result.pos[s] = splinePoint(path[i], path[i + 1], bend[i], bend[i + 1], t);
        result.side[s] = vec.normalizeOr(vec.lerp(side[i], side[i + 1], t), side[i]);
    }
    // Make the frame orthogonal: the face normal is perpendicular to the
    // path, and the width direction to both.
    for (0..station_count) |s| {
        const before = result.pos[if (s > 0) s - 1 else s];
        const after = result.pos[if (s + 1 < station_count) s + 1 else s];
        const tangent = vec.normalizeOr(vec.sub(after, before), .{ 1, 0, 0 });
        const normal = vec.normalizeOr(vec.cross(tangent, result.side[s]), .{ 0, 0, 1 });
        result.normal[s] = normal;
        result.side[s] = vec.normalizeOr(vec.cross(normal, tangent), result.side[s]);
    }

    const half_step = 0.5 / sub_f;
    for (result.segments, 0..) |*segment, s| {
        const s0 = @as(f32, @floatFromInt(s)) / sub_f;
        const s1 = @as(f32, @floatFromInt(s + 1)) / sub_f;
        const mid = s0 + half_step;
        const r: usize = @min(@as(usize, @intFromFloat(@floor(mid + 0.5))), n - 1);
        segment.* = .{ .ss = ss[r], .residue = r, .run = run_start[r], .w0 = 0, .w1 = 0, .in_arrow = false };
        switch (ss[r]) {
            .coil => {},
            .helix => {
                segment.w0 = params.helix_half_width;
                segment.w1 = params.helix_half_width;
            },
            .strand => {
                const end = @min(@as(f32, @floatFromInt(run_end[r])) + 0.5, @as(f32, @floatFromInt(n - 1)));
                const start = @max(@as(f32, @floatFromInt(run_start[r])) - 0.5, 0);
                const arrow_start = @max(end - 1.0, start);
                if (mid > arrow_start) {
                    const span = end - arrow_start;
                    segment.in_arrow = true;
                    segment.w0 = params.arrow_half_width * (end - s0) / span;
                    segment.w1 = params.arrow_half_width * @max(end - s1, 0) / span;
                } else {
                    segment.w0 = params.strand_half_width;
                    segment.w1 = params.strand_half_width;
                }
            },
        }
    }
    return result;
}

test "trace gives a strand an arrowhead that ends in a point" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    var points: [6]Vec3 = undefined;
    var guides: [6]?Vec3 = undefined;
    var ss: [6]Ss = undefined;
    for (0..6) |i| {
        const x: f32 = @floatFromInt(i);
        points[i] = .{ 3.3 * x, 0, 0 };
        guides[i] = .{ 3.3 * x, if (i % 2 == 0) 1.2 else -1.2, 0 };
        ss[i] = .strand;
    }
    const path = try trace(arena_state.allocator(), &points, &guides, &ss, .{});
    try std.testing.expectEqual(@as(usize, 31), path.pos.len);
    const last = path.segments[path.segments.len - 1];
    try std.testing.expect(last.in_arrow);
    try std.testing.expectApproxEqAbs(@as(f32, 0), last.w1, 1e-5);
    try std.testing.expect(!path.segments[0].in_arrow);
    // Frames are orthonormal.
    for (path.side, path.normal) |d, m| {
        try std.testing.expectApproxEqAbs(@as(f32, 0), vec.dot(d, m), 1e-4);
    }
}

test "a helix is traced round, not as a polygon" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    // An ideal alpha helix about the z axis: 100 degrees and 1.5 A a residue.
    var points: [12]Vec3 = undefined;
    var guides: [12]?Vec3 = undefined;
    var ss: [12]Ss = undefined;
    for (0..12) |i| {
        const turn = std.math.degreesToRadians(100.0) * @as(f32, @floatFromInt(i));
        points[i] = .{ 2.3 * @cos(turn), 2.3 * @sin(turn), 1.5 * @as(f32, @floatFromInt(i)) };
        guides[i] = vec.add(points[i], .{ 0, 0, 1.2 });
        ss[i] = .helix;
    }
    const params: Params = .{};
    const path = try trace(arena_state.allocator(), &points, &guides, &ss, params);
    // Away from the ends the curve stays within 0.12 A of the helix's
    // radius; a Catmull-Rom spline cuts 0.39 A inside it between residues.
    const sub: usize = params.subdivisions;
    for (path.pos[2 * sub .. path.pos.len - 2 * sub]) |p| {
        try std.testing.expectApproxEqAbs(@as(f32, 2.3), @sqrt(p[0] * p[0] + p[1] * p[1]), 0.12);
    }
}

test "a closed piece has no corner where it meets itself, however short" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    for ([_]usize{ 5, 14 }) |n| {
        const points = try arena_state.allocator().alloc(Vec3, n + 1);
        const guides = try arena_state.allocator().alloc(?Vec3, n + 1);
        const ss = try arena_state.allocator().alloc(Ss, n + 1);
        @memset(guides, null);
        @memset(ss, .coil);
        const radius = 1.9 / @sin(std.math.pi / @as(f32, @floatFromInt(n)));
        for (points, 0..) |*point, i| {
            const turn = std.math.tau * @as(f32, @floatFromInt(i % n)) / @as(f32, @floatFromInt(n));
            point.* = .{ radius * @cos(turn), radius * @sin(turn), 0 };
        }
        const params: Params = .{ .closed = true };
        const path = try trace(arena_state.allocator(), points, guides, ss, params);
        const last = path.pos.len - 1;
        try std.testing.expectApproxEqAbs(@as(f32, 0), vec.distance(path.pos[0], path.pos[last]), 1e-4);
        // The turn over the seam is that over any other residue.
        const seam = vec.dot(vec.normalizeOr(vec.sub(path.pos[last], path.pos[last - 1]), .{ 1, 0, 0 }), vec.normalizeOr(vec.sub(path.pos[1], path.pos[0]), .{ 1, 0, 0 }));
        const mid = 2 * params.subdivisions;
        const other = vec.dot(vec.normalizeOr(vec.sub(path.pos[mid], path.pos[mid - 1]), .{ 1, 0, 0 }), vec.normalizeOr(vec.sub(path.pos[mid + 1], path.pos[mid]), .{ 1, 0, 0 }));
        try std.testing.expectApproxEqAbs(other, seam, 1e-3);
    }
}
