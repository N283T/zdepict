//! The shaded SVG: the picture a PNG has, as shapes.
//!
//! What `paint.zig` works out for each sample is drawn here as a few layers,
//! each the outline of where something holds, over one another. A look has
//! those of these that it is made of:
//!
//! 1. `paper`: the grid of `blueprint` and the display of `cyber`.
//! 2. `shadow`: the drop shadow, in steps of translucent black; `border`:
//!    that of `sticker`.
//! 3. `fill`: every colour, flat, one path each.
//! 4. `shade`: the tones of the light and the contact shadows, in black (or
//!    in the colour of the paper, where a look lays its colours on it).
//! 5. `dots`: the screen of `comic`. `scan`: the lines of a display.
//! 6. `gloss`: the highlights, in white.
//! 7. `lines`: the shade of `hatch` and `engraving`.
//! 8. `ink`: the lines, one path for each colour of ink.
//! 9. `fog`: the fading with depth, in steps of the translucent background, or white.
//! 10. `glow`: the light of the ink of `neon` and `cyber`, under the ink.
//! 11. `grain`: that of `chalk`, a pattern of specks.
//!
//! The looks of `plot.zig` have layers of their own: `sheet-1` and up, the
//! papers of `papercut` from the farthest, each with its shadow; `panes`,
//! those of `stained`; and the strokes, `outline`, `fold`, `contour`,
//! `index`, `lead` and `crease`.
//!
//! The painter multiplies a colour by its shade and then mixes in the white
//! of highlight and fog, which is what black and white of some opacity do
//! over it. So no light is mixed into a colour beforehand: a chain is one
//! path of `fill`, whatever light falls on it, and can be recoloured there.
//!
//! Definitions:
//! - Samples that lie under ink take after the nearest one that does not.
//!   Two colours that meet under a line then do so along its middle, and
//!   neither shows past it at any size.
//! - Paths of one layer overlap: each runs on for `lap` pixels under those
//!   painted after it, so that nothing shows through where they meet.
//! - A smooth quantity is drawn in equal steps: the outline of where it is
//!   at least half a step, one and a half, and so on.
//! - The lines of ink fade out in a PNG where a step in depth is small; here
//!   they end where they are half as strong.
//! - Written apart (`Part.apart`) a picture has such a stack for each chain
//!   and ligand, of the samples it is seen at, and looks the same: each part
//!   is painted by itself on the piece of the picture around it.
//! - `pixel` is no such stack but its squares (`writePixels`). `silhouette`,
//!   `cutout` and `ascii` are drawn elsewhere (`outline.zig`, `ascii.zig`).

const std = @import("std");
const raster = @import("raster.zig");
const motif = @import("motif.zig");
const lighting_mod = @import("light.zig");
const overlay = @import("overlay.zig");
const paint = @import("paint.zig");
const plot = @import("plot.zig");
const quantize = @import("quantize.zig");
const style = @import("style.zig");
const trace = @import("trace.zig");

const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;
const Rgb = style.Rgb;
const Target = raster.Target;
pub const Error = Allocator.Error || Writer.Error;

/// Whether `look` is drawn here.
pub fn draws(look: style.Look) bool {
    return switch (look) {
        .silhouette, .cutout, .ascii => false,
        else => !look.onlyPixels(),
    };
}

/// How far a path runs on under those painted after it, in pixels.
const lap = 1.0;
/// Shapes smaller than this many square pixels are left out, or for colours
/// given to what is around them.
const speck = 1.5;
/// The same for a line of engraving, in square pixels.
const scrap = 5.0;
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
/// The most colours of `fill`, of `ink`, of ink whose colour has light in
/// it, and of a smooth quantity in colours.
const most_fills = 128;
const most_panes = 1024;
const most_inks = 16;
const most_lit_inks = 48;
const most_shines = 24;

/// Which of the layers to write, and how.
pub const Part = struct {
    /// Put before the ids of the layers, which are unique in a file.
    prefix: []const u8 = "",
    /// What lies behind the bodies: the background, the shadow and the
    /// border of `sticker`; and the bodies themselves.
    behind: bool = true,
    bodies: bool = true,
    /// How strong the shadow is, as a share of the look's own.
    shadow: f32 = 1,
    /// Leave out of the shadow and the border what lies under the bodies,
    /// where these are glass.
    ring: bool = false,
    /// Write the bodies apart, a group for each of the target's `parts`.
    apart: bool = false,
};

/// Writes what `target` holds as an SVG of `options.supersample` samples to
/// a pixel. Of the options those apply that the look has in a PNG.
pub fn write(gpa: Allocator, w: *Writer, target: *const Target, options: paint.Options, dpi: ?f32, apart: bool) Error!void {
    try open(w, target, options, dpi);
    try writePart(gpa, w, target, options, .{ .apart = apart });
    try close(w);
}

pub fn open(w: *Writer, target: *const Target, options: paint.Options, dpi: ?f32) Writer.Error!void {
    const ss = options.supersample;
    try @import("svg.zig").writeOpen(w, @intCast(target.width / ss), @intCast(target.height / ss), dpi);
}

pub fn close(w: *Writer) Writer.Error!void {
    try w.writeAll("</svg>\n");
}

pub fn writeBackground(w: *Writer, rgb: Rgb) Writer.Error!void {
    try w.print("<rect width=\"100%\" height=\"100%\" fill=\"{f}\"/>\n", .{hex(rgb)});
}

/// Writes the layers of one picture into an SVG that is open.
pub fn writePart(gpa: Allocator, w: *Writer, target: *const Target, options: paint.Options, part: Part) Error!void {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    var painter: Painter = try .of(gpa, arena_state.allocator(), w, target, options, part);
    if (part.behind) try painter.behind();
    if (!part.bodies or painter.span == null) return;
    const named = if (target.parts) |*parts| parts.list.len > 0 else false;
    if (part.apart and named) try painter.apart() else try painter.bodies();
}

/// Glass that is more opaque where it turns away from the viewer.
pub const Rim = struct {
    /// How opaque the glass is already, face-on.
    face_on: f32,
    /// How far the rim goes, 0 to 1.
    amount: f32,
    /// What it turns to there; `null` for its own colour.
    color: ?Rgb,
    /// How far glass is turned away, for the component of its normal
    /// towards the viewer.
    away: *const fn (f32) f32,
};

/// Writes the part of glass that `rim` adds over a picture of it written
/// with the opacity `rim.face_on`: the picture's own colours again, in steps.
pub fn writeRim(gpa: Allocator, w: *Writer, target: *const Target, options: paint.Options, part: Part, rim: Rim) Error!void {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var painter: Painter = try .of(gpa, arena, w, target, options, part);
    if (painter.span == null or rim.face_on >= 1) return;
    const n = target.id.len;
    const colors = try arena.alloc(Rgb, n);
    const field = try arena.alloc(f32, n);
    const present = try arena.alloc(bool, n);
    for (colors, field, present, 0..) |*rgb, *value, *is, i| {
        value.* = 0;
        rgb.* = black;
        is.* = painter.drawn(i);
        if (!is.*) continue;
        const away = rim.away(@abs(target.normal[i][2]));
        value.* = rim.amount * away;
        // A colour of the rim's own covers the ink on the glass.
        const own = if (rim.color != null and painter.drawn(painter.seen[i])) painter.seen[i] else i;
        var c = if (painter.ink[own] > 0.5) painter.inkAt(own) else painter.colorAt(own);
        if (rim.color) |edge| {
            const toward = rim.amount * away * away;
            for (&c, edge) |*k, e| k.* += (@as(f32, @floatFromInt(e)) - k.*) * toward;
        }
        rgb.* = bytes(c);
    }
    try painter.coloredSteps("rim", colors, field, 6, most_shines);
    // The ink around the glass, which is edge-on.
    for (colors, field, present, painter.ink, 0..) |*rgb, *value, *is, amount, i| {
        is.* = !is.* and amount > 0;
        value.* = if (is.*) amount else 0;
        rgb.* = if (is.*) bytes(painter.inkAt(i)) else black;
    }
    try w.print("<g id=\"{s}edge\" opacity=\"{d:.3}\">\n", .{ part.prefix, rim.amount });
    try painter.colored(colors, present, field, most_inks, 0);
    try painter.end();
}

/// Writes `rgba`, a picture `width` squares wide, each `cell` pixels wide
/// and high, into an SVG that is open: the squares of each colour as one
/// path, those next to each other joined into rectangles. What has the
/// colour `ground` is left out. Where `parts` are given there is a group for
/// each, of a square's.
pub fn writePixels(gpa: Allocator, w: *Writer, rgba: []const u8, width: usize, cell: [2]f32, ground: ?Rgb, parts: ?PixelParts) Error!void {
    try w.print("<g id=\"pixels\" shape-rendering=\"crispEdges\" transform=\"scale({d}", .{cell[0]});
    if (cell[1] != cell[0]) try w.print(" {d}", .{cell[1]});
    try w.writeAll(")\">\n");
    if (parts) |given| {
        const alone = try gpa.alloc(u8, rgba.len);
        defer gpa.free(alone);
        for (0..given.names.len + 1) |k| {
            var any = false;
            for (given.of, 0..) |part, i| {
                const is = part == k and rgba[4 * i + 3] > 0;
                alone[4 * i ..][0..4].* = if (is) rgba[4 * i ..][0..4].* else @splat(0);
                any = any or is;
            }
            if (!any) continue;
            const name = if (k > 0) given.names[k - 1] else rest;
            try w.print("<g id=\"{s}\">\n<title>", .{name.id});
            try overlay.writeEscaped(w, name.title);
            try w.writeAll("</title>\n");
            try writeRuns(gpa, w, alone, width, ground);
            try w.writeAll("</g>\n");
        }
    } else try writeRuns(gpa, w, rgba, width, ground);
    try w.writeAll("</g>\n");
}

/// The part each square of a picture in pixels is of, 0 for none.
pub const PixelParts = struct {
    names: []const raster.Parts.Name,
    of: []const u16,

    /// Those of `target`, whose squares are `side` samples wide: the part
    /// that has most of each, and beside the bodies, where their ink runs,
    /// that of a square next to it.
    pub fn find(arena: Allocator, target: *const Target, side: usize, width: usize, height: usize) Allocator.Error!PixelParts {
        const parts = &target.parts.?;
        const direct = try arena.alloc(u16, width * height);
        const counts = try arena.alloc(u32, parts.list.len + 1);
        for (direct, 0..) |*part, i| {
            @memset(counts, 0);
            part.* = 0;
            for (i / width * side..@min((i / width + 1) * side, target.height)) |y| {
                for (i % width * side..@min((i % width + 1) * side, target.width)) |x| counts[parts.of[y * target.width + x]] += 1;
            }
            for (counts[1..], 1..) |count, k| {
                if (count > 0 and (part.* == 0 or count > counts[part.*])) part.* = @intCast(k);
            }
        }
        const of = try arena.dupe(u16, direct);
        for (of, 0..) |*part, i| {
            if (part.* != 0) continue;
            part.* = for (plot.beside(@intCast(i), width, height)) |near| {
                if (direct[near orelse continue] != 0) break direct[near.?];
            } else 0;
        }
        return .{ .names = parts.list, .of = of };
    }
};

/// What is drawn and has no name of its own.
const rest: raster.Parts.Name = .{ .id = "rest", .title = "The rest" };

fn writeRuns(gpa: Allocator, w: *Writer, rgba: []const u8, width: usize, ground: ?Rgb) Error!void {
    const height = rgba.len / 4 / width;
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var paths: std.AutoArrayHashMapUnmanaged([4]u8, Writer.Allocating) = .empty;
    const Run = struct { x: usize, y: usize, wide: usize, color: [4]u8 };
    // The rectangles that end in the row above, by where they start.
    var above = try arena.alloc(?Run, width);
    var now = try arena.alloc(?Run, width);
    @memset(above, null);
    const put = struct {
        fn f(a: Allocator, out: *std.AutoArrayHashMapUnmanaged([4]u8, Writer.Allocating), run: Run, end: usize) Error!void {
            const entry = try out.getOrPut(a, run.color);
            if (!entry.found_existing) entry.value_ptr.* = .init(a);
            try entry.value_ptr.writer.print("M{d} {d}h{d}v{d}h-{d}z", .{ run.x, run.y, run.wide, end - run.y, run.wide });
        }
    }.f;
    for (0..height) |y| {
        @memset(now, null);
        var x: usize = 0;
        while (x < width) {
            const color = rgba[(y * width + x) * 4 ..][0..4].*;
            const start = x;
            while (x < width and std.mem.eql(u8, &color, rgba[(y * width + x) * 4 ..][0..4])) x += 1;
            if (color[3] == 0 or (ground != null and color[3] == 255 and std.mem.eql(u8, color[0..3], &ground.?))) continue;
            var run: Run = .{ .x = start, .y = y, .wide = x - start, .color = color };
            if (above[start]) |up| if (up.wide == run.wide and std.mem.eql(u8, &up.color, &color)) {
                run.y = up.y;
                above[start] = null;
            };
            now[start] = run;
        }
        for (above) |ended| if (ended) |run| try put(arena, &paths, run, y);
        std.mem.swap([]?Run, &above, &now);
    }
    for (above) |ended| if (ended) |run| try put(arena, &paths, run, height);
    for (paths.keys(), paths.values()) |color, *path| {
        try w.print("<path fill=\"{f}\"", .{hex(color[0..3].*)});
        if (color[3] < 255) try w.print(" fill-opacity=\"{d:.3}\"", .{@as(f32, @floatFromInt(color[3])) / 255});
        try w.print(" d=\"{s}\"/>\n", .{path.written()});
    }
}

const black: Rgb = .{ 0, 0, 0 };
const white: Rgb = .{ 255, 255, 255 };

const Painter = struct {
    gpa: Allocator,
    /// What lives as long as the picture is worked on.
    arena: Allocator,
    w: *Writer,
    target: *const Target,
    options: paint.Options,
    part: Part,
    look: style.Look,
    /// The light as the look takes it, and where it has colours or is of two
    /// what the deepest tone leaves of a colour.
    lighting: lighting_mod.Lighting,
    tinted: bool,
    floor: f32,
    tune: paint.Tuning,
    paints: paint.Paints,
    /// Samples to a pixel.
    ss: f32,
    /// The depths drawn; `null` for an empty picture.
    span: ?[2]f32,
    contact: paint.Contact = undefined,
    ink: []f32 = &.{},
    ink_source: []u32 = &.{},
    /// The part whose stroke a sample lies under, for the looks of strokes
    /// written apart.
    ink_part: []u16 = &.{},
    /// For each sample the one it takes after (`uncovered`).
    seen: []const u32 = &.{},
    /// Whether no ink runs around the bodies, under which the edges of the
    /// layers could meet: then every layer runs on past the bodies, and all
    /// are cut to them at once.
    bare: bool = false,
    /// What a look of lines and flat shapes is made of.
    plan: ?plot.Plan = null,
    /// The dots of `comic`.
    screen: ?paint.Screen = null,
    /// The light of the ink at each sample, where it glows, and how strong
    /// it is in the mean on the ink itself, as a share of the ink's colour.
    shine: [3][]const f32 = .{ &.{}, &.{}, &.{} },
    own_light: f32 = 0,
    /// The whole picture, where `target` is cut out of it around one part
    /// (`only`), and where in it that starts, in samples.
    whole: *const Target,
    from: [2]usize = .{ 0, 0 },
    /// The one part painted, and the samples its shapes cover: all of it
    /// that is seen, and some of what lies under the parts painted later.
    only: ?u16 = null,
    within: []const bool = &.{},

    fn of(gpa: Allocator, arena: Allocator, w: *Writer, target: *const Target, options: paint.Options, part: Part) Allocator.Error!Painter {
        const look: style.Look = if (options.look == .auto) .toon else options.look;
        var self: Painter = .{
            .gpa = gpa,
            .arena = arena,
            .w = w,
            .target = target,
            .whole = target,
            .options = options,
            .part = part,
            .look = look,
            .lighting = paint.lightingOf(options),
            .tinted = options.lighting.colored and paint.takesColor(options),
            .floor = paint.deepest(options),
            .tune = paint.tuning(look),
            .paints = .of(options),
            .ss = @floatFromInt(options.supersample),
            .span = paint.depthSpan(target, options.depth),
        };
        const span = self.span orelse return self;
        if (!part.bodies) return self;
        self.contact = try .of(arena, target, span[0]);
        self.ink = try arena.alloc(f32, target.id.len);
        self.ink_source = try arena.alloc(u32, target.id.len);
        @memset(self.ink, 0);
        @memset(self.ink_source, 0);
        if (plot.strokes(look) or look == .papercut) {
            self.plan = try .of(arena, target, options);
            const width = paint.inkWidth(target, options);
            const parts: ?[]u16 = if (part.apart) try arena.alloc(u16, target.id.len) else null;
            if (parts) |of_ink| {
                self.ink_part = try arena.alloc(u16, target.id.len);
                @memset(of_ink, 0);
                @memset(self.ink_part, 0);
            }
            for ([_]plot.Kind{ .fold, .outline }) |kind| {
                const lines = try plot.cover(arena, self.plan.?.strokes, kind, target.width, target.height, width * plot.Pen.of(look, kind).width, parts);
                for (self.ink, lines, 0..) |*amount, line, i| {
                    if (line <= amount.*) continue;
                    amount.* = line;
                    if (parts) |of_ink| self.ink_part[i] = of_ink[i];
                }
            }
            // The sheets of paper have edges of their own.
            if (look == .papercut) return self;
        } else try paint.layInk(gpa, target, self.tune, options, self.ink, self.ink_source);
        self.bare = for (self.ink) |amount| {
            if (amount > 0.5) break false;
        } else true;
        if (self.bare) {
            const none = try arena.alloc(f32, target.id.len);
            for (none, 0..) |*value, i| value.* = if (self.drawn(i)) 0 else 1;
            self.seen = try self.uncovered(arena, none, @intFromFloat(@ceil(5 * 2 * lap * self.ss)));
        } else self.seen = try self.uncovered(arena, self.ink, std.math.maxInt(u32));
        if (paint.glows(look) and options.glow > 0) try self.shineOf();
        if (look == .comic) self.screen = try .of(arena, target, &self.contact, options);
        return self;
    }

    fn drawn(self: *const Painter, i: usize) bool {
        return self.target.id[i] != raster.background;
    }

    /// Whether the shapes cover sample `i`, which takes after `near`. Those
    /// that are cut to the bodies at last run on past them.
    fn covers(self: *const Painter, i: usize, near: usize) bool {
        const only = self.only orelse return self.drawn(near);
        if (self.bare) return self.drawn(near) and self.target.parts.?.of[near] == only;
        return self.within[i];
    }

    fn spot(self: *const Painter, i: usize) [2]f32 {
        return .{ @floatFromInt(self.from[0] + i % self.target.width), @floatFromInt(self.from[1] + i / self.target.width) };
    }

    /// Where in the picture the corner of a field lies that starts at
    /// (`x`, `y`) of the target.
    fn corner(self: *const Painter, x: f32, y: f32) trace.Point {
        return .{ @as(f32, @floatFromInt(self.from[0])) + x, @as(f32, @floatFromInt(self.from[1])) + y };
    }

    fn begin(self: *Painter, name: []const u8) Writer.Error!void {
        try self.w.print("<g id=\"{s}{s}\">\n", .{ self.part.prefix, name });
    }

    fn end(self: *Painter) Writer.Error!void {
        try self.w.writeAll("</g>\n");
    }

    /// The background and what lies on it behind the bodies.
    fn behind(self: *Painter) Error!void {
        const target = self.target;
        if (self.paints.background) |bg| {
            try writeBackground(self.w, bg);
            if (self.look == .blueprint) try self.draftingPaper();
            if (self.look == .cyber) try self.display();
        }
        if (self.span == null) return;
        const sticker = self.look == .sticker;
        const shadowed = self.options.shadow and self.part.shadow > 0 and !paint.isDark(self.look) and switch (self.look) {
            .hatch, .engraving, .line, .papercut => false,
            else => true,
        };
        if (!shadowed and !sticker) return;
        const field = try self.arena.alloc(f32, target.id.len);
        for (field, 0..) |*value, i| value.* = if (self.drawn(i)) 1 else 0;
        const cover = try paint.blur(self.arena, field, target.width, target.height, paint.Shadow.radius(target.width));
        if (shadowed) {
            const cast: paint.Shadow = .of(cover, target.width, target.height, self.options.lighting);
            for (field, 0..) |*value, i| {
                const over = cast.at(i % target.width, i / target.width);
                // A sticker's shadow is cast by its border.
                if (self.part.ring and self.drawn(i)) {
                    value.* = 0;
                    continue;
                }
                value.* = self.part.shadow * if (sticker) paint.sticker_shadow * paint.smoothstep(0, paint.sticker_border_at, over) else paint.Shadow.strength * over;
            }
            try self.steps("shadow", black, field, if (sticker) 10 else 16, 0);
        }
        if (sticker) {
            const outside = try paint.stickerOutside(self.arena, cover, target.width, target.height);
            for (field, 0..) |*value, i| {
                value.* = if (outside[i]) cover[i] / (2 * paint.sticker_border_at) else 1;
                if (self.part.ring and self.drawn(i)) value.* = 0;
            }
            try self.begin("border");
            try self.region(white, 1, field);
            try self.end();
        }
    }

    /// The drafting grid of `blueprint`: every fifth line is heavier.
    fn draftingPaper(self: *Painter) Writer.Error!void {
        const width, const height = self.size();
        const cell = paint.gridOf(width);
        try self.begin("paper");
        for ([_]bool{ false, true }) |heavy| {
            try self.w.print("<path fill=\"#fff\" fill-opacity=\"{s}\" d=\"", .{if (heavy) ".14" else ".06"});
            for ([2]f32{ width, height }, [2]f32{ height, width }, 0..) |across, along, axis| {
                var k: u32 = 0;
                while (@as(f32, @floatFromInt(k)) * cell < across) : (k += 1) {
                    if ((k % 5 == 0) != heavy) continue;
                    const from = @as(f32, @floatFromInt(k)) * cell;
                    if (axis == 0) try self.w.print("M{d} 0h1v{d}h-1z", .{ from, along }) else try self.w.print("M0 {d}h{d}v1h-{d}z", .{ from, along, along });
                }
            }
            try self.w.writeAll("\"/>\n");
        }
        try self.end();
    }

    /// The display of `cyber`: its scan lines, grid, a small cross in the
    /// middle of each cell, and the marks at the corners.
    fn display(self: *Painter) Writer.Error!void {
        const width, const height = self.size();
        const w = self.w;
        const cell = 2 * paint.gridOf(width);
        const cyan = hex(bytes(paint.cyber_cyan));
        try self.begin("paper");
        try w.print("<path fill=\"#000\" fill-opacity=\"{d}\" d=\"", .{paint.scan_dim});
        const period = paint.scanPeriod(height);
        var y = scan_from * period;
        while (y < height) : (y += period) try w.print("M0 {d:.2}h{d}v{d:.2}h-{d}z", .{ y, width, scan_high * period, width });
        try w.print("\"/>\n<path fill=\"{f}\" fill-opacity=\".07\" d=\"", .{cyan});
        var x: f32 = 0;
        while (x < width) : (x += cell) try w.print("M{d} 0h1v{d}h-1z", .{ x, height });
        y = 0;
        while (y < height) : (y += cell) try w.print("M0 {d}h{d}v1h-{d}z", .{ y, width, width });
        try w.print("\"/>\n<path fill=\"{f}\" fill-opacity=\".18\" d=\"", .{cyan});
        y = 0.5 * cell;
        while (y < height) : (y += cell) {
            x = 0.5 * cell;
            while (x < width) : (x += cell) try w.print("M{d} {d}h2v-2h1v2h2v1h-2v2h-1v-2h-2z", .{ x - 2.5, y - 0.5 });
        }
        const short = @min(width, height);
        const inset = 0.035 * short;
        const arm = 0.07 * short;
        try w.print("\"/>\n<path fill=\"none\" stroke=\"{f}\" stroke-opacity=\".8\" stroke-width=\"1.5\" d=\"", .{cyan});
        const near = inset + 0.75;
        for ([2]f32{ near, width - near }, [2]f32{ 1, -1 }) |cx, sx| for ([2]f32{ near, height - near }, [2]f32{ 1, -1 }) |cy, sy| {
            try w.print("M{d:.2} {d:.2}V{d:.2}H{d:.2}", .{ cx, cy + sy * (arm - 0.75), cy, cx + sx * (arm - 0.75) });
        };
        try w.writeAll("\"/>\n");
        try self.end();
    }

    /// Where in its period a scan line starts and how high it is, as if its
    /// soft edges (`paint.scanLine`) were sharp.
    const scan_from = 0.63;
    const scan_high = 0.33;

    /// The size of the picture in pixels.
    fn size(self: *const Painter) [2]f32 {
        return .{ @as(f32, @floatFromInt(self.whole.width)) / self.ss, @as(f32, @floatFromInt(self.whole.height)) / self.ss };
    }

    /// How bright the three tones of the look leave a colour, or how much of
    /// it they lay on the paper, from the shade to the light.
    fn levels(self: *const Painter, tones: paint.Tones) [3]f32 {
        var out: [3]f32 = .{ tones.base, tones.base + tones.add[0], tones.base + tones.add[0] + tones.add[1] };
        for (&out) |*level| switch (self.look) {
            .chalk => level.* = @min(level.* * self.options.fill, 1),
            .blueprint => {},
            .neon, .cyber => level.* = darkened(@min(level.* * self.options.fill, 1), self.options.contrast),
            else => level.* = darkened(level.*, self.options.contrast),
        };
        return out;
    }

    /// Whether the look lays its colours on the paper.
    fn laid(self: *const Painter) bool {
        return self.look == .chalk or self.look == .blueprint;
    }

    /// A body's colour in the fullest tone.
    fn fillOf(self: *const Painter, albedo: Rgb) [3]f32 {
        var c = self.paints.base(albedo);
        const tones = paint.Tones.of(self.look) orelse {
            for (&c, self.lighting.color) |*k, own| k.* *= own;
            return c;
        };
        const top = self.levels(tones)[2];
        for (&c, self.paints.paper) |*k, p| k.* = if (self.laid()) p + (k.* - p) * top else k.* * top;
        if (self.tinted) for (&c, self.lighting.color) |*k, own| {
            k.* *= own;
        };
        return c;
    }

    fn fogAt(self: *const Painter, i: usize) f32 {
        const span = self.span.?;
        const depth = @max(span[1] - span[0], 1e-3);
        return if (self.drawn(i)) std.math.clamp(self.options.fog * (1 - (self.target.depth[i] - span[0]) / depth), 0, 1) else 0;
    }

    fn occlusionAt(self: *const Painter, i: usize) f32 {
        return @min(self.options.occlusion * self.contact.at(self.tune, i, self.target.depth[i]), 1);
    }

    /// The cosine of the light on a sample: of the first where the second has
    /// a colour of its own.
    fn cosineAt(self: *const Painter, i: usize) f32 {
        const normal = self.target.normal[i];
        return if (self.tinted) self.lighting.first(normal) else self.lighting.both(normal);
    }

    /// What the light alone leaves of a colour that takes that of the light:
    /// one of the tones, or a smooth amount.
    fn toneAt(self: *const Painter, i: usize) f32 {
        const tones = paint.Tones.of(self.look) orelse
            return darkened(if (self.look == .soft) paint.softLit(self.cosineAt(i)) else paint.flatLit(self.target.normal[i][2]), self.options.contrast);
        const level = self.levels(tones);
        const cosine = self.cosineAt(i);
        return if (cosine < mean(tones.at[0])) level[0] else if (cosine < mean(tones.at[1])) level[1] else level[2];
    }

    /// The colour a sample of a body has, without its patterns and the ink.
    fn colorAt(self: *const Painter, i: usize) [3]f32 {
        const target = self.target;
        const lambert = self.cosineAt(i);
        const cosine = self.lighting.gloss(target.normal[i]);
        const contrast = self.options.contrast;
        const base = self.paints.base(target.albedo[i]);
        var c = base;
        var highlight: f32 = 0;
        var toward: [3]f32 = .{ 255, 255, 255 };
        if (paint.Tones.of(self.look)) |tones| {
            const level = self.levels(tones);
            const lit = if (lambert < mean(tones.at[0])) level[0] else if (lambert < mean(tones.at[1])) level[1] else level[2];
            for (&c, self.paints.paper) |*k, p| k.* = if (self.laid()) p + (k.* - p) * lit else k.* * lit;
            highlight = tones.highlight(cosine);
            if (self.look == .cyber) {
                highlight = paint.cyber_rim_light * paint.cyberRim(target.normal[i][2]);
                toward = paint.cyberRimColor(base);
            }
        } else if (self.look == .soft or self.look == .flat) {
            const lit = darkened(if (self.look == .soft) paint.softLit(lambert) else paint.flatLit(target.normal[i][2]), contrast);
            for (&c) |*k| k.* *= lit;
            if (self.look == .soft) highlight = paint.softHighlight(cosine);
        }
        highlight = @min(highlight * self.options.gloss, 1);
        const shaded = 1 - paint.contactShare(self.options) * self.occlusionAt(i);
        if (self.tinted) {
            var second: [2]f32 = .{ 0, 0 };
            if (self.lighting.second) |other| second = paint.secondOn(self.options, other, target.normal[i]);
            const lit = self.toneAt(i);
            c = self.lighting.on(base, lit * shaded, self.floor, second[0] * shaded);
            for (&c, self.lighting.color, 0..) |*k, own, axis| {
                k.* += (255 * own - k.*) * highlight;
                if (second[1] > 0) k.* += (255 * self.lighting.second.?.color[axis] - k.*) * second[1];
                k.* += (self.paints.far[axis] - k.*) * paint.fogShare(self.options) * self.fogAt(i);
            }
            return c;
        }
        const fog = paint.fogShare(self.options) * self.fogAt(i);
        for (&c, toward, self.paints.far) |*k, t, far| {
            k.* *= shaded;
            k.* += (t - k.*) * highlight;
            k.* += (far - k.*) * fog;
        }
        return c;
    }

    /// The colour of the ink at a sample that has any, faded with the depth.
    fn inkAt(self: *const Painter, i: usize) [3]f32 {
        var c = self.inkOf(i);
        const fog = 0.8 * paint.fogShare(self.options) * self.fogAt(i);
        for (&c, self.paints.far) |*k, far| k.* += (far - k.*) * fog;
        return c;
    }

    fn inkOf(self: *const Painter, i: usize) [3]f32 {
        const source = self.ink_source[i];
        if (self.drawn(i) and paint.isGroove(self.target, self.options, i, source)) return self.paints.hatch_paper;
        return self.paints.ink(self.target.albedo[source]);
    }

    /// The bodies: all that is drawn over the background.
    fn bodies(self: *Painter) Error!void {
        if (self.look == .line) return self.strokes();
        if (self.look == .papercut) return self.sheets(&.{}, &.{});
        if (!self.bare) return self.layers();
        const mask = try self.arena.alloc(f32, self.target.id.len);
        for (mask, 0..) |*value, i| value.* = if (if (self.only != null) self.within[i] else self.drawn(i)) 1 else 0;
        const padded = try self.pad(self.arena, mask, 2);
        var path: Writer.Allocating = .init(self.gpa);
        defer path.deinit();
        try self.outline(self.arena, &path.writer, padded.field, padded.width, padded.height, 0.5, self.corner(-ring, -ring), .edge);
        try self.w.print("<clipPath id=\"{s}bodies\"><path d=\"{s}\"/></clipPath>\n<g clip-path=\"url(#{s}bodies)\">\n", .{ self.part.prefix, path.written(), self.part.prefix });
        try self.layers();
        try self.end();
    }

    /// The bodies, a group for each part, from the farthest to the nearest.
    /// Each sample is of one part: ink of that it outlines, and all else of
    /// that seen there. A part's shapes are its own samples, and run on for
    /// `lap` under those of the parts written after it, as the shapes of one
    /// layer do. Light and grain, which lie on all, come after the parts, and
    /// ink that shines after its light.
    fn apart(self: *Painter) Error!void {
        const arena = self.arena;
        const target = self.target;
        const parts = &target.parts.?;
        const cut = self.look == .papercut;
        const owner = try arena.alloc(u16, target.id.len);
        if (cut) {
            // The sheets reach a little past what is drawn.
            const none = try arena.alloc(f32, owner.len);
            for (none, 0..) |*value, i| value.* = if (self.drawn(i)) 0 else 1;
            for (owner, try self.uncovered(arena, none, std.math.maxInt(u32))) |*of_sample, near| of_sample.* = parts.of[near];
        } else for (owner, 0..) |*of_sample, i| of_sample.* = if (self.ink[i] > 0.5) self.inkPart(i) else parts.of[i];

        const found = try self.partsOf(owner);
        if (cut) return self.sheets(found, owner);
        // The place of each part in the order they are written.
        const place = try arena.alloc(u16, parts.list.len + 1);
        @memset(place, 0);
        for (found, 1..) |one, k| place[one.part] = @intCast(k);

        const glowing = paint.glows(self.look);
        for ([2]bool{ false, true }) |lit| {
            if (lit and !glowing) break;
            if (lit) try self.glow(try arena.alloc(f32, owner.len), try arena.alloc(Rgb, owner.len));
            for (found) |one| {
                var scratch: std.heap.ArenaAllocator = .init(self.gpa);
                defer scratch.deinit();
                const inner = scratch.allocator();
                var alone = try self.cutOut(inner, one, owner, place);
                const name = if (one.part > 0) parts.list[one.part - 1] else rest;
                alone.part.prefix = try std.fmt.allocPrint(inner, "{s}{s}-", .{ self.part.prefix, name.id });
                if (lit) {
                    try alone.litInk(try inner.alloc(Rgb, alone.ink.len), try inner.alloc(bool, alone.ink.len));
                    continue;
                }
                try self.w.print("<g id=\"{s}{s}\">\n<title>", .{ self.part.prefix, name.id });
                try overlay.writeEscaped(self.w, name.title);
                try self.w.writeAll("</title>\n");
                try alone.bodies();
                try self.end();
            }
        }
        if (self.look == .chalk) try self.grain(try arena.alloc(f32, owner.len));
    }

    /// Whose the ink of a sample is.
    fn inkPart(self: *const Painter, i: usize) u16 {
        return if (self.ink_part.len > 0) self.ink_part[i] else self.target.parts.?.of[self.ink_source[i]];
    }

    /// A part that is seen, and the box around its samples.
    const Seen = struct {
        part: u16,
        min: [2]usize,
        max: [2]usize,
        depth: f64 = 0,
        count: usize = 0,
    };

    /// The parts that are seen, from the farthest in the mean.
    fn partsOf(self: *Painter, owner: []const u16) Allocator.Error![]Seen {
        const w = self.target.width;
        const all = try self.arena.alloc(Seen, self.target.parts.?.list.len + 1);
        for (all, 0..) |*one, k| one.* = .{ .part = @intCast(k), .min = @splat(std.math.maxInt(usize)), .max = @splat(0) };
        for (owner, 0..) |part, i| {
            const inked = self.ink[i] > 0;
            if (!self.drawn(i) and !inked) continue;
            // Where the ink fades out it is of a part and the sample may be
            // of another.
            for ([2]u16{ part, if (inked) self.inkPart(i) else part }) |k| {
                const one = &all[k];
                for (&one.min, &one.max, [2]usize{ i % w, i / w }) |*lo, *hi, at| {
                    lo.* = @min(lo.*, at);
                    hi.* = @max(hi.*, at);
                }
            }
            if (!self.drawn(i)) continue;
            all[part].depth += self.target.depth[i];
            all[part].count += 1;
        }
        var found: std.ArrayList(Seen) = .empty;
        for (all) |*one| {
            if (one.count == 0) continue;
            one.depth /= @floatFromInt(one.count);
            try found.append(self.arena, one.*);
        }
        std.mem.sort(Seen, found.items, {}, struct {
            fn farther(_: void, a: Seen, b: Seen) bool {
                return if (a.depth != b.depth) a.depth < b.depth else a.part < b.part;
            }
        }.farther);
        return found.items;
    }

    /// This painter for one part alone, on the piece of the picture around
    /// it.
    fn cutOut(self: *const Painter, arena: Allocator, one: Seen, owner: []const u16, place: []const u16) Allocator.Error!Painter {
        const target = self.target;
        const under: usize = @intFromFloat(@ceil(lap * self.ss));
        // Room for what runs on past the part, in whole pixels.
        const margin = 6 * under + ring;
        const box: Box = .around(target, one, margin, self.options.supersample);

        const piece = try arena.create(Target);
        piece.* = target.*;
        piece.width = box.size[0];
        piece.height = box.size[1];
        piece.depth = try box.cut(f32, arena, target.depth);
        piece.normal = try box.cut(@TypeOf(target.normal[0]), arena, target.normal);
        piece.albedo = try box.cut(Rgb, arena, target.albedo);
        piece.id = try box.cut(u32, arena, target.id);
        if (target.tags.len > 0) piece.tags = try box.cut(u8, arena, target.tags);
        const parted = try box.cut(u16, arena, target.parts.?.of);
        piece.parts.?.of = parted;

        var out = self.*;
        out.arena = arena;
        out.target = piece;
        out.from = box.from;
        out.only = one.part;
        out.contact.small = try box.cut(f32, arena, self.contact.small);
        out.contact.large = try box.cut(f32, arena, self.contact.large);
        if (self.shine[0].len > 0) for (&out.shine, self.shine) |*channel, given| {
            channel.* = try box.cut(f32, arena, given);
        };
        if (self.screen) |*screen| {
            out.screen.?.target = piece;
            out.screen.?.tones = try box.cut(f32, arena, screen.tones);
            out.screen.?.from = box.from;
        }
        if (self.plan) |*plan| if (plan.panes) |*panes| {
            out.plan.?.panes.?.labels = try box.cut(u32, arena, panes.labels);
        };

        // Its samples, those painted by others later, and among them its own
        // colour, the nearest to every sample.
        const n = parted.len;
        const mine = try box.cut(u16, arena, owner);
        const seen = try box.cut(u32, arena, self.seen);
        out.ink = try box.cut(f32, arena, self.ink);
        out.ink_source = try box.cut(u32, arena, self.ink_source);
        const later = try arena.alloc(bool, n);
        const ink_later = try arena.alloc(bool, n);
        const within = try arena.alloc(bool, n);
        const inked = try arena.alloc(bool, n);
        const away = try arena.alloc(f32, n);
        const own = place[one.part];
        var plain: usize = 0;
        for (0..n) |i| {
            const at = box.back(i);
            const near = seen[i];
            // The shapes of what lies under ink meet in its middle.
            within[i] = mine[i] == one.part and self.drawn(near) and target.parts.?.of[near] == one.part;
            later[i] = place[mine[i]] > own and (piece.id[i] != raster.background or out.ink[i] > 0.5);
            const by = if (out.ink[i] > 0) self.inkPart(at) else 0;
            inked[i] = out.ink[i] > 0 and by == one.part;
            ink_later[i] = out.ink[i] > 0 and place[by] > own;
            away[i] = if (piece.id[i] != raster.background and parted[i] == one.part and out.ink[i] <= 0.5) 0 else 1;
            if (away[i] == 0) plain += 1;
        }
        // A part that is all under ink shows only there.
        if (plain == 0) for (away, piece.id, parted) |*value, id, part| {
            value.* = if (id != raster.background and part == one.part) 0 else 1;
        };
        try growInto(arena, within, later, null, piece.width, piece.height, under);
        try growInto(arena, inked, ink_later, out.ink_source, piece.width, piece.height, under);
        for (out.ink, out.ink_source, inked) |*amount, *source, is| {
            if (!is) amount.* = 0;
            source.* = if (is) box.into(source.*) else 0;
        }
        out.within = within;
        out.seen = try out.uncovered(arena, away, if (self.bare) @intFromFloat(@ceil(5 * 2 * lap * self.ss)) else std.math.maxInt(u32));
        return out;
    }

    fn layers(self: *Painter) Error!void {
        const target = self.target;
        const options = self.options;
        const n = target.id.len;
        const field = try self.arena.alloc(f32, n);
        const colors = try self.arena.alloc(Rgb, n);
        const present = try self.arena.alloc(bool, n);

        if (self.plan) |*plan| {
            for (colors, present, self.seen, 0..) |*rgb, *is, i, k| {
                is.* = self.covers(k, i);
                rgb.* = if (is.*) bytes(plan.color(target, i).?) else black;
            }
            try self.begin(switch (self.look) {
                .stained => "panes",
                .origami => "faces",
                else => "fill",
            });
            try self.colored(colors, present, null, if (self.look == .contour) most_fills else most_panes, if (self.look == .origami) 1 else 2);
            try self.end();
            return self.strokes();
        }
        for (colors, present, self.seen, 0..) |*rgb, *is, i, k| {
            is.* = self.covers(k, i);
            // Neighbours mostly have one colour.
            rgb.* = if (!is.*) black else if (k > 0 and present[k - 1] and std.mem.eql(u8, &target.albedo[i], &target.albedo[self.seen[k - 1]])) colors[k - 1] else bytes(self.fillOf(target.albedo[i]));
        }
        try self.begin("fill");
        try self.colored(colors, present, null, most_fills, 2);
        try self.end();

        if (self.look == .wagara) try self.printed(field, colors, present);
        const lined = self.look == .hatch or self.look == .engraving;
        if (!lined) try self.shade(field, colors);
        if (self.look == .cyber) try self.scan();
        try self.gloss(field, colors);
        if (self.look == .hatch) try self.hatching(field, colors, present);
        if (self.look == .engraving) try self.burined(field, colors, present);
        const glowing = paint.glows(self.look);
        if (!glowing) try self.inkLayer(colors, present);
        const fog = paint.fogShare(options);
        if (fog > 0) {
            for (field, self.seen, 0..) |*value, near, i| {
                const under = if (self.bare) near else i;
                value.* = if (self.only == null or self.covers(i, near) or self.ink[i] > 0) fog * self.fogAt(under) else 0;
            }
            try self.steps("fog", bytes(self.paints.far), field, 6, 1);
        }
        // Light falls on all parts, and so does the grain (`apart`).
        if (self.only != null) return;
        if (glowing) {
            try self.glow(field, colors);
            try self.litInk(colors, present);
        }
        if (self.look == .chalk) try self.grain(field);
    }

    /// The tones of the light, the dots of `comic` and the contact shadows.
    fn shade(self: *Painter, field: []f32, colors: []Rgb) Error!void {
        if (self.tinted) return self.tintedShade(field, colors);
        const target = self.target;
        const options = self.options;
        const pure = self.look == .comic and options.dots_pure;
        const tones = if (pure) null else paint.Tones.of(self.look);
        if (tones != null) {
            const level = self.levels(tones.?);
            try self.begin("shade");
            const under = if (self.laid()) bytes(self.paints.paper) else black;
            for ([2]usize{ 1, 0 }) |step| {
                const opacity = if (level[step + 1] > 0) 1 - level[step] / level[step + 1] else 0;
                if (opacity <= 0.002) continue;
                const edge = tones.?.at[step];
                for (field, self.seen, 0..) |*value, i, k| {
                    value.* = if (self.covers(k, i)) 1 - paint.smoothstep(edge[0], edge[1], self.cosineAt(i)) else 0;
                }
                try self.region(under, opacity, field);
            }
            if (self.look == .comic) {
                try self.end();
                try self.dots();
                try self.begin("contact");
            }
        } else if (pure) return self.dots() else try self.begin("shade");
        const share = paint.contactShare(options);
        for (field, self.seen, 0..) |*value, i, k| {
            if (!self.covers(k, i)) {
                value.* = 0;
                continue;
            }
            // Smooth light goes with the contact shadows.
            const lit = switch (self.look) {
                .flat => darkened(paint.flatLit(target.normal[i][2]), options.contrast),
                .soft => darkened(paint.softLit(self.cosineAt(i)), options.contrast),
                else => 1,
            };
            value.* = 1 - lit * (1 - share * self.occlusionAt(i));
        }
        try self.steps(null, black, field, if (self.look == .soft) 20 else 7, 2);
        try self.end();
    }

    fn gloss(self: *Painter, field: []f32, colors: []Rgb) Error!void {
        const target = self.target;
        const strength = self.options.gloss;
        if (strength <= 0) return;
        switch (self.look) {
            .soft => {
                for (field, self.seen, 0..) |*value, i, k| {
                    value.* = if (self.covers(k, i)) @min(strength * paint.softHighlight(self.lighting.gloss(target.normal[i])), 1) else 0;
                }
                try self.steps("gloss", bytes(self.sparkle()), field, 8, 1);
            },
            // The rim of a hologram, in a light shade of each colour.
            .cyber => {
                for (field, colors, self.seen, 0..) |*value, *rgb, i, k| {
                    value.* = 0;
                    rgb.* = black;
                    if (!self.covers(k, i)) continue;
                    value.* = @min(strength * paint.cyber_rim_light * paint.cyberRim(target.normal[i][2]), 1);
                    rgb.* = bytes(paint.cyberRimColor(self.paints.base(target.albedo[i])));
                }
                try self.coloredSteps("gloss", colors, field, 7, most_shines);
            },
            else => {
                const tones = paint.Tones.of(self.look) orelse return;
                const opacity = @min(tones.gloss * strength, 1);
                if (opacity <= 0 or (self.look == .comic and self.options.dots_pure)) return;
                for (field, self.seen, 0..) |*value, i, k| {
                    value.* = if (self.covers(k, i)) paint.smoothstep(tones.gloss_at[0], tones.gloss_at[1], self.lighting.gloss(target.normal[i])) else 0;
                }
                try self.begin("gloss");
                try self.region(bytes(self.sparkle()), opacity, field);
                try self.end();
            },
        }
        if (self.tinted) if (self.lighting.second) |second| {
            for (field, self.seen, 0..) |*value, i, k| {
                value.* = if (self.covers(k, i)) paint.secondOn(self.options, second, target.normal[i])[1] else 0;
            }
            const color: [3]f32 = .{ 255 * second.color[0], 255 * second.color[1], 255 * second.color[2] };
            try self.steps("gloss-2", bytes(color), field, if (self.look == .soft) 8 else 2, 1);
        };
    }

    /// The colour of the first light, as its highlight has it.
    fn sparkle(self: *const Painter) [3]f32 {
        const color = self.lighting.color;
        return .{ 255 * color[0], 255 * color[1], 255 * color[2] };
    }

    /// The shade where the light or the shade has a colour, or there is a
    /// second light. Every colour is painted over toward what it is in the
    /// deepest tone, so far that it is as bright there as in a PNG; and what
    /// the second light adds is painted over that.
    fn tintedShade(self: *Painter, field: []f32, colors: []Rgb) Error!void {
        const target = self.target;
        const share = paint.contactShare(self.options);
        const lighting = &self.lighting;
        const cloth: ?motif.Cloth = if (self.look == .wagara) cloth: {
            var one: motif.Cloth = .of(self.whole, self.options);
            one.target = target;
            break :cloth one;
        } else null;
        const bases = try self.arena.alloc([3]f32, field.len);
        for (bases, colors, self.seen, 0..) |*base, *rgb, i, k| {
            rgb.* = black;
            if (!self.covers(k, i)) continue;
            const x, const y = self.spot(i);
            base.* = if (cloth != null and cloth.?.inside(i, x, y) > 0) self.paints.figure(target.albedo[i]) else self.paints.base(target.albedo[i]);
            rgb.* = bytes(lighting.on(base.*, lighting_mod.floor_share * self.floor, self.floor, 0));
        }
        try self.begin("shade");
        // The tones one by one, then the smooth light and the contact shadows
        // over whatever of them there is already.
        if (paint.Tones.of(self.look)) |tones| {
            const level = self.levels(tones);
            for ([2]usize{ 1, 0 }) |step| {
                const opacity = 1 - (1 - self.shadeOf(level[step])) / @max(1 - self.shadeOf(level[step + 1]), 1e-3);
                if (opacity <= 0.002) continue;
                const edge = tones.at[step];
                for (field, self.seen, 0..) |*value, i, k| {
                    value.* = if (self.covers(k, i)) opacity * (1 - paint.smoothstep(edge[0], edge[1], self.cosineAt(i))) else 0;
                }
                try self.coloredSteps(null, colors, field, 1, most_fills);
            }
        }
        const smooth = self.look == .soft;
        for (field, self.seen, 0..) |*value, i, k| {
            value.* = 0;
            if (!self.covers(k, i)) continue;
            const tone = self.toneAt(i);
            const already = if (paint.Tones.of(self.look) != null) self.shadeOf(tone) else 0;
            value.* = std.math.clamp(1 - (1 - self.shadeOf(tone * (1 - share * self.occlusionAt(i)))) / @max(1 - already, 1e-3), 0, 1);
        }
        try self.coloredSteps(null, colors, field, if (smooth) 16 else 7, most_fills);
        // Without a colour of its own the shade darkens on to black.
        if (lighting.shade == null and self.floor > 0) {
            for (field, self.seen, 0..) |*value, i, k| {
                const lit = if (self.covers(k, i)) self.toneAt(i) * (1 - share * self.occlusionAt(i)) else 1;
                value.* = @max(1 - lit / (lighting_mod.floor_share * self.floor), 0);
            }
            try self.steps(null, black, field, 7, 2);
        }
        try self.end();
        const second = lighting.second orelse return;
        for (field, colors, self.seen, 0..) |*value, *rgb, i, k| {
            value.* = 0;
            if (!self.covers(k, i)) continue;
            const shaded = 1 - share * self.occlusionAt(i);
            const in_shade = 1 - lighting_mod.Lighting.within(self.toneAt(i) * shaded, self.floor);
            value.* = std.math.clamp(paint.secondOn(self.options, second, target.normal[i])[0] * shaded * in_shade, 0, 1);
            var c = bases[k];
            for (&c, second.color) |*one, own| one.* *= own;
            rgb.* = bytes(c);
        }
        try self.coloredSteps("light-2", colors, field, if (smooth) 12 else 6, most_fills);
    }

    /// How far toward its colour in the deepest tone one left `lit` is.
    fn shadeOf(self: *const Painter, lit: f32) f32 {
        const white_: [3]f32 = .{ 1, 1, 1 };
        const least = lighting_mod.floor_share * self.floor;
        const at = brightness(self.lighting.on(white_, @max(lit, least), self.floor, 0));
        const full = brightness(self.lighting.on(white_, 1, self.floor, 0));
        const low = brightness(self.lighting.on(white_, least, self.floor, 0));
        // Two colours as bright as each other: by the light alone.
        if (@abs(full - low) < 0.05) return 1 - lighting_mod.Lighting.within(lit, self.floor);
        return std.math.clamp((full - at) / (full - low), 0, 1);
    }

    /// The screen of `comic`. A dot that lies whole on what is drawn is a
    /// circle; one that is cut off is traced. Without a colour of their own
    /// dots darken what they lie on, as far in the shade as in the light.
    fn dots(self: *Painter) Error!void {
        const target = self.target;
        const options = self.options;
        const screen = self.screen.?;
        const level = self.levels(paint.Tones.of(.comic).?);
        const dot_level = darkened(paint.comic_dot_lit, options.contrast);
        const own: ?[3]f32 = if (options.dot_color) |given| floats(given) else if (options.dots_pure) self.paints.plain_ink else null;
        // Of the dots in the light, and of those in the shade.
        var paths: [2]Writer.Allocating = .{ .init(self.gpa), .init(self.gpa) };
        defer for (&paths) |*path| path.deinit();
        var scratch: std.heap.ArenaAllocator = .init(self.gpa);
        defer scratch.deinit();

        const left, const top = self.corner(0, 0);
        const right, const bottom = self.corner(@floatFromInt(target.width), @floatFromInt(target.height));
        var low: [2]f32 = .{ std.math.inf(f32), std.math.inf(f32) };
        var high: [2]f32 = .{ -std.math.inf(f32), -std.math.inf(f32) };
        for ([4][2]f32{ .{ left, top }, .{ right, top }, .{ left, bottom }, .{ right, bottom } }) |at| {
            for (screen.onto(at[0], at[1]), &low, &high) |k, *lo, *hi| {
                lo.* = @min(lo.*, k);
                hi.* = @max(hi.*, k);
            }
        }
        const cell = screen.cell;
        var row = @floor(low[1] / cell) - 1;
        while (row * cell < high[1] + cell) : (row += 1) {
            var column = @floor(low[0] / cell) - 1;
            while (column * cell < high[0] + cell) : (column += 1) {
                const u = (column + 0.5) * cell;
                const v = (row + 0.5) * cell;
                const x = u * screen.cos + v * screen.sin;
                const y = u * screen.sin - v * screen.cos;
                if (x < left - cell or y < top - cell or x > right + cell or y > bottom + cell) continue;
                const middle = screen.under(u, v);
                if (middle) |here| {
                    const r = screen.radius(u, v, here);
                    if (r <= 0) continue;
                    if (self.clear(x, y, r + 1)) {
                        const shaded = self.cosineAt(here) < mean(paint.Tones.of(.comic).?.at[0]);
                        const k = 1 / self.ss;
                        // From the middles of samples to their corners.
                        try trace.writeCircle(&paths[@intFromBool(shaded)].writer, .{ (x + 0.5) * k, (y + 0.5) * k }, r * k);
                        continue;
                    }
                }
                _ = scratch.reset(.retain_capacity);
                try self.cutDot(scratch.allocator(), &screen, &paths, .{ u, v }, .{ x, y });
            }
        }
        try self.begin("dots");
        for (&paths, [2]f32{ level[2], level[0] }) |*path, under| {
            if (path.written().len == 0) continue;
            if (own) |given| {
                try self.w.print("<path fill=\"{f}\" d=\"{s}\"/>\n", .{ hex(bytes(given)), path.written() });
            } else {
                const opacity = if (under > 0) 1 - dot_level / under else 0;
                if (opacity <= 0.002) continue;
                try self.w.print("<path fill=\"#000\" fill-opacity=\"{d:.3}\" d=\"{s}\"/>\n", .{ opacity, path.written() });
            }
        }
        try self.end();
    }

    /// Whether a circle of `r` samples about a point is all on what is drawn
    /// or past the picture's edge.
    fn clear(self: *const Painter, x: f32, y: f32, r: f32) bool {
        const around = 16;
        const left, const top = self.corner(0, 0);
        for (0..around) |k| {
            const angle = std.math.tau * @as(f32, @floatFromInt(k)) / around;
            const px = @round(x + r * @cos(angle)) - left;
            const py = @round(y + r * @sin(angle)) - top;
            if (px < 0 or py < 0 or px >= @as(f32, @floatFromInt(self.target.width)) or py >= @as(f32, @floatFromInt(self.target.height))) continue;
            const i = @as(usize, @intFromFloat(py)) * self.target.width + @as(usize, @intFromFloat(px));
            if (!self.covers(i, i)) return false;
        }
        return true;
    }

    /// Traces the part on what is drawn of the dot about `centre` (`on` the
    /// screen).
    fn cutDot(self: *Painter, arena: Allocator, screen: *const paint.Screen, paths: *[2]Writer.Allocating, on: [2]f32, centre: [2]f32) Error!void {
        const target = self.target;
        const reach: i64 = @intFromFloat(@ceil(0.75 * screen.cell) + 3);
        const side: usize = @intCast(2 * reach + 1);
        const field = try arena.alloc(f32, side * side);
        const from = [2]i64{ @as(i64, @intFromFloat(@round(centre[0]))) - reach, @as(i64, @intFromFloat(@round(centre[1]))) - reach };
        var shaded: usize = 0;
        var covered: usize = 0;
        for (field, 0..) |*value, k| {
            value.* = 0;
            const x = from[0] + @as(i64, @intCast(k % side));
            const y = from[1] + @as(i64, @intCast(k / side));
            const across = x - @as(i64, @intCast(self.from[0]));
            const down = y - @as(i64, @intCast(self.from[1]));
            if (across < 0 or down < 0 or across >= target.width or down >= target.height) continue;
            const i = @as(usize, @intCast(down)) * target.width + @as(usize, @intCast(across));
            if (!self.covers(i, i)) continue;
            const r = screen.radius(on[0], on[1], i);
            const away = std.math.hypot(@as(f32, @floatFromInt(x)) - centre[0], @as(f32, @floatFromInt(y)) - centre[1]);
            if (r <= 0 or away > r + 0.5) continue;
            value.* = std.math.clamp(r - away + 0.5, 0, 1);
            covered += 1;
            if (self.cosineAt(i) < mean(paint.Tones.of(.comic).?.at[0])) shaded += 1;
        }
        if (covered == 0) return;
        try self.outline(arena, &paths[@intFromBool(2 * shaded > covered)].writer, field, side, side, 0.5, .{ @floatFromInt(from[0]), @floatFromInt(from[1]) }, .line);
    }

    /// The lines of a look made of them: a group for each kind, which has
    /// their colour and width, and in it a stroke for each line.
    fn strokes(self: *Painter) Error!void {
        const width = paint.inkWidth(self.whole, self.options) / self.ss;
        for (plot.Kind.drawn) |kind| {
            const pen: plot.Pen = .of(self.look, kind);
            var any = false;
            for (self.plan.?.strokes) |stroke| {
                if (stroke.kind != kind or (self.only != null and stroke.part != self.only.?)) continue;
                if (!any) {
                    any = true;
                    const name = if (self.look != .stained) @tagName(kind) else if (kind == .outline) "lead" else "crease";
                    try self.w.print("<g id=\"{s}{s}\" fill=\"none\" stroke=\"{f}\" stroke-width=\"{d:.2}\" stroke-linecap=\"round\" stroke-linejoin=\"round\"", .{ self.part.prefix, name, hex(bytes(pen.color orelse self.paints.plain_ink)), width * pen.width });
                    if (pen.strength < 1) try self.w.print(" stroke-opacity=\"{d}\"", .{pen.strength});
                    try self.w.writeAll(">\n");
                }
                try self.w.writeAll("<path d=\"");
                if (stroke.closed) try trace.writeCurves(self.w, stroke.curves, 1 / self.ss, 1) else try trace.writeOpenCurves(self.w, stroke.curves, 1 / self.ss, 1);
                try self.w.writeAll("\"/>\n");
            }
            if (any) try self.end();
        }
    }

    /// The sheets of `papercut`, from the farthest: a group for each, with
    /// its shadow and then its paper, whole under the sheets over it; the
    /// paper in a group for each of `found`, the parts, where these are given
    /// and the `owner` of each sample.
    fn sheets(self: *Painter, found: []const Seen, owner: []const u16) Error!void {
        const target = self.target;
        const plan = &self.plan.?;
        const stack = &plan.sheets.?;
        const n = target.id.len;
        const field = try self.arena.alloc(f32, n);
        const colors = try self.arena.alloc(Rgb, n);
        const present = try self.arena.alloc(bool, n);
        for (stack.masks, 0..) |mask, k| {
            for (present, mask) |*is, there| is.* = there >= 0.5;
            if (std.mem.indexOfScalar(bool, present, true) == null) continue;
            try self.w.print("<g id=\"{s}sheet-{d}\">\n", .{ self.part.prefix, k + 1 });
            if (self.options.shadow and self.part.shadow > 0) {
                // On the sheet before, and under this one.
                for (field, stack.top, 0..) |*value, top, i| value.* = if (top >= k) stack.shadow(k, i % target.width, i / target.width) else 0;
                try self.w.writeAll("<g>\n");
                try self.steps(null, black, field, 9, 0);
                try self.end();
            }
            for (colors, present, target.albedo) |*rgb, is, albedo| rgb.* = if (is) bytes(plan.levelColor(albedo, @intCast(k))) else black;
            if (found.len == 0) try self.colored(colors, present, mask, most_fills, 1);
            for (found, 0..) |one, nth| try self.sheetOf(one, found[nth + 1 ..], owner, colors, mask, k);
            try self.end();
        }
    }

    /// What sheet `k` has of one part, where `mask` is over a half; it runs
    /// on under the parts of `after`.
    fn sheetOf(self: *Painter, one: Seen, after: []const Seen, owner: []const u16, colors: []const Rgb, mask: []const f32, k: usize) Error!void {
        var scratch: std.heap.ArenaAllocator = .init(self.gpa);
        defer scratch.deinit();
        const arena = scratch.allocator();
        const target = self.target;
        const under: usize = @intFromFloat(@ceil(lap * self.ss));
        // The sheets reach a little past the samples of a part.
        const margin = 8 * under + ring;
        const box: Box = .around(target, one, margin, 1);
        const mine = try box.cut(u16, arena, owner);
        const field = try box.cut(f32, arena, mask);
        const present = try arena.alloc(bool, mine.len);
        const later = try arena.alloc(bool, mine.len);
        var any = false;
        for (present, later, mine, field) |*is, *covered, part, there| {
            is.* = there >= 0.5 and part == one.part;
            any = any or is.*;
            covered.* = there >= 0.5 and for (after) |other| {
                if (other.part == part) break true;
            } else false;
        }
        if (!any) return;
        try growInto(arena, present, later, null, box.size[0], box.size[1], under);
        for (field, present) |*value, is| {
            // Past its edge the sheet itself says where it ends.
            if (!is and value.* >= 0.5) value.* = 0;
        }
        var piece = target.*;
        piece.width = box.size[0];
        piece.height = box.size[1];
        var alone = self.*;
        alone.target = &piece;
        alone.from = box.from;
        const name = if (one.part > 0) target.parts.?.list[one.part - 1] else rest;
        try self.w.print("<g id=\"{s}sheet-{d}-{s}\">\n", .{ self.part.prefix, k + 1, name.id });
        try alone.colored(try box.cut(Rgb, arena, colors), present, field, most_fills, 1);
        try self.end();
    }

    /// The lines of `hatch`, in the colour each has on the body it is on.
    fn hatching(self: *Painter, field: []f32, colors: []Rgb, present: []bool) Error!void {
        const target = self.target;
        var engraving: paint.Engraving = try .of(self.gpa, self.whole, self.options);
        defer engraving.deinit(self.gpa);
        engraving.target = target;
        for (field, colors, present, self.seen, 0..) |*value, *rgb, *is, i, own| {
            value.* = 0;
            rgb.* = black;
            is.* = false;
            if (!self.covers(own, i)) continue;
            const lambert = self.cosineAt(i);
            const occlusion = self.options.occlusion * self.contact.at(self.tune, i, target.depth[i]);
            const dark = engraving.shade(lambert, occlusion, self.fogAt(i));
            const x, const y = self.spot(own);
            value.* = std.math.clamp(engraving.inside(i, x, y, dark) + 0.5, 0, 1);
            if (value.* == 0) continue;
            is.* = true;
            // The ink is a little thin but in the deepest shade; in steps, for
            // few colours.
            const strength = 0.85 + 0.075 * @round((paint.hatchInk(dark) - 0.85) / 0.075);
            var c = self.paints.base(target.albedo[i]);
            for (&c, self.paints.line(target.albedo[i])) |*k, line| k.* += (line - k.*) * strength;
            rgb.* = bytes(c);
        }
        try self.begin("lines");
        try self.colored(colors, present, field, most_lit_inks, 0);
        try self.end();
    }

    /// The figures of `wagara` on the cloth, under the shade.
    fn printed(self: *Painter, field: []f32, colors: []Rgb, present: []bool) Error!void {
        const target = self.target;
        var cloth: motif.Cloth = .of(self.whole, self.options);
        cloth.target = target;
        for (field, colors, present, self.seen, 0..) |*value, *rgb, *is, i, own| {
            value.* = 0;
            rgb.* = black;
            is.* = false;
            if (!self.covers(own, i)) continue;
            const x, const y = self.spot(i);
            value.* = std.math.clamp(cloth.inside(i, x, y) + 0.5, 0, 1);
            is.* = value.* > 0;
            if (is.*) rgb.* = bytes(self.paints.figure(target.albedo[i]));
        }
        try self.begin("figures");
        try self.colored(colors, present, field, most_fills, 0);
        try self.end();
    }

    /// The lines of the engraving look, which are the shapes themselves: the
    /// shade and the slope they follow are evened out, for edges that stay
    /// smooth enlarged, and scraps too small for a line are left out.
    fn burined(self: *Painter, field: []f32, colors: []Rgb, present: []bool) Error!void {
        const target = self.target;
        var burin: plot.Burin = .of(self.whole, self.options);
        burin.target = target;
        burin.least = 0.3 * self.ss;
        var scratch: std.heap.ArenaAllocator = .init(self.gpa);
        defer scratch.deinit();
        const arena = scratch.allocator();
        const raw = try arena.alloc(f32, field.len);
        for (raw, 0..) |*value, i| {
            value.* = 0;
            if (!self.drawn(i)) continue;
            const occlusion = self.options.occlusion * self.contact.at(self.tune, i, target.depth[i]);
            value.* = burin.shade(self.cosineAt(i), occlusion, self.fogAt(i));
        }
        const reach: usize = @intFromFloat(@ceil(1.2 * self.ss));
        const dark = try plot.evened(f32, arena, target, raw, reach);
        const normal = try plot.evened([3]f32, arena, target, target.normal, reach);
        const labels = try arena.alloc(u16, field.len);
        for (field, colors, present, labels, 0..) |*value, *rgb, *is, *label, i| {
            const x, const y = self.spot(i);
            value.* = if (self.drawn(i) and self.covers(i, i)) std.math.clamp(burin.inside(i, x, y, normal[i], dark[i]) + 0.5, 0, 1) else 0;
            is.* = value.* > 0;
            rgb.* = if (is.*) bytes(self.paints.line(target.albedo[i])) else black;
            label.* = @intFromBool(is.*);
        }
        const patch = try arena.alloc(u32, field.len);
        @memset(patch, 0);
        const least: usize = @intFromFloat(@ceil(scrap * self.ss * self.ss));
        var stack: std.ArrayList(u32) = .empty;
        var number: u32 = 0;
        for (0..field.len) |start| {
            if (labels[start] == 0 or patch[start] != 0) continue;
            number += 1;
            const one = try flood(arena, &stack, labels, patch, target.width, target.height, start, number);
            if (one.count >= least) continue;
            for (one.min[1]..one.max[1] + 1) |y| for (one.min[0]..one.max[0] + 1) |x| {
                const i = y * target.width + x;
                if (patch[i] != number) continue;
                field[i] = 0;
                present[i] = false;
            };
        }
        try self.begin("lines");
        try self.colored(colors, present, field, most_lit_inks, 1);
        try self.end();
    }

    fn inkLayer(self: *Painter, colors: []Rgb, present: []bool) Error!void {
        if (self.bare) return;
        for (colors, present, self.ink, 0..) |*rgb, *is, amount, i| {
            is.* = amount > 0;
            rgb.* = if (is.*) bytes(self.inkOf(i)) else black;
        }
        try self.begin("ink");
        try self.colored(colors, present, self.ink, most_inks, 1);
        try self.end();
    }

    /// Works out the light of the ink: its own colour, blurred.
    fn shineOf(self: *Painter) Allocator.Error!void {
        const target = self.target;
        const raw = try self.arena.alloc(f32, target.id.len);
        const radius = paint.glowRadius(@floatFromInt(target.width), self.options.glow);
        const gain = paint.glowGain(self.options.glow);
        for (0..3) |k| {
            for (raw, self.ink, self.ink_source) |*value, amount, source| {
                value.* = if (amount > 0) gain * amount * self.paints.inkBefore(target.albedo[source])[k] else 0;
            }
            self.shine[k] = try paint.blur(self.arena, raw, target.width, target.height, radius);
        }
        // The light is taken to be as strong everywhere on the ink as it is
        // in the mean, so that a line has one colour.
        var sum: [2]f64 = .{ 0, 0 };
        for (self.ink, self.shine[1], self.ink_source) |full, there, source| {
            if (full <= 0.5) continue;
            sum[0] += there;
            sum[1] += self.paints.inkBefore(target.albedo[source])[1];
        }
        if (sum[1] > 0) self.own_light = @floatCast(sum[0] / sum[1]);
    }

    /// The light of the ink over what is around it, which adds to a colour:
    /// the light in its own hue, as opaque as it is bright.
    fn glow(self: *Painter, field: []f32, colors: []Rgb) Error!void {
        if (self.shine[0].len == 0) return;
        for (field, colors, 0..) |*value, *rgb, i| {
            const light: [3]f32 = .{ self.shine[0][i], self.shine[1][i], self.shine[2][i] };
            value.* = std.math.clamp(@max(light[0], light[1], light[2]) / 255, 0, 1);
            rgb.* = if (value.* > 0.004) bytes(.{ light[0] / value.*, light[1] / value.*, light[2] / value.* }) else black;
        }
        try self.coloredSteps("glow", colors, field, 12, most_shines);
    }

    /// The ink of `neon` and `cyber`: its colour with its own light added.
    /// `cyber` pulls red and blue apart: there the blue of a line shows on
    /// its left and the red on its right, under the line itself.
    fn litInk(self: *Painter, colors: []Rgb, present: []bool) Error!void {
        if (self.bare) return;
        const light = self.own_light;
        for (colors, present, self.ink, 0..) |*rgb, *is, full, i| {
            is.* = full > 0;
            rgb.* = black;
            if (!is.*) continue;
            // The fading in few steps.
            const fog = 0.1 * @round(8 * paint.fogShare(self.options) * self.fogAt(i));
            var c = self.inkOf(i);
            for (&c, self.paints.far, self.paints.inkBefore(self.target.albedo[self.ink_source[i]])) |*k, far, own| k.* += (far - k.*) * fog + light * own;
            rgb.* = bytes(c);
        }
        try self.begin("ink");
        if (self.look == .cyber) try self.pulled(colors, present, light) else try self.colored(colors, present, self.ink, most_lit_inks, 1);
        try self.end();
    }

    /// The ink of `cyber`: each line, the blue and the red it leaves beside
    /// itself, and what they leave of it: no red along its left edge, and no
    /// blue along its right.
    fn pulled(self: *Painter, colors: []const Rgb, present: []const bool, light: f32) Error!void {
        const w = self.target.width;
        const palette, const labels = try ranked(self.arena, colors, present, most_inks);
        try self.settle(self.arena, labels, w, self.target.height, palette.len, true);
        const pixels = paint.fringeShift(self.whole.width / self.options.supersample);
        const shift = pixels * self.options.supersample;
        // What is beside a line has some of its light.
        const beside = try self.arena.alloc(Rgb, palette.len);
        for (beside, palette) |*rgb, own| {
            var c = floats(own);
            for (&c, self.paints.paper) |*k, paper| k.* = paper + 0.4 * light * k.*;
            rgb.* = bytes(c);
        }
        const part = try self.arena.alloc(Rgb, palette.len);
        for ([2]i64{ @intCast(pixels), -@as(i64, @intCast(pixels)) }, [2]usize{ 0, 2 }) |to, channel| {
            for (part, palette, beside) |*rgb, own, ground| {
                rgb.* = ground;
                rgb[channel] = own[channel];
            }
            try self.w.print("<g transform=\"translate({d} 0)\">\n", .{to});
            try self.patches(self.arena, part, labels, self.ink, 1, .line);
            try self.end();
        }
        try self.patches(self.arena, palette, labels, self.ink, 1, .line);
        const edge = try self.arena.alloc(f32, labels.len);
        for ([2]usize{ 0, 2 }) |channel| {
            for (part, palette, beside) |*rgb, own, ground| {
                rgb.* = own;
                rgb[channel] = ground[channel];
            }
            for (edge, self.ink, 0..) |*value, full, i| {
                const x = i % w;
                const from = if (channel == 0) i - @min(x, shift) else i + @min(w - 1 - x, shift);
                value.* = @min(full, 1 - self.ink[from]);
            }
            try self.patches(self.arena, part, labels, edge, 1, .line);
        }
    }

    /// The scan lines of `cyber` over the bodies, each cut to them.
    fn scan(self: *Painter) Error!void {
        const target = self.target;
        const height = self.size()[1];
        const period = paint.scanPeriod(height);
        try self.begin("scan");
        try self.w.print("<path fill=\"#000\" fill-opacity=\"{d}\" d=\"", .{paint.scan_dim});
        var y = scan_from * period;
        while (y < height) : (y += period) {
            const row = @min(@as(usize, @intFromFloat((y + 0.5 * scan_high * period) * self.ss)), self.whole.height - 1) -% self.from[1];
            if (row >= target.height) continue;
            var x: usize = 0;
            while (x < target.width) {
                if (!self.covers(row * target.width + x, row * target.width + x)) {
                    x += 1;
                    continue;
                }
                const start = x;
                while (x < target.width and self.covers(row * target.width + x, row * target.width + x)) x += 1;
                const wide = @as(f32, @floatFromInt(x - start)) / self.ss;
                try self.w.print("M{d:.1} {d:.2}h{d:.1}v{d:.2}h-{d:.1}z", .{ @as(f32, @floatFromInt(self.from[0] + start)) / self.ss, y, wide, scan_high * period, wide });
            }
        }
        try self.w.writeAll("\"/>\n");
        try self.end();
    }

    /// The grain of `chalk` over the bodies and their ink: the paper showing
    /// through in specks half a pixel wide, a tile of them repeated.
    fn grain(self: *Painter, field: []f32) Error!void {
        const side = 64;
        const w = self.w;
        try self.begin("grain");
        try w.print("<defs><pattern id=\"{s}specks\" width=\"{d}\" height=\"{d}\" patternUnits=\"userSpaceOnUse\" patternTransform=\"scale(.5)\">\n", .{ self.part.prefix, side, side });
        const strengths = [_]f32{ 0.17, 0.33, 0.50 };
        for (strengths, 1..) |strength, level| {
            try w.print("<path fill=\"{f}\" fill-opacity=\"{d}\" d=\"", .{ hex(bytes(self.paints.paper)), strength });
            for (0..side) |y| {
                var x: usize = 0;
                while (x < side) {
                    const start = x;
                    while (x < side and @as(usize, @intFromFloat(@round(3 * paint.grain(x + 7919, y)))) == level) x += 1;
                    if (x > start) try w.print("M{d} {d}h{d}v1h-{d}z", .{ start, y, x - start, x - start }) else x += 1;
                }
            }
            try w.writeAll("\"/>\n");
        }
        try w.writeAll("</pattern></defs>\n");
        for (field, self.ink, 0..) |*value, amount, i| value.* = if (self.drawn(i)) 1 else amount;
        const padded = try self.pad(self.arena, field, 1);
        var path: Writer.Allocating = .init(self.gpa);
        defer path.deinit();
        try self.outline(self.arena, &path.writer, padded.field, padded.width, padded.height, 0.5, self.corner(-ring, -ring), .tone);
        try w.print("<path fill=\"url(#{s}specks)\" d=\"{s}\"/>\n", .{ self.part.prefix, path.written() });
        try self.end();
    }

    /// For every sample the one it takes after: itself, or if it lies under
    /// ink the nearest that does not (by a chamfer distance, in two sweeps).
    fn uncovered(self: *Painter, arena: Allocator, ink: []const f32, reach: u32) Allocator.Error![]const u32 {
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
        for (from, far, 0..) |*f, away, i| {
            if (away > reach) f.* = @intCast(i);
        }
        return from;
    }

    /// Writes `field` as `count` steps of `color`, whose opacities add up
    /// over one another to the field's own, after `passes` of a light blur;
    /// in a group of its own if it has a name.
    fn steps(self: *Painter, name: ?[]const u8, color: Rgb, field: []const f32, count: usize, passes: usize) Error!void {
        var top: f32 = 0;
        for (field) |value| top = @max(top, value);
        if (name) |id| try self.begin(id);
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
        if (name != null) try self.end();
    }

    /// Writes where `field` is over a half, in `color` of `opacity`.
    fn region(self: *Painter, color: Rgb, opacity: f32, field: []const f32) Error!void {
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
    fn contour(self: *Painter, color: Rgb, opacity: f32, padded: Padded, level: f32, care: Care) Error!void {
        var arena_state: std.heap.ArenaAllocator = .init(self.gpa);
        defer arena_state.deinit();
        var path: Writer.Allocating = .init(self.gpa);
        defer path.deinit();
        try self.outline(arena_state.allocator(), &path.writer, padded.field, padded.width, padded.height, level, self.corner(-ring, -ring), care);
        if (path.written().len == 0) return;
        try self.w.print("<path fill=\"{f}\"", .{hex(color)});
        if (opacity < 0.9995) try self.w.print(" fill-opacity=\"{d:.3}\"", .{opacity});
        try self.w.print(" d=\"{s}\"/>\n", .{path.written()});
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
    /// Where `amount` is given, a shape ends where that is a half. Edges are
    /// lightly blurred `passes` times.
    fn colored(self: *Painter, colors: []const Rgb, present: []const bool, amount: ?[]const f32, most: usize, passes: usize) Error!void {
        var arena_state: std.heap.ArenaAllocator = .init(self.gpa);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        const palette, const labels = try ranked(arena, colors, present, most);
        try self.settle(arena, labels, self.target.width, self.target.height, palette.len, amount != null);
        try self.patches(arena, palette, labels, amount, passes, if (amount == null) .edge else .line);
    }

    /// Writes `field`, a quantity in the `colors` each sample has, as `count`
    /// steps, whose opacities add up over one another to the field's own; in
    /// a group of its own if it has a name.
    fn coloredSteps(self: *Painter, name: ?[]const u8, colors: []const Rgb, field: []const f32, count: usize, most: usize) Error!void {
        var arena_state: std.heap.ArenaAllocator = .init(self.gpa);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        if (name) |id| try self.begin(id);
        var top: f32 = 0;
        for (field) |value| top = @max(top, value);
        if (top > 0.004) {
            const share = 1 / @as(f32, @floatFromInt(count));
            const present = try arena.alloc(bool, field.len);
            for (present, field) |*is, value| is.* = value > 0.2 * top * share;
            const palette, const labels = try ranked(arena, colors, present, most);
            try self.settle(arena, labels, self.target.width, self.target.height, palette.len, true);
            const kept = try arena.alloc(u16, labels.len);
            const amount = try arena.alloc(f32, labels.len);
            var before: f32 = 0;
            for (0..count) |k| {
                const from = top * (@as(f32, @floatFromInt(k)) + 0.5) * share;
                const total = top * @as(f32, @floatFromInt(k + 1)) * share;
                const opacity = if (before < 1) 1 - (1 - total) / (1 - before) else 0;
                before = total;
                for (kept, amount, labels, field) |*label, *value, given, quantity| {
                    value.* = @min(0.5 * quantity / from, 1);
                    label.* = if (value.* > 0.2) given else 0;
                }
                // Within a group the colours overlap and are not seen to.
                try self.w.print("<g opacity=\"{d:.3}\">\n", .{opacity});
                var scratch: std.heap.ArenaAllocator = .init(self.gpa);
                defer scratch.deinit();
                try self.patches(scratch.allocator(), palette, kept, amount, 1, .step);
                try self.end();
            }
        }
        if (name != null) try self.end();
    }

    /// Writes the samples of each of `labels` as a path in its colour of
    /// `palette`.
    fn patches(self: *Painter, arena: Allocator, palette: []const Rgb, labels: []const u16, amount: ?[]const f32, passes: usize, care: Care) Error!void {
        const w = self.target.width;
        const h = self.target.height;
        // Each connected patch of a colour is traced within its own box.
        const patch = try arena.alloc(u32, labels.len);
        @memset(patch, 0);
        var found: std.ArrayList(Patch) = .empty;
        var stack: std.ArrayList(u32) = .empty;
        for (labels, 0..) |label, start| {
            if (label == 0 or patch[start] != 0) continue;
            const number: u32 = @intCast(found.items.len + 1);
            try found.append(arena, try flood(arena, &stack, labels, patch, w, h, start, number));
        }
        const paths = try arena.alloc(Writer.Allocating, palette.len);
        for (paths) |*path| path.* = .init(arena);
        var scratch_state: std.heap.ArenaAllocator = .init(self.gpa);
        defer scratch_state.deinit();
        const under: usize = @intFromFloat(@ceil(lap * self.ss));
        for (found.items, 1..) |one, number| {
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
            if (passes > 0) trace.soften(field, try scratch.alloc(f32, field.len), bw, bh, passes);
            const shift = self.corner(@as(f32, @floatFromInt(one.min[0])) - @as(f32, @floatFromInt(margin)), @as(f32, @floatFromInt(one.min[1])) - @as(f32, @floatFromInt(margin)));
            try self.outline(scratch, &paths[one.label - 1].writer, field, bw, bh, 0.5, shift, care);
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

/// A piece of a picture of `stride` samples a row.
const Box = struct {
    from: [2]usize,
    size: [2]usize,
    stride: usize,

    /// That about a part, with `margin` samples more each way, whose corner
    /// is at a whole `step`.
    fn around(target: *const Target, one: Painter.Seen, margin: usize, step: usize) Box {
        var out: Box = .{ .from = undefined, .size = undefined, .stride = target.width };
        for (&out.from, &out.size, one.min, one.max, [2]usize{ target.width, target.height }) |*from, *size, lo, hi, most| {
            from.* = (lo -| margin) / step * step;
            size.* = @min(hi + 1 + margin, most) - from.*;
        }
        return out;
    }

    fn cut(self: Box, comptime T: type, arena: Allocator, field: []const T) Allocator.Error![]T {
        const out = try arena.alloc(T, self.size[0] * self.size[1]);
        for (0..self.size[1]) |y| {
            @memcpy(out[y * self.size[0] ..][0..self.size[0]], field[(self.from[1] + y) * self.stride + self.from[0] ..][0..self.size[0]]);
        }
        return out;
    }

    /// Where in the picture sample `i` of the piece is, and the way back; a
    /// sample that is not in it is taken to its edge.
    fn back(self: Box, i: usize) usize {
        return (self.from[1] + i / self.size[0]) * self.stride + self.from[0] + i % self.size[0];
    }

    fn into(self: Box, at: usize) u32 {
        const x = @min(at % self.stride -| self.from[0], self.size[0] - 1);
        const y = @min(at / self.stride -| self.from[1], self.size[1] - 1);
        return @intCast(y * self.size[0] + x);
    }
};

/// Grows `inside` by `under` samples into those that are `free`; what grows
/// takes its `source` along, where these are given.
fn growInto(arena: Allocator, inside: []bool, free: []const bool, source: ?[]u32, w: usize, h: usize, under: usize) Allocator.Error!void {
    var front: std.ArrayList(u32) = .empty;
    var next: std.ArrayList(u32) = .empty;
    for (inside, 0..) |is, i| {
        if (is) try front.append(arena, @intCast(i));
    }
    for (0..under) |_| {
        next.clearRetainingCapacity();
        for (front.items) |i| {
            for (plot.beside(i, w, h)) |near| {
                const j = near orelse continue;
                if (inside[j] or !free[j]) continue;
                inside[j] = true;
                if (source) |given| given[j] = given[i];
                try next.append(arena, j);
            }
        }
        std.mem.swap(std.ArrayList(u32), &front, &next);
    }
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

fn mean(pair: [2]f32) f32 {
    return 0.5 * (pair[0] + pair[1]);
}

/// `lit` as far from full light as `contrast` says.
fn darkened(lit: f32, contrast: f32) f32 {
    return @max(1 - (1 - lit) * contrast, 0);
}

fn brightness(c: [3]f32) f32 {
    return 0.30 * c[0] + 0.59 * c[1] + 0.11 * c[2];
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
