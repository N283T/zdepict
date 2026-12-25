//! Outlines of shapes that exist as pixels.
//!
//! A look that is made per pixel, such as the sticker's border, has no
//! geometry to write into an SVG. This turns a field of values into the
//! closed curves along which it crosses a level, by marching squares, and
//! thins them to the few points a smooth path needs (`simplify`), or fits
//! smooth curves to them (`fit`).
//!
//! Definitions:
//! - The field is sampled at pixel centres and is below every level
//!   outside the picture, so a shape that runs off the edge is closed
//!   along it.
//! - A loop keeps what is at or above the level on its left as it is seen
//!   on screen, y pointing down. Its `area` is therefore positive for the
//!   outside of a shape and negative for a hole in one.
//! - Points are in pixels: the centre of pixel (x, y) is (x + 0.5, y + 0.5).

const std = @import("std");

const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;

pub const Point = [2]f32;

pub const Loop = struct {
    points: []Point,
    area: f32,
};

const none = std.math.maxInt(u32);

/// The loops along which `field`, `width` by `height`, crosses `level`.
/// Everything returned is allocated from `arena`.
pub fn loops(arena: Allocator, field: []const f32, width: usize, height: usize, level: f32) Allocator.Error![]Loop {
    std.debug.assert(field.len == width * height);
    // Corners are the pixels and a ring of outside around them; cells lie
    // between four corners.
    const cells_w = width + 1;
    const cells_h = height + 1;
    const h_edges = cells_w * (cells_h + 1);
    const v_edges = (cells_w + 1) * cells_h;
    const next = try arena.alloc(u32, h_edges + v_edges);
    @memset(next, none);

    const Grid = struct {
        field: []const f32,
        width: usize,
        height: usize,
        cells_w: usize,
        h_edges: usize,

        /// Corner (x, y) of the padded grid.
        fn at(g: @This(), x: usize, y: usize) f32 {
            if (x == 0 or y == 0 or x > g.width or y > g.height) return -std.math.inf(f32);
            return g.field[(y - 1) * g.width + (x - 1)];
        }
        fn horizontal(g: @This(), x: usize, y: usize) u32 {
            return @intCast(y * g.cells_w + x);
        }
        fn vertical(g: @This(), x: usize, y: usize) u32 {
            return @intCast(g.h_edges + y * (g.cells_w + 1) + x);
        }
        /// Where the level is crossed between two corners `a` and `b`.
        fn cross(a: f32, b: f32, lvl: f32) f32 {
            if (std.math.isInf(a)) return if (b >= lvl) 0.5 else 1;
            if (std.math.isInf(b)) return if (a >= lvl) 0.5 else 0;
            const d = b - a;
            if (@abs(d) < 1e-12) return 0.5;
            return std.math.clamp((lvl - a) / d, 0, 1);
        }
        fn point(g: @This(), key: u32, lvl: f32) Point {
            if (key < g.h_edges) {
                const x = key % g.cells_w;
                const y = key / g.cells_w;
                const t = cross(g.at(x, y), g.at(x + 1, y), lvl);
                return .{ @as(f32, @floatFromInt(x)) + t - 0.5, @as(f32, @floatFromInt(y)) - 0.5 };
            }
            const k = key - g.h_edges;
            const x = k % (g.cells_w + 1);
            const y = k / (g.cells_w + 1);
            const t = cross(g.at(x, y), g.at(x, y + 1), lvl);
            return .{ @as(f32, @floatFromInt(x)) - 0.5, @as(f32, @floatFromInt(y)) + t - 0.5 };
        }
    };
    const grid: Grid = .{ .field = field, .width = width, .height = height, .cells_w = cells_w, .h_edges = h_edges };

    for (0..cells_h) |y| {
        for (0..cells_w) |x| {
            var case: u4 = 0;
            if (grid.at(x, y) >= level) case |= 1;
            if (grid.at(x + 1, y) >= level) case |= 2;
            if (grid.at(x + 1, y + 1) >= level) case |= 4;
            if (grid.at(x, y + 1) >= level) case |= 8;
            if (case == 0 or case == 15) continue;
            const top = grid.horizontal(x, y);
            const bottom = grid.horizontal(x, y + 1);
            const left = grid.vertical(x, y);
            const right = grid.vertical(x + 1, y);
            switch (case) {
                1 => next[left] = top,
                2 => next[top] = right,
                4 => next[right] = bottom,
                8 => next[bottom] = left,
                3 => next[left] = right,
                6 => next[top] = bottom,
                12 => next[right] = left,
                9 => next[bottom] = top,
                14 => next[top] = left,
                13 => next[right] = top,
                11 => next[bottom] = right,
                7 => next[left] = bottom,
                // Two corners that touch only at the cell's middle are two
                // shapes.
                5 => {
                    next[left] = top;
                    next[right] = bottom;
                },
                10 => {
                    next[top] = right;
                    next[bottom] = left;
                },
                0, 15 => unreachable,
            }
        }
    }

    var out: std.ArrayList(Loop) = .empty;
    var points: std.ArrayList(Point) = .empty;
    for (0..next.len) |start| {
        if (next[start] == none) continue;
        points.clearRetainingCapacity();
        var key: u32 = @intCast(start);
        while (next[key] != none) {
            try points.append(arena, grid.point(key, level));
            const following = next[key];
            next[key] = none;
            key = following;
        }
        if (points.items.len < 3) continue;
        try out.append(arena, .{ .points = try arena.dupe(Point, points.items), .area = areaOf(points.items) });
    }
    return out.items;
}

/// Positive when the loop runs with its inside on the left on screen.
fn areaOf(points: []const Point) f32 {
    var sum: f64 = 0;
    for (points, 0..) |p, i| {
        const q = points[(i + 1) % points.len];
        sum += @as(f64, p[0]) * q[1] - @as(f64, q[0]) * p[1];
    }
    // With y pointing down that is the negative of the usual sum.
    return @floatCast(-0.5 * sum);
}

fn distanceToSegment(p: Point, a: Point, b: Point) f32 {
    const abx = b[0] - a[0];
    const aby = b[1] - a[1];
    const len2 = abx * abx + aby * aby;
    const t = if (len2 > 0) std.math.clamp(((p[0] - a[0]) * abx + (p[1] - a[1]) * aby) / len2, 0, 1) else 0;
    const dx = p[0] - (a[0] + t * abx);
    const dy = p[1] - (a[1] + t * aby);
    return @sqrt(dx * dx + dy * dy);
}

/// The points of a closed loop that a path within `tolerance` of it needs
/// (Douglas-Peucker). The result is allocated from `arena`.
pub fn simplify(arena: Allocator, points: []const Point, tolerance: f32) Allocator.Error![]Point {
    const n = points.len;
    if (n <= 4) return arena.dupe(Point, points);
    const keep = try arena.alloc(bool, n);
    @memset(keep, false);
    // Two anchors: the first point and the one farthest from it.
    var far: usize = 0;
    var far_d: f32 = -1;
    for (points, 0..) |p, i| {
        const dx = p[0] - points[0][0];
        const dy = p[1] - points[0][1];
        const d = dx * dx + dy * dy;
        if (d > far_d) {
            far_d = d;
            far = i;
        }
    }
    keep[0] = true;
    keep[far] = true;
    var stack: std.ArrayList([2]usize) = .empty;
    // Spans run forwards; the second wraps to the first point at `n`.
    try stack.append(arena, .{ 0, far });
    try stack.append(arena, .{ far, n });
    while (stack.pop()) |span| {
        const a = points[span[0]];
        const b = points[span[1] % n];
        var worst: usize = span[0];
        var worst_d: f32 = tolerance;
        for (span[0] + 1..span[1]) |i| {
            const d = distanceToSegment(points[i], a, b);
            if (d > worst_d) {
                worst_d = d;
                worst = i;
            }
        }
        if (worst == span[0]) continue;
        keep[worst] = true;
        try stack.append(arena, .{ span[0], worst });
        try stack.append(arena, .{ worst, span[1] });
    }
    var out: std.ArrayList(Point) = .empty;
    for (points, keep) |p, kept| {
        if (kept) try out.append(arena, p);
    }
    return out.items;
}

/// Writes a closed loop as the commands of an SVG path, its corners
/// rounded over at most `rounding` of each side. Coordinates are multiplied
/// by `scale` and moved by `shift`.
pub fn writePath(w: *Writer, points: []const Point, scale: f32, shift: Point, rounding: f32) Writer.Error!void {
    const n = points.len;
    if (n < 3) return;
    for (0..n) |i| {
        const before = points[(i + n - 1) % n];
        const here = points[i];
        const after = points[(i + 1) % n];
        var cuts: [2]Point = undefined;
        for ([2]Point{ before, after }, &cuts) |other, *cut| {
            const dx = other[0] - here[0];
            const dy = other[1] - here[1];
            const len = @sqrt(dx * dx + dy * dy);
            const reach = if (len > 0) @min(0.5, rounding / (len * scale)) else 0;
            cut.* = .{ (here[0] + dx * reach) * scale + shift[0], (here[1] + dy * reach) * scale + shift[1] };
        }
        try w.print("{s}{d:.1} {d:.1}Q{d:.1} {d:.1} {d:.1} {d:.1}", .{
            if (i == 0) "M" else "L",
            cuts[0][0],
            cuts[0][1],
            here[0] * scale + shift[0],
            here[1] * scale + shift[1],
            cuts[1][0],
            cuts[1][1],
        });
    }
    try w.writeAll("Z");
}

/// A cubic Bezier curve from `p[0]` to `p[3]`.
pub const Cubic = struct {
    p: [4]Point,

    pub fn at(self: Cubic, t: f32) Point {
        const s = 1 - t;
        const b = [4]f32{ s * s * s, 3 * s * s * t, 3 * s * t * t, t * t * t };
        var out: Point = .{ 0, 0 };
        for (self.p, b) |p, f| {
            out[0] += p[0] * f;
            out[1] += p[1] * f;
        }
        return out;
    }
};

/// A closed loop as few cubic curves that stay within about `tolerance` of
/// its points (Schneider, "An algorithm for automatically fitting digitized
/// curves", Graphics Gems 1990). The loop is cut at its corners, which stay
/// sharp; elsewhere one curve runs on smoothly into the next. Expects the
/// points of `loops`, about one to a pixel. Allocated from `arena`.
pub fn fit(arena: Allocator, points: []const Point, tolerance: f32) Allocator.Error![]Cubic {
    var out: std.ArrayList(Cubic) = .empty;
    const n = points.len;
    if (n < 3) return out.items;
    var fitter: Fitter = .{ .arena = arena, .out = &out, .tolerance2 = tolerance * tolerance };
    const cuts = try cornersOf(arena, points);
    // Without a corner the loop starts anywhere, and has one direction there.
    const smooth = cuts.len == 0;
    const starts: []const usize = if (smooth) &.{0} else cuts;
    for (starts, 0..) |from, k| {
        const next = starts[(k + 1) % starts.len];
        const len = if (next > from) next - from else next + n - from;
        const span = try arena.alloc(Point, len + 1);
        for (span, 0..) |*p, i| p.* = points[(from + i) % n];
        const u = try arena.alloc(f32, span.len);
        var t0 = tangent(span, 0, 1);
        var t1 = tangent(span, span.len - 1, -1);
        if (smooth) {
            t0 = unit(.{ t0[0] - t1[0], t0[1] - t1[1] }) orelse t0;
            t1 = .{ -t0[0], -t0[1] };
        }
        try fitter.run(span, u, t0, t1, 0);
    }
    return out.items;
}

/// An open line as few cubic curves, as `fit` has it for a loop: cut where
/// it turns sharply, with its ends where they are.
pub fn fitOpen(arena: Allocator, points: []const Point, tolerance: f32) Allocator.Error![]Cubic {
    var out: std.ArrayList(Cubic) = .empty;
    const n = points.len;
    if (n < 2) return out.items;
    var fitter: Fitter = .{ .arena = arena, .out = &out, .tolerance2 = tolerance * tolerance };
    const u = try arena.alloc(f32, n);
    var from: usize = 0;
    for (try cornersOf(arena, points)) |cut| {
        // Around the ends the turn is that of the line closed up.
        if (cut < stretch or cut + stretch >= n) continue;
        try fitter.span(points[from .. cut + 1], u);
        from = cut;
    }
    try fitter.span(points[from..], u);
    return out.items;
}

/// How many points either side say which way a loop runs at a point.
const stretch = 4;

/// The points where a loop turns by more than about 50 degrees within a few
/// points, in order.
fn cornersOf(arena: Allocator, points: []const Point) Allocator.Error![]usize {
    var out: std.ArrayList(usize) = .empty;
    const n = points.len;
    if (n < 4 * stretch) return out.items;
    const turn = try arena.alloc(f32, n);
    for (turn, 0..) |*value, i| {
        const here = points[i];
        const a = points[(i + n - stretch) % n];
        const b = points[(i + stretch) % n];
        const back = unit(.{ here[0] - a[0], here[1] - a[1] });
        const on = unit(.{ b[0] - here[0], b[1] - here[1] });
        value.* = if (back == null or on == null) 0 else 1 - (back.?[0] * on.?[0] + back.?[1] * on.?[1]);
    }
    const least = 0.36;
    for (turn, 0..) |value, i| {
        if (value < least) continue;
        const sharpest = for (1..stretch + 1) |d| {
            // Of equals the first is the corner.
            if (turn[(i + d) % n] > value or turn[(i + n - d) % n] >= value) break false;
        } else true;
        if (sharpest) try out.append(arena, i);
    }
    return out.items;
}

fn unit(v: Point) ?Point {
    const len = @sqrt(v[0] * v[0] + v[1] * v[1]);
    return if (len > 1e-6) .{ v[0] / len, v[1] / len } else null;
}

/// The direction in which `points` leave point `i`, forwards (`step` 1) or
/// backwards (-1).
fn tangent(points: []const Point, i: usize, step: i32) Point {
    const last: i64 = @intCast(points.len - 1);
    var sum: Point = .{ 0, 0 };
    for (1..stretch + 1) |d| {
        const j: usize = @intCast(std.math.clamp(@as(i64, @intCast(i)) + step * @as(i64, @intCast(d)), 0, last));
        sum[0] += points[j][0] - points[i][0];
        sum[1] += points[j][1] - points[i][1];
    }
    return unit(sum) orelse .{ 1, 0 };
}

const Fitter = struct {
    arena: Allocator,
    out: *std.ArrayList(Cubic),
    tolerance2: f32,

    /// Appends curves along `points`, that leave both ends as they run
    /// there. `u` is scratch at least as long.
    fn span(self: *Fitter, points: []const Point, u: []f32) Allocator.Error!void {
        return self.run(points, u[0..points.len], tangent(points, 0, 1), tangent(points, points.len - 1, -1), 0);
    }

    /// Appends curves along `points`, that leave the first in the
    /// direction `t0` and the last in `t1`. `u` is scratch as long.
    fn run(self: *Fitter, points: []const Point, u: []f32, t0: Point, t1: Point, depth: u32) Allocator.Error!void {
        const n = points.len;
        const first = points[0];
        const last = points[n - 1];
        if (n <= 3 or depth > 40) {
            const third = distance(first, last) / 3;
            return self.out.append(self.arena, .{ .p = .{ first, along(first, t0, third), along(last, t1, third), last } });
        }
        // Each point's place on the curve, first by the length up to it.
        u[0] = 0;
        for (1..n) |i| u[i] = u[i - 1] + distance(points[i], points[i - 1]);
        const length = u[n - 1];
        if (length <= 0) return;
        for (u[1..]) |*value| value.* /= length;

        var worst: usize = n / 2;
        for (0..5) |_| {
            const curve = solve(points, u, t0, t1);
            var most: f32 = 0;
            for (points[1 .. n - 1], u[1 .. n - 1], 1..) |p, t, i| {
                const q = curve.at(t);
                const d = (q[0] - p[0]) * (q[0] - p[0]) + (q[1] - p[1]) * (q[1] - p[1]);
                if (d > most) {
                    most = d;
                    worst = i;
                }
            }
            if (most <= self.tolerance2) return self.out.append(self.arena, curve);
            if (most > 16 * self.tolerance2) break;
            for (points, u) |p, *t| t.* = nearer(curve, p, t.*);
        }
        worst = std.math.clamp(worst, 1, n - 2);
        const before = tangent(points, worst, -1);
        const after = tangent(points, worst, 1);
        const through = unit(.{ after[0] - before[0], after[1] - before[1] }) orelse after;
        try self.run(points[0 .. worst + 1], u[0 .. worst + 1], t0, .{ -through[0], -through[1] }, depth + 1);
        try self.run(points[worst..], u[worst..], through, t1, depth + 1);
    }

    fn distance(a: Point, b: Point) f32 {
        return std.math.hypot(a[0] - b[0], a[1] - b[1]);
    }

    fn along(p: Point, t: Point, by: f32) Point {
        return .{ p[0] + t[0] * by, p[1] + t[1] * by };
    }

    /// The curve with the given ends and directions nearest to `points` at
    /// the places `u`, by least squares.
    fn solve(points: []const Point, u: []const f32, t0: Point, t1: Point) Cubic {
        const first = points[0];
        const last = points[points.len - 1];
        var c00: f32 = 0;
        var c01: f32 = 0;
        var c11: f32 = 0;
        var x0: f32 = 0;
        var x1: f32 = 0;
        for (points, u) |p, t| {
            const s = 1 - t;
            const b1 = 3 * s * s * t;
            const b2 = 3 * s * t * t;
            const start = s * s * s + b1;
            const end = t * t * t + b2;
            const rest: Point = .{ p[0] - first[0] * start - last[0] * end, p[1] - first[1] * start - last[1] * end };
            c00 += b1 * b1;
            c01 += b1 * b2 * (t0[0] * t1[0] + t0[1] * t1[1]);
            c11 += b2 * b2;
            x0 += b1 * (t0[0] * rest[0] + t0[1] * rest[1]);
            x1 += b2 * (t1[0] * rest[0] + t1[1] * rest[1]);
        }
        const chord = distance(first, last);
        const det = c00 * c11 - c01 * c01;
        var a0: f32 = 0;
        var a1: f32 = 0;
        if (@abs(det) > 1e-9) {
            a0 = (x0 * c11 - x1 * c01) / det;
            a1 = (c00 * x1 - c01 * x0) / det;
        }
        // Handles that run backwards or far past the other end make loops.
        var length: f32 = 0;
        for (points[1..], points[0 .. points.len - 1]) |p, q| length += distance(p, q);
        const least = 1e-3 * length;
        if (a0 < least or a1 < least or a0 > length or a1 > length) {
            a0 = @max(chord, 0.3 * length) / 3;
            a1 = a0;
        }
        return .{ .p = .{ first, along(first, t0, a0), along(last, t1, a1), last } };
    }

    /// A place on `curve` nearer to `p` than `t` is (one step of Newton's).
    fn nearer(curve: Cubic, p: Point, t: f32) f32 {
        const s = 1 - t;
        var above: f32 = 0;
        var below: f32 = 0;
        const q = curve.at(t);
        for (0..2) |k| {
            const c = [4]f32{ curve.p[0][k], curve.p[1][k], curve.p[2][k], curve.p[3][k] };
            const d1 = 3 * (s * s * (c[1] - c[0]) + 2 * s * t * (c[2] - c[1]) + t * t * (c[3] - c[2]));
            const d2 = 6 * (s * (c[2] - 2 * c[1] + c[0]) + t * (c[3] - 2 * c[2] + c[1]));
            above += (q[k] - p[k]) * d1;
            below += d1 * d1 + (q[k] - p[k]) * d2;
        }
        return if (@abs(below) < 1e-9) t else std.math.clamp(t - above / below, 0, 1);
    }
};

/// Writes a closed loop of curves as the commands of an SVG path, in
/// hundredths of a pixel and each point relative to where the curve starts.
/// Coordinates are multiplied by `scale` and rounded to `grain` hundredths.
pub fn writeCurves(w: *Writer, curves: []const Cubic, scale: f32, grain: i32) Writer.Error!void {
    if (curves.len == 0) return;
    try writeOpenCurves(w, curves, scale, grain);
    try w.writeByte('z');
}

/// The same for a line whose ends do not meet.
pub fn writeOpenCurves(w: *Writer, curves: []const Cubic, scale: f32, grain: i32) Writer.Error!void {
    if (curves.len == 0) return;
    var pen = hundredths(curves[0].p[0], scale, grain);
    try w.writeByte('M');
    try writeHundredths(w, pen[0], true);
    try writeHundredths(w, pen[1], false);
    for (curves, 0..) |curve, i| {
        if (i == 0) try w.writeByte('c');
        for (curve.p[1..], 0..) |p, k| {
            const to = hundredths(p, scale, grain);
            try writeHundredths(w, to[0] - pen[0], i == 0 and k == 0);
            try writeHundredths(w, to[1] - pen[1], false);
            if (k == 2) pen = to;
        }
    }
}

/// Writes a circle as two arcs, turning the way the loops of `loops` do
/// around a shape, so that both can overlap in one path.
pub fn writeCircle(w: *Writer, centre: Point, radius: f32) Writer.Error!void {
    const r: i32 = @intFromFloat(@round(radius * 100));
    const from = hundredths(.{ centre[0] - radius, centre[1] }, 1, 1);
    try w.writeByte('M');
    try writeHundredths(w, from[0], true);
    try writeHundredths(w, from[1], false);
    for ([2]i32{ 2 * r, -2 * r }) |across| {
        try w.writeByte('a');
        try writeHundredths(w, r, true);
        try writeHundredths(w, r, false);
        try w.writeAll(" 0 0 0");
        try writeHundredths(w, across, false);
        try w.writeAll(" 0");
    }
    try w.writeByte('z');
}

fn hundredths(p: Point, scale: f32, grain: i32) [2]i32 {
    const units = 100 * scale / @as(f32, @floatFromInt(grain));
    return .{ @as(i32, @intFromFloat(@round(p[0] * units))) * grain, @as(i32, @intFromFloat(@round(p[1] * units))) * grain };
}

/// A number of hundredths, as short as SVG allows: no leading or trailing
/// zero, and a space before it only where no minus parts it from the last.
fn writeHundredths(w: *Writer, value: i32, first: bool) Writer.Error!void {
    if (value < 0) try w.writeByte('-') else if (!first) try w.writeByte(' ');
    const size = @abs(value);
    const whole = size / 100;
    const part = size % 100;
    if (whole > 0 or part == 0) try w.print("{d}", .{whole});
    if (part == 0) return;
    if (part % 10 == 0) try w.print(".{d}", .{part / 10}) else try w.print(".{d:0>2}", .{part});
}

/// A light blur in place, a 1-2-1 kernel each way `passes` times, that
/// rounds the steps of a pixel mask. `scratch` is as long as `field`.
pub fn soften(field: []f32, scratch: []f32, width: usize, height: usize, passes: usize) void {
    for (0..passes) |_| {
        for (0..height) |y| {
            const row = field[y * width ..][0..width];
            const out = scratch[y * width ..][0..width];
            for (0..width) |x| {
                const l = row[if (x > 0) x - 1 else x];
                const r = row[if (x + 1 < width) x + 1 else x];
                out[x] = 0.25 * (l + 2 * row[x] + r);
            }
        }
        for (0..height) |y| {
            const up = scratch[(if (y > 0) y - 1 else y) * width ..][0..width];
            const mid = scratch[y * width ..][0..width];
            const down = scratch[(if (y + 1 < height) y + 1 else y) * width ..][0..width];
            for (field[y * width ..][0..width], up, mid, down) |*o, a, b, c| o.* = 0.25 * (a + 2 * b + c);
        }
    }
}

test "a filled square is one loop of its own area, a hole is a second" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var field: [10 * 10]f32 = @splat(0);
    for (2..8) |y| {
        for (2..8) |x| field[y * 10 + x] = 1;
    }
    {
        const found = try loops(arena, &field, 10, 10, 0.5);
        try std.testing.expectEqual(@as(usize, 1), found.len);
        // Six pixels a side: the level is crossed half a pixel out of the
        // centres of the outermost ones, bar the corners it cuts.
        try std.testing.expectApproxEqAbs(@as(f32, 35.5), found[0].area, 0.01);
        const few = try simplify(arena, found[0].points, 0.1);
        try std.testing.expectEqual(@as(usize, 8), few.len);
    }
    field[4 * 10 + 4] = 0;
    field[4 * 10 + 5] = 0;
    {
        const found = try loops(arena, &field, 10, 10, 0.5);
        try std.testing.expectEqual(@as(usize, 2), found.len);
        var holes: usize = 0;
        for (found) |loop| {
            if (loop.area < 0) holes += 1;
        }
        try std.testing.expectEqual(@as(usize, 1), holes);
    }
}

test "a shape that fills the picture is closed along its edge" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const field: [4 * 3]f32 = @splat(1);
    const found = try loops(arena_state.allocator(), &field, 4, 3, 0.5);
    try std.testing.expectEqual(@as(usize, 1), found.len);
    try std.testing.expect(found[0].area > 11);
}

test "a disc is fitted by few curves, and a square keeps its corners" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const n = 80;
    const field = try arena.alloc(f32, n * n);
    for (field, 0..) |*value, i| {
        const x = @as(f32, @floatFromInt(i % n)) + 0.5 - 40;
        const y = @as(f32, @floatFromInt(i / n)) + 0.5 - 40;
        value.* = if (x * x + y * y < 30 * 30) 1 else 0;
    }
    soften(field, try arena.alloc(f32, field.len), n, n, 2);
    {
        const found = try loops(arena, field, n, n, 0.5);
        try std.testing.expectEqual(@as(usize, 1), found.len);
        const curves = try fit(arena, found[0].points, 0.5);
        try std.testing.expect(curves.len <= 10);
        for (curves, 0..) |curve, i| {
            for ([_]f32{ 0, 0.25, 0.5, 0.75 }) |t| {
                const p = curve.at(t);
                try std.testing.expectApproxEqAbs(@as(f32, 30), std.math.hypot(p[0] - 40, p[1] - 40), 0.8);
            }
            try std.testing.expectEqual(curve.p[3], curves[(i + 1) % curves.len].p[0]);
        }
    }
    for (field, 0..) |*value, i| value.* = if (i % n >= 20 and i % n < 60 and i / n >= 20 and i / n < 60) 1 else 0;
    const found = try loops(arena, field, n, n, 0.5);
    const curves = try fit(arena, found[0].points, 0.5);
    try std.testing.expect(curves.len >= 4 and curves.len <= 8);
}

test "curves are written short and close where they began" {
    var buffer: [128]u8 = undefined;
    var w: Writer = .fixed(&buffer);
    const a: Cubic = .{ .p = .{ .{ 1, 2 }, .{ 1.5, 2 }, .{ 2, 2.25 }, .{ 2, 3 } } };
    const b: Cubic = .{ .p = .{ .{ 2, 3 }, .{ 2, 2 }, .{ 1.1, 2 }, .{ 1, 2 } } };
    try writeCurves(&w, &.{ a, b }, 1, 1);
    try std.testing.expectEqualStrings("M1 2c.5 0 1 .25 1 1 0-1-.9-1-1-1z", w.buffered());
}

test "a circle turns the way a loop around a shape does" {
    // In one path with the traced shapes, so that they add up.
    var buffer: [128]u8 = undefined;
    var w: Writer = .fixed(&buffer);
    try writeCircle(&w, .{ 3, 2 }, 1);
    try std.testing.expectEqualStrings("M2 2a1 1 0 0 0 2 0a1 1 0 0 0-2 0z", w.buffered());
}
