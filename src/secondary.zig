//! Secondary structure from CA geometry, for entries that record none.
//!
//! Predicted models and some deposited entries carry no `struct_conf` or
//! `struct_sheet_range`. This is the CA-only assignment of TM-align
//! (`make_sec`, Zhang & Skolnick 2005): a residue is helix or strand when
//! the six CA-CA distances among residues i-2..i+2 match the ideal values
//! within fixed tolerances. It is cruder than DSSP - it sees no hydrogen
//! bonds, so an isolated extended stretch counts as a strand - which is
//! acceptable for a picture and is why recorded assignments take precedence.
//!
//! After the assignment, a helix shorter than 4 residues or a strand shorter
//! than 3 is turned back into coil, and a single coil residue between two
//! stretches of the same kind is absorbed.

const std = @import("std");
const structure = @import("structure.zig");
const vec = @import("vec.zig");

const Ss = structure.SecondaryStructure;

/// Assigns every protein chain of `s` in place.
pub fn assign(s: *structure.Structure) void {
    for (s.chains) |chain| assignChain(chain.residues);
}

fn near(value: f32, ideal: f32, tolerance: f32) bool {
    return @abs(value - ideal) < tolerance;
}

fn assignChain(residues: []structure.Residue) void {
    const n = residues.len;
    for (residues) |*r| r.ss = .coil;
    if (n < 5) return;

    var i: usize = 2;
    while (i + 2 < n) : (i += 1) {
        var all_protein = true;
        for (residues[i - 2 .. i + 3]) |r| all_protein = all_protein and r.kind == .protein;
        if (!all_protein) continue;
        const p = [5]vec.Vec3{
            residues[i - 2].trace, residues[i - 1].trace, residues[i].trace,
            residues[i + 1].trace, residues[i + 2].trace,
        };
        // A chain break inside the window would fake long distances.
        var bonded = true;
        for (0..4) |k| bonded = bonded and vec.distance(p[k], p[k + 1]) < 4.5;
        if (!bonded) continue;

        const d13 = vec.distance(p[0], p[2]);
        const d14 = vec.distance(p[0], p[3]);
        const d15 = vec.distance(p[0], p[4]);
        const d24 = vec.distance(p[1], p[3]);
        const d25 = vec.distance(p[1], p[4]);
        const d35 = vec.distance(p[2], p[4]);

        if (near(d15, 6.37, 2.1) and near(d14, 5.18, 1.42) and near(d25, 5.18, 1.42) and
            near(d13, 5.45, 0.81) and near(d24, 5.45, 0.81) and near(d35, 5.45, 0.81))
        {
            residues[i].ss = .helix;
        } else if (near(d15, 13.0, 1.42) and near(d14, 10.4, 1.42) and near(d25, 10.4, 1.42) and
            near(d13, 6.1, 0.6) and near(d24, 6.1, 0.6) and near(d35, 6.1, 0.6))
        {
            residues[i].ss = .strand;
        }
    }

    // Absorb single-residue gaps.
    i = 1;
    while (i + 1 < n) : (i += 1) {
        if (residues[i].ss == .coil and residues[i - 1].ss != .coil and residues[i - 1].ss == residues[i + 1].ss) {
            residues[i].ss = residues[i - 1].ss;
        }
    }
    // Drop stretches too short to draw as what they claim to be.
    i = 0;
    while (i < n) {
        var j = i;
        while (j + 1 < n and residues[j + 1].ss == residues[i].ss) j += 1;
        const len = j - i + 1;
        const minimum: usize = switch (residues[i].ss) {
            .helix => 4,
            .strand => 3,
            .coil => 0,
        };
        if (len < minimum) {
            for (residues[i .. j + 1]) |*r| r.ss = .coil;
        }
        i = j + 1;
    }
}

test "an ideal helix is assigned as helix" {
    // CA positions of an alpha helix: radius 2.3 A, rise 1.5 A, 100 degrees.
    var residues: [12]structure.Residue = undefined;
    for (&residues, 0..) |*r, k| {
        const angle = @as(f32, @floatFromInt(k)) * std.math.degreesToRadians(100.0);
        r.* = .{
            .seq = @intCast(k + 1),
            .kind = .protein,
            .trace = .{ 2.3 * @cos(angle), 2.3 * @sin(angle), 1.5 * @as(f32, @floatFromInt(k)) },
            .guide = null,
        };
    }
    assignChain(&residues);
    try std.testing.expectEqual(Ss.coil, residues[0].ss);
    for (residues[2..10]) |r| try std.testing.expectEqual(Ss.helix, r.ss);
}

test "a straight extended chain is assigned as strand" {
    var residues: [8]structure.Residue = undefined;
    for (&residues, 0..) |*r, k| {
        const side: f32 = if (k % 2 == 0) 0.9 else -0.9;
        r.* = .{
            .seq = @intCast(k + 1),
            .kind = .protein,
            .trace = .{ 3.3 * @as(f32, @floatFromInt(k)), side, 0 },
            .guide = null,
        };
    }
    assignChain(&residues);
    for (residues[2..6]) |r| try std.testing.expectEqual(Ss.strand, r.ss);
}
