//! A chemical component: its atoms in 3D and its bonds with their orders.
//!
//! This reads the wwPDB Chemical Component Dictionary format, where one data
//! block is one component described by `chem_comp_atom` and
//! `chem_comp_bond`. A file may hold one block or the whole dictionary.
//!
//! Definitions and edge cases:
//! - Coordinates are the ideal ones (`pdbx_model_Cartn_*_ideal`) when every
//!   atom has them, otherwise the model ones (`model_Cartn_*`), otherwise the
//!   component cannot be drawn; `Options.coords` asks for the model ones
//!   first instead. A set that any atom lacks (`?`) counts as missing as a
//!   whole: the two sets are never mixed, and no atom is left out.
//!   `Compound.coords` says which set was drawn.
//! - Hydrogen and deuterium atoms, and the bonds to them, are dropped unless
//!   `Options.hydrogens` is set.
//! - Bond order comes from `value_order` (`SING`, `DOUB`, `TRIP`; anything
//!   else counts as single). Aromatic rings are drawn with the alternating
//!   orders the dictionary records, not with a ring symbol.
//! - A bond naming an atom that is not in the block is ignored.

const std = @import("std");
const bonds = @import("bonds.zig");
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
    /// The atom's name (`chem_comp_atom.atom_id`) padded with spaces, cut
    /// at four letters; blank where the file names none.
    name: [4]u8 = "    ".*,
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
    /// Of a component read from its definition, the set of coordinates
    /// drawn; null for other formats.
    coords: ?Coords = null,
    /// That set is not the one `Options.coords` asked for, which was
    /// missing.
    fallback: bool = false,

    pub fn deinit(self: *Compound) void {
        self.arena.deinit();
    }
};

/// The id selections know `c` by: its own, or `UNL` for one without, such as
/// a SMILES string's.
pub fn idOf(c: *const Compound) []const u8 {
    return if (c.id.len > 0) c.id else "UNL";
}

/// `c` as an entry whose one hetero group is the component, for selections
/// to read: `all`, `ligand`, `:ATP` and `@N1` name its atoms, which keep
/// their order. An atom the file does not name is named by its element and
/// its place among the atoms, such as `C3`. The names go to `names` where it
/// is given. Everything is allocated from `arena`; the entry is not to be
/// freed.
pub fn asEntry(arena: Allocator, c: *const Compound, names: ?[][]const u8) Allocator.Error!structure.Structure {
    const id = idOf(c);
    const key = structure.nameKey(id);
    const atoms = try arena.alloc(structure.Atom, c.atoms.len);
    for (c.atoms, atoms, 0..) |*atom, *one, k| {
        var name: []const u8 = std.mem.trimEnd(u8, &atom.name, " ");
        if (name.len == 0) name = try std.fmt.allocPrint(arena, "{s}{d}", .{ std.mem.trimEnd(u8, &atom.element, " "), k + 1 });
        if (names) |all| all[k] = name;
        one.* = .{ .pos = atom.pos, .element = atom.element, .chain = 0, .entity = 0, .hetero = true, .group = 0, .comp_key = key, .name_key = structure.nameKey(name), .number = 1, .name = structure.packName(name) };
    }
    const components = try arena.dupe(structure.Component, &.{.{ .key = key, .id = id }});
    return .{ .arena = .init(arena), .atoms = atoms, .hetero_count = atoms.len, .components = components };
}

/// The sticks of `c.bonds[index]` in view space; see `bonds.offsets`.
pub fn bondOffsets(c: *const Compound, index: usize, view: anytype) bonds.Offsets {
    const bond = c.bonds[index];
    const pa = view.apply(c.atoms[bond.a].pos);
    const pb = view.apply(c.atoms[bond.b].pos);
    if (bond.order <= 1) return bonds.offsets(pa, pb, 1, null, 0);
    var neighbour: ?Vec3 = null;
    for (c.bonds, 0..) |other, i| {
        if (i == index) continue;
        const far: ?u32 = if (other.a == bond.a or other.a == bond.b)
            other.b
        else if (other.b == bond.a or other.b == bond.b)
            other.a
        else
            null;
        if (far) |atom| {
            neighbour = view.apply(c.atoms[atom].pos);
            break;
        }
    }
    return bonds.offsets(pa, pb, bond.order, neighbour, 0.38);
}

/// A component's two sets of coordinates: `pdbx_model_Cartn_*_ideal`, and
/// `model_Cartn_*`, those of one entry it was seen in.
pub const Coords = enum { ideal, model };

pub const Options = struct {
    /// Component to read from a file with several, or `null` for the first.
    id: ?[]const u8 = null,
    hydrogens: bool = false,
    /// The set drawn where every atom has it; else the other.
    coords: Coords = .ideal,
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
    for (out) |v| if (!(@abs(v) <= 1e6)) return null;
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
    const use_ideal = if (options.coords == .ideal) all_ideal else !all_model;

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
            .pos = if (use_ideal) atom.ideal.? else atom.model.?,
            .element = atom.element,
            .charge = atom.charge,
            .name = structure.packName(atom.name),
        });
    }
    if (atoms.items.len == 0) return error.NoCoordinates;
    var kept_bonds: std.ArrayList(Bond) = .empty;
    for (collector.bonds.items) |bond| {
        const a = kept[by_name.get(bond.a) orelse continue] orelse continue;
        const b = kept[by_name.get(bond.b) orelse continue] orelse continue;
        try kept_bonds.append(scratch, .{ .a = a, .b = b, .order = bond.order });
    }
    result.atoms = try arena.dupe(Atom, atoms.items);
    result.bonds = try arena.dupe(Bond, kept_bonds.items);
    result.id = try arena.dupe(u8, collector.id);
    result.name = try arena.dupe(u8, collector.name);
    result.coords = if (use_ideal) .ideal else .model;
    result.fallback = result.coords != options.coords;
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

test "the coordinates asked for are drawn, and the other set where any atom lacks them" {
    const gpa = std.testing.allocator;
    // Both sets: each is drawn as asked.
    var ideal = try read(gpa, demo, .{});
    defer ideal.deinit();
    try std.testing.expectEqual(@as(?Coords, .ideal), ideal.coords);
    try std.testing.expectEqual(@as(f32, 1.2), ideal.atoms[1].pos[0]);
    var model = try read(gpa, demo, .{ .coords = .model });
    defer model.deinit();
    try std.testing.expectEqual(@as(?Coords, .model), model.coords);
    try std.testing.expectEqual(@as(f32, 11.2), model.atoms[1].pos[0]);

    // No ideal set: the model one, asked for or not.
    var zinc = try read(gpa, demo, .{ .id = "ZN" });
    defer zinc.deinit();
    try std.testing.expectEqual(@as(?Coords, .model), zinc.coords);

    // One atom without a model position: that set is missing as a whole,
    // and the ideal one is drawn, every atom of it.
    const part =
        \\data_PRT
        \\loop_
        \\_chem_comp_atom.comp_id
        \\_chem_comp_atom.atom_id
        \\_chem_comp_atom.type_symbol
        \\_chem_comp_atom.model_Cartn_x
        \\_chem_comp_atom.model_Cartn_y
        \\_chem_comp_atom.model_Cartn_z
        \\_chem_comp_atom.pdbx_model_Cartn_x_ideal
        \\_chem_comp_atom.pdbx_model_Cartn_y_ideal
        \\_chem_comp_atom.pdbx_model_Cartn_z_ideal
        \\PRT C1 C 5.0 0.0 0.0 0.0 0.0 0.0
        \\PRT O1 O ? ? ? 1.4 0.0 0.0
        \\
    ;
    var fallen = try read(gpa, part, .{ .coords = .model });
    defer fallen.deinit();
    try std.testing.expectEqual(@as(?Coords, .ideal), fallen.coords);
    try std.testing.expect(fallen.fallback and !ideal.fallback and !model.fallback and zinc.fallback);
    try std.testing.expectEqual(@as(usize, 2), fallen.atoms.len);
    try std.testing.expectEqual(@as(f32, 1.4), fallen.atoms[1].pos[0]);
}
