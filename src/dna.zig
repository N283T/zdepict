//! Straight, ideal B-DNA of any sequence, as the text of an mmCIF file, for
//! `dna:GATTACA`.
//!
//! Every base pair is the one before it turned by `twist` and raised by
//! `rise`, so that ten make a turn and the helix repeats exactly. It is a
//! model for a drawing: a duplex of a real sequence bends, and its steps
//! differ with the sequence.
//!
//! The bases are those of the standard reference frame (Olson et al.,
//! J. Mol. Biol. 313, 229-237, 2001), in the plane of the pair and with its
//! middle on the axis. The backbone was fitted for this file: from the mean
//! of 129 nucleotides of B-DNA in fourteen crystal structures of the PDB,
//! seen in the frames of their bases, by least squares to the usual bond
//! lengths and angles (Gelbin et al., J. Am. Chem. Soc. 118, 519-529, 1996),
//! the bond to the next nucleotide of the ideal helix among them. Its bonds
//! are within 0.003 A of those lengths and its angles within 2 degrees; the
//! sugar is C2'-endo, with the torsions alpha to zeta and chi at -32, 161,
//! 30, 145, -164, -133 and -106 degrees.

const std = @import("std");

/// Degrees and Angstroms from one pair to the next.
pub const twist = 36.0;
pub const rise = 3.4;
/// The most pairs.
pub const max_pairs = 10_000;

const Atom = struct { []const u8, [3]f32 };

const backbone = [_]Atom{
    .{ "P", .{ 0.122, 9.430, -1.509 } },
    .{ "OP1", .{ -0.167, 10.835, -1.894 } },
    .{ "OP2", .{ 1.228, 9.143, -0.561 } },
    .{ "O5'", .{ -1.218, 8.763, -0.966 } },
    .{ "C5'", .{ -2.184, 8.241, -1.896 } },
    .{ "C4'", .{ -3.126, 7.271, -1.222 } },
    .{ "O4'", .{ -2.595, 5.928, -1.303 } },
    .{ "C3'", .{ -3.375, 7.548, 0.259 } },
    .{ "O3'", .{ -4.733, 7.199, 0.543 } },
    .{ "C2'", .{ -2.438, 6.566, 0.944 } },
    .{ "C1'", .{ -2.479, 5.375, 0 } },
};

const adenine = [_]Atom{
    .{ "N9", .{ -1.291, 4.498, 0 } }, .{ "C8", .{ 0.024, 4.897, 0 } },  .{ "N7", .{ 0.877, 3.902, 0 } },
    .{ "C5", .{ 0.071, 2.771, 0 } },  .{ "C6", .{ 0.369, 1.398, 0 } },  .{ "N6", .{ 1.611, 0.909, 0 } },
    .{ "N1", .{ -0.668, 0.532, 0 } }, .{ "C2", .{ -1.912, 1.023, 0 } }, .{ "N3", .{ -2.320, 2.290, 0 } },
    .{ "C4", .{ -1.267, 3.124, 0 } },
};
const cytosine = [_]Atom{
    .{ "N1", .{ -1.285, 4.542, 0 } }, .{ "C2", .{ -1.472, 3.158, 0 } }, .{ "O2", .{ -2.628, 2.709, 0 } },
    .{ "N3", .{ -0.391, 2.344, 0 } }, .{ "C4", .{ 0.837, 2.868, 0 } },  .{ "N4", .{ 1.875, 2.027, 0 } },
    .{ "C5", .{ 1.056, 4.275, 0 } },  .{ "C6", .{ -0.023, 5.068, 0 } },
};
const guanine = [_]Atom{
    .{ "N9", .{ -1.289, 4.551, 0 } }, .{ "C8", .{ 0.023, 4.962, 0 } },  .{ "N7", .{ 0.870, 3.969, 0 } },
    .{ "C5", .{ 0.071, 2.833, 0 } },  .{ "C6", .{ 0.424, 1.460, 0 } },  .{ "O6", .{ 1.554, 0.955, 0 } },
    .{ "N1", .{ -0.700, 0.641, 0 } }, .{ "C2", .{ -1.999, 1.087, 0 } }, .{ "N2", .{ -2.949, 0.139, 0 } },
    .{ "N3", .{ -2.342, 2.364, 0 } }, .{ "C4", .{ -1.265, 3.177, 0 } },
};
const thymine = [_]Atom{
    .{ "N1", .{ -1.284, 4.500, 0 } }, .{ "C2", .{ -1.462, 3.135, 0 } }, .{ "O2", .{ -2.562, 2.608, 0 } },
    .{ "N3", .{ -0.298, 2.407, 0 } }, .{ "C4", .{ 0.994, 2.897, 0 } },  .{ "O4", .{ 1.944, 2.119, 0 } },
    .{ "C5", .{ 1.106, 4.338, 0 } },  .{ "C7", .{ 2.466, 4.961, 0 } },  .{ "C6", .{ -0.024, 5.057, 0 } },
};

fn baseOf(letter: u8) ?[]const Atom {
    return switch (std.ascii.toUpper(letter)) {
        'A' => &adenine,
        'C' => &cytosine,
        'G' => &guanine,
        'T' => &thymine,
        else => null,
    };
}

fn complement(letter: u8) u8 {
    return switch (std.ascii.toUpper(letter)) {
        'A' => 'T',
        'C' => 'G',
        'G' => 'C',
        else => 'A',
    };
}

/// The first letter that is none of A, C, G and T, from 0; `null` for none.
pub fn stranger(sequence: []const u8) ?usize {
    for (sequence, 0..) |letter, i| {
        if (baseOf(letter) == null) return i;
    }
    return null;
}

/// Writes the duplex of `sequence`, read from 5' to 3', which `stranger` has
/// passed: chain A is the strand given and chain B its complement, numbered
/// on from it. The axis is z, the middle of the duplex at 0, and every
/// nucleotide has its phosphate, the first of each strand too, so that all
/// are alike.
pub fn write(w: *std.Io.Writer, sequence: []const u8) std.Io.Writer.Error!void {
    try w.writeAll("data_dna\n#\n_struct.entry_id dna\n_struct.title 'Ideal B-DNA, a model and not a determined structure'\n#\n" ++
        "loop_\n_entity.id\n_entity.type\n_entity.pdbx_description\n1 polymer 'DNA, the sequence given'\n2 polymer 'DNA, its complement'\n#\n" ++
        "loop_\n_entity_poly.entity_id\n_entity_poly.type\n1 polydeoxyribonucleotide\n2 polydeoxyribonucleotide\n#\n" ++
        "loop_\n_atom_site.group_PDB\n_atom_site.id\n_atom_site.type_symbol\n_atom_site.label_atom_id\n_atom_site.label_alt_id\n" ++
        "_atom_site.label_comp_id\n_atom_site.label_asym_id\n_atom_site.label_entity_id\n_atom_site.label_seq_id\n" ++
        "_atom_site.Cartn_x\n_atom_site.Cartn_y\n_atom_site.Cartn_z\n_atom_site.occupancy\n_atom_site.B_iso_or_equiv\n" ++
        "_atom_site.auth_seq_id\n_atom_site.auth_asym_id\n_atom_site.pdbx_PDB_model_num\n");
    const n = sequence.len;
    var id: usize = 0;
    for (0..2) |strand| {
        for (0..n) |i| {
            // The pair, counted along the first strand.
            const pair = if (strand == 0) i else n - 1 - i;
            const letter = if (strand == 0) std.ascii.toUpper(sequence[pair]) else complement(sequence[pair]);
            // Ten pairs are a turn: the angle is that of the tenth it is in,
            // so that it stays exact however long the helix.
            const angle = std.math.degreesToRadians(twist * @as(f64, @floatFromInt(pair % 10)));
            const up = rise * (@as(f64, @floatFromInt(pair)) - 0.5 * @as(f64, @floatFromInt(n - 1)));
            for ([_][]const Atom{ &backbone, baseOf(letter).? }) |atoms| {
                for (atoms) |atom| {
                    id += 1;
                    // The other strand is the first turned over about x.
                    const side: f64 = if (strand == 0) 1 else -1;
                    const x: f64 = atom[1][0];
                    const y = side * atom[1][1];
                    const quote = if (std.mem.endsWith(u8, atom[0], "'")) "\"" else "";
                    try w.print("ATOM {d} {c} {s}{s}{s} . D{c} {c} {d} {d} {d:.3} {d:.3} {d:.3} 1.00 0.00 {d} {c} 1\n", .{
                        id,                                    atom[0][0],
                        quote,                                 atom[0],
                        quote,                                 letter,
                        "AB"[strand],                          strand + 1,
                        i + 1,                                 x * @cos(angle) - y * @sin(angle),
                        x * @sin(angle) + y * @cos(angle),     side * atom[1][2] + up,
                        if (strand == 0) i + 1 else n + i + 1, "AB"[strand],
                    });
                }
            }
        }
    }
    try w.writeAll("#\n");
}

test "a duplex pairs its bases, joins its nucleotides and turns once in ten" {
    const gpa = std.testing.allocator;
    const structure = @import("structure.zig");
    const vec = @import("vec.zig");
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    try write(&out.writer, "GATTACAgctcGA");
    var s = try structure.read(gpa, out.written(), .{});
    defer s.deinit();
    try std.testing.expectEqual(@as(usize, 2), s.chains.len);
    try std.testing.expectEqual(@as(usize, 13), s.chains[0].residues.len);
    const find = struct {
        fn at(model: *const structure.Structure, chain: u32, number: usize, name: []const u8) vec.Vec3 {
            var seen: usize = 0;
            for (model.atoms) |atom| {
                if (atom.chain != chain) continue;
                if (std.mem.eql(u8, std.mem.trimEnd(u8, &atom.name, " "), "P")) seen += 1;
                if (seen == number and std.mem.eql(u8, std.mem.trimEnd(u8, &atom.name, " "), name)) return atom.pos;
            }
            unreachable;
        }
    }.at;
    // G1 with C13 of the other strand, and A2 with T12: N1 to N3.
    try std.testing.expectApproxEqAbs(@as(f32, 2.9), vec.length(vec.sub(find(&s, 0, 1, "N1"), find(&s, 1, 13, "N3"))), 0.15);
    try std.testing.expectApproxEqAbs(@as(f32, 2.9), vec.length(vec.sub(find(&s, 0, 2, "N1"), find(&s, 1, 12, "N3"))), 0.15);
    for (0..2) |chain| for (1..13) |i| {
        try std.testing.expectApproxEqAbs(@as(f32, 1.607), vec.length(vec.sub(find(&s, @intCast(chain), i, "O3'"), find(&s, @intCast(chain), i + 1, "P"))), 0.01);
    };
    const step = vec.sub(find(&s, 0, 12, "P"), find(&s, 0, 2, "P"));
    try std.testing.expectApproxEqAbs(@as(f32, 0), step[0], 1e-3);
    try std.testing.expectApproxEqAbs(@as(f32, 34), step[2], 2e-3);
    try std.testing.expectEqual(@as(?usize, 3), stranger("GATNACA"));
}
