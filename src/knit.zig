//! The `knit` look: a picture of few colours worked in stocking stitch, as on
//! a jumper.
//!
//! Definitions, across in stitches and down in rows, a row being 0.8 as high
//! as a stitch is wide:
//! - A stitch is one colour: that of most of the samples in its cell, of a
//!   palette of at most `yarns`. It is ground where less than 0.4 of the cell
//!   is covered.
//! - It is a V of two legs that mirror each other. A leg runs from 0.085
//!   beside the middle and 1.36 rows down to 0.285 beside it and 0.10 rows
//!   above the cell, about 0.235 wide to either side, with round ends.
//! - The height across a leg is 0.8 sqrt(1 - c^2) and rises by 0.55 from foot
//!   to top, so that a foot lies under the stitch below; the highest of the
//!   legs of a cell's own row and the two beside it shows.
//! - The light comes from the left. The yarn is of two plies, its fibres and
//!   the size and place of each stitch vary by a hash of its row and column:
//!   the knitting is the same in every frame of a movie, and only the colours
//!   of the stitches change.

const std = @import("std");
const biscuit = @import("biscuit.zig");
const pixel_look = @import("pixel_look.zig");
const style = @import("style.zig");

const Allocator = std.mem.Allocator;
const rough = biscuit.rough;

/// The colours a picture is knitted in, but for the ground.
pub const yarns = 16;
/// How many times wider a stitch is than high.
pub const aspect: f32 = 1.25;
/// The stitches across a picture.
const usual_columns = 96;
/// How much of a cell what is drawn has to cover.
const least: f32 = 0.4;

/// The stitches of a picture: `columns` across if they are given, and as wide
/// beside their height as asked for, 1 being the look's own.
pub fn gridOf(width: u32, height: u32, columns: ?u32, asked: f32) pixel_look.Grid {
    return .init(width, height, columns orelse std.math.clamp(width / 5, 1, usual_columns), if (asked == 1) aspect else asked);
}

/// The colour of each stitch: what most of its `ss` by `ss` samples of `rgba`
/// show, or nothing. The caller owns the result, RGBA for each.
pub fn majority(gpa: Allocator, rgba: []const u8, columns: usize, rows: usize, ss: usize) Allocator.Error![]u8 {
    const out = try gpa.alloc(u8, columns * rows * 4);
    const most = 16;
    std.debug.assert(ss <= 4);
    for (0..rows) |y| {
        for (0..columns) |x| {
            var seen: [most][4]u8 = undefined;
            var counts: [most]u32 = @splat(0);
            var kinds: usize = 0;
            var covered: u32 = 0;
            for (0..ss) |dy| {
                for (0..ss) |dx| {
                    const p = rgba[((y * ss + dy) * columns * ss + x * ss + dx) * 4 ..][0..4];
                    if (p[3] == 0) continue;
                    covered += 1;
                    const which = for (seen[0..kinds], 0..) |*one, k| {
                        if (std.mem.eql(u8, one, p)) break k;
                    } else new: {
                        seen[kinds] = p.*;
                        kinds += 1;
                        break :new kinds - 1;
                    };
                    counts[which] += 1;
                }
            }
            const o = out[(y * columns + x) * 4 ..][0..4];
            o.* = .{ 0, 0, 0, 0 };
            if (@as(f32, @floatFromInt(covered)) < least * @as(f32, @floatFromInt(ss * ss))) continue;
            o.* = seen[std.mem.indexOfMax(u32, counts[0..kinds])];
        }
    }
    return out;
}

/// The knitting of `stitches`, as `majority` gives them, at the size of the
/// picture: on `ground`, or on nothing. The caller owns it.
pub fn work(gpa: Allocator, grid: pixel_look.Grid, stitches: []const u8, ground: ?style.Rgb) Allocator.Error![]u8 {
    const width: usize = grid.picture[0];
    const height: usize = grid.picture[1];
    const out = try gpa.alloc(u8, width * height * 4);
    const fine = 3;
    for (0..height) |py| {
        for (0..width) |px| {
            var sum: [3]f32 = .{ 0, 0, 0 };
            var alpha: f32 = 0;
            for (0..fine * fine) |k| {
                const x = (@as(f32, @floatFromInt(px)) + (@as(f32, @floatFromInt(k % fine)) + 0.5) / fine) / grid.wide;
                const y = (@as(f32, @floatFromInt(py)) + (@as(f32, @floatFromInt(k / fine)) + 0.5) / fine) / grid.high;
                const yarn = at(x, y, grid.wide / grid.high);
                const column = std.math.clamp(yarn.column, 0, @as(i32, @intCast(grid.columns - 1)));
                const row = std.math.clamp(yarn.row, 0, @as(i32, @intCast(grid.rows - 1)));
                const given = stitches[(@as(usize, @intCast(row)) * grid.columns + @as(usize, @intCast(column))) * 4 ..][0..4];
                const rgb: style.Rgb = if (given[3] > 0) given[0..3].* else ground orelse continue;
                alpha += 1;
                for (&sum, biscuit.linear(rgb)) |*s, v| s.* += v * yarn.light;
            }
            const o = out[(py * width + px) * 4 ..][0..4];
            for (0..3) |c| o[c] = biscuit.byte(if (alpha > 0) biscuit.coded(sum[c] / alpha) else 0);
            o[3] = biscuit.byte(alpha / (fine * fine));
        }
    }
    return out;
}

const Yarn = struct { column: i32, row: i32, light: f32 };

/// The stitch seen at (`x`, `y`), in stitches and rows, and how light it is
/// there. `shape` is how many times wider than high a stitch is.
fn at(x_given: f32, y_given: f32, shape: f32) Yarn {
    // Cloth is never quite even.
    const x = x_given + 0.14 * rough(x_given, y_given, 5, 21);
    const y = y_given + 0.14 * rough(x_given, y_given, 5, 22);
    const column = @floor(x);
    const row = @floor(y);
    const down = 1 / shape;
    var best: f32 = -9;
    var found: Yarn = .{ .column = @intFromFloat(column), .row = @intFromFloat(row), .light = 0.40 };
    var across: f32 = 0;
    var along: f32 = 0;
    var side: f32 = 1;
    for ([_]f32{ -1, 0, 1 }) |dr| {
        const own: i32 = @intFromFloat(row + dr);
        const h = [3]f32{ hashed(found.column, own, 1), hashed(found.column, own, 2), hashed(found.column, own, 3) };
        for ([_]f32{ -1, 1 }) |s| {
            // From the foot of the leg, in widths of a stitch.
            const top: [2]f32 = .{ 0.285 + 0.03 * h[1], -0.10 + 0.08 * h[0] };
            const d: [2]f32 = .{ top[0] - 0.085, (top[1] - 1.36) * down };
            const p: [2]f32 = .{ (x - column - 0.5) * s - 0.085, (y - row - dr - 1.36) * down };
            const long = d[0] * d[0] + d[1] * d[1];
            const t = (p[0] * d[0] + p[1] * d[1]) / long;
            if (t <= 0 or t >= 1) continue;
            const off = (p[1] * d[0] - p[0] * d[1]) / @sqrt(long);
            const wide = (0.235 + 0.03 * h[2]) * @sqrt(@max(1 - std.math.pow(f32, @abs(2 * t - 1.02), 4.2), 0)) + 1e-4;
            const c = (off - 0.035 * @sin(std.math.pi * t)) / wide;
            if (@abs(c) >= 1) continue;
            const z = 0.8 * @sqrt(1 - c * c) + 0.55 * t;
            if (z <= best) continue;
            best = z;
            found.row = own;
            across = c;
            along = t;
            side = s;
        }
    }
    if (best > -9) {
        const h = [2]f32{ hashed(found.column, found.row, 1), hashed(found.column, found.row, 2) };
        const nz = @sqrt(1 - across * across * 0.92);
        const ply = @sin((along * 7.2 + across * 0.85) * 2 * std.math.pi * 0.62 + (h[0] + 0.5) * 6.28);
        const fibre = rough(along * 12 + (h[1] + 0.5) * 90, (across + 2) * 14 + (h[0] + 0.5) * 90, 1, 23);
        found.light = 0.70 + 0.46 * nz - 0.20 * across * side + 0.10 * ply * nz + 0.10 * fibre;
        found.light *= 0.80 + 0.26 * along;
    }
    found.light *= 1 + 0.08 * hashed(found.column, found.row, 3);
    return found;
}

/// From -0.5 to 0.5.
fn hashed(column: i32, row: i32, seed: u32) f32 {
    return 0.5 * biscuit.hashed(@bitCast(column), @bitCast(row), seed);
}

test "a stitch takes the colour of most of its cell, or none" {
    const gpa = std.testing.allocator;
    const a = [4]u8{ 200, 0, 0, 255 };
    const b = [4]u8{ 0, 200, 0, 255 };
    const o = [4]u8{ 0, 0, 0, 0 };
    // Two cells of two by two.
    const rgba = a ++ b ++ o ++ o ++ b ++ b ++ o ++ a;
    const got = try majority(gpa, &rgba, 2, 1, 2);
    defer gpa.free(got);
    try std.testing.expectEqualSlices(u8, &(b ++ o), got);
}

test "every point of the cloth is of a stitch beside it" {
    for (0..60) |i| {
        for (0..60) |j| {
            const x = 3 + 0.05 * @as(f32, @floatFromInt(i));
            const y = 3 + 0.05 * @as(f32, @floatFromInt(j));
            const yarn = at(x, y, aspect);
            try std.testing.expect(@abs(@as(f32, @floatFromInt(yarn.column)) + 0.5 - x) < 0.7 and @abs(@as(f32, @floatFromInt(yarn.row)) + 0.5 - y) < 1.7);
            try std.testing.expect(yarn.light > 0.35 and yarn.light < 1.6);
        }
    }
}
