//! Finds the helix that the copies of an assembly, or the chains of one
//! entity, lie on, and which of its strands each belongs to.
//!
//! Definitions:
//! - Each unit (a copy, or a chain) is reached from the first by a screw:
//!   a turn about an axis they all share and a shift along it. The helix is
//!   the smallest such step from one unit to the next one up the axis: its
//!   `twist` in degrees and its `rise` in Angstrom. With `fold` units at one
//!   height, evenly spaced round the axis, the twist is the smallest there is.
//! - The `level` of a unit is how many rises it lies above the first, so that
//!   a unit that is missing leaves a gap and not a shift. "Up" is from the
//!   first unit toward the next one of another height, in the units' order.
//! - A helix seen as n strands (an n-start helix) has every n-th unit in one
//!   strand: without units at one height, strand is level mod n. With them, n
//!   is a multiple of `fold`, and a strand goes on from a unit to the one n /
//!   `fold` levels up that lies nearest over it.
//! - The strand of the first unit is 0.
//! - Units that do not fit are not on a helix. A ring, whose units do not
//!   rise, has none, nor has one of fewer than three units.

const std = @import("std");
const vec = @import("vec.zig");
const fit = @import("fit.zig");
const structure = @import("structure.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;

/// Units closer than this along the axis, in Angstrom, are at one height.
const same_height = 0.5;
/// How far a unit may lie off the axis the others share, in Angstrom.
const off_axis = 2.5;
/// How far, as the sine of half the angle, a unit may be tilted off it.
const off_tilt = 0.06;
/// How far a unit may be from its place round the axis, in degrees.
const off_turn = 20;

pub const Helix = struct {
    /// A unit vector along the axis.
    axis: Vec3,
    /// A point on it.
    point: Vec3,
    /// Degrees from a level to the next, -180 / `fold` to 180 / `fold`,
    /// right-handed where positive.
    twist: f32,
    /// Angstrom from a level to the next.
    rise: f32,
    fold: u32 = 1,
    /// How many units were found on it.
    units: u32,
};

/// Where a unit is on the helix.
pub const Place = struct {
    level: i32,
    /// Degrees it is turned about the axis from the first unit.
    turn: f32,
};

pub const Lattice = struct {
    helix: Helix,
    /// By chain ordinal; `null` for what is not on the helix.
    places: []const ?Place,
    /// Whether the units are the copies of an assembly, or else chains.
    copies: bool,

    /// Which of `n` strands the chain with this ordinal is in, from 0.
    pub fn strand(self: *const Lattice, ordinal: u32, n: u32) ?u32 {
        if (ordinal >= self.places.len) return null;
        return strandOf(self.helix, self.places[ordinal] orelse return null, n);
    }
};

/// `null` where `n` is no number of strands of the helix.
pub fn strandOf(helix: Helix, place: Place, n: u32) ?u32 {
    if (n == 0 or n % helix.fold != 0) return null;
    const levels: i32 = @intCast(n / helix.fold);
    const within: u32 = @intCast(@mod(place.level, levels));
    if (helix.fold == 1) return within;
    // Back down the strand to its first levels, then to the first one.
    const apart = 360 / @as(f32, @floatFromInt(helix.fold));
    const step = wrapped(helix.twist * @as(f32, @floatFromInt(levels)), apart);
    const down: f32 = @floatFromInt(@divFloor(place.level, levels));
    const turn = place.turn - down * step - @as(f32, @floatFromInt(within)) * helix.twist;
    const beside: i32 = @intFromFloat(@round(turn / apart));
    return within * helix.fold + @as(u32, @intCast(@mod(beside, @as(i32, @intCast(helix.fold)))));
}

/// `angle` less the multiple of `period` that leaves the least.
fn wrapped(angle: f32, period: f32) f32 {
    return angle - period * @round(angle / period);
}

/// A motion as a turn about an axis (a quaternion) and a shift.
const Screw = struct {
    w: f32,
    v: Vec3,
    t: Vec3,

    fn of(motion: fit.Motion) Screw {
        const m = motion.rotation;
        const trace = m[0][0] + m[1][1] + m[2][2];
        var w: f32 = undefined;
        var v: Vec3 = undefined;
        if (trace > 0) {
            w = @sqrt(1 + trace) / 2;
            v = .{ (m[2][1] - m[1][2]) / (4 * w), (m[0][2] - m[2][0]) / (4 * w), (m[1][0] - m[0][1]) / (4 * w) };
        } else {
            var i: usize = 0;
            if (m[1][1] > m[0][0]) i = 1;
            if (m[2][2] > m[i][i]) i = 2;
            const j = (i + 1) % 3;
            const k = (i + 2) % 3;
            const s = @sqrt(@max(1 + m[i][i] - m[j][j] - m[k][k], 1e-12)) / 2;
            v[i] = s;
            v[j] = (m[i][j] + m[j][i]) / (4 * s);
            v[k] = (m[i][k] + m[k][i]) / (4 * s);
            w = (m[k][j] - m[j][k]) / (4 * s);
        }
        return .{ .w = w, .v = v, .t = vec.sub(motion.to, vec.apply(m, motion.from)) };
    }
};

/// The axis that `screws` share, the first being none; `null` where they
/// neither turn nor shift.
fn axisOf(screws: []const Screw) ?Vec3 {
    var strongest: Vec3 = .{ 0, 0, 0 };
    for (screws) |s| {
        if (vec.length(s.v) > vec.length(strongest)) strongest = s.v;
    }
    if (vec.length(strongest) < 0.01) {
        strongest = .{ 0, 0, 0 };
        for (screws) |s| {
            if (vec.length(s.t) > vec.length(strongest)) strongest = s.t;
        }
        return if (vec.length(strongest) > same_height) vec.normalizeOr(strongest, .{ 0, 0, 1 }) else null;
    }
    var sum: Vec3 = .{ 0, 0, 0 };
    for (screws) |s| sum = vec.add(sum, if (vec.dot(s.v, strongest) < 0) vec.scale(s.v, -1) else s.v);
    return vec.normalizeOr(sum, .{ 0, 0, 1 });
}

/// `p` turned by `degrees` about `axis`.
fn turned(axis: Vec3, degrees: f32, p: Vec3) Vec3 {
    const a = std.math.degreesToRadians(degrees);
    const c = @cos(a);
    return vec.add(vec.add(vec.scale(p, c), vec.scale(vec.cross(axis, p), @sin(a))), vec.scale(axis, vec.dot(axis, p) * (1 - c)));
}

/// The turn about `axis` in degrees and the shift along it of a screw, or
/// `null` where it is not one about `axis` through `point`.
fn measure(s: Screw, axis: Vec3, point: ?Vec3) ?[2]f32 {
    const part = vec.dot(s.v, axis);
    if (vec.length(vec.sub(s.v, vec.scale(axis, part))) > off_tilt) return null;
    const turn = wrapped(std.math.radiansToDegrees(2 * std.math.atan2(part, s.w)), 360);
    const shift = vec.dot(s.t, axis);
    if (point) |c| {
        const across = vec.sub(vec.add(turned(axis, turn, c), s.t), c);
        if (vec.length(vec.sub(across, vec.scale(axis, vec.dot(across, axis)))) > off_axis) return null;
    }
    return .{ turn, shift };
}

/// The helix that units lie on which `motions` reach from the first of them
/// (whose own is none), and the place of each.
fn find(gpa: Allocator, motions: []const fit.Motion, places: []Place) Allocator.Error!?Helix {
    if (motions.len < 3) return null;
    const screws = try gpa.alloc(Screw, motions.len);
    defer gpa.free(screws);
    for (motions, screws) |motion, *s| s.* = .of(motion);
    var axis = axisOf(screws) orelse return null;
    const turns = try gpa.alloc([2]f32, motions.len);
    defer gpa.free(turns);
    for (screws, turns) |s, *out| out.* = measure(s, axis, null) orelse return null;

    // The point the axis goes through, by least squares: what a turn moves
    // it by is the shift across the axis.
    var weight: f32 = 0;
    var point: Vec3 = .{ 0, 0, 0 };
    for (screws, turns) |s, one| {
        const across = vec.sub(s.t, vec.scale(axis, vec.dot(s.t, axis)));
        point = vec.add(point, vec.sub(across, turned(axis, -one[0], across)));
        weight += 2 - 2 * @cos(std.math.degreesToRadians(one[0]));
    }
    point = if (weight > 1e-4) vec.scale(point, 1 / weight) else .{ 0, 0, 0 };
    for (screws) |s| _ = measure(s, axis, point) orelse return null;

    // Up is toward the first unit of another height.
    for (turns) |one| {
        if (@abs(one[1]) < same_height) continue;
        if (one[1] < 0) {
            axis = vec.scale(axis, -1);
            for (turns) |*other| other.* = .{ -other[0], -other[1] };
        }
        break;
    } else return null;

    // The rise is the least step between two heights; then all fit it.
    const heights = try gpa.alloc(f32, turns.len);
    defer gpa.free(heights);
    for (turns, heights) |one, *height| height.* = one[1];
    std.mem.sort(f32, heights, {}, std.sort.asc(f32));
    var rise = std.math.inf(f32);
    for (heights[1..], heights[0 .. heights.len - 1]) |b, a| {
        if (b - a >= same_height) rise = @min(rise, b - a);
    }
    const order = try gpa.alloc(u32, turns.len);
    defer gpa.free(order);
    for (order, 0..) |*one, i| one.* = @intCast(i);
    std.mem.sort(u32, order, turns, struct {
        fn less(by: [][2]f32, a: u32, b: u32) bool {
            return if (@abs(by[a][1]) != @abs(by[b][1])) @abs(by[a][1]) < @abs(by[b][1]) else a < b;
        }
    }.less);
    var products: f32 = 0;
    var squares: f32 = 0;
    for (order) |i| {
        const level = @round(turns[i][1] / rise);
        if (@abs(turns[i][1] - level * rise) > 0.3 * rise) return null;
        places[i] = .{ .level = @intFromFloat(level), .turn = turns[i][0] };
        products += turns[i][1] * level;
        squares += level * level;
        if (squares > 0) rise = products / squares;
    }

    // The units at one height, and the turn from a level to the next.
    var fold: u32 = 1;
    for (places[0..turns.len]) |one| {
        var beside: u32 = 0;
        for (places[0..turns.len]) |other| beside += @intFromBool(other.level == one.level);
        fold = @max(fold, beside);
    }
    const by: f32 = @floatFromInt(fold);
    var twist: ?f32 = null;
    search: for (places[0..turns.len]) |a| {
        for (places[0..turns.len]) |b| {
            if (b.level != a.level + 1) continue;
            twist = wrapped(by * (b.turn - a.turn), 360);
            break :search;
        }
    }
    var step = twist orelse return null;
    products = 0;
    squares = 0;
    for (order) |i| {
        const level: f32 = @floatFromInt(places[i].level);
        const off = wrapped(by * places[i].turn - level * step, 360);
        if (@abs(off) > off_turn) return null;
        products += (level * step + off) * level;
        squares += level * level;
        if (squares > 0) step = products / squares;
    }
    return .{ .axis = axis, .point = point, .twist = wrapped(step, 360) / by, .rise = rise, .fold = fold, .units = @intCast(turns.len) };
}

/// How to move the first chain onto the other, two of one entity, by the
/// residues they share; `null` where they are too few or fit badly.
fn onto(gpa: Allocator, first: structure.Chain, other: structure.Chain) Allocator.Error!?fit.Motion {
    var reference: std.ArrayList(Vec3) = .empty;
    defer reference.deinit(gpa);
    var mobile: std.ArrayList(Vec3) = .empty;
    defer mobile.deinit(gpa);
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
    if (reference.items.len < 4) return null;
    const motion = fit.superpose(reference.items, mobile.items);
    var sum: f32 = 0;
    for (reference.items, mobile.items) |r, p| {
        const d = vec.sub(motion.apply(p), r);
        sum += vec.dot(d, d);
    }
    if (sum / @as(f32, @floatFromInt(reference.items.len)) > 3 * 3) return null;
    return motion;
}

/// How far, as a root mean square in Angstrom, the residues of a chain that
/// is one helix may be from where the residue before them goes by a step.
const off_step = 1.5;

/// The helix a chain itself is, its residues the units: the one motion that
/// brings every residue nearest to the next. `null` where the chain is no
/// single helix.
pub fn ofChain(gpa: Allocator, chain: structure.Chain) Allocator.Error!?Helix {
    var from: std.ArrayList(Vec3) = .empty;
    defer from.deinit(gpa);
    var to: std.ArrayList(Vec3) = .empty;
    defer to.deinit(gpa);
    const residues = chain.residues;
    if (residues.len < 5) return null;
    for (residues[0 .. residues.len - 1], residues[1..]) |a, b| {
        if (b.seq != a.seq + 1) continue;
        try from.append(gpa, a.trace);
        try to.append(gpa, b.trace);
    }
    if (from.items.len < 4) return null;
    const motion = fit.superpose(to.items, from.items);
    var sum: f32 = 0;
    for (to.items, from.items) |b, a| {
        const d = vec.sub(motion.apply(a), b);
        sum += vec.dot(d, d);
    }
    if (sum > off_step * off_step * @as(f32, @floatFromInt(from.items.len))) return null;
    const screw: Screw = .of(motion);
    var axis = axisOf(&.{screw}) orelse return null;
    var step = measure(screw, axis, null) orelse return null;
    if (step[1] < 0) {
        axis = vec.scale(axis, -1);
        step = .{ -step[0], -step[1] };
    }
    if (step[1] < same_height) return null;
    // As in `find`: what the turn moves the axis by is the shift across it.
    const across = vec.sub(screw.t, vec.scale(axis, vec.dot(screw.t, axis)));
    const weight = 2 - 2 * @cos(std.math.degreesToRadians(step[0]));
    const point = if (weight > 1e-3) vec.scale(vec.sub(across, turned(axis, -step[0], across)), 1 / weight) else motion.from;
    // As many as fit between the ends, those missing from the file too.
    const units = residues[residues.len - 1].seq - residues[0].seq + 1;
    return .{ .axis = axis, .point = point, .twist = step[0], .rise = step[1], .units = @intCast(@max(units, 1)) };
}

/// The helix the units of `s` lie on: the copies of its assembly, or where
/// it has one copy the chains of the entity with the most of them (and with
/// them those of the others, each entity from its own first chain). `null`
/// where there is none. The places are `arena`'s.
pub fn of(gpa: Allocator, arena: Allocator, s: *const structure.Structure) Allocator.Error!?Lattice {
    if (s.models.len > 0 or s.chains.len < 3 or s.asym_names.len == 0) return null;
    const copies = s.copyCount() > 1;
    // Each chain's motion from the first that is the same: of the same
    // deposited chain, or of the same entity.
    const Sameness = struct {
        copies: bool,
        names: usize,
        fn key(self: @This(), chain: structure.Chain) u32 {
            return if (self.copies) @intCast(chain.ordinal % self.names) else @intCast(chain.entity);
        }
    };
    const same: Sameness = .{ .copies = copies, .names = s.asym_names.len };
    var most: usize = 0;
    var key: u32 = 0;
    for (s.chains, 0..) |chain, i| {
        const own = same.key(chain);
        const seen = for (s.chains[0..i]) |earlier| {
            if (same.key(earlier) == own) break true;
        } else false;
        if (seen) continue;
        var count: usize = 0;
        for (s.chains[i..]) |other| count += @intFromBool(same.key(other) == own);
        if (count > most) {
            most = count;
            key = own;
        }
    }
    if (most < 3) return null;
    const motions = try gpa.alloc(fit.Motion, most);
    defer gpa.free(motions);
    const found = try gpa.alloc(Place, most);
    defer gpa.free(found);
    var first: ?structure.Chain = null;
    var count: usize = 0;
    for (s.chains) |chain| {
        if (same.key(chain) != key) continue;
        if (first == null) first = chain;
        motions[count] = (try onto(gpa, first.?, chain)) orelse return null;
        count += 1;
    }
    const helix = (try find(gpa, motions, found)) orelse return null;

    var last: u32 = 0;
    for (s.chains) |chain| last = @max(last, chain.ordinal);
    const places = try arena.alloc(?Place, last + 1);
    @memset(places, null);
    const by_copy = try gpa.alloc(?Place, if (copies) s.copyCount() + 1 else 0);
    defer gpa.free(by_copy);
    @memset(by_copy, null);
    for (s.chains, 0..) |chain, i| {
        const own = same.key(chain);
        const start = for (s.chains[0..i]) |earlier| {
            if (same.key(earlier) == own) break earlier;
        } else chain;
        // A copy moves as one.
        if (copies) if (by_copy[s.copyOf(chain.ordinal)]) |place| {
            places[chain.ordinal] = place;
            continue;
        };
        const motion = (try onto(gpa, start, chain)) orelse continue;
        const one = measure(.of(motion), helix.axis, helix.point) orelse continue;
        const level = @round(one[1] / helix.rise);
        if (@abs(one[1] - level * helix.rise) > 0.4 * helix.rise and @abs(one[1]) > same_height) continue;
        places[chain.ordinal] = .{ .level = @intFromFloat(level), .turn = one[0] };
        if (copies) by_copy[s.copyOf(chain.ordinal)] = places[chain.ordinal];
    }
    return .{ .helix = helix, .places = places, .copies = copies };
}

fn screwed(axis: Vec3, point: Vec3, degrees: f32, shift: f32) fit.Motion {
    var rotation: vec.Mat3 = undefined;
    for (0..3) |k| {
        var unit: Vec3 = .{ 0, 0, 0 };
        unit[k] = 1;
        const column = turned(axis, degrees, unit);
        for (0..3) |r| rotation[r][k] = column[r];
    }
    return .{ .rotation = rotation, .from = point, .to = vec.add(point, vec.scale(axis, shift)) };
}

test "copies on a screw are put on its levels, also where some are missing" {
    const gpa = std.testing.allocator;
    const axis = vec.normalizeOr(.{ 1, 2, 3 }, .{ 0, 0, 1 });
    // The levels of the units, out of order and with gaps.
    const levels = [_]i32{ 0, 1, 2, 4, 5, -3, 11, 7 };
    for ([_][2]f32{ .{ 65.4, 15.3 }, .{ -166.6, 27.6 }, .{ 180, 4.8 }, .{ 0, 10 }, .{ -1.2, 4.75 } }) |step| {
        var motions: [levels.len]fit.Motion = undefined;
        var places: [levels.len]Place = undefined;
        for (levels, &motions) |level, *motion| {
            const n: f32 = @floatFromInt(level);
            motion.* = screwed(axis, .{ 5, -4, 9 }, step[0] * n, step[1] * n);
        }
        const helix = (try find(gpa, &motions, &places)).?;
        try std.testing.expectApproxEqAbs(step[1], helix.rise, 0.01);
        // Half a turn is one either way round.
        try std.testing.expectApproxEqAbs(@as(f32, 0), wrapped(helix.twist - step[0], 360), 0.1);
        try std.testing.expectEqual(@as(u32, 1), helix.fold);
        for (levels, places) |level, place| {
            try std.testing.expectEqual(level, place.level);
            try std.testing.expectEqual(@as(u32, @intCast(@mod(level, 5))), strandOf(helix, place, 5).?);
        }
    }
}

test "a helix with units side by side is strands that go on over one another" {
    const gpa = std.testing.allocator;
    var motions: [15]fit.Motion = undefined;
    var places: [15]Place = undefined;
    for (&motions, 0..) |*motion, i| {
        const level: f32 = @floatFromInt(i / 3);
        motion.* = screwed(.{ 0, 0, 1 }, .{ 1, 2, 0 }, 25 * level + 120 * @as(f32, @floatFromInt(i % 3)), 9 * level);
    }
    const helix = (try find(gpa, &motions, &places)).?;
    try std.testing.expectEqual(@as(u32, 3), helix.fold);
    try std.testing.expectApproxEqAbs(@as(f32, 25), helix.twist, 0.1);
    for (places, 0..) |place, i| try std.testing.expectEqual(@as(u32, @intCast(i % 3)), strandOf(helix, place, 3).?);
    // Six strands: every other level.
    var seen: [6]u32 = @splat(0);
    for (places) |place| seen[strandOf(helix, place, 6).?] += 1;
    try std.testing.expectEqualSlices(u32, &.{ 3, 3, 3, 2, 2, 2 }, &seen);
    try std.testing.expectEqual(@as(?u32, null), strandOf(helix, places[0], 4));
}

test "a ring, a crystal and units turned about different axes are no helix" {
    const gpa = std.testing.allocator;
    var places: [4]Place = undefined;
    var ring: [4]fit.Motion = undefined;
    for (&ring, 0..) |*motion, i| motion.* = screwed(.{ 0, 0, 1 }, .{ 0, 0, 0 }, 90 * @as(f32, @floatFromInt(i)), 0);
    try std.testing.expectEqual(@as(?Helix, null), try find(gpa, &ring, &places));
    // Screws about parallel axes.
    const crystal = [_]fit.Motion{ .{}, screwed(.{ 0, 0, 1 }, .{ 0, 0, 0 }, 180, 20), screwed(.{ 0, 0, 1 }, .{ 15, 0, 0 }, 180, 60) };
    try std.testing.expectEqual(@as(?Helix, null), try find(gpa, &crystal, &places));
    const mixed = [_]fit.Motion{ .{}, screwed(.{ 0, 0, 1 }, .{ 0, 0, 0 }, 90, 10), screwed(.{ 1, 0, 0 }, .{ 0, 0, 0 }, 90, 10) };
    try std.testing.expectEqual(@as(?Helix, null), try find(gpa, &mixed, &places));
}
