//! The squares of the `pixel` look: how many there are, how large, and the
//! colours they are held to.
//!
//! Without `--pixel-columns` and `--pixel-aspect` a square is a whole number
//! of pixels wide, the last ones filling what is left at the edges. With
//! them the squares are as many as asked for and share the picture evenly:
//! their sides then fall between two pixels, and are drawn to the nearer.

const std = @import("std");
const raster = @import("raster.zig");

const Allocator = std.mem.Allocator;
const Rgb = [3]u8;

/// The least and the most `--pixel-columns`.
pub const columns_range = [2]u32{ 4, 2000 };
/// The least and the most `--pixel-aspect`.
pub const aspect_range = [2]f32{ 0.25, 4 };

pub const Grid = struct {
    /// The picture in pixels.
    picture: [2]u32,
    /// The squares each way.
    columns: u32,
    rows: u32,
    /// The side of a square across the picture and down it, in pixels.
    wide: f32,
    high: f32,
    /// Whether the squares share the picture evenly.
    even: bool,

    /// Every pixel its own.
    pub fn plain(width: u32, height: u32) Grid {
        return .{ .picture = .{ width, height }, .columns = @max(width, 1), .rows = @max(height, 1), .wide = 1, .high = 1, .even = false };
    }

    /// `columns` squares across, `null` for the look's own number, each
    /// `aspect` times as wide as high.
    pub fn init(width: u32, height: u32, columns: ?u32, aspect: f32) Grid {
        const side = @max(2, @min(width, height) / 110);
        if (columns == null and aspect == 1) {
            const cell: f32 = @floatFromInt(side);
            return .{ .picture = .{ width, height }, .columns = @max(width / side, 1), .rows = @max(height / side, 1), .wide = cell, .high = cell, .even = false };
        }
        const w: f32 = @floatFromInt(width);
        const h: f32 = @floatFromInt(height);
        const across = std.math.clamp(columns orelse width / side, 1, @max(width, 1));
        const wide = w / @as(f32, @floatFromInt(across));
        const down: u32 = @intFromFloat(std.math.clamp(@round(h * aspect / wide), 1, @max(h, 1)));
        return .{ .picture = .{ width, height }, .columns = across, .rows = down, .wide = wide, .high = h / @as(f32, @floatFromInt(down)), .even = true };
    }

    /// Whether there are squares larger than a pixel to speak of.
    pub fn large(self: Grid) bool {
        return self.even or self.wide > 1;
    }

    /// The square that pixel (`x`, `y`) of the picture is in.
    pub fn at(self: Grid, x: usize, y: usize) usize {
        if (self.even) return (y * self.rows / self.picture[1]) * self.columns + x * self.columns / self.picture[0];
        const side: usize = @intFromFloat(self.wide);
        return @min(y / side, self.rows - 1) * self.columns + @min(x / side, self.columns - 1);
    }

    /// The squares each way of a drawing of them alone: those at the edges
    /// that are not whole count too, as copies of the last.
    pub fn drawn(self: Grid) [2]usize {
        if (self.even) return .{ self.columns, self.rows };
        const side: u32 = @intFromFloat(self.wide);
        return .{ std.math.divCeil(usize, self.picture[0], side) catch unreachable, std.math.divCeil(usize, self.picture[1], side) catch unreachable };
    }

    /// `squares`, one RGBA for each, as the picture they make. The caller
    /// owns it.
    pub fn enlarge(self: Grid, gpa: Allocator, squares: []const u8) Allocator.Error![]u8 {
        const width: usize = self.picture[0];
        const big = try gpa.alloc(u8, width * self.picture[1] * 4);
        for (0..big.len / 4) |i| big[i * 4 ..][0..4].* = squares[self.at(i % width, i / width) * 4 ..][0..4].*;
        return big;
    }

    /// `squares` as `drawn` counts them. The caller owns it.
    pub fn extend(self: Grid, gpa: Allocator, squares: []const u8) Allocator.Error![]u8 {
        const count = self.drawn();
        const out = try gpa.alloc(u8, count[0] * count[1] * 4);
        for (0..count[1]) |y| {
            for (0..count[0]) |x| {
                const from = @min(y, self.rows - 1) * self.columns + @min(x, self.columns - 1);
                out[(y * count[0] + x) * 4 ..][0..4].* = squares[from * 4 ..][0..4].*;
            }
        }
        return out;
    }

    /// The other way: the squares of `picture`, as `drawn` counts them.
    pub fn read(self: Grid, gpa: Allocator, picture: []const u8) Allocator.Error![]u8 {
        const count = self.drawn();
        const width: usize = self.picture[0];
        const out = try gpa.alloc(u8, count[0] * count[1] * 4);
        for (0..count[1]) |y| {
            const py = firstOf(y, self.high, self.picture[1]);
            for (0..count[0]) |x| out[(y * count[0] + x) * 4 ..][0..4].* = picture[(py * width + firstOf(x, self.wide, width)) * 4 ..][0..4].*;
        }
        return out;
    }

    /// A pixel within square `i` of a row or a column.
    fn firstOf(i: usize, side: f32, count: usize) usize {
        const middle = (@as(f32, @floatFromInt(i)) + 0.5) * side;
        const start = @as(f32, @floatFromInt(i)) * side;
        return @min(@as(usize, @intFromFloat(if (middle < @as(f32, @floatFromInt(count))) middle else start)), count - 1);
    }

    /// How many times finer than its samples each way a target is drawn
    /// that `sample` takes them from, so that none is taken twice.
    pub fn finer(self: Grid) u32 {
        if (!self.even) return 1;
        return @intFromFloat(@max(@ceil(self.wide / self.high - 0.05), 1));
    }

    /// The size of that target, of square samples, for `ss` to a square.
    pub fn fineSize(self: Grid, ss: usize) [2]usize {
        const n = ss * self.finer();
        if (!self.even) return .{ self.columns * n, self.rows * n };
        const down = @as(f32, @floatFromInt(self.picture[1])) / self.wide * @as(f32, @floatFromInt(n));
        return .{ self.columns * n, @intFromFloat(@max(@ceil(down - 0.01), 1)) };
    }

    /// The samples of the squares, `ss` each way, from `fine`, a target of
    /// `fineSize`, which is spent. `fine` itself where the squares are
    /// square already. The scale and the origin stay those of square
    /// samples as wide as these.
    pub fn sample(self: Grid, gpa: Allocator, fine: *raster.Target, ss: usize) Allocator.Error!raster.Target {
        const rows = self.rows * ss;
        const finest = self.finer();
        if (!self.even or finest == 1 and rows == fine.height) return fine.*;
        var out = try raster.Target.init(gpa, self.columns * ss, rows);
        errdefer out.deinit(gpa);
        if (fine.tags.len > 0) try out.keepTags(gpa);
        if (fine.bumps.len > 0) try out.keepBumps(gpa);
        const by: f32 = @floatFromInt(finest);
        out.scale = fine.scale / by;
        out.origin_x = fine.origin_x / by;
        out.origin_y = fine.origin_y / by;
        out.surface_spacing = fine.surface_spacing;
        const parts = if (fine.parts != null) try gpa.alloc(u16, out.id.len) else null;
        const step = @as(f32, @floatFromInt(self.picture[1])) / self.wide * @as(f32, @floatFromInt(ss * finest)) / @as(f32, @floatFromInt(rows));
        for (0..rows) |y| {
            const fy = @min(@as(usize, @intFromFloat((@as(f32, @floatFromInt(y)) + 0.5) * step)), fine.height - 1);
            for (0..out.width) |x| {
                const from = fy * fine.width + x * finest + finest / 2;
                const to = y * out.width + x;
                out.depth[to] = fine.depth[from];
                out.normal[to] = fine.normal[from];
                out.albedo[to] = fine.albedo[from];
                out.id[to] = fine.id[from];
                if (out.tags.len > 0) out.tags[to] = fine.tags[from];
                if (out.bumps.len > 0) out.bumps[to] = fine.bumps[from];
                if (parts) |of| of[to] = fine.parts.?.of[from];
            }
        }
        if (parts) |of| {
            out.parts = fine.parts;
            gpa.free(out.parts.?.of);
            out.parts.?.of = of;
            fine.parts = null;
        }
        fine.deinit(gpa);
        return out;
    }
};

/// Gives each pixel of `rgba` that shows the nearest of `colors`, but for
/// those of the colour `ground`.
pub fn hold(rgba: []u8, colors: []const Rgb, ground: ?Rgb) void {
    if (colors.len == 0) return;
    var last: ?struct { Rgb, Rgb } = null;
    for (0..rgba.len / 4) |i| {
        const p = rgba[i * 4 ..][0..4];
        if (p[3] == 0) continue;
        const rgb: Rgb = p[0..3].*;
        if (ground) |paper| {
            if (std.mem.eql(u8, &rgb, &paper)) continue;
        }
        if (last == null or !std.mem.eql(u8, &last.?[0], &rgb)) last = .{ rgb, nearest(colors, rgb) };
        p[0..3].* = last.?[1];
    }
}

fn nearest(colors: []const Rgb, rgb: Rgb) Rgb {
    const wanted = oklab(rgb);
    var best = colors[0];
    var least = std.math.inf(f32);
    for (colors) |one| {
        const lab = oklab(one);
        // A shade of a colour goes to that colour rather than to another
        // one as dark: lightness counts for less than hue.
        const far = 0.5 * square(lab[0] - wanted[0]) + square(lab[1] - wanted[1]) + square(lab[2] - wanted[2]);
        if (far < least) {
            least = far;
            best = one;
        }
    }
    return best;
}

fn square(v: f32) f32 {
    return v * v;
}

/// `rgb` in Oklab, where equal steps look equal (Björn Ottosson, 2020).
fn oklab(rgb: Rgb) [3]f32 {
    var linear: [3]f32 = undefined;
    for (&linear, rgb) |*to, v| {
        const c = @as(f32, @floatFromInt(v)) / 255;
        to.* = if (c <= 0.04045) c / 12.92 else std.math.pow(f32, (c + 0.055) / 1.055, 2.4);
    }
    const r, const g, const b = linear;
    const l = std.math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    const m = std.math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    const s = std.math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    return .{
        0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
        1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
        0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    };
}

const testing = std.testing;

test "the squares of the pixel look, its own and as many as asked for" {
    const own: Grid = .init(805, 600, null, 1);
    try testing.expectEqual([2]u32{ 161, 120 }, [2]u32{ own.columns, own.rows });
    try testing.expectEqual(@as(f32, 5), own.wide);
    try testing.expectEqual([2]usize{ 161, 120 }, own.drawn());
    const loose: Grid = .init(803, 600, null, 1);
    try testing.expectEqual(@as(u32, 160), loose.columns);
    try testing.expectEqual([2]usize{ 161, 120 }, loose.drawn());
    try testing.expectEqual(@as(usize, 159), loose.at(802, 0));

    const asked: Grid = .init(800, 600, 60, 1);
    try testing.expectEqual([2]u32{ 60, 45 }, [2]u32{ asked.columns, asked.rows });
    // Every square is somewhere in the picture.
    var seen: [60]bool = @splat(false);
    for (0..800) |x| seen[asked.at(x, 0)] = true;
    for (seen) |one| try testing.expect(one);
    // Twice as wide as high: twice the rows.
    const flat: Grid = .init(800, 600, 60, 2);
    try testing.expectEqual(@as(u32, 90), flat.rows);
    try testing.expectEqual(@as(u32, 2), flat.finer());
    try testing.expectEqual(@as(u32, 23), Grid.init(800, 600, 60, 0.5).rows);
    // Never smaller than a pixel.
    try testing.expectEqual(@as(u32, 20), Grid.init(20, 10, 60, 1).columns);
}

test "colours are held to a list, a shade to its own hue and the paper left" {
    const red: Rgb = .{ 0xd3, 0x14, 0x2a };
    const green: Rgb = .{ 0x1d, 0x6d, 0x3b };
    var pixels = [_]u8{ 120, 12, 24, 255, 60, 170, 90, 255, 255, 255, 255, 255, 1, 2, 3, 0 };
    hold(&pixels, &.{ red, green }, .{ 255, 255, 255 });
    try testing.expectEqualSlices(u8, &(red ++ [_]u8{255} ++ green ++ [_]u8{ 255, 255, 255, 255, 255, 1, 2, 3, 0 }), &pixels);
}
