//! Choosing the view.
//!
//! The view looks down the axis along which the structure is thinnest: the
//! principal axis of largest variance runs across the picture, the second one
//! up it, and the third one points at the reader. Principal axes have no
//! sign, so the first point is put in the upper-left half to make the result
//! deterministic for a given input.

const std = @import("std");
const vec = @import("vec.zig");
const fit = @import("fit.zig");
const structure = @import("structure.zig");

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
    for (rotations[1..]) |rotation| {
        if (turnAxis(relative(rotations[0], rotation), fold, 1)) |axis| return axis;
    }
    return null;
}

/// The orders of the turns there are: `found.isSet(n)` where an n-fold
/// axis was found, for n from 2 to `max_fold`.
pub const Folds = std.StaticBitSet(max_fold + 1);

/// The largest order `--along` takes.
pub const max_fold = 360;

/// Marks in `found` the order of every turn among the symmetries of an
/// assembly that `symmetryAxis` would find, by the same test.
pub fn symmetryFolds(rotations: []const Mat3, found: *Folds) void {
    if (rotations.len < 2) return;
    for (rotations[1..]) |rotation| {
        if (foldOf(relative(rotations[0], rotation), 1)) |fold| found.set(fold);
    }
}

/// `rotation` times the transpose of `first`: the turn from one to the
/// other.
fn relative(first: Mat3, rotation: Mat3) Mat3 {
    var m: Mat3 = undefined;
    for (0..3) |i| {
        for (0..3) |j| m[i][j] = vec.dot(rotation[i], first[j]);
    }
    return m;
}

/// The order of `m`, a rotation, if it turns by a whole fraction of a turn
/// (a `fold`-th) give or take `tolerance` degrees and `fold` is no more
/// than `max_fold`; else `null`.
pub fn foldOf(m: Mat3, tolerance: f32) ?u32 {
    const cosine = std.math.clamp((m[0][0] + m[1][1] + m[2][2] - 1) / 2, -1, 1);
    const angle = std.math.acos(cosine);
    if (angle < std.math.degreesToRadians(1)) return null;
    const fold = @round(2 * std.math.pi / angle);
    if (fold < 2 or fold > max_fold) return null;
    if (@abs(angle - 2 * std.math.pi / fold) > std.math.degreesToRadians(tolerance)) return null;
    return @intFromFloat(fold);
}

/// The axis of `m`, a rotation, as a unit vector, if it turns by a
/// `fold`-th of a turn give or take `tolerance` degrees; else `null`. The
/// angle is read from the trace and the axis from the antisymmetric part.
pub fn turnAxis(m: Mat3, fold: u32, tolerance: f32) ?Vec3 {
    if (fold < 2) return null;
    const wanted = 2 * std.math.pi / @as(f32, @floatFromInt(fold));
    const cosine = std.math.clamp((m[0][0] + m[1][1] + m[2][2] - 1) / 2, -1, 1);
    if (@abs(std.math.acos(cosine) - wanted) > std.math.degreesToRadians(tolerance)) return null;
    var axis: Vec3 = .{ m[2][1] - m[1][2], m[0][2] - m[2][0], m[1][0] - m[0][1] };
    // Near a half turn the antisymmetric part vanishes; with the identity
    // added the rotation is then twice the axis times itself.
    if (fold == 2 or vec.length(axis) < 0.2) {
        var k: usize = 0;
        for (1..3) |other| {
            if (m[other][other] > m[k][k]) k = other;
        }
        var column_axis = m[k];
        column_axis[k] += 1;
        // Keep the sense the antisymmetric part gives, where it gives one.
        if (vec.dot(column_axis, axis) < 0) column_axis = vec.scale(column_axis, -1);
        axis = column_axis;
    }
    const len = vec.length(axis);
    return if (len > 1e-4) vec.scale(axis, 1 / len) else null;
}

/// The axis of an `fold`-fold symmetry among the deposited chains of
/// `model` (or the chains of an assembly), as a unit vector, or `null`
/// when there is none. The first chain of each entity is superposed, by
/// the trace atoms of the residues with the same number in both, onto
/// each later chain of that entity; a superposition that turns by a
/// `fold`-th of a turn, within three degrees, fits closely (2 A RMSD) and
/// barely moves along its axis (2 A) is a symmetry, and the first found
/// in the chains' order is taken. Chains with fewer than ten residues in
/// common are not compared.
pub fn chainAxis(gpa: std.mem.Allocator, model: *const structure.Structure, fold: u32) std.mem.Allocator.Error!?Vec3 {
    if (fold < 2) return null;
    return chainSearch(gpa, model, fold, null);
}

/// Marks in `found` the order of every turn between chains of one entity
/// that `chainAxis` would take for a symmetry, by the same tests.
pub fn chainFolds(gpa: std.mem.Allocator, model: *const structure.Structure, found: *Folds) std.mem.Allocator.Error!void {
    _ = try chainSearch(gpa, model, 0, found);
}

/// `chainAxis`, or with `found` the orders of all the symmetries there are,
/// marked in it, and `null`.
fn chainSearch(gpa: std.mem.Allocator, model: *const structure.Structure, fold: u32, found: ?*Folds) std.mem.Allocator.Error!?Vec3 {
    var reference: std.ArrayList(Vec3) = .empty;
    defer reference.deinit(gpa);
    var mobile: std.ArrayList(Vec3) = .empty;
    defer mobile.deinit(gpa);
    for (model.chains, 0..) |first, index| {
        // Only the first chain of its entity.
        const earlier = for (model.chains[0..index]) |chain| {
            if (chain.entity == first.entity) break true;
        } else false;
        if (earlier) continue;
        for (model.chains[index + 1 ..]) |other| {
            if (other.entity != first.entity) continue;
            reference.clearRetainingCapacity();
            mobile.clearRetainingCapacity();
            // Residues run in order of number: walk both chains together.
            var i: usize = 0;
            var j: usize = 0;
            while (i < first.residues.len and j < other.residues.len) {
                const a = first.residues[i];
                const b = other.residues[j];
                if (a.seq < b.seq) {
                    i += 1;
                } else if (a.seq > b.seq) {
                    j += 1;
                } else {
                    try mobile.append(gpa, a.trace);
                    try reference.append(gpa, b.trace);
                    i += 1;
                    j += 1;
                }
            }
            if (reference.items.len < 10) continue;
            const motion = fit.superpose(reference.items, mobile.items);
            var squares: f32 = 0;
            for (reference.items, mobile.items) |r, p| {
                const d = vec.sub(motion.apply(p), r);
                squares += vec.dot(d, d);
            }
            if (squares / @as(f32, @floatFromInt(reference.items.len)) > 2 * 2) continue;
            const order = if (found != null) foldOf(motion.rotation, 3) orelse continue else fold;
            const axis = turnAxis(motion.rotation, order, 3) orelse continue;
            // What is left of the motion once the turn is taken out: its
            // part along the axis is the slide of a screw.
            const shift = vec.sub(motion.to, vec.apply(motion.rotation, motion.from));
            if (@abs(vec.dot(shift, axis)) > 2) continue;
            if (found) |set| set.set(order) else return axis;
        }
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

/// `view` turned so that `axis` runs up the picture, the turn as small as
/// it can be: the axis's end nearer up goes up, and of the views with the
/// axis upright the one that looks most nearly as `view` did. Looking down
/// another axis that is square to it (`along`), it only turns the picture
/// about its centre.
pub fn standAxis(view: View, axis: Vec3) View {
    const y = if (vec.dot(axis, view.rotation[1]) < 0) vec.scale(axis, -1) else axis;
    var z = vec.sub(view.rotation[2], vec.scale(y, vec.dot(view.rotation[2], y)));
    if (vec.length(z) < 1e-3) z = vec.sub(view.rotation[0], vec.scale(y, vec.dot(view.rotation[0], y)));
    z = vec.normalizeOr(z, .{ 0, 0, 1 });
    return .{ .center = view.center, .rotation = .{ vec.cross(y, z), y, z } };
}

/// `axis` or its opposite, whichever points to the end of `points` along
/// it where they trail off, the thinner one, from `center`: the sign is
/// that of their third moment along it, as `stand` takes it.
pub fn thinEnd(center: Vec3, axis: Vec3, points: []const Vec3) Vec3 {
    var moment: f64 = 0;
    for (points) |p| {
        const d: f64 = vec.dot(vec.sub(p, center), axis);
        moment += d * d * d;
    }
    return if (moment < 0) vec.scale(axis, -1) else axis;
}

/// `view`, stood up by `standAxis` about `up`, turned half round the
/// direction toward the reader where `up` itself points down the picture,
/// so that it is `up` and not its opposite that points up.
pub fn facingUp(view: View, up: Vec3) View {
    if (vec.dot(view.rotation[1], up) >= 0) return view;
    return .{ .center = view.center, .rotation = .{ vec.scale(view.rotation[0], -1), vec.scale(view.rotation[1], -1), view.rotation[2] } };
}

/// `view` turned about the axis toward the reader so that the longer side
/// of the smallest box around `points` in the picture runs up it (of the
/// boxes about as small, the most drawn out): the
/// picture is then at least as tall as it is wide, and an L- or a Y-shaped
/// molecule stands along its arms rather than leaning along its diagonal.
/// The end where the points trail off, the thinner one, goes up and the
/// bulk down, as a tower stands on its base: the sign is that of the third
/// moment of the points along the axis, and on a tie the first point goes
/// down.
pub fn upright(gpa: std.mem.Allocator, view: View, points: []const Vec3) View {
    return stand(gpa, view, points, .{});
}

/// How `stand` turns a view: which end of the longest extent goes up (or,
/// laid along, to the right), and whether it stands or lies.
pub const Stand = struct {
    /// The thicker end, the bulk, up in place of the thinner.
    thick_up: bool = false,
    /// The longest extent across the picture in place of up it, the end
    /// that would go up to the right.
    lengthwise: bool = false,
};

/// `upright`, with the thicker end up or the extent laid across the
/// picture as `how` asks.
pub fn stand(gpa: std.mem.Allocator, view: View, points: []const Vec3, how: Stand) View {
    var up = longestSide(gpa, view, points);
    var moment: f64 = 0;
    var spread: f64 = 0;
    for (points) |p| {
        const d: f64 = vec.dot(vec.sub(p, view.center), up);
        moment += d * d * d;
        spread += @abs(d * d * d);
    }
    const tie = @abs(moment) <= 1e-6 * spread;
    const flip = if (tie)
        points.len > 0 and vec.dot(vec.sub(points[0], view.center), up) > 0
    else
        moment < 0;
    if (flip != how.thick_up) up = vec.scale(up, -1);
    const z = view.rotation[2];
    if (how.lengthwise) return .{ .center = view.center, .rotation = .{ up, vec.cross(z, up), z } };
    return .{ .center = view.center, .rotation = .{ vec.cross(up, z), up, z } };
}

/// The direction, in the picture's plane of `view`, of the longer side of
/// the smallest rectangle around `points` seen in it; the picture's x axis
/// where there are too few points to tell, or no memory to tell with. The
/// smallest rectangle has a side along an edge of the points' convex hull,
/// so the hull's edges are the directions tried.
fn longestSide(gpa: std.mem.Allocator, view: View, points: []const Vec3) Vec3 {
    const across = view.rotation[0];
    const upward = view.rotation[1];
    const scratch = gpa.alloc([2]f32, 3 * points.len) catch return across;
    defer gpa.free(scratch);
    const flat = scratch[0..points.len];
    for (points, flat) |p, *q| {
        const d = vec.sub(p, view.center);
        q.* = .{ vec.dot(d, across), vec.dot(d, upward) };
    }
    const hull = convexHull(flat, scratch[points.len..]);
    if (hull.len < 3) return across;
    // Two passes over the hull's edges: the smallest area first, then,
    // among the boxes within a twentieth of it, the most drawn out. A bent
    // or two-lobed molecule has a nearly square box on its diagonal hardly
    // larger than the long one along it, and the long one is the one to
    // stand up.
    var least = std.math.inf(f32);
    for (hull, 0..) |_, k| {
        const box = boxOn(hull, k) orelse continue;
        least = @min(least, box.long * box.short);
    }
    var best_ratio: f32 = 0;
    var best: [2]f32 = .{ 1, 0 };
    for (hull, 0..) |_, k| {
        const box = boxOn(hull, k) orelse continue;
        if (box.long * box.short > least * 1.05) continue;
        const ratio = box.long / @max(box.short, 1e-6);
        // Ties go to the earlier edge, for a result that does not wobble.
        if (ratio > best_ratio * (1 + 1e-4)) {
            best_ratio = ratio;
            best = box.along;
        }
    }
    return vec.normalizeOr(vec.add(vec.scale(across, best[0]), vec.scale(upward, best[1])), across);
}

/// The box around `hull` with a side on its edge `k`: its two sides and the
/// direction of the longer one; null for an edge of no length.
fn boxOn(hull: []const [2]f32, k: usize) ?struct { long: f32, short: f32, along: [2]f32 } {
    const a = hull[k];
    const b = hull[(k + 1) % hull.len];
    const length = @sqrt((b[0] - a[0]) * (b[0] - a[0]) + (b[1] - a[1]) * (b[1] - a[1]));
    if (length < 1e-4) return null;
    const u: [2]f32 = .{ (b[0] - a[0]) / length, (b[1] - a[1]) / length };
    var lo: [2]f32 = .{ std.math.inf(f32), std.math.inf(f32) };
    var hi: [2]f32 = .{ -std.math.inf(f32), -std.math.inf(f32) };
    for (hull) |q| {
        const s: [2]f32 = .{ q[0] * u[0] + q[1] * u[1], -q[0] * u[1] + q[1] * u[0] };
        lo = .{ @min(lo[0], s[0]), @min(lo[1], s[1]) };
        hi = .{ @max(hi[0], s[0]), @max(hi[1], s[1]) };
    }
    const along_edge = hi[0] - lo[0];
    const across_edge = hi[1] - lo[1];
    return if (along_edge >= across_edge)
        .{ .long = along_edge, .short = across_edge, .along = u }
    else
        .{ .long = across_edge, .short = along_edge, .along = .{ -u[1], u[0] } };
}

/// The convex hull of `points`, counter-clockwise (Andrew's monotone
/// chain), built in `hull`, twice as long as `points`, which are sorted.
fn convexHull(points: [][2]f32, hull: [][2]f32) []const [2]f32 {
    if (points.len < 3) return points;
    std.mem.sort([2]f32, points, {}, struct {
        fn less(_: void, a: [2]f32, b: [2]f32) bool {
            return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]);
        }
    }.less);
    const turn = struct {
        fn f(o: [2]f32, a: [2]f32, b: [2]f32) f32 {
            return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0]);
        }
    }.f;
    // The lower chain, then the upper one.
    var count: usize = 0;
    for (points) |p| {
        while (count >= 2 and turn(hull[count - 2], hull[count - 1], p) <= 0) count -= 1;
        hull[count] = p;
        count += 1;
    }
    const lower = count + 1;
    var k = points.len - 1;
    while (k > 0) {
        k -= 1;
        const p = points[k];
        while (count >= lower and turn(hull[count - 2], hull[count - 1], p) <= 0) count -= 1;
        hull[count] = p;
        count += 1;
    }
    return hull[0 .. count - 1];
}

test "the thin end of an axis is where the points trail off, and facing up puts it up" {
    // A cone: a broad base at y = -1, a point at y = 3.
    const points = [_]Vec3{ .{ -2, -1, 0 }, .{ 2, -1, 0 }, .{ 0, -1, 2 }, .{ 0, -1, -2 }, .{ 0, 3, 0 } };
    const center: Vec3 = .{ 0, 0, 0 };
    try std.testing.expectEqual(Vec3{ 0, 1, 0 }, thinEnd(center, .{ 0, 1, 0 }, &points));
    try std.testing.expectEqual(Vec3{ 0, 1, 0 }, thinEnd(center, .{ 0, -1, 0 }, &points));
    const view: View = .{ .center = center, .rotation = vec.identity };
    const stood = facingUp(standAxis(view, .{ 0, -1, 0 }), .{ 0, -1, 0 });
    try std.testing.expect(stood.apply(.{ 0, -1, 0 })[1] > 0.99);
}

test "upright stands the longest extent up the picture with its bulk down" {
    // A cone along x: many points near x = -10, few out to x = +20.
    var points: [40]Vec3 = undefined;
    for (&points, 0..) |*p, k| {
        const t: f32 = @floatFromInt(k);
        const x: f32 = if (k < 30) -10 + 0.1 * t else -7 + t * 0.6;
        p.* = .{ x, @sin(t) * 0.5, @cos(t) * 0.3 };
    }
    const view = principalView(&points);
    const stood = upright(std.testing.allocator, view, &points);
    // The axis toward the reader is kept, and the result is a rotation.
    try std.testing.expectEqual(view.rotation[2], stood.rotation[2]);
    try std.testing.expectApproxEqAbs(@as(f32, 1), vec.dot(vec.cross(stood.rotation[0], stood.rotation[1]), stood.rotation[2]), 1e-5);
    // The thin tip, at x = +20, is at the top.
    try std.testing.expect(stood.apply(.{ 20, 0, 0 })[1] > 10);
    try std.testing.expect(@abs(stood.apply(.{ 20, 0, 0 })[0]) < 3);

    // The bulk up when asked for, and laid along with the tip to the right.
    const thick = stand(std.testing.allocator, view, &points, .{ .thick_up = true });
    try std.testing.expect(thick.apply(.{ 20, 0, 0 })[1] < -10);
    const laid = stand(std.testing.allocator, view, &points, .{ .lengthwise = true });
    try std.testing.expect(laid.apply(.{ 20, 0, 0 })[0] > 10);
    try std.testing.expect(@abs(laid.apply(.{ 20, 0, 0 })[1]) < 3);
    try std.testing.expectApproxEqAbs(@as(f32, 1), vec.dot(vec.cross(laid.rotation[0], laid.rotation[1]), laid.rotation[2]), 1e-5);
}

test "upright makes a nearly round molecule at least as tall as it is wide" {
    // Most of the points lie along x, so x has the largest variance, but
    // two reach farther along y: the box is taller along y than along x.
    var points: [42]Vec3 = undefined;
    for (points[0..40], 0..) |*p, k| {
        const t: f32 = @floatFromInt(k);
        p.* = .{ -10 + t * 0.5, @sin(t) * 2, @cos(t) * 0.5 };
    }
    points[40] = .{ 1, 15, 0 };
    points[41] = .{ -1, -14, 0.2 };
    const view = principalView(&points);
    const stood = upright(std.testing.allocator, view, &points);
    var lo: [2]f32 = .{ std.math.inf(f32), std.math.inf(f32) };
    var hi: [2]f32 = .{ -std.math.inf(f32), -std.math.inf(f32) };
    for (points) |p| {
        const q = stood.apply(p);
        lo = .{ @min(lo[0], q[0]), @min(lo[1], q[1]) };
        hi = .{ @max(hi[0], q[0]), @max(hi[1], q[1]) };
    }
    try std.testing.expect(hi[1] - lo[1] >= hi[0] - lo[0]);
    // Standing x up would make it 19.5 A tall and 29 A wide.
    try std.testing.expect(hi[1] - lo[1] > 22);
    try std.testing.expectEqual(view.rotation[2], stood.rotation[2]);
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

test "the axis of a ring of deposited chains is found by superposing them" {
    const gpa = std.testing.allocator;
    // Five copies of a crooked chain of twelve residues, each a fifth of a
    // turn about z from the last, and one chain of another entity.
    var store: [6][12]structure.Residue = undefined;
    var chains: [6]structure.Chain = undefined;
    for (&store, &chains, 0..) |*residues, *chain, copy| {
        const angle = 2 * std.math.pi * @as(f32, @floatFromInt(copy)) / 5;
        for (residues, 0..) |*residue, k| {
            const t: f32 = @floatFromInt(k);
            const p: Vec3 = .{ 20 + 3 * @sin(t), 1.5 * t, 2 * @cos(1.3 * t) };
            residue.* = .{
                .seq = @intCast(k + 1),
                .kind = .protein,
                .trace = .{ p[0] * @cos(angle) - p[1] * @sin(angle), p[0] * @sin(angle) + p[1] * @cos(angle), p[2] },
                .guide = null,
            };
        }
        chain.* = .{ .asym = "", .entity = if (copy == 5) 1 else 0, .ordinal = @intCast(copy), .residues = residues };
    }
    var model: structure.Structure = .{ .arena = .init(gpa), .chains = &chains };
    defer model.arena.deinit();
    const axis = (try chainAxis(gpa, &model, 5)).?;
    try std.testing.expectApproxEqAbs(@as(f32, 1), @abs(axis[2]), 1e-3);
    try std.testing.expect(try chainAxis(gpa, &model, 3) == null);
    // A fifth of a turn is not a sixth.
    try std.testing.expect(try chainAxis(gpa, &model, 6) == null);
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

test "an axis stood up runs up the picture, and one square to the view only turns it" {
    const view: View = .{ .center = .{ 0, 0, 0 }, .rotation = vec.identity };
    const tilted = standAxis(view, vec.normalizeOr(.{ 1, 1, 1 }, .{ 0, 1, 0 }));
    const up = vec.apply(tilted.rotation, vec.normalizeOr(.{ 1, 1, 1 }, .{ 0, 1, 0 }));
    try std.testing.expectApproxEqAbs(@as(f32, 1), up[1], 1e-5);
    // Square to the line of sight: the view still looks along z.
    const turned = standAxis(view, .{ 1, 0, 0 });
    try std.testing.expectApproxEqAbs(@as(f32, 1), turned.rotation[2][2], 1e-5);
    try std.testing.expectApproxEqAbs(@as(f32, 1), turned.rotation[1][0], 1e-5);
    // The rows stay a right-handed frame.
    const z = vec.cross(tilted.rotation[0], tilted.rotation[1]);
    for (0..3) |k| try std.testing.expectApproxEqAbs(tilted.rotation[2][k], z[k], 1e-5);
}
