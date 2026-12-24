//! The orders of the bonds inside a residue, where its file does not say.
//!
//! Current mmCIF files describe the bonds of their components
//! (`chem_comp_bond`); PDB format, `.gro` and older or predicted mmCIF do
//! not. `settle` finds the double and triple bonds of such residues.
//!
//! Definitions and edge cases:
//! - A component of the Chemical Component Dictionary (CCD) has the bonds
//!   that gives it. The program carries a table of every component's; the
//!   build for the web, whose every page would carry it, only the common
//!   ones and those `extra` names, which `write` makes for a page.
//! - A name alone proves nothing: `LIG` is a component of the CCD and what
//!   every other docking program calls its ligand. A residue is taken for
//!   the component only if it has no more heavy atoms than that, and at
//!   least half of the bonds listed, each as long as a bond is.
//! - Any other residue has them told from its coordinates (`perceive.zig`).
//! - Found bonds go by the residue's `shape`, the names of its atoms and
//!   its component, so that all copies are drawn alike.
//!
//! The table (`dictionary.bin`, made by `scripts/ccd.py`) is the number of
//! blocks, for each the first component's id (8 bytes, padded with zeros),
//! where it starts and how long it is, then the blocks, deflated. A block is
//! rows of text, sorted by id: the id, the number of heavy atoms, and pairs
//! of atom names, an order before the first: `CO2 3 2C O1 2C O2`. A
//! component without double bonds lists some of its single ones.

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

/// The most atoms of a residue whose bonds are looked for.
const most_atoms = 512;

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
    var words = std.mem.splitScalar(u8, row, ' ');
    _ = words.next();
    const count = std.fmt.parseInt(usize, words.next() orelse return false, 10) catch return false;
    if (atoms.len > count) return false;
    const from = out.items.len;
    var listed: usize = 0;
    var had: usize = 0;
    while (words.next()) |first| {
        const second = words.next() orelse break;
        if (first.len < 2) break;
        listed += 1;
        const a = structure.nameKey(first[1..]);
        const b = structure.nameKey(second);
        const one = for (atoms) |*atom| {
            if (atom.name_key == a) break atom;
        } else continue;
        const two = for (atoms) |*atom| {
            if (atom.name_key == b) break atom;
        } else continue;
        // A little more than a bond: what is modelled badly is the same
        // component all the same.
        if (vec.distance(one.pos, two.pos) > perceive.reach(one.element, two.element) + 0.3) {
            out.shrinkRetainingCapacity(from);
            return false;
        }
        had += 1;
        const order = first[0] -% '0';
        if (order > 1) try out.append(arena, .{ .comp = key, .a = a, .b = b, .order = order });
    }
    if (listed == 0 or had * 2 < listed) {
        out.shrinkRetainingCapacity(from);
        return false;
    }
    return true;
}

/// Tells the bonds of `atoms` from where they are.
fn tell(arena: Allocator, atoms: []const structure.Atom, key: u32, out: *std.ArrayList(structure.ComponentBond)) Allocator.Error!void {
    const points = try arena.alloc(perceive.Atom, atoms.len);
    for (atoms, points) |atom, *point| point.* = .{ .pos = atom.pos, .element = atom.element };
    var bonds: std.ArrayList(perceive.Bond) = .empty;
    for (atoms, 0..) |a, i| {
        for (atoms[i + 1 ..], i + 1..) |b, j| {
            if (vec.distance(a.pos, b.pos) < perceive.reach(a.element, b.element)) try bonds.append(arena, .{ .a = @intCast(i), .b = @intCast(j) });
        }
    }
    try perceive.orders(arena, points, bonds.items, .{});
    for (bonds.items) |bond| {
        if (bond.order > 1) try out.append(arena, .{ .comp = key, .a = atoms[bond.a].name_key, .b = atoms[bond.b].name_key, .order = bond.order });
    }
}

/// The double and triple bonds of the residues of `s` whose component it
/// describes no bonds of, sorted by `shape`, which stands for the component.
pub fn settle(gpa: Allocator, s: *const structure.Structure, arena: Allocator) Allocator.Error![]structure.ComponentBond {
    var scratch_state: std.heap.ArenaAllocator = .init(gpa);
    defer scratch_state.deinit();
    const scratch = scratch_state.allocator();
    var rows: std.AutoHashMapUnmanaged(u32, ?[]const u8) = .empty;
    for (s.components) |component| {
        if (s.componentBonds(component.key).len > 0) continue;
        try rows.put(scratch, component.key, null);
    }
    if (rows.count() == 0) return &.{};

    var looked: std.AutoHashMapUnmanaged(u32, void) = .empty;
    var seen: std.AutoHashMapUnmanaged(u32, void) = .empty;
    var out: std.ArrayList(structure.ComponentBond) = .empty;
    var start: usize = 0;
    while (start < s.atoms.len) {
        var end = start + 1;
        while (end < s.atoms.len and s.atoms[end].group == s.atoms[start].group) end += 1;
        defer start = end;
        const atoms = s.atoms[start..end];
        if (atoms.len < 2 or atoms.len > most_atoms) continue;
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
            if (try take(scratch, text, atoms, key, &out)) continue;
        }
        try tell(scratch, atoms, key, &out);
    }
    std.mem.sort(structure.ComponentBond, out.items, {}, structure.ComponentBond.before);
    return arena.dupe(structure.ComponentBond, out.items);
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
    try std.testing.expect(std.mem.startsWith(u8, (try find(arena, "STI")).?, "STI 37 "));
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

test "a component of the dictionary has its bonds, whatever the coordinates say" {
    // An acetate with both oxygens as far as single bonds.
    var acetate = try residue("ACT", &.{ .{ "C", 'C', .{ 0, 0, 0 } }, .{ "O", 'O', .{ 0.75, 1.2, 0 } }, .{ "OXT", 'O', .{ 0.75, -1.2, 0 } }, .{ "CH3", 'C', .{ -1.5, 0, 0 } } });
    defer acetate.deinit();
    const key = shape(acetate.atoms);
    try std.testing.expectEqual(@as(u8, 2), acetate.toldOrder(key, acetate.atoms[0], acetate.atoms[1]));
    try std.testing.expectEqual(@as(u8, 1), acetate.toldOrder(key, acetate.atoms[0], acetate.atoms[2]));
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
