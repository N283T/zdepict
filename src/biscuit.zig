//! The `gingerbread` look: the outline of a structure baked as a biscuit,
//! iced in the colours of its chains, with the cartoon piped on in white.
//!
//! Definitions, in a unit `u` of 0.0075 of the picture's width:
//! - The biscuit is the silhouette of what is drawn, 2.2 `u` larger, 5.5 `u`
//!   thick and rounded over 4.2 `u` from its edge.
//! - The icing is a flat layer 0.95 `u` high that starts 2.6 `u` inside the
//!   edge, with a groove where the colour of one chain meets another's.
//! - The piping is the cartoon as the `cutout` look cuts it, where it is more
//!   than 1.6 `u` inside; pieces under 3 `u`^2 are left out.
//! - All of them are heights over the ground, lit together: a sun with a soft
//!   shadow, the light of the sky with less of it in hollows, and gloss on
//!   what is iced. The ground is the background with the shadow on it.
//! - The crumb is a noise fixed to the picture.
//!
//! It is worked out at two values to a pixel each way.

const std = @import("std");
const paint = @import("paint.zig");
const raster = @import("raster.zig");
const style = @import("style.zig");
const velvet = @import("velvet.zig");

const Allocator = std.mem.Allocator;
const Vec = [3]f32;

/// Values to a pixel of the picture, across and down.
const fine = 2;
/// The unit, as a share of the picture's width.
pub const unit: f32 = 0.0075;
/// How far the biscuit reaches past what is drawn, as a share of the width.
pub const reach: f32 = 2.2 * unit;

const crumb: Vec = .{ 0.33, 0.125, 0.034 };
const burnt: Vec = .{ 0.125, 0.038, 0.010 };
const pale: Vec = .{ 0.46, 0.20, 0.06 };
const sugar: Vec = .{ 0.93, 0.91, 0.87 };
const berry: Vec = .{ 0.42, 0.012, 0.018 };

/// Paints `skin`, and `fold` piped on it where there is one, as straight RGBA
/// of the picture `options` asks for.
pub fn finish(gpa: Allocator, skin: *const raster.Target, fold: ?*const raster.Target, options: paint.Options) Allocator.Error![]u8 {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const ss: usize = options.supersample;
    const out_w = skin.width / ss;
    const out_h = skin.height / ss;
    const w = out_w * fine;
    const h = out_h * fine;
    const n = w * h;
    const u = @max(unit * @as(f32, @floatFromInt(w)), 0.5);

    // The sample each value is of.
    const from = try arena.alloc(u32, n);
    for (from, 0..) |*at, i| {
        const x = (2 * (i % w) + 1) * ss / (2 * fine);
        const y = (2 * (i / w) + 1) * ss / (2 * fine);
        at.* = @intCast(y * skin.width + x);
    }

    // The biscuit.
    const mask = try arena.alloc(bool, n);
    for (mask, from) |*m, at| m.* = skin.id[at] != raster.background;
    const inside = try signed(arena, mask, w, h);
    for (inside) |*s| s.* += 2.2 * u;
    const edge = try paint.blur(arena, inside, w, h, size(1.1 * u));
    const height = try arena.alloc(f32, n);
    const color = try arena.alloc(Vec, n);
    const cover = try arena.alloc(f32, n);
    for (0..n) |i| {
        const x: f32 = @floatFromInt(i % w);
        const y: f32 = @floatFromInt(i / w);
        height[i] = 0;
        cover[i] = 0;
        color[i] = crumb;
        if (edge[i] < -2 * u) continue;
        // Cut by hand.
        edge[i] += u * (0.55 * rough(x, y, 14 * u, 1) + 0.18 * rough(x, y, 3.6 * u, 2));
        const s = edge[i];
        cover[i] = std.math.clamp(s + 0.5, 0, 1);
        if (s <= 0) continue;
        const pits = rise(0.62, 0.92, rough(x, y, 1.1 * u, 3));
        const holes = rise(0.72, 0.95, rough(x, y, 2.3 * u, 4));
        const puff = 0.55 * rough(x, y, 16 * u, 5) + 0.30 * rough(x, y, 5.6 * u, 6);
        const grain = 0.13 * rough(x, y, 1.3 * u, 7) + 0.09 * rough(x, y, 0.6 * u, 8);
        const flat = rise(0, 3.4 * u, s);
        height[i] = @max(5.5 * u * dome(s / (4.2 * u)) + flat * u * (puff + grain - 0.35 * pits - 0.55 * holes), 0.05 * u);
        const mottle = std.math.clamp(0.5 + 0.5 * rough(x, y, 18 * u, 9) + 0.35 * rough(x, y, 6 * u, 10) + 0.3 * rough(x, y, 1.4 * u, 11), 0, 1);
        const browned = 0.62 * (1 - rise(0, 8.4 * u, s));
        color[i] = mix(mix(mix(crumb, pale, 0.45 * mottle), burnt, browned), .{ 0, 0, 0 }, 0.35 * @max(pits, holes));
    }

    // The icing, a pool for each chain.
    const seams = try arena.alloc(bool, n);
    for (seams, 0..) |*seam, i| {
        const key = keyOf(skin, from[i]);
        seam.* = (i % w + 1 < w and keyOf(skin, from[i + 1]) != key) or (i + w < n and keyOf(skin, from[i + w]) != key);
    }
    const parted = try distances(arena, seams, w, h);
    const iced = try arena.alloc(f32, n);
    for (iced, inside, parted, mask) |*s, in, far, drawn| s.* = if (drawn) @min(in - 2.6 * u, far - 0.45 * u) else in - 2.6 * u;
    const pool = try paint.blur(arena, iced, w, h, size(0.35 * u));
    const gloss = try arena.alloc(f32, n);
    @memset(gloss, 0);
    const soft = try paint.blur(arena, height, w, h, size(1.2 * u));
    for (0..n) |i| {
        // Icing has no colour where nothing is drawn.
        if (!mask[i]) continue;
        const s = pool[i];
        const share = std.math.clamp(s * 1.2 + 0.5, 0, 1);
        if (share <= 0) continue;
        height[i] += (soft[i] - height[i]) * share + 0.95 * u * dome(s / (1.3 * u));
        color[i] = mix(color[i], icingOf(skin.albedo[from[i]]), share);
        gloss[i] = share;
    }

    // The piping.
    if (fold) |lines| try pipe(arena, lines, skin, options, .{ .from = from, .inside = inside, .width = w, .height = h, .u = u }, height, color, gloss);

    const lit = try light(arena, height, w, h, u, options);

    const out = try gpa.alloc(u8, out_w * out_h * 4);
    const paper: ?Vec = if (options.transparent) null else if (options.background orelse paint.defaultBackground(.gingerbread)) |rgb| linear(rgb) else null;
    for (0..out_h) |oy| {
        for (0..out_w) |ox| {
            var sum: Vec = .{ 0, 0, 0 };
            var alpha: f32 = 0;
            for (0..fine) |dy| {
                for (0..fine) |dx| {
                    const i = (oy * fine + dy) * w + ox * fine + dx;
                    const a = cover[i];
                    const shadow = if (options.shadow) std.math.clamp(1 - lit.ground[i], 0, 1) else 0;
                    const body = toned(lit.on(i, color[i], gloss[i] * options.gloss));
                    if (paper) |ground| {
                        for (0..3) |k| sum[k] += body[k] * a + coded(ground[k] * (1 - shadow)) * (1 - a);
                        alpha += 1;
                    } else {
                        for (0..3) |k| sum[k] += body[k] * a;
                        // Black this opaque darkens as the shadow would.
                        alpha += a + (1 - a) * (1 - coded(1 - shadow));
                    }
                }
            }
            const o = (oy * out_w + ox) * 4;
            for (0..3) |k| out[o + k] = byte(if (alpha > 0) sum[k] / alpha else 0);
            out[o + 3] = byte(alpha / (fine * fine));
        }
    }
    return out;
}

const Sheet = struct { from: []const u32, inside: []const f32, width: usize, height: usize, u: f32 };

/// Pipes `lines` on: raises `height` and paints `color` and `gloss`.
fn pipe(arena: Allocator, lines: *const raster.Target, skin: *const raster.Target, options: paint.Options, sheet: Sheet, height: []f32, color: []Vec, gloss: []f32) Allocator.Error!void {
    const u = sheet.u;
    var cutting = options;
    cutting.look = .cutout;
    cutting.outline = 0.78 * u / fine;
    const cut = try paint.gaps(arena, lines, cutting);
    const piped = try arena.alloc(bool, sheet.from.len);
    for (piped, sheet.from, sheet.inside) |*p, at, s| {
        p.* = lines.id[at] != raster.background and !cut[at] and s > 2.2 * u + 1.6 * u and velvet.partOf(lines, at) == velvet.partOf(skin, at);
    }
    try drop(arena, piped, sheet.width, sheet.height, @intFromFloat(3 * u * u));
    const raw = try signed(arena, piped, sheet.width, sheet.height);
    const s = try paint.blur(arena, raw, sheet.width, sheet.height, size(0.22 * u));
    for (s, 0..) |far, i| {
        const share = std.math.clamp(far * 1.2 + 0.5, 0, 1);
        if (share <= 0) continue;
        height[i] += 1.7 * u * dome(far / (1.25 * u));
        // White does not show on white.
        const under = color[i];
        const bright = 0.21 * under[0] + 0.72 * under[1] + 0.07 * under[2];
        color[i] = mix(under, if (gloss[i] > 0.5 and bright > 0.45) berry else sugar, share);
        gloss[i] = @max(gloss[i], share);
    }
}

/// What tells one pool of icing from the next: the chain, and in a compound
/// the element's colour.
fn keyOf(skin: *const raster.Target, i: usize) u32 {
    if (skin.id[i] == raster.background) return 0;
    return if (skin.parts) |parts| @as(u32, parts.of[i]) + 1 else style.pack(skin.albedo[i]) + 1;
}

/// The colour of icing for a chain's: fuller, as food colouring is, and
/// darker by what the light then adds.
fn icingOf(rgb: style.Rgb) Vec {
    const c = linear(rgb);
    const grey = 0.21 * c[0] + 0.72 * c[1] + 0.07 * c[2];
    var out: Vec = undefined;
    for (&out, c) |*o, v| o.* = std.math.clamp((grey + (v - grey) * 1.15) * 0.66, 0.004, 0.92);
    return out;
}

/// The light on a sheet of heights.
const Lit = struct {
    normal: []const Vec,
    /// The sun that falls on each value, 0 to about 1, and that of the sky.
    sun: []const f32,
    sky: []const f32,
    /// How bright flat ground is beside what it is in the open.
    ground: []const f32,
    toward: Vec,

    fn on(self: *const Lit, i: usize, albedo: Vec, gloss: f32) Vec {
        const nz = self.normal[i];
        const mirrored: Vec = .{ 2 * nz[2] * nz[0], 2 * nz[2] * nz[1], 2 * nz[2] * nz[2] - 1 };
        const window = rise(0.90, 0.985, dot(mirrored, self.toward));
        const away = 1 - std.math.clamp(nz[2], 0, 1);
        const shine = gloss * (window * 0.42 * (0.3 + 0.7 * @min(self.sun[i], 1)) + (0.04 + 0.96 * away * away * away * away * away) * 0.12 * self.sky[i]);
        var out: Vec = undefined;
        for (&out, albedo, [3]f32{ 1.0, 0.93, 0.82 }, [3]f32{ 0.80, 0.90, 1.08 }) |*o, a, warm, cool| {
            o.* = a * (self.sun[i] * warm + 0.44 * self.sky[i] * cool) + shine;
        }
        return out;
    }
};

fn light(arena: Allocator, height: []const f32, w: usize, h: usize, u: f32, options: paint.Options) Allocator.Error!Lit {
    const n = height.len;
    const normal = try arena.alloc(Vec, n);
    for (normal, 0..) |*out, i| {
        const x = i % w;
        const y = i / w;
        const dx = 0.5 * (height[if (x + 1 < w) i + 1 else i] - height[if (x > 0) i - 1 else i]);
        const dy = 0.5 * (height[if (y > 0) i - w else i] - height[if (y + 1 < h) i + w else i]);
        out.* = unitOf(.{ -dx, -dy, 1 });
    }
    // The sun stands as high as the baker wants it, on the side of the light.
    const asked = options.lighting.from;
    const flat = @sqrt(asked[0] * asked[0] + asked[1] * asked[1]);
    const toward = unitOf(if (options.lighting.moved and flat > 0.05) .{ 0.95 * asked[0] / flat, 0.95 * asked[1] / flat, 0.95 } else .{ -0.62, 0.72, 0.95 });

    // Shadows need no detail finer than a quarter of the unit.
    const coarse: usize = @max(1, @as(usize, @intFromFloat(@round(u / 4))));
    const cw = (w + coarse - 1) / coarse;
    const ch = (h + coarse - 1) / coarse;
    const low = try arena.alloc(f32, cw * ch);
    for (low, 0..) |*v, i| v.* = height[@min((i / cw) * coarse + coarse / 2, h - 1) * w + @min((i % cw) * coarse + coarse / 2, w - 1)];
    const seen = try arena.alloc(f32, cw * ch);
    @memset(seen, 0);
    const rays = 14;
    const steps = 22;
    for (0..rays) |ray| {
        const t = (@as(f32, @floatFromInt(ray)) + 0.5) / rays;
        const turn = 2.39996 * @as(f32, @floatFromInt(ray));
        const l = unitOf(.{ toward[0] + 0.42 * @sqrt(t) * @cos(turn), toward[1] + 0.42 * @sqrt(t) * @sin(turn), toward[2] });
        const across = @sqrt(l[0] * l[0] + l[1] * l[1]);
        // Where each step is, and how high the ray is there.
        var hops: [steps]Vec = undefined;
        for (&hops, 1..) |*hop, j| {
            const far = 16 * u * std.math.pow(f32, @as(f32, @floatFromInt(j)) / steps, 1.6);
            hop.* = .{ l[0] / across * far / @as(f32, @floatFromInt(coarse)), -l[1] / across * far / @as(f32, @floatFromInt(coarse)), far * l[2] / across };
        }
        for (seen, 0..) |*sum, i| {
            const x: f32 = @floatFromInt(i % cw);
            const y: f32 = @floatFromInt(i / cw);
            var open: f32 = 1;
            for (hops) |hop| {
                const over = between(low, cw, ch, x + hop[0], y + hop[1]) - low[i] - hop[2];
                open = @min(open, 1 - std.math.clamp(over / (0.35 * u) + 0.1, 0, 1));
                if (open <= 0) break;
            }
            sum.* += open / rays;
        }
    }

    // The rays are few: their steps are smoothed away.
    const shade = try paint.blur(arena, seen, cw, ch, 2);

    const sun = try arena.alloc(f32, n);
    const sky = try arena.alloc(f32, n);
    const ground = try arena.alloc(f32, n);
    @memset(sky, 1);
    for ([_][2]f32{ .{ 0.6, 0.16 }, .{ 1.6, 0.22 }, .{ 4, 0.20 }, .{ 9, 0.14 } }) |one| {
        const around = try paint.blur(arena, height, w, h, size(one[0] * u));
        for (sky, around, height) |*s, a, own| s.* -= one[1] * options.occlusion * std.math.clamp((a - own) / (one[0] * u * 0.55), 0, 1.2);
    }
    const most = 0.9; // the ray in the open, for the 0.1 it always loses
    for (0..n) |i| {
        const step: f32 = @floatFromInt(coarse);
        const x = (@as(f32, @floatFromInt(i % w)) - @as(f32, @floatFromInt(coarse / 2))) / step;
        const y = (@as(f32, @floatFromInt(i / w)) - @as(f32, @floatFromInt(coarse / 2))) / step;
        const open = between(shade, cw, ch, x, y);
        const hollow = std.math.clamp(sky[i], 0.12, 1);
        sun[i] = @max(dot(normal[i], toward), 0) / toward[2] * open;
        sky[i] = hollow * (0.5 + 0.5 * normal[i][2]);
        ground[i] = (open / most + 0.44 * hollow) / 1.44;
    }
    // Light goes a little way into icing and crumb.
    const deep = try paint.blur(arena, sun, w, h, size(0.9 * u));
    for (sun, deep) |*s, d| s.* += (d - s.*) * 0.4;
    return .{ .normal = normal, .sun = sun, .sky = sky, .ground = ground, .toward = toward };
}

/// `values` at (`x`, `y`), between the four around it.
fn between(values: []const f32, w: usize, h: usize, x: f32, y: f32) f32 {
    const cx = std.math.clamp(x, 0, @as(f32, @floatFromInt(w - 1)));
    const cy = std.math.clamp(y, 0, @as(f32, @floatFromInt(h - 1)));
    const x0: usize = @intFromFloat(cx);
    const y0: usize = @intFromFloat(cy);
    const x1 = @min(x0 + 1, w - 1);
    const y1 = @min(y0 + 1, h - 1);
    const tx = cx - @as(f32, @floatFromInt(x0));
    const ty = cy - @as(f32, @floatFromInt(y0));
    const a = values[y0 * w + x0] * (1 - tx) + values[y0 * w + x1] * tx;
    const b = values[y1 * w + x0] * (1 - tx) + values[y1 * w + x1] * tx;
    return a * (1 - ty) + b * ty;
}

/// Clears the pieces of `mask` that hold fewer than `least` values.
fn drop(arena: Allocator, mask: []bool, w: usize, h: usize, least: usize) Allocator.Error!void {
    const seen = try arena.dupe(bool, mask);
    var piece: std.ArrayList(u32) = .empty;
    for (0..mask.len) |start| {
        if (!seen[start]) continue;
        piece.clearRetainingCapacity();
        try piece.append(arena, @intCast(start));
        seen[start] = false;
        var at: usize = 0;
        while (at < piece.items.len) : (at += 1) {
            const i = piece.items[at];
            const x = i % w;
            const y = i / w;
            for ([_]?usize{ if (x > 0) i - 1 else null, if (x + 1 < w) i + 1 else null, if (y > 0) i - w else null, if (y + 1 < h) i + w else null }) |beside| {
                const j = beside orelse continue;
                if (!seen[j]) continue;
                seen[j] = false;
                try piece.append(arena, @intCast(j));
            }
        }
        if (piece.items.len < least) {
            for (piece.items) |i| mask[i] = false;
        }
    }
}

/// How far each value is inside `mask`, or outside as less than 0.
fn signed(arena: Allocator, mask: []const bool, w: usize, h: usize) Allocator.Error![]f32 {
    const outside = try distances(arena, mask, w, h);
    const other = try arena.alloc(bool, mask.len);
    for (other, mask) |*o, m| o.* = !m;
    const inside = try distances(arena, other, w, h);
    for (inside, outside) |*in, out| in.* -= out;
    return inside;
}

/// The distance from each value to the nearest one set in `mask`: 0 there,
/// and as far as the sheet is wide and high where none is. After Felzenszwalb
/// and Huttenlocher, the lower envelope of parabolas along columns, then rows.
pub fn distances(arena: Allocator, mask: []const bool, w: usize, h: usize) Allocator.Error![]f32 {
    const none: f32 = @floatFromInt(w + h);
    const out = try arena.alloc(f32, mask.len);
    for (out, mask) |*d, m| d.* = if (m) 0 else none * none;
    const longest = @max(w, h);
    const line = try arena.alloc(f32, longest);
    const roots = try arena.alloc(usize, longest);
    const bounds = try arena.alloc(f32, longest + 1);
    for (0..w) |x| envelope(out, x, w, line[0..h], roots, bounds);
    for (0..h) |y| envelope(out, y * w, 1, line[0..w], roots, bounds);
    for (out) |*d| d.* = @min(@sqrt(d.*), none);
    return out;
}

fn envelope(values: []f32, start: usize, stride: usize, line: []f32, roots: []usize, bounds: []f32) void {
    for (line, 0..) |*v, i| v.* = values[start + i * stride];
    var k: usize = 0;
    roots[0] = 0;
    bounds[0] = -std.math.inf(f32);
    bounds[1] = std.math.inf(f32);
    for (1..line.len) |q| {
        const fq: f32 = @floatFromInt(q);
        while (true) {
            const p = roots[k];
            const fp: f32 = @floatFromInt(p);
            const meet = ((line[q] + fq * fq) - (line[p] + fp * fp)) / (2 * (fq - fp));
            if (meet <= bounds[k] and k > 0) {
                k -= 1;
                continue;
            }
            if (meet <= bounds[k]) {
                roots[0] = q;
            } else {
                k += 1;
                roots[k] = q;
                bounds[k] = meet;
            }
            bounds[k + 1] = std.math.inf(f32);
            break;
        }
    }
    k = 0;
    for (0..line.len) |q| {
        const fq: f32 = @floatFromInt(q);
        while (bounds[k + 1] < fq) k += 1;
        const far = fq - @as(f32, @floatFromInt(roots[k]));
        values[start + q * stride] = far * far + line[roots[k]];
    }
}

/// Smooth noise from -1 to 1 with features `wide` across; `seed` tells one
/// layer from another.
pub fn rough(x: f32, y: f32, wide: f32, seed: u32) f32 {
    // Each layer lies at an angle of its own, so that no lattice shows.
    const turn = 0.7 + 1.9 * @as(f32, @floatFromInt(seed));
    const c = @cos(turn);
    const s = @sin(turn);
    // Moved well clear of 0, below which there is no lattice.
    const fx = (c * x - s * y) / wide + 65536;
    const fy = (s * x + c * y) / wide + 65536;
    const x0 = @floor(fx);
    const y0 = @floor(fy);
    const tx = rise(0, 1, fx - x0);
    const ty = rise(0, 1, fy - y0);
    const ix: u32 = @intFromFloat(x0);
    const iy: u32 = @intFromFloat(y0);
    const a = hashed(ix, iy, seed) * (1 - tx) + hashed(ix + 1, iy, seed) * tx;
    const b = hashed(ix, iy + 1, seed) * (1 - tx) + hashed(ix + 1, iy + 1, seed) * tx;
    return a * (1 - ty) + b * ty;
}

pub fn hashed(x: u32, y: u32, seed: u32) f32 {
    var v = x *% 0x85ebca6b ^ y *% 0xc2b2ae35 ^ seed *% 0x9e3779b9;
    v ^= v >> 15;
    v *%= 0x2c1b3c6d;
    v ^= v >> 12;
    v *%= 0x297a2d39;
    v ^= v >> 15;
    return @as(f32, @floatFromInt(v >> 8)) / (1 << 23) - 1;
}

/// The height of a rounded edge, 0 at `t` = 0 and 1 from `t` = 1.
fn dome(t: f32) f32 {
    const away = 1 - std.math.clamp(t, 0, 1);
    return @sqrt(1 - away * away);
}

fn rise(lo: f32, hi: f32, x: f32) f32 {
    const t = std.math.clamp((x - lo) / (hi - lo), 0, 1);
    return t * t * (3 - 2 * t);
}

fn size(radius: f32) usize {
    return @intFromFloat(@max(1, @round(radius)));
}

fn mix(a: Vec, b: Vec, share: f32) Vec {
    var out: Vec = undefined;
    for (&out, a, b) |*o, p, q| o.* = p + (q - p) * share;
    return out;
}

fn dot(a: Vec, b: Vec) f32 {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

fn unitOf(a: Vec) Vec {
    const len = @sqrt(dot(a, a));
    return .{ a[0] / len, a[1] / len, a[2] / len };
}

pub fn linear(rgb: style.Rgb) Vec {
    var out: Vec = undefined;
    for (&out, rgb) |*o, v| {
        const c = @as(f32, @floatFromInt(v)) / 255;
        o.* = if (c <= 0.04045) c / 12.92 else std.math.pow(f32, (c + 0.055) / 1.055, 2.4);
    }
    return out;
}

/// Linear light as a value of a picture, both 0 to 1.
pub fn coded(v: f32) f32 {
    const c = std.math.clamp(v, 0, 1);
    return if (c <= 0.0031308) 12.92 * c else 1.055 * std.math.pow(f32, c, 1.0 / 2.4) - 0.055;
}

/// Light as film takes it, with a shoulder that keeps the highlights.
fn toned(c: Vec) Vec {
    var out: Vec = undefined;
    for (&out, c) |*o, v| o.* = coded(v * (2.51 * v + 0.03) / (v * (2.43 * v + 0.59) + 0.14));
    return out;
}

pub fn byte(v: f32) u8 {
    return @intFromFloat(std.math.clamp(@round(v * 255), 0, 255));
}

test "distances are to the nearest value set" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const w = 17;
    const h = 11;
    var mask: [w * h]bool = @splat(false);
    const set = [_][2]usize{ .{ 2, 3 }, .{ 12, 9 }, .{ 13, 0 } };
    for (set) |p| mask[p[1] * w + p[0]] = true;
    const found = try distances(arena.allocator(), &mask, w, h);
    for (found, 0..) |d, i| {
        var least: f32 = std.math.inf(f32);
        for (set) |p| {
            const dx = @as(f32, @floatFromInt(p[0])) - @as(f32, @floatFromInt(i % w));
            const dy = @as(f32, @floatFromInt(p[1])) - @as(f32, @floatFromInt(i / w));
            least = @min(least, @sqrt(dx * dx + dy * dy));
        }
        try std.testing.expectApproxEqAbs(least, d, 1e-3);
    }
    @memset(&mask, false);
    for (try distances(arena.allocator(), &mask, w, h)) |d| try std.testing.expectEqual(@as(f32, w + h), d);
}

test "small pieces are dropped and large ones kept" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var mask = [_]bool{ true, true, false, true, true, true, false, false };
    try drop(arena.allocator(), &mask, 4, 2, 2);
    try std.testing.expectEqualSlices(bool, &.{ true, true, false, false, true, true, false, false }, &mask);
}
