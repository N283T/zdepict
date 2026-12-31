//! Bonds inside hetero groups.
//!
//! Where the entry carries the bonds of a component (`chem_comp_bond`, which
//! current wwPDB files do), a hetero group of that component is bonded as
//! the dictionary says, with its bond orders. Where it does not, but the
//! program's own dictionary has the component (`dictionary.zig`), that
//! decides, however long a bond is, up to `farthest` times what bonds two
//! atoms by distance: what is longer is a molecule cut by its periodic box.
//! Any other bond is inferred from distance: two atoms of the same group are
//! bonded when they are closer than their covalent radii and 0.4 A, or
//! 2.75 A when either is a metal, with the orders `dictionary.zig` finds.
//! The inference is a drawing heuristic: it draws coordination to a metal as
//! bonds and can miss an unusually long bond.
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
const vec = @import("vec.zig");

const Vec3 = vec.Vec3;

/// How long a bond of the dictionary may be, in `perceive.reach` of its atoms.
const farthest = 2;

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

        try addResidue(gpa, s, start, end, &by_name, &out);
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
            // A link along the chain (a modified residue's peptide bond, or
            // the one that closes a ring) is already what the cartoon shows.
            if (isBackboneLink(s, link)) continue;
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
/// inside every residue as in a hetero group (see the top of the file), and
/// along the chain from each residue to the next of the same chain:
/// `C` to `N` closer than 1.9 A, `O3'` to `P` closer than 2.2 A, or up to
/// 1 A farther where the chain is bent (`bend.zig`), which stretches the
/// outside of the curve; and from the last to the first where it is closed.
/// Every bond counts as single.
pub fn polymer(gpa: std.mem.Allocator, s: *const structure.Structure) std.mem.Allocator.Error![]Bond {
    const atoms = s.atoms;
    var out: std.ArrayList(Bond) = .empty;
    errdefer out.deinit(gpa);
    var by_name: std.AutoHashMapUnmanaged(u32, u32) = .empty;
    defer by_name.deinit(gpa);

    // The atom of the residue before that the next one bonds to.
    var carbonyl: ?u32 = null;
    var o3: ?u32 = null;
    // How much farther two bonded atoms of this chain may be.
    var farther: f32 = 0;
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
        if (start == 0 or atoms[start - 1].chain != atoms[start].chain) {
            carbonyl = null;
            o3 = null;
            farther = 0;
            for (s.chains) |chain| {
                if (!(chain.bent or chain.closed) or chain.ordinal != atoms[start].chain) continue;
                if (chain.bent) farther = 1;
                if (!chain.closed) break;
                // The last residue comes before the first.
                const last = chain.residues[chain.residues.len - 1].seq;
                for (atoms[start..], start..) |atom, i| {
                    if (atom.chain != chain.ordinal) break;
                    if (atom.hetero or atom.seq != last) continue;
                    if (named(atom, "C")) carbonyl = @intCast(i);
                    if (named(atom, "O3'")) o3 = @intCast(i);
                }
                break;
            }
        }
        var next_carbonyl: ?u32 = null;
        var next_o3: ?u32 = null;
        for (start..end) |i| {
            const index: u32 = @intCast(i);
            if (named(atoms[i], "C")) next_carbonyl = index;
            if (named(atoms[i], "O3'")) next_o3 = index;
            if (named(atoms[i], "N")) {
                if (carbonyl) |c| {
                    if (vec.distance(atoms[c].pos, atoms[i].pos) < 1.9 + farther) try out.append(gpa, .{ .a = c, .b = index });
                }
            }
            if (named(atoms[i], "P")) {
                if (o3) |o| {
                    if (vec.distance(atoms[o].pos, atoms[i].pos) < 2.2 + farther) try out.append(gpa, .{ .a = o, .b = index });
                }
            }
        }
        carbonyl = next_carbonyl;
        o3 = next_o3;
        if (end - start < 2) continue;

        const from = out.items.len;
        try addResidue(gpa, s, start, end, &by_name, &out);
        for (out.items[from..]) |*bond| bond.order = 1;
    }
    return out.toOwnedSlice(gpa);
}

/// Adds the bonds of the residue `s.atoms[start..end]` to `out`.
fn addResidue(
    gpa: std.mem.Allocator,
    s: *const structure.Structure,
    start: usize,
    end: usize,
    by_name: *std.AutoHashMapUnmanaged(u32, u32),
    out: *std.ArrayList(Bond),
) std.mem.Allocator.Error!void {
    const atoms = s.atoms;
    const recorded = s.componentBonds(atoms[start].comp_key);
    const shape = if (recorded.len > 0) 0 else dictionary.shape(atoms[start..end]);
    const known = if (recorded.len > 0) recorded else s.listedBonds(shape);
    // The atoms the dictionary's bonds speak of.
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const named_there = try arena.alloc(bool, end - start);
    @memset(named_there, false);
    if (known.len > 0) {
        by_name.clearRetainingCapacity();
        for (start..end) |i| try by_name.put(gpa, atoms[i].name_key, @intCast(i));
        for (known) |bond| {
            const a = by_name.get(bond.a) orelse continue;
            const b = by_name.get(bond.b) orelse continue;
            if (recorded.len == 0) {
                named_there[a - start] = true;
                named_there[b - start] = true;
                if (vec.distance(atoms[a].pos, atoms[b].pos) > farthest * perceive.reach(atoms[a].element, atoms[b].element)) continue;
            }
            try out.append(gpa, .{ .a = a, .b = b, .order = bond.order });
        }
        if (recorded.len > 0) return;
    }
    for (try perceive.closePairs(arena, atoms[start..end])) |pair| {
        if (named_there[pair[0]] and named_there[pair[1]]) continue;
        const i = start + pair[0];
        const j = start + pair[1];
        try out.append(gpa, .{ .a = @intCast(i), .b = @intCast(j), .order = s.toldOrder(shape, atoms[i], atoms[j]) });
    }
}

test "a group of many atoms is bonded as a small one is" {
    const gpa = std.testing.allocator;
    // A zigzag of 1,400 carbons in one residue, each with its own name.
    var text: std.Io.Writer.Allocating = .init(gpa);
    defer text.deinit();
    try text.writer.writeAll("data_T\nloop_\n_atom_site.group_PDB\n_atom_site.type_symbol\n_atom_site.label_atom_id\n_atom_site.label_comp_id\n" ++
        "_atom_site.label_asym_id\n_atom_site.label_seq_id\n_atom_site.Cartn_x\n_atom_site.Cartn_y\n_atom_site.Cartn_z\n");
    for (0..1400) |i| try text.writer.print("HETATM C C{d} BIG A . {d:.3} {d:.3} 0.0\n", .{ i, 1.27 * @as(f32, @floatFromInt(i)), 0.85 * @as(f32, @floatFromInt(i % 2)) });
    var s = try structure.read(gpa, text.written(), .{});
    defer s.deinit();
    var found = try find(gpa, &s, .all);
    defer found.deinit(gpa);
    try std.testing.expectEqual(@as(usize, 1399), found.bonds.len);
    for (found.bonds, 0..) |bond, i| try std.testing.expectEqual([2]u32{ @intCast(i), @intCast(i + 1) }, [2]u32{ bond.a, bond.b });
}

fn pairKey(a: u32, b: u32) u64 {
    return (@as(u64, @min(a, b)) << 32) | @max(a, b);
}

fn named(atom: structure.Atom, comptime name: []const u8) bool {
    return atom.name_key == comptime structure.nameKey(name);
}

/// Whether `link` is a bond of its chain's own backbone, which `polymer` has
/// and a cartoon follows: to a residue farther on, or, where the chain is
/// closed, from its last residue to its first. Another peptide bond, such as
/// one between two chains, is a link like any other.
fn isBackboneLink(s: *const structure.Structure, link: structure.Link) bool {
    const first = structure.alongChain(s.atoms[link.a], s.atoms[link.b]) orelse return false;
    const from = s.atoms[if (first == .a) link.a else link.b];
    const to = s.atoms[if (first == .a) link.b else link.a];
    if (from.chain != to.chain) return false;
    if (from.group < to.group) return true;
    for (s.chains) |chain| {
        if (chain.ordinal != from.chain) continue;
        return chain.closed and from.seq == chain.residues[chain.residues.len - 1].seq and to.seq == chain.residues[0].seq;
    }
    return false;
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

    var pairs: std.ArrayList(Bond) = .empty;
    defer pairs.deinit(gpa);
    var by_name: std.AutoHashMapUnmanaged(u32, u32) = .empty;
    defer by_name.deinit(gpa);
    try addResidue(gpa, s, start, end, &by_name, &pairs);
    // As places in the residue.
    for (pairs.items) |*pair| {
        pair.a -= @intCast(start);
        pair.b -= @intCast(start);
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

test "the bond that closes a chain is the polymer's, one between chains a link" {
    const gpa = std.testing.allocator;
    const k = structure.nameKey;
    var atoms: [12]structure.Atom = undefined;
    // Four residues round a square, each `N` 1.3 A from the `C` before it.
    for ([_][3]Vec3{
        .{ .{ 0, 0, 0 }, .{ 1.2, 0.7, 0 }, .{ 2.4, 0, 0 } },
        .{ .{ 3.7, 0, 0 }, .{ 3, 1.2, 0 }, .{ 3.7, 2.4, 0 } },
        .{ .{ 3.7, 3.7, 0 }, .{ 2.5, 3, 0 }, .{ 1.3, 3.7, 0 } },
        .{ .{ 0, 3.7, 0 }, .{ 0.7, 2.5, 0 }, .{ 0, 1.3, 0 } },
    }, 0..) |residue, r| {
        for (residue, [_][]const u8{ "N", "CA", "C" }, 0..) |p, name, i| {
            const seq: u32 = @intCast(r + 1);
            atoms[3 * r + i] = .{ .pos = p, .element = if (i == 0) "N ".* else "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = seq, .seq = @intCast(seq), .name_key = k(name) };
        }
    }
    var residues: [4]structure.Residue = undefined;
    for (&residues, 0..) |*residue, r| residue.* = .{ .seq = @intCast(r + 1), .kind = .protein, .trace = atoms[3 * r + 1].pos, .guide = null };
    var chains = [_]structure.Chain{.{ .asym = "A", .entity = 0, .ordinal = 0, .residues = &residues, .closed = true }};
    var links = [_]structure.Link{.{ .a = 0, .b = 11, .kind = .covalent }};
    var s: structure.Structure = .{ .arena = std.heap.ArenaAllocator.init(gpa) };
    defer s.deinit();
    s.atoms = &atoms;
    s.links = &links;
    s.chains = &chains;
    const has = struct {
        fn f(list: []const Bond, a: u32, b: u32) bool {
            for (list) |bond| if (bond.a == a and bond.b == b) return true;
            return false;
        }
    }.f;
    {
        const found = try polymer(gpa, &s);
        defer gpa.free(found);
        try std.testing.expectEqual(@as(usize, 12), found.len);
        try std.testing.expect(has(found, 11, 0));
        var beside = try find(gpa, &s, .all);
        defer beside.deinit(gpa);
        try std.testing.expectEqual(@as(usize, 0), beside.bonds.len);
    }
    // The same bond from one chain to another.
    for (atoms[6..]) |*atom| atom.chain = 1;
    chains[0].closed = false;
    chains[0].residues = residues[0..2];
    const found = try polymer(gpa, &s);
    defer gpa.free(found);
    try std.testing.expect(!has(found, 11, 0));
    var beside = try find(gpa, &s, .all);
    defer beside.deinit(gpa);
    try std.testing.expect(has(beside.bonds, 0, 11));
    try std.testing.expectEqual(Kind.link, beside.bonds[0].kind);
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

test "bonds are the dictionary's, but for atoms it has not and those too far" {
    const gpa = std.testing.allocator;
    const Case = struct { comp: []const u8, atoms: [4]struct { []const u8, u8, Vec3 }, bonds: usize };
    for ([_]Case{
        // An acetate whose methyl group is 2.4 A away, and one that has it
        // across the periodic box.
        .{ .comp = "ACT", .atoms = .{ .{ "C", 'C', .{ 0, 0, 0 } }, .{ "O", 'O', .{ 0.62, 1.05, 0 } }, .{ "OXT", 'O', .{ 0.62, -1.05, 0 } }, .{ "CH3", 'C', .{ -2.4, 0, 0 } } }, .bonds = 3 },
        .{ .comp = "ACT", .atoms = .{ .{ "C", 'C', .{ 0, 0, 0 } }, .{ "O", 'O', .{ 0.62, 1.05, 0 } }, .{ "OXT", 'O', .{ 0.62, -1.05, 0 } }, .{ "CH3", 'C', .{ 48.5, 0, 0 } } }, .bonds = 2 },
        // Ethylene glycol with its last oxygen by another name.
        .{ .comp = "EDO", .atoms = .{ .{ "C1", 'C', .{ 0, 0, 0 } }, .{ "O1", 'O', .{ 0, 1.42, 0 } }, .{ "C2", 'C', .{ 1.5, 0, 0 } }, .{ "OX", 'O', .{ 1.5, -1.42, 0 } } }, .bonds = 3 },
    }) |case| {
        var text: std.Io.Writer.Allocating = .init(gpa);
        defer text.deinit();
        for (case.atoms, 1..) |atom, i| {
            try text.writer.print("HETATM{d:>5}  {s:<3} {s:>3} A   1    {d:>8.3}{d:>8.3}{d:>8.3}  1.00  0.00           {c}\n", .{ i, atom[0], case.comp, atom[2][0], atom[2][1], atom[2][2], atom[1] });
        }
        var s = try structure.read(gpa, text.written(), .{});
        defer s.deinit();
        try std.testing.expect(s.listed_bonds.len > 0);
        var found = try find(gpa, &s, .all);
        defer found.deinit(gpa);
        try std.testing.expectEqual(case.bonds, found.bonds.len);
    }
}
