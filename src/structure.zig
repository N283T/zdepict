//! What a drawing needs from a PDBx/mmCIF entry, and the reader that fills it.
//!
//! The reader is specific to drawing. Per polymer residue it keeps the few
//! atoms a cartoon is built from; per atom it keeps a position, an element and
//! which chain it belongs to, which is all a space-filling picture needs. It
//! does not keep names, occupancies or anything else of a general atom table.
//!
//! Definitions and edge cases:
//! - Only the first data block and the first model
//!   (`_atom_site.pdbx_PDB_model_num`) are read.
//! - A row is a polymer residue when `label_seq_id` is a number. Its identity
//!   is (`label_asym_id`, `label_seq_id`), so modified residues written as
//!   HETATM stay in the chain.
//! - A residue with a `CA` atom is protein and is traced through `CA`, with
//!   `O` as the guide that sets the ribbon's plane. Otherwise a residue with
//!   `P` or `C4'` is nucleic and is traced through `P` (or `C4'` where `P` is
//!   missing, as at a 5' end). A polymer residue with neither is dropped.
//! - Of a residue's alternate locations only the first `label_alt_id` in file
//!   order is kept.
//! - Water (`HOH`, `DOD`) and hydrogen atoms are dropped everywhere.
//! - Every other atom outside a polymer residue is a hetero atom. This
//!   includes ligands, ions and branched (carbohydrate) entities. Hetero
//!   atoms of one residue (`label_asym_id`, `auth_seq_id`, `label_comp_id`)
//!   share a `group`.
//! - A nucleic residue records where its base is drawn from and to: `C1'`
//!   and the base atom furthest along it (`N1` of a purine, recognised by
//!   its `N9`; `N3` of a pyrimidine).
//! - Secondary structure comes from `struct_conf` (types starting with
//!   `HELX`) and `struct_sheet_range`. `recorded_ss` says whether the entry
//!   had either; `secondary.zig` assigns it from geometry when it had not.
//! - Tag names are matched case-sensitively, as wwPDB writes them.

const std = @import("std");
const cif = @import("cif.zig");
const vec = @import("vec.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;

pub const SecondaryStructure = enum { coil, helix, strand };
pub const ResidueKind = enum { protein, nucleic };

pub const Residue = struct {
    seq: i32,
    kind: ResidueKind,
    /// `CA` for protein, `P` or `C4'` for nucleic acid.
    trace: Vec3,
    /// Carbonyl `O` of a protein residue, when present.
    guide: ?Vec3,
    ss: SecondaryStructure = .coil,
    /// `B_iso_or_equiv` of the trace atom; pLDDT in predicted models.
    b_factor: f32 = 0,
    /// `C1'` and the far base atom of a nucleic residue.
    sugar: ?Vec3 = null,
    base_tip: ?Vec3 = null,
};

pub const Chain = struct {
    /// `label_asym_id`.
    asym: []const u8,
    /// Ordinal of `label_entity_id` in order of first appearance.
    entity: u32,
    /// Ordinal of `label_asym_id` among all asym ids, hetero ones included.
    ordinal: u32,
    residues: []Residue,
};

pub const Atom = struct {
    pos: Vec3,
    /// Element symbol, upper case, padded with a space.
    element: [2]u8,
    /// Ordinals as in `Chain`.
    chain: u32,
    entity: u32,
    hetero: bool,
    /// Residue ordinal; atoms of one residue are consecutive.
    group: u32,
};

pub const Structure = struct {
    arena: std.heap.ArenaAllocator,
    chains: []Chain = &.{},
    /// Every heavy atom that is not water, in file order.
    atoms: []Atom = &.{},
    hetero_count: usize = 0,
    recorded_ss: bool = false,

    pub fn deinit(self: *Structure) void {
        self.arena.deinit();
    }

    pub fn residueCount(self: *const Structure) usize {
        var n: usize = 0;
        for (self.chains) |chain| n += chain.residues.len;
        return n;
    }
};

pub const ReadError = cif.Error || Allocator.Error || error{NoCoordinates};

const Category = enum { atom_site, struct_conf, struct_sheet_range };

const AtomField = enum {
    type_symbol,
    label_atom_id,
    label_comp_id,
    label_asym_id,
    label_seq_id,
    Cartn_x,
    Cartn_y,
    Cartn_z,
    pdbx_PDB_model_num,
    label_entity_id,
    auth_seq_id,
    B_iso_or_equiv,
    label_alt_id,
};
const ConfField = enum { conf_type_id, beg_label_asym_id, beg_label_seq_id, end_label_seq_id };
const SheetField = enum { beg_label_asym_id, beg_label_seq_id, end_label_seq_id };

fn FieldOf(comptime category: Category) type {
    return switch (category) {
        .atom_site => AtomField,
        .struct_conf => ConfField,
        .struct_sheet_range => SheetField,
    };
}

const max_fields = std.enums.values(AtomField).len;
const Row = [max_fields]?cif.Value;
const empty_row: Row = @splat(null);

fn fieldIndex(category: Category, item: []const u8) ?usize {
    switch (category) {
        inline else => |c| {
            const field = std.meta.stringToEnum(FieldOf(c), item) orelse return null;
            return @backingInt(field);
        },
    }
}

fn get(row: *const Row, field: anytype) ?[]const u8 {
    const value = row[@backingInt(field)] orelse return null;
    if (value.isNull()) return null;
    return value.text;
}

const Range = struct {
    asym: []const u8,
    beg: i32,
    end: i32,
    ss: SecondaryStructure,
};

const Pending = struct {
    asym: []const u8,
    seq: i32,
    ca: ?Vec3 = null,
    o: ?Vec3 = null,
    p: ?Vec3 = null,
    c4: ?Vec3 = null,
    c1: ?Vec3 = null,
    n1: ?Vec3 = null,
    n3: ?Vec3 = null,
    n9: ?Vec3 = null,
    b_ca: f32 = 0,
    b_p: f32 = 0,
};

const ChainSpan = struct { asym: []const u8, entity: u32, ordinal: u32, start: usize, len: usize };

const Builder = struct {
    scratch: Allocator,
    residues: std.ArrayList(Residue) = .empty,
    spans: std.ArrayList(ChainSpan) = .empty,
    atoms: std.ArrayList(Atom) = .empty,
    hetero_count: usize = 0,
    ranges: std.ArrayList(Range) = .empty,
    pending: ?Pending = null,
    first_model: ?[]const u8 = null,
    asyms: std.StringHashMapUnmanaged(u32) = .empty,
    entities: std.StringHashMapUnmanaged(u32) = .empty,
    group: u32 = 0,
    // Identity of the residue the previous atom belonged to.
    last_asym: []const u8 = "",
    last_seq: []const u8 = "",
    last_comp: []const u8 = "",
    /// The alternate location kept for the current residue.
    kept_alt: ?[]const u8 = null,
    pending_entity: u32 = 0,
    pending_ordinal: u32 = 0,

    fn ordinal(self: *Builder, map: *std.StringHashMapUnmanaged(u32), text: []const u8) Allocator.Error!u32 {
        const entry = try map.getOrPut(self.scratch, text);
        if (!entry.found_existing) entry.value_ptr.* = map.count() - 1;
        return entry.value_ptr.*;
    }

    fn row(self: *Builder, category: Category, values: *const Row) Allocator.Error!void {
        switch (category) {
            .atom_site => try self.atom(values),
            .struct_conf => {
                const kind = get(values, ConfField.conf_type_id) orelse return;
                if (!std.mem.startsWith(u8, kind, "HELX")) return;
                try self.range(
                    .helix,
                    get(values, ConfField.beg_label_asym_id),
                    get(values, ConfField.beg_label_seq_id),
                    get(values, ConfField.end_label_seq_id),
                );
            },
            .struct_sheet_range => try self.range(
                .strand,
                get(values, SheetField.beg_label_asym_id),
                get(values, SheetField.beg_label_seq_id),
                get(values, SheetField.end_label_seq_id),
            ),
        }
    }

    fn range(
        self: *Builder,
        ss: SecondaryStructure,
        asym: ?[]const u8,
        beg: ?[]const u8,
        end: ?[]const u8,
    ) Allocator.Error!void {
        const a = asym orelse return;
        const b = std.fmt.parseInt(i32, beg orelse return, 10) catch return;
        const e = std.fmt.parseInt(i32, end orelse return, 10) catch return;
        try self.ranges.append(self.scratch, .{ .asym = a, .beg = @min(b, e), .end = @max(b, e), .ss = ss });
    }

    fn atom(self: *Builder, values: *const Row) Allocator.Error!void {
        if (get(values, AtomField.pdbx_PDB_model_num)) |model| {
            if (self.first_model) |first| {
                if (!std.mem.eql(u8, first, model)) return;
            } else self.first_model = model;
        }
        const pos: Vec3 = .{
            std.fmt.parseFloat(f32, get(values, AtomField.Cartn_x) orelse return) catch return,
            std.fmt.parseFloat(f32, get(values, AtomField.Cartn_y) orelse return) catch return,
            std.fmt.parseFloat(f32, get(values, AtomField.Cartn_z) orelse return) catch return,
        };
        const asym = get(values, AtomField.label_asym_id) orelse return;
        const name = get(values, AtomField.label_atom_id) orelse "";
        const comp = get(values, AtomField.label_comp_id) orelse "";
        if (std.mem.eql(u8, comp, "HOH") or std.mem.eql(u8, comp, "DOD")) return;
        const element = elementOf(get(values, AtomField.type_symbol), name);
        if (std.mem.eql(u8, &element, "H ") or std.mem.eql(u8, &element, "D ")) return;

        const seq_text = get(values, AtomField.label_seq_id);
        const seq: ?i32 = if (seq_text) |text| std.fmt.parseInt(i32, text, 10) catch null else null;
        const residue_text = seq_text orelse get(values, AtomField.auth_seq_id) orelse "";
        if (!std.mem.eql(u8, asym, self.last_asym) or !std.mem.eql(u8, residue_text, self.last_seq) or
            !std.mem.eql(u8, comp, self.last_comp))
        {
            self.group += 1;
            self.last_asym = asym;
            self.last_seq = residue_text;
            self.last_comp = comp;
            self.kept_alt = null;
        }
        if (get(values, AtomField.label_alt_id)) |alt| {
            if (self.kept_alt) |kept| {
                if (!std.mem.eql(u8, kept, alt)) return;
            } else self.kept_alt = alt;
        }
        const chain_ordinal = try self.ordinal(&self.asyms, asym);
        const entity = try self.ordinal(&self.entities, get(values, AtomField.label_entity_id) orelse asym);
        try self.atoms.append(self.scratch, .{
            .pos = pos,
            .element = element,
            .chain = chain_ordinal,
            .entity = entity,
            .hetero = seq == null,
            .group = self.group,
        });

        const s = seq orelse {
            try self.flush();
            self.hetero_count += 1;
            return;
        };
        const same = if (self.pending) |p| p.seq == s and std.mem.eql(u8, p.asym, asym) else false;
        if (!same) {
            try self.flush();
            self.pending = .{ .asym = asym, .seq = s };
            self.pending_entity = entity;
            self.pending_ordinal = chain_ordinal;
        }
        const p = &self.pending.?;
        const b_factor = std.fmt.parseFloat(f32, get(values, AtomField.B_iso_or_equiv) orelse "0") catch 0;
        const slots = [_]struct { []const u8, *?Vec3 }{
            .{ "CA", &p.ca },  .{ "O", &p.o },   .{ "P", &p.p },   .{ "C4'", &p.c4 },
            .{ "C1'", &p.c1 }, .{ "N1", &p.n1 }, .{ "N3", &p.n3 }, .{ "N9", &p.n9 },
        };
        for (slots) |slot| {
            if (!std.mem.eql(u8, name, slot[0])) continue;
            if (slot[1].* == null) {
                slot[1].* = pos;
                if (slot[1] == &p.ca) p.b_ca = b_factor;
                if (slot[1] == &p.p) p.b_p = b_factor;
            }
            break;
        }
    }

    fn flush(self: *Builder) Allocator.Error!void {
        const p = self.pending orelse return;
        self.pending = null;
        const residue: Residue = if (p.ca) |ca|
            .{ .seq = p.seq, .kind = .protein, .trace = ca, .guide = p.o, .b_factor = p.b_ca }
        else if (p.p orelse p.c4) |trace|
            .{
                .seq = p.seq,
                .kind = .nucleic,
                .trace = trace,
                .guide = null,
                .b_factor = p.b_p,
                .sugar = p.c1,
                .base_tip = if (p.n9 != null) p.n1 else p.n3,
            }
        else
            return;

        const continues = if (self.spans.items.len > 0)
            std.mem.eql(u8, self.spans.items[self.spans.items.len - 1].asym, p.asym)
        else
            false;
        if (continues) {
            self.spans.items[self.spans.items.len - 1].len += 1;
        } else {
            try self.spans.append(self.scratch, .{
                .asym = p.asym,
                .entity = self.pending_entity,
                .ordinal = self.pending_ordinal,
                .start = self.residues.items.len,
                .len = 1,
            });
        }
        try self.residues.append(self.scratch, residue);
    }
};

fn elementOf(type_symbol: ?[]const u8, atom_name: []const u8) [2]u8 {
    var out: [2]u8 = .{ ' ', ' ' };
    const text = type_symbol orelse blk: {
        // No type_symbol column: the first letter of the atom name is right
        // for the organic elements and a guess for the rest.
        var i: usize = 0;
        while (i < atom_name.len and !std.ascii.isAlphabetic(atom_name[i])) i += 1;
        break :blk if (i < atom_name.len) atom_name[i .. i + 1] else "";
    };
    for (text[0..@min(text.len, 2)], 0..) |c, i| out[i] = std.ascii.toUpper(c);
    return out;
}

/// Reads the drawing model from mmCIF text. `source` only has to live until
/// this returns.
pub fn read(gpa: Allocator, source: []const u8) ReadError!Structure {
    var scratch_arena = std.heap.ArenaAllocator.init(gpa);
    defer scratch_arena.deinit();
    const scratch = scratch_arena.allocator();

    var builder: Builder = .{ .scratch = scratch };
    var tokens = cif.Tokenizer.init(source);
    var columns: std.ArrayList(?usize) = .empty;

    // The single row a category written as tag-value pairs amounts to.
    var pair_category: ?Category = null;
    var pair_row: Row = empty_row;

    var blocks: usize = 0;
    var peeked: ?cif.Token = null;
    outer: while (true) {
        const token = if (peeked) |t| t else try tokens.next();
        peeked = null;
        switch (token) {
            .eof => break,
            .value => {},
            .data => {
                blocks += 1;
                if (blocks > 1) break :outer;
            },
            .tag => |tag| {
                const parts = cif.splitTag(tag);
                const category = std.meta.stringToEnum(Category, parts.category);
                if (category != pair_category) {
                    if (pair_category) |c| try builder.row(c, &pair_row);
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
                if (pair_category) |c| try builder.row(c, &pair_row);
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
                        try builder.row(c, &row);
                        row = empty_row;
                        column = 0;
                    }
                }
                peeked = next;
            },
        }
    }
    if (pair_category) |c| try builder.row(c, &pair_row);
    try builder.flush();

    if (builder.atoms.items.len == 0) return error.NoCoordinates;

    var result: Structure = .{ .arena = std.heap.ArenaAllocator.init(gpa) };
    errdefer result.deinit();
    const arena = result.arena.allocator();

    const residues = try arena.dupe(Residue, builder.residues.items);
    const chains = try arena.alloc(Chain, builder.spans.items.len);
    for (builder.spans.items, chains) |span, *chain| {
        chain.* = .{
            .asym = try arena.dupe(u8, span.asym),
            .entity = span.entity,
            .ordinal = span.ordinal,
            .residues = residues[span.start..][0..span.len],
        };
    }
    // Helices first, so a residue recorded as both ends up a strand.
    for ([_]SecondaryStructure{ .helix, .strand }) |ss| {
        for (builder.ranges.items) |r| {
            if (r.ss != ss) continue;
            for (chains) |chain| {
                if (!std.mem.eql(u8, chain.asym, r.asym)) continue;
                for (chain.residues) |*residue| {
                    if (residue.kind == .protein and residue.seq >= r.beg and residue.seq <= r.end) residue.ss = ss;
                }
            }
        }
    }
    result.chains = chains;
    result.atoms = try arena.dupe(Atom, builder.atoms.items);
    result.hetero_count = builder.hetero_count;
    result.recorded_ss = builder.ranges.items.len > 0;
    return result;
}

const demo =
    \\data_DEMO
    \\_struct_conf.conf_type_id HELX_P
    \\_struct_conf.id HELX_P1
    \\_struct_conf.beg_label_asym_id A
    \\_struct_conf.beg_label_seq_id 1
    \\_struct_conf.end_label_asym_id A
    \\_struct_conf.end_label_seq_id 2
    \\loop_
    \\_atom_site.group_PDB
    \\_atom_site.id
    \\_atom_site.type_symbol
    \\_atom_site.label_atom_id
    \\_atom_site.label_alt_id
    \\_atom_site.label_comp_id
    \\_atom_site.label_asym_id
    \\_atom_site.label_seq_id
    \\_atom_site.Cartn_x
    \\_atom_site.Cartn_y
    \\_atom_site.Cartn_z
    \\_atom_site.pdbx_PDB_model_num
    \\ATOM 1 N N . ALA A 1 0.0 0.0 0.0 1
    \\ATOM 2 C CA A ALA A 1 1.0 0.0 0.0 1
    \\ATOM 3 C CA B ALA A 1 9.0 9.0 9.0 1
    \\ATOM 4 O O . ALA A 1 1.0 1.0 0.0 1
    \\ATOM 5 C CA . GLY A 2 4.0 0.0 0.0 1
    \\ATOM 6 C CA . GLY A 3 7.0 0.0 0.0 1
    \\ATOM 7 P P . DA B 1 0.0 5.0 0.0 1
    \\ATOM 8 C "C4'" . DA B 1 0.0 6.0 0.0 1
    \\HETATM 9 ZN ZN . ZN C . 3.0 3.0 3.0 1
    \\HETATM 10 O O . HOH D . 5.0 5.0 5.0 1
    \\HETATM 11 H H1 . LIG E . 5.0 5.0 5.0 1
    \\ATOM 12 C CA . ALA A 1 2.0 0.0 0.0 2
    \\#
    \\
;

test "read keeps traces, hetero atoms and helix ranges of the first model" {
    var s = try read(std.testing.allocator, demo);
    defer s.deinit();

    try std.testing.expectEqual(@as(usize, 2), s.chains.len);
    const a = s.chains[0];
    try std.testing.expectEqualStrings("A", a.asym);
    try std.testing.expectEqual(@as(usize, 3), a.residues.len);
    try std.testing.expectEqual(@as(f32, 1.0), a.residues[0].trace[0]);
    try std.testing.expectEqual(@as(f32, 1.0), a.residues[0].guide.?[1]);
    try std.testing.expectEqual(SecondaryStructure.helix, a.residues[0].ss);
    try std.testing.expectEqual(SecondaryStructure.helix, a.residues[1].ss);
    try std.testing.expectEqual(SecondaryStructure.coil, a.residues[2].ss);

    const b = s.chains[1];
    try std.testing.expectEqual(ResidueKind.nucleic, b.residues[0].kind);
    try std.testing.expectEqual(@as(f32, 5.0), b.residues[0].trace[1]);

    try std.testing.expectEqual(@as(usize, 1), s.hetero_count);
    // N, CA (alternate A only) and O of ALA 1, two GLY CA, P and C4' of DA,
    // and the zinc; the water and the hydrogen are dropped.
    try std.testing.expectEqual(@as(usize, 8), s.atoms.len);
    const zinc = s.atoms[s.atoms.len - 1];
    try std.testing.expectEqualStrings("ZN", &zinc.element);
    try std.testing.expect(zinc.hetero);
    try std.testing.expect(s.recorded_ss);
    try std.testing.expectEqual(@as(u32, 0), s.atoms[0].chain);
    try std.testing.expectEqual(@as(u32, 2), zinc.chain);
}

test "read rejects text without coordinates" {
    try std.testing.expectError(error.NoCoordinates, read(std.testing.allocator, "data_X\n_entry.id X\n"));
}
