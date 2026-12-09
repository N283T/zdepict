//! Choosing the view.
//!
//! The view looks down the axis along which the structure is thinnest: the
//! principal axis of largest variance runs across the picture, the second one
//! up it, and the third one points at the reader. Principal axes have no
//! sign, so the first point is put in the upper-left half to make the result
//! deterministic for a given input.

const std = @import("std");
const vec = @import("vec.zig");

const Vec3 = vec.Vec3;
const Mat3 = vec.Mat3;

pub const View = struct {
    center: Vec3,
    /// Rows are the picture's x (right), y (up) and z (toward the reader).
    rotation: Mat3,

    pub fn apply(self: View, p: Vec3) Vec3 {
        return vec.apply(self.rotation, vec.sub(p, self.center));
    }
};

pub fn principalView(points: []const Vec3) View {
    if (points.len == 0) return .{ .center = .{ 0, 0, 0 }, .rotation = vec.identity };

    var sum: [3]f64 = .{ 0, 0, 0 };
    for (points) |p| {
        for (0..3) |k| sum[k] += p[k];
    }
    const n: f64 = @floatFromInt(points.len);
    const mean: [3]f64 = .{ sum[0] / n, sum[1] / n, sum[2] / n };

    var cov: [3][3]f64 = @splat(@splat(0));
    for (points) |p| {
        const d: [3]f64 = .{ p[0] - mean[0], p[1] - mean[1], p[2] - mean[2] };
        for (0..3) |i| {
            for (0..3) |j| cov[i][j] += d[i] * d[j];
        }
    }

    const eig = symmetricEigen(cov);
    // Order the axes by decreasing variance.
    var order: [3]usize = .{ 0, 1, 2 };
    for (0..3) |i| {
        for (i + 1..3) |j| {
            if (eig.values[order[j]] > eig.values[order[i]]) std.mem.swap(usize, &order[i], &order[j]);
        }
    }
    var x = column(eig.vectors, order[0]);
    var y = column(eig.vectors, order[1]);

    const center: Vec3 = .{ @floatCast(mean[0]), @floatCast(mean[1]), @floatCast(mean[2]) };
    const first = vec.sub(points[0], center);
    if (vec.dot(first, x) > 0) x = vec.scale(x, -1);
    if (vec.dot(first, y) < 0) y = vec.scale(y, -1);
    const z = vec.cross(x, y);
    return .{ .center = center, .rotation = .{ x, y, z } };
}

/// The axis of a rotation by a `fold`-th of a turn among the symmetries
/// of an assembly, as a unit vector, or `null` when it has none.
/// `rotations` are those of the operators that make the assembly's copies
/// (`structure.Structure.rotations`). Each is compared with the first:
/// the two differ by a symmetry, whose angle is read from its trace and
/// whose axis from its antisymmetric part, and of a point group that
/// finds every one. The first that fits, in the operators' order, is
/// taken.
pub fn symmetryAxis(rotations: []const Mat3, fold: u32) ?Vec3 {
    if (fold < 2 or rotations.len < 2) return null;
    const wanted = 2 * std.math.pi / @as(f32, @floatFromInt(fold));
    const first = rotations[0];
    for (rotations[1..]) |rotation| {
        // The rotation times the transpose of the first.
        var m: Mat3 = undefined;
        for (0..3) |i| {
            for (0..3) |j| m[i][j] = vec.dot(rotation[i], first[j]);
        }
        const cosine = std.math.clamp((m[0][0] + m[1][1] + m[2][2] - 1) / 2, -1, 1);
        if (@abs(std.math.acos(cosine) - wanted) > std.math.degreesToRadians(1.0)) continue;
        var axis: Vec3 = .{ m[2][1] - m[1][2], m[0][2] - m[2][0], m[1][0] - m[0][1] };
        if (fold == 2) {
            // A half turn has no antisymmetric part; with the identity
            // added it is twice the axis times itself.
            var k: usize = 0;
            for (1..3) |other| {
                if (m[other][other] > m[k][k]) k = other;
            }
            axis = m[k];
            axis[k] += 1;
        }
        const len = vec.length(axis);
        if (len > 1e-4) return vec.scale(axis, 1 / len);
    }
    return null;
}

/// `view` turned to look along `axis`, a unit vector, from the end of it
/// that the view is nearer to: the axis points at the reader, and what
/// ran across the picture still does as far as it can.
pub fn along(view: View, axis: Vec3) View {
    const z = if (vec.dot(axis, view.rotation[2]) < 0) vec.scale(axis, -1) else axis;
    var x = vec.sub(view.rotation[0], vec.scale(z, vec.dot(view.rotation[0], z)));
    if (vec.length(x) < 1e-3) x = vec.sub(view.rotation[1], vec.scale(z, vec.dot(view.rotation[1], z)));
    x = vec.normalizeOr(x, .{ 1, 0, 0 });
    return .{ .center = view.center, .rotation = .{ x, vec.cross(z, x), z } };
}

test "the axis of a five-fold assembly is found, and no three-fold one" {
    // A turn about `axis` (Rodrigues), after a rotation all copies share.
    const axis: Vec3 = .{ 1.0 / 3.0, 2.0 / 3.0, 2.0 / 3.0 };
    const shared: Mat3 = .{ .{ 0, 1, 0 }, .{ 0, 0, 1 }, .{ 1, 0, 0 } };
    var copies: [5]Mat3 = undefined;
    for (&copies, 0..) |*copy, step| {
        const angle = 2 * std.math.pi * @as(f32, @floatFromInt(step)) / 5;
        const c = @cos(angle);
        const s = @sin(angle);
        var turn: Mat3 = undefined;
        for (0..3) |i| {
            for (0..3) |j| turn[i][j] = (1 - c) * axis[i] * axis[j] + (if (i == j) c else 0);
        }
        turn[0][1] -= s * axis[2];
        turn[1][0] += s * axis[2];
        turn[0][2] += s * axis[1];
        turn[2][0] -= s * axis[1];
        turn[1][2] -= s * axis[0];
        turn[2][1] += s * axis[0];
        for (0..3) |i| {
            for (0..3) |j| copy[i][j] = turn[i][0] * shared[0][j] + turn[i][1] * shared[1][j] + turn[i][2] * shared[2][j];
        }
    }
    const found = symmetryAxis(&copies, 5).?;
    for (0..3) |k| try std.testing.expectApproxEqAbs(axis[k], found[k], 1e-4);
    try std.testing.expect(symmetryAxis(&copies, 3) == null);
    try std.testing.expect(symmetryAxis(&copies, 2) == null);

    const half = [_]Mat3{ vec.identity, .{ .{ -1, 0, 0 }, .{ 0, 1, 0 }, .{ 0, 0, -1 } } };
    try std.testing.expectEqual(Vec3{ 0, 1, 0 }, symmetryAxis(&half, 2).?);

    // The axis points at the reader, from the side the view was on.
    const view: View = .{ .center = .{ 0, 0, 0 }, .rotation = vec.identity };
    const turned = along(view, .{ 0, 0.6, -0.8 });
    try std.testing.expectEqual(Vec3{ 0, -0.6, 0.8 }, turned.rotation[2]);
    try std.testing.expectEqual(Vec3{ 1, 0, 0 }, turned.rotation[0]);
    try std.testing.expectApproxEqAbs(@as(f32, 1), vec.dot(vec.cross(turned.rotation[0], turned.rotation[1]), turned.rotation[2]), 1e-5);
}

fn column(m: [3][3]f64, j: usize) Vec3 {
    return vec.normalizeOr(.{ @floatCast(m[0][j]), @floatCast(m[1][j]), @floatCast(m[2][j]) }, .{ 1, 0, 0 });
}

const Eigen = struct {
    values: [3]f64,
    /// Eigenvectors are the columns.
    vectors: [3][3]f64,
};

/// Cyclic Jacobi rotations; a 3x3 symmetric matrix converges in a few sweeps.
fn symmetricEigen(input: [3][3]f64) Eigen {
    var a = input;
    var v: [3][3]f64 = .{ .{ 1, 0, 0 }, .{ 0, 1, 0 }, .{ 0, 0, 1 } };
    for (0..32) |_| {
        const off = @abs(a[0][1]) + @abs(a[0][2]) + @abs(a[1][2]);
        const diag = @abs(a[0][0]) + @abs(a[1][1]) + @abs(a[2][2]);
        if (off <= 1e-14 * diag or off == 0) break;
        for ([_][2]usize{ .{ 0, 1 }, .{ 0, 2 }, .{ 1, 2 } }) |pq| {
            const p = pq[0];
            const q = pq[1];
            if (a[p][q] == 0) continue;
            const theta = (a[q][q] - a[p][p]) / (2 * a[p][q]);
            const sign: f64 = if (theta >= 0) 1 else -1;
            const t = sign / (@abs(theta) + @sqrt(theta * theta + 1));
            const c = 1 / @sqrt(t * t + 1);
            const s = t * c;
            for (0..3) |k| {
                const akp = a[k][p];
                const akq = a[k][q];
                a[k][p] = c * akp - s * akq;
                a[k][q] = s * akp + c * akq;
            }
            for (0..3) |k| {
                const apk = a[p][k];
                const aqk = a[q][k];
                a[p][k] = c * apk - s * aqk;
                a[q][k] = s * apk + c * aqk;
            }
            for (0..3) |k| {
                const vkp = v[k][p];
                const vkq = v[k][q];
                v[k][p] = c * vkp - s * vkq;
                v[k][q] = s * vkp + c * vkq;
            }
        }
    }
    return .{ .values = .{ a[0][0], a[1][1], a[2][2] }, .vectors = v };
}

test "principalView lays the longest extent across the picture" {
    // Long in z, medium in x, thin in y.
    const points = [_]Vec3{
        .{ 0, 0, -10 }, .{ 0, 0, 10 }, .{ -3, 0, 0 }, .{ 3, 0, 0 },
        .{ 0, -1, 0 },  .{ 0, 1, 0 },
    };
    const view = principalView(&points);
    const tip = view.apply(.{ 0, 0, 10 });
    try std.testing.expectApproxEqAbs(@as(f32, 10), @abs(tip[0]), 1e-4);
    try std.testing.expectApproxEqAbs(@as(f32, 0), tip[1], 1e-4);
    const side = view.apply(.{ 3, 0, 0 });
    try std.testing.expectApproxEqAbs(@as(f32, 3), @abs(side[1]), 1e-4);
    // The first point sits on the left.
    try std.testing.expect(view.apply(points[0])[0] < 0);
    // Right-handed.
    const r = view.rotation;
    try std.testing.expectApproxEqAbs(@as(f32, 1), vec.dot(vec.cross(r[0], r[1]), r[2]), 1e-5);
}
