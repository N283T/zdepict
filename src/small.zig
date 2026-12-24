//! Small-molecule files, read as a `Compound`: balls and sticks.
//!
//! - MDL molfile and SDF (`.mol`, `.sdf`), V2000 and V3000: atoms, bonds
//!   with their orders, formal charges. Of an SDF with several records the
//!   first is read. An aromatic bond (type 4) is drawn single.
//! - Tripos MOL2 (`.mol2`): the first molecule. The element is the atom
//!   type up to its dot (`C.ar` is carbon). `ar` and `am` bonds are drawn
//!   single; `nc` (not connected) and `du` are left out.
//! - XYZ (`.xyz`): the first frame, element symbols and positions in
//!   Angstroms. The format has no bonds, so two atoms are bonded when they
//!   are closer than 1.9 A, 1.3 A when either is hydrogen, 2.45 A when
//!   either is heavier than fluorine. That is a drawing heuristic, as it
//!   is for a ligand without a dictionary, orders included (`perceive.zig`).
//!
//! The format is told from the text, not from the file's name.

const std = @import("std");
const compound = @import("compound.zig");
const structure = @import("structure.zig");
const perceive = @import("perceive.zig");
const style = @import("style.zig");
const vec = @import("vec.zig");

const Allocator = std.mem.Allocator;
const Atom = compound.Atom;
const Bond = compound.Bond;

pub const Format = enum { mol, mol2, xyz };

fn lineAt(source: []const u8, index: usize) ?[]const u8 {
    var lines = std.mem.splitScalar(u8, source[0..@min(source.len, 1 << 14)], '\n');
    var i: usize = 0;
    while (lines.next()) |line| : (i += 1) {
        if (i == index) return std.mem.trimEnd(u8, line, "\r");
    }
    return null;
}

fn float(text: []const u8) ?f32 {
    const value = std.fmt.parseFloat(f32, std.mem.trim(u8, text, " \t")) catch return null;
    return if (std.math.isFinite(value)) value else null;
}

fn int(text: []const u8) ?i32 {
    return std.fmt.parseInt(i32, std.mem.trim(u8, text, " \t"), 10) catch null;
}

/// Which of the formats `source` is in, if any.
pub fn detect(source: []const u8) ?Format {
    const head = source[0..@min(source.len, 1 << 14)];
    if (std.mem.indexOf(u8, head, "@<TRIPOS>MOLECULE") != null) return .mol2;
    if (lineAt(source, 3)) |counts| {
        if (std.mem.indexOf(u8, counts, "V2000") != null or std.mem.indexOf(u8, counts, "V3000") != null) return .mol;
    }
    const count = int(lineAt(source, 0) orelse return null) orelse return null;
    if (count <= 0) return null;
    var fields = std.mem.tokenizeAny(u8, lineAt(source, 2) orelse return null, " \t");
    const symbol = fields.next() orelse return null;
    if (!std.ascii.isAlphabetic(symbol[0])) return null;
    for (0..3) |_| _ = float(fields.next() orelse return null) orelse return null;
    return .xyz;
}

const Raw = struct {
    atoms: std.ArrayList(Atom) = .empty,
    bonds: std.ArrayList(Bond) = .empty,
    name: []const u8 = "",
};

fn elementOf(symbol: []const u8) [2]u8 {
    return structure.elementOf(std.mem.trim(u8, symbol, " \t"), "");
}

/// Reads the molecule in `source`, which `detect` took for `format`.
pub fn read(gpa: Allocator, source: []const u8, format: Format, options: compound.Options) compound.ReadError!compound.Compound {
    var scratch_arena = std.heap.ArenaAllocator.init(gpa);
    defer scratch_arena.deinit();
    const scratch = scratch_arena.allocator();
    var raw: Raw = .{};
    switch (format) {
        .mol => try readMol(scratch, source, &raw),
        .mol2 => try readMol2(scratch, source, &raw),
        .xyz => try readXyz(scratch, source, &raw),
    }
    if (raw.atoms.items.len == 0) return error.NoCoordinates;

    var result: compound.Compound = .{ .arena = std.heap.ArenaAllocator.init(gpa) };
    errdefer result.deinit();
    const arena = result.arena.allocator();
    const kept = try scratch.alloc(?u32, raw.atoms.items.len);
    var atoms: std.ArrayList(Atom) = .empty;
    for (raw.atoms.items, kept) |atom, *to| {
        to.* = null;
        if (!options.hydrogens and (std.mem.eql(u8, &atom.element, "H ") or std.mem.eql(u8, &atom.element, "D "))) continue;
        to.* = @intCast(atoms.items.len);
        try atoms.append(scratch, atom);
    }
    if (atoms.items.len == 0) return error.NoCoordinates;
    var bonds: std.ArrayList(Bond) = .empty;
    for (raw.bonds.items) |bond| {
        if (bond.a >= kept.len or bond.b >= kept.len or bond.a == bond.b) continue;
        const a = kept[bond.a] orelse continue;
        const b = kept[bond.b] orelse continue;
        try bonds.append(scratch, .{ .a = a, .b = b, .order = bond.order });
    }
    result.atoms = try arena.dupe(Atom, atoms.items);
    result.bonds = try arena.dupe(Bond, bonds.items);
    const name = std.mem.trim(u8, raw.name, " \t\r");
    result.name = try arena.dupe(u8, name);
    result.id = result.name;
    return result;
}

fn slice(line: []const u8, start: usize, end: usize) []const u8 {
    if (line.len <= start) return "";
    return line[start..@min(end, line.len)];
}

fn orderOf(kind: i32) u8 {
    return if (kind == 2) 2 else if (kind == 3) 3 else 1;
}

fn readMol(scratch: Allocator, source: []const u8, raw: *Raw) Allocator.Error!void {
    var lines = std.mem.splitScalar(u8, source, '\n');
    raw.name = std.mem.trimEnd(u8, lines.next() orelse return, "\r");
    _ = lines.next();
    _ = lines.next();
    const counts = std.mem.trimEnd(u8, lines.next() orelse return, "\r");
    if (std.mem.indexOf(u8, counts, "V3000") != null) return readV3000(scratch, &lines, raw);

    const atom_count: usize = @intCast(@max(int(slice(counts, 0, 3)) orelse return, 0));
    const bond_count: usize = @intCast(@max(int(slice(counts, 3, 6)) orelse 0, 0));
    for (0..atom_count) |_| {
        const line = std.mem.trimEnd(u8, lines.next() orelse return, "\r");
        const x = float(slice(line, 0, 10)) orelse return;
        const y = float(slice(line, 10, 20)) orelse return;
        const z = float(slice(line, 20, 30)) orelse return;
        // Charge code: 1 to 3 are +3 to +1, 5 to 7 are -1 to -3.
        const code = int(slice(line, 36, 39)) orelse 0;
        const charge: i8 = if (code >= 1 and code <= 7 and code != 4) @intCast(4 - code) else 0;
        try raw.atoms.append(scratch, .{ .pos = .{ x, y, z }, .element = elementOf(slice(line, 31, 34)), .charge = charge });
    }
    for (0..bond_count) |_| {
        const line = std.mem.trimEnd(u8, lines.next() orelse return, "\r");
        const a = int(slice(line, 0, 3)) orelse continue;
        const b = int(slice(line, 3, 6)) orelse continue;
        if (a < 1 or b < 1) continue;
        try raw.bonds.append(scratch, .{ .a = @intCast(a - 1), .b = @intCast(b - 1), .order = orderOf(int(slice(line, 6, 9)) orelse 1) });
    }
    // The property block: `M  CHG` replaces the charges of the atom block.
    var cleared = false;
    while (lines.next()) |line_raw| {
        const line = std.mem.trimEnd(u8, line_raw, "\r");
        if (std.mem.startsWith(u8, line, "M  END") or std.mem.startsWith(u8, line, "$$$$")) break;
        if (!std.mem.startsWith(u8, line, "M  CHG")) continue;
        if (!cleared) {
            for (raw.atoms.items) |*atom| atom.charge = 0;
            cleared = true;
        }
        var fields = std.mem.tokenizeAny(u8, line[6..], " \t");
        _ = fields.next();
        while (fields.next()) |index_text| {
            const index = int(index_text) orelse break;
            const value = int(fields.next() orelse break) orelse break;
            if (index >= 1 and index <= raw.atoms.items.len) {
                raw.atoms.items[@intCast(index - 1)].charge = @intCast(std.math.clamp(value, -9, 9));
            }
        }
    }
}

fn readV3000(scratch: Allocator, lines: *std.mem.SplitIterator(u8, .scalar), raw: *Raw) Allocator.Error!void {
    const Block = enum { none, atom, bond };
    var block: Block = .none;
    // Atom numbers need not run from 1 without gaps.
    var index_of: std.AutoHashMapUnmanaged(i32, u32) = .empty;
    while (lines.next()) |line_raw| {
        const line = std.mem.trimEnd(u8, line_raw, "\r");
        if (std.mem.startsWith(u8, line, "M  END") or std.mem.startsWith(u8, line, "$$$$")) break;
        if (!std.mem.startsWith(u8, line, "M  V30 ")) continue;
        var fields = std.mem.tokenizeAny(u8, line[7..], " \t");
        const first = fields.next() orelse continue;
        if (std.mem.eql(u8, first, "BEGIN")) {
            const what = fields.next() orelse "";
            block = if (std.mem.eql(u8, what, "ATOM")) .atom else if (std.mem.eql(u8, what, "BOND")) .bond else .none;
            continue;
        }
        if (std.mem.eql(u8, first, "END")) {
            block = .none;
            continue;
        }
        switch (block) {
            .none => {},
            .atom => {
                const number = int(first) orelse continue;
                const symbol = fields.next() orelse continue;
                const x = float(fields.next() orelse continue) orelse continue;
                const y = float(fields.next() orelse continue) orelse continue;
                const z = float(fields.next() orelse continue) orelse continue;
                var charge: i8 = 0;
                while (fields.next()) |extra| {
                    if (std.mem.startsWith(u8, extra, "CHG=")) charge = @intCast(std.math.clamp(int(extra[4..]) orelse 0, -9, 9));
                }
                try index_of.put(scratch, number, @intCast(raw.atoms.items.len));
                try raw.atoms.append(scratch, .{ .pos = .{ x, y, z }, .element = elementOf(symbol), .charge = charge });
            },
            .bond => {
                const kind = int(fields.next() orelse continue) orelse 1;
                const a = index_of.get(int(fields.next() orelse continue) orelse continue) orelse continue;
                const b = index_of.get(int(fields.next() orelse continue) orelse continue) orelse continue;
                try raw.bonds.append(scratch, .{ .a = a, .b = b, .order = orderOf(kind) });
            },
        }
    }
}

fn readMol2(scratch: Allocator, source: []const u8, raw: *Raw) Allocator.Error!void {
    const Section = enum { other, molecule, atom, bond };
    var section: Section = .other;
    var molecules: usize = 0;
    var name_next = false;
    var index_of: std.AutoHashMapUnmanaged(i32, u32) = .empty;
    var lines = std.mem.splitScalar(u8, source, '\n');
    while (lines.next()) |line_raw| {
        const line = std.mem.trim(u8, line_raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        if (std.mem.startsWith(u8, line, "@<TRIPOS>")) {
            const what = line[9..];
            section = if (std.mem.eql(u8, what, "MOLECULE")) .molecule else if (std.mem.eql(u8, what, "ATOM")) .atom else if (std.mem.eql(u8, what, "BOND")) .bond else .other;
            if (section == .molecule) {
                molecules += 1;
                if (molecules > 1) return;
                name_next = true;
            }
            continue;
        }
        var fields = std.mem.tokenizeAny(u8, line, " \t");
        switch (section) {
            .other => {},
            .molecule => if (name_next) {
                raw.name = line;
                name_next = false;
            },
            .atom => {
                const number = int(fields.next() orelse continue) orelse continue;
                _ = fields.next() orelse continue;
                const x = float(fields.next() orelse continue) orelse continue;
                const y = float(fields.next() orelse continue) orelse continue;
                const z = float(fields.next() orelse continue) orelse continue;
                const kind = fields.next() orelse continue;
                const symbol = kind[0 .. std.mem.indexOfScalar(u8, kind, '.') orelse kind.len];
                // A lone pair or a dummy is no atom.
                if (std.ascii.eqlIgnoreCase(symbol, "LP") or std.ascii.eqlIgnoreCase(symbol, "Du")) continue;
                try index_of.put(scratch, number, @intCast(raw.atoms.items.len));
                try raw.atoms.append(scratch, .{ .pos = .{ x, y, z }, .element = elementOf(symbol) });
            },
            .bond => {
                _ = fields.next() orelse continue;
                const a = index_of.get(int(fields.next() orelse continue) orelse continue) orelse continue;
                const b = index_of.get(int(fields.next() orelse continue) orelse continue) orelse continue;
                const kind = fields.next() orelse "1";
                if (std.ascii.eqlIgnoreCase(kind, "nc") or std.ascii.eqlIgnoreCase(kind, "du")) continue;
                try raw.bonds.append(scratch, .{ .a = a, .b = b, .order = orderOf(int(kind) orelse 1) });
            },
        }
    }
}

/// Above this many atoms the bonds of an XYZ file are not looked for: the
/// search is over every pair.
const max_inferred = 6000;

fn readXyz(scratch: Allocator, source: []const u8, raw: *Raw) Allocator.Error!void {
    var lines = std.mem.splitScalar(u8, source, '\n');
    const count: usize = @intCast(@max(int(lines.next() orelse return) orelse return, 0));
    raw.name = std.mem.trimEnd(u8, lines.next() orelse return, "\r");
    for (0..count) |_| {
        var fields = std.mem.tokenizeAny(u8, lines.next() orelse break, " \t\r");
        const symbol = fields.next() orelse break;
        const x = float(fields.next() orelse break) orelse break;
        const y = float(fields.next() orelse break) orelse break;
        const z = float(fields.next() orelse break) orelse break;
        try raw.atoms.append(scratch, .{ .pos = .{ x, y, z }, .element = elementOf(symbol) });
    }
    const atoms = raw.atoms.items;
    if (atoms.len > max_inferred) return;
    for (atoms, 0..) |a, i| {
        for (atoms[i + 1 ..], i + 1..) |b, j| {
            const hydrogen = std.mem.eql(u8, &a.element, "H ") or std.mem.eql(u8, &b.element, "H ");
            const heavy = (style.isMetalOrHeavy(a.element) and !std.mem.eql(u8, &a.element, "H ")) or
                (style.isMetalOrHeavy(b.element) and !std.mem.eql(u8, &b.element, "H "));
            const limit: f32 = if (hydrogen) 1.3 else if (heavy) 2.45 else 1.9;
            if (vec.distance(a.pos, b.pos) < limit) try raw.bonds.append(scratch, .{ .a = @intCast(i), .b = @intCast(j), .order = 1 });
        }
    }
    try tellOrders(scratch, atoms, raw.bonds.items);
}

/// The orders of the bonds, from the coordinates and, where the file has
/// any, the hydrogens.
fn tellOrders(scratch: Allocator, atoms: anytype, bonds: anytype) Allocator.Error!void {
    const hydrogen = struct {
        fn is(element: [2]u8) bool {
            return std.mem.eql(u8, &element, "H ") or std.mem.eql(u8, &element, "D ");
        }
    }.is;
    var any = false;
    for (atoms) |atom| any = any or hydrogen(atom.element);
    const points = try scratch.alloc(perceive.Atom, atoms.len);
    for (atoms, points) |atom, *point| point.* = .{ .pos = atom.pos, .element = atom.element, .hydrogens = if (any) 0 else null };
    var heavy: std.ArrayList(perceive.Bond) = .empty;
    var which: std.ArrayList(usize) = .empty;
    for (bonds, 0..) |bond, k| {
        const a = hydrogen(atoms[bond.a].element);
        const b = hydrogen(atoms[bond.b].element);
        if (a and !b) points[bond.b].hydrogens.? +|= 1;
        if (b and !a) points[bond.a].hydrogens.? +|= 1;
        if (a or b) continue;
        try heavy.append(scratch, .{ .a = bond.a, .b = bond.b });
        try which.append(scratch, k);
    }
    try perceive.orders(scratch, points, heavy.items, .{});
    for (heavy.items, which.items) |bond, k| bonds[k].order = bond.order;
}

const ethanol_mol =
    \\ethanol
    \\  test
    \\
    \\  4  3  0  0  0  0  0  0  0  0999 V2000
    \\    0.0000    0.0000    0.0000 C   0  0  0  0  0  0  0  0  0  0  0  0
    \\    1.5000    0.0000    0.0000 C   0  0  0  0  0  0  0  0  0  0  0  0
    \\    2.0000    1.3000    0.0000 O   0  5  0  0  0  0  0  0  0  0  0  0
    \\    2.9500    1.3000    0.0000 H   0  0  0  0  0  0  0  0  0  0  0  0
    \\  1  2  1  0
    \\  2  3  2  0
    \\  3  4  1  0
    \\M  END
    \\$$$$
    \\second
    \\
;

test "a molfile gives atoms, bond orders and charges" {
    try std.testing.expectEqual(Format.mol, detect(ethanol_mol).?);
    var c = try read(std.testing.allocator, ethanol_mol, .mol, .{});
    defer c.deinit();
    try std.testing.expectEqualStrings("ethanol", c.name);
    // The hydrogen and its bond are left out.
    try std.testing.expectEqual(@as(usize, 3), c.atoms.len);
    try std.testing.expectEqual(@as(usize, 2), c.bonds.len);
    try std.testing.expectEqual(@as(u8, 2), c.bonds[1].order);
    try std.testing.expectEqualStrings("O ", &c.atoms[2].element);
    try std.testing.expectEqual(@as(i8, -1), c.atoms[2].charge);

    var with_h = try read(std.testing.allocator, ethanol_mol, .mol, .{ .hydrogens = true });
    defer with_h.deinit();
    try std.testing.expectEqual(@as(usize, 4), with_h.atoms.len);
    try std.testing.expectEqual(@as(usize, 3), with_h.bonds.len);
}

test "a V3000 molfile is read by its blocks" {
    const text =
        \\
        \\  test
        \\
        \\  0  0  0     0  0            999 V3000
        \\M  V30 BEGIN CTAB
        \\M  V30 COUNTS 3 2 0 0 0
        \\M  V30 BEGIN ATOM
        \\M  V30 1 C 0.0 0.0 0.0 0
        \\M  V30 2 N 1.4 0.0 0.0 0 CHG=1
        \\M  V30 5 Cl 2.8 0.5 0.0 0
        \\M  V30 END ATOM
        \\M  V30 BEGIN BOND
        \\M  V30 1 3 1 2
        \\M  V30 2 1 2 5
        \\M  V30 END BOND
        \\M  V30 END CTAB
        \\M  END
        \\
    ;
    try std.testing.expectEqual(Format.mol, detect(text).?);
    var c = try read(std.testing.allocator, text, .mol, .{});
    defer c.deinit();
    try std.testing.expectEqual(@as(usize, 3), c.atoms.len);
    try std.testing.expectEqualStrings("CL", &c.atoms[2].element);
    try std.testing.expectEqual(@as(i8, 1), c.atoms[1].charge);
    try std.testing.expectEqual(@as(u8, 3), c.bonds[0].order);
    try std.testing.expectEqual(@as(u32, 2), c.bonds[1].b);
}

test "a MOL2 file gives the first molecule" {
    const text =
        \\# made by hand
        \\@<TRIPOS>MOLECULE
        \\benzene bit
        \\ 3 2 1
        \\SMALL
        \\@<TRIPOS>ATOM
        \\      1 C1   0.000 0.000 0.000 C.ar 1 BEN 0.0
        \\      2 C2   1.390 0.000 0.000 C.ar 1 BEN 0.0
        \\      3 BR   2.900 0.900 0.000 Br   1 BEN 0.0
        \\@<TRIPOS>BOND
        \\ 1 1 2 ar
        \\ 2 2 3 1
        \\@<TRIPOS>MOLECULE
        \\other
        \\@<TRIPOS>ATOM
        \\      1 N1   9.000 9.000 9.000 N.3 1 XXX 0.0
        \\
    ;
    try std.testing.expectEqual(Format.mol2, detect(text).?);
    var c = try read(std.testing.allocator, text, .mol2, .{});
    defer c.deinit();
    try std.testing.expectEqualStrings("benzene bit", c.name);
    try std.testing.expectEqual(@as(usize, 3), c.atoms.len);
    try std.testing.expectEqualStrings("BR", &c.atoms[2].element);
    try std.testing.expectEqual(@as(usize, 2), c.bonds.len);
}

test "an XYZ file has its bonds found by distance" {
    const text =
        \\3
        \\water
        \\O 0.000 0.000 0.117
        \\H 0.000 0.757 -0.471
        \\H 0.000 -0.757 -0.471
        \\
    ;
    try std.testing.expectEqual(Format.xyz, detect(text).?);
    var c = try read(std.testing.allocator, text, .xyz, .{ .hydrogens = true });
    defer c.deinit();
    try std.testing.expectEqual(@as(usize, 3), c.atoms.len);
    // Both O-H, and not H-H, which are 1.5 A apart.
    try std.testing.expectEqual(@as(usize, 2), c.bonds.len);
}

test "other text is none of these" {
    try std.testing.expect(detect("data_1ABC\n_entry.id 1ABC\n") == null);
    try std.testing.expect(detect("HEADER    OXYGEN TRANSPORT\nATOM      1  N   VAL A   1\n") == null);
    try std.testing.expect(detect("") == null);
}
