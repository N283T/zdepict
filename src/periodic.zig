//! Molecules a simulation's periodic box has cut, made whole.
//!
//! A simulation keeps its atoms in a box, and an atom that leaves it on one
//! side comes back in on the other: a chain that lies across a face is
//! stored in two pieces, and the chains of a complex as far apart as the
//! box is wide. `Whole` moves atoms by whole box vectors until what is
//! bonded is together again, and what belongs together is side by side.
//!
//! Definitions and edge cases:
//! - Only atoms that are drawn are moved: no hydrogen, water or bath ion.
//! - A trajectory does not say what is bonded, so that is taken from the
//!   first frame, by the distance to an atom's nearest image: heavy atoms
//!   within `bond_reach` (single atoms of a residue of their own, such as
//!   metals, aside), then what is left apart of a residue, then trace atoms
//!   that follow one another. The shortest of these that hold everything
//!   together make a tree, and every frame is put together along it. A bond
//!   is far shorter than half a box, so the nearest image along it is the
//!   right one.
//! - What the tree holds together is a part: a chain with its glycans, two
//!   chains and the disulfide between them, a lipid, an ion. The largest
//!   part with a trace is the main one, or, where nothing has a trace, the
//!   largest. It stays in the image its first atom is stored in, and in
//!   later frames in the one closest to where it was.
//! - Of the first frame, the other parts with a trace are laid beside the
//!   main one, the closest first, each beside those laid before it; then
//!   all other parts beside those. In a later frame a part starts from
//!   where it would be had it moved with the main part since the last one.
//!   It then goes to the image closest to the parts it is laid beside, but
//!   only if that is nearer by `clearly`, so that a part halfway between
//!   two images does not flicker.
//! - How close parts are is measured between trace atoms (or all atoms of
//!   what has none), at most `part_points` of a part.
//! - A box that is missing, flat, narrower than `least_width` or too small
//!   for the atoms drawn (some programs write a unit box where there is
//!   none) leaves the frame as it is. So does a molecule that was whole:
//!   its positions keep every bit.

const std = @import("std");
const fit = @import("fit.zig");
const structure = @import("structure.zig");
const vec = @import("vec.zig");

const Allocator = std.mem.Allocator;
const Vec = [3]f64;

/// The box's vectors a, b and c, in Angstroms.
pub const Box = [3][3]f32;

/// Heavy atoms this close are bonded, in Angstroms: a disulfide is 2.05.
const bond_reach = 2.2;
/// Atoms of one residue this close belong together.
const residue_reach = 6.0;
/// Trace atoms that follow one another: `CA`, and `P` or `C4'`.
const protein_reach = 4.5;
const nucleic_reach = 8.0;
/// Trace atoms this close are of parts that touch.
const touching = 12.0;
/// A part changes its image for one this much closer.
const clearly = 5.0;
const least_width = 10.0;
/// The least room a drawn atom and a residue take, in cubic Angstroms: in a
/// protein's inside it is twice that.
const atom_room = 10.0;
const residue_room = 60.0;
/// Atoms a residue may have for its pieces to be looked for.
const residue_most = 2048;
const part_points = 64;

fn dot(a: Vec, b: Vec) f64 {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

fn less(a: Vec, b: Vec) Vec {
    return .{ a[0] - b[0], a[1] - b[1], a[2] - b[2] };
}

fn more(a: Vec, b: Vec) Vec {
    return .{ a[0] + b[0], a[1] + b[1], a[2] + b[2] };
}

fn cross(a: Vec, b: Vec) Vec {
    return .{ a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0] };
}

const Cell = struct {
    edges: [3]Vec,
    /// Dotted with a position they give its share of each edge.
    shares: [3]Vec,

    /// `null` for a box that is none, or has not the room `needed`.
    fn of(box: ?Box, needed: f64) ?Cell {
        var self: Cell = undefined;
        for (box orelse return null, &self.edges) |from, *to| {
            for (from, to) |value, *out| {
                if (!std.math.isFinite(value)) return null;
                out.* = value;
            }
        }
        const volume = dot(self.edges[0], cross(self.edges[1], self.edges[2]));
        if (!(@abs(volume) >= @max(needed, 1))) return null;
        for (&self.shares, 0..) |*share, k| {
            share.* = cross(self.edges[(k + 1) % 3], self.edges[(k + 2) % 3]);
            for (share) |*value| value.* /= volume;
            // One over the distance between the two faces.
            if (@sqrt(dot(share.*, share.*)) > 1.0 / (least_width - 1e-3)) return null;
        }
        return self;
    }

    /// How many of each edge `d` is long, to the nearest whole number:
    /// what to take from it for its nearest image, where that is closer
    /// than half the box's width.
    fn count(self: *const Cell, d: Vec) Vec {
        var n: Vec = undefined;
        for (&n, self.shares) |*one, share| {
            const value = @round(dot(d, share));
            one.* = if (std.math.isFinite(value)) value else 0;
        }
        return n;
    }

    /// As `count`, for any distance.
    fn nearest(self: *const Cell, d: Vec) Vec {
        const about = self.count(d);
        var best = about;
        var least = std.math.inf(f64);
        // The middle one first, which wins where two are as near.
        for ([_]f64{ 0, -1, 1 }) |i| {
            for ([_]f64{ 0, -1, 1 }) |j| {
                for ([_]f64{ 0, -1, 1 }) |k| {
                    const n = more(about, .{ i, j, k });
                    const rest = less(d, self.along(n));
                    const long = dot(rest, rest);
                    if (long < least - 1e-6) {
                        least = long;
                        best = n;
                    }
                }
            }
        }
        return best;
    }

    fn along(self: *const Cell, n: Vec) Vec {
        var out: Vec = .{ 0, 0, 0 };
        for (n, self.edges) |times, edge| {
            for (&out, edge) |*value, e| value.* += times * e;
        }
        return out;
    }

    fn distance2(self: *const Cell, a: Vec, b: Vec) f64 {
        const d = less(a, b);
        const rest = less(d, self.along(self.count(d)));
        return dot(rest, rest);
    }
};

const Edge = struct {
    a: u32,
    b: u32,
    long: f64,

    fn before(_: void, x: Edge, y: Edge) bool {
        if (x.long != y.long) return x.long < y.long;
        if (x.a != y.a) return x.a < y.a;
        return x.b < y.b;
    }
};

const Part = struct {
    /// Its atoms, in `Whole.nodes`.
    start: u32,
    end: u32,
    /// The atoms its distance to others is measured from, in `Whole.points`.
    first_point: u32 = 0,
    last_point: u32 = 0,
    traced: bool = false,
    /// Where its middle was in the last frame.
    centre: Vec = .{ 0, 0, 0 },
    /// The two points that were closest when it was last looked for.
    touch: ?[2]u32 = null,
};

const Node = struct {
    row: u32,
    /// Its place in `Whole.nodes`, before this one, or its own.
    parent: u32,
};

/// How close a part is to those it is laid beside.
const Found = struct {
    /// Squared, as it stands and in its closest image.
    here: f64 = std.math.inf(f64),
    best: f64 = std.math.inf(f64),
    touch_here: [2]u32 = .{ 0, 0 },
    touch: [2]u32 = .{ 0, 0 },
};

pub const Whole = struct {
    gpa: Allocator,
    /// The room its atoms take.
    needed: f64,
    nodes: []Node = &.{},
    /// In the order they are put in place, the main one first.
    parts: []Part = &.{},
    points: []u32 = &.{},
    /// By node: where it is, and how many box vectors it was moved.
    now: []Vec = &.{},
    moved: []Vec = &.{},
    /// The main part's points in the last frame and in this one.
    was: []vec.Vec3 = &.{},
    is: []vec.Vec3 = &.{},
    /// Points of the parts others are laid beside, as nodes.
    beside: std.ArrayList(u32) = .empty,
    started: bool = false,

    /// Finds what is bonded in `s`, read from the positions of a frame as
    /// it is stored, in that frame's box. `null` where the box is no use.
    pub fn init(gpa: Allocator, s: *const structure.Structure, box: ?Box) Allocator.Error!?Whole {
        const needed = @max(atom_room * @as(f64, @floatFromInt(s.atoms.len)), residue_room * @as(f64, @floatFromInt(s.trace_rows.len)));
        const cell = Cell.of(box, needed) orelse return null;
        if (s.atoms.len == 0) return null;
        var arena_state: std.heap.ArenaAllocator = .init(gpa);
        defer arena_state.deinit();
        const arena = arena_state.allocator();

        const atoms = s.atoms;
        const at = try arena.alloc(Vec, atoms.len);
        for (atoms, at) |atom, *p| p.* = .{ atom.pos[0], atom.pos[1], atom.pos[2] };

        var sets: Sets = .{ .of = try arena.alloc(u32, atoms.len) };
        for (sets.of, 0..) |*one, i| one.* = @intCast(i);
        var tree: std.ArrayList(Edge) = .empty;
        var edges: std.ArrayList(Edge) = .empty;

        try bonded(arena, &cell, atoms, at, &edges);
        try sets.join(arena, edges.items, &tree);

        // What is left apart of each residue.
        edges.clearRetainingCapacity();
        var start: usize = 0;
        while (start < atoms.len) {
            var end = start + 1;
            while (end < atoms.len and atoms[end].group == atoms[start].group) end += 1;
            defer start = end;
            if (end - start > residue_most) continue;
            const root = sets.root(@intCast(start));
            for (start + 1..end) |i| {
                if (sets.root(@intCast(i)) != root) break;
            } else continue;
            for (start..end) |i| {
                for (i + 1..end) |j| {
                    if (sets.root(@intCast(i)) == sets.root(@intCast(j))) continue;
                    const long = cell.distance2(at[i], at[j]);
                    if (long < residue_reach * residue_reach) try edges.append(arena, .{ .a = @intCast(i), .b = @intCast(j), .long = long });
                }
            }
            try sets.join(arena, edges.items, &tree);
            edges.clearRetainingCapacity();
        }

        const traced = try arena.alloc(bool, atoms.len);
        @memset(traced, false);
        var by_row: std.AutoHashMapUnmanaged(u32, u32) = .empty;
        try by_row.ensureTotalCapacity(arena, @intCast(atoms.len));
        for (atoms, 0..) |atom, i| by_row.putAssumeCapacity(atom.row, @intCast(i));
        var last: ?u32 = null;
        for (s.trace_rows) |row| {
            const i = by_row.get(row) orelse continue;
            traced[i] = true;
            defer last = i;
            const j = last orelse continue;
            const reach: f64 = if (std.mem.eql(u8, atoms[i].nameText(), "CA")) protein_reach else nucleic_reach;
            const long = cell.distance2(at[i], at[j]);
            if (long < reach * reach) try edges.append(arena, .{ .a = j, .b = i, .long = long });
        }
        try sets.join(arena, edges.items, &tree);

        var self: Whole = .{ .gpa = gpa, .needed = needed };
        errdefer self.deinit();
        try self.grow(arena, atoms, traced, tree.items);
        return self;
    }

    /// Lays the tree out so that every atom comes after the one it hangs on.
    fn grow(self: *Whole, arena: Allocator, atoms: []const structure.Atom, traced: []const bool, tree: []const Edge) Allocator.Error!void {
        const gpa = self.gpa;
        const n = atoms.len;
        // Neighbours of atom i: `other[from[i]..from[i + 1]]`.
        const from = try arena.alloc(u32, n + 1);
        @memset(from, 0);
        for (tree) |edge| {
            from[edge.a + 1] += 1;
            from[edge.b + 1] += 1;
        }
        for (1..n + 1) |i| from[i] += from[i - 1];
        const fill = try arena.dupe(u32, from[0..n]);
        const other = try arena.alloc(u32, tree.len * 2);
        for (tree) |edge| {
            other[fill[edge.a]] = edge.b;
            fill[edge.a] += 1;
            other[fill[edge.b]] = edge.a;
            fill[edge.b] += 1;
        }

        self.nodes = try gpa.alloc(Node, n);
        self.now = try gpa.alloc(Vec, n);
        self.moved = try gpa.alloc(Vec, n);
        const order = try arena.alloc(u32, n);
        const seen = try arena.alloc(bool, n);
        @memset(seen, false);
        var parts: std.ArrayList(Part) = .empty;
        var points: std.ArrayList(u32) = .empty;
        var some: std.ArrayList(u32) = .empty;
        var used: u32 = 0;
        for (0..n) |root| {
            if (seen[root]) continue;
            seen[root] = true;
            var part: Part = .{ .start = used, .end = used + 1, .first_point = @intCast(points.items.len) };
            order[used] = @intCast(root);
            self.nodes[used] = .{ .row = atoms[root].row, .parent = used };
            var next = used;
            while (next < part.end) : (next += 1) {
                const i = order[next];
                for (other[from[i]..from[i + 1]]) |j| {
                    if (seen[j]) continue;
                    seen[j] = true;
                    order[part.end] = j;
                    self.nodes[part.end] = .{ .row = atoms[j].row, .parent = next };
                    part.end += 1;
                }
            }
            used = part.end;

            some.clearRetainingCapacity();
            for (part.start..part.end) |k| {
                if (traced[order[k]]) try some.append(arena, @intCast(k));
            }
            part.traced = some.items.len > 0;
            if (!part.traced) {
                for (part.start..part.end) |k| try some.append(arena, @intCast(k));
            }
            const taken = @min(some.items.len, part_points);
            for (0..taken) |k| try points.append(arena, some.items[k * some.items.len / taken]);
            part.last_point = @intCast(points.items.len);
            try parts.append(arena, part);
        }
        self.parts = try gpa.dupe(Part, parts.items);
        self.points = try gpa.dupe(u32, points.items);

        var main: usize = 0;
        for (self.parts, 0..) |part, i| {
            const best = self.parts[main];
            if (part.traced != best.traced) {
                if (part.traced) main = i;
            } else if (part.end - part.start > best.end - best.start) main = i;
        }
        std.mem.rotate(Part, self.parts[0 .. main + 1], main);
        // Those with a trace next, each kind in the order of the file.
        std.mem.sort(Part, self.parts[1..], {}, struct {
            fn before(_: void, a: Part, b: Part) bool {
                if (a.traced != b.traced) return a.traced;
                return a.start < b.start;
            }
        }.before);
        const size = self.pointsOf(self.parts[0]).len;
        self.was = try gpa.alloc(vec.Vec3, size);
        self.is = try gpa.alloc(vec.Vec3, size);
    }

    pub fn deinit(self: *Whole) void {
        const gpa = self.gpa;
        gpa.free(self.nodes);
        gpa.free(self.parts);
        gpa.free(self.points);
        gpa.free(self.now);
        gpa.free(self.moved);
        gpa.free(self.was);
        gpa.free(self.is);
        self.beside.deinit(gpa);
    }

    fn pointsOf(self: *const Whole, part: Part) []const u32 {
        return self.points[part.first_point..part.last_point];
    }

    /// Puts a frame together in place. Frames are given in the order they
    /// are drawn, the one `init` was given first.
    pub fn apply(self: *Whole, x: []f32, y: []f32, z: []f32, box: ?Box) Allocator.Error!void {
        const cell = Cell.of(box, self.needed) orelse return;
        for (self.nodes) |node| {
            // Not a frame of these atoms, which is for others to say.
            if (node.row >= @min(x.len, y.len, z.len)) return;
        }
        for (self.nodes, self.now, self.moved, 0..) |node, *p, *n, i| {
            p.* = .{ x[node.row], y[node.row], z[node.row] };
            n.* = .{ 0, 0, 0 };
            if (node.parent == i) continue;
            // `now` of the parent has been moved already.
            self.take(&cell, i, cell.count(less(p.*, self.now[node.parent])));
        }

        self.beside.clearRetainingCapacity();
        const main = &self.parts[0];
        if (self.started) self.shift(&cell, main, cell.nearest(less(self.middle(main.*), main.centre)));
        for (self.pointsOf(main.*), self.is) |point, *p| {
            for (p, self.now[point]) |*to, value| to.* = @floatCast(value);
        }
        try self.beside.appendSlice(self.gpa, self.pointsOf(main.*));

        if (self.started) {
            const motion = fit.superpose(self.is, self.was);
            for (self.parts[1..]) |*part| {
                const was: vec.Vec3 = .{ @floatCast(part.centre[0]), @floatCast(part.centre[1]), @floatCast(part.centre[2]) };
                const to = motion.apply(was);
                self.shift(&cell, part, cell.nearest(less(self.middle(part.*), .{ to[0], to[1], to[2] })));
                if (!self.touches(part.*)) {
                    var found: Found = .{};
                    self.search(&cell, part.*, self.beside.items, &found);
                    self.settle(&cell, part, found);
                }
                if (part.traced) try self.beside.appendSlice(self.gpa, self.pointsOf(part.*));
            }
        } else try self.arrange(&cell);

        for (self.parts) |*part| part.centre = self.middle(part.*);
        @memcpy(self.was, self.is);
        self.started = true;
        for (self.nodes, self.now, self.moved) |node, p, n| {
            // What was not moved keeps every bit.
            if (n[0] == 0 and n[1] == 0 and n[2] == 0) continue;
            x[node.row] = @floatCast(p[0]);
            y[node.row] = @floatCast(p[1]);
            z[node.row] = @floatCast(p[2]);
        }
    }

    /// Lays the parts of the first frame beside one another, and keeps the
    /// order that was done in.
    fn arrange(self: *Whole, cell: *const Cell) Allocator.Error!void {
        var chains: usize = 1;
        while (chains < self.parts.len and self.parts[chains].traced) chains += 1;
        const found = try self.gpa.alloc(Found, chains);
        defer self.gpa.free(found);
        @memset(found, .{});
        var new: usize = 0;
        for (1..chains) |place| {
            var next = place;
            for (place..chains) |i| {
                self.search(cell, self.parts[i], self.beside.items[new..], &found[i]);
                if (found[i].best < found[next].best) next = i;
            }
            std.mem.rotate(Part, self.parts[place .. next + 1], next - place);
            std.mem.rotate(Found, found[place .. next + 1], next - place);
            self.settle(cell, &self.parts[place], found[place]);
            new = self.beside.items.len;
            try self.beside.appendSlice(self.gpa, self.pointsOf(self.parts[place]));
        }
        for (self.parts[chains..]) |*part| {
            var one: Found = .{};
            self.search(cell, part.*, self.beside.items, &one);
            self.settle(cell, part, one);
        }
    }

    fn take(self: *Whole, cell: *const Cell, i: usize, n: Vec) void {
        if (n[0] == 0 and n[1] == 0 and n[2] == 0) return;
        self.now[i] = less(self.now[i], cell.along(n));
        self.moved[i] = less(self.moved[i], n);
    }

    fn shift(self: *Whole, cell: *const Cell, part: *const Part, n: Vec) void {
        for (part.start..part.end) |i| self.take(cell, i, n);
    }

    fn middle(self: *const Whole, part: Part) Vec {
        var sum: Vec = .{ 0, 0, 0 };
        for (self.now[part.start..part.end]) |p| sum = more(sum, p);
        const n: f64 = @floatFromInt(part.end - part.start);
        return .{ sum[0] / n, sum[1] / n, sum[2] / n };
    }

    /// Whether the two points that were closest still are close.
    fn touches(self: *const Whole, part: Part) bool {
        const pair = part.touch orelse return false;
        const d = less(self.now[pair[0]], self.now[pair[1]]);
        return dot(d, d) < touching * touching;
    }

    fn search(self: *const Whole, cell: *const Cell, part: Part, others: []const u32, found: *Found) void {
        for (self.pointsOf(part)) |a| {
            const p = self.now[a];
            for (others) |b| {
                const d = less(p, self.now[b]);
                const here = dot(d, d);
                const rest = less(d, cell.along(cell.count(d)));
                const best = dot(rest, rest);
                if (here < found.here) {
                    found.here = here;
                    found.touch_here = .{ a, b };
                }
                if (best < found.best) {
                    found.best = best;
                    found.touch = .{ a, b };
                }
            }
        }
    }

    /// Moves a part to its closest image, where that is clearly closer.
    fn settle(self: *Whole, cell: *const Cell, part: *Part, found: Found) void {
        part.touch = if (std.math.isFinite(found.here)) found.touch_here else null;
        if (!(@sqrt(found.best) + clearly < @sqrt(found.here))) return;
        part.touch = found.touch;
        self.shift(cell, part, cell.nearest(less(self.now[found.touch[0]], self.now[found.touch[1]])));
    }
};

/// Which atoms hang together.
const Sets = struct {
    of: []u32,

    fn root(self: *Sets, of: u32) u32 {
        var i = of;
        while (self.of[i] != i) {
            self.of[i] = self.of[self.of[i]];
            i = self.of[i];
        }
        return i;
    }

    /// Takes the shortest edges that join what is apart.
    fn join(self: *Sets, gpa: Allocator, edges: []Edge, tree: *std.ArrayList(Edge)) Allocator.Error!void {
        std.mem.sort(Edge, edges, {}, Edge.before);
        for (edges) |edge| {
            const a = self.root(edge.a);
            const b = self.root(edge.b);
            if (a == b) continue;
            self.of[@max(a, b)] = @min(a, b);
            try tree.append(gpa, edge);
        }
    }
};

/// Every pair of atoms within `bond_reach` of one another's nearest image.
fn bonded(arena: Allocator, cell: *const Cell, atoms: []const structure.Atom, at: []const Vec, edges: *std.ArrayList(Edge)) Allocator.Error!void {
    // The box in compartments no narrower than the reach.
    var sides: [3]usize = undefined;
    for (&sides, cell.shares) |*side, share| {
        const width = 1 / @sqrt(dot(share, share));
        side.* = @intFromFloat(std.math.clamp(@floor(width / bond_reach), 1, 200));
    }
    const none = std.math.maxInt(u32);
    const heads = try arena.alloc(u32, sides[0] * sides[1] * sides[2]);
    @memset(heads, none);
    const next = try arena.alloc(u32, atoms.len);
    for (atoms, at, 0..) |atom, p, i| {
        next[i] = none;
        const alone = (i == 0 or atoms[i - 1].group != atom.group) and (i + 1 == atoms.len or atoms[i + 1].group != atom.group);
        if (alone) continue;
        var spot: [3]usize = undefined;
        for (&spot, cell.shares, sides) |*one, share, side| {
            const f = dot(p, share);
            const value = (f - @floor(f)) * @as(f64, @floatFromInt(side));
            one.* = if (std.math.isFinite(value)) @min(@as(usize, @intFromFloat(value)), side - 1) else 0;
        }
        for (0..@min(sides[0], 3)) |u| {
            for (0..@min(sides[1], 3)) |v| {
                for (0..@min(sides[2], 3)) |w| {
                    const c0 = (spot[0] + u + sides[0] - 1) % sides[0];
                    const c1 = (spot[1] + v + sides[1] - 1) % sides[1];
                    const c2 = (spot[2] + w + sides[2] - 1) % sides[2];
                    var j = heads[(c0 * sides[1] + c1) * sides[2] + c2];
                    while (j != none) : (j = next[j]) {
                        const long = cell.distance2(p, at[j]);
                        if (long < bond_reach * bond_reach) try edges.append(arena, .{ .a = j, .b = @intCast(i), .long = long });
                    }
                }
            }
        }
        const head = &heads[(spot[0] * sides[1] + spot[1]) * sides[2] + spot[2]];
        next[i] = head.*;
        head.* = @intCast(i);
    }
}

/// Reads PDB atoms, puts them through frames of a box, and compares.
const Trial = struct {
    text: std.Io.Writer.Allocating,
    points: std.ArrayList(vec.Vec3) = .empty,

    const gpa = std.testing.allocator;

    fn deinit(self: *Trial) void {
        self.text.deinit();
        self.points.deinit(gpa);
    }

    fn atom(self: *Trial, name: []const u8, comp: []const u8, id: u8, number: usize, p: vec.Vec3) !void {
        const n = self.points.items.len + 1;
        try self.text.writer.print("{s} {d:>5}  {s:<3} {s:>3} {c}{d:>4}    {d:>8.3}{d:>8.3}{d:>8.3}  1.00  0.00           C\n", .{
            if (std.mem.eql(u8, name, "CA")) "ATOM  " else "HETATM", n, name, comp, id, number, p[0], p[1], p[2],
        });
        try self.points.append(gpa, p);
    }

    /// A chain of `CA` atoms that winds along x from `from`.
    fn chain(self: *Trial, id: u8, count: usize, from: vec.Vec3) !void {
        for (0..count) |i| {
            const angle = 1.7 * @as(f32, @floatFromInt(i));
            try self.atom("CA", "GLY", id, i + 1, vec.add(from, .{ 1.5 * @as(f32, @floatFromInt(i)), 2.3 * @cos(angle), 2.3 * @sin(angle) }));
        }
    }

    const Frame = struct {
        x: []f32,
        y: []f32,
        z: []f32,

        fn of(points: []const vec.Vec3) !Frame {
            const out: Frame = .{ .x = try gpa.alloc(f32, points.len), .y = try gpa.alloc(f32, points.len), .z = try gpa.alloc(f32, points.len) };
            for (points, out.x, out.y, out.z) |p, *x, *y, *z| {
                x.* = p[0];
                y.* = p[1];
                z.* = p[2];
            }
            return out;
        }

        fn deinit(self: Frame) void {
            gpa.free(self.x);
            gpa.free(self.y);
            gpa.free(self.z);
        }

        /// Every atom to where it is inside the box.
        fn wrap(self: Frame, box: Box) void {
            const cell = Cell.of(box, 0).?;
            for (self.x, self.y, self.z) |*x, *y, *z| {
                const p: Vec = .{ x.*, y.*, z.* };
                var n: Vec = undefined;
                for (&n, cell.shares) |*one, share| one.* = @floor(dot(p, share));
                const in = less(p, cell.along(n));
                x.* = @floatCast(in[0]);
                y.* = @floatCast(in[1]);
                z.* = @floatCast(in[2]);
            }
        }

        /// That the atoms lie as `points` do, wherever that is.
        fn expect(self: Frame, points: []const vec.Vec3) !void {
            for (points, self.x, self.y, self.z) |p, x, y, z| {
                const d = vec.sub(vec.sub(.{ x, y, z }, .{ self.x[0], self.y[0], self.z[0] }), vec.sub(p, points[0]));
                try std.testing.expect(vec.length(d) < 0.01);
            }
        }
    };

    fn start(self: *Trial, frame: Frame, box: ?Box) !?Whole {
        var s = try structure.read(gpa, self.text.written(), .{ .positions = .{ .x = frame.x, .y = frame.y, .z = frame.z }, .solvent_names = true });
        defer s.deinit();
        return Whole.init(gpa, &s, box);
    }
};

/// The box a truncated octahedron is stored in.
const skewed: Box = .{ .{ 60, 0, 0 }, .{ 20, 56.569, 0 }, .{ -20, 28.284, 48.99 } };

test "a chain, its partner and a ligand come back together wherever the box cuts them" {
    var trial: Trial = .{ .text = .init(Trial.gpa) };
    defer trial.deinit();
    try trial.chain('A', 20, .{ 0, 0, 0 });
    try trial.chain('B', 15, .{ 3, 9, 0 });
    try trial.atom("C1", "LIG", 'C', 1, .{ 6, -7, 0 });
    try trial.atom("C2", "LIG", 'C', 1, .{ 7.4, -7, 0 });
    try trial.atom("ZN", " ZN", 'D', 1, .{ 12, 0, 7 });

    for ([_]Box{ .{ .{ 60, 0, 0 }, .{ 0, 50, 0 }, .{ 0, 0, 40 } }, skewed }) |box| {
        for ([_]vec.Vec3{ .{ 30, 25, 20 }, .{ -14, 0, 0 }, .{ 50, -4.5, 38 }, .{ -3, 48, 1 } }) |offset| {
            var frame: Trial.Frame = try .of(trial.points.items);
            defer frame.deinit();
            for (frame.x, frame.y, frame.z) |*x, *y, *z| {
                x.* += offset[0];
                y.* += offset[1];
                z.* += offset[2];
            }
            frame.wrap(box);
            var whole = (try trial.start(frame, box)).?;
            defer whole.deinit();
            try whole.apply(frame.x, frame.y, frame.z, box);
            try frame.expect(trial.points.items);
        }
    }
}

test "a molecule that tumbles and drifts through the box moves without a jump" {
    var trial: Trial = .{ .text = .init(Trial.gpa) };
    defer trial.deinit();
    try trial.chain('A', 20, .{ 0, 0, 0 });
    try trial.chain('B', 18, .{ 0, 9, 0 });
    var whole: ?Whole = null;
    defer if (whole) |*w| w.deinit();
    var last: vec.Vec3 = undefined;
    var shown: vec.Vec3 = undefined;
    const points = try Trial.gpa.alloc(vec.Vec3, trial.points.items.len);
    defer Trial.gpa.free(points);
    for (0..60) |step| {
        const t: f32 = @floatFromInt(step);
        const c = @cos(0.3 * t);
        const s = @sin(0.3 * t);
        for (trial.points.items, points) |p, *to| {
            to.* = .{ c * p[0] - s * p[1] + 4 * t, s * p[0] + c * p[1] - 3 * t, p[2] + 2 * t };
        }
        var frame: Trial.Frame = try .of(points);
        defer frame.deinit();
        frame.wrap(skewed);
        if (whole == null) whole = (try trial.start(frame, skewed)).?;
        try whole.?.apply(frame.x, frame.y, frame.z, skewed);
        try frame.expect(points);
        const first: vec.Vec3 = .{ frame.x[0], frame.y[0], frame.z[0] };
        // It goes on where it was, a box or more from where it started.
        if (step > 0) {
            for (0..3) |k| try std.testing.expectApproxEqAbs(points[0][k] - last[k], first[k] - shown[k], 0.02);
        }
        last = points[0];
        shown = first;
    }
}

test "a ligand that leaves through one face and binds from the other side is drawn where it binds" {
    var trial: Trial = .{ .text = .init(Trial.gpa) };
    defer trial.deinit();
    const box: Box = .{ .{ 60, 0, 0 }, .{ 0, 50, 0 }, .{ 0, 0, 50 } };
    try trial.chain('A', 20, .{ 10, 25, 25 });
    try trial.atom("C1", "LIG", 'C', 1, .{ 25, 33, 25 });
    try trial.atom("C2", "LIG", 'C', 1, .{ 25, 34.4, 25 });
    var whole: ?Whole = null;
    defer if (whole) |*w| w.deinit();
    var jumps: usize = 0;
    var y: f32 = 33;
    // From above the chain, up through the box to below its next image.
    for (0..35) |step| {
        var frame: Trial.Frame = try .of(trial.points.items);
        defer frame.deinit();
        frame.y[20] = 33 + @as(f32, @floatFromInt(step));
        frame.y[21] = frame.y[20] + 1.4;
        frame.wrap(box);
        if (whole == null) whole = (try trial.start(frame, box)).?;
        try whole.?.apply(frame.x, frame.y, frame.z, box);
        try std.testing.expectApproxEqAbs(@as(f32, 1.4), frame.y[21] - frame.y[20], 1e-3);
        if (@abs(frame.y[20] - y) > 25) jumps += 1;
        y = frame.y[20];
    }
    try std.testing.expectEqual(@as(usize, 1), jumps);
    try std.testing.expectApproxEqAbs(@as(f32, 17), y, 1e-3);
}

test "what is whole, or has no box to speak of, keeps every bit" {
    var trial: Trial = .{ .text = .init(Trial.gpa) };
    defer trial.deinit();
    try trial.chain('A', 20, .{ -11.123, 3.3, 7.77 });
    try trial.chain('B', 20, .{ -11.123, 12.3, 7.77 });
    const zero: Box = @splat(@splat(0));
    const unit: Box = .{ .{ 10, 0, 0 }, .{ 0, 10, 0 }, .{ 0, 0, 10 } };
    for ([_]?Box{ skewed, null, zero, unit }) |box| {
        var frame: Trial.Frame = try .of(trial.points.items);
        defer frame.deinit();
        if (try trial.start(frame, box)) |found| {
            var whole = found;
            defer whole.deinit();
            try whole.apply(frame.x, frame.y, frame.z, box);
            try whole.apply(frame.x, frame.y, frame.z, null);
        }
        for (trial.points.items, frame.x, frame.y, frame.z) |p, x, y, z| {
            try std.testing.expectEqual(p, vec.Vec3{ x, y, z });
        }
    }
}

test "positions that are no numbers do no harm" {
    var trial: Trial = .{ .text = .init(Trial.gpa) };
    defer trial.deinit();
    try trial.chain('A', 10, .{ 1, 1, 1 });
    var frame: Trial.Frame = try .of(trial.points.items);
    defer frame.deinit();
    var whole = (try trial.start(frame, skewed)).?;
    defer whole.deinit();
    try whole.apply(frame.x, frame.y, frame.z, skewed);
    frame.x[3] = std.math.nan(f32);
    frame.y[5] = std.math.inf(f32);
    try whole.apply(frame.x, frame.y, frame.z, skewed);
    try whole.apply(frame.x, frame.y, frame.z, skewed);
}
