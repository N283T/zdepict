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
//! - Depth cue: far surfaces fade toward the background, or white where
//!   there is none.
//! - Ink: a pixel is inked when an edge within the outline width is nearer
//!   than it by more than a threshold, or belongs to another object and is
//!   nearer at all. Ink therefore lands on the farther side of every edge,
//!   and on the background around the silhouette.
//! - A soft drop shadow on the background.
//! - Downsampling from the supersampled target, in premultiplied alpha.

const std = @import("std");
const raster = @import("raster.zig");
const style = @import("style.zig");
const motif = @import("motif.zig");
const plot = @import("plot.zig");
const light = @import("light.zig");
const lamp = @import("lamp.zig");
const coat = @import("coat.zig");
const snow = @import("snow.zig");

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
    /// Where the light comes from, and its colours.
    lighting: light.Lighting = .{},
    /// Lamps in the picture, for the looks that `takesColor`.
    lamps: ?*const lamp.Placed = null,
    /// Strength of the contact shadows; 0 disables them.
    occlusion: f32 = 1,
    /// 0 disables the depth cue.
    fog: f32 = 0.30,
    /// What `fog` fades into, where the picture is a layer over another and
    /// has no background of its own; `null` for its own (`Paints.far`).
    far: ?Rgb = null,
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
    /// Spacing of the lines of `hatch` and `engraving`, in output pixels; `null` is the
    /// look's own, which follows the picture's width.
    hatch_gap: ?f32 = null,
    /// Multiplies the spacing of the lines of `hatch` and `engraving`.
    hatch_scale: f32 = 1,
    /// Colour of the lines of `hatch` and `engraving`, and of the outline
    /// where `ink` is not given; `null` is the ink's, tinted as `ink_tint` says.
    hatch_color: ?Rgb = null,
    /// The paper the shapes of `hatch` and `engraving` are printed on, which their own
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
    /// How many levels of depth `contour` and sheets `papercut` have;
    /// `null` is the look's own.
    levels: ?u32 = null,
    /// What the bodies of `metal` are cast in.
    metal: coat.Metal = .gold,
    /// The colour of what has settled on top of the bodies, in the looks
    /// that `takesSnow`; and where they are, which it goes by.
    snow: ?Rgb = null,
    place: ?snow.Place = null,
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
        // Lines alone, or flat shapes: no shade.
        .line => .{ .ao_small = 0, .ao_large = 0, .ao_limit = 0, .ink_from = 0.5, .ink_full = 1.2, .id_ink = 1.0, .ink_strength = 1.0 },
        .contour => .{ .ao_small = 0, .ao_large = 0, .ao_limit = 0, .ink_from = 0.7, .ink_full = 1.5, .id_ink = 1.0, .ink_strength = 1.0 },
        .papercut => .{ .ao_small = 0, .ao_large = 0, .ao_limit = 0, .ink_from = 0, .ink_full = 0, .id_ink = 0, .ink_strength = 0 },
        .stained => .{ .ao_small = 0, .ao_large = 0, .ao_limit = 0, .ink_from = 0.7, .ink_full = 1.5, .id_ink = 1.0, .ink_strength = 1.0, .ink_width = 2.0 },
        .origami => .{ .ao_small = 0, .ao_large = 0, .ao_limit = 0, .ink_from = 0.7, .ink_full = 1.5, .id_ink = 1.0, .ink_strength = 1.0 },
        .wagara => .{ .ao_small = 0.30, .ao_large = 0.45, .ao_limit = 0.35, .ink_from = 0.7, .ink_full = 1.8, .id_ink = 1.0, .ink_strength = 1.0 },
        .engraving => .{ .ao_small = 0.40, .ao_large = 0.60, .ao_limit = 0.55, .ink_from = 0.6, .ink_full = 1.4, .id_ink = 1.0, .ink_strength = 1.0, .ink_width = 0.8 },
        .sticker => .{ .ao_small = 0.25, .ao_large = 0.35, .ao_limit = 0.36, .ink_from = 0.7, .ink_full = 1.5, .id_ink = 1.0, .ink_strength = 1.0, .ink_width = 1.3 },
        // A polished hollow is dark.
        .metal => .{ .ao_small = 0.62, .ao_large = 0.85, .ao_limit = 0.80, .ink_from = 0, .ink_full = 0, .id_ink = 0, .ink_strength = 0 },
        .glaze => .{ .ao_small = 0.40, .ao_large = 0.55, .ao_limit = 0.55, .ink_from = 0, .ink_full = 0, .id_ink = 0, .ink_strength = 0 },
        .lantern => .{ .ao_small = 0.45, .ao_large = 0.40, .ao_limit = 0.50, .ink_from = 0, .ink_full = 0, .id_ink = 0, .ink_strength = 0 },
        // Painted as `soft` is, in two drawings.
        .velvet, .gingerbread, .knit => .{ .ao_small = 0.40, .ao_large = 0.55, .ao_limit = 0.55, .ink_from = 0, .ink_full = 0, .id_ink = 0, .ink_strength = 0 },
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
pub fn hatchInk(dark: f32) f32 {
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
        .engraving => .{ 0xf7, 0xf5, 0xec },
        // Dark lines alone would not show on a dark page.
        .line => .{ 0xff, 0xff, 0xff },
        .ascii => ascii_paper,
        // A light shows in the dark.
        .lantern => .{ 0x0b, 0x0e, 0x18 },
        // A cloth on the table.
        .gingerbread => .{ 0xf3, 0xee, 0xe4 },
        // Undyed wool.
        .knit => .{ 0xee, 0xe6, 0xd4 },
        else => null,
    };
}

/// The white border of the `sticker` look reaches as far from the
/// silhouette as the blurred cover stays above this: about one and a
/// quarter of the blur's width, and across any gap narrower than twice
/// that. Gaps it leaves open inside the shape are filled all the same.
pub const sticker_border_at: f32 = 0.10;

/// How dark the shadow of the border is.
pub const sticker_shadow: f32 = 0.30;

/// How much of a sample `cover` away from the silhouette is border.
pub fn stickerBorder(cover: f32) f32 {
    return smoothstep(sticker_border_at - 0.008, sticker_border_at + 0.008, cover);
}

pub fn isDark(look: style.Look) bool {
    return look == .blueprint or look == .chalk or look == .neon or look == .cyber or look == .lantern;
}

/// The looks whose ink glows.
pub fn glows(look: style.Look) bool {
    return look == .neon or look == .cyber;
}

/// The dark blue display `cyber` is shown on.
pub const cyber_paper: Rgb = .{ 0x05, 0x0a, 0x16 };

/// The colour of the grid, the corner marks and the rim light of `cyber`.
pub const cyber_cyan: [3]f32 = .{ 0x2e, 0xe6, 0xff };

/// The period of the scan lines of `cyber` in a picture this many pixels
/// high, in pixels, before the floor a small picture has.
pub const cyber_scan_share = 0.0045;

/// How far `cyber` pulls red and blue apart, as a share of the picture's
/// width, before the floor of one pixel.
pub const cyber_fringe_share = 0.0013;

/// How much of a row of `cyber` its scan line darkens, by where it lies
/// in its period: the lower third of the period is dimmed.
/// How much of a row's light a scan line takes.
pub const scan_dim: f32 = 0.42;

/// How far `cyber` pulls red and blue apart, in pixels.
pub fn fringeShift(width: usize) usize {
    return @intFromFloat(@max(1, @round(cyber_fringe_share * @as(f32, @floatFromInt(width)))));
}

fn scanLine(y: f32, period: f32) f32 {
    const at = phase(y, period);
    return 1 - scan_dim * smoothstep(0.58, 0.68, at) * (1 - smoothstep(0.92, 1.0, at));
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
pub fn grain(x: usize, y: usize) f32 {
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
                    // A gap of `cutout` is as wide as what it parts asks for,
                    // whichever of its edges cuts it: where one passes over
                    // another of its own body, the edge beside it, against the
                    // background, would else cut a wider notch at the corner.
                    const wide = if (options.look == .cutout) there_id != source_id else between;
                    const weight = if (wide) tap.outer else tap.inner;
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

/// How a look with flat tones is lit: what there is of the colour in the
/// shade, what the middle and the full tone add to it, each from where the
/// cosine of the light passes its step, and the highlight. The shaded SVG
/// (`shaded.zig`) draws the same tones as shapes. In `blueprint` and
/// `chalk` it is how much is laid on the paper.
pub const Tones = struct {
    base: f32,
    add: [2]f32,
    at: [2][2]f32 = .{ .{ 0.24, 0.30 }, .{ 0.66, 0.72 } },
    gloss: f32 = 0,
    gloss_at: [2]f32 = .{ 0.972, 0.985 },

    pub fn lit(self: Tones, lambert: f32) f32 {
        return self.base + self.add[0] * smoothstep(self.at[0][0], self.at[0][1], lambert) + self.add[1] * smoothstep(self.at[1][0], self.at[1][1], lambert);
    }

    pub fn highlight(self: Tones, cosine: f32) f32 {
        return self.gloss * smoothstep(self.gloss_at[0], self.gloss_at[1], cosine);
    }

    /// The tones of `look`, or `null` where it is lit in another way.
    pub fn of(look: style.Look) ?Tones {
        return switch (look) {
            .auto, .toon, .pixel => .{ .base = 0.66, .add = .{ 0.20, 0.14 }, .gloss = 0.22 },
            // Cel shading, brighter: print colours.
            .sticker => .{ .base = 0.74, .add = .{ 0.16, 0.10 }, .gloss = 0.30 },
            // Cloth has little shine and a soft second tone.
            .wagara => .{ .base = 0.76, .add = .{ 0.15, 0.09 } },
            .sketch => .{ .base = 0.78, .add = .{ 0.14, 0.10 }, .at = .{ .{ 0.20, 0.30 }, .{ 0.62, 0.72 } } },
            // Under the dots, faces turned from the light are a shade
            // darker, as a colourist lays a flat second tone: the form of
            // what is smaller than a cell.
            .comic => .{ .base = 0.88, .add = .{ 0.12, 0 }, .gloss = 0.55, .gloss_at = .{ 0.972, 0.978 } },
            .blueprint => .{ .base = 0.05, .add = .{ 0.07, 0.06 } },
            .chalk => .{ .base = 0.16, .add = .{ 0.26, 0.20 }, .at = .{ .{ 0.20, 0.34 }, .{ 0.62, 0.74 } } },
            .neon => .{ .base = 0.10, .add = .{ 0.07, 0.08 } },
            .cyber => .{ .base = 0.11, .add = .{ 0.06, 0.08 } },
            .soft, .flat, .hatch, .silhouette, .cutout, .ascii, .line, .contour, .papercut, .stained, .engraving, .origami, .metal, .glaze, .lantern, .velvet, .gingerbread, .knit => null,
        };
    }
};

/// How bright a dot of the screen of `comic` leaves the colour under it.
pub const comic_dot_lit: f32 = 0.60;

/// Whether the light and the shade have their colours in this look. The
/// others are lines or dots of ink, or have a light of their own.
pub fn takesColor(options: Options) bool {
    return switch (options.look) {
        .auto, .toon, .pixel, .soft, .sticker, .sketch, .wagara, .flat, .glaze, .velvet, .knit => true,
        else => false,
    };
}

/// Whether `--snow` settles in this look: where bodies have a shade.
pub fn takesSnow(look: style.Look) bool {
    return takesColor(.{ .look = look }) or look == .metal;
}

/// The light of `options` as its look takes it.
pub fn lightingOf(options: Options) light.Lighting {
    return if (takesColor(options)) options.lighting else options.lighting.grey();
}

/// What the deepest tone of a look that `takesColor` leaves of a colour.
pub fn deepest(options: Options) f32 {
    const lit = if (Tones.of(options.look)) |tones| tones.base else if (options.look == .soft or options.look == .glaze) softLit(0) else 0.5;
    return @max(1 - (1 - lit) * options.contrast, 0);
}

/// How much of the second light falls on a surface, in the tones of the look
/// and without the contact shadows; and its highlight.
pub fn secondOn(options: Options, second: light.Lighting.Second, normal: [3]f32) [2]f32 {
    const cosine = dot(normal, second.from);
    const mirrored = dot(normal, second.half);
    const amount, const highlight = if (Tones.of(options.look)) |tones|
        .{ (tones.lit(cosine) - tones.base) / (tones.add[0] + tones.add[1]), tones.highlight(mirrored) }
    else
        .{ @min(@max(cosine, 0), 1), if (options.look == .soft or options.look == .glaze) softHighlight(mirrored) else 0 };
    return .{ second.strength * amount, @min(second.strength * highlight * options.gloss, 1) };
}

/// How `soft` is lit, and its highlight.
pub fn softLit(lambert: f32) f32 {
    return 0.40 + 0.60 * @max(lambert, 0);
}

pub fn softHighlight(cosine: f32) f32 {
    return 0.45 * std.math.pow(f32, @max(cosine, 0), 48);
}

/// How far a surface facing the viewer this squarely is the rim of the
/// hologram of `cyber`, 0 to 1; its light, and how far it turns the colour.
pub fn cyberRim(toward: f32) f32 {
    return std.math.pow(f32, 1 - std.math.clamp(toward, 0, 1), 2.5);
}
pub const cyber_rim_light: f32 = 0.70;
pub const cyber_rim_tint: f32 = 0.15;

/// The light of the rim of `cyber` on a colour.
pub fn cyberRimColor(base: [3]f32) [3]f32 {
    return .{ base[0] + (255 - base[0]) * 0.35, base[1] + (255 - base[1]) * 0.35, base[2] + (255 - base[2]) * 0.35 };
}

/// How far the contact shadows darken the colour in `options.look`, 0 to 1:
/// those of `hatch` and `engraving` are in their lines, and of `comic`
/// mostly in its dots.
pub fn contactShare(options: Options) f32 {
    return switch (options.look) {
        .hatch, .engraving, .metal => 0,
        .lantern => 0.6,
        .comic => if (options.dots_pure) 0 else 0.5,
        .blueprint, .chalk => 0.5,
        else => 1,
    };
}

/// How much of the depth fade there is in `options.look`, 0 to 1. That of
/// `hatch` and `engraving` is in their lines, and of `contour` and
/// `papercut` in the colours of their levels.
pub fn fogShare(options: Options) f32 {
    return switch (options.look) {
        .silhouette, .cutout, .hatch, .engraving, .line, .contour, .papercut, .stained, .origami => 0,
        .comic => if (options.dots_pure) 0 else 0.35,
        .sticker => 0.35,
        else => 1,
    };
}

/// The colours a look makes of those it is given.
pub const Paints = struct {
    look: style.Look,
    /// What the picture is on, where the background is transparent too: a
    /// dark look and `hatch` mix it into their colours.
    paper: [3]f32,
    /// The background drawn; `null` for a transparent one.
    background: ?Rgb,
    /// What distance fades into: the background, or white where there is
    /// none; in a dark look its paper all the same.
    far: [3]f32,
    plain_ink: [3]f32,
    /// Whether the ink leans to the colour of what it outlines.
    tint: f32,
    /// Whether every ink is `plain_ink`.
    one_ink: bool,
    saturation: f32,
    dots_pure: bool,
    /// The paper of the shapes of `hatch`, and the ink given for its lines.
    hatch_paper: [3]f32,
    hatch_ink: ?[3]f32,

    pub fn of(options: Options) Paints {
        const look: style.Look = if (options.look == .auto) .toon else options.look;
        const papered: ?Rgb = options.background orelse defaultBackground(look);
        const paper: [3]f32 = if (papered) |bg| floats(bg) else .{ 255, 255, 255 };
        // Pure dots of a colour of their own outline in it too: two inks are
        // not two tones.
        const own_ink = options.ink orelse if (look == .comic and options.dots_pure) options.dot_color else null;
        const tinted = options.ink == null and (look == .toon or look == .flat or look == .soft or look == .pixel or look == .sticker or look == .silhouette or look == .hatch or look == .wagara);
        return .{
            .look = look,
            .paper = paper,
            .background = if (options.transparent) null else papered,
            .far = if (isDark(look)) paper else if (options.far) |given| floats(given) else if (options.transparent) .{ 255, 255, 255 } else paper,
            .plain_ink = if (own_ink) |given| floats(given) else switch (look) {
                .sketch, .hatch => .{ 0x3a, 0x36, 0x33 },
                .comic => .{ 0x12, 0x12, 0x16 },
                .blueprint => .{ 0xee, 0xf4, 0xff },
                .stained => .{ 0x17, 0x17, 0x1b },
                else => .{ style.ink[0], style.ink[1], style.ink[2] },
            },
            .tint = if (tinted) options.ink_tint else 0,
            .one_ink = options.ink != null,
            .saturation = options.saturation,
            .dots_pure = options.dots_pure,
            .hatch_paper = if (options.hatch_paper) |given| floats(given) else paper,
            .hatch_ink = if (options.hatch_color) |given| floats(given) else null,
        };
    }

    /// The colour of a body in full light: what `chalk` and `blueprint` lay
    /// on the paper, and in the other looks what is there before it is lit.
    pub fn base(self: *const Paints, albedo: Rgb) [3]f32 {
        const given = floats(albedo);
        const strength = self.saturation;
        const grey = 0.30 * given[0] + 0.59 * given[1] + 0.11 * given[2];
        var out: [3]f32 = undefined;
        switch (self.look) {
            // Grey tones on paper, with a hint of the colour.
            .sketch => {
                const kept = @min(0.20 * strength, 1);
                for (0..3) |k| out[k] = (1 - kept) * (0.5 * 255 + 0.5 * grey) + kept * given[k];
            },
            .hatch, .engraving => for (0..3) |k| {
                const kept: f32 = if (self.look == .hatch) 0.20 else 0.13;
                out[k] = self.hatch_paper[k] + (given[k] - self.hatch_paper[k]) * @min(kept * strength, 1);
            },
            .blueprint => out = .{ 255, 255, 255 },
            .chalk => for (0..3) |k| {
                out[k] = given[k] + (255 - given[k]) * @min(0.45 / @max(strength, 0.01), 1);
            },
            // Saturated flat colour; two tones are the colour given itself.
            .comic => {
                out = saturated(given, strength);
                if (!self.dots_pure) out = vivid(out, 1.30);
            },
            .lantern => out = vivid(saturated(given, strength), 1.45),
            .cyber => out = vivid(saturated(given, strength), 1.35),
            // Light comes through glass.
            .stained => out = vivid(saturated(given, strength), 1.45),
            // Dyed cloth: light colours are dyed too.
            .wagara => {
                out = saturated(given, strength);
                for (&out) |*k| k.* *= 0.94;
            },
            else => out = saturated(given, strength),
        }
        return out;
    }

    /// The colour of the figure of `wagara` on a body of this colour: the
    /// cloth left undyed, or on a light one a deeper dye, on pale grey a
    /// faint one.
    pub fn figure(self: *const Paints, albedo: Rgb) [3]f32 {
        if (self.hatch_ink) |given| return given;
        var out = self.base(albedo);
        const bright = 0.30 * out[0] + 0.59 * out[1] + 0.11 * out[2];
        const chroma = @max(out[0], out[1], out[2]) - @min(out[0], out[1], out[2]);
        const deep = 0.80 - 0.28 * std.math.clamp(chroma / 48, 0, 1);
        const undyed: [3]f32 = .{ 0xfd, 0xf8, 0xee };
        for (&out, undyed) |*k, light_| k.* = if (bright < 190) k.* + (light_ - k.*) * 0.80 else k.* * deep;
        return out;
    }

    /// The colour of the ink around a body of this colour.
    pub fn ink(self: *const Paints, source: Rgb) [3]f32 {
        if (self.one_ink) return self.plain_ink;
        if (self.look == .hatch or self.look == .engraving) if (self.hatch_ink) |given| return given;
        return self.inkBefore(source);
    }

    /// The same before a colour given for the ink takes its place: what the
    /// ink of `neon` and `cyber` shines in.
    pub fn inkBefore(self: *const Paints, source: Rgb) [3]f32 {
        const src = floats(source);
        var c = self.plain_ink;
        switch (self.look) {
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
            // A printer's ink of the body's own colour.
            .engraving => {
                c = vivid(saturated(src, self.saturation), 1.25);
                for (&c) |*k| k.* *= 0.50;
            },
            else => if (self.tint > 0) {
                c = tintedInk(self.plain_ink, src, self.tint);
            },
        }
        return c;
    }

    /// The colour of the lines of `hatch` and `engraving` on a body of this colour.
    pub fn line(self: *const Paints, albedo: Rgb) [3]f32 {
        return self.hatch_ink orelse if (self.one_ink) self.plain_ink else self.inkBefore(albedo);
    }
};

pub fn floats(rgb: Rgb) [3]f32 {
    return .{ @floatFromInt(rgb[0]), @floatFromInt(rgb[1]), @floatFromInt(rgb[2]) };
}

/// `base` with its colour `by` times as strong.
fn vivid(base: [3]f32, by: f32) [3]f32 {
    const grey = 0.30 * base[0] + 0.59 * base[1] + 0.11 * base[2];
    var out: [3]f32 = undefined;
    for (0..3) |k| out[k] = std.math.clamp(grey + (base[k] - grey) * by, 0, 255);
    return out;
}

/// The dot screen of `comic`: discs about the centres of its cells, each
/// as large as the tone there says. The tone is the shade by light and
/// contact, blurred over about a cell (a standard deviation of half a cell)
/// within what is drawn, so that bumps smaller than a cell make no spots
/// and the empty ground does not lighten it.
pub const Screen = struct {
    target: *const Target,
    /// Side of a cell, in samples.
    cell: f32,
    cos: f32,
    sin: f32,
    contrast: f32,
    /// Whether the dots have a colour of their own.
    own: bool,
    tones: []f32,
    /// Where in the picture `target` starts, in samples, if it is cut out of
    /// one.
    from: [2]usize = .{ 0, 0 },

    pub fn of(gpa: Allocator, target: *const Target, contact: *const Contact, options: Options) Allocator.Error!Screen {
        const w = target.width;
        const h = target.height;
        const ss: f32 = @floatFromInt(options.supersample);
        const width_px: f32 = @floatFromInt(w / options.supersample);
        // Screen patterns are sized in output pixels so that they look the
        // same at any supersampling.
        const cell = (options.dot_cell orelse @max(4.0, dot_cell_share * width_px)) * std.math.clamp(options.dot_scale, 0.2, 5) * ss;
        const turn = std.math.degreesToRadians(options.dot_angle);
        const raw = try gpa.alloc(f32, w * h);
        defer gpa.free(raw);
        const tune = tuning(.comic);
        for (raw, 0..) |*value, i| {
            value.* = if (target.id[i] == raster.background) 0 else comicTone(options.lighting.both(target.normal[i]), options.occlusion * contact.at(tune, i, target.depth[i]));
        }
        const spread = @max(1, @as(usize, @intFromFloat(0.5 * cell)));
        const tones = try blur(gpa, raw, w, h, spread);
        errdefer gpa.free(tones);
        for (raw, target.id) |*value, id| value.* = if (id != raster.background) 1 else 0;
        const cover = try blur(gpa, raw, w, h, spread);
        defer gpa.free(cover);
        for (tones, cover) |*value, share| value.* = if (share > 1e-3) @min(value.* / share, 1) else 0;
        return .{ .target = target, .cell = cell, .cos = @cos(turn), .sin = @sin(turn), .contrast = options.contrast, .own = options.dot_color != null or options.dots_pure, .tones = tones };
    }

    pub fn deinit(self: *Screen, gpa: Allocator) void {
        gpa.free(self.tones);
    }

    /// Where on the screen, turned as its rows are, a sample lies; and the
    /// way back.
    pub fn onto(self: *const Screen, x: f32, y: f32) [2]f32 {
        return .{ x * self.cos + y * self.sin, x * self.sin - y * self.cos };
    }

    /// The sample under the point (`u`, `v`) of the screen, or `null` where
    /// that is off the picture or nothing is drawn.
    pub fn under(self: *const Screen, u: f32, v: f32) ?usize {
        const x = @round(u * self.cos + v * self.sin) - @as(f32, @floatFromInt(self.from[0]));
        const y = @round(u * self.sin - v * self.cos) - @as(f32, @floatFromInt(self.from[1]));
        if (!(x >= 0 and y >= 0 and x < @as(f32, @floatFromInt(self.target.width)) and y < @as(f32, @floatFromInt(self.target.height)))) return null;
        const at = @as(usize, @intFromFloat(y)) * self.target.width + @as(usize, @intFromFloat(x));
        return if (self.target.id[at] != raster.background) at else null;
    }

    /// The radius, in samples, of the dot about (`u`, `v`): 0 for none. A
    /// centre off what is drawn takes the tone at sample `here`.
    pub fn radius(self: *const Screen, u: f32, v: f32, here: usize) f32 {
        var tone = self.tones[self.under(u, v) orelse here];
        // With a colour of their own the dots spread with the contrast;
        // without, they darken with it up to black, near 2.5, and spread
        // above 2 as well, so that 4 is still more than 2.
        if (self.own)
            tone = std.math.clamp(tone * self.contrast, 0, 1)
        else if (self.contrast > 2)
            tone = std.math.clamp(tone * self.contrast / 2, 0, 1);
        return if (tone <= 0.02) 0 else comicRadius(tone) * self.cell;
    }

    /// Whether sample `i`, at (`x`, `y`), is in a dot. A dot may reach into
    /// the cells beside its own, so the eight around are looked at too.
    pub fn inked(self: *const Screen, i: usize, x: f32, y: f32) bool {
        const u, const v = self.onto(x, y);
        const cell_u = @floor(u / self.cell);
        const cell_v = @floor(v / self.cell);
        for ([_]f32{ -1, 0, 1 }) |a| {
            for ([_]f32{ -1, 0, 1 }) |b| {
                const centre_u = (cell_u + 0.5 + a) * self.cell;
                const centre_v = (cell_v + 0.5 + b) * self.cell;
                const du = u - centre_u;
                const dv = v - centre_v;
                // Only a dot past half a cell reaches here.
                if ((a != 0 or b != 0) and du * du + dv * dv > 0.5 * self.cell * self.cell) continue;
                const r = self.radius(centre_u, centre_v, i);
                if (r > 0 and du * du + dv * dv < r * r) return true;
            }
        }
        return false;
    }
};

/// The lines of `hatch`: shade is laid as lines, in one direction, then
/// crossed, then a third, each swelling from nothing as the surface darkens,
/// so that tone changes smoothly at any spacing.
pub const Engraving = struct {
    target: *const Target,
    /// From one line to the next, in samples.
    gap: f32,
    /// The normals of the three sets of lines, in the picture's rows from
    /// the top: the lines run at `hatch_angle`, a right angle from it and 45
    /// degrees below it. One such three for each class of chain
    /// (`hatch_angles`), the first for the rest.
    normals: [][3][2]f32,
    contrast: f32,
    invert: bool,

    pub fn of(gpa: Allocator, target: *const Target, options: Options) Allocator.Error!Engraving {
        const ss: f32 = @floatFromInt(options.supersample);
        const width_px: f32 = @floatFromInt(target.width / options.supersample);
        const classes = @min(options.hatch_angles.len, style.max_hatch_angles) + 1;
        const normals = try gpa.alloc([3][2]f32, classes);
        for (normals, 0..) |*three, class| {
            const angle = if (class == 0) options.hatch_angle else options.hatch_angles[class - 1].angle;
            for (three, [3]f32{ 0, 90, -45 }) |*normal, offset| {
                const across = std.math.degreesToRadians(90 - (angle + offset));
                normal.* = .{ @cos(across), @sin(across) };
            }
        }
        return .{
            .target = target,
            .gap = (options.hatch_gap orelse @max(3.5, hatch_gap_share * width_px)) * std.math.clamp(options.hatch_scale, 0.2, 5) * ss,
            .normals = normals,
            .contrast = options.contrast,
            .invert = options.hatch_invert,
        };
    }

    pub fn deinit(self: *Engraving, gpa: Allocator) void {
        gpa.free(self.normals);
    }

    /// The shade the lines at a point stand for, 0 to 1.
    pub fn shade(self: *const Engraving, lambert: f32, occlusion: f32, fog: f32) f32 {
        const lighted = (0.25 + 0.75 * @max(lambert, 0)) * (1 - occlusion);
        const tone = std.math.clamp(lighted + 0.5 * fog, 0, 1);
        // Inverted, the lines are laid by the light: none in the shade,
        // where it is at its floor of 0.25, and fewer into the distance,
        // which fades into the paper as before. Light lines never close up
        // into solid light: past `hatch_close` they stay apart, however high
        // the contrast.
        return if (self.invert)
            std.math.clamp((lighted - 0.25 - 0.5 * fog) / 0.75 * self.contrast, 0, hatch_close)
        else
            std.math.clamp((1 - tone) * self.contrast, 0, 1);
    }

    /// How far inside a line sample `i`, at (`x`, `y`), is where the shade is
    /// `dark`, in samples: under 0 between lines.
    pub fn inside(self: *const Engraving, i: usize, x: f32, y: f32, dark: f32) f32 {
        var most = -self.gap;
        for (self.sets(i), 0..) |across, layer| {
            const width = hatchWidth(dark, @intCast(layer));
            if (width <= 0) continue;
            most = @max(most, (0.5 * width - @abs(phase(x * across[0] + y * across[1], self.gap) - 0.5)) * self.gap);
        }
        return most;
    }

    /// Whether a line covers it.
    fn lined(self: *const Engraving, i: usize, x: f32, y: f32, dark: f32) bool {
        for (self.sets(i), 0..) |across, layer| {
            if (hatchLine(x * across[0] + y * across[1], self.gap, hatchWidth(dark, @intCast(layer)))) return true;
        }
        return false;
    }

    fn sets(self: *const Engraving, i: usize) [3][2]f32 {
        const tags = self.target.tags;
        const class = if (tags.len > 0) tags[i] & ~raster.fine_tag else 0;
        return self.normals[if (class < self.normals.len) class else 0];
    }
};

/// Whether the ink at sample `i`, from `source`, is a crease that `hatch`
/// inverted cuts in the paper's shade, as a scraperboard's lines are
/// grooves: the light ink outlines the shapes alone. Between the balls and
/// sticks of atoms, which are thin, grooves would leave little of them, and
/// the light ink stays.
pub fn isGroove(target: *const Target, options: Options, i: usize, source: usize) bool {
    if (options.look != .hatch or !options.hatch_invert or options.ink != null) return false;
    const tags = target.tags;
    return !(tags.len > 0 and ((tags[i] | tags[source]) & raster.fine_tag) != 0);
}

/// The spacing of the grid of `blueprint`, and half that of `cyber`, in
/// pixels, in a picture this many pixels wide.
pub fn gridOf(width: f32) f32 {
    return @max(8.0, @round(0.02 * width));
}

/// The period of the scan lines of `cyber`, in pixels.
pub fn scanPeriod(height: f32) f32 {
    return @max(3.0, @round(cyber_scan_share * height));
}

/// How far the glow of `neon` and `cyber` reaches, in samples.
pub fn glowRadius(width: f32, glow: f32) usize {
    return @max(2, @as(usize, @intFromFloat(0.006 * width * glow)));
}

/// How strong it is: a wider glow is thinner, and this makes up some of it.
pub fn glowGain(glow: f32) f32 {
    return 1.35 * @max(1, @sqrt(glow));
}

/// Which samples lie outside the border of `sticker`, by its blurred
/// `cover`. A sticker is cut around its outside only: a gap that the border
/// does not close but that is shut in on every side is border too, unless it
/// is a hole wider than three times the border. This marks the samples that
/// the picture's edge reaches without crossing the border, and those holes.
pub fn stickerOutside(gpa: Allocator, shadow: []const f32, w: usize, h: usize) Allocator.Error![]bool {
    const n = w * h;
    const width_f: f32 = @floatFromInt(w);
    const outside = try gpa.alloc(bool, n);
    errdefer gpa.free(outside);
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
    return outside;
}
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

    pub fn of(cover: []const f32, width: usize, height: usize, lighting: light.Lighting) Shadow {
        const width_f: f32 = @floatFromInt(width);
        const across, const down = lighting.cast();
        return .{ .cover = cover, .width = width, .height = height, .dx = @intFromFloat(across * width_f), .dy = @intFromFloat(down * width_f) };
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
    if (plot.strokes(look) or look == .papercut) return plot.finish(gpa, target, options);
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
    const cast: Shadow = .of(shadow, w, h, options.lighting);
    const lighting = lightingOf(options);
    // Lit in colour, or by two lights.
    const tinted = lighting.colored and takesColor(options);
    const floor = if (tinted) deepest(options) else 0;

    var outside: []bool = &.{};
    defer gpa.free(outside);
    if (look == .sticker) outside = try stickerOutside(gpa, shadow, w, h);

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
    const paints: Paints = .of(options);
    const paper = paints.paper;
    const far = paints.far;
    const dark = isDark(look);
    const samples: f32 = @floatFromInt(ss * ss);
    const ss_f: f32 = @floatFromInt(ss);
    const out_w_f: f32 = @floatFromInt(out_w);
    const grid_minor = gridOf(out_w_f) * ss_f;
    const scan_period = scanPeriod(@floatFromInt(out_h));
    var engraving: Engraving = try .of(gpa, target, options);
    defer engraving.deinit(gpa);
    const burin: plot.Burin = .of(target, options);
    const cloth: motif.Cloth = .of(target, options);
    const dot_ink: ?[3]f32 = if (options.dot_color) |given| floats(given) else null;
    // A shadow would show grey through the gaps of `cutout`.
    const use_shadow = options.shadow and !dark and look != .hatch and look != .engraving and look != .cutout;

    var screen: ?Screen = if (look == .comic and !empty) try .of(gpa, target, &contact, options) else null;
    defer if (screen) |*one| one.deinit(gpa);

    // Neon and cyber: the ink glows. The glow is the ink's own colour, blurred.
    var glow: [3][]f32 = .{ &.{}, &.{}, &.{} };
    defer for (glow) |channel| gpa.free(channel);
    if (glows(look) and !empty and options.glow > 0) {
        const raw = try gpa.alloc(f32, n);
        defer gpa.free(raw);
        const radius = glowRadius(width_f, options.glow);
        for (0..3) |k| {
            for (raw, 0..) |*value, i| {
                value.* = if (ink[i] > 0)
                    ink[i] * paints.inkBefore(target.albedo[ink_source[i]])[k]
                else
                    0;
            }
            glow[k] = try blur(gpa, raw, w, h, radius);
        }
    }

    var lamps: ?lamp.Field = null;
    defer if (lamps) |*field| field.deinit(gpa);
    if (options.lamps) |placed| if (!empty and takesColor(options)) {
        lamps = try .of(gpa, target, placed);
        if (options.glow > 0) try lampGlow(gpa, target, &lamps.?, options, &glow);
    };
    // A wider glow is thinner: make up some of it.
    const reach_gain = if (lamps != null or look == .lantern) 1 else glowGain(options.glow);

    // The form without its bumps, which a polished body mirrors by.
    var form: [][3]f32 = &.{};
    defer gpa.free(form);
    if (!empty and (look == .metal or look == .glaze or look == .lantern))
        form = switch (look) {
            // What it mirrors shows every step there is between two columns.
            .metal => try coat.smooth(gpa, target, 3.5, 7),
            .glaze => try coat.smooth(gpa, target, 1.6, 3),
            else => try coat.smooth(gpa, target, 3, 3),
        };
    var settling: [][3]f32 = &.{};
    defer gpa.free(settling);
    const snowed = !empty and options.snow != null and options.place != null and takesSnow(look);
    if (snowed) settling = try coat.smooth(gpa, target, 1, 6);
    if (look == .lantern and !empty and options.glow > 0) try lanternGlow(gpa, target, &paints, options, &glow);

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
                    const ink_here = if (e > 0) paints.ink(target.albedo[ink_source[i]]) else paints.plain_ink;
                    if (look == .chalk) e *= 0.60 + 0.40 * grain(x * 2 / ss, y * 2 / ss);

                    if (target.id[i] != raster.background and !(cut.len > 0 and cut[i])) {
                        const normal = target.normal[i];
                        const albedo = target.albedo[i];
                        var base = paints.base(albedo);
                        const lambert = if (tinted) lighting.first(normal) else lighting.both(normal);
                        const highlight_cos = lighting.gloss(normal);
                        const depth = target.depth[i];
                        const occlusion = options.occlusion * contact.at(tune, i, depth);
                        const faded_by = options.fog * (1 - (depth - z_min) / z_range);
                        const fog = faded_by * fogShare(options);
                        // How much of the pixel the lines of `hatch` and
                        // `engraving` cover.
                        var lines: f32 = 0;
                        var lit: f32 = 1;
                        var highlight: f32 = 0;
                        var c: [3]f32 = undefined;
                        const tones = Tones.of(look);
                        switch (look) {
                            .auto, .toon, .pixel, .sticker, .sketch, .wagara => {
                                lit = tones.?.lit(lambert);
                                highlight = tones.?.highlight(highlight_cos);
                                if (look == .wagara and cloth.inside(i, xf, yf) > 0) base = paints.figure(albedo);
                            },
                            .silhouette, .cutout => {},
                            .line, .contour, .papercut, .stained, .origami => unreachable,
                            .flat => lit = flatLit(normal[2]),
                            // The ascii look reads its tones from `soft`.
                            .soft, .ascii, .velvet, .gingerbread, .knit => {
                                lit = softLit(lambert);
                                highlight = softHighlight(highlight_cos);
                            },
                            .metal => {
                                const shade = @max(1 - (1 - softLit(lambert) * (1 - occlusion)) * options.contrast, 0);
                                var tone = std.math.pow(f32, shade, 1.25) * (0.42 + 0.80 * coat.studio(form[i], lighting.from));
                                tone += 0.5 * @max(shade - 0.86, 0);
                                base = options.metal.at(tone);
                                highlight = 0.45 * std.math.pow(f32, @max(0.5 * lighting.gloss(form[i]) + 0.5 * highlight_cos, 0), 70) * shade;
                            },
                            .glaze => {
                                lit = softLit(lambert);
                                // Colour gathers in the hollows.
                                for (0..3) |k| base[k] = 255 * std.math.pow(f32, base[k] / 255, 1 + 0.6 * occlusion);
                                // The bumps of a surface are evened out; a
                                // ball, a stick or a ribbon is polished as it is.
                                const polished = if (target.bumps.len > 0 and target.bumps[i]) form[i] else normal;
                                const mirrored = @max(lighting.gloss(polished), 0);
                                const broad = 0.36 * std.math.pow(f32, mirrored, 14);
                                const tight = 0.85 * smoothstep(0.984, 0.994, mirrored);
                                const away = 1 - @max(polished[2], 0);
                                highlight = 1 - (1 - broad) * (1 - tight) * (1 - 0.30 * away * away * away);
                            },
                            .lantern => {
                                const facing = @max(0.6 * form[i][2] + 0.4 * normal[2], 0);
                                const core = @min(0.42 * options.fill * facing * facing, 1);
                                for (0..3) |k| base[k] += (255 - base[k]) * core;
                                lit = 0.84 + 0.16 * @max(lambert, 0);
                                highlight = 0.45 * std.math.pow(f32, @max(highlight_cos, 0), 110);
                            },
                            .comic => {
                                // Shade is a screen of dots that grow where
                                // the surface turns from the light: lit
                                // faces are clear.
                                const inked = screen.?.inked(i, xf, yf);
                                if (options.dots_pure) {
                                    // Two tones: flat colour and ink.
                                    if (inked) base = dot_ink orelse paints.plain_ink;
                                } else {
                                    lit = tones.?.lit(lambert);
                                    if (inked) {
                                        if (dot_ink) |given| {
                                            base = given;
                                            lit = 1;
                                        } else lit = comic_dot_lit;
                                    }
                                    highlight = tones.?.highlight(highlight_cos);
                                }
                            },
                            .hatch => {
                                const shade = engraving.shade(lambert, occlusion, faded_by);
                                if (engraving.lined(i, xf, yf, shade)) lines = hatchInk(shade);
                            },
                            .engraving => {
                                const shade = burin.shade(lambert, occlusion, faded_by);
                                if (burin.inside(i, xf, yf, target.normal[i], shade) > 0) lines = 1;
                            },
                            .blueprint => {
                                const step = tones.?.lit(lambert);
                                for (0..3) |k| base[k] = paper[k] + (255 - paper[k]) * step;
                            },
                            .chalk => {
                                const amount = tones.?.lit(lambert) * (0.50 + 0.50 * grain(x * 2 / ss + 7919, y * 2 / ss));
                                const laid = @min(amount * options.fill, 1);
                                for (0..3) |k| base[k] = paper[k] + (base[k] - paper[k]) * laid;
                            },
                            .neon => lit = @min(tones.?.lit(lambert) * options.fill, 1),
                            .cyber => {
                                // A hologram: a dim fill, lit where the
                                // surface turns away from the eye (its
                                // rim), and crossed by the scan lines.
                                const rim = cyberRim(normal[2]);
                                lit = @min(tones.?.lit(lambert) * options.fill, 1);
                                lit *= scanLine(yf / ss_f, scan_period);
                                // The rim's light is added after the
                                // contrast, as the highlight is.
                                highlight = cyber_rim_light * rim;
                                for (0..3) |k| base[k] += (cyber_cyan[k] - base[k]) * cyber_rim_tint * rim;
                            },
                        }
                        lit = @max(1 - (1 - lit) * options.contrast, 0);
                        highlight = @min(highlight * options.gloss, 1);
                        const share = contactShare(options);
                        const shaded: f32 = if (share == 0) 1 else @max(if (share == 1) 1 - occlusion else 1 - share * occlusion, 0);
                        // The lines of `hatch` take the colour of what
                        // they lie on, as an outline does.
                        const line_ink = if (lines == 0) paints.plain_ink else paints.line(albedo);
                        const crease = if (e > 0 and isGroove(target, options, i, ink_source[i])) paints.hatch_paper else ink_here;
                        const shine = if (look == .cyber) cyberRimColor(base) else [3]f32{ 255 * lighting.color[0], 255 * lighting.color[1], 255 * lighting.color[2] };
                        var lighted: [3]f32 = undefined;
                        var second: [2]f32 = .{ 0, 0 };
                        if (tinted) {
                            if (lighting.second) |other| second = secondOn(options, other, normal);
                            lighted = lighting.on(base, lit * shaded, floor, second[0] * shaded);
                        }
                        const lamp_seen: ?[3]f32 = if (lamps) |*field| field.source(i) else null;
                        const lamp_lit: ?[3]f32 = if (lamps) |*field|
                            field.on(target, x, y, base, if (tinted) lighted else .{ base[0] * lit * shaded, base[1] * lit * shaded, base[2] * lit * shaded }, shaded)
                        else
                            null;
                        // Snow is matt, and pale in the shade.
                        var covered: f32 = 0;
                        var snow_lit: [3]f32 = undefined;
                        if (snowed) {
                            covered = snow.cover(settling[i], options.place.?.at(target, x, y), occlusion);
                            // A flat tone has a hard edge.
                            if (tones != null) covered = smoothstep(0.42, 0.58, covered);
                            const own = floats(options.snow.?);
                            const open = 1 - 0.6 * occlusion;
                            const bright = 0.5 + 0.5 * softLit(lighting.both(normal));
                            for (0..3, [3]f32{ 0.62, 0.72, 0.90 }) |k, cool| {
                                snow_lit[k] = own[k] * (cool + (1 - cool) * (2 * bright - 1)) * open;
                            }
                            if (tinted) snow_lit = lighting.on(own, bright * open, floor, second[0] * shaded);
                            if (lamps) |*field| snow_lit = field.on(target, x, y, own, snow_lit, open);
                        }
                        // A lamp is not outlined: it shines over its edge.
                        const lamp_share: f32 = if (lamp_seen != null) lamps.?.share[i] else 0;
                        e *= 1 - 0.75 * lamp_share;
                        for (0..3) |k| {
                            c[k] = if (lamp_lit) |all| all[k] else if (tinted) lighted[k] else base[k] * lit * shaded;
                            c[k] += (shine[k] - c[k]) * highlight;
                            if (second[1] > 0) c[k] += (255 * lighting.second.?.color[k] - c[k]) * second[1];
                            if (covered > 0) c[k] += (snow_lit[k] - c[k]) * covered;
                            c[k] += (far[k] - c[k]) * fog;
                            if (lamp_seen) |color| c[k] += (lamp.Field.shine(color, normal[2])[k] - c[k]) * lamp_share;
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
                            shade = if (look == .sticker) sticker_shadow * smoothstep(0, sticker_border_at, cover) else Shadow.strength * cover;
                        }
                        if (paints.background != null) {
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
                            // Between lamps the light is laid as through a
                            // screen, which keeps their colour.
                            for (0..3) |k| rgb[k] = if (lamps != null)
                                255 - (255 - rgb[k]) * (1 - @min(shine[k] / 255, 1))
                            else
                                @min(255, rgb[k] + shine[k]);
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

/// The halo of `lantern` around its bodies: a tight one and a wide, faint
/// one, by the picture's width.
fn lanternGlow(gpa: Allocator, target: *const Target, paints: *const Paints, options: Options, glow: *[3][]f32) Allocator.Error!void {
    const n = target.width * target.height;
    const raw = try gpa.alloc(f32, n);
    defer gpa.free(raw);
    const width: f32 = @floatFromInt(target.width);
    for (0..3) |k| {
        for (raw, target.id, target.albedo) |*value, id, albedo| value.* = if (id == raster.background) 0 else paints.base(albedo)[k];
        glow[k] = try gpa.alloc(f32, n);
        @memset(glow[k], 0);
        for ([_][2]f32{ .{ 0.008, 0.70 }, .{ 0.050, 0.55 } }) |halo| {
            const blurred = try blur(gpa, raw, target.width, target.height, @intFromFloat(std.math.clamp(halo[0] * width * options.glow, 1, width / 4)));
            defer gpa.free(blurred);
            for (glow[k], blurred, target.id) |*sum, value, id| {
                if (id == raster.background) sum.* += halo[1] * value;
            }
        }
    }
}

/// The light around the lamps that are seen, in two widths: a halo close by
/// and a haze as far as a quarter of their reach.
fn lampGlow(gpa: Allocator, target: *const Target, field: *const lamp.Field, options: Options, glow: *[3][]f32) Allocator.Error!void {
    const n = target.width * target.height;
    const raw = try gpa.alloc(f32, n);
    defer gpa.free(raw);
    const widest: f32 = @floatFromInt(@max(target.width / 6, 1));
    for (0..3) |k| {
        for (raw, 0..) |*value, i| value.* = if (field.source(i)) |color| 255 * color[k] * field.share[i] else 0;
        glow[k] = try gpa.alloc(f32, n);
        @memset(glow[k], 0);
        for ([_][2]f32{ .{ 1.2, 0.45 }, .{ 0.16 * options.lamps.?.reach, 1.0 } }) |halo| {
            const radius: usize = @intFromFloat(std.math.clamp(halo[0] * target.scale * options.glow, 1, widest));
            const blurred = try blur(gpa, raw, target.width, target.height, radius);
            defer gpa.free(blurred);
            for (glow[k], blurred) |*sum, value| sum.* += halo[1] * value;
        }
    }
}

/// The colour fringes of `cyber`: red is moved right and blue left, as a
/// display whose colours are out of register. Alpha is the most any of
/// the three has, so that the fringes show over transparency too.
fn fringe(gpa: Allocator, pixels: []u8, width: usize, height: usize) Allocator.Error!void {
    const shift = fringeShift(width);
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

test "a glaze gives each ball a highlight of its own, and evens out a surface" {
    const gpa = std.testing.allocator;
    // Two balls that touch, once as they are and once as if a surface's:
    // where the light is brightest, right of the middle of each.
    var brightest: [2][2]f32 = undefined;
    for ([_]bool{ false, true }, &brightest) |bumpy, *of| {
        var target = try Target.init(gpa, 400, 200);
        defer target.deinit(gpa);
        try target.keepBumps(gpa);
        target.fit(.{ -2, -1 }, .{ 2, 1 }, 10);
        for ([_]f32{ -0.9, 0.9 }) |x| target.sphere(.{ x, 0, 0 }, 1, .{ 60, 90, 160 }, 1);
        @memset(target.bumps, bumpy);
        const pixels = try finish(gpa, &target, .{ .look = .glaze, .supersample = 1, .shadow = false });
        defer gpa.free(pixels);
        for (of, 0..) |*at, half| {
            var most: u8 = 0;
            for (0..200) |y| for (half * 200..(half + 1) * 200) |x| {
                if (target.id[y * 400 + x] == raster.background) continue;
                const level = pixels[(y * 400 + x) * 4];
                if (level <= most) continue;
                most = level;
                const middle = target.origin_x + target.scale * @as(f32, if (half == 0) -0.9 else 0.9);
                at.* = @as(f32, @floatFromInt(x)) - middle;
            };
        }
    }
    try std.testing.expectApproxEqAbs(brightest[0][0], brightest[0][1], 4);
    try std.testing.expect(@abs(brightest[1][0] - brightest[1][1]) > 10);
}

test "the gap of a cutout is as wide at its corners as along it" {
    const gpa = std.testing.allocator;
    var target = try Target.init(gpa, 120, 120);
    defer target.deinit(gpa);
    target.scale = 40;
    // A bar across, and one of the same body down over it.
    for (0..120) |y| for (0..120) |x| {
        const over = x >= 50 and x < 70;
        if (!over and (y < 40 or y >= 80)) continue;
        target.id[y * 120 + x] = 1;
        target.depth[y * 120 + x] = if (over) 10 else 0;
        target.normal[y * 120 + x] = .{ 0, 0, 1 };
    };
    const cut = try gaps(gpa, &target, .{ .look = .cutout, .supersample = 3, .outline = 4 });
    defer gpa.free(cut);
    var widths: [40]usize = @splat(0);
    for (&widths, 40..) |*width, y| {
        for (70..120) |x| width.* += @intFromBool(cut[y * 120 + x]);
    }
    try std.testing.expect(widths[20] > 0);
    for (widths) |width| try std.testing.expectEqual(widths[20], width);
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
