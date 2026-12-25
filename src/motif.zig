//! The motifs of the look `wagara`: patterns of Japanese textiles, one for
//! each chain, which tell chains apart where colour does not.
//!
//! Definitions:
//! - A motif is a function of a point on the cloth, in periods, that says how
//!   far inside its figure the point is, in periods: over 0 in the figure,
//!   under it on the ground.
//! - The cloth is draped: a point of it lies where the picture has it, moved
//!   with the depth, so that the pattern draws together on a slope.

const std = @import("std");
const raster = @import("raster.zig");
const paint = @import("paint.zig");

const Target = raster.Target;

/// In the order chains are given them: those told apart best come first.
pub const Motif = enum {
    /// Waves of the sea: scales of rings.
    seigaiha,
    /// Checks.
    ichimatsu,
    /// Hemp leaves: stars of six leaves.
    asanoha,
    /// A fawn's spots: rings in rows.
    kanoko,
    /// Arrow feathers: columns of chevrons.
    yagasuri,
    /// Seven treasures: circles that overlap in petals.
    shippo,
    /// Fish scales: rows of triangles.
    uroko,
    /// Tortoise shell: hexagons in hexagons.
    kikko,

    pub const count = std.enums.values(Motif).len;

    /// That of a class of chain (`raster.Target.tags`); `null` for none.
    pub fn ofTag(tag: u8) ?Motif {
        const class = tag & ~raster.fine_tag;
        return if (class == 0 or class > count) null else @fromBackingInt(@intCast(class - 1));
    }

    /// The class of the chain that is `rank`th.
    pub fn tagOf(rank: usize) u8 {
        return @intCast(rank % count + 1);
    }

    /// Its period as a share of the usual one: fine figures are larger.
    pub fn size(self: Motif) f32 {
        return switch (self) {
            .seigaiha => 1.35,
            .asanoha, .kikko => 1.15,
            .kanoko => 0.9,
            else => 1,
        };
    }

    /// How far inside the figure (`x`, `y`) is, `y` down.
    pub fn inside(self: Motif, x: f32, y: f32) f32 {
        return switch (self) {
            .seigaiha => {
                // Of the scales that cover a point the lowest is on top.
                const row = @floor((y + 0.5) / 0.25);
                var k: f32 = 0;
                while (k < 5) : (k += 1) {
                    const at = row - k;
                    const shift: f32 = if (@mod(at, 2) == 0) 0 else 0.5;
                    const across = x - shift - @round(x - shift);
                    const away = std.math.hypot(across, y - at * 0.25);
                    if (away > 0.5 or y > at * 0.25) continue;
                    var most: f32 = -1;
                    for ([_]f32{ 0.44, 0.29, 0.14 }) |ring| most = @max(most, 0.042 - @abs(away - ring));
                    return most;
                }
                return -0.05;
            },
            .ichimatsu => {
                const u = tent(x);
                const v = tent(y);
                return if ((u > 0) == (v > 0)) @min(@abs(u), @abs(v)) else -@min(@abs(u), @abs(v));
            },
            .asanoha => {
                // The triangles of a lattice, each joined from its middle to
                // its corners.
                const high = 0.5 * @sqrt(3.0);
                const b = y / high;
                const a = x - 0.5 * b;
                const u = a - @floor(a);
                const v = b - @floor(b);
                const upper = u + v > 1;
                // Barycentric in the triangle.
                const p = if (upper) 1 - u else u;
                const q = if (upper) 1 - v else v;
                const r = 1 - p - q;
                const side = high * @min(p, q, r);
                // The lines from the middle lie where the two smallest are
                // alike.
                const low = @min(p, q, r);
                const top = @max(p, q, r);
                const mid = 1 - low - top;
                return 0.030 - @min(side, (mid - low) * 0.5);
            },
            .kanoko => {
                const row = @round(y / 0.5);
                const shift: f32 = if (@mod(row, 2) == 0) 0 else 0.5;
                const across = x - shift - @round(x - shift);
                const away = std.math.hypot(across, y - 0.5 * row);
                return @min(0.24 - away, away - 0.085);
            },
            .yagasuri => {
                const u = x / 0.5;
                const column = @floor(u);
                const across = @abs(u - column - 0.5);
                const shift: f32 = if (@mod(column, 2) == 0) 0 else 0.5;
                const run = y - 0.7 * across + shift;
                // The shaft between the two sides of a feather stays clear.
                return @min(0.8 * tent(run), 0.5 * (0.5 - across) - 0.012, 0.5 * across - 0.012);
            },
            .shippo => {
                var first: f32 = -1;
                var second: f32 = -1;
                const cx = @round(x);
                const cy = @round(y);
                for ([_]f32{ -1, 0, 1 }) |i| for ([_]f32{ -1, 0, 1 }) |j| {
                    const within = std.math.sqrt1_2 - std.math.hypot(x - cx - i, y - cy - j);
                    if (within > first) {
                        second = first;
                        first = within;
                    } else second = @max(second, within);
                };
                return second - 0.02;
            },
            .uroko => {
                const high = 0.5;
                const row = @floor(y / high);
                const v = y / high - row;
                const shift: f32 = if (@mod(row, 2) == 0) 0 else 0.25;
                const u = (x - shift) / 0.5;
                const across = @abs(u - @floor(u) - 0.5);
                // A triangle that stands on the foot of its row.
                return @min(0.42 * (v - 2 * across) * 0.5, (1 - v) * high);
            },
            .kikko => {
                const away = hexagon(x, y);
                return @max(0.036 - away, @min(away - 0.13, 0.215 - away) - 0.012);
            },
        };
    }

    /// Up and down between -0.25 and 0.25 once a period.
    fn tent(x: f32) f32 {
        return 0.25 - @abs(x - @floor(x) - 0.5);
    }

    /// How far a point is from the edge of the hexagon it is in, one of
    /// those whose middles are a period apart.
    fn hexagon(x: f32, y: f32) f32 {
        const high = 0.5 * @sqrt(3.0);
        var first: f32 = 9;
        var second: f32 = 9;
        const row = @round(y / high);
        for ([_]f32{ -1, 0, 1 }) |j| {
            const at = row + j;
            const shift: f32 = if (@mod(at, 2) == 0) 0 else 0.5;
            const column = @round(x - shift);
            for ([_]f32{ -1, 0, 1 }) |i| {
                const away = std.math.hypot(x - shift - column - i, y - at * high);
                if (away < first) {
                    second = first;
                    first = away;
                } else second = @min(second, away);
            }
        }
        // Half a period from middle to edge.
        return (second * second - first * first) * 0.5;
    }
};

/// The cloth of a picture.
pub const Cloth = struct {
    target: *const Target,
    /// A period, in samples.
    period: f32,
    /// How far the cloth moves with the depth, in samples across and down to
    /// an angstrom.
    drape: [2]f32,

    /// A period as a share of the picture's width.
    const share = 0.034;

    pub fn of(target: *const Target, options: paint.Options) Cloth {
        const width: f32 = @floatFromInt(target.width);
        return .{ .target = target, .period = @max(share * width, 4) * std.math.clamp(options.hatch_scale, 0.2, 5), .drape = .{ 0.30 * target.scale, 0.45 * target.scale } };
    }

    /// How far inside its figure sample `i`, at (`x`, `y`), is, in samples;
    /// far outside where the chain there has no motif.
    pub fn inside(self: *const Cloth, i: usize, x: f32, y: f32) f32 {
        const none = -self.period;
        if (self.target.tags.len == 0) return none;
        const motif = Motif.ofTag(self.target.tags[i]) orelse return none;
        const depth = self.target.depth[i];
        const period = self.period * motif.size();
        return period * motif.inside((x + self.drape[0] * depth) / period, (y + self.drape[1] * depth) / period);
    }
};

test "every motif has figure and ground, and repeats" {
    for (std.enums.values(Motif)) |motif| {
        var figure: usize = 0;
        const n = 64;
        for (0..n) |j| for (0..n) |i| {
            const x = (@as(f32, @floatFromInt(i)) + 0.5) / n;
            const y = (@as(f32, @floatFromInt(j)) + 0.5) / n;
            const here = motif.inside(x, y) > 0;
            if (here) figure += 1;
            try std.testing.expectEqual(here, motif.inside(x + 1, y) > 0);
        };
        const share = @as(f32, @floatFromInt(figure)) / (n * n);
        errdefer std.debug.print("{t}: {d}\n", .{ motif, share });
        try std.testing.expect(share > 0.15 and share < 0.75);
    }
}

test "the chains take the motifs in turn, and atoms drawn as balls keep theirs" {
    try std.testing.expectEqual(@as(?Motif, .seigaiha), Motif.ofTag(Motif.tagOf(0)));
    try std.testing.expectEqual(@as(?Motif, .kikko), Motif.ofTag(Motif.tagOf(7)));
    try std.testing.expectEqual(@as(?Motif, .seigaiha), Motif.ofTag(Motif.tagOf(8) | raster.fine_tag));
    try std.testing.expectEqual(@as(?Motif, null), Motif.ofTag(0));
    try std.testing.expectEqual(@as(?Motif, null), Motif.ofTag(raster.fine_tag));
}
