//! What the looks of a material share: the form of a body without its bumps,
//! and the ramps of colour of the metals.
//!
//! Definitions:
//! - The smooth normal of a sample is the mean of the normals around it on the
//!   same body, by a recursive filter that runs along rows and columns and
//!   stops where another body starts, or where the depth jumps by more than
//!   `jump` Angstroms. Its reach is that of a Gaussian. In a target that
//!   tells molecular surfaces from the rest (`raster.Target.bumps`) it stops
//!   between the two.
//! - The tone of a metal is its shade times what it mirrors: a studio with a
//!   broad soft light where the light is, a strip at the far side, a dark
//!   horizon and a warm floor. The tone is looked up in the ramp of the metal.

const std = @import("std");
const raster = @import("raster.zig");
const style = @import("style.zig");

const Allocator = std.mem.Allocator;
const Vec = [3]f32;

/// How large a step in depth parts two bodies, in Angstroms.
const jump: f32 = 3;

/// The smooth normals of `target`, over about `reach` Angstroms, in `passes`
/// passes. Each pass leaves a step between two columns of samples of which
/// one runs on into another body and the other does not; those after it even
/// that out, each over half the length of the one before. The caller owns
/// the normals; those of the background are not of use.
pub fn smooth(gpa: Allocator, target: *const raster.Target, reach: f32, passes: u32) Allocator.Error![]Vec {
    const out = try gpa.dupe(Vec, target.normal);
    errdefer gpa.free(out);
    const sigma = @max(reach * target.scale, 0.5);
    for (0..passes) |pass| {
        // Each pass a half of the one before; together of the variance asked for.
        const part = sigma * @sqrt(3.0) * std.math.pow(f32, 2, @floatFromInt(passes - 1 - pass)) / @sqrt(std.math.pow(f32, 4, @floatFromInt(passes)) - 1);
        const keep = @exp(-@sqrt(2.0) / part);
        for (0..target.height) |y| run(target, out, y * target.width, keep);
        // Down and up all columns at once, a row at a time.
        for (1..target.height) |y| fromRow(target, out, (y - 1) * target.width, y * target.width, keep);
        var y = target.height - 1;
        while (y > 0) : (y -= 1) fromRow(target, out, y * target.width, (y - 1) * target.width, keep);
    }
    for (out) |*n| {
        const len = @sqrt(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]);
        if (len > 1e-6) n.* = .{ n[0] / len, n[1] / len, n[2] / len };
    }
    return out;
}

/// Forth and back along the row that starts at `start`.
fn run(target: *const raster.Target, out: []Vec, start: usize, keep: f32) void {
    var i = start;
    for (1..target.width) |_| {
        const next = i + 1;
        if (joined(target, i, next)) mix(&out[next], out[i], keep);
        i = next;
    }
    for (1..target.width) |_| {
        const next = i - 1;
        if (joined(target, i, next)) mix(&out[next], out[i], keep);
        i = next;
    }
}

/// From each sample of the row that starts at `from` to the one of the same
/// column in the row that starts at `to`.
fn fromRow(target: *const raster.Target, out: []Vec, from: usize, to: usize, keep: f32) void {
    for (from..from + target.width, to..) |i, next| {
        if (joined(target, i, next)) mix(&out[next], out[i], keep);
    }
}

fn mix(to: *Vec, from: Vec, keep: f32) void {
    for (to, from) |*a, b| a.* += (b - a.*) * keep;
}

fn joined(target: *const raster.Target, a: usize, b: usize) bool {
    return target.id[a] != raster.background and target.id[b] != raster.background and
        (target.bumps.len == 0 or target.bumps[a] == target.bumps[b]) and
        @abs(target.depth[a] - target.depth[b]) < jump;
}

/// What a body may be cast in.
pub const Metal = enum {
    gold,
    silver,
    copper,
    bronze,

    const Stop = struct { f32, Vec };

    fn ramp(self: Metal) []const Stop {
        return switch (self) {
            .gold => &.{ .{ 0, .{ 0x1a, 0x08, 0x04 } }, .{ 0.16, .{ 0x4e, 0x1e, 0x08 } }, .{ 0.32, .{ 0x92, 0x4c, 0x0e } }, .{ 0.50, .{ 0xd0, 0x88, 0x1e } }, .{ 0.68, .{ 0xf4, 0xbe, 0x46 } }, .{ 0.84, .{ 0xff, 0xd8, 0x70 } }, .{ 0.95, .{ 0xff, 0xe4, 0x91 } }, .{ 1, .{ 0xff, 0xf0, 0xb6 } } },
            .silver => &.{ .{ 0, .{ 0x0c, 0x0e, 0x14 } }, .{ 0.16, .{ 0x2c, 0x31, 0x3c } }, .{ 0.32, .{ 0x58, 0x60, 0x6e } }, .{ 0.50, .{ 0x8e, 0x97, 0xa5 } }, .{ 0.68, .{ 0xbf, 0xc6, 0xd0 } }, .{ 0.84, .{ 0xe0, 0xe4, 0xea } }, .{ 1, .{ 0xfc, 0xfd, 0xff } } },
            .copper => &.{ .{ 0, .{ 0x18, 0x06, 0x05 } }, .{ 0.16, .{ 0x4a, 0x15, 0x0d } }, .{ 0.32, .{ 0x87, 0x33, 0x1c } }, .{ 0.50, .{ 0xbf, 0x5d, 0x36 } }, .{ 0.68, .{ 0xe6, 0x8f, 0x62 } }, .{ 0.84, .{ 0xf8, 0xb9, 0x92 } }, .{ 1, .{ 0xff, 0xe4, 0xd0 } } },
            // Browner and duller than gold, green in the hollows.
            .bronze => &.{ .{ 0, .{ 0x0e, 0x10, 0x0a } }, .{ 0.16, .{ 0x2b, 0x2a, 0x18 } }, .{ 0.32, .{ 0x57, 0x42, 0x22 } }, .{ 0.50, .{ 0x7c, 0x55, 0x2a } }, .{ 0.68, .{ 0xa0, 0x70, 0x38 } }, .{ 0.84, .{ 0xc0, 0x90, 0x52 } }, .{ 1, .{ 0xe2, 0xbe, 0x82 } } },
        };
    }

    /// The colour of this metal at a tone from 0 to 1.
    pub fn at(self: Metal, tone: f32) Vec {
        const stops = self.ramp();
        for (stops[0 .. stops.len - 1], stops[1..]) |lo, hi| {
            if (tone > hi[0]) continue;
            const t = std.math.clamp((tone - lo[0]) / (hi[0] - lo[0]), 0, 1);
            var out: Vec = undefined;
            for (&out, lo[1], hi[1]) |*c, a, b| c.* = a + (b - a) * t;
            return out;
        }
        return stops[stops.len - 1][1];
    }
};

/// What a polished body mirrors where its smooth normal is `normal`, 0 to
/// about 1.2, with the light `from` there.
pub fn studio(normal: Vec, from: Vec) f32 {
    const mirrored: Vec = .{ 2 * normal[2] * normal[0], 2 * normal[2] * normal[1], 2 * normal[2] * normal[2] - 1 };
    const toward = mirrored[0] * from[0] + mirrored[1] * from[1] + mirrored[2] * from[2];
    const aside: f32 = if (from[0] > 0) -mirrored[0] else mirrored[0];
    return 0.30 + 0.62 * rise(0.25, 0.92, toward) + 0.55 * rise(0.62, 0.78, aside) * (1 - rise(0.88, 0.99, aside)) -
        0.26 * rise(-0.42, -0.22, mirrored[1]) * (1 - rise(-0.10, 0.16, mirrored[1])) +
        0.34 * rise(0.35, 0.85, -mirrored[1]);
}

fn rise(lo: f32, hi: f32, x: f32) f32 {
    const t = std.math.clamp((x - lo) / (hi - lo), 0, 1);
    return t * t * (3 - 2 * t);
}

test "a metal grows lighter with its tone" {
    for (std.enums.values(Metal)) |metal| {
        var last: f32 = -1;
        for (0..21) |i| {
            const c = metal.at(@as(f32, @floatFromInt(i)) / 20);
            const grey = 0.30 * c[0] + 0.59 * c[1] + 0.11 * c[2];
            try std.testing.expect(grey > last);
            last = grey;
        }
        try std.testing.expectEqual(metal.at(1), metal.at(3));
    }
}

test "enough passes leave no step between columns that end apart" {
    const gpa = std.testing.allocator;
    var target = try raster.Target.init(gpa, 200, 80);
    defer target.deinit(gpa);
    target.scale = 10;
    // A body that faces the reader, and below its right half one that leans.
    for (0..80) |y| for (0..200) |x| {
        if (y >= 40 and x < 100) continue;
        target.id[y * 200 + x] = 1;
        target.depth[y * 200 + x] = 0;
        target.normal[y * 200 + x] = if (y < 40) .{ 0, 0, 1 } else .{ 0.8, 0, 0.6 };
    };
    var steps: [2]f32 = undefined;
    for ([_]u32{ 3, 7 }, &steps) |passes, *step| {
        const evened = try smooth(gpa, &target, 3.5, passes);
        defer gpa.free(evened);
        // How far the slope there is from that beside it.
        const row = evened[30 * 200 ..][0..200];
        step.* = @abs((row[100][0] - row[99][0]) - 0.5 * (row[99][0] - row[98][0] + row[101][0] - row[100][0]));
    }
    try std.testing.expect(steps[0] > 0.02 and steps[1] < 0.2 * steps[0]);
}

test "the smooth normal evens out bumps and stops at a step" {
    const gpa = std.testing.allocator;
    var target = try raster.Target.init(gpa, 40, 4);
    defer target.deinit(gpa);
    for (0..160) |i| {
        const x = i % 40;
        target.id[i] = 1;
        target.depth[i] = if (x < 20) 0 else 50;
        const lean: f32 = if (x < 20) (if (x % 2 == 0) 0.6 else -0.6) else 0;
        target.normal[i] = .{ lean, 0, @sqrt(1 - lean * lean) };
    }
    const evened = try smooth(gpa, &target, 6, 3);
    defer gpa.free(evened);
    try std.testing.expect(@abs(evened[50][0]) < 0.1);
    // Past the step nothing leaned, and nothing leaks.
    try std.testing.expectEqual(@as(f32, 0), evened[20][0]);
}
