//! Bond orders told from where the atoms are.
//!
//! PDB format, `.gro` and XYZ say nothing of double bonds. `orders` tells
//! them from the lengths of the bonds, the shape around each atom and what
//! its element can carry, as a chemist does looking at the coordinates.
//!
//! Definitions and edge cases:
//! - The bonds are given; only their orders are set. Bonds to metals count
//!   for nothing and stay single.
//! - What has a usual way to be written is written that way: a phosphate
//!   has one double bond, a sulfone and a sulfate two, a sulfoxide one, to
//!   the closest oxygens that end there; a linear atom has a triple bond on
//!   one side (nitrile, alkyne) or a double bond on both (azide,
//!   isocyanate).
//! - Every other atom takes part in at most one double bond. Of all the
//!   ways to place them the likeliest is taken (`Match`), the sum of what
//!   speaks for each bond being double (it is short, and flat) and for each
//!   atom having one (it is flat). That gives rings their alternating
//!   bonds. Which of two equal ways round a ring is chosen says nothing.
//! - Where the hydrogens are known they decide what an atom has room for.
//! - It is made for drawing. Coordinates at low resolution, or of one frame
//!   of a simulation, are off by as much as single and double bonds differ,
//!   and charges and tautomers cannot be told from heavy atoms.

const std = @import("std");
const vec = @import("vec.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;

pub const Atom = struct {
    pos: Vec3,
    /// Upper case, padded with a space.
    element: [2]u8,
    /// How many hydrogens it has, where that is known.
    hydrogens: ?u8 = null,
};

pub const Bond = struct { a: u32, b: u32, order: u8 = 1 };

const Element = enum { b, c, n, o, f, si, p, s, cl, as, se, br, i, te, other };

fn elementOf(symbol: [2]u8) Element {
    const names = [_]struct { *const [2]u8, Element }{
        .{ "C ", .c },  .{ "N ", .n }, .{ "O ", .o }, .{ "S ", .s },  .{ "P ", .p },  .{ "F ", .f },  .{ "CL", .cl },
        .{ "BR", .br }, .{ "I ", .i }, .{ "B ", .b }, .{ "SI", .si }, .{ "SE", .se }, .{ "AS", .as }, .{ "TE", .te },
    };
    for (names) |one| {
        if (std.mem.eql(u8, one[0], &symbol)) return one[1];
    }
    return .other;
}

/// Radius of an atom in a covalent bond (Cordero et al. 2008), in Angstroms;
/// `null` for a metal, a hydrogen or what is not known.
pub fn radius(symbol: [2]u8) ?f32 {
    return switch (elementOf(symbol)) {
        .b => 0.84,
        .c => 0.76,
        .n => 0.71,
        .o => 0.66,
        .f => 0.57,
        .si => 1.11,
        .p => 1.07,
        .s => 1.05,
        .cl => 1.02,
        .as => 1.19,
        .se => 1.20,
        .br => 1.20,
        .i => 1.39,
        .te => 1.38,
        .other => null,
    };
}

/// Whether an element is bonded within its covalent radius; a metal is not.
pub fn covalent(element: [2]u8) bool {
    return radius(element) != null;
}

/// Two atoms closer than this are bonded, in Angstroms: a little more than
/// their radii together, or for a metal as far as it is coordinated.
pub fn reach(a: [2]u8, b: [2]u8) f32 {
    return (radius(a) orelse return 2.75) + (radius(b) orelse return 2.75) + 0.4;
}

/// The pairs of `atoms` close enough to be bonded (`reach`), the lower index
/// first, in the order of both. `atoms` have a `pos` and an `element`.
pub fn closePairs(arena: Allocator, atoms: anytype) Allocator.Error![][2]u32 {
    var out: std.ArrayList([2]u32) = .empty;
    if (atoms.len <= 512) {
        for (atoms, 0..) |a, i| {
            for (atoms[i + 1 ..], i + 1..) |b, j| {
                if (vec.distance(a.pos, b.pos) < reach(a.element, b.element)) try out.append(arena, .{ @intCast(i), @intCast(j) });
            }
        }
        return out.items;
    }
    // Every pair of a large group would take too long: look in the cells
    // around each atom's, of a grid as wide as the farthest two may be.
    var size: f32 = 1;
    for (atoms) |atom| size = @max(size, reach(atom.element, atom.element));
    const cellOf = struct {
        fn of(p: Vec3, by: f32) [3]i32 {
            return .{ vec.cell(p[0] / by), vec.cell(p[1] / by), vec.cell(p[2] / by) };
        }
    }.of;
    var cells: std.AutoHashMapUnmanaged([3]i32, std.ArrayList(u32)) = .empty;
    for (atoms, 0..) |atom, i| {
        const entry = try cells.getOrPutValue(arena, cellOf(atom.pos, size), .empty);
        try entry.value_ptr.append(arena, @intCast(i));
    }
    for (atoms, 0..) |a, i| {
        const from = out.items.len;
        const home = cellOf(a.pos, size);
        for (0..27) |k| {
            const step = [3]i32{ @as(i32, @intCast(k % 3)) - 1, @as(i32, @intCast(k / 3 % 3)) - 1, @as(i32, @intCast(k / 9)) - 1 };
            const near = cells.get(.{ home[0] +| step[0], home[1] +| step[1], home[2] +| step[2] }) orelse continue;
            for (near.items) |j| {
                if (j > i and vec.distance(a.pos, atoms[j].pos) < reach(a.element, atoms[j].element)) try out.append(arena, .{ @intCast(i), j });
            }
        }
        std.mem.sort([2]u32, out.items[from..], {}, struct {
            fn before(_: void, x: [2]u32, y: [2]u32) bool {
                return x[1] < y[1];
            }
        }.before);
    }
    return out.items;
}

test "the close pairs of a large group are those of all its pairs" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var random: std.Random.DefaultPrng = .init(7);
    const atoms = try arena.alloc(Atom, 900);
    for (atoms, 0..) |*atom, i| atom.* = .{
        .pos = .{ random.random().float(f32) * 20 - 10, random.random().float(f32) * 20 - 10, random.random().float(f32) * 20 - 10 },
        .element = if (i % 97 == 0) "ZN".* else if (i % 5 == 0) "I ".* else "C ".*,
    };
    const found = try closePairs(arena, atoms);
    var at: usize = 0;
    for (atoms, 0..) |a, i| for (atoms[i + 1 ..], i + 1..) |b, j| {
        if (vec.distance(a.pos, b.pos) >= reach(a.element, b.element)) continue;
        try std.testing.expectEqual([2]u32{ @intCast(i), @intCast(j) }, found[at]);
        at += 1;
    };
    try std.testing.expectEqual(at, found.len);
    try std.testing.expect(at > 900);
}

/// What speaks for or against a double bond, in units of log odds, and the
/// lengths halfway between a single and a double bond, in Angstroms. The
/// values are those that gave most of 3,667 ligands of the PDB the bonds the
/// dictionary says; of 3,726 others they gave 86 % theirs.
pub const Weights = struct {
    cc: f32 = 1.41,
    cn: f32 = 1.38,
    co: f32 = 1.3,
    cs: f32 = 1.7,
    nn: f32 = 1.35,
    no: f32 = 1.31,
    /// Per Angstrom.
    slope: f32 = 22.5,
    most: f32 = 3.5,
    /// Against a double bond about which the atoms are not flat, per
    /// degree from `bend` on.
    twist: f32 = 0.085,
    bend: f32 = 11,
    /// A carbon with three neighbours: how far it may be from their plane,
    /// and what each Angstrom less or more says.
    lift: f32 = 0.235,
    lift_slope: f32 = 29,
    lift_most: f32 = 7.5,
    /// A carbon with two: the angle, and what each degree says.
    angle: f32 = 116,
    angle_slope: f32 = 0.25,
    angle_most: f32 = 2.5,
    /// An atom of a small ring: how far the ring may be from flat, in
    /// degrees, and what each says.
    pucker: f32 = 15,
    pucker_slope: f32 = 0.2,
    pucker_most: f32 = 3,
    /// Against a double bond at a nitrogen with three neighbours, and at an
    /// oxygen or a sulfur with two.
    charged: f32 = 3,
    onium: f32 = 9,
};

/// The most atoms joined by possible double bonds that are looked at.
const component_most = 120;
/// Ways to go on that are kept at any time.
const beam = 4096;

const Site = struct {
    element: Element,
    /// Its bonds that are not to metals: `Perceiver.ways[first..][0..degree]`.
    first: u32 = 0,
    degree: u32 = 0,
    /// It has all the bonds it can have.
    done: bool = false,
    /// For a double bond here.
    bias: f32 = 0,
};

const Way = struct { to: u32, bond: u32 };

const Perceiver = struct {
    atoms: []const Atom,
    bonds: []Bond,
    sites: []Site,
    ways: []Way,
    weights: Weights,

    fn waysOf(self: *const Perceiver, i: usize) []const Way {
        const site = self.sites[i];
        return self.ways[site.first..][0..site.degree];
    }

    fn long(self: *const Perceiver, bond: u32) f32 {
        return vec.distance(self.atoms[self.bonds[bond].a].pos, self.atoms[self.bonds[bond].b].pos);
    }

    fn set(self: *Perceiver, bond: u32, order: u8) void {
        self.bonds[bond].order = order;
        self.sites[self.bonds[bond].a].done = true;
        self.sites[self.bonds[bond].b].done = true;
    }

    /// Whether the hydrogens leave atom `i` room for `extra` more bonds.
    fn room(self: *const Perceiver, i: usize, extra: u32) bool {
        const hydrogens = self.atoms[i].hydrogens orelse return true;
        const most: u32 = switch (self.sites[i].element) {
            .c, .n => 4,
            .o => 2,
            else => return true,
        };
        return self.sites[i].degree + hydrogens + extra <= most;
    }

    /// The angle at `i` between its two bonds, in degrees.
    fn angleAt(self: *const Perceiver, i: usize) f32 {
        const ways = self.waysOf(i);
        const p = self.atoms[i].pos;
        const u = vec.normalizeOr(vec.sub(self.atoms[ways[0].to].pos, p), .{ 1, 0, 0 });
        const v = vec.normalizeOr(vec.sub(self.atoms[ways[1].to].pos, p), .{ 1, 0, 0 });
        return std.math.radiansToDegrees(std.math.acos(std.math.clamp(vec.dot(u, v), -1, 1)));
    }

    /// How far `i` is from the plane of its three neighbours.
    fn liftOf(self: *const Perceiver, i: usize) f32 {
        const ways = self.waysOf(i);
        const a = self.atoms[ways[0].to].pos;
        const b = self.atoms[ways[1].to].pos;
        const c = self.atoms[ways[2].to].pos;
        const normal = vec.normalizeOr(vec.cross(vec.sub(b, a), vec.sub(c, a)), .{ 0, 0, 0 });
        return @abs(vec.dot(normal, vec.sub(self.atoms[i].pos, a)));
    }

    /// How far from flat the atoms about a bond are, in degrees: the most
    /// that a torsion about it is from 0 or 180.
    fn twistOf(self: *const Perceiver, bond: u32) f32 {
        const a = self.bonds[bond].a;
        const b = self.bonds[bond].b;
        const axis = vec.normalizeOr(vec.sub(self.atoms[b].pos, self.atoms[a].pos), .{ 1, 0, 0 });
        var worst: f32 = 0;
        for (self.waysOf(a)) |one| {
            if (one.to == b) continue;
            const u = across(vec.sub(self.atoms[one.to].pos, self.atoms[a].pos), axis) orelse continue;
            for (self.waysOf(b)) |two| {
                if (two.to == a or two.to == one.to) continue;
                const v = across(vec.sub(self.atoms[two.to].pos, self.atoms[b].pos), axis) orelse continue;
                worst = @max(worst, std.math.radiansToDegrees(std.math.acos(std.math.clamp(@abs(vec.dot(u, v)), 0, 1))));
            }
        }
        return worst;
    }

    /// Phosphates, sulfones and their like.
    fn hypervalent(self: *Perceiver) void {
        for (self.sites, 0..) |*site, i| {
            const wanted: u32 = switch (site.element) {
                .p, .as => if (site.degree >= 3) 1 else 0,
                .s, .se, .te => if (site.degree == 4) 2 else if (site.degree == 3) 1 else 0,
                .cl, .br, .i => if (site.degree >= 2) site.degree - 1 else 0,
                else => 0,
            };
            for (0..wanted) |_| {
                var best: ?u32 = null;
                var least = std.math.inf(f32);
                for (self.waysOf(i)) |way| {
                    const end = self.sites[way.to];
                    if (end.done or end.degree != 1 or !self.room(way.to, 1)) continue;
                    // An oxygen before a sulfur or a nitrogen.
                    const length = self.long(way.bond) + @as(f32, switch (end.element) {
                        .o => 0,
                        .s, .se => 10,
                        .n => 20,
                        else => continue,
                    });
                    if (length < least) {
                        least = length;
                        best = way.bond;
                    }
                }
                self.set(best orelse break, 2);
            }
            // None of these has a double bond to carbon that is drawn so.
            if (site.degree >= 3 and site.element != .c and site.element != .n) site.done = true;
        }
    }

    /// Triple bonds, and the two double bonds of a linear atom.
    fn linear(self: *Perceiver) void {
        if (self.atoms.len == 2 and self.bonds.len == 1) {
            const a = self.sites[0].element;
            const b = self.sites[1].element;
            const length = self.long(0);
            if (length > 1.35) return;
            if (a == .o and b == .o or a == .n and b == .o or a == .o and b == .n) return self.set(0, 2);
            if ((a == .c or a == .n) and (b == .c or b == .n or b == .o) or a == .o and b == .c) {
                if (length < 1.25) self.set(0, 3);
            }
            return;
        }
        for (0..self.sites.len) |i| {
            const site = self.sites[i];
            if (site.done or site.degree != 2 or (site.element != .c and site.element != .n)) continue;
            if (!self.room(i, 2) or self.angleAt(i) < 155) continue;
            const ways = self.waysOf(i);
            const one = self.sites[ways[0].to];
            const two = self.sites[ways[1].to];
            if (site.element == .n) {
                if (one.element == .n and two.element == .n and !one.done and !two.done) {
                    self.set(ways[0].bond, 2);
                    self.set(ways[1].bond, 2);
                }
                continue;
            }
            const heavyEnd = struct {
                fn is(s: Site) bool {
                    return s.degree == 1 and (s.element == .o or s.element == .s or s.element == .se);
                }
            }.is;
            if ((heavyEnd(one) and (two.element == .n or heavyEnd(two))) or (heavyEnd(two) and one.element == .n)) {
                self.set(ways[0].bond, 2);
                self.set(ways[1].bond, 2);
                continue;
            }
            // A nitrogen that ends there, then the shorter side.
            var chosen: ?Way = null;
            var least = std.math.inf(f32);
            for (ways) |way| {
                const end = self.sites[way.to];
                if (end.done or !self.room(way.to, 2)) continue;
                if (!(end.element == .n and end.degree == 1) and !(end.element == .c and end.degree <= 2)) continue;
                const length = self.long(way.bond) - @as(f32, if (end.element == .n) 1 else 0);
                if (length < least) {
                    least = length;
                    chosen = way;
                }
            }
            const way = chosen orelse continue;
            const end = self.sites[way.to];
            if (self.long(way.bond) > 1.3) continue;
            if (end.element == .c and end.degree == 2 and self.angleAt(way.to) < 145) continue;
            self.set(way.bond, 3);
        }
    }

    /// What speaks for a double bond, or `null` where there can be none.
    fn double(self: *const Perceiver, bond: u32) ?f32 {
        const w = &self.weights;
        const a = self.bonds[bond].a;
        const b = self.bonds[bond].b;
        const ends = [2]Site{ self.sites[a], self.sites[b] };
        if (ends[0].done or ends[1].done) return null;
        var against: f32 = 0;
        for (ends, [2]u32{ a, b }, [2]u32{ b, a }) |end, i, other| {
            if (!self.room(i, 1)) return null;
            switch (end.element) {
                .c => if (end.degree > 3) return null,
                .n => {
                    if (end.degree > 3) return null;
                    // A nitro group and an N-oxide are written with charges.
                    if (end.degree == 3 and !self.oxide(i)) against += w.charged;
                    if (end.degree == 3 and self.oxide(i) and self.sites[other].element == .o and !self.nitro(i)) return null;
                },
                .o => if (end.degree > 1) {
                    against += w.onium;
                },
                .s, .se => if (end.degree > 1) {
                    against += w.onium;
                },
                else => return null,
            }
        }
        const x = @min(@backingInt(ends[0].element), @backingInt(ends[1].element));
        const y = @max(@backingInt(ends[0].element), @backingInt(ends[1].element));
        const first: Element = @fromBackingInt(x);
        const second: Element = @fromBackingInt(y);
        const middle: f32 = switch (first) {
            .c => switch (second) {
                .c => w.cc,
                .n => w.cn,
                .o => w.co,
                .s => w.cs,
                .se => w.cs + 0.15,
                else => return null,
            },
            .n => switch (second) {
                .n => w.nn,
                .o => w.no,
                else => return null,
            },
            else => return null,
        };
        const length = self.long(bond);
        const short = std.math.clamp((middle - length) * w.slope, -w.most, w.most);
        const turned = w.twist * @max(0, self.twistOf(bond) - w.bend);
        return short - turned - against;
    }

    /// The largest torsion in the smallest ring through `i`, an atom with
    /// two neighbours; `null` where there is none of at most seven atoms.
    fn puckerOf(self: *const Perceiver, i: usize) ?f32 {
        const ways = self.waysOf(i);
        var path: [7]u32 = undefined;
        path[0] = @intCast(i);
        path[1] = ways[0].to;
        const size = for (3..8) |size| {
            if (self.closes(path[0..size], 2, ways[1].to)) break size;
        } else return null;
        var worst: f32 = 0;
        for (0..size) |k| {
            const p = [4]Vec3{
                self.atoms[path[k]].pos,              self.atoms[path[(k + 1) % size]].pos,
                self.atoms[path[(k + 2) % size]].pos, self.atoms[path[(k + 3) % size]].pos,
            };
            const axis = vec.normalizeOr(vec.sub(p[2], p[1]), .{ 1, 0, 0 });
            const u = across(vec.sub(p[0], p[1]), axis) orelse continue;
            const v = across(vec.sub(p[3], p[2]), axis) orelse continue;
            worst = @max(worst, std.math.radiansToDegrees(std.math.acos(std.math.clamp(vec.dot(u, v), -1, 1))));
        }
        return worst;
    }

    /// Fills `path` from `at` on so that it ends in `end`.
    fn closes(self: *const Perceiver, path: []u32, at: usize, end: u32) bool {
        for (self.waysOf(path[at - 1])) |way| {
            if (std.mem.indexOfScalar(u32, path[0..at], way.to) != null) continue;
            path[at] = way.to;
            if (at + 1 == path.len) {
                if (way.to == end) return true;
            } else if (way.to != end and self.closes(path, at + 1, end)) return true;
        }
        return false;
    }

    fn oxide(self: *const Perceiver, i: usize) bool {
        for (self.waysOf(i)) |way| {
            if (self.sites[way.to].element == .o and self.sites[way.to].degree == 1) return true;
        }
        return false;
    }

    fn nitro(self: *const Perceiver, i: usize) bool {
        var n: usize = 0;
        for (self.waysOf(i)) |way| {
            if (self.sites[way.to].element == .o and self.sites[way.to].degree == 1) n += 1;
        }
        return n >= 2;
    }

    fn biasOf(self: *const Perceiver, i: usize) f32 {
        const w = &self.weights;
        const site = self.sites[i];
        if (self.atoms[i].hydrogens) |hydrogens| {
            if (site.element == .c) return if (site.degree + hydrogens <= 3) 12 else -12;
            if (site.element == .o and site.degree + hydrogens < 2) return 1;
            if (site.element == .n and site.degree + hydrogens < 3) return 3;
            return 0;
        }
        if (site.element != .c) return 0;
        return switch (site.degree) {
            3 => std.math.clamp((w.lift - self.liftOf(i)) * w.lift_slope, -w.lift_most, w.lift_most),
            2 => if (self.puckerOf(i)) |pucker|
                std.math.clamp((w.pucker - pucker) * w.pucker_slope, -w.pucker_most, w.pucker_most)
            else
                std.math.clamp((self.angleAt(i) - w.angle) * w.angle_slope, -w.angle_most, w.angle_most),
            else => 0,
        };
    }
};

fn across(d: Vec3, axis: Vec3) ?Vec3 {
    const flat = vec.sub(d, vec.scale(axis, vec.dot(d, axis)));
    const length = vec.length(flat);
    // Straight on: it says nothing of how the bond is turned.
    if (length < 0.3) return null;
    return vec.scale(flat, 1 / length);
}

/// Sets the order of every bond.
pub fn orders(gpa: Allocator, atoms: []const Atom, bonds: []Bond, weights: Weights) Allocator.Error!void {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const sites = try arena.alloc(Site, atoms.len);
    for (sites, atoms) |*site, atom| site.* = .{ .element = elementOf(atom.element) };
    for (bonds) |*bond| {
        bond.order = 1;
        if (sites[bond.a].element == .other or sites[bond.b].element == .other) continue;
        sites[bond.a].degree += 1;
        sites[bond.b].degree += 1;
    }
    var total: u32 = 0;
    for (sites) |*site| {
        site.first = total;
        total += site.degree;
        site.degree = 0;
    }
    const ways = try arena.alloc(Way, total);
    for (bonds, 0..) |bond, k| {
        if (sites[bond.a].element == .other or sites[bond.b].element == .other) continue;
        for ([2]u32{ bond.a, bond.b }, [2]u32{ bond.b, bond.a }) |i, j| {
            ways[sites[i].first + sites[i].degree] = .{ .to = j, .bond = @intCast(k) };
            sites[i].degree += 1;
        }
    }
    var self: Perceiver = .{ .atoms = atoms, .bonds = bonds, .sites = sites, .ways = ways, .weights = weights };
    self.hypervalent();
    self.linear();
    for (sites, 0..) |*site, i| site.bias = self.biasOf(i);

    // What is left, one connected set of possible double bonds at a time.
    const gains = try arena.alloc(?f32, bonds.len);
    for (gains, 0..) |*gain, k| gain.* = self.double(@intCast(k));
    const place = try arena.alloc(u32, atoms.len);
    @memset(place, std.math.maxInt(u32));
    var order: std.ArrayList(u32) = .empty;
    for (0..atoms.len) |root| {
        if (place[root] != std.math.maxInt(u32)) continue;
        order.clearRetainingCapacity();
        place[root] = 0;
        try order.append(arena, @intCast(root));
        var next: usize = 0;
        while (next < order.items.len) : (next += 1) {
            for (self.waysOf(order.items[next])) |way| {
                // A bond that is hopeless at both its ends joins nothing.
                const gain = gains[way.bond] orelse continue;
                if (gain + sites[order.items[next]].bias + sites[way.to].bias <= 0) continue;
                if (place[way.to] != std.math.maxInt(u32)) continue;
                place[way.to] = @intCast(order.items.len);
                try order.append(arena, way.to);
            }
        }
        if (order.items.len < 2 or order.items.len > component_most) continue;
        try match(arena, &self, order.items, place, gains);
    }
}

/// One way to have placed the double bonds of the atoms gone through.
const State = struct {
    /// Atoms further on that have theirs, by their place.
    taken: u128,
    score: f32,
    /// The state this comes from, and the bond made since, if any.
    from: u32,
    bond: u32,
};

/// Places the double bonds among `order`, atoms that are connected, so that
/// the sum of their gains and of the biases of the atoms that have one is
/// the largest. Atoms are gone through in turn; all that matters of what
/// came before is which of the atoms further on have their double bond.
fn match(arena: Allocator, self: *Perceiver, order: []const u32, place: []const u32, gains: []const ?f32) Allocator.Error!void {
    const none = std.math.maxInt(u32);
    var states: std.ArrayList(State) = .empty;
    try states.append(arena, .{ .taken = 0, .score = 0, .from = none, .bond = none });
    var first: usize = 0;
    var seen: std.AutoArrayHashMapUnmanaged(u128, State) = .empty;
    for (order, 0..) |i, at| {
        const here = @as(u128, 1) << @intCast(at);
        seen.clearRetainingCapacity();
        const last = states.items.len;
        for (first..last) |k| {
            const state = states.items[k];
            const open = state.taken & here == 0;
            try offer(arena, &seen, .{ .taken = state.taken & ~here, .score = state.score, .from = @intCast(k), .bond = none });
            if (!open) continue;
            for (self.waysOf(i)) |way| {
                const gain = gains[way.bond] orelse continue;
                const there = place[way.to];
                if (there == none or there >= order.len or order[there] != way.to or there <= at) continue;
                const bit = @as(u128, 1) << @intCast(there);
                if (state.taken & bit != 0) continue;
                const worth = gain + self.sites[i].bias + self.sites[way.to].bias;
                try offer(arena, &seen, .{ .taken = state.taken | bit, .score = state.score + worth, .from = @intCast(k), .bond = way.bond });
            }
        }
        first = last;
        try states.appendSlice(arena, seen.values());
        if (states.items.len - first > beam) {
            std.mem.sort(State, states.items[first..], {}, struct {
                fn better(_: void, a: State, b: State) bool {
                    if (a.score != b.score) return a.score > b.score;
                    return a.taken < b.taken;
                }
            }.better);
            states.shrinkRetainingCapacity(first + beam);
        }
    }
    var best = first;
    for (first..states.items.len) |k| {
        if (states.items[k].score > states.items[best].score) best = k;
    }
    var at = states.items[best];
    while (true) {
        if (at.bond != none) self.bonds[at.bond].order = 2;
        if (at.from == none) break;
        at = states.items[at.from];
    }
}

fn offer(arena: Allocator, seen: *std.AutoArrayHashMapUnmanaged(u128, State), state: State) Allocator.Error!void {
    const entry = try seen.getOrPut(arena, state.taken);
    if (!entry.found_existing or state.score > entry.value_ptr.score) entry.value_ptr.* = state;
}

/// Bonds atoms by distance, tells the orders and returns them pair by pair.
fn told(atoms: []const Atom, bonds: *[64]Bond) ![]Bond {
    var n: usize = 0;
    for (atoms, 0..) |a, i| {
        for (atoms[i + 1 ..], i + 1..) |b, j| {
            if (vec.distance(a.pos, b.pos) >= reach(a.element, b.element)) continue;
            bonds[n] = .{ .a = @intCast(i), .b = @intCast(j) };
            n += 1;
        }
    }
    try orders(std.testing.allocator, atoms, bonds[0..n], .{});
    return bonds[0..n];
}

fn ring(comptime n: usize, side: f32, pucker: f32) [n]Atom {
    var out: [n]Atom = undefined;
    const r = side / (2 * @sin(std.math.pi / @as(f32, n)));
    for (&out, 0..) |*atom, i| {
        const angle = 2 * std.math.pi * @as(f32, @floatFromInt(i)) / @as(f32, n);
        atom.* = .{ .pos = .{ r * @cos(angle), r * @sin(angle), if (i % 2 == 0) pucker else -pucker }, .element = "C ".* };
    }
    return out;
}

test "a flat ring has double bonds in turn, a puckered one none" {
    var bonds: [64]Bond = undefined;
    const benzene = ring(6, 1.39, 0);
    var doubles: [6]u8 = @splat(0);
    for (try told(&benzene, &bonds)) |bond| {
        doubles[bond.a] += bond.order - 1;
        doubles[bond.b] += bond.order - 1;
    }
    try std.testing.expectEqual([6]u8{ 1, 1, 1, 1, 1, 1 }, doubles);
    const cyclohexane = ring(6, 1.46, 0.25);
    for (try told(&cyclohexane, &bonds)) |bond| try std.testing.expectEqual(@as(u8, 1), bond.order);
}

test "acids, sulfates and nitriles are written as they usually are" {
    var bonds: [64]Bond = undefined;
    const acetate = [_]Atom{
        .{ .pos = .{ 0, 0, 0 }, .element = "C ".* },       .{ .pos = .{ 1.51, 0, 0 }, .element = "C ".* },
        .{ .pos = .{ 2.13, 1.07, 0 }, .element = "O ".* }, .{ .pos = .{ 2.17, -1.12, 0 }, .element = "O ".* },
    };
    const a = try told(&acetate, &bonds);
    try std.testing.expectEqual(@as(usize, 3), a.len);
    // The shorter of the two.
    try std.testing.expectEqual([3]u8{ 1, 2, 1 }, [3]u8{ a[0].order, a[1].order, a[2].order });

    const d = 0.86;
    const sulfate = [_]Atom{
        .{ .pos = .{ 0, 0, 0 }, .element = "S ".* },   .{ .pos = .{ d, d, d }, .element = "O ".* },
        .{ .pos = .{ -d, -d, d }, .element = "O ".* }, .{ .pos = .{ -d, d, -d }, .element = "O ".* },
        .{ .pos = .{ d, -d, -d }, .element = "O ".* },
    };
    var doubles: usize = 0;
    for (try told(&sulfate, &bonds)) |bond| doubles += bond.order - 1;
    try std.testing.expectEqual(@as(usize, 2), doubles);

    const acetonitrile = [_]Atom{
        .{ .pos = .{ 0, 0, 0 }, .element = "C ".* }, .{ .pos = .{ 1.46, 0, 0 }, .element = "C ".* }, .{ .pos = .{ 2.61, 0, 0 }, .element = "N ".* },
    };
    const n = try told(&acetonitrile, &bonds);
    try std.testing.expectEqual([2]u8{ 1, 3 }, [2]u8{ n[0].order, n[1].order });
}

test "hydrogens decide where they are known" {
    var bonds: [64]Bond = undefined;
    // As long as a double bond is, but each carbon has its three.
    var pair = [_]Atom{ .{ .pos = .{ 0, 0, 0 }, .element = "C ".*, .hydrogens = 3 }, .{ .pos = .{ 1.36, 0, 0 }, .element = "C ".*, .hydrogens = 3 } };
    try std.testing.expectEqual(@as(u8, 1), (try told(&pair, &bonds))[0].order);
    for (&pair) |*atom| atom.hydrogens = 2;
    pair[1].pos[0] = 1.45;
    try std.testing.expectEqual(@as(u8, 2), (try told(&pair, &bonds))[0].order);
}
