//! Text and flat shapes drawn over a picture: the letters of `font_data`
//! filled with exact coverage, as font-rs does (each edge adds the signed
//! area it covers to an accumulator, which a running sum turns into
//! coverage), and masks laid over straight-alpha RGBA.

const std = @import("std");
const font = @import("font_data.zig");

/// The letters of Noto Sans Mono, each as wide as the others: the
/// characters of the `ascii` look.
pub const mono = @import("font_mono_data.zig");

const Allocator = std.mem.Allocator;
pub const Rgb = [3]u8;

/// The letter for `code`, or `?` where the font has none.
fn glyphOf(code: u21) *const font.Glyph {
    return glyphIn(font, code);
}

/// The letter for `code` in `face` (`font_data` or `mono`), or `?` where
/// it has none.
fn glyphIn(comptime face: type, code: u21) *const face.Glyph {
    var low: usize = 0;
    var high: usize = face.glyphs.len;
    while (low < high) {
        const mid = (low + high) / 2;
        const g = &face.glyphs[mid];
        if (g.code == code) return g;
        if (g.code < code) low = mid + 1 else high = mid;
    }
    return glyphIn(face, '?');
}

/// The code points of `text`, read as UTF-8; a byte that is not one is
/// read as itself.
const Codes = struct {
    bytes: []const u8,
    at: usize = 0,

    fn next(self: *Codes) ?u21 {
        if (self.at >= self.bytes.len) return null;
        const n = std.unicode.utf8ByteSequenceLength(self.bytes[self.at]) catch 1;
        if (self.at + n <= self.bytes.len) {
            if (std.unicode.utf8Decode(self.bytes[self.at .. self.at + n])) |code| {
                self.at += n;
                return code;
            } else |_| {}
        }
        self.at += 1;
        return self.bytes[self.at - 1];
    }
};

/// Width of `text` set at `size` pixels to the em.
pub fn width(text: []const u8, size: f32) f32 {
    var codes: Codes = .{ .bytes = text };
    var units: f32 = 0;
    while (codes.next()) |code| units += @floatFromInt(glyphOf(code).advance);
    return units * size / font.units_per_em;
}

/// Height of a capital letter at `size`.
pub fn capHeight(size: f32) f32 {
    return @as(f32, font.cap_height) * size / font.units_per_em;
}

/// Depth below the baseline of a descender at `size`.
pub fn descent(size: f32) f32 {
    return 0.24 * size;
}

/// A closed outline in pixels, as straight segments.
pub const Path = struct {
    points: std.ArrayList([2]f32) = .empty,
    /// Where each contour starts in `points`.
    starts: std.ArrayList(u32) = .empty,

    pub fn deinit(self: *Path, gpa: Allocator) void {
        self.points.deinit(gpa);
        self.starts.deinit(gpa);
    }

    pub fn begin(self: *Path, gpa: Allocator, p: [2]f32) Allocator.Error!void {
        try self.starts.append(gpa, @intCast(self.points.items.len));
        try self.points.append(gpa, p);
    }

    pub fn lineTo(self: *Path, gpa: Allocator, p: [2]f32) Allocator.Error!void {
        try self.points.append(gpa, p);
    }

    fn contour(self: *const Path, i: usize) []const [2]f32 {
        const end = if (i + 1 < self.starts.items.len) self.starts.items[i + 1] else self.points.items.len;
        return self.points.items[self.starts.items[i]..end];
    }

    /// A rectangle.
    pub fn rect(self: *Path, gpa: Allocator, x: f32, y: f32, w: f32, h: f32) Allocator.Error!void {
        try self.begin(gpa, .{ x, y });
        try self.lineTo(gpa, .{ x + w, y });
        try self.lineTo(gpa, .{ x + w, y + h });
        try self.lineTo(gpa, .{ x, y + h });
    }

    /// A straight stroke of `thickness` from `a` to `b`, with square ends
    /// reaching half its thickness past them.
    pub fn stroke(self: *Path, gpa: Allocator, a: [2]f32, b: [2]f32, thickness: f32) Allocator.Error!void {
        const dx = b[0] - a[0];
        const dy = b[1] - a[1];
        const length = @sqrt(dx * dx + dy * dy);
        if (length < 1e-3) return;
        const ux = dx / length * thickness / 2;
        const uy = dy / length * thickness / 2;
        try self.begin(gpa, .{ a[0] - ux - uy, a[1] - uy + ux });
        try self.lineTo(gpa, .{ b[0] + ux - uy, b[1] + uy + ux });
        try self.lineTo(gpa, .{ b[0] + ux + uy, b[1] + uy - ux });
        try self.lineTo(gpa, .{ a[0] - ux + uy, a[1] - uy - ux });
    }

    /// The outlines of `text` set at `size`, its baseline starting at
    /// (`x`, `y`).
    pub fn text(self: *Path, gpa: Allocator, string: []const u8, x: f32, y: f32, size: f32) Allocator.Error!void {
        return self.textIn(font, gpa, string, x, y, size);
    }

    /// The outlines of `text` set in Noto Sans Mono at `size`, as `text`
    /// sets them in Noto Sans.
    pub fn monoText(self: *Path, gpa: Allocator, string: []const u8, x: f32, y: f32, size: f32) Allocator.Error!void {
        return self.textIn(mono, gpa, string, x, y, size);
    }

    fn textIn(self: *Path, comptime face: type, gpa: Allocator, string: []const u8, x: f32, y: f32, size: f32) Allocator.Error!void {
        const k = size / face.units_per_em;
        // Curves are cut into pieces about a pixel long.
        const pieces: usize = std.math.clamp(@as(usize, @intFromFloat(size / 6)), 2, 12);
        var pen = x;
        var codes: Codes = .{ .bytes = string };
        while (codes.next()) |code| {
            const g = glyphIn(face, code);
            const ops = face.ops[g.start .. g.start + g.len];
            var i: usize = 0;
            var last: [2]f32 = .{ 0, 0 };
            while (i < ops.len) {
                switch (ops[i]) {
                    0, 1 => {
                        const p: [2]f32 = .{ pen + @as(f32, @floatFromInt(ops[i + 1])) * k, y - @as(f32, @floatFromInt(ops[i + 2])) * k };
                        if (ops[i] == 0) try self.begin(gpa, p) else try self.lineTo(gpa, p);
                        last = p;
                        i += 3;
                    },
                    2 => {
                        const c: [2]f32 = .{ pen + @as(f32, @floatFromInt(ops[i + 1])) * k, y - @as(f32, @floatFromInt(ops[i + 2])) * k };
                        const p: [2]f32 = .{ pen + @as(f32, @floatFromInt(ops[i + 3])) * k, y - @as(f32, @floatFromInt(ops[i + 4])) * k };
                        for (1..pieces + 1) |step| {
                            const t = @as(f32, @floatFromInt(step)) / @as(f32, @floatFromInt(pieces));
                            const u = 1 - t;
                            try self.lineTo(gpa, .{
                                u * u * last[0] + 2 * u * t * c[0] + t * t * p[0],
                                u * u * last[1] + 2 * u * t * c[1] + t * t * p[1],
                            });
                        }
                        last = p;
                        i += 5;
                    },
                    else => i += 1,
                }
            }
            pen += @as(f32, @floatFromInt(g.advance)) * k;
        }
    }
};

/// Coverage, 0 to 1, of a box of pixels whose top left is (`x`, `y`).
pub const Mask = struct {
    x: i32,
    y: i32,
    w: u32,
    h: u32,
    cover: []f32,

    pub fn deinit(self: *Mask, gpa: Allocator) void {
        gpa.free(self.cover);
    }

    /// What `path` covers, by the nonzero rule (overlaps count once).
    pub fn fill(gpa: Allocator, path: *const Path) Allocator.Error!Mask {
        var min: [2]f32 = .{ std.math.inf(f32), std.math.inf(f32) };
        var max: [2]f32 = .{ -std.math.inf(f32), -std.math.inf(f32) };
        for (path.points.items) |p| {
            min = .{ @min(min[0], p[0]), @min(min[1], p[1]) };
            max = .{ @max(max[0], p[0]), @max(max[1], p[1]) };
        }
        if (!(min[0] <= max[0])) return .{ .x = 0, .y = 0, .w = 0, .h = 0, .cover = try gpa.alloc(f32, 0) };
        const x0: i32 = @intFromFloat(@floor(min[0]) - 1);
        const y0: i32 = @intFromFloat(@floor(min[1]) - 1);
        const w: u32 = @intFromFloat(@ceil(max[0]) - @floor(min[0]) + 3);
        const h: u32 = @intFromFloat(@ceil(max[1]) - @floor(min[1]) + 3);
        const acc = try gpa.alloc(f32, w * h + 2);
        @memset(acc, 0);
        const fx: f32 = @floatFromInt(x0);
        const fy: f32 = @floatFromInt(y0);
        for (0..path.starts.items.len) |i| {
            const points = path.contour(i);
            for (points, 0..) |p, j| {
                const q = points[(j + 1) % points.len];
                accumulate(acc, w, h, .{ p[0] - fx, p[1] - fy }, .{ q[0] - fx, q[1] - fy });
            }
        }
        var sum: f32 = 0;
        const cover = try gpa.alloc(f32, w * h);
        for (cover, acc[0 .. w * h]) |*c, a| {
            sum += a;
            c.* = @min(@abs(sum), 1);
        }
        gpa.free(acc);
        return .{ .x = x0, .y = y0, .w = w, .h = h, .cover = cover };
    }

    /// The mask grown by `radius` pixels all round: each pixel takes the
    /// most coverage within that distance, so that text drawn on it has a
    /// rim.
    pub fn grown(self: *const Mask, gpa: Allocator, radius: f32) Allocator.Error!Mask {
        const r: u32 = @intFromFloat(@ceil(radius));
        const w = self.w + 2 * r;
        const h = self.h + 2 * r;
        const cover = try gpa.alloc(f32, w * h);
        @memset(cover, 0);
        const ri: i32 = @intCast(r);
        var dy: i32 = -ri;
        while (dy <= ri) : (dy += 1) {
            var dx: i32 = -ri;
            while (dx <= ri) : (dx += 1) {
                const d = @sqrt(@as(f32, @floatFromInt(dx * dx + dy * dy)));
                // The edge of the disc is soft, a pixel wide.
                const weight = std.math.clamp(radius + 0.5 - d, 0, 1);
                if (weight == 0) continue;
                for (0..self.h) |y| {
                    const ty: usize = @intCast(@as(i32, @intCast(y)) + ri + dy);
                    const row = cover[ty * w ..];
                    const from = self.cover[y * self.w ..][0..self.w];
                    const tx0: usize = @intCast(ri + dx);
                    for (from, 0..) |c, x| {
                        const v = c * weight;
                        if (v > row[tx0 + x]) row[tx0 + x] = v;
                    }
                }
            }
        }
        return .{ .x = self.x - ri, .y = self.y - ri, .w = w, .h = h, .cover = cover };
    }

    /// Lays `rgb` over `rgba` (straight alpha, `iw` by `ih`) where the
    /// mask covers, at `opacity`.
    pub fn paint(self: *const Mask, rgba: []u8, iw: u32, ih: u32, rgb: Rgb, opacity: f32) void {
        for (0..self.h) |my| {
            const y = self.y + @as(i32, @intCast(my));
            if (y < 0 or y >= ih) continue;
            for (0..self.w) |mx| {
                const x = self.x + @as(i32, @intCast(mx));
                if (x < 0 or x >= iw) continue;
                const a = self.cover[my * self.w + mx] * opacity;
                if (a <= 0) continue;
                const px = rgba[(@as(usize, @intCast(y)) * iw + @as(usize, @intCast(x))) * 4 ..][0..4];
                const da: f32 = @as(f32, @floatFromInt(px[3])) / 255;
                const out_a = a + da * (1 - a);
                for (0..3) |k| {
                    const s: f32 = @floatFromInt(rgb[k]);
                    const d: f32 = @floatFromInt(px[k]);
                    px[k] = @intFromFloat(std.math.clamp((s * a + d * da * (1 - a)) / out_a + 0.5, 0, 255));
                }
                px[3] = @intFromFloat(std.math.clamp(out_a * 255 + 0.5, 0, 255));
            }
        }
    }
};

/// Adds to `acc` (`w` by `h`, rows one after another) the signed area the
/// edge from `p` to `q` covers to its right, row by row.
fn accumulate(acc: []f32, w: u32, h: u32, p: [2]f32, q: [2]f32) void {
    if (p[1] == q[1]) return;
    const dir: f32 = if (p[1] < q[1]) 1 else -1;
    const a = if (p[1] < q[1]) p else q;
    const b = if (p[1] < q[1]) q else p;
    const dxdy = (b[0] - a[0]) / (b[1] - a[1]);
    var x = a[0];
    if (a[1] < 0) x -= a[1] * dxdy;
    const h_f: f32 = @floatFromInt(h);
    const y_start: usize = @intFromFloat(@max(0, @floor(a[1])));
    const y_end: usize = @intFromFloat(@min(h_f, @ceil(b[1])));
    const last = acc.len - 1;
    for (y_start..y_end) |yi| {
        const y: f32 = @floatFromInt(yi);
        const line = yi * w;
        const dy = @min(y + 1, b[1]) - @max(y, a[1]);
        const x_next = x + dxdy * dy;
        const d = dy * dir;
        const left = @max(@min(x, x_next), 0);
        const right = @max(@max(x, x_next), 0);
        const left_floor = @floor(left);
        const li: usize = @intFromFloat(left_floor);
        const ri: usize = @intFromFloat(@ceil(right));
        if (ri <= li + 1) {
            const mid = 0.5 * (x + x_next) - left_floor;
            acc[@min(line + li, last)] += d - d * mid;
            acc[@min(line + li + 1, last)] += d * mid;
        } else {
            const s = 1 / (right - left);
            const lf = left - left_floor;
            const a0 = 0.5 * s * (1 - lf) * (1 - lf);
            const rf = right - @ceil(right) + 1;
            const am = 0.5 * s * rf * rf;
            acc[@min(line + li, last)] += d * a0;
            if (ri == li + 2) {
                acc[@min(line + li + 1, last)] += d * (1 - a0 - am);
            } else {
                const a1 = s * (1.5 - lf);
                acc[@min(line + li + 1, last)] += d * (a1 - a0);
                for (li + 2..ri - 1) |xi| acc[@min(line + xi, last)] += d * s;
                const a2 = a1 + @as(f32, @floatFromInt(ri - li - 3)) * s;
                acc[@min(line + ri - 1, last)] += d * (1 - a2 - am);
            }
            acc[@min(line + ri, last)] += d * am;
        }
        x = x_next;
    }
}

test "a square covers its pixels and no others" {
    const gpa = std.testing.allocator;
    var path: Path = .{};
    defer path.deinit(gpa);
    try path.rect(gpa, 2, 3, 4, 2);
    var mask = try Mask.fill(gpa, &path);
    defer mask.deinit(gpa);
    var total: f32 = 0;
    for (mask.cover) |c| total += c;
    try std.testing.expectApproxEqAbs(@as(f32, 8), total, 1e-3);
    const inside = @as(usize, @intCast(4 - mask.y)) * mask.w + @as(usize, @intCast(3 - mask.x));
    try std.testing.expectApproxEqAbs(@as(f32, 1), mask.cover[inside], 1e-3);
}

test "letters are measured and drawn" {
    const gpa = std.testing.allocator;
    try std.testing.expect(width("His87", 20) > width("H", 20));
    try std.testing.expectEqual(width("?", 10), width("\u{4e00}", 10));
    var path: Path = .{};
    defer path.deinit(gpa);
    try path.text(gpa, "Å 10", 0, 20, 20);
    var mask = try Mask.fill(gpa, &path);
    defer mask.deinit(gpa);
    var total: f32 = 0;
    for (mask.cover) |c| total += c;
    // Ink of a few letters: some tens of pixels, far fewer than the box.
    try std.testing.expect(total > 30 and total < @as(f32, @floatFromInt(mask.w * mask.h)) * 0.6);
    var rim = try mask.grown(gpa, 2);
    defer rim.deinit(gpa);
    var more: f32 = 0;
    for (rim.cover) |c| more += c;
    try std.testing.expect(more > total * 1.5);
}
