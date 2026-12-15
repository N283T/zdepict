//! A scene drawn as lines of Unicode Braille, for a terminal.
//!
//! A Braille character (U+2800 to U+28FF) is a cell of two columns and
//! four rows of dots, each dot one bit: in the left column from the top
//! 0x01, 0x02, 0x04 and 0x40, in the right 0x08, 0x10, 0x20 and 0x80. As a
//! terminal's character is about twice as tall as it is wide, its dots are
//! square, and a picture has eight of them to a character where half blocks
//! have two.
//!
//! The dots draw the scene of the vector painter (`scene.zig`) as lines one
//! dot wide, which read far better at this size than shaded faces: tubes,
//! sticks and the ribbons of helices and strands along their middle (both
//! edges of a ribbon, tried, crowd a protein of a few hundred residues into
//! a mesh), balls as rings or single dots, and the faces of a surface
//! filled. A
//! depth buffer keeps what is nearest at each dot. The colours are those of
//! the scene, dimmed with depth on a dark terminal (and lightened toward the
//! back on a light one), so that what is behind recedes. A character takes
//! the colour of its nearest dot.

const std = @import("std");
const scene_mod = @import("scene.zig");
const style = @import("style.zig");
const ascii = @import("ascii.zig");

const Allocator = std.mem.Allocator;
const Rgb = style.Rgb;
const Scene = scene_mod.Scene;

pub const Options = struct {
    /// The most characters across and down.
    columns: u32,
    rows: u32,
    color: ascii.TextColor = .truecolor,
    /// The terminal's background is dark: far things dim toward black
    /// rather than fade toward white.
    dark: bool = true,
    /// Times the scene's fitted size; above 1 it is cut at the edges.
    zoom: f32 = 1,
    /// Dots to the Angstrom, in place of what fits the scene in: for a
    /// picture turned in place, which should not grow and shrink as it
    /// turns.
    scale: ?f32 = null,
    /// Always the given rows, the picture centred in them, rather than as
    /// many as it needs: for a picture redrawn in place.
    fill: bool = false,
};

/// The bit of the dot at column `x` (0 or 1) and row `y` (0 to 3).
fn bit(x: usize, y: usize) u8 {
    const left = [4]u8{ 0x01, 0x02, 0x04, 0x40 };
    const right = [4]u8{ 0x08, 0x10, 0x20, 0x80 };
    return if (x == 0) left[y] else right[y];
}

/// Dots, each with its depth and colour.
const Canvas = struct {
    width: usize,
    height: usize,
    depth: []f32,
    color: []Rgb,

    fn init(gpa: Allocator, width: usize, height: usize) Allocator.Error!Canvas {
        const depth = try gpa.alloc(f32, width * height);
        errdefer gpa.free(depth);
        const color = try gpa.alloc(Rgb, width * height);
        @memset(depth, -std.math.inf(f32));
        @memset(color, .{ 0, 0, 0 });
        return .{ .width = width, .height = height, .depth = depth, .color = color };
    }

    fn deinit(self: *Canvas, gpa: Allocator) void {
        gpa.free(self.depth);
        gpa.free(self.color);
    }

    fn dot(self: *Canvas, x: f32, y: f32, z: f32, rgb: Rgb) void {
        if (!(x >= 0 and y >= 0)) return;
        const ix: usize = @intFromFloat(x);
        const iy: usize = @intFromFloat(y);
        if (ix >= self.width or iy >= self.height) return;
        const i = iy * self.width + ix;
        if (z < self.depth[i]) return;
        self.depth[i] = z;
        self.color[i] = rgb;
    }

    /// A line from `a` to `b`, a dot at each step of at most one along x
    /// and y, the depth going from `za` to `zb`.
    fn line(self: *Canvas, a: [2]f32, b: [2]f32, za: f32, zb: f32, rgb: Rgb) void {
        const dx = b[0] - a[0];
        const dy = b[1] - a[1];
        const steps_f = @ceil(@max(@abs(dx), @abs(dy)));
        if (!(steps_f < 1e5)) return;
        const steps: usize = @intFromFloat(steps_f);
        var i: usize = 0;
        while (i <= steps) : (i += 1) {
            const t: f32 = if (steps == 0) 0 else @as(f32, @floatFromInt(i)) / steps_f;
            self.dot(a[0] + dx * t + 0.5, a[1] + dy * t + 0.5, za + (zb - za) * t, rgb);
        }
    }

    fn ring(self: *Canvas, c: [2]f32, r: f32, z: f32, rgb: Rgb) void {
        if (r < 0.9) return self.dot(c[0] + 0.5, c[1] + 0.5, z, rgb);
        const n: usize = @intFromFloat(@min(@ceil(2 * std.math.pi * r) + 4, 400));
        var previous: [2]f32 = .{ c[0] + r, c[1] };
        for (1..n + 1) |i| {
            const angle = 2 * std.math.pi * @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n));
            const next: [2]f32 = .{ c[0] + r * @cos(angle), c[1] + r * @sin(angle) };
            self.line(previous, next, z, z, rgb);
            previous = next;
        }
    }

    /// The dots inside the quadrilateral `q` (or triangle, where its last
    /// two corners are one).
    fn fill(self: *Canvas, q: [4][2]f32, z: f32, rgb: Rgb) void {
        var lo: [2]f32 = q[0];
        var hi: [2]f32 = q[0];
        for (q[1..]) |p| for (0..2) |k| {
            lo[k] = @min(lo[k], p[k]);
            hi[k] = @max(hi[k], p[k]);
        };
        const y0: usize = @intFromFloat(std.math.clamp(@floor(lo[1]), 0, @as(f32, @floatFromInt(self.height))));
        const y1: usize = @intFromFloat(std.math.clamp(@ceil(hi[1]), 0, @as(f32, @floatFromInt(self.height))));
        const x0: usize = @intFromFloat(std.math.clamp(@floor(lo[0]), 0, @as(f32, @floatFromInt(self.width))));
        const x1: usize = @intFromFloat(std.math.clamp(@ceil(hi[0]), 0, @as(f32, @floatFromInt(self.width))));
        for (y0..y1) |y| for (x0..x1) |x| {
            const p: [2]f32 = .{ @as(f32, @floatFromInt(x)) + 0.5, @as(f32, @floatFromInt(y)) + 0.5 };
            if (inside(q, p)) self.dot(p[0], p[1], z, rgb);
        };
        // Faces thinner than a dot still leave their edges.
        for (0..4) |i| self.line(q[i], q[(i + 1) % 4], z, z, rgb);
    }
};

fn inside(q: [4][2]f32, p: [2]f32) bool {
    var sign: f32 = 0;
    for (0..4) |i| {
        const a = q[i];
        const b = q[(i + 1) % 4];
        if (a[0] == b[0] and a[1] == b[1]) continue;
        const cross = (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]);
        if (cross == 0) continue;
        if (sign == 0) sign = cross else if (sign * cross < 0) return false;
    }
    return true;
}

fn mid(a: [2]f32, b: [2]f32) [2]f32 {
    return .{ 0.5 * (a[0] + b[0]), 0.5 * (a[1] + b[1]) };
}

/// The colour of a primitive at `nearness` (0 at the back, 1 at the front):
/// its own colour, lit as the scene lights it, faded with depth in a few
/// steps toward the terminal's background.
pub fn shaded(base: Rgb, shade: f32, nearness: f32, dark: bool) Rgb {
    const level = @round(std.math.clamp(nearness, 0, 1) * 4) / 4;
    const lit = style.scaled(base, std.math.clamp(0.75 + 0.35 * shade, 0.6, 1.1));
    if (dark) {
        // Near things a little brighter than their colour, far ones down to
        // under half of it.
        const front = style.mix(lit, .{ 255, 255, 255 }, 0.18);
        return style.scaled(front, 0.55 + 0.45 * level);
    }
    return style.mix(style.scaled(lit, 0.8), .{ 255, 255, 255 }, 0.6 * (1 - level));
}

/// How many rows of characters a picture of `scene` takes at `options`.
pub fn rowsOf(scene: *const Scene, options: Options) u32 {
    if (options.fill) return options.rows;
    const fitted = fit(scene, options);
    const dots_high = (scene.max[1] - scene.min[1]) * fitted.scale + 1;
    return std.math.clamp(@as(u32, @intFromFloat(@ceil(dots_high / 4))), 1, options.rows);
}

const Fit = struct { scale: f32, width: usize, height: usize };

fn fit(scene: *const Scene, options: Options) Fit {
    const width: usize = @as(usize, options.columns) * 2;
    const height: usize = @as(usize, options.rows) * 4;
    const span_x = @max(scene.max[0] - scene.min[0], 1e-3);
    const span_y = @max(scene.max[1] - scene.min[1], 1e-3);
    const fitted = options.scale orelse @min((@as(f32, @floatFromInt(width)) - 1) / span_x, (@as(f32, @floatFromInt(height)) - 1) / span_y);
    return .{ .scale = fitted * options.zoom, .width = width, .height = height };
}

/// Dots to the Angstrom that fit `scene` in `options.columns` by
/// `options.rows`, before the zoom.
pub fn scaleOf(scene: *const Scene, options: Options) f32 {
    var unzoomed = options;
    unzoomed.zoom = 1;
    unzoomed.scale = null;
    return fit(scene, unzoomed).scale;
}

/// `scene` as rows of Braille, fitted to `options.columns` by
/// `options.rows` characters and centred across them; each row ends with a
/// newline, and with the colour reset where there is colour.
pub fn write(gpa: Allocator, w: *std.Io.Writer, scene: *const Scene, options: Options) (Allocator.Error || std.Io.Writer.Error)!void {
    const fitted = fit(scene, options);
    const rows = rowsOf(scene, options);
    const width = fitted.width;
    const height: usize = @as(usize, rows) * 4;
    var canvas = try Canvas.init(gpa, width, height);
    defer canvas.deinit(gpa);

    const s = fitted.scale;
    const middle: [2]f32 = .{ 0.5 * (scene.min[0] + scene.max[0]), 0.5 * (scene.min[1] + scene.max[1]) };
    const half: [2]f32 = .{ 0.5 * @as(f32, @floatFromInt(width - 1)), 0.5 * @as(f32, @floatFromInt(height - 1)) };
    var z_min: f32 = std.math.inf(f32);
    var z_max: f32 = -std.math.inf(f32);
    for (scene.prims) |prim| {
        z_min = @min(z_min, prim.z);
        z_max = @max(z_max, prim.z);
    }
    const range = z_max - z_min;

    for (scene.prims) |prim| {
        // Ink is the outline of what has colour of its own; drawn as lines
        // the shapes need none.
        if (prim.kind == .ink) continue;
        var p: [4][2]f32 = undefined;
        for (prim.points, &p) |q, *out| out.* = .{ half[0] + (q[0] - middle[0]) * s, half[1] - (q[1] - middle[1]) * s };
        const nearness: f32 = if (range > 1e-3) (prim.z - z_min) / range else 1;
        const rgb = shaded(prim.base, prim.shade, nearness, options.dark);
        switch (prim.kind) {
            .ink => unreachable,
            .tube => canvas.line(p[0], p[1], prim.z, prim.z, rgb),
            .ball => canvas.ring(p[0], prim.size * s, prim.z, rgb),
            .face => canvas.fill(p, prim.z, rgb),
            // Corners left0, right0, right1, left1: the middle of the
            // ribbon, which a helix winds round its axis as the chain does.
            .ribbon => canvas.line(mid(p[0], p[1]), mid(p[3], p[2]), prim.z, prim.z, rgb),
        }
    }

    try writeCanvas(w, &canvas, rows, options);
}

fn writeCanvas(w: *std.Io.Writer, canvas: *const Canvas, rows: u32, options: Options) std.Io.Writer.Error!void {
    const columns = canvas.width / 2;
    const plain = options.color == .none;
    for (0..rows) |row| {
        // Spaces at the end of a row are left off, unless the picture is
        // redrawn in place and must cover what was there.
        var end: usize = columns;
        if (!options.fill) {
            while (end > 0 and code(canvas, row, end - 1) == 0) end -= 1;
        }
        var current: ?Rgb = null;
        for (0..end) |column| {
            const c = code(canvas, row, column);
            if (c == 0) {
                try w.writeByte(' ');
                continue;
            }
            if (!plain) {
                const rgb = nearest(canvas, row, column);
                if (current == null or !std.mem.eql(u8, &current.?, &rgb)) {
                    switch (options.color) {
                        .none => unreachable,
                        .truecolor => try w.print("\x1b[38;2;{d};{d};{d}m", .{ rgb[0], rgb[1], rgb[2] }),
                        .ansi256 => try w.print("\x1b[38;5;{d}m", .{ascii.xterm256(rgb)}),
                    }
                    current = rgb;
                }
            }
            var utf8: [3]u8 = undefined;
            const n = std.unicode.utf8Encode(@as(u21, 0x2800) + c, &utf8) catch unreachable;
            try w.writeAll(utf8[0..n]);
        }
        if (!plain and current != null) try w.writeAll("\x1b[0m");
        if (options.fill) try w.writeAll("\x1b[K");
        try w.writeByte('\n');
    }
}

fn code(canvas: *const Canvas, row: usize, column: usize) u8 {
    var c: u8 = 0;
    for (0..4) |dy| for (0..2) |dx| {
        const i = (row * 4 + dy) * canvas.width + column * 2 + dx;
        if (canvas.depth[i] != -std.math.inf(f32)) c |= bit(dx, dy);
    };
    return c;
}

fn nearest(canvas: *const Canvas, row: usize, column: usize) Rgb {
    var best: f32 = -std.math.inf(f32);
    var rgb: Rgb = .{ 0, 0, 0 };
    for (0..4) |dy| for (0..2) |dx| {
        const i = (row * 4 + dy) * canvas.width + column * 2 + dx;
        if (canvas.depth[i] > best) {
            best = canvas.depth[i];
            rgb = canvas.color[i];
        }
    };
    return rgb;
}

test "the dots of a character are its bits" {
    try std.testing.expectEqual(@as(u8, 0x01), bit(0, 0));
    try std.testing.expectEqual(@as(u8, 0x40), bit(0, 3));
    try std.testing.expectEqual(@as(u8, 0x08), bit(1, 0));
    try std.testing.expectEqual(@as(u8, 0x80), bit(1, 3));
}

test "a tube is a line of dots, the nearer one kept where two cross" {
    const gpa = std.testing.allocator;
    var prims = [_]scene_mod.Prim{
        .{ .kind = .tube, .z = 0, .strip = 0, .index = 0, .points = .{ .{ 0, 0 }, .{ 10, 0 }, .{ 0, 0 }, .{ 0, 0 } }, .base = .{ 200, 0, 0 } },
        .{ .kind = .tube, .z = 1, .strip = 1, .index = 0, .points = .{ .{ 5, -5 }, .{ 5, 5 }, .{ 0, 0 }, .{ 0, 0 } }, .base = .{ 0, 0, 200 } },
    };
    const scene: Scene = .{ .prims = &prims, .min = .{ 0, -5 }, .max = .{ 10, 5 }, .style = .backbone };
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    try write(gpa, &out.writer, &scene, .{ .columns = 6, .rows = 3, .color = .none });
    const text = out.written();
    // Three rows of characters, each a Braille one or a space.
    try std.testing.expectEqual(@as(usize, 3), std.mem.count(u8, text, "\n"));
    var it = (try std.unicode.Utf8View.init(text)).iterator();
    var dots: usize = 0;
    while (it.nextCodepoint()) |cp| {
        if (cp == ' ' or cp == '\n') continue;
        try std.testing.expect(cp >= 0x2800 and cp <= 0x28ff);
        dots += @popCount(@as(u8, @intCast(cp - 0x2800)));
    }
    // A line across the 12 dots of the width and one down the 12 of the
    // height, sharing a dot.
    try std.testing.expect(dots >= 20 and dots <= 24);

    // The crossing takes the nearer (blue) tube's colour.
    var colored: std.Io.Writer.Allocating = .init(gpa);
    defer colored.deinit();
    try write(gpa, &colored.writer, &scene, .{ .columns = 6, .rows = 3, .color = .truecolor });
    const blue = shaded(.{ 0, 0, 200 }, 1, 1, true);
    var expected: [32]u8 = undefined;
    const escape = try std.fmt.bufPrint(&expected, "\x1b[38;2;{d};{d};{d}m", .{ blue[0], blue[1], blue[2] });
    try std.testing.expect(std.mem.indexOf(u8, colored.written(), escape) != null);
}

test "far things are darker on a dark terminal, lighter on a light one" {
    const base: Rgb = .{ 100, 150, 200 };
    const near = shaded(base, 1, 1, true);
    const far = shaded(base, 1, 0, true);
    try std.testing.expect(far[2] < near[2]);
    const near_light = shaded(base, 1, 1, false);
    const far_light = shaded(base, 1, 0, false);
    try std.testing.expect(far_light[0] > near_light[0]);
}
