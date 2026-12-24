//! Vector outlines of a rasterized picture, for SVG.
//!
//! Three looks are made of whole shapes and not of the cartoon's pieces: the
//! `sticker`'s border, the `silhouette` and the `cutout`. They are found by
//! drawing the solid geometry into a `raster.Target`, as a PNG is, and tracing it.
//!
//! Definitions:
//! - A body is everything the solid painter gave one id: a stretch of
//!   chain in a cartoon, a chain of a surface, a ligand.
//! - The silhouette of a body is the part of the picture where it is the
//!   nearest thing, its steps rounded by a light blur. Bodies are written
//!   far to near, each in the mean of its colours.
//! - A cutout is a silhouette without `paint.gaps`, and without a line.
//! - The sticker's border is the outside of where the blurred cover of the
//!   whole picture stays above `paint.sticker_border_at`, as in a PNG;
//!   holes in it are not kept, which fills every gap shut inside it.

const std = @import("std");
const raster = @import("raster.zig");
const paint = @import("paint.zig");
const style = @import("style.zig");
const trace = @import("trace.zig");

const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;
const Rgb = style.Rgb;
const Target = raster.Target;

/// Samples of the target per pixel of the SVG, each way.
pub const samples = 2;

/// The border of a sticker around what `target` holds: closed loops in
/// samples, the points a smooth path needs. Allocated from `arena`.
pub fn border(arena: Allocator, target: *const Target) Allocator.Error![]const []const trace.Point {
    const w = target.width;
    const h = target.height;
    const mask = try arena.alloc(f32, w * h);
    for (mask, target.id) |*m, id| m.* = if (id != raster.background) 1 else 0;
    const reach = @max(1, @as(usize, @intFromFloat(0.012 * @as(f32, @floatFromInt(w)))));
    const cover = try paint.blur(arena, mask, w, h, reach);
    var out: std.ArrayList([]const trace.Point) = .empty;
    for (try trace.loops(arena, cover, w, h, paint.sticker_border_at)) |loop| {
        if (loop.area <= 0) continue;
        try out.append(arena, try trace.simplify(arena, loop.points, 0.5));
    }
    return out.items;
}

pub const Options = struct {
    /// Size of the picture in pixels; the target is `samples` times it.
    width: u32,
    height: u32,
    background: ?Rgb = null,
    /// Outline width in pixels; 0 for none.
    outline: f32 = 1.4,
    /// The samples cut away (`paint.gaps`), which leaves shapes without a
    /// line around them; none for a silhouette.
    cut: []const bool = &.{},
    /// See `svg.Options.dpi`.
    dpi: ?f32 = null,
};

const Body = struct {
    id: u32,
    min: [2]usize,
    max: [2]usize,
    count: usize = 0,
    depth: f64 = 0,
    color: [3]u64 = .{ 0, 0, 0 },

    fn farFirst(_: void, a: Body, b: Body) bool {
        const da = a.depth / @as(f64, @floatFromInt(a.count));
        const db = b.depth / @as(f64, @floatFromInt(b.count));
        if (da != db) return da < db;
        return a.id < b.id;
    }
};

fn hex(w: *Writer, rgb: [3]f32) Writer.Error!void {
    var bytes: [3]u8 = undefined;
    for (rgb, &bytes) |value, *byte| byte.* = @intFromFloat(std.math.clamp(@round(value), 0, 255));
    try w.print("#{x:0>2}{x:0>2}{x:0>2}", .{ bytes[0], bytes[1], bytes[2] });
}

/// The bodies `target` holds, far to near. Allocated from `arena`.
fn bodiesOf(arena: Allocator, target: *const Target) Allocator.Error![]Body {
    var index: std.AutoHashMapUnmanaged(u32, u32) = .empty;
    var bodies: std.ArrayList(Body) = .empty;
    for (0..target.height) |y| {
        for (0..target.width) |x| {
            const i = y * target.width + x;
            const id = target.id[i];
            if (id == raster.background) continue;
            const entry = try index.getOrPut(arena, id);
            if (!entry.found_existing) {
                entry.value_ptr.* = @intCast(bodies.items.len);
                try bodies.append(arena, .{ .id = id, .min = .{ x, y }, .max = .{ x, y } });
            }
            const body = &bodies.items[entry.value_ptr.*];
            body.min = .{ @min(body.min[0], x), @min(body.min[1], y) };
            body.max = .{ @max(body.max[0], x), @max(body.max[1], y) };
            body.count += 1;
            body.depth += target.depth[i];
            for (0..3) |k| body.color[k] += target.albedo[i][k];
        }
    }
    std.mem.sort(Body, bodies.items, {}, Body.farFirst);
    return bodies.items;
}

/// The mean of a body's colours.
fn meanOf(body: Body) [3]f32 {
    var mean: [3]f32 = undefined;
    for (body.color, &mean) |sum, *m| m.* = @as(f32, @floatFromInt(sum)) / @as(f32, @floatFromInt(body.count));
    return mean;
}

/// Ink as the PNG looks tint it: a dark shade of a body's own colour.
fn inkOf(mean: [3]f32) [3]f32 {
    var ink: [3]f32 = undefined;
    for (mean, style.ink, &ink) |m, plain, *c| {
        const p: f32 = @floatFromInt(plain);
        c.* = p + (0.30 * m - p) * 0.45;
    }
    return ink;
}

/// The outline of where `body` is the nearest thing: closed loops in
/// samples, without specks. Allocated from `arena`.
fn loopsOf(arena: Allocator, target: *const Target, body: Body, cut: []const bool) Allocator.Error![]const []const trace.Point {
    // Room around the body for the blur to fade in.
    const pad = 3;
    const x0 = body.min[0] -| pad;
    const y0 = body.min[1] -| pad;
    const x1 = @min(body.max[0] + pad, target.width - 1);
    const y1 = @min(body.max[1] + pad, target.height - 1);
    const bw = x1 - x0 + 1;
    const bh = y1 - y0 + 1;
    const field = try arena.alloc(f32, bw * bh);
    for (0..bh) |y| {
        const row = target.id[(y0 + y) * target.width + x0 ..][0..bw];
        for (field[y * bw ..][0..bw], row) |*f, id| f.* = if (id == body.id) 1 else 0;
        if (cut.len == 0) continue;
        for (field[y * bw ..][0..bw], cut[(y0 + y) * target.width + x0 ..][0..bw]) |*f, gone| {
            if (gone) f.* = 0;
        }
    }
    trace.soften(field, try arena.alloc(f32, field.len), bw, bh, 2);
    // A body or a hole of under four pixels is a speck, not a shape.
    const least = 4.0 * samples * samples;
    const shift: trace.Point = .{ @floatFromInt(x0), @floatFromInt(y0) };
    var out: std.ArrayList([]const trace.Point) = .empty;
    for (try trace.loops(arena, field, bw, bh, 0.5)) |loop| {
        if (@abs(loop.area) < least) continue;
        const points = try trace.simplify(arena, loop.points, 0.6);
        for (points) |*point| point.* = .{ point[0] + shift[0], point[1] + shift[1] };
        try out.append(arena, points);
    }
    return out.items;
}

/// One body's edge: where it meets another body or the background.
pub const Edge = struct {
    ink: Rgb,
    /// Closed loops in samples of the target.
    loops: []const []const trace.Point,
};

/// The edge of every body `target` holds, far to near: the silhouette and
/// the lines between chains and groups, which the SVG draws heavier than
/// the lines within one. Allocated from `arena`.
pub fn edges(arena: Allocator, target: *const Target) Allocator.Error![]const Edge {
    var out: std.ArrayList(Edge) = .empty;
    for (try bodiesOf(arena, target)) |body| {
        const loops = try loopsOf(arena, target, body, &.{});
        if (loops.len == 0) continue;
        var ink: Rgb = undefined;
        for (inkOf(meanOf(body)), &ink) |value, *byte| byte.* = @intFromFloat(std.math.clamp(@round(value), 0, 255));
        try out.append(arena, .{ .ink = ink, .loops = loops });
    }
    return out.items;
}

/// Writes what `target` holds as an SVG of flat shapes, one path per body.
pub fn writeSilhouette(gpa: Allocator, w: *Writer, target: *const Target, options: Options) (Allocator.Error || Writer.Error)!void {
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const bodies = try bodiesOf(arena_state.allocator(), target);

    try @import("svg.zig").writeOpen(w, options.width, options.height, options.dpi);
    if (options.background) |bg| {
        try w.print("<rect width=\"100%\" height=\"100%\" fill=\"#{x:0>2}{x:0>2}{x:0>2}\"/>\n", .{ bg[0], bg[1], bg[2] });
    }
    // Every line here is between bodies or at the silhouette, so it has
    // the heavier of the two weights, as in a PNG.
    try w.print("<g fill-rule=\"evenodd\" stroke-linejoin=\"round\" stroke-width=\"{d:.2}\">\n", .{options.outline * paint.outer_weight});

    const scale = 1.0 / @as(f32, samples);
    var scratch = std.heap.ArenaAllocator.init(gpa);
    defer scratch.deinit();
    for (bodies) |body| {
        _ = scratch.reset(.retain_capacity);
        const loops = try loopsOf(scratch.allocator(), target, body, options.cut);
        if (loops.len == 0) continue;
        const mean = meanOf(body);
        try w.writeAll("<path fill=\"");
        try hex(w, mean);
        if (options.outline > 0 and options.cut.len == 0) {
            try w.writeAll("\" stroke=\"");
            try hex(w, inkOf(mean));
        }
        try w.writeAll("\" d=\"");
        for (loops) |points| try trace.writePath(w, points, scale, .{ 0, 0 }, 2.5);
        try w.writeAll("\"/>\n");
    }
    try w.writeAll("</g>\n</svg>\n");
}
