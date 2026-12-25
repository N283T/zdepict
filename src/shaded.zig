//! The shaded SVG: the picture a PNG has, as shapes.
//!
//! What `paint.zig` works out for each sample is drawn here as a few layers,
//! each the outline of where something holds, over one another:
//!
//! 1. `shadow`: the drop shadow, in steps of translucent black.
//! 2. `fill`: every colour, flat, one path each.
//! 3. `shade`: the contact shadows and the tones of the light, in black.
//! 4. `gloss`: the highlights, in white.
//! 5. `ink`: the lines, one path for each colour of ink.
//! 6. `fog`: the fading with depth, in steps of translucent white.
//!
//! The painter multiplies a colour by its shade and then mixes in the white
//! of highlight and fog, which is what black and white of some opacity do
//! over it. So no colour is mixed beforehand: a chain is one path of `fill`
//! in its own colour, whatever light falls on it, and can be recoloured
//! there.
//!
//! Definitions:
//! - Samples that lie under ink take after the nearest one that does not.
//!   Two colours that meet under a line then do so along its middle, and
//!   neither shows past it at any size.
//! - Paths of one layer overlap: each runs on for `lap` pixels under those
//!   painted after it, so that nothing shows through where they meet.
//! - A smooth quantity is drawn in equal steps: the outline of where it is
//!   at least half a step, one and a half, and so on.
//! - The looks `toon` and `flat` are made of these layers (`draws`). The
//!   lines of ink fade out in a PNG where a step in depth is small; here
//!   they end where they are half as strong.

const std = @import("std");
const raster = @import("raster.zig");
const paint = @import("paint.zig");
const quantize = @import("quantize.zig");
const style = @import("style.zig");
const trace = @import("trace.zig");

const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;
const Rgb = style.Rgb;
const Target = raster.Target;
pub const Error = Allocator.Error || Writer.Error;

/// Whether `look` is made of the layers drawn here.
pub fn draws(look: style.Look) bool {
    return look == .toon or look == .flat;
}

/// How far a path runs on under those painted after it, in pixels.
const lap = 1.0;
/// Shapes smaller than this many square pixels are left out, or for colours
/// given to what is around them.
const speck = 1.5;
/// How closely an outline is followed: how far a curve may be from it, in
/// samples, the least size of a shape, in square pixels, and what its
/// coordinates are rounded to, in hundredths of a pixel.
const Care = struct {
    tolerance: f32,
    least: f32,
    grain: i32,

    /// Edges that are seen as such.
    const edge: Care = .{ .tolerance = 0.7, .least = 0.25, .grain = 1 };
    const line: Care = .{ .tolerance = 0.7, .least = 0.5, .grain = 1 };
    const tone: Care = .{ .tolerance = 0.6, .least = 2 * speck, .grain = 1 };
    /// Steps of a smooth quantity, which no one sees one by one.
    const step: Care = .{ .tolerance = 0.9, .least = 4 * speck, .grain = 10 };
};
/// The most colours of `fill`, and of `ink`.
const most_fills = 128;
const most_inks = 16;

/// Writes what `target` holds as an SVG of `options.supersample` samples to
/// a pixel. Of the options those apply that the look has in a PNG.
pub fn write(gpa: Allocator, w: *Writer, target: *const Target, options: paint.Options, dpi: ?f32) Error!void {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const ss = options.supersample;
    try @import("svg.zig").writeOpen(w, @intCast(target.width / ss), @intCast(target.height / ss), dpi);
    if (options.background) |bg| if (!options.transparent) {
        try w.print("<rect width=\"100%\" height=\"100%\" fill=\"{f}\"/>\n", .{hex(bg)});
    };
    if (paint.depthSpan(target, options.depth)) |span| {
        var painter: Painter = .{ .gpa = gpa, .w = w, .target = target, .options = options, .ss = @floatFromInt(ss) };
        try painter.run(arena, span);
    }
    try w.writeAll("</svg>\n");
}

const Painter = struct {
    gpa: Allocator,
    w: *Writer,
    target: *const Target,
    options: paint.Options,
    /// Samples to a pixel.
    ss: f32,

    fn run(self: *Painter, arena: Allocator, span: [2]f32) Error!void {
        const target = self.target;
        const options = self.options;
        const tune = paint.tuning(options.look);
        const n = target.id.len;
        const field = try arena.alloc(f32, n);

        if (options.shadow) {
            for (field, target.id) |*value, id| value.* = if (id != raster.background) 1 else 0;
            const cover = try paint.blur(arena, field, target.width, target.height, paint.Shadow.radius(target.width));
            const cast: paint.Shadow = .of(cover, target.width, target.height);
            for (field, 0..) |*value, i| value.* = paint.Shadow.strength * cast.at(i % target.width, i / target.width);
            try self.steps("shadow", "#000", field, 16, 0);
        }

        const ink = try arena.alloc(f32, n);
        const ink_source = try arena.alloc(u32, n);
        @memset(ink, 0);
        @memset(ink_source, 0);
        try paint.layInk(self.gpa, target, tune, options, ink, ink_source);
        const seen = try self.uncovered(arena, ink);

        // Colours.
        {
            const colors = try arena.alloc(Rgb, n);
            const present = try arena.alloc(bool, n);
            for (colors, present, seen) |*rgb, *is, i| {
                is.* = target.id[i] != raster.background;
                rgb.* = if (is.*) bytes(paint.saturated(floats(target.albedo[i]), options.saturation)) else .{ 0, 0, 0 };
            }
            try self.w.writeAll("<g id=\"fill\">\n");
            try self.colored(colors, present, null, most_fills);
            try self.w.writeAll("</g>\n");
        }

        // Shade.
        var contact = try paint.Contact.of(arena, target, span[0]);
        defer contact.deinit(arena);
        try self.w.writeAll("<g id=\"shade\">\n");
        const contrast = options.contrast;
        for (field, seen) |*value, i| {
            if (target.id[i] == raster.background) {
                value.* = 0;
                continue;
            }
            const occluded = @min(options.occlusion * contact.at(tune, i, target.depth[i]), 1);
            // The light of `flat` hardly changes: it goes with these.
            const lit = if (options.look == .flat) darkened(paint.flatLit(target.normal[i][2]), contrast) else 1;
            value.* = 1 - lit * (1 - occluded);
        }
        try self.steps(null, "#000", field, 7, 2);
        if (options.look != .flat) {
            const tones = paint.toon_tones;
            const middle = darkened(tones[0] + tones[1], contrast);
            const shade = darkened(tones[0], contrast);
            const opacity = [2]f32{ 1 - middle, if (middle > 0) 1 - shade / middle else 0 };
            for (opacity, [2]usize{ 1, 0 }) |amount, step| {
                const edge = paint.toon_steps[step];
                for (field, seen) |*value, i| {
                    value.* = if (target.id[i] == raster.background) 0 else 1 - paint.smoothstep(edge[0], edge[1], paint.dot(target.normal[i], paint.light));
                }
                try self.region("#000", amount, field);
            }
        }
        try self.w.writeAll("</g>\n");
        const gloss = @min(paint.toon_gloss * options.gloss, 1);
        if (options.look != .flat and gloss > 0) {
            for (field, seen) |*value, i| {
                value.* = if (target.id[i] == raster.background) 0 else paint.smoothstep(paint.toon_gloss_step[0], paint.toon_gloss_step[1], paint.dot(target.normal[i], paint.half_vector));
            }
            try self.w.writeAll("<g id=\"gloss\">\n");
            try self.region("#fff", gloss, field);
            try self.w.writeAll("</g>\n");
        }

        // Ink.
        if (options.outline > 0) {
            const colors = try arena.alloc(Rgb, n);
            const present = try arena.alloc(bool, n);
            const plain = floats(options.ink orelse style.ink);
            for (colors, present, ink, ink_source) |*rgb, *is, amount, source| {
                is.* = amount > 0;
                rgb.* = if (!is.*) .{ 0, 0, 0 } else if (options.ink) |given| given else bytes(paint.tintedInk(plain, floats(target.albedo[source]), options.ink_tint));
            }
            try self.w.writeAll("<g id=\"ink\">\n");
            try self.colored(colors, present, ink, most_inks);
            try self.w.writeAll("</g>\n");
        }

        const depth = @max(span[1] - span[0], 1e-3);
        for (field, target.depth, target.id) |*value, z, id| {
            value.* = if (id == raster.background) 0 else std.math.clamp(options.fog * (1 - (z - span[0]) / depth), 0, 1);
        }
        try self.steps("fog", "#fff", field, 6, 1);
    }

    /// For every sample the one it takes after: itself, or if it lies under
    /// ink the nearest that does not (by a chamfer distance, in two sweeps).
    fn uncovered(self: *Painter, arena: Allocator, ink: []const f32) Allocator.Error![]const u32 {
        const w = self.target.width;
        const h = self.target.height;
        const from = try arena.alloc(u32, ink.len);
        const far = try arena.alloc(u32, ink.len);
        const none = std.math.maxInt(u32) / 2;
        for (from, far, ink, 0..) |*f, *d, amount, i| {
            f.* = @intCast(i);
            d.* = if (amount > 0.5) none else 0;
        }
        const Step = struct { dx: isize, dy: isize, cost: u32 };
        const ahead = [_]Step{ .{ .dx = -1, .dy = 0, .cost = 5 }, .{ .dx = 0, .dy = -1, .cost = 5 }, .{ .dx = -1, .dy = -1, .cost = 7 }, .{ .dx = 1, .dy = -1, .cost = 7 } };
        for ([_]isize{ 1, -1 }) |way| {
            for (0..h) |row| {
                const y = if (way > 0) row else h - 1 - row;
                for (0..w) |column| {
                    const x = if (way > 0) column else w - 1 - column;
                    const i = y * w + x;
                    if (far[i] == 0) continue;
                    for (ahead) |step| {
                        const xx = @as(isize, @intCast(x)) + step.dx * way;
                        const yy = @as(isize, @intCast(y)) + step.dy * way;
                        if (xx < 0 or yy < 0 or xx >= w or yy >= h) continue;
                        const j = @as(usize, @intCast(yy)) * w + @as(usize, @intCast(xx));
                        if (far[j] + step.cost < far[i]) {
                            far[i] = far[j] + step.cost;
                            from[i] = from[j];
                        }
                    }
                }
            }
        }
        return from;
    }

    /// Writes `field` as `count` steps of `color`, whose opacities add up
    /// over one another to the field's own, after `passes` of a light blur;
    /// in a group of its own if it has a name.
    fn steps(self: *Painter, name: ?[]const u8, color: []const u8, field: []f32, count: usize, passes: usize) Error!void {
        var top: f32 = 0;
        for (field) |value| top = @max(top, value);
        if (name) |id| try self.w.print("<g id=\"{s}\">\n", .{id});
        // Steps finer than a level of grey would not be seen.
        if (top > 0.004) {
            var arena_state: std.heap.ArenaAllocator = .init(self.gpa);
            defer arena_state.deinit();
            const padded = try self.pad(arena_state.allocator(), field, passes);
            var before: f32 = 0;
            for (0..count) |k| {
                const share = 1 / @as(f32, @floatFromInt(count));
                const at = top * (@as(f32, @floatFromInt(k)) + 0.5) * share;
                const total = top * @as(f32, @floatFromInt(k + 1)) * share;
                const opacity = if (before < 1) 1 - (1 - total) / (1 - before) else 0;
                before = total;
                try self.contour(color, opacity, padded, at, .step);
            }
        }
        if (name != null) try self.w.writeAll("</g>\n");
    }

    /// Writes where `field` is over a half, in `color` of `opacity`.
    fn region(self: *Painter, color: []const u8, opacity: f32, field: []f32) Error!void {
        if (opacity <= 0.002) return;
        var arena_state: std.heap.ArenaAllocator = .init(self.gpa);
        defer arena_state.deinit();
        try self.contour(color, opacity, try self.pad(arena_state.allocator(), field, 1), 0.5, .tone);
    }

    const Padded = struct { field: []f32, width: usize, height: usize };

    /// Samples added around the picture, so that a shape that runs off it is
    /// closed outside and not along its edge.
    const ring = 4;

    /// `field` with its edge samples repeated around it, lightly blurred.
    fn pad(self: *Painter, arena: Allocator, field: []const f32, passes: usize) Allocator.Error!Padded {
        const w = self.target.width;
        const h = self.target.height;
        const out: Padded = .{ .field = try arena.alloc(f32, (w + 2 * ring) * (h + 2 * ring)), .width = w + 2 * ring, .height = h + 2 * ring };
        for (0..out.height) |y| {
            const from = (std.math.clamp(y, ring, h + ring - 1) - ring) * w;
            const to = out.field[y * out.width ..][0..out.width];
            @memset(to[0..ring], field[from]);
            @memcpy(to[ring..][0..w], field[from..][0..w]);
            @memset(to[ring + w ..], field[from + w - 1]);
        }
        if (passes > 0) trace.soften(out.field, try arena.alloc(f32, out.field.len), out.width, out.height, passes);
        return out;
    }

    /// Writes one path around where `padded` is at least `level`.
    fn contour(self: *Painter, color: []const u8, opacity: f32, padded: Padded, level: f32, care: Care) Error!void {
        var arena_state: std.heap.ArenaAllocator = .init(self.gpa);
        defer arena_state.deinit();
        var path: Writer.Allocating = .init(self.gpa);
        defer path.deinit();
        try self.outline(arena_state.allocator(), &path.writer, padded.field, padded.width, padded.height, level, .{ -ring, -ring }, care);
        if (path.written().len == 0) return;
        try self.w.print("<path fill=\"{s}\" fill-opacity=\"{d:.3}\" d=\"{s}\"/>\n", .{ color, opacity, path.written() });
    }

    /// Appends the outline of where `field` is at least `level` to a path,
    /// without the shapes and holes that `care` leaves out.
    fn outline(self: *Painter, arena: Allocator, w: *Writer, field: []const f32, width: usize, height: usize, level: f32, shift: trace.Point, care: Care) Error!void {
        for (try trace.loops(arena, field, width, height, level)) |loop| {
            if (@abs(loop.area) < care.least * self.ss * self.ss) continue;
            for (loop.points) |*p| p.* = .{ p[0] + shift[0], p[1] + shift[1] };
            try trace.writeCurves(w, try trace.fit(arena, loop.points, care.tolerance), 1 / self.ss, care.grain);
        }
    }

    /// Writes the samples that are `present` in their `colors`, one path to
    /// a colour and `most` of them at most, the ones that cover most first.
    /// Where `amount` is given, a shape ends where that is a half.
    fn colored(self: *Painter, colors: []const Rgb, present: []const bool, amount: ?[]const f32, most: usize) Error!void {
        var arena_state: std.heap.ArenaAllocator = .init(self.gpa);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        const w = self.target.width;
        const h = self.target.height;
        const palette, const labels = try ranked(arena, colors, present, most);
        try self.settle(arena, labels, w, h, palette.len, amount != null);

        // Each connected patch of a colour is traced within its own box.
        const patch = try arena.alloc(u32, labels.len);
        @memset(patch, 0);
        var patches: std.ArrayList(Patch) = .empty;
        var stack: std.ArrayList(u32) = .empty;
        for (labels, 0..) |label, start| {
            if (label == 0 or patch[start] != 0) continue;
            const number: u32 = @intCast(patches.items.len + 1);
            try patches.append(arena, try flood(arena, &stack, labels, patch, w, h, start, number));
        }
        const paths = try arena.alloc(Writer.Allocating, palette.len);
        for (paths) |*path| path.* = .init(arena);
        var scratch_state: std.heap.ArenaAllocator = .init(self.gpa);
        defer scratch_state.deinit();
        const under: usize = @intFromFloat(@ceil(lap * self.ss));
        for (patches.items, 1..) |one, number| {
            _ = scratch_state.reset(.retain_capacity);
            const scratch = scratch_state.allocator();
            const margin = under + ring;
            const bw = one.max[0] - one.min[0] + 1 + 2 * margin;
            const bh = one.max[1] - one.min[1] + 1 + 2 * margin;
            const field = try scratch.alloc(f32, bw * bh);
            const inside = try scratch.alloc(bool, bw * bh);
            const at = try scratch.alloc(u32, bw * bh);
            for (0..bh) |y| {
                // Past the picture's edge the patch goes on as it ends there.
                const yy = std.math.clamp(one.min[1] + y, margin, h - 1 + margin) - margin;
                for (0..bw) |x| {
                    const xx = std.math.clamp(one.min[0] + x, margin, w - 1 + margin) - margin;
                    const i = yy * w + xx;
                    at[y * bw + x] = @intCast(i);
                    inside[y * bw + x] = patch[i] == number;
                }
            }
            try lapOver(scratch, inside, at, labels, one.label, bw, bh, under);
            for (field, inside, at) |*value, is, i| value.* = if (!is) 0 else if (amount) |given| given[i] else 1;
            trace.soften(field, try scratch.alloc(f32, field.len), bw, bh, if (amount == null) 2 else 1);
            const shift: trace.Point = .{ @as(f32, @floatFromInt(one.min[0])) - @as(f32, @floatFromInt(margin)), @as(f32, @floatFromInt(one.min[1])) - @as(f32, @floatFromInt(margin)) };
            try self.outline(scratch, &paths[one.label - 1].writer, field, bw, bh, 0.5, shift, if (amount == null) .edge else .line);
        }
        for (palette, paths) |rgb, *path| {
            if (path.written().len == 0) continue;
            try self.w.print("<path fill=\"{f}\" d=\"{s}\"/>\n", .{ hex(rgb), path.written() });
        }
    }

    /// Gives the samples of `labels` that are too few together to be a shape
    /// to the labels around them. 0 is nothing,
    /// and stays so where `keep` is set.
    fn settle(self: *Painter, arena: Allocator, labels: []u16, w: usize, h: usize, count: usize, keep: bool) Allocator.Error!void {
        const votes = try arena.alloc(u8, count + 1);
        @memset(votes, 0);
        const before = try arena.alloc(u16, labels.len);
        for (0..2) |_| {
            @memcpy(before, labels);
            for (0..h) |y| {
                for (0..w) |x| {
                    const i = y * w + x;
                    const own = before[i];
                    if (keep and own == 0) continue;
                    // The usual sample lies among its like.
                    if (x > 0 and y > 0 and x + 1 < w and y + 1 < h and
                        before[i - w - 1] == own and before[i - w + 1] == own and before[i + w - 1] == own and before[i + w + 1] == own and
                        before[i - 1] == own and before[i + 1] == own and before[i - w] == own and before[i + w] == own) continue;
                    var best = own;
                    const x0 = x -| 2;
                    const x1 = @min(x + 2, w - 1);
                    const y0 = y -| 2;
                    const y1 = @min(y + 2, h - 1);
                    for (y0..y1 + 1) |yy| for (before[yy * w + x0 .. yy * w + x1 + 1]) |label| {
                        votes[label] += 1;
                    };
                    // Of a line two samples wide ten of the 25 are its own.
                    if (votes[own] < 8) for (y0..y1 + 1) |yy| for (before[yy * w + x0 .. yy * w + x1 + 1]) |label| {
                        if (keep and label == 0) continue;
                        if (votes[label] > votes[best]) best = label;
                    };
                    for (y0..y1 + 1) |yy| for (before[yy * w + x0 .. yy * w + x1 + 1]) |label| {
                        votes[label] = 0;
                    };
                    labels[i] = best;
                }
            }
        }
        // What is still a speck goes to the label it borders on most.
        const least: usize = @intFromFloat(@ceil(speck * self.ss * self.ss));
        const patch = try arena.alloc(u32, labels.len);
        @memset(patch, 0);
        const borders = try arena.alloc(u32, count + 1);
        @memset(borders, 0);
        var stack: std.ArrayList(u32) = .empty;
        var members: std.ArrayList(u32) = .empty;
        var number: u32 = 0;
        for (0..labels.len) |start| {
            if (labels[start] == 0 or patch[start] != 0) continue;
            number += 1;
            const one = try flood(arena, &stack, labels, patch, w, h, start, number);
            if (one.count >= least) continue;
            members.clearRetainingCapacity();
            var best: u16 = one.label;
            for (one.min[1]..one.max[1] + 1) |y| for (one.min[0]..one.max[0] + 1) |x| {
                const i = y * w + x;
                if (patch[i] != number) continue;
                try members.append(arena, @intCast(i));
                for ([4]?usize{ if (x > 0) i - 1 else null, if (x + 1 < w) i + 1 else null, if (y > 0) i - w else null, if (y + 1 < h) i + w else null }) |near| {
                    const label = labels[near orelse continue];
                    if (label == one.label or (keep and label == 0)) continue;
                    borders[label] += 1;
                    if (best == one.label or borders[label] > borders[best]) best = label;
                }
            };
            for (members.items) |i| {
                const x = i % w;
                const y = i / w;
                for ([4]?usize{ if (x > 0) i - 1 else null, if (x + 1 < w) i + 1 else null, if (y > 0) i - w else null, if (y + 1 < h) i + w else null }) |near| {
                    borders[labels[near orelse continue]] = 0;
                }
            }
            for (members.items) |i| labels[i] = best;
        }
    }
};

const Patch = struct { label: u16, min: [2]usize, max: [2]usize, count: usize };

/// Marks with `number` in `patch` the samples connected to `start` that have
/// its label.
fn flood(arena: Allocator, stack: *std.ArrayList(u32), labels: []const u16, patch: []u32, w: usize, h: usize, start: usize, number: u32) Allocator.Error!Patch {
    var out: Patch = .{ .label = labels[start], .min = .{ start % w, start / w }, .max = .{ start % w, start / w }, .count = 0 };
    patch[start] = number;
    try stack.append(arena, @intCast(start));
    while (stack.pop()) |i| {
        const x = i % w;
        const y = i / w;
        out.count += 1;
        out.min = .{ @min(out.min[0], x), @min(out.min[1], y) };
        out.max = .{ @max(out.max[0], x), @max(out.max[1], y) };
        for ([4]?usize{ if (x > 0) i - 1 else null, if (x + 1 < w) i + 1 else null, if (y > 0) i - w else null, if (y + 1 < h) i + w else null }) |near| {
            const j = near orelse continue;
            if (patch[j] != 0 or labels[j] != out.label) continue;
            patch[j] = number;
            try stack.append(arena, @intCast(j));
        }
    }
    return out;
}

/// Grows `inside` by `under` samples into the samples whose label is
/// painted later than `label`. `at` is the sample of each in `labels`.
fn lapOver(arena: Allocator, inside: []bool, at: []const u32, labels: []const u16, label: u16, w: usize, h: usize, under: usize) Allocator.Error!void {
    var front: std.ArrayList(u32) = .empty;
    var next: std.ArrayList(u32) = .empty;
    for (inside, 0..) |is, i| {
        if (is) try front.append(arena, @intCast(i));
    }
    for (0..under) |_| {
        next.clearRetainingCapacity();
        for (front.items) |i| {
            const x = i % w;
            const y = i / w;
            for ([4]?usize{ if (x > 0) i - 1 else null, if (x + 1 < w) i + 1 else null, if (y > 0) i - w else null, if (y + 1 < h) i + w else null }) |near| {
                const j = near orelse continue;
                if (inside[j] or labels[at[j]] <= label) continue;
                inside[j] = true;
                try next.append(arena, @intCast(j));
            }
        }
        std.mem.swap(std.ArrayList(u32), &front, &next);
    }
}

/// The distinct colours of the samples that are `present`, at most `most`,
/// from the one that covers most; and for each sample the number of its
/// colour from 1, or 0.
fn ranked(arena: Allocator, colors: []const Rgb, present: []const bool, most: usize) Allocator.Error!struct { []const Rgb, []u16 } {
    var index: std.AutoArrayHashMapUnmanaged(Rgb, u32) = .empty;
    for (colors, present) |rgb, is| {
        if (!is) continue;
        const entry = try index.getOrPut(arena, rgb);
        entry.value_ptr.* = if (entry.found_existing) entry.value_ptr.* + 1 else 1;
    }
    // Each distinct colour's place among those kept.
    const place = try arena.alloc(u16, index.count());
    var kept: []Rgb = undefined;
    var counts: []u32 = undefined;
    if (index.count() <= most) {
        kept = try arena.dupe(Rgb, index.keys());
        counts = try arena.dupe(u32, index.values());
        for (place, 0..) |*p, i| p.* = @intCast(i);
    } else {
        const rgba = try arena.alloc(u8, index.count() * 4);
        for (index.keys(), 0..) |rgb, i| rgba[i * 4 ..][0..4].* = .{ rgb[0], rgb[1], rgb[2], 255 };
        const reduced = try quantize.reduce(arena, rgba, most);
        kept = try arena.alloc(Rgb, reduced.palette.len);
        counts = try arena.alloc(u32, kept.len);
        @memset(counts, 0);
        for (kept, reduced.palette) |*rgb, entry| rgb.* = entry[0..3].*;
        for (place, reduced.indices, index.values()) |*p, k, count| {
            p.* = k;
            counts[k] += count;
        }
    }
    const order = try arena.alloc(u16, kept.len);
    for (order, 0..) |*o, i| o.* = @intCast(i);
    const By = struct {
        fn count(tally: []const u32, a: u16, b: u16) bool {
            return if (tally[a] != tally[b]) tally[a] > tally[b] else a < b;
        }
    };
    std.mem.sort(u16, order, @as([]const u32, counts), By.count);
    const rank = try arena.alloc(u16, kept.len);
    const palette = try arena.alloc(Rgb, kept.len);
    for (order, 0..) |o, i| {
        rank[o] = @intCast(i + 1);
        palette[i] = kept[o];
    }
    const labels = try arena.alloc(u16, colors.len);
    for (labels, colors, present) |*label, rgb, is| label.* = if (is) rank[place[index.getIndex(rgb).?]] else 0;
    return .{ palette, labels };
}

/// `lit` as far from full light as `contrast` says.
fn darkened(lit: f32, contrast: f32) f32 {
    return @max(1 - (1 - lit) * contrast, 0);
}

fn floats(rgb: Rgb) [3]f32 {
    return .{ @floatFromInt(rgb[0]), @floatFromInt(rgb[1]), @floatFromInt(rgb[2]) };
}

fn bytes(rgb: [3]f32) Rgb {
    var out: Rgb = undefined;
    for (rgb, &out) |value, *byte| byte.* = @intFromFloat(std.math.clamp(@round(value), 0, 255));
    return out;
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
