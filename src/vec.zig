//! Three-component vector helpers. Coordinates are Angstroms in `f32`, which
//! is more precision than a deposited coordinate carries.

const std = @import("std");

pub const Vec3 = [3]f32;

/// Whether `p` can be where an atom is: numbers, and within a million
/// Angstroms of the origin. A file can say `nan`, `inf` or `1e39`.
pub fn sane(p: Vec3) bool {
    for (p) |v| if (!(@abs(v) <= 1e6)) return false;
    return true;
}

/// The grid cell a coordinate falls in, for a value any float may hold.
pub fn cell(v: f32) i32 {
    const at = @floor(v);
    if (!(at > -2e9 and at < 2e9)) return 0;
    return @intFromFloat(at);
}

pub fn add(a: Vec3, b: Vec3) Vec3 {
    return .{ a[0] + b[0], a[1] + b[1], a[2] + b[2] };
}

pub fn sub(a: Vec3, b: Vec3) Vec3 {
    return .{ a[0] - b[0], a[1] - b[1], a[2] - b[2] };
}

pub fn scale(a: Vec3, s: f32) Vec3 {
    return .{ a[0] * s, a[1] * s, a[2] * s };
}

pub fn dot(a: Vec3, b: Vec3) f32 {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

pub fn cross(a: Vec3, b: Vec3) Vec3 {
    return .{
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    };
}

pub fn length(a: Vec3) f32 {
    return @sqrt(dot(a, a));
}

pub fn distance(a: Vec3, b: Vec3) f32 {
    return length(sub(a, b));
}

/// Returns `fallback` for a vector too short to have a direction.
pub fn normalizeOr(a: Vec3, fallback: Vec3) Vec3 {
    const len = length(a);
    if (!(len > 1e-6)) return fallback;
    return scale(a, 1.0 / len);
}

pub fn lerp(a: Vec3, b: Vec3, t: f32) Vec3 {
    return add(scale(a, 1.0 - t), scale(b, t));
}

/// Row-major 3x3 matrix; `apply` treats the rows as the new basis vectors.
pub const Mat3 = [3]Vec3;

pub const identity: Mat3 = .{ .{ 1, 0, 0 }, .{ 0, 1, 0 }, .{ 0, 0, 1 } };

/// `a` after `b`.
pub fn product(a: Mat3, b: Mat3) Mat3 {
    var out: Mat3 = undefined;
    for (0..3) |i| {
        for (0..3) |j| out[i][j] = a[i][0] * b[0][j] + a[i][1] * b[1][j] + a[i][2] * b[2][j];
    }
    return out;
}

pub fn apply(m: Mat3, v: Vec3) Vec3 {
    return .{ dot(m[0], v), dot(m[1], v), dot(m[2], v) };
}

test "cross is right-handed" {
    const z = cross(.{ 1, 0, 0 }, .{ 0, 1, 0 });
    try std.testing.expectEqual(@as(f32, 1), z[2]);
}
