//! Lays a helix along a curve: a filament, a duplex or a single helix,
//! straight as it was determined, is bent into an arc or a ring or along a
//! list of points. What comes out is a drawing: no energy, no contact and
//! no measured curvature is looked at.
//!
//! Definitions:
//! - The axis is that of the helix the subunits lie on (`filament.of`), or
//!   where there is none that of the longest chain (`filament.ofChain`).
//!   Its `level`s are the subunits, or the residues.
//! - Every residue, and every ligand, is moved whole, by one turn and one
//!   shift: those of the curve at the height along the axis that it lies
//!   at. So nothing is bent inside a residue; between two, the inside of a
//!   curve is closer than it was and the outside farther.
//! - The curve is carried along without twisting (a rotation-minimising
//!   frame), so the helix keeps its twist along an open one.
//! - A closed curve is as long as the levels are times their rise, and the
//!   helix is wound a little tighter or looser, evenly, so that it makes a
//!   whole number of turns and its last level meets its first.
//! - The curve is centred on the middle of the structure. An arc and a ring
//!   lie in the plane of the x and y axes, an arc with its ends down.

const std = @import("std");
const vec = @import("vec.zig");
const filament = @import("filament.zig");
const structure = @import("structure.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;

pub const Path = union(enum) {
    /// Closed into a circle.
    ring,
    /// Part of a circle, of this many degrees, up to 360.
    arc: f32,
    /// Along a smooth curve through these; their distances say its shape
    /// and not its size, which is that of the structure. Closed where the
    /// last is the first.
    points: []const Vec3,
};

pub const Bend = struct {
    /// Which of the structures drawn together, from 1.
    model: u32 = 1,
    path: Path,
    /// As it was written.
    text: []const u8 = "",

    /// What the page is given: it reads the text itself.
    pub fn jsonStringify(self: Bend, json: anytype) !void {
        try json.write(.{ .model = self.model, .text = self.text });
    }
};

/// The most points of a path.
pub const max_points = 1000;

/// Reads `ring`, an angle in degrees, or points as `x,y` or `x,y,z` parted
/// by blanks or semicolons, which go into `buffer`; `null` where it is none
/// of these.
pub fn parse(text: []const u8, buffer: []Vec3) ?Path {
    const own = std.mem.trim(u8, text, " \t\r\n;");
    if (std.mem.eql(u8, own, "ring")) return .ring;
    if (std.mem.indexOfScalar(u8, own, ',') == null) {
        const angle = std.fmt.parseFloat(f32, own) catch return null;
        return if (angle > 0 and angle <= 360) .{ .arc = angle } else null;
    }
    var count: usize = 0;
    var given = std.mem.tokenizeAny(u8, own, " \t\r\n;");
    while (given.next()) |one| {
        if (count == buffer.len) return null;
        var p: Vec3 = .{ 0, 0, 0 };
        var parts = std.mem.splitScalar(u8, one, ',');
        var k: usize = 0;
        while (parts.next()) |part| : (k += 1) {
            if (k == 3) return null;
            p[k] = std.fmt.parseFloat(f32, part) catch return null;
            if (!(@abs(p[k]) <= 1e6)) return null;
        }
        if (k < 2) return null;
        // A point given twice over is one.
        if (count > 0 and vec.distance(buffer[count - 1], p) < 1e-4) continue;
        buffer[count] = p;
        count += 1;
    }
    return if (count >= 2) .{ .points = buffer[0..count] } else null;
}

/// What was done, for the caller to tell.
pub const Report = struct {
    closed: bool,
    /// The length of the curve and the least radius it bends with, in
    /// Angstrom; the radius is infinite for a straight one.
    length: f32,
    radius: f32,
    /// How far the atoms reach from the axis.
    own_radius: f32,
    levels: u32,
    /// Whether a level is a subunit, or else a residue.
    subunits: bool,
    /// Degrees each level is turned by more than it was, and the whole
    /// turns that makes, of a closed curve.
    wound: f32 = 0,
    turns: f32 = 0,
};

/// A point of the curve with the frame there: `n1`, `n2` and `t`, the
/// direction it goes in, are right-handed.
const Station = struct { at: f32, p: Vec3, n1: Vec3, n2: Vec3, t: Vec3 };

/// A frame is written out this many times between two points.
const between = 64;

/// The curve, `length` long, centred on 0.
fn curveOf(arena: Allocator, path: Path, length: f32) Allocator.Error![]Station {
    switch (path) {
        .ring => return arcOf(arena, 360, length),
        .arc => |angle| return arcOf(arena, angle, length),
        .points => |points| return through(arena, points, length),
    }
}

fn isClosed(path: Path) bool {
    return switch (path) {
        .ring => true,
        .arc => false,
        .points => |points| points.len >= 4 and vec.distance(points[0], points[points.len - 1]) < 1e-4,
    };
}

fn arcOf(arena: Allocator, angle: f32, length: f32) Allocator.Error![]Station {
    const whole = std.math.degreesToRadians(angle);
    const radius = length / whole;
    const steps: usize = 1440;
    const out = try arena.alloc(Station, steps + 1);
    for (out, 0..) |*one, i| {
        const part = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
        const a = (part - 0.5) * whole;
        const t: Vec3 = .{ @cos(a), -@sin(a), 0 };
        const n1: Vec3 = .{ 0, 0, 1 };
        one.* = .{ .at = part * length, .p = .{ radius * @sin(a), radius * @cos(a), 0 }, .n1 = n1, .n2 = vec.cross(t, n1), .t = t };
    }
    centre(out);
    return out;
}

/// Puts the middle of what the curve spans at 0.
fn centre(stations: []Station) void {
    var low = stations[0].p;
    var high = low;
    for (stations) |one| for (0..3) |k| {
        low[k] = @min(low[k], one.p[k]);
        high[k] = @max(high[k], one.p[k]);
    };
    const middle = vec.lerp(low, high, 0.5);
    for (stations) |*one| one.p = vec.sub(one.p, middle);
}

/// A centripetal Catmull-Rom curve through the points, which neither loops
/// nor overshoots between them.
fn through(arena: Allocator, points: []const Vec3, length: f32) Allocator.Error![]Station {
    const closed = isClosed(.{ .points = points });
    const spans = points.len - 1;
    const out = try arena.alloc(Station, spans * between + 1);
    for (0..spans) |i| {
        const b = points[i];
        const c = points[i + 1];
        // Beyond an end the curve would go on straight.
        const a = if (i > 0) points[i - 1] else if (closed) points[spans - 1] else vec.sub(vec.scale(b, 2), c);
        const d = if (i + 2 < points.len) points[i + 2] else if (closed) points[1] else vec.sub(vec.scale(c, 2), b);
        const ta = 0;
        const tb = ta + @sqrt(@max(vec.distance(a, b), 1e-6));
        const tc = tb + @sqrt(@max(vec.distance(b, c), 1e-6));
        const td = tc + @sqrt(@max(vec.distance(c, d), 1e-6));
        for (0..between + 1) |k| {
            const u = tb + (tc - tb) * @as(f32, @floatFromInt(k)) / between;
            const ab = vec.lerp(a, b, (u - ta) / (tb - ta));
            const bc = vec.lerp(b, c, (u - tb) / (tc - tb));
            const cd = vec.lerp(c, d, (u - tc) / (td - tc));
            const abc = vec.lerp(ab, bc, (u - ta) / (tc - ta));
            const bcd = vec.lerp(bc, cd, (u - tb) / (td - tb));
            out[i * between + k].p = vec.lerp(abc, bcd, (u - tb) / (tc - tb));
        }
    }
    // Its size.
    var sum: f64 = 0;
    out[0].at = 0;
    for (out[1..], out[0 .. out.len - 1]) |*here, before| {
        sum += vec.distance(here.p, before.p);
        here.at = @floatCast(sum);
    }
    const by: f32 = @floatCast(length / sum);
    for (out) |*one| {
        one.p = vec.scale(one.p, by);
        one.at *= by;
    }
    centre(out);
    // Its directions, and a frame carried along by double reflection (Wang
    // et al., ACM Trans. Graph. 27, 2, 2008).
    const last = out.len - 1;
    for (out, 0..) |*one, i| {
        const before = if (i > 0) out[i - 1].p else if (closed) out[last - 1].p else out[0].p;
        const after = if (i < last) out[i + 1].p else if (closed) out[1].p else out[last].p;
        one.t = vec.normalizeOr(vec.sub(after, before), .{ 1, 0, 0 });
    }
    const up: Vec3 = if (@abs(out[0].t[2]) < 0.9) .{ 0, 0, 1 } else .{ 0, 1, 0 };
    out[0].n1 = vec.normalizeOr(vec.sub(up, vec.scale(out[0].t, vec.dot(up, out[0].t))), .{ 0, 0, 1 });
    out[0].n2 = vec.cross(out[0].t, out[0].n1);
    for (out[1..], out[0..last]) |*here, before| {
        const v1 = vec.sub(here.p, before.p);
        const c1 = @max(vec.dot(v1, v1), 1e-12);
        const n = vec.sub(before.n1, vec.scale(v1, 2 / c1 * vec.dot(v1, before.n1)));
        const t = vec.sub(before.t, vec.scale(v1, 2 / c1 * vec.dot(v1, before.t)));
        const v2 = vec.sub(here.t, t);
        const c2 = vec.dot(v2, v2);
        const carried = if (c2 < 1e-12) n else vec.sub(n, vec.scale(v2, 2 / c2 * vec.dot(v2, n)));
        here.n1 = vec.normalizeOr(vec.sub(carried, vec.scale(here.t, vec.dot(carried, here.t))), before.n1);
        here.n2 = vec.cross(here.t, here.n1);
    }
    return out;
}

/// The station at `at`, which is brought into the curve.
fn stationAt(stations: []const Station, at: f32) Station {
    var low: usize = 0;
    var high = stations.len - 1;
    while (high - low > 1) {
        const middle = (low + high) / 2;
        if (stations[middle].at <= at) low = middle else high = middle;
    }
    const a = stations[low];
    const b = stations[high];
    const part = std.math.clamp((at - a.at) / @max(b.at - a.at, 1e-9), 0, 1);
    const t = vec.normalizeOr(vec.lerp(a.t, b.t, part), a.t);
    const n = vec.lerp(a.n1, b.n1, part);
    const n1 = vec.normalizeOr(vec.sub(n, vec.scale(t, vec.dot(n, t))), a.n1);
    return .{ .at = at, .p = vec.lerp(a.p, b.p, part), .n1 = n1, .n2 = vec.cross(t, n1), .t = t };
}

/// The least radius the curve bends with, over stretches of some length, so
/// that the steps it is written in do not count.
fn leastRadius(stations: []const Station) f32 {
    const stretch = @min(5, 0.1 * stations[stations.len - 1].at);
    var least = std.math.inf(f32);
    var a = stations[0];
    for (stations[1..]) |b| {
        if (b.at - a.at < stretch) continue;
        defer a = b;
        const angle = std.math.acos(std.math.clamp(vec.dot(a.t, b.t), -1, 1));
        if (angle > 1e-3) least = @min(least, (b.at - a.at) / angle);
    }
    return least;
}

/// How a residue is moved.
const Motion = struct {
    /// What `from` and the axes `e1`, `e2` and `axis` there go to.
    from: Vec3,
    e: [3]Vec3,
    to: Vec3,
    f: [3]Vec3,

    pub fn apply(self: Motion, p: Vec3) Vec3 {
        const d = vec.sub(p, self.from);
        var out = self.to;
        for (self.e, self.f) |e, f| out = vec.add(out, vec.scale(f, vec.dot(d, e)));
        return out;
    }
};

const Layer = struct {
    helix: filament.Helix,
    e: [3]Vec3,
    stations: []const Station,
    closed: bool,
    /// The height the curve begins at, and its length.
    start: f32,
    length: f32,
    /// Radians it is wound by more, over the whole length.
    wound: f32,
    middle: Vec3,

    fn height(self: Layer, p: Vec3) f32 {
        return vec.dot(vec.sub(p, self.helix.point), self.helix.axis);
    }

    fn motion(self: Layer, anchor: Vec3) Motion {
        const h = self.height(anchor);
        const s = h - self.start;
        const within = if (self.closed) @mod(s, self.length) else std.math.clamp(s, 0, self.length);
        const here = stationAt(self.stations, within);
        const a = self.wound * s / self.length;
        const c = @cos(a);
        const d = @sin(a);
        return .{
            .from = vec.add(self.helix.point, vec.scale(self.helix.axis, if (self.closed) h else self.start + within)),
            .e = self.e,
            .to = vec.add(self.middle, here.p),
            .f = .{
                vec.add(vec.scale(here.n1, c), vec.scale(here.n2, d)),
                vec.sub(vec.scale(here.n2, c), vec.scale(here.n1, d)),
                here.t,
            },
        };
    }
};

/// The point of a residue its height is taken at: of a nucleotide the end
/// of its base, so that the two of a pair are moved as one.
fn anchorOf(r: structure.Residue) Vec3 {
    return if (r.kind == .nucleic) r.base_tip orelse r.trace else r.trace;
}

/// Bends `s`, whose helices, strands and `lattice` are settled, about
/// `middle`; `null`, with nothing changed, where it has no axis.
pub fn apply(gpa: Allocator, s: *structure.Structure, path: Path, middle: Vec3) Allocator.Error!?Report {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    var levels: u32 = 0;
    const subunits = s.lattice != null;
    const helix = if (s.lattice) |lattice| found: {
        var low: i32 = std.math.maxInt(i32);
        var high: i32 = std.math.minInt(i32);
        for (lattice.places) |place| if (place) |one| {
            low = @min(low, one.level);
            high = @max(high, one.level);
        };
        levels = @intCast(high - low + 1);
        break :found lattice.helix;
    } else found: {
        var longest: usize = 0;
        for (s.chains, 0..) |chain, i| {
            if (chain.residues.len > s.chains[longest].residues.len) longest = i;
        }
        if (s.chains.len == 0) return null;
        const one = try filament.ofChain(gpa, s.chains[longest]) orelse return null;
        levels = one.units;
        break :found one;
    };

    // By group, the point its height is taken at.
    var most: usize = 0;
    for (s.atoms) |atom| most = @max(most, atom.group);
    const anchors = try arena.alloc(Vec3, most + 1);
    const counts = try arena.alloc(f32, most + 1);
    @memset(anchors, .{ 0, 0, 0 });
    @memset(counts, 0);
    for (s.atoms) |atom| {
        counts[atom.group] += 1;
        anchors[atom.group] = vec.add(anchors[atom.group], atom.pos);
    }
    for (anchors, counts) |*anchor, count| {
        if (count > 0) anchor.* = vec.scale(anchor.*, 1 / count);
    }
    // A polymer residue's is its own, which its trace goes with.
    var by_trace: std.AutoHashMapUnmanaged([3]u32, Vec3) = .empty;
    for (s.chains) |chain| {
        for (chain.residues) |r| try by_trace.put(arena, @bitCast(r.trace), anchorOf(r));
    }
    for (s.atoms) |atom| {
        if (atom.hetero) continue;
        if (by_trace.get(@bitCast(atom.pos))) |anchor| anchors[atom.group] = anchor;
    }

    const helper: Vec3 = if (@abs(helix.axis[2]) < 0.9) .{ 0, 0, 1 } else .{ 1, 0, 0 };
    const e1 = vec.normalizeOr(vec.cross(helper, helix.axis), .{ 1, 0, 0 });
    var layer: Layer = .{
        .helix = helix,
        .e = .{ e1, vec.cross(helix.axis, e1), helix.axis },
        .stations = &.{},
        .closed = isClosed(path),
        .start = std.math.inf(f32),
        .length = 0,
        .wound = 0,
        .middle = middle,
    };
    var end = -std.math.inf(f32);
    var own_radius: f32 = 0;
    for (s.atoms) |atom| {
        if (structure.isWater(atom)) continue;
        const h = layer.height(anchors[atom.group]);
        layer.start = @min(layer.start, h);
        end = @max(end, h);
        const out = vec.sub(atom.pos, vec.add(helix.point, vec.scale(helix.axis, layer.height(atom.pos))));
        own_radius = @max(own_radius, vec.length(out));
    }
    const rise = @as(f32, @floatFromInt(levels)) * helix.rise;
    layer.length = if (layer.closed) rise else end - layer.start;
    if (!(layer.length > 0.5)) return null;
    layer.stations = try curveOf(arena, path, layer.length);

    var report: Report = .{
        .closed = layer.closed,
        .length = layer.length,
        .radius = leastRadius(layer.stations),
        .own_radius = own_radius,
        .levels = levels,
        .subunits = subunits,
    };
    if (layer.closed) {
        // How far the frame comes back turned, which the winding takes up.
        const first = layer.stations[0];
        const last = layer.stations[layer.stations.len - 1];
        const back = std.math.radiansToDegrees(std.math.atan2(vec.dot(last.n1, first.n2), vec.dot(last.n1, first.n1)));
        const n: f32 = @floatFromInt(levels);
        const period = 360 / @as(f32, @floatFromInt(helix.fold));
        const has = helix.twist * n + back;
        const wound = period * @round(has / period) - has;
        layer.wound = std.math.degreesToRadians(wound);
        report.wound = wound / n;
        report.turns = @abs(helix.twist * n + wound) / 360;
    }

    for (s.chains) |*chain| {
        for (chain.residues) |*r| {
            const motion = layer.motion(anchorOf(r.*));
            r.trace = motion.apply(r.trace);
            if (r.guide) |p| r.guide = motion.apply(p);
            if (r.sugar) |p| r.sugar = motion.apply(p);
            if (r.base_tip) |p| r.base_tip = motion.apply(p);
        }
        chain.bent = true;
        chain.closed = layer.closed and !subunits and chain.residues.len == levels and levels >= 10;
    }
    for (s.atoms) |*atom| atom.pos = layer.motion(anchors[atom.group]).apply(atom.pos);
    // It has none of the symmetry it had.
    s.rotations = &.{};
    s.bent = true;
    return report;
}

/// A ladder of one atom a residue: `n` residues of a helix.
fn ladder(gpa: Allocator, n: usize) !structure.Structure {
    var text: std.Io.Writer.Allocating = .init(gpa);
    defer text.deinit();
    const letters = try gpa.alloc(u8, n);
    defer gpa.free(letters);
    @memset(letters, 'A');
    try @import("dna.zig").write(&text.writer, letters);
    return structure.read(gpa, text.written(), .{});
}

test "a path is a ring, an angle or points" {
    var buffer: [4]Vec3 = undefined;
    try std.testing.expectEqual(Path.ring, parse("ring", &buffer).?);
    try std.testing.expectEqual(@as(f32, 90), parse("90", &buffer).?.arc);
    const points = parse("0,0 1,2;3,4,5", &buffer).?.points;
    try std.testing.expectEqual(@as(usize, 3), points.len);
    try std.testing.expectEqual(Vec3{ 3, 4, 5 }, points[2]);
    for ([_][]const u8{ "", "round", "0", "361", "1,2", "1,2 3", "1,2,3,4 0,0", "0,0 0,0", "0,0 1,1 2,2 3,3 4,4" }) |bad| {
        try std.testing.expectEqual(@as(?Path, null), parse(bad, &buffer));
    }
}

test "a ring of DNA closes, whatever its turns, and moves residues whole" {
    const gpa = std.testing.allocator;
    // 104 pairs are 10.4 turns: they are wound to ten.
    var s = try ladder(gpa, 104);
    defer s.deinit();
    const before = try gpa.dupe(structure.Atom, s.atoms);
    defer gpa.free(before);
    const report = (try apply(gpa, &s, .ring, .{ 0, 0, 0 })).?;
    try std.testing.expect(report.closed);
    try std.testing.expectEqual(@as(u32, 104), report.levels);
    try std.testing.expectApproxEqAbs(@as(f32, 104 * 3.4 / (2 * std.math.pi)), report.radius, 0.5);
    try std.testing.expectApproxEqAbs(@as(f32, 10), report.turns, 1e-3);
    try std.testing.expectApproxEqAbs(@as(f32, -144.0 / 104.0), report.wound, 1e-2);
    for (s.chains) |chain| {
        try std.testing.expect(chain.closed);
        // The step over the joint is one like the others there.
        const r = chain.residues;
        const step = vec.distance(r[r.len - 1].trace, r[0].trace);
        try std.testing.expect(step > 5.5 and step < 8.2);
    }
    for (before[1..], before[0 .. before.len - 1], s.atoms[1..], s.atoms[0 .. before.len - 1]) |b, a, d, c| {
        if (a.group != b.group) continue;
        try std.testing.expectApproxEqAbs(vec.distance(a.pos, b.pos), vec.distance(c.pos, d.pos), 1e-3);
    }
}

test "an arc and points keep the length, and a knot of points closes too" {
    const gpa = std.testing.allocator;
    var arc = try ladder(gpa, 60);
    defer arc.deinit();
    const quarter = (try apply(gpa, &arc, .{ .arc = 90 }, .{ 0, 0, 0 })).?;
    try std.testing.expectApproxEqAbs(@as(f32, 59 * 3.4), quarter.length, 0.1);
    try std.testing.expectApproxEqAbs(quarter.length / (0.5 * std.math.pi), quarter.radius, 0.5);
    try std.testing.expect(!arc.chains[0].closed);
    try std.testing.expectApproxEqAbs(@as(f32, 0), quarter.wound, 0);

    // Out of a plane the frame comes back turned, and is wound back.
    var loop = try ladder(gpa, 150);
    defer loop.deinit();
    const round = (try apply(gpa, &loop, .{ .points = &.{ .{ 1, 0, 0 }, .{ 0, 1, 0.6 }, .{ -1, 0, 0 }, .{ 0, -1, 0.6 }, .{ 1, 0, -0.5 }, .{ 1, 0, 0 } } }, .{ 0, 0, 0 })).?;
    try std.testing.expect(round.closed);
    const r = loop.chains[0].residues;
    var longest: f32 = 0;
    for (r[1..], r[0 .. r.len - 1]) |b, a| longest = @max(longest, vec.distance(a.trace, b.trace));
    try std.testing.expect(vec.distance(r[r.len - 1].trace, r[0].trace) <= longest);
}

test "what is no helix is left as it is" {
    const gpa = std.testing.allocator;
    const head = "data_T\nloop_\n_atom_site.type_symbol\n_atom_site.label_atom_id\n_atom_site.label_comp_id\n_atom_site.label_asym_id\n_atom_site.label_seq_id\n_atom_site.Cartn_x\n_atom_site.Cartn_y\n_atom_site.Cartn_z\n";
    var s = try structure.read(gpa, head ++ "C CA GLY A 1 0 0 0\nC CA GLY A 2 3.8 0 0\nC CA GLY A 3 3.8 3.8 0\nC CA GLY A 4 3.8 3.8 3.8\nC CA GLY A 5 7.6 3.8 3.8\nC CA GLY A 6 7.6 0 3.8\nC CA GLY A 7 7.6 0 0\nC CA GLY A 8 11.4 0 0\n", .{});
    defer s.deinit();
    try std.testing.expectEqual(@as(?Report, null), try apply(gpa, &s, .ring, .{ 0, 0, 0 }));
}
