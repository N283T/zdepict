//! The SVG painter.
//!
//! Primitives are painted far to near (painter's algorithm); each one covers
//! what lies behind it. A coil is drawn as an ink-coloured line under a
//! slightly narrower coloured one, which gives it an outline and a gap where
//! it crosses something further away. Primitives that continue each other
//! and share a colour are written as one path where the paint order allows
//! it (see `Plan`), which keeps the file small and the outlines unbroken.
//!
//! Output is deterministic: the same scene and options give the same bytes.

const std = @import("std");
const scene_mod = @import("scene.zig");
const trace = @import("trace.zig");

const Allocator = std.mem.Allocator;
const Prim = scene_mod.Prim;
const Rgb = scene_mod.Rgb;
const style = @import("style.zig");
const paint = @import("paint.zig");
const raster = @import("raster.zig");
const outlines = @import("outline.zig");
const Writer = std.Io.Writer;

pub const Edge = outlines.Edge;

pub const Options = struct {
    width: u32 = 800,
    height: u32 = 600,
    /// Empty margin on every side, in pixels.
    margin: f32 = 16,
    /// `null` leaves the background transparent.
    background: ?Rgb = null,
    /// The border of a sticker, as closed loops in pixels: drawn white
    /// behind everything, over its shadow when there is one.
    border: []const []const trace.Point = &.{},
    shadow: bool = true,
    /// Where each chain or group meets another or the background, as
    /// closed loops in pixels: drawn over everything in the heavier weight
    /// of line, while the lines within a chain take the lighter one (see
    /// `paint.outer_weight`). Without them every line has one weight.
    edges: []const Edge = &.{},
    /// Pixels per Angstrom, in place of the scale that fits the picture.
    scale: ?f32 = null,
    /// Pixels to the inch: the picture's width and height are then given
    /// in millimetres, for it to be printed at its size.
    dpi: ?f32 = null,
};

/// Opens an SVG of `width` by `height` pixels, which is that many
/// millimetres wide and high at `dpi` where it is given.
pub fn writeOpen(w: *Writer, width: u32, height: u32, dpi: ?f32) Writer.Error!void {
    try w.print("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 {d} {d}\" ", .{ width, height });
    if (dpi) |given| {
        const mm = 25.4 / given;
        try w.print("width=\"{d:.2}mm\" height=\"{d:.2}mm\">\n", .{ @as(f32, @floatFromInt(width)) * mm, @as(f32, @floatFromInt(height)) * mm });
    } else try w.print("width=\"{d}\" height=\"{d}\">\n", .{ width, height });
}

pub const Transform = struct {
    scale: f32,
    cx: f32,
    cy: f32,
    half_w: f32,
    half_h: f32,

    pub fn x(self: Transform, v: f32) f32 {
        return (v - self.cx) * self.scale + self.half_w;
    }

    pub fn y(self: Transform, v: f32) f32 {
        return self.half_h - (v - self.cy) * self.scale;
    }
};

fn farToNear(_: void, a: Prim, b: Prim) bool {
    if (a.z != b.z) return a.z < b.z;
    if (a.strip != b.strip) return a.strip < b.strip;
    return a.index < b.index;
}

/// Where the view plane lands in the picture.
pub fn transformOf(scene: *const scene_mod.Scene, options: Options) Transform {
    const width: f32 = @floatFromInt(options.width);
    const height: f32 = @floatFromInt(options.height);
    const extent_x = @max(scene.max[0] - scene.min[0], 1e-3);
    const extent_y = @max(scene.max[1] - scene.min[1], 1e-3);
    const room_x = @max(width - 2 * options.margin, 1);
    const room_y = @max(height - 2 * options.margin, 1);
    return .{
        .scale = options.scale orelse @min(room_x / extent_x, room_y / extent_y),
        .cx = 0.5 * (scene.min[0] + scene.max[0]),
        .cy = 0.5 * (scene.min[1] + scene.max[1]),
        .half_w = 0.5 * width,
        .half_h = 0.5 * height,
    };
}

/// The width of the lines, in pixels, of a picture drawn at `t`.
pub fn lineOf(t: Transform) f32 {
    return std.math.clamp(t.scale * 0.14, 0.5, 1.5);
}

/// Where each body of `scene` (see `scene.Prim.body`) meets another or the
/// background, as `write` will draw the scene with `options`: its shapes
/// painted far to near into ids, `outline.samples` to the pixel, and
/// traced. Loops are in pixels; all is allocated from `arena`.
pub fn edgesOf(arena: Allocator, scene: *const scene_mod.Scene, options: Options) Allocator.Error![]const Edge {
    const t = transformOf(scene, options);
    const n: f32 = @floatFromInt(outlines.samples);
    const outline = lineOf(t) * paint.inner_weight;
    var target = try raster.Target.init(arena, options.width * outlines.samples, options.height * outlines.samples);
    const order = try arena.dupe(Prim, scene.prims);
    std.mem.sort(Prim, order, {}, farToNear);
    var fill: Fill = .{ .target = &target };
    for (order) |prim| {
        fill.prim = prim;
        const p = prim.points;
        const at = struct {
            fn f(tt: Transform, k: f32, v: [2]f32) [2]f32 {
                return .{ tt.x(v[0]) * k, tt.y(v[1]) * k };
            }
        }.f;
        switch (prim.kind) {
            .ink => {},
            .ribbon, .face => {
                const c = around(p);
                const q = [4][2]f32{ at(t, n, c[0]), at(t, n, c[1]), at(t, n, c[2]), at(t, n, c[3]) };
                fill.triangle(q[0], q[1], q[2]);
                fill.triangle(q[0], q[2], q[3]);
            },
            // A tube's ink is drawn `outline` wider than it on each side.
            .tube => fill.capsule(at(t, n, p[0]), at(t, n, p[1]), (0.5 * prim.size * t.scale + outline) * n),
            .ball => fill.capsule(at(t, n, p[0]), at(t, n, p[0]), (@max(prim.size * t.scale, 0.8) + 0.5 * outline) * n),
        }
    }
    const edges = try outlines.edges(arena, &target);
    for (edges) |edge| {
        for (edge.loops) |loop| {
            for (@constCast(loop)) |*point| point.* = .{ point[0] / n, point[1] / n };
        }
    }
    return edges;
}

/// Paints shapes into a target's ids, each over what came before, with
/// the depth and colour `outline.edges` orders and inks bodies by.
const Fill = struct {
    target: *raster.Target,
    prim: Prim = undefined,

    fn set(self: *Fill, x: usize, y: usize) void {
        const i = y * self.target.width + x;
        self.target.id[i] = self.prim.body;
        self.target.depth[i] = self.prim.z;
        self.target.albedo[i] = self.prim.color;
    }

    fn range(lo: f32, hi: f32, limit: usize) ?[2]usize {
        const first = @max(@floor(lo), 0);
        const last = @min(@ceil(hi), @as(f32, @floatFromInt(limit)) - 1);
        if (!(first <= last)) return null;
        return .{ @intFromFloat(first), @intFromFloat(last) };
    }

    fn triangle(self: *Fill, a: [2]f32, b: [2]f32, c: [2]f32) void {
        const area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
        if (area == 0) return;
        const xs = range(@min(a[0], b[0], c[0]), @max(a[0], b[0], c[0]), self.target.width) orelse return;
        const ys = range(@min(a[1], b[1], c[1]), @max(a[1], b[1], c[1]), self.target.height) orelse return;
        for (ys[0]..ys[1] + 1) |y| {
            const py = @as(f32, @floatFromInt(y)) + 0.5;
            for (xs[0]..xs[1] + 1) |x| {
                const px = @as(f32, @floatFromInt(x)) + 0.5;
                const w0 = (b[0] - a[0]) * (py - a[1]) - (b[1] - a[1]) * (px - a[0]);
                const w1 = (c[0] - b[0]) * (py - b[1]) - (c[1] - b[1]) * (px - b[0]);
                const w2 = (a[0] - c[0]) * (py - c[1]) - (a[1] - c[1]) * (px - c[0]);
                const inside = if (area > 0) w0 >= 0 and w1 >= 0 and w2 >= 0 else w0 <= 0 and w1 <= 0 and w2 <= 0;
                if (inside) self.set(x, y);
            }
        }
    }

    /// The points within `r` of the segment from `a` to `b`.
    fn capsule(self: *Fill, a: [2]f32, b: [2]f32, r: f32) void {
        const xs = range(@min(a[0], b[0]) - r, @max(a[0], b[0]) + r, self.target.width) orelse return;
        const ys = range(@min(a[1], b[1]) - r, @max(a[1], b[1]) + r, self.target.height) orelse return;
        const d = [2]f32{ b[0] - a[0], b[1] - a[1] };
        const len2 = d[0] * d[0] + d[1] * d[1];
        for (ys[0]..ys[1] + 1) |y| {
            const py = @as(f32, @floatFromInt(y)) + 0.5;
            for (xs[0]..xs[1] + 1) |x| {
                const px = @as(f32, @floatFromInt(x)) + 0.5;
                const u = if (len2 > 0) std.math.clamp(((px - a[0]) * d[0] + (py - a[1]) * d[1]) / len2, 0, 1) else 0;
                const ex = px - (a[0] + u * d[0]);
                const ey = py - (a[1] + u * d[1]);
                if (ex * ex + ey * ey <= r * r) self.set(x, y);
            }
        }
    }
};

/// Sorts `scene.prims` in place and writes the picture.
pub fn write(gpa: Allocator, w: *Writer, scene: *scene_mod.Scene, options: Options) (Allocator.Error || Writer.Error)!void {
    const t = transformOf(scene, options);
    const line = lineOf(t);
    const outline = if (options.edges.len > 0) line * paint.inner_weight else line;

    try writeOpen(w, options.width, options.height, options.dpi);
    try w.print(
        "<style>.e,.h,.t{{fill:none}}.e,.b,.t{{stroke-linecap:round;stroke-linejoin:round}}" ++
            ".e,.b{{stroke-width:{d:.2}}}.f{{stroke-width:.6;stroke-linejoin:round}}.h{{stroke-linejoin:round}}</style>\n",
        .{outline},
    );
    // A class for each colour the faces of a surface have.
    var face_classes: std.AutoHashMapUnmanaged(Rgb, u32) = .empty;
    defer face_classes.deinit(gpa);
    for (scene.prims) |prim| {
        if (prim.kind != .face) continue;
        const entry = try face_classes.getOrPut(gpa, prim.color);
        if (entry.found_existing) continue;
        entry.value_ptr.* = face_classes.count() - 1;
        if (entry.value_ptr.* == 0) try w.writeAll("<style>[class^=c]{stroke-width:.6;stroke-linejoin:round}");
        try w.print(".c{d}{{fill:{f};stroke:{f}}}", .{ entry.value_ptr.*, hex(prim.color), hex(prim.color) });
    }
    if (face_classes.count() > 0) try w.writeAll("</style>\n");
    if (options.background) |bg| {
        try w.print("<rect width=\"100%\" height=\"100%\" fill=\"{f}\"/>\n", .{hex(bg)});
    }
    if (options.border.len > 0) {
        // A filter would blur the shadow, but few programs that place an
        // SVG on a slide draw filters: it is a second, darker copy.
        const passes: []const []const u8 = if (options.shadow) &.{ "shadow", "paper" } else &.{"paper"};
        for (passes) |pass| {
            if (pass[0] == 's') {
                const w_f: f32 = @floatFromInt(options.width);
                try w.print("<path fill=\"#000\" fill-opacity=\".2\" transform=\"translate({d:.1} {d:.1})\" d=\"", .{ 0.005 * w_f, 0.009 * w_f });
            } else try w.writeAll("<path fill=\"#fff\" d=\"");
            for (options.border) |loop| try trace.writePath(w, loop, 1, .{ 0, 0 }, 4);
            try w.writeAll("\"/>\n");
        }
    }

    var points: std.ArrayList([2]f32) = .empty;
    defer points.deinit(gpa);
    var members: std.ArrayList(Prim) = .empty;
    defer members.deinit(gpa);

    var plan = try Plan.build(gpa, scene.prims, outline / t.scale);
    defer plan.deinit(gpa);

    // Faces and ink lines come by the thousand: those of one colour that
    // follow each other share a path, and a face's colour is a class.
    var open: ?Prim = null;
    for (plan.runs.items) |planned| {
        members.clearRetainingCapacity();
        var at: u32 = planned.head;
        while (at != none) : (at = plan.next[at]) try members.append(gpa, scene.prims[at]);
        const run = members.items;
        const first = run[0];
        if (open) |last| {
            const goes_on = first.kind == last.kind and std.mem.eql(u8, &first.color, &last.color);
            if (!goes_on) {
                try w.writeAll("\"/>\n");
                open = null;
            }
        }
        if (first.kind == .face) {
            if (open == null) try w.print("<path class=\"c{d}\" d=\"", .{face_classes.get(first.color).?});
            open = first;
            try writePolyline(w, t, first.points[0..4]);
            try w.writeAll("Z");
            continue;
        }
        if (first.kind == .ink) {
            if (open == null) try w.print("<path class=\"e\" stroke=\"{f}\" d=\"", .{hex(first.color)});
            open = first;
            try writePolyline(w, t, first.points[0..2]);
            continue;
        }
        switch (first.kind) {
            .face => unreachable,
            .ribbon => try writeRibbon(gpa, w, t, run, &points),
            .tube => try writeTube(gpa, w, t, run, &points, outline, scene.prims, &plan),
            .ink => unreachable,
            .ball => try w.print(
                "<circle class=\"b\" cx=\"{d:.1}\" cy=\"{d:.1}\" r=\"{d:.1}\" fill=\"{f}\" stroke=\"{f}\"/>\n",
                .{ t.x(first.points[0][0]), t.y(first.points[0][1]), @max(first.size * t.scale, 0.8), hex(first.color), hex(first.ink) },
            ),
        }
    }
    if (open != null) try w.writeAll("\"/>\n");
    if (options.edges.len > 0) {
        // One group, for an editor to select, recolour or drop.
        try w.print("<g id=\"edges\" fill=\"none\" stroke-linejoin=\"round\" stroke-width=\"{d:.2}\">\n", .{line * paint.outer_weight});
        for (options.edges) |edge| {
            try w.print("<path stroke=\"{f}\" d=\"", .{hex(edge.ink)});
            for (edge.loops) |loop| try trace.writePath(w, loop, 1, .{ 0, 0 }, 2.5);
            try w.writeAll("\"/>\n");
        }
        try w.writeAll("</g>\n");
    }
    try w.writeAll("</svg>\n");
}

const none = std.math.maxInt(u32);

const Box = struct {
    min: [2]f32,
    max: [2]f32,

    fn of(prim: Prim, pad: f32) Box {
        const count: usize = switch (prim.kind) {
            .ribbon, .face => 4,
            .tube, .ink => 2,
            .ball => 1,
        };
        const grow = pad + switch (prim.kind) {
            .ribbon, .ink, .face => 0,
            .tube => 0.5 * prim.size,
            .ball => prim.size,
        };
        var box: Box = .{ .min = prim.points[0], .max = prim.points[0] };
        for (prim.points[1..count]) |p| {
            for (0..2) |k| {
                box.min[k] = @min(box.min[k], p[k]);
                box.max[k] = @max(box.max[k], p[k]);
            }
        }
        for (0..2) |k| {
            box.min[k] -= grow;
            box.max[k] += grow;
        }
        return box;
    }

    fn overlaps(a: Box, b: Box) bool {
        return a.min[0] <= b.max[0] and b.min[0] <= a.max[0] and a.min[1] <= b.max[1] and b.min[1] <= a.max[1];
    }

    fn include(self: *Box, other: Box) void {
        for (0..2) |k| {
            self.min[k] = @min(self.min[k], other.min[k]);
            self.max[k] = @max(self.max[k], other.max[k]);
        }
    }
};

/// The paint order, as runs of primitives that are written as one path.
///
/// Sorting by depth alone scatters a strip across the order, because
/// primitives elsewhere in the picture fall between its segments. Paint order
/// only matters between primitives that overlap on the page, so a primitive
/// joins the run its strip neighbour ends when nothing painted after that run
/// touches it. Overlap is tested on bounding boxes, which can only refuse a
/// legal merge, never allow a wrong one.
const Plan = struct {
    const Run = struct {
        head: u32,
        tail: u32,
        box: Box,
        step: i8 = 0,
    };

    /// How many later runs a merge may look past before giving up.
    const lookback = 4096;

    runs: std.ArrayList(Run) = .empty,
    /// Next primitive of the same run, or `none`.
    next: []u32 = &.{},
    /// Where each tube segment is, by (strip, index).
    tubes: std.AutoHashMapUnmanaged(u64, u32) = .empty,

    fn deinit(self: *Plan, gpa: Allocator) void {
        self.runs.deinit(gpa);
        self.tubes.deinit(gpa);
        gpa.free(self.next);
    }

    fn key(strip: u32, index: i64) u64 {
        return (@as(u64, strip) << 32) | @as(u32, @intCast(index));
    }

    fn build(gpa: Allocator, prims: []Prim, pad: f32) Allocator.Error!Plan {
        std.mem.sort(Prim, prims, {}, farToNear);

        var plan: Plan = .{};
        errdefer plan.deinit(gpa);
        plan.next = try gpa.alloc(u32, prims.len);
        @memset(plan.next, none);
        const boxes = try gpa.alloc(Box, prims.len);
        defer gpa.free(boxes);
        // Run that currently ends at a given (strip, index).
        var tails: std.AutoHashMapUnmanaged(u64, u32) = .empty;
        defer tails.deinit(gpa);

        for (prims, 0..) |prim, i| {
            const box = Box.of(prim, pad);
            boxes[i] = box;
            if (prim.kind == .tube) try plan.tubes.put(gpa, key(prim.strip, prim.index), @intCast(i));
            const mergeable = prim.kind == .ribbon or prim.kind == .tube;

            var joined = false;
            if (mergeable) {
                for ([_]i8{ 1, -1 }) |step| {
                    const neighbour = @as(i64, prim.index) - step;
                    if (neighbour < 0) continue;
                    const run_index = tails.get(key(prim.strip, neighbour)) orelse continue;
                    const run = &plan.runs.items[run_index];
                    if (run.step != 0 and run.step != step) continue;
                    const tail = prims[run.tail];
                    if (tail.kind != prim.kind or tail.size != prim.size) continue;
                    if (!std.mem.eql(u8, &tail.color, &prim.color) or !std.mem.eql(u8, &tail.ink, &prim.ink)) continue;
                    // A ribbon that turns over is another run from there: in
                    // one path its two sides would cancel where they overlap,
                    // and leave a hole.
                    if (prim.kind == .ribbon and (twisted(tail.points) or twisted(prim.points) or facing(tail) * facing(prim) < 0)) continue;
                    if (plan.runs.items.len - run_index > lookback) continue;
                    if (plan.blocked(run_index, box, boxes)) continue;

                    _ = tails.remove(key(prim.strip, neighbour));
                    plan.next[run.tail] = @intCast(i);
                    run.tail = @intCast(i);
                    run.step = step;
                    run.box.include(box);
                    try tails.put(gpa, key(prim.strip, prim.index), run_index);
                    joined = true;
                    break;
                }
            }
            if (joined) continue;

            try plan.runs.append(gpa, .{ .head = @intCast(i), .tail = @intCast(i), .box = box });
            if (mergeable) try tails.put(gpa, key(prim.strip, prim.index), @intCast(plan.runs.items.len - 1));
        }
        return plan;
    }

    /// Whether anything painted after run `run_index` touches `box`.
    fn blocked(self: *const Plan, run_index: u32, box: Box, boxes: []const Box) bool {
        for (self.runs.items[run_index + 1 ..]) |later| {
            if (!later.box.overlaps(box)) continue;
            var at = later.head;
            while (at != none) : (at = self.next[at]) {
                if (boxes[at].overlaps(box)) return true;
            }
        }
        return false;
    }
};

/// A run in paint order may walk its strip backward; `ordered` yields it in
/// strip order either way.
fn ordered(run: []const Prim, k: usize) Prim {
    const backward = run.len > 1 and run[1].index < run[0].index;
    return if (backward) run[run.len - 1 - k] else run[k];
}

/// Which way round the corners of a quad go: above 0 for one side of a
/// ribbon and under 0 for the other.
fn facing(prim: Prim) f32 {
    const p = prim.points;
    return (p[2][0] - p[0][0]) * (p[3][1] - p[1][1]) - (p[2][1] - p[0][1]) * (p[3][0] - p[1][0]);
}

/// Whether the quad's outline crosses itself on the page, as where a ribbon
/// is seen edge-on while it turns over.
fn twisted(p: [4][2]f32) bool {
    return cross(p[0], p[3], p[1], p[2]) or cross(p[0], p[1], p[3], p[2]);
}

/// The corners of a quad in an order that goes around all it covers: a
/// twisted one covers what lies between its two halves as well.
fn around(p: [4][2]f32) [4][2]f32 {
    if (cross(p[0], p[3], p[1], p[2])) return .{ p[0], p[1], p[3], p[2] };
    if (cross(p[0], p[1], p[3], p[2])) return .{ p[0], p[2], p[1], p[3] };
    return p;
}

/// Whether the segments from `a` to `b` and from `c` to `d` cross.
fn cross(a: [2]f32, b: [2]f32, c: [2]f32, d: [2]f32) bool {
    const side = struct {
        fn f(p: [2]f32, q: [2]f32, r: [2]f32) f32 {
            return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0]);
        }
    }.f;
    return side(a, b, c) * side(a, b, d) < 0 and side(c, d, a) * side(c, d, b) < 0;
}

fn same(a: [2]f32, b: [2]f32) bool {
    return a[0] == b[0] and a[1] == b[1];
}

fn writeRibbon(gpa: Allocator, w: *Writer, t: Transform, run: []const Prim, points: *std.ArrayList([2]f32)) !void {
    const first = run[0];
    // Left side forward, then right side forward; the fill walks the right
    // side backward to close the outline.
    points.clearRetainingCapacity();
    for (0..run.len) |k| {
        const q = ordered(run, k);
        if (points.items.len == 0 or !same(points.items[points.items.len - 1], q.points[0])) try points.append(gpa, q.points[0]);
        try points.append(gpa, q.points[3]);
    }
    const left_len = points.items.len;
    for (0..run.len) |k| {
        const q = ordered(run, k);
        if (points.items.len == left_len or !same(points.items[points.items.len - 1], q.points[1])) try points.append(gpa, q.points[1]);
        try points.append(gpa, q.points[2]);
    }
    const left = points.items[0..left_len];
    const right = points.items[left_len..];

    try w.print("<path class=\"f\" fill=\"{f}\" stroke=\"{f}\" d=\"", .{ hex(first.color), hex(first.color) });
    if (run.len == 1) {
        try writePolyline(w, t, &around(first.points));
    } else {
        try writePolyline(w, t, left);
        var k = right.len;
        while (k > 0) {
            k -= 1;
            try w.print("L{d:.1} {d:.1}", .{ t.x(right[k][0]), t.y(right[k][1]) });
        }
    }
    try w.writeAll("Z\"/>\n");

    try w.print("<path class=\"e\" stroke=\"{f}\" d=\"", .{hex(first.ink)});
    try writePolyline(w, t, left);
    try writePolyline(w, t, right);
    try w.writeAll("\"/>\n");
}

fn writeTube(
    gpa: Allocator,
    w: *Writer,
    t: Transform,
    run: []const Prim,
    points: *std.ArrayList([2]f32),
    outline: f32,
    prims: []const Prim,
    plan: *const Plan,
) !void {
    const first = run[0];
    const head = ordered(run, 0);
    const tail = ordered(run, run.len - 1);
    points.clearRetainingCapacity();

    // Where the tube continues in another run, this run reaches a little way
    // along it. The outline is cut square at its ends, and a square cut at a
    // bend leaves a notch on the outside; reaching past the bend puts the cut
    // on a straight stretch.
    const reach = 2.5 * outline / t.scale;
    if (head.index > 0) {
        if (plan.tubes.get(Plan.key(head.strip, @as(i64, head.index) - 1))) |at| {
            try points.append(gpa, toward(head.points[0], prims[at].points[0], reach));
        }
    }
    try points.append(gpa, head.points[0]);
    for (0..run.len) |k| try points.append(gpa, ordered(run, k).points[1]);
    if (plan.tubes.get(Plan.key(tail.strip, @as(i64, tail.index) + 1))) |at| {
        try points.append(gpa, toward(tail.points[1], prims[at].points[1], reach));
    }

    const width = @max(first.size * t.scale, 1.0);
    try w.print("<path class=\"h\" stroke=\"{f}\" stroke-width=\"{d:.1}\" d=\"", .{ hex(first.ink), width + 2 * outline });
    try writePolyline(w, t, points.items);
    try w.print("\"/>\n<path class=\"t\" stroke=\"{f}\" stroke-width=\"{d:.1}\" d=\"", .{ hex(first.color), width });
    try writePolyline(w, t, points.items);
    try w.writeAll("\"/>\n");
}

/// The point `distance` from `from` toward `to`, or `to` if that is nearer.
fn toward(from: [2]f32, to: [2]f32, distance: f32) [2]f32 {
    const dx = to[0] - from[0];
    const dy = to[1] - from[1];
    const len = @sqrt(dx * dx + dy * dy);
    if (len <= distance or len == 0) return to;
    const f = distance / len;
    return .{ from[0] + dx * f, from[1] + dy * f };
}

fn writePolyline(w: *Writer, t: Transform, points: []const [2]f32) Writer.Error!void {
    for (points, 0..) |p, k| {
        try w.print("{c}{d:.1} {d:.1}", .{ @as(u8, if (k == 0) 'M' else 'L'), t.x(p[0]), t.y(p[1]) });
    }
}

const Hex = struct {
    rgb: Rgb,

    pub fn format(self: Hex, w: *Writer) Writer.Error!void {
        try w.print("#{x:0>2}{x:0>2}{x:0>2}", .{ self.rgb[0], self.rgb[1], self.rgb[2] });
    }
};

fn hex(rgb: Rgb) Hex {
    return .{ .rgb = rgb };
}

test "a ribbon that folds back over itself is two shapes" {
    const gpa = std.testing.allocator;
    // Up the page and, turned over, back down across the same place.
    var prims = [_]Prim{
        .{ .kind = .ribbon, .z = 0, .strip = 0, .index = 0, .points = .{ .{ 0, 0 }, .{ 2, 0 }, .{ 2, 4 }, .{ 0, 4 } }, .body = 1 },
        .{ .kind = .ribbon, .z = 1, .strip = 0, .index = 1, .points = .{ .{ 0, 4 }, .{ 2, 4 }, .{ 2, 1 }, .{ 0, 1 } }, .body = 1 },
        .{ .kind = .ribbon, .z = 2, .strip = 0, .index = 2, .points = .{ .{ 0, 1 }, .{ 2, 1 }, .{ 2, 0 }, .{ 0, 0 } }, .body = 1 },
    };
    var scene: scene_mod.Scene = .{ .prims = &prims, .min = .{ 0, 0 }, .max = .{ 2, 4 }, .style = .cartoon };
    var out: Writer.Allocating = .init(gpa);
    defer out.deinit();
    try write(gpa, &out.writer, &scene, .{ .width = 60, .height = 80 });
    try std.testing.expectEqual(@as(usize, 2), std.mem.count(u8, out.written(), "<path class=\"f\""));
}

test "a twisted quad is filled all the way between its halves" {
    const even = [4][2]f32{ .{ 0, 0 }, .{ 2, 0 }, .{ 2, 4 }, .{ 0, 4 } };
    try std.testing.expect(!twisted(even));
    try std.testing.expectEqual(even, around(even));
    // Its sides cross on the way up, then its ends.
    for ([_][4][2]f32{
        .{ .{ 0, 0 }, .{ 2, 0 }, .{ 0, 4 }, .{ 2, 4 } },
        .{ .{ 0, 0 }, .{ 2, 4 }, .{ 2, 0 }, .{ 0, 4 } },
    }) |quad| {
        try std.testing.expect(twisted(quad));
        const c = around(quad);
        try std.testing.expect(!twisted(c));
        var area: f32 = 0;
        for (c, 0..) |p, i| {
            const q = c[(i + 1) % 4];
            area += (p[0] * q[1] - q[0] * p[1]) / 2;
        }
        try std.testing.expectApproxEqAbs(@as(f32, 8), @abs(area), 1e-5);
    }
}

test "edges are traced around each body, not each shape" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    // Two overlapping balls of one chain and a ball of another, apart.
    var prims = [_]Prim{
        .{ .kind = .ball, .z = 0, .strip = 0, .index = 0, .points = .{ .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 } }, .size = 2, .body = 1 },
        .{ .kind = .ball, .z = 1, .strip = 1, .index = 0, .points = .{ .{ 2, 0 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 } }, .size = 2, .body = 1 },
        .{ .kind = .ball, .z = 0, .strip = 2, .index = 0, .points = .{ .{ 10, 0 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 } }, .size = 2, .body = 2 },
    };
    const scene: scene_mod.Scene = .{ .prims = &prims, .min = .{ -2, -2 }, .max = .{ 12, 2 }, .style = .atoms };
    const edges = try edgesOf(arena, &scene, .{ .width = 200, .height = 60 });
    try std.testing.expectEqual(@as(usize, 2), edges.len);
    for (edges) |edge| try std.testing.expectEqual(@as(usize, 1), edge.loops.len);
}
