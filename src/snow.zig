//! A second colour that has settled on what faces up in the picture: snow,
//! frost, dust, moss or gold leaf.
//!
//! Definitions: a sample whose normal is `n` (right, up, toward the reader) is
//! covered by smoothstep(0.35, 0.65, `n.y` + 0.35 `n.z` + noise), the noise
//! being up to 0.12 either way and fixed to the molecule, so that the drifts
//! turn with it; and less where the contact shadows say that it is sheltered.

const std = @import("std");
const raster = @import("raster.zig");
const orient = @import("orient.zig");

/// Where the samples of a target are in the structure's own coordinates.
pub const Place = struct {
    view: orient.View,
    /// Pixels down for one across.
    aspect: f32 = 1,

    /// The point of the structure seen at sample (`x`, `y`).
    pub fn at(self: Place, target: *const raster.Target, x: usize, y: usize) [3]f32 {
        const seen: [3]f32 = .{
            (@as(f32, @floatFromInt(x)) + 0.5 - target.origin_x) / target.scale,
            (target.origin_y * self.aspect - @as(f32, @floatFromInt(y)) - 0.5) / (target.scale * self.aspect),
            target.depth[y * target.width + x],
        };
        var out = self.view.center;
        for (self.view.rotation, seen) |row, along| {
            for (&out, row) |*c, r| c.* += r * along;
        }
        return out;
    }
};

/// How far a drift is as wide as high, in Angstroms.
const drift: f32 = 5;

/// How much of a sample is covered, 0 to 1.
pub fn cover(normal: [3]f32, point: [3]f32, occlusion: f32) f32 {
    const rough = 0.7 * noise(point, drift) + 0.3 * noise(point, drift / 2.6);
    const settled = rise(0.35, 0.65, normal[1] + 0.35 * normal[2] + 0.24 * (rough - 0.5));
    return settled * (1 - rise(0.18, 0.50, occlusion));
}

fn rise(lo: f32, hi: f32, x: f32) f32 {
    const t = std.math.clamp((x - lo) / (hi - lo), 0, 1);
    return t * t * (3 - 2 * t);
}

/// Smooth noise from 0 to 1 whose features are `size` wide.
pub fn noise(point: [3]f32, size: f32) f32 {
    var corner: [3]i32 = undefined;
    var part: [3]f32 = undefined;
    for (point, &corner, &part) |p, *c, *t| {
        // Far from the origin, or not a number, there is no detail left.
        const q = std.math.clamp(p / size, -1e6, 1e6);
        const whole = @floor(q);
        c.* = @intFromFloat(whole);
        t.* = rise(0, 1, q - whole);
    }
    var sum: f32 = 0;
    for (0..8) |k| {
        var share: f32 = 1;
        var at: [3]i32 = corner;
        for (0..3) |axis| {
            const far = k >> @intCast(axis) & 1 == 1;
            if (far) at[axis] += 1;
            share *= if (far) part[axis] else 1 - part[axis];
        }
        sum += share * hashed(at);
    }
    return sum;
}

fn hashed(at: [3]i32) f32 {
    var h: u32 = 0x9e3779b9;
    for (at) |c| {
        h ^= @bitCast(c);
        h *%= 0x85ebca6b;
        h ^= h >> 15;
        h *%= 0xc2b2ae35;
        h ^= h >> 13;
    }
    return @as(f32, @floatFromInt(h >> 8)) / (1 << 24);
}

test "what faces up is covered, and what faces down or is sheltered is not" {
    const here: [3]f32 = .{ 1, 2, 3 };
    try std.testing.expect(cover(.{ 0, 1, 0 }, here, 0) > 0.99);
    try std.testing.expectEqual(@as(f32, 0), cover(.{ 0, -1, 0 }, here, 0));
    try std.testing.expectEqual(@as(f32, 0), cover(.{ 0, 0, 1 }, here, 1));
    try std.testing.expectEqual(@as(f32, 0), cover(.{ 0, 1, 0 }, here, 0.6));
}

test "the noise is smooth and stays within its bounds" {
    var last = noise(.{ -7, 0.3, 2 }, 5);
    for (0..400) |i| {
        const now = noise(.{ -7 + 0.05 * @as(f32, @floatFromInt(i + 1)), 0.3, 2 }, 5);
        try std.testing.expect(now >= 0 and now <= 1 and @abs(now - last) < 0.03);
        last = now;
    }
}
