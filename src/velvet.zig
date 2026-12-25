//! The `velvet` look: a body as soft cloth in one deep colour, its fold laid
//! on it in relief, and with `--rime` a white frost along its edges.
//!
//! Two drawings are painted, both as the `soft` look: the skin, which is the
//! surface, and the fold, which is the cartoon of the same chains at the same
//! place, seen as if the skin were in front of nothing. What parts one body
//! from the next is laid into their colours beforehand, so that light, fog,
//! lamps and snow act on it as on any colour.
//!
//! Definitions, with distances in Angstroms on the picture:
//! - A body is a polymer chain. Its silhouette is where its own pixels end;
//!   `e` is 0 there and 1 from about 2 inwards. A body is darker by 30% at
//!   `e` = 0.
//! - A body shades what lies behind it: a wide soft shadow (blur 8) and a
//!   tight one (blur 2), both moved down and right, full where the body is 4
//!   or more in front.
//! - The fold is a lighter tint of the skin it lies on, its loops 60% of the
//!   way back to the skin, and it is 0.92 opaque. Under it is a short shadow
//!   (blur 0.5, 0.7 down and 0.3 right) of 45%.
//! - Rime is white where `1 - e` and a noise fixed to the molecule say so.

const std = @import("std");
const paint = @import("paint.zig");
const raster = @import("raster.zig");
const snow = @import("snow.zig");
const style = @import("style.zig");

const Allocator = std.mem.Allocator;
const Rgb = style.Rgb;
const Vec = [3]f32;

const veil: f32 = 0.92;
const frost: Vec = .{ 236, 244, 255 };

/// Paints `skin`, and `fold` over it where there is one: straight RGBA of the
/// picture `options` asks for. Neither target is changed.
pub fn finish(gpa: Allocator, skin: *const raster.Target, fold: ?*const raster.Target, options: paint.Options, rime: bool) Allocator.Error![]u8 {
    const n = skin.id.len;
    const ss: usize = options.supersample;
    const small: Small = .of(skin, ss);

    // What each sample's colour is multiplied by, and how much frost it has.
    const shade = try gpa.alloc(f32, n);
    defer gpa.free(shade);
    @memset(shade, 1);
    const white = try gpa.alloc(f32, if (rime) n else 0);
    defer gpa.free(white);
    @memset(white, 0);
    try bodies(gpa, skin, small, shade, white, options.place);

    // The fold, of the body in front alone.
    var over: ?raster.Target = null;
    defer if (over) |*one| free(gpa, one);
    if (fold) |given| {
        over = try copyOf(gpa, given);
        const top = &over.?;
        for (top.id, 0..) |*id, i| {
            if (id.* == raster.background) continue;
            const own = skin.id[i] != raster.background and partOf(skin, i) == partOf(given, i);
            // What is not under the skin is drawn already.
            if (!own or given.depth[i] > skin.depth[i] - 0.05) id.* = raster.background;
        }
        try undershade(gpa, top, small, shade);
    }

    var body = try copyOf(gpa, skin);
    defer free(gpa, &body);
    for (body.albedo, 0..) |*rgb, i| {
        if (body.id[i] == raster.background) continue;
        const given = rgb.*;
        const cold = if (rime) white[i] else 0;
        if (over) |*top| if (top.id[i] != raster.background) {
            const loop = std.mem.eql(u8, &top.albedo[i], &style.coil_color);
            // The fold's own shadow is under it, not on it.
            top.albedo[i] = laid(if (loop) mix(light(given), deep(given), 0.6) else light(given), @min(1, shade[i] * 1.1), cold);
        };
        rgb.* = laid(deep(given), shade[i], cold);
    }

    var soft = options;
    soft.look = .soft;
    soft.outline = 0;
    var under = soft;
    under.gloss *= 0.6;
    const out = try paint.finish(gpa, &body, under);
    errdefer gpa.free(out);
    if (over) |*top| {
        var raised = soft;
        raised.gloss *= 1.5;
        raised.shadow = false;
        raised.transparent = true;
        raised.background = null;
        raised.far = options.far orelse if (options.transparent) null else options.background;
        // Faded over the depth of the whole, as the skin is.
        raised.depth = options.depth orelse paint.depthSpan(skin, null);
        const folded = try paint.finish(gpa, top, raised);
        defer gpa.free(folded);
        lay(out, folded);
    }
    return out;
}

/// Lays `top` over `base`, both straight RGBA.
fn lay(base: []u8, top: []const u8) void {
    var i: usize = 0;
    while (i < base.len) : (i += 4) {
        const a = @as(f32, @floatFromInt(top[i + 3])) / 255 * veil;
        if (a <= 0) continue;
        const b = @as(f32, @floatFromInt(base[i + 3])) / 255 * (1 - a);
        for (0..3) |k| base[i + k] = byte((@as(f32, @floatFromInt(top[i + k])) * a + @as(f32, @floatFromInt(base[i + k])) * b) / (a + b));
        base[i + 3] = byte((a + b) * 255);
    }
}

/// The deep colour of the skin: `rgb` darker and fuller.
fn deep(rgb: Rgb) Vec {
    const c = floats(rgb);
    const grey = 0.30 * c[0] + 0.59 * c[1] + 0.11 * c[2];
    var out: Vec = undefined;
    for (&out, c) |*o, v| o.* = std.math.clamp((grey + (v - grey) * 1.45) * 0.74, 0, 255);
    return out;
}

/// The lighter tint of the fold.
fn light(rgb: Rgb) Vec {
    const c = floats(rgb);
    var fuller: Vec = undefined;
    for (&fuller, c) |*o, v| o.* = std.math.clamp(v * 1.12, 0, 255);
    return mix(fuller, .{ 255, 236, 214 }, 0.20);
}

fn laid(c: Vec, shade: f32, cold: f32) Rgb {
    var out: Rgb = undefined;
    for (&out, c, frost) |*o, v, f| o.* = byte(v * shade * (1 - cold) + f * cold);
    return out;
}

fn mix(a: Vec, b: Vec, share: f32) Vec {
    var out: Vec = undefined;
    for (&out, a, b) |*o, x, y| o.* = x + (y - x) * share;
    return out;
}

fn floats(rgb: Rgb) Vec {
    return .{ @floatFromInt(rgb[0]), @floatFromInt(rgb[1]), @floatFromInt(rgb[2]) };
}

fn byte(v: f32) u8 {
    return @intFromFloat(std.math.clamp(@round(v), 0, 255));
}

fn rise(lo: f32, hi: f32, x: f32) f32 {
    const t = std.math.clamp((x - lo) / (hi - lo), 0, 1);
    return t * t * (3 - 2 * t);
}

/// The part sample `i` is of; all are of one where none are kept.
pub fn partOf(target: *const raster.Target, i: usize) u16 {
    return if (target.parts) |parts| parts.of[i] else 1;
}

/// `target` with colours and ids of its own, to be changed; see `free`.
fn copyOf(gpa: Allocator, target: *const raster.Target) Allocator.Error!raster.Target {
    var out = target.*;
    out.albedo = try gpa.dupe(Rgb, target.albedo);
    errdefer gpa.free(out.albedo);
    out.id = try gpa.dupe(u32, target.id);
    return out;
}

fn free(gpa: Allocator, copy: *raster.Target) void {
    gpa.free(copy.albedo);
    gpa.free(copy.id);
}

/// The picture at one value to a pixel, which is all a blur needs.
const Small = struct {
    width: usize,
    height: usize,
    ss: usize,
    /// Pixels of it for an Angstrom.
    scale: f32,

    fn of(target: *const raster.Target, ss: usize) Small {
        return .{ .width = target.width / ss, .height = target.height / ss, .ss = ss, .scale = target.scale / @as(f32, @floatFromInt(ss)) };
    }

    /// The radius of the box blurs that come to a Gaussian of `reach` A.
    fn radius(self: Small, reach: f32) usize {
        return @intFromFloat(@max(1, @round(@min(reach * self.scale, 400))));
    }
};

/// A window on a `Small`, with values of its own.
const Window = struct {
    x: usize,
    y: usize,
    width: usize,
    height: usize,

    /// `values` between its pixels, at sample (`sx`, `sy`) of the picture
    /// moved by (`dx`, `dy`) pixels; 0 outside. Past the picture's own edge
    /// they go on as they are there: a body does not end where the picture
    /// cuts it.
    fn at(self: Window, values: []const f32, small: Small, sx: usize, sy: usize, dx: f32, dy: f32) f32 {
        const s: f32 = @floatFromInt(small.ss);
        const fx = (@as(f32, @floatFromInt(sx)) + 0.5) / s - 0.5 - dx - @as(f32, @floatFromInt(self.x));
        const fy = (@as(f32, @floatFromInt(sy)) + 0.5) / s - 0.5 - dy - @as(f32, @floatFromInt(self.y));
        const x0 = @floor(fx);
        const y0 = @floor(fy);
        const tx = fx - x0;
        const ty = fy - y0;
        return (self.get(values, small, x0, y0) * (1 - tx) + self.get(values, small, x0 + 1, y0) * tx) * (1 - ty) +
            (self.get(values, small, x0, y0 + 1) * (1 - tx) + self.get(values, small, x0 + 1, y0 + 1) * tx) * ty;
    }

    fn get(self: Window, values: []const f32, small: Small, at_x: f32, at_y: f32) f32 {
        const x = within(at_x, self.x, self.width, small.width);
        const y = within(at_y, self.y, self.height, small.height);
        if (x < 0 or y < 0 or x >= @as(f32, @floatFromInt(self.width)) or y >= @as(f32, @floatFromInt(self.height))) return 0;
        return values[@as(usize, @intFromFloat(y)) * self.width + @as(usize, @intFromFloat(x))];
    }
};

/// `at` in a window from `from` on, `count` wide, held to it at those of its
/// ends that are the picture's, which is `whole` wide.
fn within(at: f32, from: usize, count: usize, whole: usize) f32 {
    const low = if (from == 0) @max(at, 0) else at;
    return if (from + count == whole) @min(low, @as(f32, @floatFromInt(count)) - 1) else low;
}

test "a shadow goes on past the edge of the picture, and not past its window" {
    const small: Small = .{ .width = 20, .height = 10, .ss = 1, .scale = 1 };
    const values: [100]f32 = @splat(1);
    // At the top left corner of the picture.
    const corner: Window = .{ .x = 0, .y = 0, .width = 10, .height = 10 };
    try std.testing.expectEqual(@as(f32, 1), corner.at(&values, small, 0, 0, 3, 5));
    try std.testing.expectEqual(@as(f32, 1), corner.at(&values, small, 5, 9, 0, -3));
    try std.testing.expectEqual(@as(f32, 0), corner.at(&values, small, 12, 5, 0, 0));
    // In its middle.
    const inner: Window = .{ .x = 5, .y = 0, .width = 10, .height = 10 };
    try std.testing.expectEqual(@as(f32, 0), inner.at(&values, small, 5, 5, 3, 0));
    try std.testing.expectEqual(@as(f32, 1), inner.at(&values, small, 9, 5, 3, 0));
}

/// The edges of every body and the shadows between them, into `shade`; and
/// the frost along the edges into `white`, unless it is empty.
fn bodies(gpa: Allocator, skin: *const raster.Target, small: Small, shade: []f32, white: []f32, place: ?snow.Place) Allocator.Error!void {
    // Of a compound there are no parts: its balls are finer than an edge.
    const parts = skin.parts orelse return;
    const Box = struct { lo: [2]usize = .{ std.math.maxInt(usize), std.math.maxInt(usize) }, hi: [2]usize = .{ 0, 0 }, polymer: bool = false };
    const boxes = try gpa.alloc(Box, parts.list.len + 1);
    defer gpa.free(boxes);
    @memset(boxes, .{});
    for (parts.chains) |part| {
        if (part < boxes.len) boxes[part].polymer = true;
    }
    for (0..small.height * small.ss) |y| {
        for (0..small.width * small.ss) |x| {
            const i = y * skin.width + x;
            if (skin.id[i] == raster.background or parts.of[i] == 0) continue;
            const box = &boxes[parts.of[i]];
            for (0..2, [2]usize{ x / small.ss, y / small.ss }) |axis, at| {
                box.lo[axis] = @min(box.lo[axis], at);
                box.hi[axis] = @max(box.hi[axis], at + 1);
            }
        }
    }

    const wide = small.radius(8);
    const tight = small.radius(2);
    const pad = 3 * wide + 2;
    const per: f32 = @floatFromInt(small.ss * small.ss);
    for (boxes, 0..) |box, part| {
        if (!box.polymer or part == 0 or box.hi[0] == 0) continue;
        const lo: [2]usize = .{ box.lo[0] -| pad, box.lo[1] -| pad };
        const window: Window = .{ .x = lo[0], .y = lo[1], .width = @min(box.hi[0] + pad, small.width) - lo[0], .height = @min(box.hi[1] + pad, small.height) - lo[1] };
        const cover = try gpa.alloc(f32, window.width * window.height);
        defer gpa.free(cover);
        @memset(cover, 0);
        const depths = try gpa.alloc(f32, cover.len);
        defer gpa.free(depths);
        @memset(depths, 0);
        for (box.lo[1]..box.hi[1]) |y| {
            for (box.lo[0]..box.hi[0]) |x| {
                var count: f32 = 0;
                var sum: f32 = 0;
                for (y * small.ss..(y + 1) * small.ss) |sy| {
                    for (x * small.ss..(x + 1) * small.ss) |sx| {
                        const i = sy * skin.width + sx;
                        if (skin.id[i] == raster.background or parts.of[i] != part) continue;
                        count += 1;
                        sum += skin.depth[i];
                    }
                }
                const at = (y - lo[1]) * window.width + x - lo[0];
                cover[at] = count / per;
                depths[at] = sum / per;
            }
        }
        const far = try paint.blur(gpa, cover, window.width, window.height, wide);
        defer gpa.free(far);
        const near = try paint.blur(gpa, cover, window.width, window.height, tight);
        defer gpa.free(near);
        const height = try paint.blur(gpa, depths, window.width, window.height, wide);
        defer gpa.free(height);

        for (lo[1] * small.ss..(lo[1] + window.height) * small.ss) |sy| {
            for (lo[0] * small.ss..(lo[0] + window.width) * small.ss) |sx| {
                const i = sy * skin.width + sx;
                if (skin.id[i] == raster.background) continue;
                if (parts.of[i] == part) {
                    const inside = std.math.clamp((window.at(near, small, sx, sy, 0, 0) - 0.5) * 2, 0, 1);
                    shade[i] *= 0.70 + 0.30 * inside;
                    if (white.len > 0) white[i] = rimeAt(inside, if (place) |where| where.at(skin, sx, sy) else .{ 0, 0, 0 });
                } else {
                    const share = window.at(far, small, sx, sy, 0, 0);
                    if (share < 0.01) continue;
                    const ahead = rise(0, 4, window.at(height, small, sx, sy, 0, 0) / share - skin.depth[i]);
                    if (ahead <= 0) continue;
                    const soft = window.at(far, small, sx, sy, 2 * small.scale, 4.8 * small.scale);
                    const hard = window.at(near, small, sx, sy, 0.4 * small.scale, 1.2 * small.scale);
                    shade[i] *= 1 - ahead * (1 - (1 - 0.70 * soft) * (1 - 0.55 * hard));
                }
            }
        }
    }
}

/// How white the frost is at a point of the molecule, `inside` from 0 at the
/// silhouette to 1.
fn rimeAt(inside: f32, point: [3]f32) f32 {
    const rim = 1 - rise(0, 1, inside);
    const grain = std.math.clamp((0.6 * snow.noise(point, 0.9) + 0.4 * snow.noise(point, 0.4) - 0.5) * 1.6 + 0.5, 0, 1);
    return std.math.clamp(rim * (0.55 + 0.75 * grain) - 0.12 + 0.22 * rim * grain, 0, 0.95);
}

/// The short shadow of the fold, into `shade`.
fn undershade(gpa: Allocator, fold: *const raster.Target, small: Small, shade: []f32) Allocator.Error!void {
    const cover = try gpa.alloc(f32, small.width * small.height);
    defer gpa.free(cover);
    @memset(cover, 0);
    const each = 1 / @as(f32, @floatFromInt(small.ss * small.ss));
    for (fold.id, 0..) |id, i| {
        const x = i % fold.width / small.ss;
        const y = i / fold.width / small.ss;
        if (id != raster.background and x < small.width and y < small.height) cover[y * small.width + x] += each;
    }
    const blurred = try paint.blur(gpa, cover, small.width, small.height, small.radius(0.5));
    defer gpa.free(blurred);
    const all: Window = .{ .x = 0, .y = 0, .width = small.width, .height = small.height };
    for (0..small.height * small.ss) |y| {
        for (0..small.width * small.ss) |x| {
            const i = y * fold.width + x;
            if (fold.id[i] != raster.background) continue;
            shade[i] *= 1 - 0.45 * all.at(blurred, small, x, y, 0.3 * small.scale, 0.7 * small.scale);
        }
    }
}

test "frost lies at the edge and not inside" {
    var most: f32 = 0;
    for (0..50) |i| {
        const p: [3]f32 = .{ @floatFromInt(i), 1, 2 };
        most = @max(most, rimeAt(0, p));
        try std.testing.expectEqual(@as(f32, 0), rimeAt(1, p));
        try std.testing.expect(rimeAt(0, p) > 0.4);
    }
    try std.testing.expect(most > 0.85);
}

test "the skin is deeper than the colour given, and the fold lighter" {
    const given: Rgb = .{ 0xc0, 0x40, 0x40 };
    for (deep(given), light(given), given) |d, l, g| try std.testing.expect(d < l and l > @as(f32, @floatFromInt(g)));
}
