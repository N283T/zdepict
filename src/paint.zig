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
    /// Leave the background transparent in a look that has paper of its
    /// own as well. The paper still colours what the look mixes with it:
    /// the fog of a dark look, the tones of `hatch`. A glow reaches out
    /// over the transparency as light of its own colour.
    transparent: bool = false,
    shadow: bool = true,
    /// Strength of the contact shadows; 0 disables them.
    occlusion: f32 = 1,
    /// 0 disables the depth cue.
    fog: f32 = 0.30,
    /// How much an outline takes the colour of the object it outlines:
    /// 0 is plain dark ink, 1 a dark shade of the object's own colour.
    ink_tint: f32 = 0.45,
    /// How readily a step in depth is inked: the look's own thresholds
    /// divided by this, so 2 draws lines at half the step and 0.5 only at
    /// twice it.
    detail: f32 = 1,
    /// How far the shading by light departs from flat colour, where the
    /// look shades that way: 0 is flat, 1 the look's own, 2 twice as deep,
    /// up to 4.
    contrast: f32 = 1,
    /// Multiplies the look's highlight; 0 is matt.
    gloss: f32 = 1,
    /// How far the glow of `neon` reaches, as a multiple of the look's
    /// own; 0 is none.
    glow: f32 = 1,
    /// How heavily `chalk` and `neon` fill their shapes, as a multiple of
    /// the look's own: both leave much of the dark ground showing.
    fill: f32 = 1,
    /// How strong the colours are: 1 is the look's own, 0 none. The pale
    /// looks (`sketch`, `hatch`, `chalk`) keep more of the colour as it
    /// rises; the others grow more or less saturated.
    saturation: f32 = 1,
    /// Side of a cell of the dot screen of `comic`, in output pixels;
    /// `null` is the look's own, which follows the picture's width.
    dot_cell: ?f32 = null,
    /// Multiplies the cell of the dot screen of `comic`, and so its dots.
    dot_scale: f32 = 1,
    /// Colour of the dots of `comic`; `null` darkens the colour they lie on.
    dot_color: ?Rgb = null,
    /// Angle of the rows of the dot screen of `comic`, in degrees from the
    /// picture's x axis.
    dot_angle: f32 = 45,
    /// `comic` in two tones: the flat colour, exactly as given, and the
    /// dots, which are solid ink (or `dot_color`, which then outlines as
    /// well), without shading, gloss or depth fade.
    dots_pure: bool = false,
    /// Spacing of the lines of `hatch`, in output pixels; `null` is the
    /// look's own, which follows the picture's width.
    hatch_gap: ?f32 = null,
    /// Multiplies the spacing of the lines of `hatch`.
    hatch_scale: f32 = 1,
    /// Colour of the lines of `hatch`, and of its outline where `ink`
    /// is not given; `null` is the ink's, tinted as `ink_tint` says.
    hatch_color: ?Rgb = null,
    /// The paper the shapes of `hatch` are printed on, which their own
    /// colour tints; `null` is the background's.
    hatch_paper: ?Rgb = null,
    /// Lay the lines of `hatch` in the light instead of the shade, as on
    /// scraperboard: light lines on dark paper.
    hatch_invert: bool = false,
    /// The angle of the first set of lines of `hatch`, in degrees
    /// anticlockwise from the picture's x axis; the second crosses it at
    /// a right angle and the third runs 45 degrees below it.
    hatch_angle: f32 = 45,
    /// Angles of the first set of lines of `hatch` on chains of their own:
    /// entry k is for the pixels whose tag (`Target.tags`) has class k + 1;
    /// the rest take `hatch_angle`.
    hatch_angles: []const style.HatchAngle = &.{},
    /// A farthest and a nearest depth the depth cue spans besides what is
    /// drawn: pictures laid over one another then fade alike.
    depth: ?[2]f32 = null,
    /// The colour of the ink, in place of the look's own and untinted;
    /// `null` is the look's own.
    ink: ?Rgb = null,
};

/// Side of a cell of the dot screen of `comic` in a picture this many
/// pixels wide, in pixels, before the floor a small picture has.
pub const dot_cell_share = 0.011;

/// Spacing of the lines of `hatch` in a picture this many pixels wide, in
/// pixels, before the floor a small picture has.
pub const hatch_gap_share = 0.0062;

/// How much wider than `outline` the silhouette and the lines between
/// chains are drawn, and how much narrower the lines inside one.
pub const outer_weight: f32 = 1.3;
pub const inner_weight: f32 = 0.75;

/// The outline width, in pixels, a look is drawn with unless another is
/// asked for.
pub fn outlineOf(look: style.Look) f32 {
    if (look == .pixel) return 0.8;
    return 1.4 * tuning(look).ink_width;
}

pub const Tuning = struct {
    ao_small: f32,
    ao_large: f32,
    ao_limit: f32,
    /// Depth step, in Angstroms, where ink starts and where it is full.
    ink_from: f32,
    ink_full: f32,
    /// Ink between different objects at the same depth.
    id_ink: f32,
    ink_strength: f32,
    /// The look's own outline, in units of 1.4 pixels (see `outlineOf`).
    ink_width: f32 = 1,
};

pub fn tuning(look: style.Look) Tuning {
    return switch (look) {
        .auto, .toon => .{ .ao_small = 0.30, .ao_large = 0.40, .ao_limit = 0.42, .ink_from = 0.7, .ink_full = 1.5, .id_ink = 0.9, .ink_strength = 1.0 },
        .flat => .{ .ao_small = 0.45, .ao_large = 0.60, .ao_limit = 0.55, .ink_from = 0.25, .ink_full = 2.6, .id_ink = 1.0, .ink_strength = 1.0 },
        .soft => .{ .ao_small = 0.40, .ao_large = 0.55, .ao_limit = 0.55, .ink_from = 0, .ink_full = 0, .id_ink = 0, .ink_strength = 0 },
        .sketch => .{ .ao_small = 0.35, .ao_large = 0.50, .ao_limit = 0.50, .ink_from = 0.6, .ink_full = 1.4, .id_ink = 1.0, .ink_strength = 1.0 },
        .pixel => .{ .ao_small = 0.20, .ao_large = 0.30, .ao_limit = 0.30, .ink_from = 0.7, .ink_full = 1.5, .id_ink = 1.0, .ink_strength = 1.0 },
        .comic => .{ .ao_small = 0.25, .ao_large = 0.40, .ao_limit = 0.40, .ink_from = 0.5, .ink_full = 1.2, .id_ink = 1.0, .ink_strength = 1.0, .ink_width = 1.5 },
        .hatch => .{ .ao_small = 0.40, .ao_large = 0.60, .ao_limit = 0.55, .ink_from = 0.6, .ink_full = 1.4, .id_ink = 1.0, .ink_strength = 1.0 },
        .blueprint => .{ .ao_small = 0.30, .ao_large = 0.45, .ao_limit = 0.45, .ink_from = 0.6, .ink_full = 1.4, .id_ink = 1.0, .ink_strength = 1.0, .ink_width = 0.9 },
        .chalk => .{ .ao_small = 0.30, .ao_large = 0.45, .ao_limit = 0.45, .ink_from = 0.6, .ink_full = 1.4, .id_ink = 1.0, .ink_strength = 1.0, .ink_width = 1.4 },
        .neon => .{ .ao_small = 0.30, .ao_large = 0.45, .ao_limit = 0.45, .ink_from = 0.6, .ink_full = 1.4, .id_ink = 1.0, .ink_strength = 1.0 },
        .cyber => .{ .ao_small = 0.30, .ao_large = 0.45, .ao_limit = 0.45, .ink_from = 0.6, .ink_full = 1.4, .id_ink = 1.0, .ink_strength = 1.0, .ink_width = 0.9 },
        // No shade and no ink within a body: ink only where bodies meet.
        .silhouette => .{ .ao_small = 0, .ao_large = 0, .ao_limit = 0, .ink_from = 1e6, .ink_full = 2e6, .id_ink = 1.0, .ink_strength = 1.0, .ink_width = 1.2 },
        // No shade; what would be ink within a body and between two is cut.
        .cutout => .{ .ao_small = 0, .ao_large = 0, .ao_limit = 0, .ink_from = 0.7, .ink_full = 1.5, .id_ink = 1.0, .ink_strength = 1.0, .ink_width = 3.0 },
        .sticker => .{ .ao_small = 0.25, .ao_large = 0.35, .ao_limit = 0.36, .ink_from = 0.7, .ink_full = 1.5, .id_ink = 1.0, .ink_strength = 1.0, .ink_width = 1.3 },
        // Its tones are painted as `soft` is, and its edges are characters.
        .ascii => .{ .ao_small = 0.40, .ao_large = 0.55, .ao_limit = 0.55, .ink_from = 0, .ink_full = 0, .id_ink = 0, .ink_strength = 0 },
    };
}

/// The tone of the comic look's screen at a point, 0 (clear) to 1 (ink
/// that covers its cells): it rises evenly as the surface turns from the
/// light, from clear where the light falls face-on to full where it
/// grazes past the far side, and with the contact shade.
fn comicTone(lambert: f32, occlusion: f32) f32 {
    return std.math.clamp((comic_clear_at - lambert) / (comic_clear_at - comic_full_at) + 1.4 * occlusion, 0, 1);
}

/// The radius, in cells, of a round dot of the comic look's screen at
/// this tone: the dot's share of its cell, a disc cut off by the cell's
/// sides once it reaches past them (where it meets the dots beside it), is
/// the tone. A dot stays round as it grows past its cell, so the dots that
/// meet leave scalloped edges and, near a tone of 1, small pointed holes;
/// at 1 it reaches the corners and the cell is solid.
fn comicRadius(tone: f32) f32 {
    const at = std.math.clamp(tone, 0, 1) * (comic_radii.len - 1);
    const below: usize = @intFromFloat(@floor(at));
    if (below + 1 >= comic_radii.len) return comic_radii[comic_radii.len - 1];
    const t = at - @as(f32, @floatFromInt(below));
    return comic_radii[below] + (comic_radii[below + 1] - comic_radii[below]) * t;
}

/// The share of a cell, a unit square, that a disc of this radius at its
/// centre covers.
fn discInCell(r: f64) f64 {
    const whole = std.math.pi * r * r;
    if (r <= 0.5) return whole;
    if (r >= std.math.sqrt1_2) return 1;
    // Less the four caps past the sides.
    const cap = r * r * std.math.acos(0.5 / r) - 0.5 * @sqrt(r * r - 0.25);
    return whole - 4 * cap;
}

/// `comicRadius` at tones 0, 1/128, ... 1.
const comic_radii: [129]f32 = blk: {
    @setEvalBranchQuota(100_000);
    var radii: [129]f32 = undefined;
    for (&radii, 0..) |*radius, k| {
        const tone: f64 = @as(f64, @floatFromInt(k)) / 128;
        var lo: f64 = 0;
        var hi: f64 = std.math.sqrt1_2;
        for (0..40) |_| {
            const mid = 0.5 * (lo + hi);
            if (discInCell(mid) < tone) lo = mid else hi = mid;
        }
        radius.* = @floatCast(hi);
    }
    break :blk radii;
};

/// The comic look's screen is clear where the light falls this square on
/// (face-on it falls at about 0.72).
const comic_clear_at: f32 = 0.72;
/// The comic look's screen is solid where the light grazes this far past
/// the surface.
const comic_full_at: f32 = -0.35;

/// The share of its spacing a line of `hatch` takes, in the direction
/// `layer` (0, 1, 2: laid first to last), where the surface is `dark`
/// (0 lit, 1 in deepest shade). Each direction starts where the one before
/// it is well under way; in the deepest shade, past `hatch_close`, all
/// three swell on until they close up and the ink is solid at 1.
fn hatchWidth(dark: f32, layer: u2) f32 {
    const from = [3]f32{ 0.12, 0.40, 0.66 };
    const full = [3]f32{ 0.62, 0.85, 1.0 };
    const widest = [3]f32{ 0.42, 0.42, 0.40 };
    const width = widest[layer] * std.math.clamp((dark - from[layer]) / (full[layer] - from[layer]), 0, 1);
    return width + (1 - width) * std.math.clamp((dark - hatch_close) / (1 - hatch_close), 0, 1);
}

/// The shade past which the lines of `hatch` close up into solid ink.
const hatch_close: f32 = 0.9;

/// How much of the ink a line of `hatch` lays where the surface is `dark`:
/// most of it, and all of it in the deepest shade, where the lines close.
fn hatchInk(dark: f32) f32 {
    return 0.85 + 0.15 * std.math.clamp((dark - 0.66) / (1 - 0.66), 0, 1);
}

/// Whether `at` lies on a line of a set `gap` apart that takes `width` of
/// the spacing, centred in it.
fn hatchLine(at: f32, gap: f32, width: f32) bool {
    return width > 0 and @abs(phase(at, gap) - 0.5) < 0.5 * width;
}

pub fn smoothstep(lo: f32, hi: f32, x: f32) f32 {
    if (hi <= lo) return if (x >= hi) 1 else 0;
    const t = std.math.clamp((x - lo) / (hi - lo), 0, 1);
    return t * t * (3 - 2 * t);
}

/// One box-blur pass along each axis, `src` to `dst` via `tmp`. `sums` is
/// scratch of `width` values. Both passes walk the image row by row.
fn boxBlur(src: []const f32, dst: []f32, tmp: []f32, sums: []f32, width: usize, height: usize, radius: usize) void {
    if (radius == 0) {
        @memcpy(dst, src);
        return;
    }
    const inv_window: f32 = 1.0 / @as(f32, @floatFromInt(2 * radius + 1));
    for (0..height) |y| {
        const row = src[y * width ..][0..width];
        const out = tmp[y * width ..][0..width];
        var sum: f32 = 0;
        var k: isize = -@as(isize, @intCast(radius));
        while (k <= @as(isize, @intCast(radius))) : (k += 1) {
            sum += row[@intCast(std.math.clamp(k, 0, @as(isize, @intCast(width - 1))))];
        }
        for (0..width) |x| {
            out[x] = sum * inv_window;
            const add = @min(x + radius + 1, width - 1);
            const drop = if (x >= radius) x - radius else 0;
            sum += row[add] - row[drop];
        }
    }
    // Vertical: one running sum per column, advanced a row at a time.
    @memset(sums, 0);
    var k: isize = -@as(isize, @intCast(radius));
    while (k <= @as(isize, @intCast(radius))) : (k += 1) {
        const y: usize = @intCast(std.math.clamp(k, 0, @as(isize, @intCast(height - 1))));
        for (sums, tmp[y * width ..][0..width]) |*sum, value| sum.* += value;
    }
    for (0..height) |y| {
        const out = dst[y * width ..][0..width];
        for (out, sums) |*o, sum| o.* = sum * inv_window;
        const add = tmp[@min(y + radius + 1, height - 1) * width ..][0..width];
        const drop = tmp[(if (y >= radius) y - radius else 0) * width ..][0..width];
        for (sums, add, drop) |*sum, a, d| sum.* += a - d;
    }
}

/// Three box passes approximate a Gaussian.
fn blurExact(gpa: Allocator, src: []const f32, width: usize, height: usize, radius: usize) Allocator.Error![]f32 {
    const out = try gpa.alloc(f32, src.len);
    errdefer gpa.free(out);
    const tmp = try gpa.alloc(f32, src.len);
    defer gpa.free(tmp);
    const mid = try gpa.alloc(f32, src.len);
    defer gpa.free(mid);
    const sums = try gpa.alloc(f32, width);
    defer gpa.free(sums);
    boxBlur(src, out, tmp, sums, width, height, radius);
    boxBlur(out, mid, tmp, sums, width, height, radius);
    boxBlur(mid, out, tmp, sums, width, height, radius);
    return out;
}

/// A blur of `radius`, the same size as `src`. A wide blur has no detail
/// finer than its radius, so it is computed on a reduced copy of the image
/// and stretched back, which costs a fraction of the full-size passes.
pub fn blur(gpa: Allocator, src: []const f32, width: usize, height: usize, radius: usize) Allocator.Error![]f32 {
    const factor: usize = if (radius >= 12) 4 else if (radius >= 5) 2 else 1;
    if (factor == 1 or width < 4 * factor or height < 4 * factor) return blurExact(gpa, src, width, height, radius);

    const small_w = (width + factor - 1) / factor;
    const small_h = (height + factor - 1) / factor;
    const reduced = try gpa.alloc(f32, small_w * small_h);
    defer gpa.free(reduced);
    for (0..small_h) |sy| {
        const y0 = sy * factor;
        const y1 = @min(y0 + factor, height);
        for (0..small_w) |sx| {
            const x0 = sx * factor;
            const x1 = @min(x0 + factor, width);
            var sum: f32 = 0;
            for (y0..y1) |y| {
                for (src[y * width + x0 .. y * width + x1]) |value| sum += value;
            }
            reduced[sy * small_w + sx] = sum / @as(f32, @floatFromInt((y1 - y0) * (x1 - x0)));
        }
    }
    const blurred = try blurExact(gpa, reduced, small_w, small_h, @max(1, radius / factor));
    defer gpa.free(blurred);

    // Stretch back with bilinear interpolation between reduced pixels,
    // whose centres sit at (i + 0.5) * factor.
    const out = try gpa.alloc(f32, src.len);
    const inv: f32 = 1.0 / @as(f32, @floatFromInt(factor));
    for (0..height) |y| {
        const fy = @max((@as(f32, @floatFromInt(y)) + 0.5) * inv - 0.5, 0);
        const y0: usize = @min(@as(usize, @intFromFloat(fy)), small_h - 1);
        const y1 = @min(y0 + 1, small_h - 1);
        const ty = fy - @as(f32, @floatFromInt(y0));
        const row0 = blurred[y0 * small_w ..][0..small_w];
        const row1 = blurred[y1 * small_w ..][0..small_w];
        for (0..width) |x| {
            const fx = @max((@as(f32, @floatFromInt(x)) + 0.5) * inv - 0.5, 0);
            const x0: usize = @min(@as(usize, @intFromFloat(fx)), small_w - 1);
            const x1 = @min(x0 + 1, small_w - 1);
            const tx = fx - @as(f32, @floatFromInt(x0));
            const top = row0[x0] + (row0[x1] - row0[x0]) * tx;
            const bottom = row1[x0] + (row1[x1] - row1[x0]) * tx;
            out[y * width + x] = top + (bottom - top) * ty;
        }
    }
    return out;
}

/// The paper of the `ascii` look: a terminal's dark grey.
pub const ascii_paper: Rgb = .{ 0x12, 0x14, 0x18 };

/// The background a look brings with it when the caller names none.
pub fn defaultBackground(look: style.Look) ?Rgb {
    return switch (look) {
        .blueprint => .{ 0x1c, 0x4a, 0x86 },
        .chalk => .{ 0x26, 0x34, 0x2d },
        .neon => .{ 0x06, 0x07, 0x0f },
        .cyber => cyber_paper,
        .hatch => .{ 0xf4, 0xef, 0xe3 },
        .ascii => ascii_paper,
        else => null,
    };
}

/// The white border of the `sticker` look reaches as far from the
/// silhouette as the blurred cover stays above this: about one and a
/// quarter of the blur's width, and across any gap narrower than twice
/// that. Gaps it leaves open inside the shape are filled all the same.
pub const sticker_border_at: f32 = 0.10;

/// How much of a sample `cover` away from the silhouette is border.
fn stickerBorder(cover: f32) f32 {
    return smoothstep(sticker_border_at - 0.008, sticker_border_at + 0.008, cover);
}

fn isDark(look: style.Look) bool {
    return look == .blueprint or look == .chalk or look == .neon or look == .cyber;
}

/// The looks whose ink glows.
fn glows(look: style.Look) bool {
    return look == .neon or look == .cyber;
}

/// The dark blue display `cyber` is shown on.
pub const cyber_paper: Rgb = .{ 0x05, 0x0a, 0x16 };

/// The colour of the grid, the corner marks and the rim light of `cyber`.
const cyber_cyan: [3]f32 = .{ 0x2e, 0xe6, 0xff };

/// The period of the scan lines of `cyber` in a picture this many pixels
/// high, in pixels, before the floor a small picture has.
pub const cyber_scan_share = 0.0045;

/// How far `cyber` pulls red and blue apart, as a share of the picture's
/// width, before the floor of one pixel.
pub const cyber_fringe_share = 0.0013;

/// How much of a row of `cyber` its scan line darkens, by where it lies
/// in its period: the lower third of the period is dimmed.
fn scanLine(y: f32, period: f32) f32 {
    const at = phase(y, period);
    return 1 - 0.42 * smoothstep(0.58, 0.68, at) * (1 - smoothstep(0.92, 1.0, at));
}

/// The corner marks of `cyber`'s frame, as a share of a pixel covered:
/// an L at each corner of the picture, set in from its edges.
fn cornerMark(x: f32, y: f32, w: f32, h: f32, line: f32) f32 {
    const short = @min(w, h);
    const inset = 0.035 * short;
    const arm = 0.07 * short;
    const dx = @min(x - inset, w - inset - x);
    const dy = @min(y - inset, h - inset - y);
    if (dx < 0 or dy < 0 or dx > arm or dy > arm) return 0;
    return if (dx < line or dy < line) 1 else 0;
}

/// A repeatable value in 0..1 for a pixel: the grain of chalk.
fn grain(x: usize, y: usize) f32 {
    var h: u32 = @truncate(x *% 0x9E3779B1 +% y *% 0x85EBCA77);
    h ^= h >> 15;
    h *%= 0x2C1B3C6D;
    h ^= h >> 12;
    h *%= 0x297A2D39;
    h ^= h >> 15;
    return @as(f32, @floatFromInt(h & 0xffff)) / 65535.0;
}

/// How far `x` is into its period of `period`, 0..1.
fn phase(x: f32, period: f32) f32 {
    const t = x / period;
    return t - @floor(t);
}

pub const light = normalized(.{ -0.42, 0.56, 0.72 });
pub const half_vector = normalized(.{ light[0], light[1], light[2] + 1 });

fn normalized(v: [3]f32) [3]f32 {
    const len = @sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    return .{ v[0] / len, v[1] / len, v[2] / len };
}

pub fn dot(a: [3]f32, b: [3]f32) f32 {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

/// The width of the outline in samples, before its two weights.
pub fn inkWidth(target: *const Target, options: Options) f32 {
    // An outline is never wider than 0.6 A of structure: at the scale of a
    // virus capsid a 1.4 px line would be wider than the atoms it outlines
    // and the picture would be all ink.
    const requested_px = options.outline * @as(f32, @floatFromInt(options.supersample));
    // The gaps of `cutout` take from what they part, so they are held to less.
    const widest: f32 = if (options.look == .cutout) 0.4 else 0.6;
    return if (requested_px > 0) @min(requested_px, @max(widest * target.scale, 1.0)) else 0;
}

/// Lays the outline over `target`: how strongly each sample is inked, 0 to
/// 1, into `ink`, and the sample whose edge inks it, for its tint, into
/// `ink_source`. `ink` is zero to begin with.
pub fn layInk(gpa: Allocator, target: *const Target, tune: Tuning, options: Options, ink: []f32, ink_source: []u32) Allocator.Error!void {
    const w = target.width;
    const h = target.height;
    const ss: usize = options.supersample;
    const outline_px = inkWidth(target, options);
    // Lines have two weights: the silhouette and the edges between chains
    // and groups are heavier than the folds inside one, so that a chain
    // still reads as one body when the picture is small.
    const inner_px = outline_px * inner_weight;
    const outer_px = outline_px * outer_weight;
    if (outline_px > 0 and tune.ink_strength > 0) {
        const reach: isize = @intFromFloat(@ceil(outer_px + 0.5));
        // Likewise a depth step only counts as an edge if it is large for
        // the pixels it is seen through.
        const footprint = 1.2 * @as(f32, @floatFromInt(ss)) / target.scale;
        const detail = std.math.clamp(options.detail, 0.1, 10);
        const from = @max(tune.ink_from / detail, footprint);
        const full = @max(tune.ink_full / detail, from + 2 * footprint + 0.3);
        // Ink spreads from edge pixels: those with a 4-neighbour that is
        // farther by a real step or belongs to another object. A smooth
        // slope has no such pixel however steep it is, so it stays clean.
        const neighbours = [_][2]isize{ .{ 1, 0 }, .{ -1, 0 }, .{ 0, 1 }, .{ 0, -1 } };
        // The pixels an edge pixel inks, and how strongly: a disc of the
        // line's width with a soft rim, inner and outer.
        const Tap = struct { dx: isize, dy: isize, inner: f32, outer: f32 };
        var taps: std.ArrayList(Tap) = .empty;
        defer taps.deinit(gpa);
        {
            var dy: isize = -reach;
            while (dy <= reach) : (dy += 1) {
                var dx: isize = -reach;
                while (dx <= reach) : (dx += 1) {
                    if (dx == 0 and dy == 0) continue;
                    const distance = @sqrt(@as(f32, @floatFromInt(dx * dx + dy * dy)));
                    const outer = std.math.clamp(outer_px + 0.5 - distance, 0, 1);
                    const inner = std.math.clamp(inner_px + 0.5 - distance, 0, 1);
                    if (outer > 0) try taps.append(gpa, .{ .dx = dx, .dy = dy, .inner = inner, .outer = outer });
                }
            }
        }
        for (0..h) |y| {
            for (0..w) |x| {
                const i = y * w + x;
                const source_id = target.id[i];
                if (source_id == raster.background) continue;
                const source_depth = target.depth[i];
                var is_edge = false;
                var between = false;
                for (neighbours) |d| {
                    const xx = @as(isize, @intCast(x)) + d[0];
                    const yy = @as(isize, @intCast(y)) + d[1];
                    if (xx < 0 or yy < 0 or xx >= w or yy >= h) continue;
                    const j = @as(usize, @intCast(yy)) * w + @as(usize, @intCast(xx));
                    const step = source_depth - target.depth[j];
                    if (target.id[j] != source_id and step > 0) {
                        is_edge = true;
                        between = true;
                        break;
                    }
                    if (step > 0.6 * from) is_edge = true;
                }
                if (!is_edge) continue;

                for (taps.items) |tap| {
                    const yy = @as(isize, @intCast(y)) + tap.dy;
                    const xx = @as(isize, @intCast(x)) + tap.dx;
                    if (yy < 0 or yy >= h or xx < 0 or xx >= w) continue;
                    const j = @as(usize, @intCast(yy)) * w + @as(usize, @intCast(xx));
                    const there_id = target.id[j];
                    var strength: f32 = 1;
                    if (there_id != raster.background) {
                        const step = source_depth - target.depth[j];
                        strength = smoothstep(from, full, step);
                        if (there_id != source_id and step > 0) strength = @max(strength, tune.id_ink);
                    }
                    const weight = if (between) tap.outer else tap.inner;
                    if (weight == 0) continue;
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

/// How `toon` is lit: what is left of the colour in the shade, and what
/// the middle and the full tone add to it, each from where the cosine of
/// the light passes its step; and its highlight. The shaded SVG
/// (`shaded.zig`) draws the same tones as shapes.
pub const toon_tones: [3]f32 = .{ 0.66, 0.20, 0.14 };
pub const toon_steps: [2][2]f32 = .{ .{ 0.24, 0.30 }, .{ 0.66, 0.72 } };
pub const toon_gloss: f32 = 0.22;
pub const toon_gloss_step: [2]f32 = .{ 0.972, 0.985 };

/// How `flat` is lit where the surface's normal has this component toward
/// the viewer.
pub fn flatLit(toward: f32) f32 {
    return 0.94 + 0.06 * toward;
}

/// `base` as strongly coloured as `strength` says: 0 is grey, 1 as it is.
pub fn saturated(base: [3]f32, strength: f32) [3]f32 {
    if (strength == 1) return base;
    const grey = 0.30 * base[0] + 0.59 * base[1] + 0.11 * base[2];
    var out: [3]f32 = undefined;
    for (0..3) |k| out[k] = std.math.clamp(grey + (base[k] - grey) * strength, 0, 255);
    return out;
}

/// `plain` ink leaning by `tint` to a dark shade of the colour it outlines.
pub fn tintedInk(plain: [3]f32, source: [3]f32, tint: f32) [3]f32 {
    var out = plain;
    for (0..3) |k| out[k] += (0.30 * source[k] - out[k]) * tint;
    return out;
}

/// The nearest and farthest depth drawn, widened to what `given` spans;
/// `null` when nothing is drawn.
pub fn depthSpan(target: *const Target, given: ?[2]f32) ?[2]f32 {
    var z_min = std.math.inf(f32);
    var z_max = -std.math.inf(f32);
    for (target.depth, target.id) |d, id| {
        if (id == raster.background) continue;
        z_min = @min(z_min, d);
        z_max = @max(z_max, d);
    }
    if (z_min > z_max) return null;
    if (given) |g| {
        z_min = @min(z_min, g[0]);
        z_max = @max(z_max, g[1]);
    }
    return .{ z_min, z_max };
}

/// The contact shadows: how much deeper each sample lies than what is
/// around it, at a small and a large reach.
pub const Contact = struct {
    small: []f32,
    large: []f32,
    small_reach: f32,
    large_reach: f32,

    /// `z_min` is the depth the background is taken to lie at.
    pub fn of(gpa: Allocator, target: *const Target, z_min: f32) Allocator.Error!Contact {
        const w = target.width;
        const h = target.height;
        // Depth with the background pushed to the far plane, for the blurs.
        const filled = try gpa.alloc(f32, w * h);
        defer gpa.free(filled);
        for (target.depth, target.id, filled) |d, id, *f| f.* = if (id != raster.background) d else z_min;
        const width_f: f32 = @floatFromInt(w);
        const small_px = @max(1.6 * target.scale, 0.004 * width_f);
        const large_px = @max(6.0 * target.scale, 0.022 * width_f);
        // A box blur of radius r applied three times has a standard deviation of
        // about r; use a third of the wanted reach per pass.
        const small = try blur(gpa, filled, w, h, @max(1, @as(usize, @intFromFloat(small_px / 2))));
        errdefer gpa.free(small);
        const large = try blur(gpa, filled, w, h, @max(1, @as(usize, @intFromFloat(large_px / 2))));
        return .{ .small = small, .large = large, .small_reach = small_px / target.scale, .large_reach = large_px / target.scale };
    }

    pub fn deinit(self: *Contact, gpa: Allocator) void {
        gpa.free(self.small);
        gpa.free(self.large);
    }

    /// How far sample `i`, at `depth`, is darkened, 0 to `tune.ao_limit`.
    pub fn at(self: *const Contact, tune: Tuning, i: usize, depth: f32) f32 {
        return @min(
            tune.ao_small * @max(self.small[i] - depth, 0) / self.small_reach +
                tune.ao_large * @max(self.large[i] - depth, 0) / self.large_reach,
            tune.ao_limit,
        );
    }
};

/// The drop shadow: the cover of the picture, blurred and moved right and
/// down.
pub const Shadow = struct {
    /// How dark it is where the cover is whole.
    pub const strength: f32 = 0.26;

    cover: []const f32,
    width: usize,
    height: usize,
    dx: isize,
    dy: isize,

    pub fn of(cover: []const f32, width: usize, height: usize) Shadow {
        const width_f: f32 = @floatFromInt(width);
        return .{ .cover = cover, .width = width, .height = height, .dx = @intFromFloat(0.012 * width_f), .dy = @intFromFloat(0.020 * width_f) };
    }

    /// The radius the cover is blurred with, in a picture this many samples
    /// wide.
    pub fn radius(width: usize) usize {
        return @max(1, @as(usize, @intFromFloat(0.012 * @as(f32, @floatFromInt(width)))));
    }

    /// The cover that shades sample (`x`, `y`). Past the picture's edge
    /// the shadow is that of the edge: what is cut off there goes on.
    pub fn at(self: Shadow, x: usize, y: usize) f32 {
        const from_x: usize = @intCast(std.math.clamp(@as(isize, @intCast(x)) - self.dx, 0, @as(isize, @intCast(self.width)) - 1));
        const from_y: usize = @intCast(std.math.clamp(@as(isize, @intCast(y)) - self.dy, 0, @as(isize, @intCast(self.height)) - 1));
        return self.cover[from_y * self.width + from_x];
    }
};

/// What the `cutout` look cuts away of what `target` holds: a gap in the
/// part behind wherever another passes in front of it. The caller owns the
/// result, one for each sample.
pub fn gaps(gpa: Allocator, target: *const Target, options: Options) Allocator.Error![]bool {
    const ink = try gpa.alloc(f32, target.id.len);
    defer gpa.free(ink);
    @memset(ink, 0);
    const ink_source = try gpa.alloc(u32, target.id.len);
    defer gpa.free(ink_source);
    try layInk(gpa, target, tuning(.cutout), options, ink, ink_source);
    return gapsIn(gpa, target, ink, inkWidth(target, options));
}

/// The gaps where `ink`, the outline of `target`, is at least half there: a
/// knife cuts or does not. A scrap of a body that the gaps leave beside
/// them, smaller than twice the square of the gap's width, goes with them:
/// it would read as dirt.
fn gapsIn(gpa: Allocator, target: *const Target, ink: []const f32, outline_px: f32) Allocator.Error![]bool {
    const w = target.width;
    const cut = try gpa.alloc(bool, ink.len);
    errdefer gpa.free(cut);
    for (cut, ink, target.id) |*c, amount, id| c.* = id != raster.background and amount >= 0.5;

    const gap = outline_px * inner_weight;
    const least: usize = @intFromFloat(2 * gap * gap);
    const seen = try gpa.dupe(bool, cut);
    defer gpa.free(seen);
    var members: std.ArrayList(u32) = .empty;
    defer members.deinit(gpa);
    for (0..cut.len) |start| {
        const id = target.id[start];
        if (id == raster.background or seen[start]) continue;
        members.clearRetainingCapacity();
        try members.append(gpa, @intCast(start));
        seen[start] = true;
        // Whether a gap in the same body made this piece: a small thing
        // that is whole, such as an ion, is no scrap.
        var beside = false;
        var at: usize = 0;
        while (at < members.items.len) : (at += 1) {
            const i = members.items[at];
            const x = i % w;
            const around = [4]?usize{
                if (x > 0) i - 1 else null,
                if (x + 1 < w) i + 1 else null,
                if (i >= w) i - w else null,
                if (i + w < cut.len) i + w else null,
            };
            for (around) |next| {
                const j = next orelse continue;
                if (target.id[j] != id) continue;
                if (cut[j]) beside = true;
                if (seen[j]) continue;
                seen[j] = true;
                try members.append(gpa, @intCast(j));
            }
        }
        if (!beside or members.items.len >= least) continue;
        for (members.items) |i| cut[i] = true;
    }
    return cut;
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

    const span = depthSpan(target, options.depth);
    const empty = span == null;
    const z_min, const z_max = span orelse .{ 0, 1 };
    const z_range = @max(z_max - z_min, 1e-3);

    const mask = try gpa.alloc(f32, n);
    defer gpa.free(mask);
    for (target.id, mask) |id, *m| m.* = if (id != raster.background) 1 else 0;
    const width_f: f32 = @floatFromInt(w);
    var contact = try Contact.of(gpa, target, z_min);
    defer contact.deinit(gpa);

    var shadow: []f32 = &.{};
    defer gpa.free(shadow);
    // The cover, blurred: the drop shadow, and the sticker's border.
    if (options.shadow or look == .sticker) shadow = try blur(gpa, mask, w, h, Shadow.radius(w));
    const cast: Shadow = .of(shadow, w, h);

    // A sticker is cut around its outside only: a gap that the border does
    // not close but that is shut in on every side is border too, unless it
    // is a hole wider than three times the border. `outside` marks the
    // samples that the picture's edge reaches without crossing the border,
    // and those holes.
    var outside: []bool = &.{};
    defer gpa.free(outside);
    if (look == .sticker) {
        outside = try gpa.alloc(bool, n);
        @memset(outside, false);
        var stack: std.ArrayList(u32) = .empty;
        defer stack.deinit(gpa);
        const Fill = struct {
            fn push(list: *std.ArrayList(u32), a: Allocator, seen: []bool, cover: []const f32, i: usize) Allocator.Error!void {
                if (seen[i] or cover[i] >= sticker_border_at + 0.008) return;
                seen[i] = true;
                try list.append(a, @intCast(i));
            }
            /// Pushes the four neighbours of sample `i`.
            fn around(list: *std.ArrayList(u32), a: Allocator, seen: []bool, cover: []const f32, width: usize, height: usize, i: usize) Allocator.Error!void {
                const x = i % width;
                const y = i / width;
                if (x > 0) try push(list, a, seen, cover, i - 1);
                if (x + 1 < width) try push(list, a, seen, cover, i + 1);
                if (y > 0) try push(list, a, seen, cover, i - width);
                if (y + 1 < height) try push(list, a, seen, cover, i + width);
            }
            /// Marks in `seen` all that the samples on `list` reach.
            fn spread(list: *std.ArrayList(u32), a: Allocator, seen: []bool, cover: []const f32, width: usize, height: usize) Allocator.Error!void {
                while (list.pop()) |i| try around(list, a, seen, cover, width, height, i);
            }
        };
        for (0..w) |x| {
            try Fill.push(&stack, gpa, outside, shadow, x);
            try Fill.push(&stack, gpa, outside, shadow, (h - 1) * w + x);
        }
        for (0..h) |y| {
            try Fill.push(&stack, gpa, outside, shadow, y * w);
            try Fill.push(&stack, gpa, outside, shadow, y * w + w - 1);
        }
        try Fill.spread(&stack, gpa, outside, shadow, w, h);
        // A hole too large to be a gap, such as the middle of a ring, is
        // cut out like the outside, with the border along its rim.
        const reach = 0.012 * width_f;
        const hole_area: usize = @intFromFloat(std.math.pi * 9 * reach * reach);
        const seen = try gpa.dupe(bool, outside);
        defer gpa.free(seen);
        var members: std.ArrayList(u32) = .empty;
        defer members.deinit(gpa);
        for (0..n) |start| {
            if (seen[start] or shadow[start] >= sticker_border_at + 0.008) continue;
            members.clearRetainingCapacity();
            try Fill.push(&stack, gpa, seen, shadow, start);
            while (stack.pop()) |i| {
                try members.append(gpa, i);
                try Fill.around(&stack, gpa, seen, shadow, w, h, i);
            }
            if (members.items.len < hole_area) continue;
            for (members.items) |i| outside[i] = true;
        }
    }

    // Ink.
    const ink = try gpa.alloc(f32, n);
    defer gpa.free(ink);
    @memset(ink, 0);
    // Pixel whose edge inked each pixel, for tinting.
    const ink_source = try gpa.alloc(u32, n);
    defer gpa.free(ink_source);
    @memset(ink_source, 0);
    try layInk(gpa, target, tune, options, ink, ink_source);
    // The gaps of `cutout`: what is cut away is as empty as the background,
    // and the ink that says where is not drawn.
    var cut: []const bool = &.{};
    defer gpa.free(cut);
    if (look == .cutout) {
        cut = try gapsIn(gpa, target, ink, inkWidth(target, options));
        @memset(ink, 0);
    }

    // Shade every supersampled pixel and accumulate into the output.
    const out_w = w / ss;
    const out_h = h / ss;
    const out = try gpa.alloc(u8, out_w * out_h * 4);
    errdefer gpa.free(out);
    const papered: ?Rgb = options.background orelse defaultBackground(look);
    const background: ?Rgb = if (options.transparent) null else papered;
    const paper: [3]f32 = if (papered) |bg|
        .{ @floatFromInt(bg[0]), @floatFromInt(bg[1]), @floatFromInt(bg[2]) }
    else
        .{ 255, 255, 255 };
    const dark = isDark(look);
    // What distance fades into: the paper of a dark look, white otherwise.
    const far: [3]f32 = if (dark) paper else .{ 255, 255, 255 };
    // Pure dots of a colour of their own outline in it too: two inks are
    // not two tones.
    const own_ink = options.ink orelse if (look == .comic and options.dots_pure) options.dot_color else null;
    const plain_ink: [3]f32 = if (own_ink) |given| .{ @floatFromInt(given[0]), @floatFromInt(given[1]), @floatFromInt(given[2]) } else switch (look) {
        .sketch, .hatch => .{ 0x3a, 0x36, 0x33 },
        .comic => .{ 0x12, 0x12, 0x16 },
        .blueprint => .{ 0xee, 0xf4, 0xff },
        else => .{ style.ink[0], style.ink[1], style.ink[2] },
    };
    const tinted = options.ink == null and (look == .toon or look == .flat or look == .soft or look == .pixel or look == .sticker or look == .silhouette or look == .hatch);
    const hatch_ink: ?[3]f32 = if (options.hatch_color) |given| .{ @floatFromInt(given[0]), @floatFromInt(given[1]), @floatFromInt(given[2]) } else null;
    const hatch_paper: [3]f32 = if (options.hatch_paper) |given| .{ @floatFromInt(given[0]), @floatFromInt(given[1]), @floatFromInt(given[2]) } else paper;
    const samples: f32 = @floatFromInt(ss * ss);
    const ss_f: f32 = @floatFromInt(ss);
    const out_w_f: f32 = @floatFromInt(out_w);
    // Screen patterns are sized in output pixels so that they look the same
    // at any supersampling.
    const dot_cell = (options.dot_cell orelse @max(4.0, dot_cell_share * out_w_f)) * std.math.clamp(options.dot_scale, 0.2, 5) * ss_f;
    const hatch_gap = (options.hatch_gap orelse @max(3.5, hatch_gap_share * out_w_f)) * std.math.clamp(options.hatch_scale, 0.2, 5) * ss_f;
    const grid_minor = @max(8.0, @round(0.02 * out_w_f)) * ss_f;
    const scan_period = @max(3.0, @round(cyber_scan_share * @as(f32, @floatFromInt(out_h))));
    const dot_turn = std.math.degreesToRadians(options.dot_angle);
    const dot_cos = @cos(dot_turn);
    const dot_sin = @sin(dot_turn);
    // The normals of the three sets of lines of `hatch`, in the picture's
    // rows from the top: the lines run at `hatch_angle`, a right angle
    // from it and 45 degrees below it.
    // One such three for each class of chain (`hatch_angles`), the first
    // for the rest.
    const classes = @min(options.hatch_angles.len, style.max_hatch_angles) + 1;
    const hatch_normals = try gpa.alloc([3][2]f32, classes);
    defer gpa.free(hatch_normals);
    for (hatch_normals, 0..) |*three, class| {
        const angle = if (class == 0) options.hatch_angle else options.hatch_angles[class - 1].angle;
        for (three, [3]f32{ 0, 90, -45 }) |*normal, offset| {
            const across = std.math.degreesToRadians(90 - (angle + offset));
            normal.* = .{ @cos(across), @sin(across) };
        }
    }
    const tags = target.tags;
    const dot_ink: ?[3]f32 = if (options.dot_color) |given| .{ @floatFromInt(given[0]), @floatFromInt(given[1]), @floatFromInt(given[2]) } else null;
    // A shadow would show grey through the gaps of `cutout`.
    const use_shadow = options.shadow and !dark and look != .hatch and look != .cutout;

    // The tone of the comic look's screen: the shade by light and contact,
    // blurred over about a cell (a standard deviation of half a cell)
    // within what is drawn, so that the empty ground does not lighten it.
    var comic_tone: []f32 = &.{};
    defer gpa.free(comic_tone);
    if (look == .comic and !empty) {
        const raw = try gpa.alloc(f32, n);
        defer gpa.free(raw);
        for (raw, 0..) |*value, i| {
            if (target.id[i] == raster.background) {
                value.* = 0;
                continue;
            }
            const occlusion = options.occlusion * contact.at(tune, i, target.depth[i]);
            value.* = comicTone(dot(target.normal[i], light), occlusion);
        }
        const radius = @max(1, @as(usize, @intFromFloat(0.5 * dot_cell)));
        comic_tone = try blur(gpa, raw, w, h, radius);
        const cover = try blur(gpa, mask, w, h, radius);
        defer gpa.free(cover);
        for (comic_tone, cover) |*value, share| value.* = if (share > 1e-3) @min(value.* / share, 1) else 0;
    }

    // Colour of the ink at each pixel that has any.
    const InkColor = struct {
        fn of(l: style.Look, plain: [3]f32, source: Rgb, tint: f32, with_tint: bool) [3]f32 {
            var c = plain;
            const src: [3]f32 = .{ @floatFromInt(source[0]), @floatFromInt(source[1]), @floatFromInt(source[2]) };
            switch (l) {
                .neon => for (0..3) |k| {
                    c[k] = src[k] + (255 - src[k]) * 0.30;
                },
                // Light the colour of what it outlines, leaning to cyan.
                .cyber => for (0..3) |k| {
                    const lit = src[k] + (255 - src[k]) * 0.40;
                    c[k] = lit + (cyber_cyan[k] - lit) * 0.25;
                },
                .chalk => for (0..3) |k| {
                    c[k] = src[k] + (255 - src[k]) * 0.62;
                },
                else => if (with_tint and tint > 0) {
                    c = tintedInk(plain, src, tint);
                },
            }
            return c;
        }
    };

    // Neon and cyber: the ink glows. The glow is the ink's own colour, blurred.
    var glow: [3][]f32 = .{ &.{}, &.{}, &.{} };
    defer for (glow) |channel| gpa.free(channel);
    if (glows(look) and !empty and options.glow > 0) {
        const raw = try gpa.alloc(f32, n);
        defer gpa.free(raw);
        const radius = @max(2, @as(usize, @intFromFloat(0.006 * width_f * options.glow)));
        for (0..3) |k| {
            for (raw, 0..) |*value, i| {
                value.* = if (ink[i] > 0)
                    ink[i] * InkColor.of(look, plain_ink, target.albedo[ink_source[i]], 0, false)[k]
                else
                    0;
            }
            glow[k] = try blur(gpa, raw, w, h, radius);
        }
    }

    for (0..out_h) |oy| {
        for (0..out_w) |ox| {
            var acc: [4]f32 = .{ 0, 0, 0, 0 }; // premultiplied
            for (0..ss) |sy| {
                for (0..ss) |sx| {
                    const x = ox * ss + sx;
                    const y = oy * ss + sy;
                    const i = y * w + x;
                    const xf: f32 = @floatFromInt(x);
                    const yf: f32 = @floatFromInt(y);
                    var rgb: [3]f32 = undefined;
                    var alpha: f32 = 0;
                    var e = ink[i];
                    const ink_here: [3]f32 = if (e > 0 and options.ink == null)
                        (if (look == .hatch and hatch_ink != null) hatch_ink.? else InkColor.of(look, plain_ink, target.albedo[ink_source[i]], options.ink_tint, tinted))
                    else
                        plain_ink;
                    if (look == .chalk) e *= 0.60 + 0.40 * grain(x * 2 / ss, y * 2 / ss);

                    if (target.id[i] != raster.background and !(cut.len > 0 and cut[i])) {
                        const normal = target.normal[i];
                        const albedo = target.albedo[i];
                        var base: [3]f32 = .{ @floatFromInt(albedo[0]), @floatFromInt(albedo[1]), @floatFromInt(albedo[2]) };
                        const lambert = dot(normal, light);
                        const highlight_cos = dot(normal, half_vector);
                        const depth = target.depth[i];
                        const occlusion = options.occlusion * contact.at(tune, i, depth);
                        var fog = options.fog * (1 - (depth - z_min) / z_range);
                        // How much of the pixel the lines of `hatch` cover.
                        var lines: f32 = 0;
                        var lit: f32 = 1;
                        var highlight: f32 = 0;
                        var c: [3]f32 = undefined;
                        const strength = options.saturation;
                        const pale = look == .sketch or look == .hatch or look == .chalk;
                        if (!pale and look != .blueprint) base = saturated(base, strength);
                        switch (look) {
                            .auto, .toon, .pixel => {
                                lit = toon_tones[0] + toon_tones[1] * smoothstep(toon_steps[0][0], toon_steps[0][1], lambert) + toon_tones[2] * smoothstep(toon_steps[1][0], toon_steps[1][1], lambert);
                                highlight = toon_gloss * smoothstep(toon_gloss_step[0], toon_gloss_step[1], highlight_cos);
                            },
                            .silhouette, .cutout => fog = 0,
                            .sticker => {
                                // Cel shading, brighter and with little
                                // depth fade: print colours.
                                lit = 0.74 + 0.16 * smoothstep(0.24, 0.30, lambert) + 0.10 * smoothstep(0.66, 0.72, lambert);
                                highlight = 0.30 * smoothstep(0.972, 0.985, highlight_cos);
                                fog *= 0.35;
                            },
                            .flat => lit = flatLit(normal[2]),
                            // The ascii look reads its tones from `soft`.
                            .soft, .ascii => {
                                lit = 0.40 + 0.60 * @max(lambert, 0);
                                highlight = 0.45 * std.math.pow(f32, @max(highlight_cos, 0), 48);
                            },
                            .sketch => {
                                // Grey tones on paper, with a hint of the colour.
                                const grey = 0.30 * base[0] + 0.59 * base[1] + 0.11 * base[2];
                                const kept = @min(0.20 * strength, 1);
                                for (0..3) |k| base[k] = (1 - kept) * (0.5 * 255 + 0.5 * grey) + kept * base[k];
                                lit = 0.78 + 0.14 * smoothstep(0.20, 0.30, lambert) + 0.10 * smoothstep(0.62, 0.72, lambert);
                            },
                            .comic => {
                                // Saturated flat colour; shade is a screen of
                                // dots that grow where the surface turns
                                // from the light: lit faces are clear.
                                // Two tones are the colour given itself.
                                if (!options.dots_pure) {
                                    const grey = 0.30 * base[0] + 0.59 * base[1] + 0.11 * base[2];
                                    for (0..3) |k| base[k] = std.math.clamp(grey + (base[k] - grey) * 1.30, 0, 255);
                                }
                                // The screen's rows run at `dot_angle`.
                                const u = xf * dot_cos + yf * dot_sin;
                                const v = xf * dot_sin - yf * dot_cos;
                                const cell_u = @floor(u / dot_cell);
                                const cell_v = @floor(v / dot_cell);
                                // Each dot is a disc about its cell's
                                // centre, as large as the tone there says:
                                // the tone is the shade blurred over about
                                // a cell, so that bumps smaller than a cell
                                // make no spots. A dot may reach into the
                                // cells beside it, so the eight around are
                                // looked at too.
                                var inked = false;
                                for ([_]f32{ -1, 0, 1 }) |a| {
                                    for ([_]f32{ -1, 0, 1 }) |b| {
                                        const centre_u = (cell_u + 0.5 + a) * dot_cell;
                                        const centre_v = (cell_v + 0.5 + b) * dot_cell;
                                        const du = u - centre_u;
                                        const dv = v - centre_v;
                                        // Only a dot past half a cell reaches here.
                                        if ((a != 0 or b != 0) and du * du + dv * dv > 0.5 * dot_cell * dot_cell) continue;
                                        const cx = @round(centre_u * dot_cos + centre_v * dot_sin);
                                        const cy = @round(centre_u * dot_sin - centre_v * dot_cos);
                                        // A centre off what is drawn takes
                                        // the tone here.
                                        var tone = comic_tone[i];
                                        if (cx >= 0 and cy >= 0 and cx < @as(f32, @floatFromInt(w)) and cy < @as(f32, @floatFromInt(h))) {
                                            const at = @as(usize, @intFromFloat(cy)) * w + @as(usize, @intFromFloat(cx));
                                            if (target.id[at] != raster.background) tone = comic_tone[at];
                                        }
                                        // With a colour of their own the
                                        // dots spread with the contrast;
                                        // without, they darken with it up
                                        // to black, near 2.5, and spread
                                        // above 2 as well, so that 4 is
                                        // still more than 2.
                                        if (dot_ink != null or options.dots_pure)
                                            tone = std.math.clamp(tone * options.contrast, 0, 1)
                                        else if (options.contrast > 2)
                                            tone = std.math.clamp(tone * options.contrast / 2, 0, 1);
                                        if (tone <= 0.02) continue;
                                        const r = comicRadius(tone) * dot_cell;
                                        if (du * du + dv * dv < r * r) inked = true;
                                    }
                                }
                                if (options.dots_pure) {
                                    // Two tones: flat colour and ink.
                                    if (inked) base = dot_ink orelse plain_ink;
                                    fog = 0;
                                } else {
                                    // Under the dots, faces turned from the
                                    // light are a shade darker, as a
                                    // colourist lays a flat second tone: the
                                    // form of what is smaller than a cell.
                                    lit = 0.88 + 0.12 * smoothstep(0.24, 0.30, lambert);
                                    if (inked) {
                                        if (dot_ink) |given| {
                                            base = given;
                                            lit = 1;
                                        } else lit = 0.60;
                                    }
                                    highlight = 0.55 * smoothstep(0.972, 0.978, highlight_cos);
                                    fog *= 0.35;
                                }
                            },
                            .hatch => {
                                // An engraving: shade is laid as lines, in
                                // one direction, then crossed, then a
                                // third, each swelling from nothing as the
                                // surface darkens, so that tone changes
                                // smoothly at any spacing.
                                const lighted = (0.25 + 0.75 * @max(lambert, 0)) * (1 - occlusion);
                                const tone = std.math.clamp(lighted + 0.5 * fog, 0, 1);
                                // Inverted, the lines are laid by the
                                // light: none in the shade, where it is
                                // at its floor of 0.25, and fewer into
                                // the distance, which fades into the
                                // paper as before.
                                // Light lines never close up into solid
                                // light: past `hatch_close` they stay
                                // apart, however high the contrast.
                                const shade = if (options.hatch_invert)
                                    std.math.clamp((lighted - 0.25 - 0.5 * fog) / 0.75 * options.contrast, 0, hatch_close)
                                else
                                    std.math.clamp((1 - tone) * options.contrast, 0, 1);
                                for (0..3) |k| base[k] = hatch_paper[k] + (base[k] - hatch_paper[k]) * @min(0.20 * strength, 1);
                                const class = if (tags.len > 0) tags[i] & ~raster.fine_tag else 0;
                                for (hatch_normals[if (class < classes) class else 0], 0..) |across, layer| {
                                    if (hatchLine(xf * across[0] + yf * across[1], hatch_gap, hatchWidth(shade, @intCast(layer)))) {
                                        lines = hatchInk(shade);
                                        break;
                                    }
                                }
                                fog = 0;
                            },
                            .blueprint => {
                                const step = 0.05 + 0.07 * smoothstep(0.24, 0.30, lambert) + 0.06 * smoothstep(0.66, 0.72, lambert);
                                for (0..3) |k| base[k] = paper[k] + (255 - paper[k]) * step;
                            },
                            .chalk => {
                                const amount = (0.16 + 0.26 * smoothstep(0.20, 0.34, lambert) + 0.20 * smoothstep(0.62, 0.74, lambert)) *
                                    (0.50 + 0.50 * grain(x * 2 / ss + 7919, y * 2 / ss));
                                const laid = @min(amount * options.fill, 1);
                                for (0..3) |k| {
                                    const pastel = base[k] + (255 - base[k]) * @min(0.45 / @max(strength, 0.01), 1);
                                    base[k] = paper[k] + (pastel - paper[k]) * laid;
                                }
                            },
                            .neon => lit = @min((0.10 + 0.07 * smoothstep(0.24, 0.30, lambert) + 0.08 * smoothstep(0.66, 0.72, lambert)) * options.fill, 1),
                            .cyber => {
                                // A hologram: a dim fill, lit where the
                                // surface turns away from the eye (its
                                // rim), and crossed by the scan lines.
                                const grey = 0.30 * base[0] + 0.59 * base[1] + 0.11 * base[2];
                                for (0..3) |k| base[k] = std.math.clamp(grey + (base[k] - grey) * 1.35, 0, 255);
                                const rim = std.math.pow(f32, 1 - std.math.clamp(normal[2], 0, 1), 2.5);
                                lit = @min((0.11 + 0.06 * smoothstep(0.24, 0.30, lambert) + 0.08 * smoothstep(0.66, 0.72, lambert)) * options.fill, 1);
                                lit *= scanLine(yf / ss_f, scan_period);
                                // The rim's light is added after the
                                // contrast, as the highlight is.
                                highlight = 0.70 * rim;
                                for (0..3) |k| base[k] += (cyber_cyan[k] - base[k]) * 0.15 * rim;
                            },
                        }
                        lit = @max(1 - (1 - lit) * options.contrast, 0);
                        highlight = @min(highlight * options.gloss, 1);
                        // The contact shade of `hatch` is in its lines,
                        // and of `comic` mostly in its dots.
                        const shaded: f32 = @max(if (look == .hatch or (look == .comic and options.dots_pure)) 1 else if (look == .comic) 1 - 0.5 * occlusion else if (dark and !glows(look)) 1 - 0.5 * occlusion else 1 - occlusion, 0);
                        // The lines of `hatch` take the colour of what
                        // they lie on, as an outline does.
                        const line_ink: [3]f32 = if (lines == 0)
                            plain_ink
                        else if (hatch_ink) |given|
                            given
                        else if (options.ink == null)
                            InkColor.of(look, plain_ink, albedo, options.ink_tint, tinted)
                        else
                            plain_ink;
                        // Inverted, a crease within a broad shape (a
                        // cartoon, a surface) is cut in the paper's shade,
                        // as a scraperboard's lines are grooves: the light
                        // ink outlines the shapes alone. Between the balls
                        // and sticks of atoms, which are thin, grooves would
                        // leave little of them, and the light ink stays.
                        const fine = tags.len > 0 and e > 0 and ((tags[i] | tags[ink_source[i]]) & raster.fine_tag) != 0;
                        const crease = if (look == .hatch and options.hatch_invert and options.ink == null and !fine) hatch_paper else ink_here;
                        for (0..3) |k| {
                            c[k] = base[k] * lit * shaded;
                            c[k] += ((if (look == .cyber) base[k] + (255 - base[k]) * 0.35 else 255) - c[k]) * highlight;
                            c[k] += (far[k] - c[k]) * fog;
                            if (lines > 0) c[k] += (line_ink[k] - c[k]) * lines;
                            const faded = crease[k] + (far[k] - crease[k]) * fog * 0.8;
                            rgb[k] = c[k] + (faded - c[k]) * e;
                        }
                        alpha = 1;
                    } else {
                        // Background: ink around the silhouette over the
                        // drop shadow over the paper.
                        var shade: f32 = 0;
                        var border: f32 = 0;
                        if (look == .sticker) border = if (outside[i]) stickerBorder(shadow[i]) else 1;
                        if (use_shadow) {
                            const cover = cast.at(x, y);
                            // A sticker's shadow is cast by its border.
                            shade = if (look == .sticker) 0.30 * smoothstep(0, sticker_border_at, cover) else Shadow.strength * cover;
                        }
                        if (background != null) {
                            var lift: f32 = 0;
                            // What the lift brightens toward.
                            var toward: [3]f32 = .{ 255, 255, 255 };
                            var dim: f32 = 1;
                            if (look == .blueprint) {
                                // Drafting grid: every fifth line is heavier.
                                const gx = phase(xf, grid_minor) * grid_minor;
                                const gy = phase(yf, grid_minor) * grid_minor;
                                if (gx < ss_f or gy < ss_f) lift = 0.06;
                                const mx = phase(xf, grid_minor * 5) * grid_minor * 5;
                                const my = phase(yf, grid_minor * 5) * grid_minor * 5;
                                if (mx < ss_f or my < ss_f) lift = 0.14;
                            } else if (look == .cyber) {
                                // A display's grid, its corner marks and
                                // its scan lines.
                                toward = cyber_cyan;
                                const cell = grid_minor * 2;
                                const gx = phase(xf, cell) * cell;
                                const gy = phase(yf, cell) * cell;
                                if (gx < ss_f or gy < ss_f) lift = 0.07;
                                // A small cross in the middle of each cell.
                                const cx = @abs(gx - cell * 0.5);
                                const cy = @abs(gy - cell * 0.5);
                                if ((cx < 0.5 * ss_f and cy < 2.5 * ss_f) or (cy < 0.5 * ss_f and cx < 2.5 * ss_f)) lift = 0.18;
                                lift = @max(lift, 0.8 * cornerMark(xf, yf, @floatFromInt(w), @floatFromInt(h), 1.5 * ss_f));
                                dim = scanLine(yf / ss_f, scan_period);
                            }
                            for (0..3) |k| {
                                var c = paper[k] * (1 - shade) * dim;
                                c += (toward[k] - c) * @max(lift, border);
                                rgb[k] = c + (ink_here[k] - c) * e;
                            }
                            alpha = 1;
                        } else {
                            // Ink over the white border over a translucent
                            // black shadow.
                            const under = shade * (1 - border) + border;
                            alpha = e + under * (1 - e);
                            for (0..3) |k| rgb[k] = if (alpha > 0) (ink_here[k] * e + 255 * border * (1 - e)) / alpha else 0;
                        }
                    }
                    if (glow[0].len > 0) {
                        // A wider glow is thinner: make up some of it.
                        const reach_gain = 1.35 * @max(1, @sqrt(options.glow));
                        const shine: [3]f32 = .{ reach_gain * glow[0][i], reach_gain * glow[1][i], reach_gain * glow[2][i] };
                        if (alpha < 1) {
                            // Nothing behind to brighten: the shine itself
                            // is what shows, as strongly as it is bright.
                            const reach = std.math.clamp(@max(shine[0], @max(shine[1], shine[2])) / 255, 0, 1);
                            const total = alpha + (1 - alpha) * reach;
                            for (0..3) |k| {
                                const own = if (reach > 0) @min(255, shine[k] / reach) else 0;
                                const lit = @min(255, rgb[k] + shine[k]);
                                rgb[k] = if (total > 0) (lit * alpha + own * reach * (1 - alpha)) / total else 0;
                            }
                            alpha = total;
                        } else {
                            for (0..3) |k| rgb[k] = @min(255, rgb[k] + shine[k]);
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
    if (look == .cyber and !empty) try fringe(gpa, out, out_w, out_h);
    return out;
}

/// The colour fringes of `cyber`: red is moved right and blue left, as a
/// display whose colours are out of register. Alpha is the most any of
/// the three has, so that the fringes show over transparency too.
fn fringe(gpa: Allocator, pixels: []u8, width: usize, height: usize) Allocator.Error!void {
    const shift: usize = @intFromFloat(@max(1, @round(cyber_fringe_share * @as(f32, @floatFromInt(width)))));
    if (shift >= width) return;
    const row = try gpa.alloc(u8, width * 4);
    defer gpa.free(row);
    for (0..height) |y| {
        const line = pixels[y * width * 4 ..][0 .. width * 4];
        @memcpy(row, line);
        for (0..width) |x| {
            const from = [3]usize{ x -| shift, x, @min(x + shift, width - 1) };
            var alpha: f32 = 0;
            var premultiplied: [3]f32 = undefined;
            for (0..3) |k| {
                const at = from[k] * 4;
                const a: f32 = @floatFromInt(row[at + 3]);
                premultiplied[k] = @as(f32, @floatFromInt(row[at + k])) * a;
                alpha = @max(alpha, a);
            }
            for (0..3) |k| line[x * 4 + k] = if (alpha > 0) @intFromFloat(std.math.clamp(@round(premultiplied[k] / alpha), 0, 255)) else 0;
            line[x * 4 + 3] = @intFromFloat(alpha);
        }
    }
}

test "the comic look's dots are clear on lit faces and grow into the shadow" {
    // Face-on, the light falls at about 0.72.
    try std.testing.expectEqual(@as(f32, 0), comicTone(0.72, 0));
    try std.testing.expectEqual(@as(f32, 1), comicTone(-0.4, 0));
    // Evenly between: no jump from clear to solid.
    const half = comicTone(0.3, 0);
    try std.testing.expect(half > 0.3 and half < 0.5);
    try std.testing.expect(@abs(comicTone(0.1, 0) - comicTone(0.2, 0) - (comicTone(0.5, 0) - comicTone(0.6, 0))) < 1e-5);
    try std.testing.expect(comicTone(0.72, 0.3) > 0);
}

test "an empty target is fully transparent" {
    var target = try Target.init(std.testing.allocator, 12, 12);
    defer target.deinit(std.testing.allocator);
    const pixels = try finish(std.testing.allocator, &target, .{ .supersample = 3 });
    defer std.testing.allocator.free(pixels);
    try std.testing.expectEqual(@as(usize, 4 * 4 * 4), pixels.len);
    for (0..16) |i| try std.testing.expectEqual(@as(u8, 0), pixels[i * 4 + 3]);
}

test "a depth range given from outside fades what lies in it alike" {
    var target = try Target.init(std.testing.allocator, 90, 90);
    defer target.deinit(std.testing.allocator);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 12);
    target.sphere(.{ 0, 0, 0 }, 1, .{ 200, 100, 50 }, 1);
    const own = try finish(std.testing.allocator, &target, .{ .look = .soft, .shadow = false, .fog = 1 });
    defer std.testing.allocator.free(own);
    // The sphere's nearest point is far back in a picture 20 A deep.
    const deep = try finish(std.testing.allocator, &target, .{ .look = .soft, .shadow = false, .fog = 1, .depth = .{ -10, 10 } });
    defer std.testing.allocator.free(deep);
    const centre = (15 * 30 + 15) * 4;
    try std.testing.expect(deep[centre + 2] > own[centre + 2] + 50);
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

test "a look's paper can be left out, and a glow then shows as light" {
    var target = try Target.init(std.testing.allocator, 600, 600);
    defer target.deinit(std.testing.allocator);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 150);
    target.sphere(.{ 0, 0, 0 }, 1, .{ 200, 100, 50 }, 1);
    const papered = try finish(std.testing.allocator, &target, .{ .look = .neon, .supersample = 3 });
    defer std.testing.allocator.free(papered);
    const bare = try finish(std.testing.allocator, &target, .{ .look = .neon, .supersample = 3, .transparent = true });
    defer std.testing.allocator.free(bare);
    // The corner is paper or nothing; off the rim the glow fades out; the sphere itself is the same in both.
    try std.testing.expectEqual(@as(u8, 255), papered[3]);
    try std.testing.expectEqual(@as(u8, 0), bare[3]);
    var partly: usize = 0;
    for (150..200) |x| {
        const alpha = bare[(100 * 200 + x) * 4 + 3];
        if (alpha > 0 and alpha < 255) partly += 1;
    }
    try std.testing.expect(partly >= 2);
    const centre = (100 * 200 + 100) * 4;
    for (0..4) |k| try std.testing.expectEqual(papered[centre + k], bare[centre + k]);
}

test "saturation gives the pale looks more of the colour" {
    var target = try Target.init(std.testing.allocator, 90, 90);
    defer target.deinit(std.testing.allocator);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 12);
    target.sphere(.{ 0, 0, 0 }, 1, .{ 220, 60, 30 }, 1);
    for ([_]style.Look{ .sketch, .hatch, .toon }) |look| {
        var spread = [2]i32{ 0, 0 };
        for ([_]f32{ 1, 3 }, &spread) |saturation, *one| {
            const pixels = try finish(std.testing.allocator, &target, .{ .look = look, .supersample = 3, .saturation = saturation, .transparent = true });
            defer std.testing.allocator.free(pixels);
            const centre = (15 * 30 + 15) * 4;
            one.* = @as(i32, pixels[centre]) - @as(i32, pixels[centre + 2]);
        }
        try std.testing.expect(spread[1] > spread[0]);
    }
}

test "a cutout is cut clear through behind what is in front" {
    const gpa = std.testing.allocator;
    var target = try Target.init(gpa, 600, 600);
    defer target.deinit(gpa);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 150);
    // A small ball before a large one of the same body, and far from both a
    // speck that is whole.
    target.sphere(.{ 0, 0, 0 }, 1, .{ 200, 100, 50 }, 1);
    target.sphere(.{ 0, 0, 4 }, 0.4, .{ 200, 100, 50 }, 1);
    target.sphere(.{ 1.5, 1.5, 0 }, 0.04, .{ 10, 20, 30 }, 2);
    // Gaps of three pixels: four at the weight of a line within a body.
    const pixels = try finish(gpa, &target, .{ .look = .cutout, .supersample = 3, .outline = 4 });
    defer gpa.free(pixels);
    // The picture is 200 pixels square, 50 pixels to a unit, centred.
    const at = struct {
        fn f(x: usize, y: usize) usize {
            return (y * 200 + x) * 4;
        }
    }.f;
    // Both balls are the plain colour, the gap about the small one and the
    // ground, where another look has a shadow, are clear.
    for ([_]usize{ 100, 135 }) |x| try std.testing.expectEqualSlices(u8, &.{ 200, 100, 50, 255 }, pixels[at(x, 100)..][0..4]);
    try std.testing.expectEqual(@as(u8, 0), pixels[at(121, 100) + 3]);
    try std.testing.expectEqual(@as(u8, 0), pixels[at(155, 110) + 3]);
    try std.testing.expect(pixels[at(175, 25) + 3] > 200);

    const cut = try gaps(gpa, &target, .{ .look = .cutout, .supersample = 3, .outline = 0 });
    defer gpa.free(cut);
    try std.testing.expect(std.mem.indexOfScalar(bool, cut, true) == null);
}

test "a cutout clears away the scraps its gaps leave" {
    const gpa = std.testing.allocator;
    var target = try Target.init(gpa, 300, 300);
    defer target.deinit(gpa);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 30);
    // A ball that all but hides another: a thin crescent is left of it.
    target.sphere(.{ 0, 0, 0 }, 0.5, .{ 200, 100, 50 }, 1);
    target.sphere(.{ 0.07, 0, 4 }, 0.5, .{ 200, 100, 50 }, 1);
    const cut = try gaps(gpa, &target, .{ .look = .cutout, .supersample = 3, .outline = 4 });
    defer gpa.free(cut);
    for (cut, target.id, target.depth) |gone, id, depth| {
        if (id != raster.background and depth < 2) try std.testing.expect(gone);
    }
}

test "a sticker has a white border around its silhouette" {
    var target = try Target.init(std.testing.allocator, 600, 600);
    defer target.deinit(std.testing.allocator);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 150);
    target.sphere(.{ 0, 0, 0 }, 1, .{ 200, 100, 50 }, 1);
    const pixels = try finish(std.testing.allocator, &target, .{ .look = .sticker, .supersample = 3, .shadow = false, .outline = 0 });
    defer std.testing.allocator.free(pixels);
    // The sphere is 50 pixels in radius about (100, 100). The pixel next to
    // it is border, one eight pixels out is not.
    const beside = (100 * 200 + 151) * 4;
    for (0..4) |k| try std.testing.expectEqual(@as(u8, 255), pixels[beside + k]);
    try std.testing.expectEqual(@as(u8, 0), pixels[(100 * 200 + 158) * 4 + 3]);
    try std.testing.expectEqual(@as(u8, 0), pixels[3]);
}

test "a sticker fills a small gap but cuts out the hole of a ring" {
    var target = try Target.init(std.testing.allocator, 600, 600);
    defer target.deinit(std.testing.allocator);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 150);
    // A wide ring of beads about the centre, and a small one to the right.
    for (0..48) |k| {
        const angle = std.math.tau * @as(f32, @floatFromInt(k)) / 48;
        target.sphere(.{ 0.6 * @cos(angle) - 0.3, 0.6 * @sin(angle), 0 }, 0.12, .{ 200, 100, 50 }, 1);
    }
    for (0..16) |k| {
        const angle = std.math.tau * @as(f32, @floatFromInt(k)) / 16;
        target.sphere(.{ 0.12 * @cos(angle) + 0.65, 0.12 * @sin(angle), 0 }, 0.06, .{ 200, 100, 50 }, 2);
    }
    const pixels = try finish(std.testing.allocator, &target, .{ .look = .sticker, .supersample = 3, .shadow = false, .outline = 0 });
    defer std.testing.allocator.free(pixels);
    // The picture is 200 pixels square, 50 pixels to a unit, centred.
    const at = struct {
        fn f(x: f32, y: f32) usize {
            return (@as(usize, @intFromFloat(100 - y * 50)) * 200 + @as(usize, @intFromFloat(100 + x * 50))) * 4;
        }
    }.f;
    try std.testing.expectEqual(@as(u8, 0), pixels[at(-0.3, 0) + 3]);
    try std.testing.expectEqual(@as(u8, 255), pixels[at(0.65, 0) + 3]);
    try std.testing.expectEqual(@as(u8, 255), pixels[at(0.65, 0)]);
}

test "the lines of hatch swell with the shade from nothing, one direction after another" {
    for (0..3) |k| {
        const layer: u2 = @intCast(k);
        try std.testing.expectEqual(@as(f32, 0), hatchWidth(0, layer));
        var last: f32 = 0;
        var d: f32 = 0;
        while (d <= 1.0001) : (d += 0.05) {
            const width = hatchWidth(d, layer);
            try std.testing.expect(width >= last);
            last = width;
        }
        try std.testing.expect(last > 0.35);
    }
    // The second direction starts only once the first is well laid.
    try std.testing.expectEqual(@as(f32, 0), hatchWidth(0.38, 1));
    try std.testing.expect(hatchWidth(0.38, 0) > 0.15);
}

test "the deepest shade of hatch is solid ink" {
    for (0..3) |layer| try std.testing.expectEqual(@as(f32, 1), hatchWidth(1, @intCast(layer)));
    try std.testing.expectEqual(@as(f32, 1), hatchInk(1));
    try std.testing.expect(hatchWidth(0.8, 0) < 0.5);
    try std.testing.expectEqual(@as(f32, 0), hatchWidth(0.1, 0));
}

test "pure dots keep the colour given and outline in the dots' own colour" {
    var target = try Target.init(std.testing.allocator, 600, 600);
    defer target.deinit(std.testing.allocator);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 150);
    const pink: Rgb = .{ 255, 63, 164 };
    target.sphere(.{ 0, 0, 0 }, 1, pink, 1);
    const red: Rgb = .{ 255, 0, 0 };
    const pixels = try finish(std.testing.allocator, &target, .{ .look = .comic, .dots_pure = true, .dot_color = red, .shadow = false });
    defer std.testing.allocator.free(pixels);
    // The sphere is 50 pixels in radius about (100, 100): its lit side is
    // the colour itself, and the outline just past its rim is red.
    var exact: usize = 0;
    for (0..pixels.len / 4) |i| {
        if (std.mem.eql(u8, pixels[i * 4 ..][0..3], &pink)) exact += 1;
    }
    try std.testing.expect(exact > 1000);
    const rim = (100 * 200 + 151) * 4;
    try std.testing.expect(pixels[rim] > 200 and pixels[rim + 1] < 40 and pixels[rim + 3] > 0);
}

test "inverted hatch keeps its light lines apart however high the contrast" {
    var target = try Target.init(std.testing.allocator, 600, 600);
    defer target.deinit(std.testing.allocator);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 150);
    target.sphere(.{ 0, 0, 0 }, 1, .{ 120, 120, 120 }, 1);
    const black: Rgb = .{ 0, 0, 0 };
    const pixels = try finish(std.testing.allocator, &target, .{
        .look = .hatch,
        .hatch_invert = true,
        .hatch_color = .{ 255, 255, 255 },
        .hatch_paper = black,
        .background = black,
        .contrast = 4,
        .occlusion = 0,
        .shadow = false,
    });
    defer std.testing.allocator.free(pixels);
    // Where the light falls square on, up and left of the middle, the
    // lines are many but the paper still shows between them.
    var lit: usize = 0;
    for (70..90) |y| {
        for (70..90) |x| {
            if (pixels[(y * 200 + x) * 4] > 200) lit += 1;
        }
    }
    try std.testing.expect(lit > 100 and lit < 360);
}

/// The sum of the red of the output pixels of a 200 by 200 picture whose
/// centres lie between `inner` and `outer` pixels from its middle.
fn ringRed(pixels: []const u8, inner: f32, outer: f32) f32 {
    var sum: f32 = 0;
    for (0..200) |y| {
        for (0..200) |x| {
            const d = std.math.hypot(@as(f32, @floatFromInt(x)) + 0.5 - 100, @as(f32, @floatFromInt(y)) + 0.5 - 100);
            if (d >= inner and d < outer) sum += @floatFromInt(pixels[(y * 200 + x) * 4]);
        }
    }
    return sum;
}

test "inverted hatch cuts creases in the paper on broad shapes and keeps them light between atoms" {
    const gpa = std.testing.allocator;
    var red: [2]f32 = undefined;
    for ([2]u8{ 0, raster.fine_tag }, &red) |tag, *sum| {
        var target = try Target.init(gpa, 600, 600);
        defer target.deinit(gpa);
        try target.keepTags(gpa);
        target.fit(.{ -1, -1 }, .{ 1, 1 }, 150);
        target.tag = tag;
        // A small ball in front of a large one: a crease within the shape
        // all round the small one.
        target.sphere(.{ 0, 0, 0 }, 1, .{ 120, 120, 120 }, 1);
        target.sphere(.{ 0, 0, 3 }, 0.4, .{ 120, 120, 120 }, 1);
        const black: Rgb = .{ 0, 0, 0 };
        const pixels = try finish(gpa, &target, .{
            .look = .hatch,
            .hatch_invert = true,
            .hatch_color = .{ 255, 255, 255 },
            .hatch_paper = black,
            .background = black,
            .occlusion = 0,
            .shadow = false,
        });
        defer gpa.free(pixels);
        // Just outside the small ball, 20 pixels in radius: the ink lands
        // on the farther side of the step.
        sum.* = ringRed(pixels, 20, 21);
    }
    // Cut in the black paper on a broad shape, light ink between atoms.
    try std.testing.expect(red[1] > 4 * red[0] + 1000);
}

test "a chain of its own hatch angle is hatched as a picture at that angle" {
    const gpa = std.testing.allocator;
    var pictures: [2][]u8 = undefined;
    const angles = [_]style.HatchAngle{.{ .asym = "A", .angle = 120 }};
    for (&pictures, 0..) |*pixels, k| {
        var target = try Target.init(gpa, 600, 600);
        defer target.deinit(gpa);
        target.fit(.{ -1, -1 }, .{ 1, 1 }, 150);
        // The first is of class 1, which `angles` gives 120 degrees; the
        // second is untagged at 120 degrees.
        if (k == 0) {
            try target.keepTags(gpa);
            target.tag = 1;
        }
        target.sphere(.{ 0, 0, 0 }, 1, .{ 120, 120, 120 }, 1);
        pixels.* = try finish(gpa, &target, .{
            .look = .hatch,
            .hatch_angle = if (k == 0) 45 else 120,
            .hatch_angles = if (k == 0) &angles else &.{},
            .occlusion = 0,
            .shadow = false,
        });
    }
    defer for (pictures) |pixels| gpa.free(pixels);
    try std.testing.expectEqualSlices(u8, pictures[1], pictures[0]);
}

test "the comic look's dots cover as much of their cells as the tone says" {
    // The share of a cell inked, sampled finely, against the tone.
    const steps = 64;
    var tone: f32 = 0.1;
    while (tone < 0.95) : (tone += 0.1) {
        var inked: usize = 0;
        const r = comicRadius(tone);
        for (0..steps) |a| {
            for (0..steps) |b| {
                const du = (@as(f32, @floatFromInt(a)) + 0.5) / steps - 0.5;
                const dv = (@as(f32, @floatFromInt(b)) + 0.5) / steps - 0.5;
                if (du * du + dv * dv < r * r) inked += 1;
            }
        }
        const share = @as(f32, @floatFromInt(inked)) / (steps * steps);
        try std.testing.expect(@abs(share - tone) < 0.02);
    }
    // A dot is round past its cell's sides, and solid only at 1.
    try std.testing.expect(comicRadius(0.9) > 0.5);
    try std.testing.expect(comicRadius(0.99) < std.math.sqrt1_2);
    try std.testing.expectApproxEqAbs(@as(f32, std.math.sqrt1_2), comicRadius(1), 1e-4);
}

test "cyber pulls red right and blue left, over transparency too" {
    var pixels: [40]u8 = @splat(0);
    @memset(pixels[5 * 4 ..][0..4], 255);
    try fringe(std.testing.allocator, &pixels, 10, 1);
    try std.testing.expectEqualSlices(u8, &.{ 0, 255, 0, 255 }, pixels[5 * 4 ..][0..4]);
    try std.testing.expectEqualSlices(u8, &.{ 255, 0, 0, 255 }, pixels[6 * 4 ..][0..4]);
    try std.testing.expectEqualSlices(u8, &.{ 0, 0, 255, 255 }, pixels[4 * 4 ..][0..4]);
    try std.testing.expectEqual(@as(u8, 0), pixels[3 * 4 + 3]);
}

test "cyber marks the corners of its display and glows" {
    var target = try Target.init(std.testing.allocator, 300, 300);
    defer target.deinit(std.testing.allocator);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 12);
    target.sphere(.{ 0, 0, 0 }, 1, .{ 200, 100, 50 }, 1);
    const pixels = try finish(std.testing.allocator, &target, .{ .look = .cyber, .supersample = 3 });
    defer std.testing.allocator.free(pixels);
    const corner = pixels[(4 * 100 + 4) * 4 ..][0..4];
    try std.testing.expect(corner[3] == 255);
    try std.testing.expect(corner[2] > cyber_paper[2] + 80);
    // The middle of the sphere is a dim fill, its rim lit.
    const middle = pixels[(50 * 100 + 50) * 4 ..][0..4];
    try std.testing.expect(@as(u32, middle[0]) + middle[1] + middle[2] < 3 * 120);
}
