//! Bonds inside hetero groups.
//!
//! Where the entry carries the bonds of a component (`chem_comp_bond`, which
//! current wwPDB files do), a hetero group of that component is bonded as
//! the dictionary says, with its bond orders. Otherwise bonds are inferred
//! from distance: two atoms of the same group are bonded when they are
//! closer than 1.95 A, or 2.75 A when either is heavier than fluorine (S, P,
//! halogens, metals), and every such bond counts as single. The inference is
//! a drawing heuristic: it draws coordination to a metal as bonds and can
//! miss an unusually long bond.
//!
//! Bonds between groups (a glycan's links, a ligand's covalent attachment)
//! are not drawn either way.

const std = @import("std");
const structure = @import("structure.zig");
const style = @import("style.zig");
const vec = @import("vec.zig");

const Vec3 = vec.Vec3;

pub const Bond = struct {
    a: u32,
    b: u32,
    /// 1, 2 or 3.
    order: u8 = 1,
};

/// Returns bonds as index pairs into `s.atoms`. Only hetero atoms are bonded.
pub fn find(gpa: std.mem.Allocator, s: *const structure.Structure) std.mem.Allocator.Error![]Bond {
    const atoms = s.atoms;
    var out: std.ArrayList(Bond) = .empty;
    errdefer out.deinit(gpa);
    var by_name: std.AutoHashMapUnmanaged(u32, u32) = .empty;
    defer by_name.deinit(gpa);

    var start: usize = 0;
    while (start < atoms.len) {
        var end = start + 1;
        while (end < atoms.len and atoms[end].group == atoms[start].group) end += 1;
        defer start = end;
        if (!atoms[start].hetero or end - start < 2) continue;

        const known = s.componentBonds(atoms[start].comp_key);
        if (known.len > 0) {
            by_name.clearRetainingCapacity();
            for (start..end) |i| try by_name.put(gpa, atoms[i].name_key, @intCast(i));
            for (known) |bond| {
                const a = by_name.get(bond.a) orelse continue;
                const b = by_name.get(bond.b) orelse continue;
                try out.append(gpa, .{ .a = a, .b = b, .order = bond.order });
            }
            continue;
        }
        // Groups beyond a few hundred atoms are not ligands worth the
        // quadratic search (and do not occur as single residues).
        if (end - start > 512) continue;
        for (start..end) |i| {
            for (i + 1..end) |j| {
                const heavy = style.isMetalOrHeavy(atoms[i].element) or style.isMetalOrHeavy(atoms[j].element);
                const limit: f32 = if (heavy) 2.75 else 1.95;
                if (vec.distance(atoms[i].pos, atoms[j].pos) < limit) {
                    try out.append(gpa, .{ .a = @intCast(i), .b = @intCast(j) });
                }
            }
        }
    }
    return out.toOwnedSlice(gpa);
}

/// Whether `atoms[index]` is the only atom of its group, as an ion is.
pub fn isLone(atoms: []const structure.Atom, index: usize) bool {
    const group = atoms[index].group;
    if (index > 0 and atoms[index - 1].group == group) return false;
    if (index + 1 < atoms.len and atoms[index + 1].group == group) return false;
    return true;
}

/// Where the sticks of a bond lie relative to the line between its atoms:
/// one offset per stick.
pub const Offsets = struct {
    items: [3]Vec3 = undefined,
    len: usize = 0,

    pub fn slice(self: *const Offsets) []const Vec3 {
        return self.items[0..self.len];
    }
};

/// A single bond is one stick on the axis from `pa` to `pb`. The sticks of a
/// double or triple bond are `gap` apart, spread toward `neighbour` (an atom
/// bonded to either end) so that they lie in the plane the bond shares with
/// it, as a structural formula draws them; without a usable neighbour they
/// are spread across the picture. Positions are in view space.
pub fn offsets(pa: Vec3, pb: Vec3, order: u8, neighbour: ?Vec3, gap: f32) Offsets {
    var out: Offsets = .{};
    if (order <= 1) {
        out.items[0] = .{ 0, 0, 0 };
        out.len = 1;
        return out;
    }
    const axis = vec.normalizeOr(vec.sub(pb, pa), .{ 1, 0, 0 });
    var spread: Vec3 = vec.normalizeOr(vec.cross(axis, .{ 0, 0, 1 }), .{ 0, 1, 0 });
    if (neighbour) |n| {
        const toward = vec.sub(n, pa);
        // The part of the neighbour's direction that is across the bond.
        const across = vec.sub(toward, vec.scale(axis, vec.dot(toward, axis)));
        if (vec.length(across) > 0.2) spread = vec.normalizeOr(across, spread);
    }
    if (order == 2) {
        out.items[0] = vec.scale(spread, 0.5 * gap);
        out.items[1] = vec.scale(spread, -0.5 * gap);
        out.len = 2;
    } else {
        out.items[0] = .{ 0, 0, 0 };
        out.items[1] = vec.scale(spread, 0.7 * gap);
        out.items[2] = vec.scale(spread, -0.7 * gap);
        out.len = 3;
    }
    return out;
}

/// An atom bonded to either end of `list[index]` other than through that
/// bond itself: the neighbour `offsets` wants. Bonds of one group are
/// consecutive in what `find` returns, so only those nearby are searched.
pub fn neighbourOf(list: []const Bond, index: usize) ?u32 {
    const bond = list[index];
    const from = index -| 256;
    const to = @min(list.len, index + 256);
    for (list[from..to], from..) |other, i| {
        if (i == index) continue;
        if (other.a == bond.a or other.a == bond.b) return other.b;
        if (other.b == bond.a or other.b == bond.b) return other.a;
    }
    return null;
}

test "find bonds within a hetero group only" {
    const atoms = [_]structure.Atom{
        .{ .pos = .{ 0, 0, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = true, .group = 1 },
        .{ .pos = .{ 1.5, 0, 0 }, .element = "O ".*, .chain = 0, .entity = 0, .hetero = true, .group = 1 },
        .{ .pos = .{ 1.5, 1.4, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = true, .group = 2 },
        .{ .pos = .{ 0, 1.4, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 3 },
    };
    var s: structure.Structure = .{ .arena = std.heap.ArenaAllocator.init(std.testing.allocator) };
    defer s.deinit();
    s.atoms = @constCast(&atoms);
    const found = try find(std.testing.allocator, &s);
    defer std.testing.allocator.free(found);
    try std.testing.expectEqual(@as(usize, 1), found.len);
    try std.testing.expectEqual(@as(u32, 0), found[0].a);
    try std.testing.expectEqual(@as(u32, 1), found[0].b);
    try std.testing.expectEqual(@as(u8, 1), found[0].order);
    try std.testing.expect(isLone(&atoms, 2));
    try std.testing.expect(!isLone(&atoms, 0));
}

test "a double bond is two sticks spread toward the neighbour" {
    const two = offsets(.{ 0, 0, 0 }, .{ 1, 0, 0 }, 2, .{ -0.5, 0, 1 }, 0.4);
    try std.testing.expectEqual(@as(usize, 2), two.len);
    // The neighbour is off along z, so the sticks are spread along z.
    try std.testing.expectApproxEqAbs(@as(f32, 0.2), two.items[0][2], 1e-5);
    try std.testing.expectApproxEqAbs(@as(f32, -0.2), two.items[1][2], 1e-5);
    try std.testing.expectEqual(@as(usize, 1), offsets(.{ 0, 0, 0 }, .{ 1, 0, 0 }, 1, null, 0.4).len);
}
