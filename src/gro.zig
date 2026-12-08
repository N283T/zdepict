//! GROMACS `.gro` structures.
//!
//! A title line, the number of atoms, one line an atom in fixed columns
//! (residue number, residue name, atom name, atom number, then the
//! position in nanometres) and the box. The width of the position fields
//! is taken from where their decimal points are, since files are written
//! at several precisions.
//!
//! The format says neither what is a polymer nor where a chain ends, so
//! the reader goes by the rules it has for PDB files without `TER`: a
//! residue with a `CA`, `P` or `C4'` is traced, anything else is a hetero
//! group, and everything is one chain, `A`, which the cartoon breaks where
//! consecutive residues are too far apart to be bonded. Water and the ions
//! of the bath are left out by name (`SOL`, `NA`, `CL` and the like), and
//! there are no elements, which are guessed from the atom names.

const std = @import("std");
const structure = @import("structure.zig");

const Allocator = std.mem.Allocator;

fn atomCount(source: []const u8) ?usize {
    var lines = std.mem.splitScalar(u8, source[0..@min(source.len, 4096)], '\n');
    _ = lines.next() orelse return null;
    const count = std.fmt.parseInt(usize, std.mem.trim(u8, lines.next() orelse return null, " \t\r"), 10) catch return null;
    return if (count > 0) count else null;
}

/// The columns of the three position fields of an atom line.
fn fields(line: []const u8) ?[3][2]usize {
    if (line.len < 39) return null;
    const first = std.mem.indexOfScalarPos(u8, line, 20, '.') orelse return null;
    const second = std.mem.indexOfScalarPos(u8, line, first + 1, '.') orelse return null;
    const width = second - first;
    if (width < 5 or 20 + 3 * width > line.len) return null;
    return .{ .{ 20, 20 + width }, .{ 20 + width, 20 + 2 * width }, .{ 20 + 2 * width, 20 + 3 * width } };
}

fn float(text: []const u8) ?f32 {
    const value = std.fmt.parseFloat(f32, std.mem.trim(u8, text, " ")) catch return null;
    return if (std.math.isFinite(value)) value else null;
}

/// Whether `source` is a `.gro` file: its second line is a count and its
/// third an atom line.
pub fn looksLike(source: []const u8) bool {
    _ = atomCount(source) orelse return false;
    var lines = std.mem.splitScalar(u8, source[0..@min(source.len, 4096)], '\n');
    _ = lines.next();
    _ = lines.next();
    const line = std.mem.trimEnd(u8, lines.next() orelse return false, "\r");
    const at = fields(line) orelse return false;
    _ = std.fmt.parseInt(i32, std.mem.trim(u8, line[0..5], " "), 10) catch return false;
    for (at) |one| _ = float(line[one[0]..one[1]]) orelse return false;
    return true;
}

pub fn parse(builder: *structure.Builder, source: []const u8) Allocator.Error!void {
    builder.pdb_rules = true;
    builder.solvent_names = true;
    const count = atomCount(source) orelse return;
    var lines = std.mem.splitScalar(u8, source, '\n');
    _ = lines.next();
    _ = lines.next();
    var residue: u64 = 0;
    var last_number: ?i32 = null;
    var last_name: []const u8 = "";
    for (0..count) |_| {
        const line = std.mem.trimEnd(u8, lines.next() orelse break, "\r");
        const at = fields(line) orelse continue;
        const number = std.fmt.parseInt(i32, std.mem.trim(u8, line[0..5], " "), 10) catch continue;
        const comp = std.mem.trim(u8, line[5..10], " ");
        const name = std.mem.trim(u8, line[10..15], " ");
        if (last_number == null or last_number.? != number or !std.mem.eql(u8, last_name, comp)) residue += 1;
        last_number = number;
        last_name = comp;
        try builder.atomRow(.{
            // Nanometres to Angstroms.
            .pos = .{
                10 * (float(line[at[0][0]..at[0][1]]) orelse continue),
                10 * (float(line[at[1][0]..at[1][1]]) orelse continue),
                10 * (float(line[at[2][0]..at[2][1]]) orelse continue),
            },
            .asym = "A",
            .name = name,
            .comp = comp,
            .element = structure.elementOf(null, name),
            .seq = number,
            .residue_key = residue,
        });
    }
}

const demo =
    \\Two residues and a water
    \\    6
    \\    1ALA      N    1   0.000   0.000   0.000
    \\    1ALA     CA    2   0.150   0.000   0.000
    \\    2GLY     CA    3   0.530   0.000   0.000
    \\    3LIG     C1    4   0.300   0.300   0.000
    \\    3LIG     O1    5   0.300   0.440   0.000
    \\    4SOL     OW    6   2.000   2.000   2.000
    \\   3.00000   3.00000   3.00000
    \\
;

test "a gro file is read in Angstroms, without its solvent" {
    try std.testing.expect(looksLike(demo));
    var s = try structure.read(std.testing.allocator, demo, .{});
    defer s.deinit();
    try std.testing.expectEqual(@as(usize, 1), s.chains.len);
    try std.testing.expectEqual(@as(usize, 2), s.chains[0].residues.len);
    try std.testing.expectEqual(@as(f32, 1.5), s.chains[0].residues[0].trace[0]);
    // N and CA of the alanine, CA of the glycine, and the ligand's two.
    try std.testing.expectEqual(@as(usize, 5), s.atoms.len);
    try std.testing.expectEqual(@as(usize, 2), s.hetero_count);
    try std.testing.expect(s.atoms[4].hetero);
    try std.testing.expectEqualStrings("O ", &s.atoms[4].element);
}

test "other text is not a gro file" {
    try std.testing.expect(!looksLike("data_1ABC\n_entry.id 1ABC\n_x.y z\n"));
    try std.testing.expect(!looksLike("3\nwater\nO 0.000 0.000 0.117\n"));
    try std.testing.expect(!looksLike("HEADER\nATOM      1  N   VAL A   1       6.204  16.869   4.854  1.00 49.05           N\n"));
}
