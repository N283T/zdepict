//! The bonds inside a residue, where its file does not say.
//!
//! Current mmCIF files describe the bonds of their components
//! (`chem_comp_bond`); PDB format, `.gro` and older or predicted mmCIF do
//! not. `settle` finds the bonds of such residues.
//!
//! Definitions and edge cases:
//! - A component of the Chemical Component Dictionary (CCD) has the bonds
//!   that gives it, whatever their lengths. The program carries a table of
//!   every component's; the build for the web, whose every page would carry
//!   it, only the common ones and those `extra` names, which `write` makes
//!   for a page.
//! - A name alone proves nothing: `LIG` is a component of the CCD and what
//!   every other docking program calls its ligand. A residue is taken for
//!   the component only if it has no more heavy atoms than that, at most two
//!   of them or a tenth by names the component has not, and the coordinates
//!   gainsay at most one of the bonds or a tenth: too long, or two atoms as
//!   close as a bond that have none.
//! - Atoms by other names (`OT1`, `O1P`) are bonded by distance (`bonds.zig`).
//! - Any other residue is bonded by distance, and its double and triple bonds
//!   are told from its coordinates (`perceive.zig`).
//! - Found bonds go by the residue's `shape`, the names of its atoms and
//!   its component, so that all copies are drawn alike.
//!
//! The table (`dictionary.bin`, made by `scripts/ccd.py`) is the number of
//! blocks, for each the first component's id (8 bytes, padded with zeros),
//! where it starts and how long it is, then the blocks, deflated. A block is
//! rows of text, sorted by id: the id, then the heavy atoms, each with `|` and
//! its bonds to atoms before it, an order (`-`, `=` or `#`) and how many
//! places back. An atom with nothing but its name has a single bond to the one
//! before: acetate is `ACT C O|=1 OXT|-2 CH3|-3`.

const std = @import("std");
const builtin = @import("builtin");
const perceive = @import("perceive.zig");
const structure = @import("structure.zig");
const vec = @import("vec.zig");

const Allocator = std.mem.Allocator;
const flate = std.compress.flate;

const common = @embedFile("dictionary_common.txt");
const table: []const u8 = if (builtin.cpu.arch.isWasm()) "" else @embedFile("dictionary.bin");
/// More rows, for a build that has no table. Set before anything is read.
pub var extra: []const u8 = "";

/// The most atoms of a residue of repeated names whose bonds are told: they
/// are told by name, which in a large group of such would double many bonds
/// for one.
const most_unnamed = 512;

fn rowIn(text: []const u8, id: []const u8) ?[]const u8 {
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        if (line.len > id.len and line[id.len] == ' ' and std.mem.startsWith(u8, line, id)) return line;
    }
    return null;
}

const Block = struct {
    first: []const u8,
    data: []const u8,

    fn of(index: usize) Block {
        const count = std.mem.readInt(u32, table[0..4], .little);
        const entry = table[4 + index * 16 ..][0..16];
        const start = 4 + @as(usize, count) * 16 + std.mem.readInt(u32, entry[8..12], .little);
        return .{ .first = std.mem.trimEnd(u8, entry[0..8], "\x00"), .data = table[start..][0..std.mem.readInt(u32, entry[12..16], .little)] };
    }
};

/// The row of a component, which `arena` keeps where it has to be unpacked.
fn find(arena: Allocator, id: []const u8) Allocator.Error!?[]const u8 {
    if (id.len == 0) return null;
    if (rowIn(common, id) orelse rowIn(extra, id)) |row| return row;
    if (table.len == 0) return null;
    // The last block that starts no later than the component.
    var low: usize = 0;
    var high: usize = std.mem.readInt(u32, table[0..4], .little);
    while (low < high) {
        const middle = low + (high - low) / 2;
        if (std.mem.order(u8, Block.of(middle).first, id) == .gt) high = middle else low = middle + 1;
    }
    if (low == 0) return null;
    var in: std.Io.Reader = .fixed(Block.of(low - 1).data);
    const window = try arena.alloc(u8, flate.max_window_len);
    var unpack: flate.Decompress = .init(&in, .raw, window);
    const text = unpack.reader.allocRemaining(arena, .unlimited) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        // The table is part of the program.
        error.ReadFailed, error.StreamTooLong => unreachable,
    };
    return rowIn(text, id);
}

/// What residues with the same atoms have in common.
pub fn shape(atoms: []const structure.Atom) u32 {
    var hash = std.hash.Wyhash.init(atoms[0].comp_key);
    for (atoms) |*atom| hash.update(std.mem.asBytes(&atom.name_key));
    return @truncate(hash.final());
}

/// Reads the bonds of `row` that `atoms` have, or none where they are not
/// that component.
fn take(arena: Allocator, row: []const u8, atoms: []const structure.Atom, key: u32, out: *std.ArrayList(structure.ComponentBond)) Allocator.Error!bool {
    // For each atom of the row, where it is in `atoms`.
    var places: std.ArrayList(?usize) = .empty;
    const from = out.items.len;
    const taken = try arena.alloc(bool, atoms.len);
    @memset(taken, false);
    // Pairs of `atoms` that the row bonds.
    var bonded: std.AutoHashMapUnmanaged([2]usize, void) = .empty;
    var named: usize = 0;
    var wrong: usize = 0;
    var words = std.mem.splitScalar(u8, row, ' ');
    _ = words.next();
    while (words.next()) |word| {
        const bar = std.mem.findScalar(u8, word, '|') orelse word.len;
        const name = structure.nameKey(word[0..bar]);
        const place: ?usize = for (atoms, taken, 0..) |*atom, *used, i| {
            if (atom.name_key != name or used.*) continue;
            used.* = true;
            named += 1;
            break i;
        } else null;
        const index = places.items.len;
        try places.append(arena, place);
        if (index == 0) continue;
        var text = if (bar < word.len) word[bar + 1 ..] else "-1";
        while (text.len > 1) {
            const digits = std.mem.findAny(u8, text[1..], "-=#") orelse text.len - 1;
            const back = std.fmt.parseInt(usize, text[1..][0..digits], 10) catch return false;
            const order: u8 = switch (text[0]) {
                '-' => 1,
                '=' => 2,
                else => 3,
            };
            text = text[1 + digits ..];
            if (back > index) return false;
            const a = places.items[index - back] orelse continue;
            const b = place orelse continue;
            // A little more than a bond: what is modelled badly is the same
            // component all the same.
            if (vec.distance(atoms[a].pos, atoms[b].pos) > perceive.reach(atoms[a].element, atoms[b].element) + 0.3) wrong += 1;
            try bonded.put(arena, .{ @min(a, b), @max(a, b) }, {});
            try out.append(arena, .{ .comp = key, .a = atoms[a].name_key, .b = atoms[b].name_key, .order = order });
        }
    }
    for (atoms, taken, 0..) |a, a_named, i| {
        // What a metal is near to is not all bonded to it.
        if (!a_named or !perceive.covalent(a.element)) continue;
        for (atoms[i + 1 ..], taken[i + 1 ..], i + 1..) |b, b_named, j| {
            if (!b_named or !perceive.covalent(b.element) or bonded.contains(.{ i, j })) continue;
            if (vec.distance(a.pos, b.pos) < perceive.reach(a.element, b.element)) wrong += 1;
        }
    }
    const count = out.items.len - from;
    if (count > 0 and atoms.len <= places.items.len and atoms.len - named <= @max(2, atoms.len / 10) and wrong <= @max(1, count / 10)) return true;
    out.shrinkRetainingCapacity(from);
    return false;
}

/// Tells the bonds of `atoms` from where they are.
fn tell(arena: Allocator, atoms: []const structure.Atom, key: u32, out: *std.ArrayList(structure.ComponentBond)) Allocator.Error!void {
    const points = try arena.alloc(perceive.Atom, atoms.len);
    for (atoms, points) |atom, *point| point.* = .{ .pos = atom.pos, .element = atom.element };
    const pairs = try perceive.closePairs(arena, points);
    const bonds = try arena.alloc(perceive.Bond, pairs.len);
    for (pairs, bonds) |pair, *bond| bond.* = .{ .a = pair[0], .b = pair[1] };
    try perceive.orders(arena, points, bonds, .{});
    for (bonds) |bond| {
        if (bond.order > 1) try out.append(arena, .{ .comp = key, .a = atoms[bond.a].name_key, .b = atoms[bond.b].name_key, .order = bond.order });
    }
}

/// Whether two of `atoms` have one name.
fn repeats(arena: Allocator, atoms: []const structure.Atom) Allocator.Error!bool {
    var names: std.AutoHashMapUnmanaged(u32, void) = .empty;
    for (atoms) |atom| {
        if ((try names.getOrPut(arena, atom.name_key)).found_existing) return true;
    }
    return false;
}

/// Finds `listed_bonds` and `told_bonds` of `s`, for the residues whose
/// component it describes no bonds of.
pub fn settle(gpa: Allocator, s: *structure.Structure) Allocator.Error!void {
    var scratch_state: std.heap.ArenaAllocator = .init(gpa);
    defer scratch_state.deinit();
    const scratch = scratch_state.allocator();
    var rows: std.AutoHashMapUnmanaged(u32, ?[]const u8) = .empty;
    for (s.components) |component| {
        if (s.componentBonds(component.key).len > 0) continue;
        try rows.put(scratch, component.key, null);
    }
    if (rows.count() == 0) return;

    var looked: std.AutoHashMapUnmanaged(u32, void) = .empty;
    var seen: std.AutoHashMapUnmanaged(u32, void) = .empty;
    var listed: std.ArrayList(structure.ComponentBond) = .empty;
    var told: std.ArrayList(structure.ComponentBond) = .empty;
    var start: usize = 0;
    while (start < s.atoms.len) {
        var end = start + 1;
        while (end < s.atoms.len and s.atoms[end].group == s.atoms[start].group) end += 1;
        defer start = end;
        const atoms = s.atoms[start..end];
        if (atoms.len < 2) continue;
        const row = rows.getPtr(atoms[0].comp_key) orelse continue;
        const key = shape(atoms);
        if ((try seen.getOrPut(scratch, key)).found_existing) continue;
        if (!(try looked.getOrPut(scratch, atoms[0].comp_key)).found_existing) {
            const id = for (s.components) |component| {
                if (component.key == atoms[0].comp_key) break component.id;
            } else "";
            row.* = try find(scratch, id);
        }
        if (row.*) |text| {
            if (try take(scratch, text, atoms, key, &listed)) continue;
        }
        if (atoms.len > most_unnamed and try repeats(scratch, atoms)) continue;
        try tell(scratch, atoms, key, &told);
    }
    std.mem.sort(structure.ComponentBond, listed.items, {}, structure.ComponentBond.before);
    std.mem.sort(structure.ComponentBond, told.items, {}, structure.ComponentBond.before);
    const arena = s.arena.allocator();
    s.listed_bonds = try arena.dupe(structure.ComponentBond, listed.items);
    s.told_bonds = try arena.dupe(structure.ComponentBond, told.items);
}

/// Writes the rows a page needs to draw `s` as this program does: those of
/// its components that are in the table alone, as far as there is room.
pub fn write(gpa: Allocator, s: *const structure.Structure, w: *std.Io.Writer) Allocator.Error!void {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    for (s.components) |component| {
        if (s.componentBonds(component.key).len > 0 or rowIn(common, component.id) != null) continue;
        _ = arena_state.reset(.retain_capacity);
        const row = try find(arena_state.allocator(), component.id) orelse continue;
        if (row.len + 1 > w.unusedCapacityLen()) continue;
        w.writeAll(row) catch unreachable;
        w.writeByte('\n') catch unreachable;
    }
}

test "the table has every block's first and last component" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    for (0..std.mem.readInt(u32, table[0..4], .little)) |index| {
        const first = Block.of(index).first;
        const row = (try find(arena, first)).?;
        try std.testing.expect(std.mem.startsWith(u8, row, first));
    }
    try std.testing.expect(std.mem.startsWith(u8, (try find(arena, "STI")).?, "STI "));
    try std.testing.expectEqual(null, try find(arena, "0"));
    try std.testing.expectEqual(null, try find(arena, "XXXXX"));
    try std.testing.expectEqual(null, try find(arena, ""));
}

/// Reads PDB atoms, one a line as name, element and position.
fn residue(comp: []const u8, atoms: []const struct { []const u8, u8, vec.Vec3 }) !structure.Structure {
    var text: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer text.deinit();
    for (atoms, 1..) |atom, i| {
        try text.writer.print("HETATM{d:>5}  {s:<3} {s:>3} A   1    {d:>8.3}{d:>8.3}{d:>8.3}  1.00  0.00           {c}\n", .{ i, atom[0], comp, atom[2][0], atom[2][1], atom[2][2], atom[1] });
    }
    return structure.read(std.testing.allocator, text.written(), .{});
}

/// The order of the bond between atoms `a` and `b` of a residue of the
/// dictionary, or 0 where it has none.
fn listedOrder(s: *const structure.Structure, a: usize, b: usize) u8 {
    const one = s.atoms[a].name_key;
    const two = s.atoms[b].name_key;
    for (s.listedBonds(shape(s.atoms))) |bond| {
        if (bond.a == one and bond.b == two or bond.a == two and bond.b == one) return bond.order;
    }
    return 0;
}

test "a component of the dictionary has its bonds, whatever the coordinates say" {
    // An acetate with both oxygens as far as single bonds, and its methyl
    // group too far for any.
    var acetate = try residue("ACT", &.{ .{ "C", 'C', .{ 0, 0, 0 } }, .{ "O", 'O', .{ 0.75, 1.2, 0 } }, .{ "OXT", 'O', .{ 0.75, -1.2, 0 } }, .{ "CH3", 'C', .{ -2.4, 0, 0 } } });
    defer acetate.deinit();
    try std.testing.expectEqual(@as(usize, 3), acetate.listed_bonds.len);
    try std.testing.expectEqual(@as(u8, 2), listedOrder(&acetate, 0, 1));
    try std.testing.expectEqual(@as(u8, 1), listedOrder(&acetate, 0, 2));
    try std.testing.expectEqual(@as(u8, 1), listedOrder(&acetate, 0, 3));
    try std.testing.expectEqual(@as(u8, 0), listedOrder(&acetate, 1, 2));
}

test "atoms bonded otherwise than the component's are not the component" {
    // The names of an acetate, but `CH3` on an oxygen.
    var other = try residue("ACT", &.{ .{ "C", 'C', .{ 0, 0, 0 } }, .{ "O", 'O', .{ 0.75, 1.2, 0 } }, .{ "OXT", 'O', .{ 0.75, -1.2, 0 } }, .{ "CH3", 'C', .{ 2.15, 1.2, 0 } } });
    defer other.deinit();
    try std.testing.expectEqual(@as(usize, 0), other.listed_bonds.len);
}

test "a ligand that only has the name of a component is told from its coordinates" {
    // `LIG` of the dictionary has 18 atoms, none bonded so.
    var ligand = try residue("LIG", &.{ .{ "C1", 'C', .{ 0, 0, 0 } }, .{ "O1", 'O', .{ 0.62, 1.05, 0 } }, .{ "N1", 'N', .{ 0.68, -1.15, 0 } }, .{ "C2", 'C', .{ -1.5, 0, 0 } } });
    defer ligand.deinit();
    const key = shape(ligand.atoms);
    try std.testing.expectEqual(@as(u8, 2), ligand.toldOrder(key, ligand.atoms[0], ligand.atoms[1]));
    try std.testing.expectEqual(@as(u8, 1), ligand.toldOrder(key, ligand.atoms[0], ligand.atoms[2]));
    try std.testing.expectEqual(@as(u8, 1), ligand.toldOrder(key, ligand.atoms[0], ligand.atoms[3]));
}
