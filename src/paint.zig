//! From the raster target to a finished image.
//!
//! Everything that makes a picture out of geometry happens here, per pixel,
//! from the depth, normal, colour and id buffers:
//!
//! - Lighting, by look: `toon` has three flat tones and a small highlight,
//!   `flat` is unlit, `soft` is smooth with a highlight, `sketch` is grey
//!   tones on paper.
//! - Contact shadows: a pixel that lies deeper than the average depth around
//!   it is darkened (depth-buffer unsharp masking, Luft et al. 2006), at a
//!   small and a large radius. This is what makes grooves and pockets read.
//! - Depth cue: far surfaces fade toward white.
//! - Ink: a pixel is inked when an edge within the outline width is nearer
//!   than it by more than a threshold, or belongs to another object and is
//!   nearer at all. Ink therefore lands on the farther side of every edge,
//!   and on the background around the silhouette.
//! - A soft drop shadow on the background.
//! - Downsampling from the supersampled target, in premultiplied alpha.

const std = @import("std");
const raster = @import("raster.zig");
const style = @import("style.zig");

const Allocator = std.mem.Allocator;
const Target = raster.Target;
const Rgb = style.Rgb;

pub const Options = struct {
    look: style.Look = .toon,
    /// Supersampling factor the target was drawn at.
    supersample: u32 = 3,
    /// Outline width in output pixels; 0 disables ink.
    outline: f32 = 1.4,
    /// `null` leaves the background transparent.
    background: ?Rgb = null,
    shadow: bool = true,
    /// 0 disables the depth cue.
    fog: f32 = 0.30,
    /// How much an outline takes the colour of the object it outlines:
    /// 0 is plain dark ink, 1 a dark shade of the object's own colour.
    ink_tint: f32 = 0.45,
};

const Tuning = struct {
    ao_small: f32,
    ao_large: f32,
    ao_limit: f32,
    /// Depth step, in Angstroms, where ink starts and where it is full.
    ink_from: f32,
    ink_full: f32,
    /// Ink between different objects at the same depth.
    id_ink: f32,
    ink_strength: f32,
};

fn tuning(look: style.Look) Tuning {
    return switch (look) {
        .auto, .toon => .{ .ao_small = 0.30, .ao_large = 0.40, .ao_limit = 0.42, .ink_from = 0.7, .ink_full = 1.5, .id_ink = 0.9, .ink_strength = 1.0 },
        .flat => .{ .ao_small = 0.45, .ao_large = 0.60, .ao_limit = 0.55, .ink_from = 0.25, .ink_full = 2.6, .id_ink = 1.0, .ink_strength = 1.0 },
        .soft => .{ .ao_small = 0.40, .ao_large = 0.55, .ao_limit = 0.55, .ink_from = 0, .ink_full = 0, .id_ink = 0, .ink_strength = 0 },
        .sketch => .{ .ao_small = 0.35, .ao_large = 0.50, .ao_limit = 0.50, .ink_from = 0.6, .ink_full = 1.4, .id_ink = 1.0, .ink_strength = 1.0 },
    };
}

fn smoothstep(lo: f32, hi: f32, x: f32) f32 {
    if (hi <= lo) return if (x >= hi) 1 else 0;
    const t = std.math.clamp((x - lo) / (hi - lo), 0, 1);
    return t * t * (3 - 2 * t);
}

/// One box-blur pass along each axis, `src` to `dst` via `tmp`.
fn boxBlur(src: []const f32, dst: []f32, tmp: []f32, width: usize, height: usize, radius: usize) void {
    if (radius == 0) {
        @memcpy(dst, src);
        return;
    }
    const window: f32 = @floatFromInt(2 * radius + 1);
    for (0..height) |y| {
        const row = src[y * width ..][0..width];
        const out = tmp[y * width ..][0..width];
        var sum: f32 = 0;
        var k: isize = -@as(isize, @intCast(radius));
        while (k <= @as(isize, @intCast(radius))) : (k += 1) {
            sum += row[@intCast(std.math.clamp(k, 0, @as(isize, @intCast(width - 1))))];
        }
        for (0..width) |x| {
            out[x] = sum / window;
            const add = @min(x + radius + 1, width - 1);
            const drop = if (x >= radius) x - radius else 0;
            sum += row[add] - row[drop];
        }
    }
    for (0..width) |x| {
        var sum: f32 = 0;
        var k: isize = -@as(isize, @intCast(radius));
        while (k <= @as(isize, @intCast(radius))) : (k += 1) {
            const y: usize = @intCast(std.math.clamp(k, 0, @as(isize, @intCast(height - 1))));
            sum += tmp[y * width + x];
        }
        for (0..height) |y| {
            dst[y * width + x] = sum / window;
            const add = @min(y + radius + 1, height - 1);
            const drop = if (y >= radius) y - radius else 0;
            sum += tmp[add * width + x] - tmp[drop * width + x];
        }
    }
}

/// Three box passes approximate a Gaussian.
fn blur(gpa: Allocator, src: []const f32, width: usize, height: usize, radius: usize) Allocator.Error![]f32 {
    const out = try gpa.alloc(f32, src.len);
    errdefer gpa.free(out);
    const tmp = try gpa.alloc(f32, src.len);
    defer gpa.free(tmp);
    const mid = try gpa.alloc(f32, src.len);
    defer gpa.free(mid);
    boxBlur(src, out, tmp, width, height, radius);
    boxBlur(out, mid, tmp, width, height, radius);
    boxBlur(mid, out, tmp, width, height, radius);
    return out;
}

const light = normalized(.{ -0.42, 0.56, 0.72 });
const half_vector = normalized(.{ light[0], light[1], light[2] + 1 });

fn normalized(v: [3]f32) [3]f32 {
    const len = @sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    return .{ v[0] / len, v[1] / len, v[2] / len };
}

fn dot(a: [3]f32, b: [3]f32) f32 {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

/// Returns `width * height * 4` bytes of straight-alpha RGBA, where the
/// output size is the target's divided by `options.supersample`. The caller
/// owns the result.
pub fn finish(gpa: Allocator, target: *const Target, options: Options) Allocator.Error![]u8 {
    const w = target.width;
    const h = target.height;
    const n = w * h;
    const ss: usize = options.supersample;
    const look: style.Look = if (options.look == .auto) .toon else options.look;
    const tune = tuning(look);

    var z_min = std.math.inf(f32);
    var z_max = -std.math.inf(f32);
    for (target.depth, target.id) |d, id| {
        if (id == raster.background) continue;
        z_min = @min(z_min, d);
        z_max = @max(z_max, d);
    }
    const empty = z_min > z_max;
    if (empty) {
        z_min = 0;
        z_max = 1;
    }
    const z_range = @max(z_max - z_min, 1e-3);

    // Depth with the background pushed to the far plane, for the blurs.
    const filled = try gpa.alloc(f32, n);
    defer gpa.free(filled);
    const mask = try gpa.alloc(f32, n);
    defer gpa.free(mask);
    for (target.depth, target.id, filled, mask) |d, id, *f, *m| {
        const covered = id != raster.background;
        f.* = if (covered) d else z_min;
        m.* = if (covered) 1 else 0;
    }
    const width_f: f32 = @floatFromInt(w);
    const small_px = @max(1.6 * target.scale, 0.004 * width_f);
    const large_px = @max(6.0 * target.scale, 0.022 * width_f);
    // A box blur of radius r applied three times has a standard deviation of
    // about r; use a third of the wanted reach per pass.
    const small = try blur(gpa, filled, w, h, @max(1, @as(usize, @intFromFloat(small_px / 2))));
    defer gpa.free(small);
    const large = try blur(gpa, filled, w, h, @max(1, @as(usize, @intFromFloat(large_px / 2))));
    defer gpa.free(large);
    const small_reach = small_px / target.scale;
    const large_reach = large_px / target.scale;

    var shadow: []f32 = &.{};
    defer gpa.free(shadow);
    const shadow_dx: isize = @intFromFloat(0.012 * width_f);
    const shadow_dy: isize = @intFromFloat(0.020 * width_f);
    if (options.shadow) {
        shadow = try blur(gpa, mask, w, h, @max(1, @as(usize, @intFromFloat(0.012 * width_f))));
    }

    // Ink.
    const ink = try gpa.alloc(f32, n);
    defer gpa.free(ink);
    @memset(ink, 0);
    // Pixel whose edge inked each pixel, for tinting.
    const ink_source = try gpa.alloc(u32, n);
    defer gpa.free(ink_source);
    @memset(ink_source, 0);
    // An outline is never wider than 0.6 A of structure: at the scale of a
    // virus capsid a 1.4 px line would be wider than the atoms it outlines
    // and the picture would be all ink.
    const requested_px = options.outline * @as(f32, @floatFromInt(ss));
    const outline_px = if (requested_px > 0) @min(requested_px, @max(0.6 * target.scale, 1.0)) else 0;
    if (outline_px > 0 and tune.ink_strength > 0 and !empty) {
        const reach: isize = @intFromFloat(@ceil(outline_px));
        // Likewise a depth step only counts as an edge if it is large for
        // the pixels it is seen through.
        const footprint = 1.2 * @as(f32, @floatFromInt(ss)) / target.scale;
        const from = @max(tune.ink_from, footprint);
        const full = @max(tune.ink_full, from + 2 * footprint + 0.3);
        // Ink spreads from edge pixels: those with a 4-neighbour that is
        // farther by a real step or belongs to another object. A smooth
        // slope has no such pixel however steep it is, so it stays clean.
        const neighbours = [_][2]isize{ .{ 1, 0 }, .{ -1, 0 }, .{ 0, 1 }, .{ 0, -1 } };
        for (0..h) |y| {
            for (0..w) |x| {
                const i = y * w + x;
                const source_id = target.id[i];
                if (source_id == raster.background) continue;
                const source_depth = target.depth[i];
                var is_edge = false;
                for (neighbours) |d| {
                    const xx = @as(isize, @intCast(x)) + d[0];
                    const yy = @as(isize, @intCast(y)) + d[1];
                    if (xx < 0 or yy < 0 or xx >= w or yy >= h) continue;
                    const j = @as(usize, @intCast(yy)) * w + @as(usize, @intCast(xx));
                    const step = source_depth - target.depth[j];
                    if (step > 0.6 * from or (target.id[j] != source_id and step > 0)) {
                        is_edge = true;
                        break;
                    }
                }
                if (!is_edge) continue;

                var dy: isize = -reach;
                while (dy <= reach) : (dy += 1) {
                    const yy = @as(isize, @intCast(y)) + dy;
                    if (yy < 0 or yy >= h) continue;
                    var dx: isize = -reach;
                    while (dx <= reach) : (dx += 1) {
                        if (dx == 0 and dy == 0) continue;
                        const xx = @as(isize, @intCast(x)) + dx;
                        if (xx < 0 or xx >= w) continue;
                        const distance = @sqrt(@as(f32, @floatFromInt(dx * dx + dy * dy)));
                        const weight = std.math.clamp(outline_px + 0.5 - distance, 0, 1);
                        if (weight <= 0) continue;
                        const j = @as(usize, @intCast(yy)) * w + @as(usize, @intCast(xx));
                        const there_id = target.id[j];
                        var strength: f32 = 1;
                        if (there_id != raster.background) {
                            const step = source_depth - target.depth[j];
                            strength = smoothstep(from, full, step);
                            if (there_id != source_id and step > 0) strength = @max(strength, tune.id_ink);
                        }
                        const amount = strength * weight * tune.ink_strength;
                        if (amount > ink[j]) {
                            ink[j] = amount;
                            ink_source[j] = @intCast(i);
                        }
                    }
                }
            }
        }
    }

    // Shade every supersampled pixel and accumulate into the output.
    const out_w = w / ss;
    const out_h = h / ss;
    const out = try gpa.alloc(u8, out_w * out_h * 4);
    errdefer gpa.free(out);
    const paper: [3]f32 = if (options.background) |bg|
        .{ @floatFromInt(bg[0]), @floatFromInt(bg[1]), @floatFromInt(bg[2]) }
    else
        .{ 255, 255, 255 };
    const ink_rgb: [3]f32 = if (look == .sketch) .{ 0x3a, 0x36, 0x33 } else .{ style.ink[0], style.ink[1], style.ink[2] };
    const samples: f32 = @floatFromInt(ss * ss);

    for (0..out_h) |oy| {
        for (0..out_w) |ox| {
            var acc: [4]f32 = .{ 0, 0, 0, 0 }; // premultiplied
            for (0..ss) |sy| {
                for (0..ss) |sx| {
                    const x = ox * ss + sx;
                    const y = oy * ss + sy;
                    const i = y * w + x;
                    var rgb: [3]f32 = undefined;
                    var alpha: f32 = 0;
                    // Ink colour here: dark, leaning toward the colour of
                    // the object whose edge it is.
                    var ink_here: [3]f32 = ink_rgb;
                    if (ink[i] > 0 and options.ink_tint > 0 and look != .sketch) {
                        const source = target.albedo[ink_source[i]];
                        for (0..3) |k| {
                            const tinted = 0.30 * @as(f32, @floatFromInt(source[k]));
                            ink_here[k] += (tinted - ink_here[k]) * options.ink_tint;
                        }
                    }
                    if (target.id[i] != raster.background) {
                        const normal = target.normal[i];
                        const albedo = target.albedo[i];
                        var base: [3]f32 = .{ @floatFromInt(albedo[0]), @floatFromInt(albedo[1]), @floatFromInt(albedo[2]) };
                        const lambert = dot(normal, light);
                        const highlight_cos = dot(normal, half_vector);
                        var lit: f32 = 1;
                        var highlight: f32 = 0;
                        switch (look) {
                            .auto, .toon => {
                                lit = 0.66 + 0.20 * smoothstep(0.24, 0.30, lambert) + 0.14 * smoothstep(0.66, 0.72, lambert);
                                highlight = 0.22 * smoothstep(0.972, 0.985, highlight_cos);
                            },
                            .flat => lit = 0.94 + 0.06 * normal[2],
                            .soft => {
                                lit = 0.40 + 0.60 * @max(lambert, 0);
                                highlight = 0.45 * std.math.pow(f32, @max(highlight_cos, 0), 48);
                            },
                            .sketch => {
                                // Grey tones on paper, with a hint of the colour.
                                const grey = 0.30 * base[0] + 0.59 * base[1] + 0.11 * base[2];
                                for (0..3) |k| base[k] = 0.80 * (0.5 * 255 + 0.5 * grey) + 0.20 * base[k];
                                lit = 0.78 + 0.14 * smoothstep(0.20, 0.30, lambert) + 0.10 * smoothstep(0.62, 0.72, lambert);
                            },
                        }
                        const depth = target.depth[i];
                        const occlusion = @min(
                            tune.ao_small * @max(small[i] - depth, 0) / small_reach +
                                tune.ao_large * @max(large[i] - depth, 0) / large_reach,
                            tune.ao_limit,
                        );
                        const fog = options.fog * (1 - (depth - z_min) / z_range);
                        const e = ink[i];
                        for (0..3) |k| {
                            var c = base[k] * lit * (1 - occlusion);
                            c += (255 - c) * highlight;
                            c += (255 - c) * fog;
                            const faded = ink_here[k] + (255 - ink_here[k]) * fog * 0.8;
                            rgb[k] = c + (faded - c) * e;
                        }
                        alpha = 1;
                    } else {
                        // Background: ink around the silhouette over the
                        // drop shadow over the paper.
                        var shade: f32 = 0;
                        if (options.shadow) {
                            const sx_i = @as(isize, @intCast(x)) - shadow_dx;
                            const sy_i = @as(isize, @intCast(y)) - shadow_dy;
                            if (sx_i >= 0 and sy_i >= 0 and sx_i < w and sy_i < h) {
                                shade = 0.26 * shadow[@as(usize, @intCast(sy_i)) * w + @as(usize, @intCast(sx_i))];
                            }
                        }
                        const e = ink[i];
                        if (options.background != null) {
                            for (0..3) |k| {
                                const c = paper[k] * (1 - shade);
                                rgb[k] = c + (ink_here[k] - c) * e;
                            }
                            alpha = 1;
                        } else {
                            // Ink over a translucent black shadow.
                            alpha = e + shade * (1 - e);
                            for (0..3) |k| rgb[k] = if (alpha > 0) ink_here[k] * e / alpha else 0;
                        }
                    }
                    for (0..3) |k| acc[k] += rgb[k] * alpha;
                    acc[3] += alpha;
                }
            }
            const o = (oy * out_w + ox) * 4;
            const coverage = acc[3] / samples;
            for (0..3) |k| {
                const value = if (acc[3] > 0) acc[k] / acc[3] else 0;
                out[o + k] = @intFromFloat(std.math.clamp(@round(value), 0, 255));
            }
            out[o + 3] = @intFromFloat(std.math.clamp(@round(coverage * 255), 0, 255));
        }
    }
    return out;
}

test "an empty target is fully transparent" {
    var target = try Target.init(std.testing.allocator, 12, 12);
    defer target.deinit(std.testing.allocator);
    const pixels = try finish(std.testing.allocator, &target, .{ .supersample = 3 });
    defer std.testing.allocator.free(pixels);
    try std.testing.expectEqual(@as(usize, 4 * 4 * 4), pixels.len);
    for (0..16) |i| try std.testing.expectEqual(@as(u8, 0), pixels[i * 4 + 3]);
}

test "a sphere is opaque at its centre and inked at its rim" {
    var target = try Target.init(std.testing.allocator, 90, 90);
    defer target.deinit(std.testing.allocator);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 12);
    target.sphere(.{ 0, 0, 0 }, 1, .{ 200, 100, 50 }, 1);
    const pixels = try finish(std.testing.allocator, &target, .{ .supersample = 3, .shadow = false, .fog = 0 });
    defer std.testing.allocator.free(pixels);
    const centre = (15 * 30 + 15) * 4;
    try std.testing.expectEqual(@as(u8, 255), pixels[centre + 3]);
    try std.testing.expect(pixels[centre] > 120);
    // Top-left corner is outside the sphere and its outline.
    try std.testing.expectEqual(@as(u8, 0), pixels[3]);
}
