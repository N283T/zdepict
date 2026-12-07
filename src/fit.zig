//! Superposing one set of points on another.
//!
//! `superpose` gives the rigid motion that brings `mobile` as close to
//! `reference` as a rotation and a shift can, in the least-squares sense,
//! point i being matched with point i. It is Horn's closed form (1987): the
//! rotation is the unit quaternion that is the eigenvector, for the largest
//! eigenvalue, of a symmetric 4x4 matrix made from the covariance of the
//! two sets. Reflections cannot come out of it. With fewer than three
//! points, or points on a line, the rotation about what is left free is
//! arbitrary.

const std = @import("std");
const vec = @import("vec.zig");

const Vec3 = vec.Vec3;

pub const Motion = struct {
    rotation: vec.Mat3 = vec.identity,
    /// Centroid of the mobile points, which goes to `to`.
    from: Vec3 = .{ 0, 0, 0 },
    to: Vec3 = .{ 0, 0, 0 },

    pub fn apply(self: Motion, p: Vec3) Vec3 {
        return vec.add(vec.apply(self.rotation, vec.sub(p, self.from)), self.to);
    }
};

fn centroid(points: []const Vec3) Vec3 {
    var sum: [3]f64 = .{ 0, 0, 0 };
    for (points) |p| {
        for (0..3) |k| sum[k] += p[k];
    }
    const n: f64 = @floatFromInt(@max(points.len, 1));
    return .{ @floatCast(sum[0] / n), @floatCast(sum[1] / n), @floatCast(sum[2] / n) };
}

/// Eigenvector for the largest eigenvalue of a symmetric matrix, by Jacobi
/// rotations.
fn dominant(matrix: [4][4]f64) [4]f64 {
    var a = matrix;
    var v: [4][4]f64 = @splat(@splat(0));
    for (0..4) |i| v[i][i] = 1;
    for (0..64) |_| {
        var off: f64 = 0;
        for (0..4) |i| {
            for (i + 1..4) |j| off += a[i][j] * a[i][j];
        }
        if (off < 1e-22) break;
        for (0..4) |p| {
            for (p + 1..4) |q| {
                if (@abs(a[p][q]) < 1e-300) continue;
                const theta = (a[q][q] - a[p][p]) / (2 * a[p][q]);
                const t = std.math.sign(theta) / (@abs(theta) + @sqrt(theta * theta + 1));
                const t_fixed = if (theta == 0) 1 else t;
                const c = 1 / @sqrt(t_fixed * t_fixed + 1);
                const s = t_fixed * c;
                for (0..4) |k| {
                    const akp = a[k][p];
                    const akq = a[k][q];
                    a[k][p] = c * akp - s * akq;
                    a[k][q] = s * akp + c * akq;
                }
                for (0..4) |k| {
                    const apk = a[p][k];
                    const aqk = a[q][k];
                    a[p][k] = c * apk - s * aqk;
                    a[q][k] = s * apk + c * aqk;
                }
                for (0..4) |k| {
                    const vkp = v[k][p];
                    const vkq = v[k][q];
                    v[k][p] = c * vkp - s * vkq;
                    v[k][q] = s * vkp + c * vkq;
                }
            }
        }
    }
    var best: usize = 0;
    for (1..4) |i| {
        if (a[i][i] > a[best][best]) best = i;
    }
    return .{ v[0][best], v[1][best], v[2][best], v[3][best] };
}

pub fn superpose(reference: []const Vec3, mobile: []const Vec3) Motion {
    const n = @min(reference.len, mobile.len);
    if (n == 0) return .{};
    const to = centroid(reference[0..n]);
    const from = centroid(mobile[0..n]);
    // s[a][b]: sum over points of mobile's a times reference's b.
    var s: [3][3]f64 = @splat(@splat(0));
    for (reference[0..n], mobile[0..n]) |r, m| {
        for (0..3) |a| {
            for (0..3) |b| s[a][b] += @as(f64, m[a] - from[a]) * @as(f64, r[b] - to[b]);
        }
    }
    const q = dominant(.{
        .{ s[0][0] + s[1][1] + s[2][2], s[1][2] - s[2][1], s[2][0] - s[0][2], s[0][1] - s[1][0] },
        .{ s[1][2] - s[2][1], s[0][0] - s[1][1] - s[2][2], s[0][1] + s[1][0], s[2][0] + s[0][2] },
        .{ s[2][0] - s[0][2], s[0][1] + s[1][0], -s[0][0] + s[1][1] - s[2][2], s[1][2] + s[2][1] },
        .{ s[0][1] - s[1][0], s[2][0] + s[0][2], s[1][2] + s[2][1], -s[0][0] - s[1][1] + s[2][2] },
    });
    const w = q[0];
    const x = q[1];
    const y = q[2];
    const z = q[3];
    const rotation: vec.Mat3 = .{
        .{ @floatCast(w * w + x * x - y * y - z * z), @floatCast(2 * (x * y - w * z)), @floatCast(2 * (x * z + w * y)) },
        .{ @floatCast(2 * (x * y + w * z)), @floatCast(w * w - x * x + y * y - z * z), @floatCast(2 * (y * z - w * x)) },
        .{ @floatCast(2 * (x * z - w * y)), @floatCast(2 * (y * z + w * x)), @floatCast(w * w - x * x - y * y + z * z) },
    };
    return .{ .rotation = rotation, .from = from, .to = to };
}

test "superpose recovers a rotation and a shift" {
    const reference = [_]Vec3{ .{ 0, 0, 0 }, .{ 3, 0, 0 }, .{ 0, 2, 0 }, .{ 0, 0, 5 }, .{ 1, 1, 1 } };
    // Turn a quarter about z and move away.
    var mobile: [reference.len]Vec3 = undefined;
    for (reference, &mobile) |r, *m| m.* = .{ -r[1] + 10, r[0] - 4, r[2] + 7 };
    const motion = superpose(&reference, &mobile);
    for (reference, mobile) |r, m| {
        const back = motion.apply(m);
        for (0..3) |k| try std.testing.expectApproxEqAbs(r[k], back[k], 1e-4);
    }
    const same = superpose(&reference, &reference);
    try std.testing.expectApproxEqAbs(@as(f32, 1), same.rotation[0][0], 1e-5);
}
