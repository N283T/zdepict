//! Bonds inside hetero groups.
//!
//! Where the entry carries the bonds of a component (`chem_comp_bond`, which
//! current wwPDB files do), a hetero group of that component is bonded as
//! the dictionary says, with its bond orders. Otherwise bonds are inferred
//! from distance: two atoms of the same group are bonded when they are
//! closer than their covalent radii and 0.4 A, or 2.75 A when either is a
//! metal, with the orders `dictionary.zig` finds. The inference is a drawing
//! heuristic: it draws coordination to a metal as bonds and can miss an
//! unusually long bond.
//!
//! Bonds between residues come from the entry's `struct_conn`
//! (`Structure.links`): a glycan's linkages, a ligand's covalent attachment,
//! disulfide bridges and coordination to a metal. Where such a link ends on
//! a polymer residue, which a cartoon draws no atoms of, the part of that
//! residue from the linked atom up to its trace atom (`CA`, or `P`/`C4'`) is
//! bonded too, so that the link is seen to reach the chain: the side chain
//! of a glycosylated asparagine, both cysteines of a disulfide, the
//! histidine under a haem's iron. `Found.shown` lists those polymer atoms.
//!
//! A pocket is shown the same way. With a distance given, a polymer residue
//! with any atom that close to an atom of a hetero group has its side chain
//! bonded up to the trace atom: an amino acid from `CB` on (so a glycine
//! shows nothing, and a contact made by the backbone alone shows the side
//! chain all the same), a nucleotide whole, from the atom nearest the group.

const std = @import("std");
const dictionary = @import("dictionary.zig");
const perceive = @import("perceive.zig");
const structure = @import("structure.zig");
const style = @import("style.zig");
const vec = @import("vec.zig");

const Vec3 = vec.Vec3;

pub const Kind = enum {
    /// Inside one residue.
    inner,
    /// Between residues: covalent (disulfides included), or to a metal.
    link,
    metal,
};

pub const Bond = struct {
    a: u32,
    b: u32,
    /// 1, 2 or 3.
    order: u8 = 1,
    kind: Kind = .inner,
};

pub const Found = struct {
    bonds: []Bond,
    /// Polymer atoms that take part in `bonds`, ascending.
    shown: []u32,

    pub fn deinit(self: *Found, gpa: std.mem.Allocator) void {
        gpa.free(self.bonds);
        gpa.free(self.shown);
    }
};

pub const Links = enum {
    /// Covalent links and coordination to metals.
    all,
    /// No coordination to metals.
    covalent,
    none,
};

/// Returns bonds as index pairs into `s.atoms`: those inside hetero groups,
/// then the links between residues with what they need of polymer residues.
pub fn find(gpa: std.mem.Allocator, s: *const structure.Structure, links: Links) std.mem.Allocator.Error!Found {
    return findWith(gpa, s, links, true, 0, &.{}, &.{});
}

/// As `find`; without `side_chains` a link to a polymer residue brings
/// nothing of that residue with it, for pictures that draw the polymer's
/// atoms anyway (see `polymer`), and `shown` is empty. `pocket` is the
/// distance in A within which a hetero atom brings a residue's side chain,
/// or 0 for none; `wanted` marks, by atom, residues that show theirs
/// wherever they are (empty for none). `hidden` marks, by atom, what is not
/// drawn (empty for nothing): a link to a hidden atom is left out with the
/// side chain it would bring, and a hidden hetero atom brings no side chain
/// within `pocket`. Nor does a water.
pub fn findWith(
    gpa: std.mem.Allocator,
    s: *const structure.Structure,
    links: Links,
    side_chains: bool,
    pocket: f32,
    wanted: []const bool,
    hidden: []const bool,
) std.mem.Allocator.Error!Found {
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
        const shape = dictionary.shape(atoms[start..end]);
        for (start..end) |i| {
            for (i + 1..end) |j| {
                if (vec.distance(atoms[i].pos, atoms[j].pos) < perceive.reach(atoms[i].element, atoms[j].element)) {
                    try out.append(gpa, .{ .a = @intCast(i), .b = @intCast(j), .order = s.toldOrder(shape, atoms[i], atoms[j]) });
                }
            }
        }
    }
    var shown: std.ArrayList(u32) = .empty;
    errdefer shown.deinit(gpa);
    var seen: std.AutoHashMapUnmanaged(u64, void) = .empty;
    defer seen.deinit(gpa);
    var marked: std.AutoHashMapUnmanaged(u32, void) = .empty;
    defer marked.deinit(gpa);
    if (links != .none and s.links.len > 0) {
        for (s.links) |link| {
            if (link.kind == .metal and links == .covalent) continue;
            if (link.a >= atoms.len or link.b >= atoms.len) continue;
            if (hidden.len > 0 and (hidden[link.a] or hidden[link.b])) continue;
            // A link along the chain (a modified residue's peptide bond) is
            // already what the cartoon shows.
            if (isBackboneLink(atoms[link.a], atoms[link.b])) continue;
            if ((try seen.getOrPut(gpa, pairKey(link.a, link.b))).found_existing) continue;
            try out.append(gpa, .{
                .a = link.a,
                .b = link.b,
                .order = link.order,
                .kind = if (link.kind == .metal) .metal else .link,
            });
            if (side_chains) {
                for ([_]u32{ link.a, link.b }) |end| {
                    if (!atoms[end].hetero) try reach(gpa, s, end, &out, &seen, &marked);
                }
            }
        }
    }
    if (side_chains and (pocket > 0 or wanted.len > 0)) try lining(gpa, s, pocket, wanted, hidden, &out, &seen, &marked);
    try shown.ensureTotalCapacity(gpa, marked.count());
    var it = marked.keyIterator();
    while (it.next()) |index| shown.appendAssumeCapacity(index.*);
    std.mem.sort(u32, shown.items, {}, std.sort.asc(u32));
    const bond_list = try out.toOwnedSlice(gpa);
    errdefer gpa.free(bond_list);
    return .{ .bonds = bond_list, .shown = try shown.toOwnedSlice(gpa) };
}

/// The bonds of the polymer itself, for pictures that draw its atoms:
/// inside every residue as its component records them, or else between
/// atoms closer than 1.95 A (2.2 A when either is heavier than fluorine),
/// and along the chain from each residue to the next of the same chain:
/// `C` to `N` closer than 1.9 A, `O3'` to `P` closer than 2.2 A. Every
/// bond counts as single.
pub fn polymer(gpa: std.mem.Allocator, s: *const structure.Structure) std.mem.Allocator.Error![]Bond {
    const atoms = s.atoms;
    var out: std.ArrayList(Bond) = .empty;
    errdefer out.deinit(gpa);
    var by_name: std.AutoHashMapUnmanaged(u32, u32) = .empty;
    defer by_name.deinit(gpa);

    // The atom of the residue before that the next one bonds to.
    var carbonyl: ?u32 = null;
    var o3: ?u32 = null;
    var start: usize = 0;
    while (start < atoms.len) {
        var end = start + 1;
        while (end < atoms.len and atoms[end].group == atoms[start].group) end += 1;
        defer start = end;
        if (atoms[start].hetero) {
            carbonyl = null;
            o3 = null;
            continue;
        }
        if (start > 0 and atoms[start - 1].chain != atoms[start].chain) {
            carbonyl = null;
            o3 = null;
        }
        var next_carbonyl: ?u32 = null;
        var next_o3: ?u32 = null;
        for (start..end) |i| {
            const index: u32 = @intCast(i);
            if (named(atoms[i], "C")) next_carbonyl = index;
            if (named(atoms[i], "O3'")) next_o3 = index;
            if (named(atoms[i], "N")) {
                if (carbonyl) |c| {
                    if (vec.distance(atoms[c].pos, atoms[i].pos) < 1.9) try out.append(gpa, .{ .a = c, .b = index });
                }
            }
            if (named(atoms[i], "P")) {
                if (o3) |o| {
                    if (vec.distance(atoms[o].pos, atoms[i].pos) < 2.2) try out.append(gpa, .{ .a = o, .b = index });
                }
            }
        }
        carbonyl = next_carbonyl;
        o3 = next_o3;
        if (end - start < 2) continue;

        const known = s.componentBonds(atoms[start].comp_key);
        if (known.len > 0) {
            by_name.clearRetainingCapacity();
            for (start..end) |i| try by_name.put(gpa, atoms[i].name_key, @intCast(i));
            for (known) |bond| {
                const a = by_name.get(bond.a) orelse continue;
                const b = by_name.get(bond.b) orelse continue;
                try out.append(gpa, .{ .a = a, .b = b });
            }
            continue;
        }
        if (end - start > 512) continue;
        for (start..end) |i| {
            for (i + 1..end) |j| {
                const heavy = style.isMetalOrHeavy(atoms[i].element) or style.isMetalOrHeavy(atoms[j].element);
                const limit: f32 = if (heavy) 2.2 else 1.95;
                if (vec.distance(atoms[i].pos, atoms[j].pos) < limit) {
                    try out.append(gpa, .{ .a = @intCast(i), .b = @intCast(j) });
                }
            }
        }
    }
    return out.toOwnedSlice(gpa);
}

fn pairKey(a: u32, b: u32) u64 {
    return (@as(u64, @min(a, b)) << 32) | @max(a, b);
}

fn named(atom: structure.Atom, comptime name: []const u8) bool {
    return atom.name_key == comptime structure.nameKey(name);
}

fn isBackboneLink(a: structure.Atom, b: structure.Atom) bool {
    if (a.hetero or b.hetero) return false;
    return (named(a, "C") and named(b, "N")) or (named(a, "N") and named(b, "C")) or
        (named(a, "O3'") and named(b, "P")) or (named(a, "P") and named(b, "O3'"));
}

/// Bonds the side chains of the polymer residues within `within` of a
/// hetero atom (see the top of the file), and of those `wanted` marks.
fn lining(
    gpa: std.mem.Allocator,
    s: *const structure.Structure,
    within: f32,
    wanted: []const bool,
    hidden: []const bool,
    out: *std.ArrayList(Bond),
    seen: *std.AutoHashMapUnmanaged(u64, void),
    marked: *std.AutoHashMapUnmanaged(u32, void),
) std.mem.Allocator.Error!void {
    const atoms = s.atoms;
    // Hetero atoms by the cell of a grid as wide as the distance.
    const Cell = [3]i32;
    const cellOf = struct {
        fn of(p: Vec3, size: f32) Cell {
            return .{ @import("vec.zig").cell(p[0] / size), @import("vec.zig").cell(p[1] / size), @import("vec.zig").cell(p[2] / size) };
        }
    }.of;
    var cells: std.AutoHashMapUnmanaged(Cell, std.ArrayList(u32)) = .empty;
    defer {
        var lists = cells.valueIterator();
        while (lists.next()) |list| list.deinit(gpa);
        cells.deinit(gpa);
    }
    if (within > 0) {
        for (atoms, 0..) |atom, i| {
            if (!atom.hetero or structure.isWater(atom) or (hidden.len > 0 and hidden[i])) continue;
            const entry = try cells.getOrPut(gpa, cellOf(atom.pos, within));
            if (!entry.found_existing) entry.value_ptr.* = .empty;
            try entry.value_ptr.append(gpa, @intCast(i));
        }
    }
    if (cells.count() == 0 and wanted.len == 0) return;

    var start: usize = 0;
    while (start < atoms.len) {
        var end = start + 1;
        while (end < atoms.len and atoms[end].group == atoms[start].group) end += 1;
        defer start = end;
        if (atoms[start].hetero) continue;
        // The residue's atom nearest a hetero atom, if any is near enough.
        var nearest: ?u32 = null;
        var nearest_d = within;
        var amino = false;
        var beta: ?u32 = null;
        for (start..end) |i| {
            if (named(atoms[i], "CA")) amino = true;
            if (named(atoms[i], "CB")) beta = @intCast(i);
            if (nearest == null and i < wanted.len and wanted[i]) nearest = @intCast(i);
            if (cells.count() == 0) continue;
            const home = cellOf(atoms[i].pos, within);
            var dx: i32 = -1;
            while (dx <= 1) : (dx += 1) {
                var dy: i32 = -1;
                while (dy <= 1) : (dy += 1) {
                    var dz: i32 = -1;
                    while (dz <= 1) : (dz += 1) {
                        const list = cells.get(.{ home[0] + dx, home[1] + dy, home[2] + dz }) orelse continue;
                        for (list.items) |other| {
                            const d = vec.distance(atoms[i].pos, atoms[other].pos);
                            if (d < nearest_d) {
                                nearest_d = d;
                                nearest = @intCast(i);
                            }
                        }
                    }
                }
            }
        }
        if (nearest == null) continue;
        const from = if (amino) (beta orelse continue) else nearest.?;
        try reach(gpa, s, from, out, seen, marked);
    }
}

/// Bonds the part of a polymer residue between `from` and its trace atom:
/// every atom reached from `from` without passing through the trace atom,
/// and the trace atom itself.
fn reach(
    gpa: std.mem.Allocator,
    s: *const structure.Structure,
    from: u32,
    out: *std.ArrayList(Bond),
    seen: *std.AutoHashMapUnmanaged(u64, void),
    marked: *std.AutoHashMapUnmanaged(u32, void),
) std.mem.Allocator.Error!void {
    const atoms = s.atoms;
    var start: usize = from;
    while (start > 0 and atoms[start - 1].group == atoms[from].group) start -= 1;
    var end: usize = from + 1;
    while (end < atoms.len and atoms[end].group == atoms[from].group) end += 1;
    const n = end - start;
    try marked.put(gpa, from, {});
    const max = 96;
    if (n > max) return;

    var trace: ?usize = null;
    inline for (.{ "CA", "P", "C4'" }) |name| {
        if (trace == null) {
            for (start..end) |i| {
                if (named(atoms[i], name)) {
                    trace = i - start;
                    break;
                }
            }
        }
    }

    // The residue's own bonds, as local index pairs.
    var pairs: std.ArrayList(Bond) = .empty;
    defer pairs.deinit(gpa);
    const known = s.componentBonds(atoms[start].comp_key);
    if (known.len > 0) {
        for (known) |bond| {
            var a: ?u32 = null;
            var b: ?u32 = null;
            for (start..end) |i| {
                if (atoms[i].name_key == bond.a) a = @intCast(i - start);
                if (atoms[i].name_key == bond.b) b = @intCast(i - start);
            }
            if (a != null and b != null) try pairs.append(gpa, .{ .a = a.?, .b = b.?, .order = bond.order });
        }
    } else {
        const shape = dictionary.shape(atoms[start..end]);
        for (start..end) |i| {
            for (i + 1..end) |j| {
                const heavy = style.isMetalOrHeavy(atoms[i].element) or style.isMetalOrHeavy(atoms[j].element);
                const limit: f32 = if (heavy) 2.2 else 1.95;
                if (vec.distance(atoms[i].pos, atoms[j].pos) < limit) {
                    try pairs.append(gpa, .{ .a = @intCast(i - start), .b = @intCast(j - start), .order = s.toldOrder(shape, atoms[i], atoms[j]) });
                }
            }
        }
    }

    var reached: [max]bool = @splat(false);
    var queue: [max]u32 = undefined;
    var head: usize = 0;
    var tail: usize = 0;
    reached[from - start] = true;
    queue[tail] = @intCast(from - start);
    tail += 1;
    while (head < tail) : (head += 1) {
        const at = queue[head];
        if (trace != null and at == trace.?) continue;
        for (pairs.items) |pair| {
            const other = if (pair.a == at) pair.b else if (pair.b == at) pair.a else continue;
            if (reached[other]) continue;
            reached[other] = true;
            queue[tail] = other;
            tail += 1;
        }
    }
    for (pairs.items) |pair| {
        if (!reached[pair.a] or !reached[pair.b]) continue;
        const a: u32 = @intCast(start + pair.a);
        const b: u32 = @intCast(start + pair.b);
        if ((try seen.getOrPut(gpa, pairKey(a, b))).found_existing) continue;
        try out.append(gpa, .{ .a = a, .b = b, .order = pair.order });
        try marked.put(gpa, a, {});
        try marked.put(gpa, b, {});
    }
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
    var all = try find(std.testing.allocator, &s, .all);
    defer all.deinit(std.testing.allocator);
    const found = all.bonds;
    try std.testing.expectEqual(@as(usize, 1), found.len);
    try std.testing.expectEqual(@as(u32, 0), found[0].a);
    try std.testing.expectEqual(@as(u32, 1), found[0].b);
    try std.testing.expectEqual(@as(u8, 1), found[0].order);
    try std.testing.expect(isLone(&atoms, 2));
    try std.testing.expect(!isLone(&atoms, 0));
}

test "the polymer's bonds run inside residues and along the chain" {
    const k = structure.nameKey;
    const atoms = [_]structure.Atom{
        .{ .pos = .{ 0, 0, 0 }, .element = "N ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1, .seq = 1, .name_key = k("N") },
        .{ .pos = .{ 1.46, 0, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1, .seq = 1, .name_key = k("CA") },
        .{ .pos = .{ 2.2, 1.3, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1, .seq = 1, .name_key = k("C") },
        .{ .pos = .{ 3.5, 1.3, 0 }, .element = "N ".*, .chain = 0, .entity = 0, .hetero = false, .group = 2, .seq = 2, .name_key = k("N") },
        .{ .pos = .{ 4.3, 2.5, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 2, .seq = 2, .name_key = k("CA") },
        // The next chain starts close by and is not bonded to this one.
        .{ .pos = .{ 5.2, 2.5, 0 }, .element = "N ".*, .chain = 1, .entity = 0, .hetero = false, .group = 3, .seq = 1, .name_key = k("N") },
    };
    var s: structure.Structure = .{ .arena = std.heap.ArenaAllocator.init(std.testing.allocator) };
    defer s.deinit();
    s.atoms = @constCast(&atoms);
    const found = try polymer(std.testing.allocator, &s);
    defer std.testing.allocator.free(found);
    // C-N along the chain, then N-CA and CA-C of the first residue and
    // N-CA of the second.
    try std.testing.expectEqual(@as(usize, 4), found.len);
    var along = false;
    for (found) |bond| along = along or (bond.a == 2 and bond.b == 3);
    try std.testing.expect(along);
}

test "a double bond is two sticks spread toward the neighbour" {
    const two = offsets(.{ 0, 0, 0 }, .{ 1, 0, 0 }, 2, .{ -0.5, 0, 1 }, 0.4);
    try std.testing.expectEqual(@as(usize, 2), two.len);
    // The neighbour is off along z, so the sticks are spread along z.
    try std.testing.expectApproxEqAbs(@as(f32, 0.2), two.items[0][2], 1e-5);
    try std.testing.expectApproxEqAbs(@as(f32, -0.2), two.items[1][2], 1e-5);
    try std.testing.expectEqual(@as(usize, 1), offsets(.{ 0, 0, 0 }, .{ 1, 0, 0 }, 1, null, 0.4).len);
}

test "a link to a polymer residue brings its side chain" {
    const k = structure.nameKey;
    const atoms = [_]structure.Atom{
        .{ .pos = .{ 0, 0, 0 }, .element = "N ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1, .seq = 1, .name_key = k("N") },
        .{ .pos = .{ 1.5, 0, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1, .seq = 1, .name_key = k("CA") },
        .{ .pos = .{ 3.0, 0, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1, .seq = 1, .name_key = k("CB") },
        .{ .pos = .{ 4.8, 0, 0 }, .element = "S ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1, .seq = 1, .name_key = k("SG") },
        .{ .pos = .{ 6.6, 0, 0 }, .element = "C ".*, .chain = 1, .entity = 1, .hetero = true, .group = 2, .name_key = k("C1") },
    };
    const links = [_]structure.Link{.{ .a = 3, .b = 4, .kind = .covalent }};
    var s: structure.Structure = .{ .arena = std.heap.ArenaAllocator.init(std.testing.allocator) };
    defer s.deinit();
    s.atoms = @constCast(&atoms);
    s.links = @constCast(&links);
    var found = try find(std.testing.allocator, &s, .all);
    defer found.deinit(std.testing.allocator);
    // The link, SG-CB and CB-CA; not CA-N, which is beyond the trace atom.
    try std.testing.expectEqual(@as(usize, 3), found.bonds.len);
    try std.testing.expectEqual(Kind.link, found.bonds[0].kind);
    try std.testing.expectEqualSlices(u32, &.{ 1, 2, 3 }, found.shown);
    var none = try find(std.testing.allocator, &s, .none);
    defer none.deinit(std.testing.allocator);
    try std.testing.expectEqual(@as(usize, 0), none.bonds.len);
}

test "a residue near a ligand shows its side chain" {
    const k = structure.nameKey;
    const atoms = [_]structure.Atom{
        // Near the ligand through its backbone only: the side chain all the same.
        .{ .pos = .{ 0, 0, 0 }, .element = "N ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1, .seq = 1, .name_key = k("N") },
        .{ .pos = .{ 1.5, 0, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1, .seq = 1, .name_key = k("CA") },
        .{ .pos = .{ 1.5, 1.5, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1, .seq = 1, .name_key = k("CB") },
        .{ .pos = .{ 1.5, 3.0, 0 }, .element = "O ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1, .seq = 1, .name_key = k("OG") },
        // A glycine has none to show.
        .{ .pos = .{ 0, 0, 3 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 2, .seq = 2, .name_key = k("CA") },
        // Too far.
        .{ .pos = .{ 30, 0, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 3, .seq = 3, .name_key = k("CA") },
        .{ .pos = .{ 31.5, 0, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 3, .seq = 3, .name_key = k("CB") },
        .{ .pos = .{ -3, 0, 0 }, .element = "C ".*, .chain = 1, .entity = 1, .hetero = true, .group = 4, .name_key = k("C1") },
    };
    var s: structure.Structure = .{ .arena = std.heap.ArenaAllocator.init(std.testing.allocator) };
    defer s.deinit();
    s.atoms = @constCast(&atoms);
    var found = try findWith(std.testing.allocator, &s, .all, true, 4, &.{}, &.{});
    defer found.deinit(std.testing.allocator);
    // OG-CB and CB-CA of the first residue.
    try std.testing.expectEqual(@as(usize, 2), found.bonds.len);
    try std.testing.expectEqualSlices(u32, &.{ 1, 2, 3 }, found.shown);

    var off = try findWith(std.testing.allocator, &s, .all, true, 0, &.{}, &.{});
    defer off.deinit(std.testing.allocator);
    try std.testing.expectEqual(@as(usize, 0), off.shown.len);

    // The far residue, asked for by itself.
    var wanted: [atoms.len]bool = @splat(false);
    wanted[5] = true;
    var asked = try findWith(std.testing.allocator, &s, .all, true, 0, &wanted, &.{});
    defer asked.deinit(std.testing.allocator);
    try std.testing.expectEqualSlices(u32, &.{ 5, 6 }, asked.shown);

    // A ligand that is not drawn brings no side chain.
    var hidden: [atoms.len]bool = @splat(false);
    hidden[atoms.len - 1] = true;
    var unseen = try findWith(std.testing.allocator, &s, .all, true, 4, &.{}, &hidden);
    defer unseen.deinit(std.testing.allocator);
    try std.testing.expectEqual(@as(usize, 0), unseen.shown.len);
}
