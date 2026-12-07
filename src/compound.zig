//! A chemical component: its atoms in 3D and its bonds with their orders.
//!
//! This reads the wwPDB Chemical Component Dictionary format, where one data
//! block is one component described by `chem_comp_atom` and
//! `chem_comp_bond`. A file may hold one block or the whole dictionary.
//!
//! Definitions and edge cases:
//! - Coordinates are the ideal ones (`pdbx_model_Cartn_*_ideal`) when every
//!   atom has them, otherwise the model ones (`model_Cartn_*`), otherwise the
//!   component cannot be drawn. The two sets are never mixed.
//! - Hydrogen and deuterium atoms, and the bonds to them, are dropped unless
//!   `Options.hydrogens` is set.
//! - Bond order comes from `value_order` (`SING`, `DOUB`, `TRIP`; anything
//!   else counts as single). Aromatic rings are drawn with the alternating
//!   orders the dictionary records, not with a ring symbol.
//! - A bond naming an atom that is not in the block is ignored.

const std = @import("std");
const cif = @import("cif.zig");
const structure = @import("structure.zig");
const vec = @import("vec.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;

pub const Atom = struct {
    pos: Vec3,
    /// Element symbol, upper case, padded with a space.
    element: [2]u8,
    charge: i8 = 0,
};

pub const Bond = struct {
    a: u32,
    b: u32,
    /// 1, 2 or 3.
    order: u8,
};

pub const Compound = struct {
    arena: std.heap.ArenaAllocator,
    id: []const u8 = "",
    name: []const u8 = "",
    atoms: []Atom = &.{},
    bonds: []Bond = &.{},

    pub fn deinit(self: *Compound) void {
        self.arena.deinit();
    }
};

/// Where the sticks of a bond lie relative to the line between its atoms,
/// in view space: one offset per stick.
pub const Offsets = struct {
    items: [3]Vec3 = undefined,
    len: usize = 0,

    pub fn slice(self: *const Offsets) []const Vec3 {
        return self.items[0..self.len];
    }
};

/// A single bond is one stick on the axis. The sticks of a double or triple
/// bond are spread in the plane the bond shares with a neighbouring atom, as
/// a structural formula draws them, or across the picture when the bond has
/// no neighbour to define a plane.
pub fn bondOffsets(c: *const Compound, bond: Bond, view: anytype) Offsets {
    var out: Offsets = .{};
    if (bond.order <= 1) {
        out.items[0] = .{ 0, 0, 0 };
        out.len = 1;
        return out;
    }
    const pa = view.apply(c.atoms[bond.a].pos);
    const pb = view.apply(c.atoms[bond.b].pos);
    const axis = vec.normalizeOr(vec.sub(pb, pa), .{ 1, 0, 0 });
    var spread: Vec3 = vec.normalizeOr(vec.cross(axis, .{ 0, 0, 1 }), .{ 0, 1, 0 });
    for (c.bonds) |other| {
        const shares_a = other.a == bond.a or other.b == bond.a;
        const shares_b = other.a == bond.b or other.b == bond.b;
        if (shares_a == shares_b) continue; // the bond itself, or unrelated
        const hub = if (shares_a) bond.a else bond.b;
        const far = if (other.a == hub) other.b else other.a;
        const toward = vec.sub(view.apply(c.atoms[far].pos), view.apply(c.atoms[hub].pos));
        // The part of the neighbour's direction that is across the bond.
        const across = vec.sub(toward, vec.scale(axis, vec.dot(toward, axis)));
        if (vec.length(across) > 0.2) {
            spread = vec.normalizeOr(across, spread);
            break;
        }
    }
    if (bond.order == 2) {
        out.items[0] = vec.scale(spread, 0.19);
        out.items[1] = vec.scale(spread, -0.19);
        out.len = 2;
    } else {
        out.items[0] = .{ 0, 0, 0 };
        out.items[1] = vec.scale(spread, 0.26);
        out.items[2] = vec.scale(spread, -0.26);
        out.len = 3;
    }
    return out;
}

pub const Options = struct {
    /// Component to read from a file with several, or `null` for the first.
    id: ?[]const u8 = null,
    hydrogens: bool = false,
};

pub const ReadError = cif.Error || Allocator.Error || error{ NoCoordinates, ComponentNotFound };

/// Whether `source` describes chemical components rather than an entry.
/// Entries may carry `chem_comp_atom` too (without coordinates), so what
/// tells them apart is `atom_site`, which only an entry has.
pub fn looksLike(source: []const u8) bool {
    const head = source[0..@min(source.len, 1 << 16)];
    return std.mem.indexOf(u8, head, "_chem_comp_atom.") != null and
        std.mem.indexOf(u8, source, "_atom_site.") == null;
}

/// One data block of a dictionary file.
pub const Block = struct { id: []const u8, text: []const u8 };

/// Walks the data blocks of `source` without tokenizing them: a block starts
/// at a line that begins with `data_`.
pub const BlockIterator = struct {
    source: []const u8,
    pos: ?usize,

    pub fn init(source: []const u8) BlockIterator {
        return .{ .source = source, .pos = nextStart(source, 0) };
    }

    fn nextStart(source: []const u8, from: usize) ?usize {
        var at = from;
        while (at < source.len) {
            if (std.mem.startsWith(u8, source[at..], "data_")) return at;
            const eol = std.mem.indexOfScalarPos(u8, source, at, '\n') orelse return null;
            at = eol + 1;
        }
        return null;
    }

    pub fn next(self: *BlockIterator) ?Block {
        const start = self.pos orelse return null;
        const eol = std.mem.indexOfScalarPos(u8, self.source, start, '\n') orelse self.source.len;
        const end = nextStart(self.source, @min(eol + 1, self.source.len));
        self.pos = end;
        return .{
            .id = std.mem.trim(u8, self.source[start + 5 .. eol], " \t\r"),
            .text = self.source[start .. end orelse self.source.len],
        };
    }
};

const AtomField = enum {
    atom_id,
    type_symbol,
    charge,
    model_Cartn_x,
    model_Cartn_y,
    model_Cartn_z,
    pdbx_model_Cartn_x_ideal,
    pdbx_model_Cartn_y_ideal,
    pdbx_model_Cartn_z_ideal,
};
const BondField = enum { atom_id_1, atom_id_2, value_order };
const NameField = enum { id, name };
const Category = enum { chem_comp, chem_comp_atom, chem_comp_bond };

const max_fields = std.enums.values(AtomField).len;
const Row = [max_fields]?cif.Value;
const empty_row: Row = @splat(null);

fn fieldIndex(category: Category, item: []const u8) ?usize {
    return switch (category) {
        .chem_comp => @backingInt(std.meta.stringToEnum(NameField, item) orelse return null),
        .chem_comp_atom => @backingInt(std.meta.stringToEnum(AtomField, item) orelse return null),
        .chem_comp_bond => @backingInt(std.meta.stringToEnum(BondField, item) orelse return null),
    };
}

fn get(row: *const Row, field: anytype) ?[]const u8 {
    const value = row[@backingInt(field)] orelse return null;
    if (value.isNull()) return null;
    return value.text;
}

fn coordinate(row: *const Row, fields: [3]AtomField) ?Vec3 {
    var out: Vec3 = undefined;
    for (fields, 0..) |f, k| out[k] = std.fmt.parseFloat(f32, get(row, f) orelse return null) catch return null;
    return out;
}

const RawAtom = struct {
    name: []const u8,
    element: [2]u8,
    charge: i8,
    model: ?Vec3,
    ideal: ?Vec3,
};
const RawBond = struct { a: []const u8, b: []const u8, order: u8 };

const Collector = struct {
    scratch: Allocator,
    atoms: std.ArrayList(RawAtom) = .empty,
    bonds: std.ArrayList(RawBond) = .empty,
    id: []const u8 = "",
    name: []const u8 = "",

    fn row(self: *Collector, category: Category, values: *const Row) Allocator.Error!void {
        switch (category) {
            .chem_comp => {
                if (get(values, NameField.id)) |text| self.id = text;
                if (get(values, NameField.name)) |text| self.name = text;
            },
            .chem_comp_atom => {
                const name = get(values, AtomField.atom_id) orelse return;
                try self.atoms.append(self.scratch, .{
                    .name = name,
                    .element = structure.elementOf(get(values, AtomField.type_symbol), name),
                    .charge = std.fmt.parseInt(i8, get(values, AtomField.charge) orelse "0", 10) catch 0,
                    .model = coordinate(values, .{ .model_Cartn_x, .model_Cartn_y, .model_Cartn_z }),
                    .ideal = coordinate(values, .{ .pdbx_model_Cartn_x_ideal, .pdbx_model_Cartn_y_ideal, .pdbx_model_Cartn_z_ideal }),
                });
            },
            .chem_comp_bond => {
                const order_text = get(values, BondField.value_order) orelse "SING";
                const order: u8 = if (std.ascii.eqlIgnoreCase(order_text, "DOUB"))
                    2
                else if (std.ascii.eqlIgnoreCase(order_text, "TRIP"))
                    3
                else
                    1;
                try self.bonds.append(self.scratch, .{
                    .a = get(values, BondField.atom_id_1) orelse return,
                    .b = get(values, BondField.atom_id_2) orelse return,
                    .order = order,
                });
            },
        }
    }
};

fn isHydrogen(element: [2]u8) bool {
    return std.mem.eql(u8, &element, "H ") or std.mem.eql(u8, &element, "D ");
}

/// Reads one component. `source` only has to live until this returns.
pub fn read(gpa: Allocator, source: []const u8, options: Options) ReadError!Compound {
    var text = source;
    if (options.id) |wanted| {
        var blocks = BlockIterator.init(source);
        text = while (blocks.next()) |block| {
            if (std.ascii.eqlIgnoreCase(block.id, wanted)) break block.text;
        } else return error.ComponentNotFound;
    }

    var scratch_arena = std.heap.ArenaAllocator.init(gpa);
    defer scratch_arena.deinit();
    const scratch = scratch_arena.allocator();
    var collector: Collector = .{ .scratch = scratch };

    var tokens = cif.Tokenizer.init(text);
    var columns: std.ArrayList(?usize) = .empty;
    var pair_category: ?Category = null;
    var pair_row: Row = empty_row;
    var blocks_seen: usize = 0;
    var peeked: ?cif.Token = null;
    outer: while (true) {
        const token = if (peeked) |t| t else try tokens.next();
        peeked = null;
        switch (token) {
            .eof => break,
            .value => {},
            .data => {
                blocks_seen += 1;
                if (blocks_seen > 1) break :outer;
            },
            .tag => |tag| {
                const parts = cif.splitTag(tag);
                const category = std.meta.stringToEnum(Category, parts.category);
                if (category != pair_category) {
                    if (pair_category) |c| try collector.row(c, &pair_row);
                    pair_category = category;
                    pair_row = empty_row;
                }
                const value = try tokens.next();
                if (value != .value) {
                    peeked = value;
                    continue;
                }
                if (category) |c| {
                    if (fieldIndex(c, parts.item)) |index| pair_row[index] = value.value;
                }
            },
            .loop => {
                if (pair_category) |c| try collector.row(c, &pair_row);
                pair_category = null;
                pair_row = empty_row;
                columns.clearRetainingCapacity();
                var category: ?Category = null;
                var next = try tokens.next();
                while (next == .tag) : (next = try tokens.next()) {
                    const parts = cif.splitTag(next.tag);
                    if (columns.items.len == 0) category = std.meta.stringToEnum(Category, parts.category);
                    try columns.append(scratch, if (category) |c| fieldIndex(c, parts.item) else null);
                }
                var row: Row = empty_row;
                var column: usize = 0;
                while (next == .value) : (next = try tokens.next()) {
                    const c = category orelse continue;
                    if (columns.items[column]) |index| row[index] = next.value;
                    column += 1;
                    if (column == columns.items.len) {
                        try collector.row(c, &row);
                        row = empty_row;
                        column = 0;
                    }
                }
                peeked = next;
            },
        }
    }
    if (pair_category) |c| try collector.row(c, &pair_row);

    const raw = collector.atoms.items;
    if (raw.len == 0) return error.NoCoordinates;
    var all_ideal = true;
    var all_model = true;
    for (raw) |atom| {
        all_ideal = all_ideal and atom.ideal != null;
        all_model = all_model and atom.model != null;
    }
    if (!all_ideal and !all_model) return error.NoCoordinates;

    var result: Compound = .{ .arena = std.heap.ArenaAllocator.init(gpa) };
    errdefer result.deinit();
    const arena = result.arena.allocator();

    // Index of each kept atom, by position in `raw`.
    const kept = try scratch.alloc(?u32, raw.len);
    var atoms: std.ArrayList(Atom) = .empty;
    var by_name: std.StringHashMapUnmanaged(usize) = .empty;
    for (raw, 0..) |atom, i| {
        try by_name.put(scratch, atom.name, i);
        kept[i] = null;
        if (!options.hydrogens and isHydrogen(atom.element)) continue;
        kept[i] = @intCast(atoms.items.len);
        try atoms.append(scratch, .{
            .pos = if (all_ideal) atom.ideal.? else atom.model.?,
            .element = atom.element,
            .charge = atom.charge,
        });
    }
    if (atoms.items.len == 0) return error.NoCoordinates;
    var bonds: std.ArrayList(Bond) = .empty;
    for (collector.bonds.items) |bond| {
        const a = kept[by_name.get(bond.a) orelse continue] orelse continue;
        const b = kept[by_name.get(bond.b) orelse continue] orelse continue;
        try bonds.append(scratch, .{ .a = a, .b = b, .order = bond.order });
    }
    result.atoms = try arena.dupe(Atom, atoms.items);
    result.bonds = try arena.dupe(Bond, bonds.items);
    result.id = try arena.dupe(u8, collector.id);
    result.name = try arena.dupe(u8, collector.name);
    return result;
}

const demo =
    \\data_AAA
    \\_chem_comp.id AAA
    \\_chem_comp.name "first one"
    \\loop_
    \\_chem_comp_atom.comp_id
    \\_chem_comp_atom.atom_id
    \\_chem_comp_atom.type_symbol
    \\_chem_comp_atom.charge
    \\_chem_comp_atom.model_Cartn_x
    \\_chem_comp_atom.model_Cartn_y
    \\_chem_comp_atom.model_Cartn_z
    \\_chem_comp_atom.pdbx_model_Cartn_x_ideal
    \\_chem_comp_atom.pdbx_model_Cartn_y_ideal
    \\_chem_comp_atom.pdbx_model_Cartn_z_ideal
    \\AAA C1 C 0 10.0 0.0 0.0 0.0 0.0 0.0
    \\AAA O1 O -1 11.2 0.0 0.0 1.2 0.0 0.0
    \\AAA H1 H 0 9.0 0.0 0.0 -1.0 0.0 0.0
    \\loop_
    \\_chem_comp_bond.comp_id
    \\_chem_comp_bond.atom_id_1
    \\_chem_comp_bond.atom_id_2
    \\_chem_comp_bond.value_order
    \\AAA C1 O1 DOUB
    \\AAA C1 H1 SING
    \\data_ZN
    \\_chem_comp.id ZN
    \\_chem_comp_atom.comp_id ZN
    \\_chem_comp_atom.atom_id ZN
    \\_chem_comp_atom.type_symbol ZN
    \\_chem_comp_atom.model_Cartn_x 0.0
    \\_chem_comp_atom.model_Cartn_y 0.0
    \\_chem_comp_atom.model_Cartn_z 0.0
    \\_chem_comp_atom.pdbx_model_Cartn_x_ideal ?
    \\_chem_comp_atom.pdbx_model_Cartn_y_ideal ?
    \\_chem_comp_atom.pdbx_model_Cartn_z_ideal ?
    \\
;

test "read takes the first block, ideal coordinates and no hydrogens" {
    try std.testing.expect(looksLike(demo));
    var c = try read(std.testing.allocator, demo, .{});
    defer c.deinit();
    try std.testing.expectEqualStrings("AAA", c.id);
    try std.testing.expectEqualStrings("first one", c.name);
    try std.testing.expectEqual(@as(usize, 2), c.atoms.len);
    try std.testing.expectEqual(@as(f32, 1.2), c.atoms[1].pos[0]);
    try std.testing.expectEqual(@as(i8, -1), c.atoms[1].charge);
    try std.testing.expectEqual(@as(usize, 1), c.bonds.len);
    try std.testing.expectEqual(@as(u8, 2), c.bonds[0].order);

    var with_h = try read(std.testing.allocator, demo, .{ .hydrogens = true });
    defer with_h.deinit();
    try std.testing.expectEqual(@as(usize, 3), with_h.atoms.len);
    try std.testing.expectEqual(@as(usize, 2), with_h.bonds.len);
}

test "read finds a block by id and falls back to model coordinates" {
    var c = try read(std.testing.allocator, demo, .{ .id = "zn" });
    defer c.deinit();
    try std.testing.expectEqual(@as(usize, 1), c.atoms.len);
    try std.testing.expectEqualStrings("ZN", &c.atoms[0].element);
    try std.testing.expectError(error.ComponentNotFound, read(std.testing.allocator, demo, .{ .id = "XXX" }));

    var blocks = BlockIterator.init(demo);
    try std.testing.expectEqualStrings("AAA", blocks.next().?.id);
    try std.testing.expectEqualStrings("ZN", blocks.next().?.id);
    try std.testing.expect(blocks.next() == null);
}
