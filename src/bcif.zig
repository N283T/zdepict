//! Reading BinaryCIF into the drawing model.
//!
//! Uses `zbiokit-commons`'s lazy column-level BinaryCIF decoder (`bcif.column`)
//! to read only the categories and columns a drawing needs, and hands rows to
//! `structure.Builder`.

const std = @import("std");
const zbcif = @import("zbiokit_bcif").column;
const structure = @import("structure.zig");

const Allocator = std.mem.Allocator;
const Column = zbcif.Column;

pub const Error = zbcif.Error;

/// Whether `source` is BinaryCIF: a MessagePack map, which mmCIF text and
/// PDB files never start with.
pub const looksLike = zbcif.looksLike;

fn intKey(value: i32) u64 {
    return std.hash.Wyhash.hash(1, std.mem.asBytes(&value));
}

pub fn parse(builder: *structure.Builder, source: []const u8) Error!void {
    const scratch = builder.scratch;
    const work = builder.heap orelse scratch;
    const container = try zbcif.Container.open(scratch, work, source);
    const block = container.firstBlock();

    // Links first: the builder resolves them as the atoms arrive.
    if (try block.category("struct_conn")) |category| {
        const kind = try category.column("conn_type_id");
        const order = try category.column("pdbx_value_order");
        const Partner = struct { asym: Column, comp: Column, seq: Column, auth_seq: Column, atom: Column, symmetry: Column };
        var partners: [2]Partner = undefined;
        inline for (.{ "ptnr1", "ptnr2" }, &partners) |prefix, *partner| {
            partner.* = .{
                .asym = try category.column(prefix ++ "_label_asym_id"),
                .comp = try category.column(prefix ++ "_label_comp_id"),
                .seq = try category.column(prefix ++ "_label_seq_id"),
                .auth_seq = try category.column(prefix ++ "_auth_seq_id"),
                .atom = try category.column(prefix ++ "_label_atom_id"),
                .symmetry = try category.column(prefix ++ "_symmetry"),
            };
        }
        rows: for (0..category.rows) |row| {
            var ends: [2]structure.LinkEnd = undefined;
            for (&ends, &partners) |*end, *partner| {
                end.* = .{
                    .asym = (try partner.asym.str(row)) orelse continue :rows,
                    .comp = (try partner.comp.str(row)) orelse continue :rows,
                    .atom = (try partner.atom.str(row)) orelse continue :rows,
                    .residue_key = intKey(partner.seq.int(row) orelse partner.auth_seq.int(row) orelse 0),
                    .symmetry = try partner.symmetry.str(row),
                };
            }
            try builder.addLink((try kind.str(row)) orelse continue, (try order.str(row)) orelse "sing", ends[0], ends[1]);
        }
    }

    if (try block.category("atom_site")) |category| {
        const record = try category.column("group_PDB");
        const x = try category.column("Cartn_x");
        const y = try category.column("Cartn_y");
        const z = try category.column("Cartn_z");
        const symbol = try category.column("type_symbol");
        const atom_name = try category.column("label_atom_id");
        const comp = try category.column("label_comp_id");
        const asym = try category.column("label_asym_id");
        const auth_asym = try category.column("auth_asym_id");
        const seq = try category.column("label_seq_id");
        const auth_seq = try category.column("auth_seq_id");
        const alt = try category.column("label_alt_id");
        const entity = try category.column("label_entity_id");
        const model = try category.column("pdbx_PDB_model_num");
        const b_factor = try category.column("B_iso_or_equiv");
        const occupancy = try category.column("occupancy");
        const insertion = try category.column("pdbx_PDB_ins_code");
        builder.expectAtoms(category.rows);
        // Ids repeat for long runs of rows; write each run's text once.
        var last_entity: ?i32 = null;
        var last_entity_text: ?[]const u8 = null;
        for (0..category.rows) |row| {
            const name = (try atom_name.str(row)) orelse "";
            const seq_id = seq.int(row);
            const entity_text: ?[]const u8 = switch (entity.data) {
                .ints => blk: {
                    const id = entity.int(row) orelse break :blk null;
                    if (last_entity == null or last_entity.? != id) {
                        last_entity = id;
                        last_entity_text = try std.fmt.allocPrint(scratch, "{d}", .{id});
                    }
                    break :blk last_entity_text;
                },
                else => try entity.str(row),
            };
            try builder.atomRow(.{
                .pos = .{ x.float(row) orelse continue, y.float(row) orelse continue, z.float(row) orelse continue },
                .asym = (try asym.str(row)) orelse continue,
                .auth = try auth_asym.str(row),
                .name = name,
                .comp = (try comp.str(row)) orelse "",
                .element = structure.elementOf(try symbol.str(row), name),
                .seq = seq_id,
                .residue_key = intKey(seq_id orelse auth_seq.int(row) orelse 0),
                .alt = try alt.str(row),
                .entity = entity_text,
                .model = if (model.int(row)) |m| intKey(m) else null,
                .b_factor = b_factor.float(row) orelse 0,
                .occupancy = occupancy.float(row),
                .number = auth_seq.int(row),
                .insertion = structure.insertionOf(try insertion.str(row)),
                // Only asked of a residue without a number.
                .polymer = if (seq_id == null) (if (try record.str(row)) |text| std.mem.eql(u8, text, "ATOM") else false) else false,
            });
        }
    }

    if (try block.category("struct_conf")) |category| {
        const kind = try category.column("conf_type_id");
        const asym = try category.column("beg_label_asym_id");
        const beg = try category.column("beg_label_seq_id");
        const end = try category.column("end_label_seq_id");
        for (0..category.rows) |row| {
            const kind_text = (try kind.str(row)) orelse continue;
            if (!std.mem.startsWith(u8, kind_text, "HELX")) continue;
            try builder.addRange(.helix, (try asym.str(row)) orelse continue, beg.int(row) orelse continue, end.int(row) orelse continue);
        }
    }
    if (try block.category("struct_sheet_range")) |category| {
        const asym = try category.column("beg_label_asym_id");
        const beg = try category.column("beg_label_seq_id");
        const end = try category.column("end_label_seq_id");
        for (0..category.rows) |row| {
            try builder.addRange(.strand, (try asym.str(row)) orelse continue, beg.int(row) orelse continue, end.int(row) orelse continue);
        }
    }
    if (try block.category("pdbx_struct_assembly_gen")) |category| {
        const assembly = try category.column("assembly_id");
        const expression = try category.column("oper_expression");
        const asyms = try category.column("asym_id_list");
        for (0..category.rows) |row| {
            try builder.addGen(
                (try assembly.str(row)) orelse continue,
                (try expression.str(row)) orelse continue,
                (try asyms.str(row)) orelse continue,
            );
        }
    }
    if (try block.category("entry")) |category| {
        const id = try category.column("id");
        if (category.rows > 0) builder.entry_id = (try id.str(0)) orelse "";
    }
    if (try block.category("struct")) |category| {
        const title = try category.column("title");
        if (category.rows > 0) builder.title = (try title.str(0)) orelse "";
    }
    if (try block.category("chem_comp")) |category| {
        const id = try category.column("id");
        const name = try category.column("name");
        for (0..category.rows) |row| {
            try builder.addComponentName((try id.str(row)) orelse continue, (try name.str(row)) orelse continue);
        }
    }
    if (try block.category("chem_comp_bond")) |category| {
        const comp = try category.column("comp_id");
        const first = try category.column("atom_id_1");
        const second = try category.column("atom_id_2");
        const order = try category.column("value_order");
        for (0..category.rows) |row| {
            try builder.addComponentBond(
                (try comp.str(row)) orelse continue,
                (try first.str(row)) orelse continue,
                (try second.str(row)) orelse continue,
                (try order.str(row)) orelse "sing",
            );
        }
    }
    if (try block.category("pdbx_struct_oper_list")) |category| {
        const id = try category.column("id");
        const names = [12][]const u8{
            "matrix[1][1]", "matrix[1][2]", "matrix[1][3]", "vector[1]",
            "matrix[2][1]", "matrix[2][2]", "matrix[2][3]", "vector[2]",
            "matrix[3][1]", "matrix[3][2]", "matrix[3][3]", "vector[3]",
        };
        var columns: [12]Column = undefined;
        for (names, &columns) |name, *column| column.* = try category.column(name);
        rows: for (0..category.rows) |row| {
            var numbers: [12]f32 = undefined;
            for (columns, &numbers) |column, *number| number.* = column.float(row) orelse continue :rows;
            try builder.addOper((try id.str(row)) orelse continue, numbers);
        }
    }
}

// A hand-built file: one block, `_atom_site` with three rows.
//   Cartn_x: FixedPoint(10) over Delta over ByteArray(Int8)  -> 1.0 2.5 4.0
//   Cartn_y, Cartn_z: ByteArray(Float32) zeros
//   label_asym_id: StringArray, all "A"
//   label_atom_id: StringArray, all "CA"
//   label_seq_id: RunLength-free ByteArray(Int8) 1 2 3
const TestWriter = struct {
    out: std.ArrayList(u8) = .empty,
    gpa: Allocator,

    fn str(self: *TestWriter, text: []const u8) !void {
        try self.out.append(self.gpa, 0xa0 | @as(u8, @intCast(text.len)));
        try self.out.appendSlice(self.gpa, text);
    }
    fn bin(self: *TestWriter, bytes: []const u8) !void {
        try self.out.appendSlice(self.gpa, &.{ 0xc4, @intCast(bytes.len) });
        try self.out.appendSlice(self.gpa, bytes);
    }
    fn map(self: *TestWriter, n: u8) !void {
        try self.out.append(self.gpa, 0x80 | n);
    }
    fn array(self: *TestWriter, n: u8) !void {
        try self.out.append(self.gpa, 0x90 | n);
    }
    fn byteArray(self: *TestWriter, kind: u8) !void {
        try self.map(2);
        try self.str("kind");
        try self.str("ByteArray");
        try self.str("type");
        try self.out.append(self.gpa, kind);
    }
    fn columnHead(self: *TestWriter, name: []const u8, encodings: u8) !void {
        try self.map(3);
        try self.str("name");
        try self.str(name);
        try self.str("mask");
        try self.out.append(self.gpa, 0xc0);
        try self.str("data");
        try self.map(2);
        try self.str("encoding");
        try self.array(encodings);
    }
    fn stringColumn(self: *TestWriter, name: []const u8, text: []const u8, rows: u8) !void {
        try self.columnHead(name, 1);
        try self.map(5);
        try self.str("kind");
        try self.str("StringArray");
        try self.str("stringData");
        try self.str(text);
        try self.str("offsetEncoding");
        try self.array(1);
        try self.byteArray(4);
        try self.str("offsets");
        try self.bin(&.{ 0, @intCast(text.len) });
        try self.str("dataEncoding");
        try self.array(1);
        try self.byteArray(4);
        try self.str("data");
        const zeros: [8]u8 = @splat(0);
        try self.bin(zeros[0..rows]);
    }
};

test "parse decodes columns into atoms" {
    const gpa = std.testing.allocator;
    var w: TestWriter = .{ .gpa = gpa };
    defer w.out.deinit(gpa);
    try w.map(1);
    try w.str("dataBlocks");
    try w.array(1);
    try w.map(2);
    try w.str("header");
    try w.str("T");
    try w.str("categories");
    try w.array(1);
    try w.map(3);
    try w.str("name");
    try w.str("_atom_site");
    try w.str("rowCount");
    try w.out.append(gpa, 3);
    try w.str("columns");
    try w.array(6);

    try w.columnHead("Cartn_x", 3);
    try w.map(2);
    try w.str("kind");
    try w.str("FixedPoint");
    try w.str("factor");
    try w.out.append(gpa, 10);
    try w.map(2);
    try w.str("kind");
    try w.str("Delta");
    try w.str("origin");
    try w.out.append(gpa, 0);
    try w.byteArray(1);
    try w.str("data");
    try w.bin(&.{ 10, 15, 15 });

    for ([_][]const u8{ "Cartn_y", "Cartn_z" }) |name| {
        try w.columnHead(name, 1);
        try w.byteArray(32);
        try w.str("data");
        try w.bin(&@as([12]u8, @splat(0)));
    }
    try w.stringColumn("label_asym_id", "A", 3);
    try w.stringColumn("label_atom_id", "CA", 3);
    try w.columnHead("label_seq_id", 1);
    try w.byteArray(1);
    try w.str("data");
    try w.bin(&.{ 1, 2, 3 });

    try std.testing.expect(looksLike(w.out.items));
    var scratch_arena = std.heap.ArenaAllocator.init(gpa);
    defer scratch_arena.deinit();
    var builder: structure.Builder = .{ .scratch = scratch_arena.allocator() };
    try parse(&builder, w.out.items);
    var s = try structure.finish(gpa, &builder, .{});
    defer s.deinit();
    try std.testing.expectEqual(@as(usize, 1), s.chains.len);
    try std.testing.expectEqual(@as(usize, 3), s.chains[0].residues.len);
    try std.testing.expectApproxEqAbs(@as(f32, 2.5), s.chains[0].residues[1].trace[0], 1e-6);
    try std.testing.expectApproxEqAbs(@as(f32, 4.0), s.chains[0].residues[2].trace[0], 1e-6);
}
