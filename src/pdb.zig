//! Reading the legacy PDB format into the drawing model.
//!
//! Only what a drawing needs is read: `ATOM` and `HETATM` of the first
//! model, `HELIX`, `SHEET`, `LINK`, `SSBOND` and the `BIOMT` matrices of
//! `REMARK 350`.
//!
//! Differences from the mmCIF reader, all following from what the format
//! does not say:
//! - The chain ID stands for `label_asym_id`, so a ligand shares its chain's
//!   identity and there are no entities: every chain is its own.
//! - A residue is part of the polymer when it comes before its chain's
//!   `TER`, or is an `ATOM` after it, which takes the chain up again: a
//!   chain written in stretches is one chain, its stretches joined in the
//!   file's order. In a file without `TER`, every `ATOM` and `HETATM` is tried as
//!   polymer. Either way a residue that has no `CA`, `P` or `C4'` cannot be
//!   traced and becomes a hetero group, which is what a ligand written
//!   inside a chain is. So does one of `HETATM` alone with no residue of
//!   its chain next to it: a ligand may have an atom of such a name, and a
//!   modified residue has neighbours.
//! - Residue number and insertion code together identify a residue.
//! - A missing element column is guessed from the atom name: two letters
//!   for a `HETATM` whose name starts in column 13, one letter otherwise.
//! - `HELIX` and `SHEET` ranges are matched by chain and residue number;
//!   insertion codes in them are ignored.
//! - `LINK` does not say what kind of bond it is: it is taken as
//!   coordination when one of its atoms is a metal by its name, and as a
//!   covalent bond otherwise. Links to a symmetry copy are dropped, as in
//!   mmCIF.
//! - A biological assembly is one `BIOMOLECULE` of `REMARK 350`; its id is
//!   that number.

const std = @import("std");
const structure = @import("structure.zig");

const Allocator = std.mem.Allocator;

fn field(line: []const u8, start: usize, end: usize) []const u8 {
    if (line.len <= start) return "";
    return std.mem.trim(u8, line[start..@min(end, line.len)], " ");
}

fn number(line: []const u8, start: usize, end: usize) ?f32 {
    return std.fmt.parseFloat(f32, field(line, start, end)) catch null;
}

fn integer(line: []const u8, start: usize, end: usize) ?i32 {
    return std.fmt.parseInt(i32, field(line, start, end), 10) catch null;
}

/// The key of the residue whose number and insertion code are in the five
/// columns from `start`, as `ATOM` records give it; a line cut short of a
/// blank insertion code is filled out.
fn residueKey(line: []const u8, start: usize) u64 {
    var text: [5]u8 = @splat(' ');
    const end = @min(start + 5, line.len);
    @memcpy(text[0 .. end - start], line[start..end]);
    return structure.key(&text);
}

/// The symmetry operator in the six columns from `start`, as mmCIF writes
/// it; `null` for the identity or none.
fn symmetry(line: []const u8, start: usize) ?[]const u8 {
    const text = field(line, start, start + 6);
    if (text.len == 0 or std.mem.eql(u8, text, "1555")) return null;
    return text;
}

/// Whether an atom name, in its four columns, is a metal's: an element
/// with two letters starts in the first column, where a carbon named for
/// its place (the alpha carbon ` CA `) starts in the second.
fn isMetalName(raw: []const u8) bool {
    const name = std.mem.trim(u8, raw, " ");
    const two = [_][]const u8{
        "LI", "NA", "MG", "AL", "CA", "MN", "FE", "CO", "NI", "CU", "ZN", "GA", "RB", "SR", "MO", "RU", "RH", "PD",
        "AG", "CD", "CS", "BA", "LA", "SM", "EU", "GD", "TB", "YB", "IR", "PT", "AU", "HG", "PB", "CR",
    };
    for ([_][]const u8{ "K", "V", "W", "Y", "U" }) |symbol| {
        if (std.mem.eql(u8, name, symbol)) return true;
    }
    if (name.len < 2 or !std.ascii.isAlphabetic(raw[0])) return false;
    // `FE`, or `FE1` of a cluster; `HG1` and `HG11` are hydrogens.
    for (name[2..]) |c| {
        if (!std.ascii.isDigit(c)) return false;
    }
    if (name.len > 2 and std.ascii.eqlIgnoreCase(name[0..2], "HG")) return false;
    for (two) |symbol| {
        if (std.ascii.eqlIgnoreCase(name[0..2], symbol)) return true;
    }
    return false;
}

/// Whether `source` looks like a PDB file rather than mmCIF: its first
/// non-blank line starts with a PDB record name.
pub fn looksLike(source: []const u8) bool {
    var lines = std.mem.tokenizeAny(u8, source[0..@min(source.len, 4096)], "\r\n");
    const first = lines.next() orelse return false;
    // Every record of the format, as any may be first where a program has
    // left out those before it; and those of older files and of CCP4's.
    const names = [_][]const u8{
        "HEADER", "OBSLTE", "TITLE ", "SPLIT ", "CAVEAT", "COMPND", "SOURCE", "KEYWDS", "EXPDTA", "NUMMDL", "MDLTYP", "AUTHOR",
        "REVDAT", "SPRSDE", "JRNL  ", "REMARK", "DBREF ", "DBREF1", "DBREF2", "SEQADV", "SEQRES", "MODRES", "HET   ", "HETNAM",
        "HETSYN", "FORMUL", "HELIX ", "SHEET ", "TURN  ", "SSBOND", "LINK  ", "LINKR ", "HYDBND", "SLTBRG", "CISPEP", "SITE  ",
        "CRYST1", "ORIGX1", "ORIGX2", "ORIGX3", "SCALE1", "SCALE2", "SCALE3", "MTRIX1", "MTRIX2", "MTRIX3", "TVECT ", "MODEL ",
        "ATOM  ", "ANISOU", "HETATM", "CONECT", "USER  ",
    };
    for (names) |name| {
        if (std.mem.startsWith(u8, first, name)) return true;
    }
    return false;
}

const Biomt = struct {
    assembly: []const u8 = "",
    chains: std.ArrayList(u8) = .empty,
    opers: std.ArrayList(u8) = .empty,
    matrix: [12]f32 = undefined,
    next_oper: u32 = 0,

    fn close(self: *Biomt, builder: *structure.Builder) Allocator.Error!void {
        if (self.opers.items.len > 0 and self.chains.items.len > 0) {
            const scratch = builder.scratch;
            try builder.addGen(self.assembly, try scratch.dupe(u8, self.opers.items), try scratch.dupe(u8, self.chains.items));
        }
        self.opers.clearRetainingCapacity();
    }
};

/// An atom record whose fields are set apart by spaces: serial, atom name,
/// residue name, chain (which may be missing), residue number, x, y, z.
const Loose = struct {
    name: []const u8,
    comp: []const u8,
    chain: []const u8,
    residue: []const u8,
    number: ?i32,
    pos: [3]f32,

    fn of(rest: []const u8) ?Loose {
        var fields = std.mem.tokenizeAny(u8, rest, " \t");
        _ = fields.next() orelse return null;
        var out: Loose = undefined;
        out.name = fields.next() orelse return null;
        out.comp = fields.next() orelse return null;
        out.residue = fields.next() orelse return null;
        out.chain = " ";
        if (!std.ascii.isDigit(out.residue[0]) and out.residue[0] != '-') {
            out.chain = out.residue;
            out.residue = fields.next() orelse return null;
        }
        var digits: usize = if (out.residue[0] == '-') 1 else 0;
        while (digits < out.residue.len and std.ascii.isDigit(out.residue[digits])) digits += 1;
        out.number = std.fmt.parseInt(i32, out.residue[0..digits], 10) catch null;
        for (&out.pos) |*value| value.* = std.fmt.parseFloat(f32, fields.next() orelse return null) catch return null;
        return out;
    }
};

pub fn parse(builder: *structure.Builder, source: []const u8) Allocator.Error!void {
    const scratch = builder.scratch;
    builder.pdb_rules = true;
    var terminated: [256]bool = @splat(false);
    var model: u64 = 0;
    var biomt: Biomt = .{};

    var lines = std.mem.splitScalar(u8, source, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        if (line.len < 6) continue;
        const record = line[0..6];
        const is_atom = std.mem.eql(u8, record, "ATOM  ");
        const is_hetatm = std.mem.eql(u8, record, "HETATM");
        if (is_atom or is_hetatm) {
            if (line.len >= 54) fixed: {
                const chain = line[21..22];
                // An ATOM after its chain's TER takes the chain up again:
                // a chain written in stretches with TER between them.
                if (is_atom) terminated[chain[0]] = false;
                const raw_name = line[12..16];
                const name = std.mem.trim(u8, raw_name, " ");
                var element = structure.elementOf(null, name);
                const symbol = field(line, 76, 78);
                if (symbol.len > 0 and std.ascii.isAlphabetic(symbol[0])) {
                    element = structure.elementOf(symbol, name);
                } else if (is_hetatm and std.ascii.isAlphabetic(raw_name[0]) and std.ascii.isAlphabetic(raw_name[1])) {
                    element = structure.elementOf(raw_name[0..2], name);
                }
                const alt = line[16..17];
                try builder.atomRow(.{
                    .pos = .{
                        number(line, 30, 38) orelse break :fixed,
                        number(line, 38, 46) orelse break :fixed,
                        number(line, 46, 54) orelse break :fixed,
                    },
                    .asym = chain,
                    .name = name,
                    .comp = field(line, 17, 20),
                    .element = element,
                    .seq = if (terminated[chain[0]]) null else integer(line, 22, 26),
                    .residue_key = structure.key(line[22..27]),
                    .alt = if (alt[0] == ' ') null else alt,
                    .model = model,
                    .b_factor = number(line, 60, 66) orelse 0,
                    .occupancy = number(line, 54, 60),
                    .number = integer(line, 22, 26),
                    .insertion = if (line.len > 26) line[26] else ' ',
                    .loose = is_hetatm,
                });
                continue;
            }
            // Not in columns: fields set apart by spaces, as PQR files
            // are allowed to be. The chain may be left out.
            const loose = Loose.of(line[6..]) orelse continue;
            try builder.atomRow(.{
                .pos = loose.pos,
                .asym = loose.chain,
                .name = loose.name,
                .comp = loose.comp,
                .element = structure.elementOf(null, loose.name),
                .seq = if (terminated[loose.chain[0]]) null else loose.number,
                .residue_key = structure.key(loose.residue),
                .model = model,
                .number = loose.number,
                .loose = is_hetatm,
            });
        } else if (std.mem.eql(u8, record, "TER   ") or std.mem.eql(u8, line[0..3], "TER")) {
            if (line.len > 21) terminated[line[21]] = true else {
                // A bare TER ends the chain of the atom before it.
                if (builder.atoms.items.len > 0) {
                    var names = builder.asyms.iterator();
                    const last = builder.atoms.items[builder.atoms.items.len - 1].chain;
                    while (names.next()) |entry| {
                        if (entry.value_ptr.* == last and entry.key_ptr.len == 1) terminated[entry.key_ptr.*[0]] = true;
                    }
                }
            }
        } else if (std.mem.eql(u8, record, "LINK  ")) {
            if (line.len < 56) continue;
            const metal = isMetalName(line[12..16]) or isMetalName(line[42..46]);
            try builder.addLink(if (metal) "metalc" else "covale", "", .{
                .asym = line[21..22],
                .comp = field(line, 17, 20),
                .atom = field(line, 12, 16),
                .residue_key = residueKey(line, 22),
                .symmetry = symmetry(line, 59),
            }, .{
                .asym = line[51..52],
                .comp = field(line, 47, 50),
                .atom = field(line, 42, 46),
                .residue_key = residueKey(line, 52),
                .symmetry = symmetry(line, 66),
            });
        } else if (std.mem.eql(u8, record, "SSBOND")) {
            if (line.len < 35) continue;
            try builder.addLink("disulf", "", .{
                .asym = line[15..16],
                .comp = field(line, 11, 14),
                .atom = "SG",
                .residue_key = residueKey(line, 17),
                .symmetry = symmetry(line, 59),
            }, .{
                .asym = line[29..30],
                .comp = field(line, 25, 28),
                .atom = "SG",
                .residue_key = residueKey(line, 31),
                .symmetry = symmetry(line, 66),
            });
        } else if (std.mem.eql(u8, record, "MODEL ")) {
            model += 1;
        } else if (std.mem.eql(u8, record, "ENDMDL")) {
            // Later models are skipped by the builder; stop reading atoms
            // but keep going for records that may follow.
            model += 1;
        } else if (std.mem.eql(u8, record, "HELIX ")) {
            if (line.len < 37) continue;
            try builder.addRange(.helix, line[19..20], integer(line, 21, 25) orelse continue, integer(line, 33, 37) orelse continue);
        } else if (std.mem.eql(u8, record, "SHEET ")) {
            if (line.len < 37) continue;
            try builder.addRange(.strand, line[21..22], integer(line, 22, 26) orelse continue, integer(line, 33, 37) orelse continue);
        } else if (std.mem.startsWith(u8, line, "REMARK 350")) {
            const rest = if (line.len > 11) line[11..] else "";
            if (std.mem.startsWith(u8, rest, "BIOMOLECULE:")) {
                try biomt.close(builder);
                biomt.chains.clearRetainingCapacity();
                biomt.assembly = std.mem.trim(u8, rest["BIOMOLECULE:".len..], " ");
            } else if (std.mem.indexOf(u8, rest, "CHAINS:")) |at| {
                // "APPLY THE FOLLOWING TO CHAINS:" starts a new set of
                // matrices; "AND CHAINS:" continues the list.
                if (std.mem.startsWith(u8, std.mem.trim(u8, rest, " "), "APPLY")) {
                    try biomt.close(builder);
                    biomt.chains.clearRetainingCapacity();
                }
                var items = std.mem.tokenizeAny(u8, rest[at + "CHAINS:".len ..], ", ");
                while (items.next()) |item| {
                    if (biomt.chains.items.len > 0) try biomt.chains.append(scratch, ',');
                    try biomt.chains.appendSlice(scratch, item);
                }
            } else if (std.mem.startsWith(u8, std.mem.trim(u8, rest, " "), "BIOMT")) {
                var items = std.mem.tokenizeScalar(u8, rest, ' ');
                const tag = items.next() orelse continue;
                if (tag.len != 6) continue;
                const row: usize = switch (tag[5]) {
                    '1' => 0,
                    '2' => 1,
                    '3' => 2,
                    else => continue,
                };
                _ = items.next(); // serial number
                var ok = true;
                for (0..4) |k| {
                    const text = items.next() orelse {
                        ok = false;
                        break;
                    };
                    biomt.matrix[row * 4 + k] = std.fmt.parseFloat(f32, text) catch {
                        ok = false;
                        break;
                    };
                }
                if (!ok or row != 2) continue;
                biomt.next_oper += 1;
                const id = try std.fmt.allocPrint(scratch, "{d}", .{biomt.next_oper});
                try builder.addOper(id, biomt.matrix);
                if (biomt.opers.items.len > 0) try biomt.opers.append(scratch, ',');
                try biomt.opers.appendSlice(scratch, id);
            }
        }
    }
    try biomt.close(builder);
}

const demo =
    \\HEADER    DEMO
    \\REMARK 350 BIOMOLECULE: 1
    \\REMARK 350 APPLY THE FOLLOWING TO CHAINS: A
    \\REMARK 350   BIOMT1   1  1.000000  0.000000  0.000000        0.00000
    \\REMARK 350   BIOMT2   1  0.000000  1.000000  0.000000        0.00000
    \\REMARK 350   BIOMT3   1  0.000000  0.000000  1.000000        0.00000
    \\REMARK 350   BIOMT1   2 -1.000000  0.000000  0.000000      100.00000
    \\REMARK 350   BIOMT2   2  0.000000 -1.000000  0.000000        0.00000
    \\REMARK 350   BIOMT3   2  0.000000  0.000000  1.000000        0.00000
    \\HELIX    1   1 ALA A    1  GLY A    2  1                                   2
    \\SSBOND   1 CYS A    7    CYS A    9
    \\LINK         O   ALA A   1                ZN    ZN A 101     1555   1555  2.10
    \\LINK         C1  LIG A   3                 N   ALA A   1     1555   1555  2.10
    \\ATOM      1  N   ALA A   1       0.000   0.000   0.000  1.00 10.00           N
    \\ATOM      2  CA  ALA A   1       1.000   0.000   0.000  1.00 11.00           C
    \\ATOM      3  O   ALA A   1       1.000   1.000   0.000  1.00 10.00           O
    \\ATOM      4  CA  GLY A   2       4.000   0.000   0.000  1.00 10.00           C
    \\ATOM      5  CA  GLY A   2A      7.000   0.000   0.000  1.00 10.00           C
    \\HETATM    6  C1  LIG A   3       9.000   0.000   0.000  1.00 10.00           C
    \\TER       7      LIG A   3
    \\HETATM    8 ZN    ZN A 101       3.000   3.000   3.000  1.00 10.00
    \\HETATM    9  O   HOH A 201       5.000   5.000   5.000  1.00 10.00           O
    \\END
    \\
;

test "a chain taken up again after its TER is one chain, of polymer" {
    const gpa = std.testing.allocator;
    const stretches =
        \\ATOM      1  CA  ALA B   1       0.000   0.000   0.000  1.00 50.00           C
        \\ATOM      2  CA  ALA B   2       3.800   0.000   0.000  1.00 50.00           C
        \\TER
        \\ATOM      3  CA  ALA A   3       7.600   0.000   0.000  1.00 90.00           C
        \\ATOM      4  CA  ALA A   4      11.400   0.000   0.000  1.00 90.00           C
        \\TER
        \\ATOM      5  CA  ALA B   5      15.200   0.000   0.000  1.00 60.00           C
        \\ATOM      6  CA  ALA B   6      19.000   0.000   0.000  1.00 60.00           C
        \\TER
        \\HETATM    7 ZN    ZN B 101       3.000   3.000   3.000  1.00 10.00
        \\END
        \\
    ;
    var scratch_arena = std.heap.ArenaAllocator.init(gpa);
    defer scratch_arena.deinit();
    var builder: structure.Builder = .{ .scratch = scratch_arena.allocator() };
    try parse(&builder, stretches);
    var s = try structure.finish(gpa, &builder, .{});
    defer s.deinit();
    try std.testing.expectEqual(@as(usize, 2), s.chains.len);
    try std.testing.expectEqualStrings("B", s.chains[0].asym);
    try std.testing.expectEqual(@as(usize, 4), s.chains[0].residues.len);
    try std.testing.expectEqual(@as(f32, 60), s.chains[0].residues[3].b_factor);
    try std.testing.expectEqual(@as(usize, 2), s.chains[1].residues.len);
    // The zinc after the last TER is a ligand all the same.
    try std.testing.expectEqual(@as(usize, 1), s.hetero_count);
}

test "an atom record set apart by spaces is read, with a chain or without" {
    const with = Loose.of("    12  CA   TRP A   25A     -8.608    3.135  -11.618  0.0368 1.9080").?;
    try std.testing.expectEqualStrings("CA", with.name);
    try std.testing.expectEqualStrings("TRP", with.comp);
    try std.testing.expectEqualStrings("A", with.chain);
    try std.testing.expectEqual(@as(?i32, 25), with.number);
    try std.testing.expectEqual(@as(f32, -11.618), with.pos[2]);
    const without = Loose.of(" 2 N ASN -3 1.5 2.5 3.5 0.1 1.8").?;
    try std.testing.expectEqualStrings(" ", without.chain);
    try std.testing.expectEqual(@as(?i32, -3), without.number);
    try std.testing.expectEqual(@as(?Loose, null), Loose.of(" 2 N ASN 1 1.5 2.5"));
}

test "a ligand with an atom named as a trace is one, and a modified residue is not" {
    const Case = struct { []const u8, usize, usize };
    for ([_]Case{
        // Phenylethanol on its own, some of it.
        .{
            "HETATM    1  C1' PEL A   1       0.000  -0.363  -0.086  1.00  0.00           C\n" ++
                "HETATM    2  CA  PEL A   1       0.000  -0.734   1.374  1.00  0.00           C\n" ++
                "HETATM    3  C   PEL A   1       0.000   0.538   2.224  1.00  0.00           C\n",
            0,
            3,
        },
        // A phosphate, and the ligand after a chain without a TER.
        .{
            "ATOM      1  CA  GLY A   1       0.000   0.000   0.000  1.00  0.00           C\n" ++
                "ATOM      2  CA  GLY A   2       3.800   0.000   0.000  1.00  0.00           C\n" ++
                "HETATM    3  P   PO4 A 201      20.000   0.000   0.000  1.00  0.00           P\n" ++
                "HETATM    4  O1  PO4 A 201      21.500   0.000   0.000  1.00  0.00           O\n" ++
                "HETATM    5  CA  PEL A 301       0.000  15.000   0.000  1.00  0.00           C\n",
            2,
            3,
        },
        // Selenomethionine at an end, in the middle and beside another.
        .{
            "HETATM    1  CA  MSE A   1       0.000   0.000   0.000  1.00  0.00           C\n" ++
                "ATOM      2  CA  GLY A   2       3.800   0.000   0.000  1.00  0.00           C\n" ++
                "HETATM    3  CA  MSE A   3       7.600   0.000   0.000  1.00  0.00           C\n" ++
                "HETATM    4  CA  MSE A   4      11.400   0.000   0.000  1.00  0.00           C\n",
            4,
            0,
        },
        // An ATOM alone is a residue still.
        .{ "ATOM      1  CA  GLY A   1       0.000   0.000   0.000  1.00  0.00           C\n", 1, 0 },
    }) |case| {
        var s = try structure.read(std.testing.allocator, case[0], .{});
        defer s.deinit();
        try std.testing.expectEqual(case[1], s.residueCount());
        try std.testing.expectEqual(case[2], s.hetero_count);
        var hetero: usize = 0;
        for (s.atoms) |atom| hetero += @intFromBool(atom.hetero and atom.seq == 0);
        try std.testing.expectEqual(case[2], hetero);
        try std.testing.expectEqual(@as(usize, if (case[1] > 0) 1 else 0), s.chains.len);
    }
}

test "a file may begin with any record of the format" {
    for ([_][]const u8{
        "HELIX    1   1 ALA A    1  GLY A    2  1                                   2",
        "SHEET    1   A 2 GLY A  10  THR A  17  0",
        "SSBOND   1 CYS A    3    CYS A   40",
        "LINK         NE2 HIS A  57                ZN    ZN A 201",
        "CISPEP   1 SER A   58    GLY A   59          0         0.20",
        "SCALE1      0.024414  0.000000 -0.000328        0.00000",
    }) |first| {
        var buffer: [512]u8 = undefined;
        const text = try std.fmt.bufPrint(&buffer, "{s}\n{s}\n", .{ first, "ATOM      1  CA  ALA A   1       1.000   2.000   3.000  1.00 11.00           C" });
        try std.testing.expect(looksLike(text));
        var s = try structure.read(std.testing.allocator, text, .{});
        defer s.deinit();
        try std.testing.expectEqual(@as(usize, 1), s.chains.len);
    }
    try std.testing.expect(!looksLike("data_1ABC\n_entry.id 1ABC\n"));
    try std.testing.expect(!looksLike("LINKED chains\n"));
}

test "parse reads atoms, insertion codes, ligands and BIOMT" {
    const gpa = std.testing.allocator;
    var scratch_arena = std.heap.ArenaAllocator.init(gpa);
    defer scratch_arena.deinit();
    var builder: structure.Builder = .{ .scratch = scratch_arena.allocator() };
    try std.testing.expect(looksLike(demo));
    try parse(&builder, demo);
    var s = try structure.finish(gpa, &builder, .{});
    defer s.deinit();

    try std.testing.expectEqual(@as(usize, 1), s.chains.len);
    // ALA 1, GLY 2 and GLY 2A; LIG 3 has no CA and becomes a ligand.
    try std.testing.expectEqual(@as(usize, 3), s.chains[0].residues.len);
    try std.testing.expectEqual(structure.SecondaryStructure.helix, s.chains[0].residues[0].ss);
    try std.testing.expectEqual(@as(f32, 11), s.chains[0].residues[0].b_factor);
    try std.testing.expectEqual(@as(usize, 2), s.hetero_count);
    try std.testing.expectEqualStrings("ZN", &s.atoms[s.atoms.len - 1].element);
    // The disulfide, on a line cut short, names residues the file does not
    // have and is dropped.
    try std.testing.expectEqual(@as(usize, 2), s.links.len);
    try std.testing.expectEqual(structure.LinkKind.metal, s.links[0].kind);
    try std.testing.expectEqual(structure.LinkKind.covalent, s.links[1].kind);

    var builder2: structure.Builder = .{ .scratch = scratch_arena.allocator() };
    try parse(&builder2, demo);
    var doubled = try structure.finish(gpa, &builder2, .{ .assembly = "1" });
    defer doubled.deinit();
    try std.testing.expectEqual(@as(usize, 2), doubled.chains.len);
    try std.testing.expectEqual(@as(f32, 99), doubled.chains[1].residues[0].trace[0]);
}

test "a disulfide on a line without its trailing blanks is kept" {
    const gpa = std.testing.allocator;
    var scratch_arena = std.heap.ArenaAllocator.init(gpa);
    defer scratch_arena.deinit();
    var builder: structure.Builder = .{ .scratch = scratch_arena.allocator() };
    try parse(&builder,
        \\SSBOND   1 CYS A    1    CYS A    2
        \\ATOM      1  CA  CYS A   1       0.000   0.000   0.000  1.00 10.00           C
        \\ATOM      2  SG  CYS A   1       1.000   1.000   0.000  1.00 10.00           S
        \\ATOM      3  CA  CYS A   2       4.000   0.000   0.000  1.00 10.00           C
        \\ATOM      4  SG  CYS A   2       2.500   1.500   0.000  1.00 10.00           S
        \\END
    );
    var s = try structure.finish(gpa, &builder, .{});
    defer s.deinit();
    try std.testing.expectEqual(@as(usize, 1), s.links.len);
    try std.testing.expectEqual(structure.LinkKind.disulfide, s.links[0].kind);
    try std.testing.expect(isMetalName("FE1 ") and isMetalName(" K  ") and !isMetalName("HG11") and !isMetalName(" CA "));
}
