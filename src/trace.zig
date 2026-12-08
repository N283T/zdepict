//! Outlines of shapes that exist as pixels.
//!
//! A look that is made per pixel, such as the sticker's border, has no
//! geometry to write into an SVG. This turns a field of values into the
//! closed curves along which it crosses a level, by marching squares, and
//! thins them to the few points a smooth path needs.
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
