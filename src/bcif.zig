//! Reading BinaryCIF into the drawing model.
//!
//! BinaryCIF is MessagePack around columns that are each compressed by a
//! chain of small encodings. This reads the first data block and decodes
//! only the columns a drawing needs, of the same categories the text reader
//! takes, and hands the rows to the same `structure.Builder`. What a row
//! means is therefore defined in `structure.zig`; this file only says how
//! the bytes become rows.
//!
//! - All of the specification's encodings are decoded: ByteArray,
//!   FixedPoint, IntervalQuantization, RunLength, Delta, IntegerPacking and
//!   StringArray.
//! - A value whose mask entry is not 0 is absent (`.` or `?`).
//! - A number is taken from a string column and a string from an integer
//!   column where a writer chose the other type, as writers do for ids.

const std = @import("std");
const structure = @import("structure.zig");

const Allocator = std.mem.Allocator;

pub const Error = Allocator.Error || error{BadBinaryCif};

/// Whether `source` is BinaryCIF: a MessagePack map, which mmCIF text and
/// PDB files never start with.
pub fn looksLike(source: []const u8) bool {
    if (source.len < 16) return false;
    const first = source[0];
    const is_map = (first >= 0x80 and first <= 0x8f) or first == 0xde or first == 0xdf;
    return is_map and std.mem.indexOf(u8, source[0..@min(source.len, 256)], "dataBlocks") != null;
}

// MessagePack.

const Value = union(enum) {
    nil,
    boolean: bool,
    int: i64,
    float: f64,
    str: []const u8,
    bin: []const u8,
    array: []Value,
    map: []Pair,

    fn get(self: Value, name: []const u8) ?Value {
        if (self != .map) return null;
        for (self.map) |pair| {
            if (pair.key == .str and std.mem.eql(u8, pair.key.str, name)) return pair.value;
        }
        return null;
    }

    fn number(self: Value) ?f64 {
        return switch (self) {
            .int => |v| @floatFromInt(v),
            .float => |v| v,
            else => null,
        };
    }

    fn integer(self: Value) ?i64 {
        return switch (self) {
            .int => |v| v,
            .float => |v| if (@abs(v) < 9e15) @intFromFloat(v) else null,
            else => null,
        };
    }
};

const Pair = struct { key: Value, value: Value };

const Unpacker = struct {
    scratch: Allocator,
    bytes: []const u8,
    pos: usize = 0,
    depth: usize = 0,

    fn take(self: *Unpacker, n: usize) Error![]const u8 {
        if (self.bytes.len - self.pos < n) return error.BadBinaryCif;
        defer self.pos += n;
        return self.bytes[self.pos..][0..n];
    }

    fn uint(self: *Unpacker, comptime T: type) Error!T {
        return std.mem.readInt(T, (try self.take(@sizeOf(T)))[0..@sizeOf(T)], .big);
    }

    fn array(self: *Unpacker, n: usize) Error!Value {
        if (n > self.bytes.len - self.pos) return error.BadBinaryCif;
        const items = try self.scratch.alloc(Value, n);
        for (items) |*item| item.* = try self.next();
        return .{ .array = items };
    }

    fn map(self: *Unpacker, n: usize) Error!Value {
        if (n > self.bytes.len - self.pos) return error.BadBinaryCif;
        const pairs = try self.scratch.alloc(Pair, n);
        for (pairs) |*pair| {
            pair.key = try self.next();
            pair.value = try self.next();
        }
        return .{ .map = pairs };
    }

    fn next(self: *Unpacker) Error!Value {
        self.depth += 1;
        defer self.depth -= 1;
        if (self.depth > 32) return error.BadBinaryCif;
        const tag = (try self.take(1))[0];
        return switch (tag) {
            0x00...0x7f => .{ .int = tag },
            0x80...0x8f => self.map(tag & 0x0f),
            0x90...0x9f => self.array(tag & 0x0f),
            0xa0...0xbf => .{ .str = try self.take(tag & 0x1f) },
            0xc0 => .nil,
            0xc2 => .{ .boolean = false },
            0xc3 => .{ .boolean = true },
            0xc4 => .{ .bin = try self.take(try self.uint(u8)) },
            0xc5 => .{ .bin = try self.take(try self.uint(u16)) },
            0xc6 => .{ .bin = try self.take(try self.uint(u32)) },
            0xca => .{ .float = @as(f32, @bitCast(try self.uint(u32))) },
            0xcb => .{ .float = @bitCast(try self.uint(u64)) },
            0xcc => .{ .int = try self.uint(u8) },
            0xcd => .{ .int = try self.uint(u16) },
            0xce => .{ .int = try self.uint(u32) },
            0xcf => .{ .int = std.math.cast(i64, try self.uint(u64)) orelse return error.BadBinaryCif },
            0xd0 => .{ .int = @as(i8, @bitCast(try self.uint(u8))) },
            0xd1 => .{ .int = @as(i16, @bitCast(try self.uint(u16))) },
            0xd2 => .{ .int = @as(i32, @bitCast(try self.uint(u32))) },
            0xd3 => .{ .int = @bitCast(try self.uint(u64)) },
            0xd9 => .{ .str = try self.take(try self.uint(u8)) },
            0xda => .{ .str = try self.take(try self.uint(u16)) },
            0xdb => .{ .str = try self.take(try self.uint(u32)) },
            0xdc => self.array(try self.uint(u16)),
            0xdd => self.array(try self.uint(u32)),
            0xde => self.map(try self.uint(u16)),
            0xdf => self.map(try self.uint(u32)),
            0xe0...0xff => .{ .int = @as(i8, @bitCast(tag)) },
            else => error.BadBinaryCif,
        };
    }
};

// Column encodings.

/// A column as far as it is unpacked. Numbers that the file keeps as
/// integers with a scale, and strings that it keeps as indices into one
/// text, stay that way and are worked out row by row: a column of an entry
/// of millions of atoms is then four bytes a row, not eight or sixteen.
const Decoded = union(enum) {
    /// Not unpacked, and not ours.
    bytes: []const u8,
    ints: []i32,
    floats: []f64,
    floats32: []f32,
    /// `ints` over `factor`.
    fixed: struct { ints: []i32, factor: f64 },
    /// `lo` and `ints` steps of `delta` above it.
    quantized: struct { ints: []i32, lo: f64, delta: f64 },
    strings: Strings,

    const Strings = struct {
        indices: []i32,
        offsets: []i32,
        /// The file's own bytes.
        text: []const u8,

        /// A negative index is how some writers mark an absent value.
        fn at(self: Strings, row: usize) []const u8 {
            const index = self.indices[row];
            if (index < 0 or @as(usize, @intCast(index)) + 1 >= self.offsets.len) return "";
            return self.text[@intCast(self.offsets[@intCast(index)])..@intCast(self.offsets[@intCast(index + 1)])];
        }
    };

    fn rows(self: Decoded) usize {
        return switch (self) {
            .bytes => 0,
            .ints => |v| v.len,
            .floats => |v| v.len,
            .floats32 => |v| v.len,
            .fixed => |v| v.ints.len,
            .quantized => |v| v.ints.len,
            .strings => |v| v.indices.len,
        };
    }

    /// The number in `row` of a column of real numbers.
    fn real(self: Decoded, row: usize) ?f64 {
        return switch (self) {
            .floats => |v| v[row],
            .floats32 => |v| v[row],
            .fixed => |v| @as(f64, @floatFromInt(v.ints[row])) / v.factor,
            .quantized => |v| v.lo + v.delta * @as(f64, @floatFromInt(v.ints[row])),
            else => null,
        };
    }

    fn free(self: Decoded, work: Allocator) void {
        switch (self) {
            .bytes => {},
            .ints => |v| work.free(v),
            .floats => |v| work.free(v),
            .floats32 => |v| work.free(v),
            .fixed => |v| work.free(v.ints),
            .quantized => |v| work.free(v.ints),
            .strings => |v| {
                work.free(v.indices);
                work.free(v.offsets);
            },
        }
    }

    /// The same in `scratch`'s keeping, and `work`'s freed.
    fn kept(self: Decoded, work: Allocator, scratch: Allocator) Allocator.Error!Decoded {
        defer self.free(work);
        return switch (self) {
            .bytes => self,
            .ints => |v| .{ .ints = try scratch.dupe(i32, v) },
            .floats => |v| .{ .floats = try scratch.dupe(f64, v) },
            .floats32 => |v| .{ .floats32 = try scratch.dupe(f32, v) },
            .fixed => |v| .{ .fixed = .{ .ints = try scratch.dupe(i32, v.ints), .factor = v.factor } },
            .quantized => |v| .{ .quantized = .{ .ints = try scratch.dupe(i32, v.ints), .lo = v.lo, .delta = v.delta } },
            .strings => |v| .{ .strings = .{
                .indices = try scratch.dupe(i32, v.indices),
                .offsets = try scratch.dupe(i32, v.offsets),
                .text = v.text,
            } },
        };
    }
};

fn bytesToNumbers(work: Allocator, bytes: []const u8, kind: i64) Error!Decoded {
    const size: usize = switch (kind) {
        1, 4 => 1,
        2, 5 => 2,
        3, 6, 32 => 4,
        33 => 8,
        else => return error.BadBinaryCif,
    };
    if (bytes.len % size != 0) return error.BadBinaryCif;
    const n = bytes.len / size;
    if (kind == 32) {
        const out = try work.alloc(f32, n);
        for (out, 0..) |*value, i| value.* = @bitCast(std.mem.readInt(u32, bytes[i * 4 ..][0..4], .little));
        return .{ .floats32 = out };
    }
    if (kind == 33) {
        const out = try work.alloc(f64, n);
        for (out, 0..) |*value, i| value.* = @bitCast(std.mem.readInt(u64, bytes[i * 8 ..][0..8], .little));
        return .{ .floats = out };
    }
    const out = try work.alloc(i32, n);
    for (out, 0..) |*value, i| {
        value.* = switch (kind) {
            1 => @as(i8, @bitCast(bytes[i])),
            4 => bytes[i],
            2 => std.mem.readInt(i16, bytes[i * 2 ..][0..2], .little),
            5 => std.mem.readInt(u16, bytes[i * 2 ..][0..2], .little),
            3 => std.mem.readInt(i32, bytes[i * 4 ..][0..4], .little),
            // Uint32 values above the i32 range do not occur in the ids
            // and counts a structure file holds.
            else => @bitCast(std.mem.readInt(u32, bytes[i * 4 ..][0..4], .little)),
        };
    }
    return .{ .ints = out };
}

fn intsOf(decoded: Decoded) Error![]i32 {
    return switch (decoded) {
        .ints => |ints| ints,
        else => error.BadBinaryCif,
    };
}

/// `decode`, of what has to come out as integers.
fn decodeInts(work: Allocator, encodings: Value, bytes: []const u8) Error![]i32 {
    const decoded = try decode(work, encodings, bytes);
    return intsOf(decoded) catch |err| {
        decoded.free(work);
        return err;
    };
}

const max_rows = 1 << 28;

/// Undoes `encodings`, last one first, starting from `bytes`. What comes
/// out is `work`'s, to be freed with `Decoded.free`; each step's input is
/// freed as soon as its output stands, and every output is made at its
/// final size.
fn decode(work: Allocator, encodings: Value, bytes: []const u8) Error!Decoded {
    if (encodings != .array) return error.BadBinaryCif;
    var current: Decoded = .{ .bytes = bytes };
    errdefer current.free(work);
    var index = encodings.array.len;
    while (index > 0) {
        index -= 1;
        const encoding = encodings.array[index];
        const kind = (encoding.get("kind") orelse return error.BadBinaryCif);
        if (kind != .str) return error.BadBinaryCif;
        const name = kind.str;
        if (std.mem.eql(u8, name, "ByteArray")) {
            if (current != .bytes) return error.BadBinaryCif;
            const kind_id = (encoding.get("type") orelse return error.BadBinaryCif).integer() orelse return error.BadBinaryCif;
            current = try bytesToNumbers(work, current.bytes, kind_id);
        } else if (std.mem.eql(u8, name, "IntegerPacking")) {
            const packed_ints = try intsOf(current);
            const byte_count = (encoding.get("byteCount") orelse return error.BadBinaryCif).integer() orelse return error.BadBinaryCif;
            const unsigned = if (encoding.get("isUnsigned")) |v| v == .boolean and v.boolean else false;
            const upper: i32 = if (unsigned) (if (byte_count == 1) 0xff else 0xffff) else (if (byte_count == 1) 0x7f else 0x7fff);
            const lower: i32 = if (unsigned) upper else -upper - 1;
            // A value at either limit goes on in the next one: count the
            // values that end, then fill exactly that many.
            var count: usize = 0;
            for (packed_ints, 0..) |t, i| {
                if ((t != upper and t != lower) or i + 1 == packed_ints.len) count += 1;
            }
            const out = try work.alloc(i32, count);
            var at: usize = 0;
            var value: i32 = 0;
            for (packed_ints, 0..) |t, i| {
                value +%= t;
                if ((t != upper and t != lower) or i + 1 == packed_ints.len) {
                    out[at] = value;
                    at += 1;
                    value = 0;
                }
            }
            work.free(packed_ints);
            current = .{ .ints = out };
        } else if (std.mem.eql(u8, name, "Delta")) {
            const ints = try intsOf(current);
            const origin = if (encoding.get("origin")) |v| v.integer() orelse 0 else 0;
            var running: i32 = @truncate(origin);
            for (ints) |*value| {
                running +%= value.*;
                value.* = running;
            }
        } else if (std.mem.eql(u8, name, "RunLength")) {
            const ints = try intsOf(current);
            var total: usize = 0;
            var i: usize = 1;
            while (i < ints.len) : (i += 2) {
                if (ints[i] < 0) return error.BadBinaryCif;
                total += @intCast(ints[i]);
                if (total > max_rows) return error.BadBinaryCif;
            }
            const out = try work.alloc(i32, total);
            var at: usize = 0;
            i = 0;
            while (i + 1 < ints.len) : (i += 2) {
                const count: usize = @intCast(ints[i + 1]);
                @memset(out[at..][0..count], ints[i]);
                at += count;
            }
            work.free(ints);
            current = .{ .ints = out };
        } else if (std.mem.eql(u8, name, "FixedPoint")) {
            const ints = try intsOf(current);
            const factor = (encoding.get("factor") orelse return error.BadBinaryCif).number() orelse return error.BadBinaryCif;
            current = .{ .fixed = .{ .ints = ints, .factor = factor } };
        } else if (std.mem.eql(u8, name, "IntervalQuantization")) {
            const ints = try intsOf(current);
            const lo = (encoding.get("min") orelse return error.BadBinaryCif).number() orelse return error.BadBinaryCif;
            const hi = (encoding.get("max") orelse return error.BadBinaryCif).number() orelse return error.BadBinaryCif;
            const steps = (encoding.get("numSteps") orelse return error.BadBinaryCif).number() orelse return error.BadBinaryCif;
            const delta = if (steps > 1) (hi - lo) / (steps - 1) else 0;
            current = .{ .quantized = .{ .ints = ints, .lo = lo, .delta = delta } };
        } else if (std.mem.eql(u8, name, "StringArray")) {
            if (current != .bytes) return error.BadBinaryCif;
            const text = encoding.get("stringData") orelse return error.BadBinaryCif;
            if (text != .str) return error.BadBinaryCif;
            const offsets_bin = encoding.get("offsets") orelse return error.BadBinaryCif;
            if (offsets_bin != .bin) return error.BadBinaryCif;
            const offsets = try decodeInts(work, encoding.get("offsetEncoding") orelse return error.BadBinaryCif, offsets_bin.bin);
            errdefer work.free(offsets);
            const indices = try decodeInts(work, encoding.get("dataEncoding") orelse return error.BadBinaryCif, current.bytes);
            errdefer work.free(indices);
            // The strings that are used have to lie in the text.
            for (indices) |string_index| {
                if (string_index < 0 or @as(usize, @intCast(string_index)) + 1 >= offsets.len) continue;
                const from = offsets[@intCast(string_index)];
                const to = offsets[@intCast(string_index + 1)];
                if (from < 0 or to < from or to > text.str.len) return error.BadBinaryCif;
            }
            current = .{ .strings = .{ .indices = indices, .offsets = offsets, .text = text.str } };
        } else return error.BadBinaryCif;
    }
    return current;
}

/// One decoded column, read by row.
const Column = struct {
    data: Decoded = .{ .bytes = "" },
    mask: ?[]i32 = null,
    scratch: Allocator,

    fn present(self: *const Column, row: usize) bool {
        if (self.mask) |mask| {
            if (row < mask.len and mask[row] != 0) return false;
        }
        return row < self.data.rows();
    }

    fn float(self: *const Column, row: usize) ?f32 {
        if (!self.present(row)) return null;
        return switch (self.data) {
            .ints => |v| @floatFromInt(v[row]),
            .strings => |v| std.fmt.parseFloat(f32, v.at(row)) catch null,
            .bytes => null,
            else => @floatCast(self.data.real(row).?),
        };
    }

    fn int(self: *const Column, row: usize) ?i32 {
        if (!self.present(row)) return null;
        return switch (self.data) {
            .ints => |v| v[row],
            .strings => |v| std.fmt.parseInt(i32, v.at(row), 10) catch null,
            .bytes => null,
            else => {
                const value = self.data.real(row).?;
                return if (@abs(value) < 2e9) @intFromFloat(value) else null;
            },
        };
    }

    /// Text of the value. A number is written out, and lives as long as the
    /// builder does.
    fn str(self: *const Column, row: usize) Allocator.Error!?[]const u8 {
        if (!self.present(row)) return null;
        return switch (self.data) {
            .strings => |v| v.at(row),
            .ints => |v| try std.fmt.allocPrint(self.scratch, "{d}", .{v[row]}),
            .bytes => null,
            else => try std.fmt.allocPrint(self.scratch, "{d}", .{self.data.real(row).?}),
        };
    }
};

const Category = struct {
    value: Value,
    rows: usize,
    scratch: Allocator,
    /// Where a column is unpacked, step by step, before `scratch` keeps
    /// what came out: an arena would keep every step.
    work: Allocator,

    fn column(self: Category, name: []const u8) Error!Column {
        var out: Column = .{ .scratch = self.scratch };
        const columns = self.value.get("columns") orelse return out;
        if (columns != .array) return error.BadBinaryCif;
        for (columns.array) |candidate| {
            const column_name = candidate.get("name") orelse continue;
            if (column_name != .str or !std.mem.eql(u8, column_name.str, name)) continue;
            const data = candidate.get("data") orelse return error.BadBinaryCif;
            const bytes = data.get("data") orelse return error.BadBinaryCif;
            if (bytes != .bin) return error.BadBinaryCif;
            const decoded = try decode(self.work, data.get("encoding") orelse return error.BadBinaryCif, bytes.bin);
            out.data = try decoded.kept(self.work, self.scratch);
            if (candidate.get("mask")) |mask| {
                if (mask == .map) {
                    const mask_bytes = mask.get("data") orelse return error.BadBinaryCif;
                    if (mask_bytes != .bin) return error.BadBinaryCif;
                    const flags = try decodeInts(self.work, mask.get("encoding") orelse return error.BadBinaryCif, mask_bytes.bin);
                    defer self.work.free(flags);
                    out.mask = try self.scratch.dupe(i32, flags);
                }
            }
            return out;
        }
        return out;
    }
};

fn findCategory(scratch: Allocator, work: Allocator, block: Value, name: []const u8) Error!?Category {
    const categories = block.get("categories") orelse return error.BadBinaryCif;
    if (categories != .array) return error.BadBinaryCif;
    for (categories.array) |category| {
        const category_name = category.get("name") orelse continue;
        if (category_name != .str) continue;
        // Names are written with the leading underscore.
        const bare = if (std.mem.startsWith(u8, category_name.str, "_")) category_name.str[1..] else category_name.str;
        if (!std.mem.eql(u8, bare, name)) continue;
        const rows = (category.get("rowCount") orelse return error.BadBinaryCif).integer() orelse return error.BadBinaryCif;
        if (rows < 0 or rows > max_rows) return error.BadBinaryCif;
        return .{ .value = category, .rows = @intCast(rows), .scratch = scratch, .work = work };
    }
    return null;
}

fn intKey(value: i32) u64 {
    return std.hash.Wyhash.hash(1, std.mem.asBytes(&value));
}

pub fn parse(builder: *structure.Builder, source: []const u8) Error!void {
    const scratch = builder.scratch;
    const work = builder.heap orelse scratch;
    var unpacker: Unpacker = .{ .scratch = scratch, .bytes = source };
    const file = try unpacker.next();
    const blocks = file.get("dataBlocks") orelse return error.BadBinaryCif;
    if (blocks != .array or blocks.array.len == 0) return error.BadBinaryCif;
    const block = blocks.array[0];

    // Links first: the builder resolves them as the atoms arrive.
    if (try findCategory(scratch, work, block, "struct_conn")) |category| {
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

    if (try findCategory(scratch, work, block, "atom_site")) |category| {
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
            });
        }
    }

    if (try findCategory(scratch, work, block, "struct_conf")) |category| {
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
    if (try findCategory(scratch, work, block, "struct_sheet_range")) |category| {
        const asym = try category.column("beg_label_asym_id");
        const beg = try category.column("beg_label_seq_id");
        const end = try category.column("end_label_seq_id");
        for (0..category.rows) |row| {
            try builder.addRange(.strand, (try asym.str(row)) orelse continue, beg.int(row) orelse continue, end.int(row) orelse continue);
        }
    }
    if (try findCategory(scratch, work, block, "pdbx_struct_assembly_gen")) |category| {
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
    if (try findCategory(scratch, work, block, "entry")) |category| {
        const id = try category.column("id");
        if (category.rows > 0) builder.entry_id = (try id.str(0)) orelse "";
    }
    if (try findCategory(scratch, work, block, "struct")) |category| {
        const title = try category.column("title");
        if (category.rows > 0) builder.title = (try title.str(0)) orelse "";
    }
    if (try findCategory(scratch, work, block, "chem_comp")) |category| {
        const id = try category.column("id");
        const name = try category.column("name");
        for (0..category.rows) |row| {
            try builder.addComponentName((try id.str(row)) orelse continue, (try name.str(row)) orelse continue);
        }
    }
    if (try findCategory(scratch, work, block, "chem_comp_bond")) |category| {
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
    if (try findCategory(scratch, work, block, "pdbx_struct_oper_list")) |category| {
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
    /// A column whose data is `bytes` under `encodings` ByteArray(kind)
    /// preceded by whatever the caller wrote into the encoding array.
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

test "integer packing and run length" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const scratch = arena_state.allocator();
    // [RunLength, IntegerPacking(1 byte, signed), ByteArray(Int8)]:
    // bytes 127 3 2 -> packed 130, 2 -> run of two 130s.
    var encodings = [_]Value{
        .{ .map = @constCast(&[_]Pair{.{ .key = .{ .str = "kind" }, .value = .{ .str = "RunLength" } }}) },
        .{ .map = @constCast(&[_]Pair{
            .{ .key = .{ .str = "kind" }, .value = .{ .str = "IntegerPacking" } },
            .{ .key = .{ .str = "byteCount" }, .value = .{ .int = 1 } },
            .{ .key = .{ .str = "isUnsigned" }, .value = .{ .boolean = false } },
        }) },
        .{ .map = @constCast(&[_]Pair{
            .{ .key = .{ .str = "kind" }, .value = .{ .str = "ByteArray" } },
            .{ .key = .{ .str = "type" }, .value = .{ .int = 1 } },
        }) },
    };
    const decoded = try decode(scratch, .{ .array = &encodings }, &.{ 127, 3, 2 });
    try std.testing.expectEqualSlices(i32, &.{ 130, 130 }, decoded.ints);
}

test "decoding frees every step but the last, and packs to the exact size" {
    // No arena here: the testing allocator reports a step that is left behind.
    const work = std.testing.allocator;
    // [FixedPoint(100), Delta(origin 5), RunLength, IntegerPacking(1 byte,
    // signed), ByteArray(Int8)]. The bytes 127 127 1, 2, 127 unpack to
    // 255, 2, 127 (a value at the limit ends the data), and 255 is not a
    // pair of a run, so the run is 255 twice.
    var encodings = [_]Value{
        .{ .map = @constCast(&[_]Pair{
            .{ .key = .{ .str = "kind" }, .value = .{ .str = "FixedPoint" } },
            .{ .key = .{ .str = "factor" }, .value = .{ .int = 100 } },
        }) },
        .{ .map = @constCast(&[_]Pair{
            .{ .key = .{ .str = "kind" }, .value = .{ .str = "Delta" } },
            .{ .key = .{ .str = "origin" }, .value = .{ .int = 5 } },
        }) },
        .{ .map = @constCast(&[_]Pair{.{ .key = .{ .str = "kind" }, .value = .{ .str = "RunLength" } }}) },
        .{ .map = @constCast(&[_]Pair{
            .{ .key = .{ .str = "kind" }, .value = .{ .str = "IntegerPacking" } },
            .{ .key = .{ .str = "byteCount" }, .value = .{ .int = 1 } },
            .{ .key = .{ .str = "isUnsigned" }, .value = .{ .boolean = false } },
        }) },
        .{ .map = @constCast(&[_]Pair{
            .{ .key = .{ .str = "kind" }, .value = .{ .str = "ByteArray" } },
            .{ .key = .{ .str = "type" }, .value = .{ .int = 1 } },
        }) },
    };
    const decoded = try decode(work, .{ .array = &encodings }, &.{ 127, 127, 1, 2, 127 });
    defer decoded.free(work);
    try std.testing.expectEqual(@as(usize, 2), decoded.rows());
    const column: Column = .{ .data = decoded, .scratch = work };
    try std.testing.expectEqual(@as(f32, 2.6), column.float(0).?);
    try std.testing.expectEqual(@as(f32, 5.15), column.float(1).?);
    try std.testing.expectEqual(@as(?f32, null), column.float(2));

    // A step that cannot follow frees what the steps before it made.
    var wrong = [_]Value{ encodings[2], encodings[0], encodings[4] };
    try std.testing.expectError(error.BadBinaryCif, decode(work, .{ .array = &wrong }, &.{ 1, 2 }));
}
