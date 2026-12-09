//! Secondary structure from CA geometry, for entries that record none.
//!
//! Predicted models and some deposited entries carry no `struct_conf` or
//! `struct_sheet_range`. This is the CA-only assignment of TM-align
//! (`make_sec`, Zhang & Skolnick 2005): a residue is helix or strand when
//! the six CA-CA distances among residues i-2..i+2 match the ideal values
//! within a tolerance (2.1 A for a helix, 1.42 A for a strand). It is cruder than DSSP - it sees no hydrogen
//! bonds - which is acceptable for a picture and is why recorded assignments
//! take precedence.
//!
//! Two additions keep the picture honest:
//! - A strand residue must have a partner: another strand residue whose CA
//!   is within 5.5 A and that is not within two residues of it in the same
//!   chain. Without this, any extended stretch of a disordered tail would be
//!   drawn as an arrow.
//! - A helix shorter than 4 residues or a strand shorter than 3 is turned
//!   back into coil, and a single coil residue between two stretches of the
//!   same kind is absorbed.

const std = @import("std");
const structure = @import("structure.zig");
const vec = @import("vec.zig");

const Ss = structure.SecondaryStructure;

const Candidate = struct { pos: vec.Vec3, chain: u32, index: u32, paired: bool = false };

fn byX(_: void, a: Candidate, b: Candidate) bool {
    return a.pos[0] < b.pos[0];
}

/// Assigns every protein chain of `s` in place.
pub fn assign(gpa: std.mem.Allocator, s: *structure.Structure) std.mem.Allocator.Error!void {
    for (s.chains) |chain| classify(chain.residues);

    var strands: std.ArrayList(Candidate) = .empty;
    defer strands.deinit(gpa);
    for (s.chains, 0..) |chain, c| {
        for (chain.residues, 0..) |r, i| {
            if (r.ss == .strand) try strands.append(gpa, .{ .pos = r.trace, .chain = @intCast(c), .index = @intCast(i) });
        }
    }
    // Sweep along x so that only nearby pairs are compared.
    const partner_distance: f32 = 5.5;
    std.mem.sort(Candidate, strands.items, {}, byX);
    for (strands.items, 0..) |*a, i| {
        for (strands.items[i + 1 ..]) |*b| {
            if (b.pos[0] - a.pos[0] > partner_distance) break;
            if (a.chain == b.chain and @max(a.index, b.index) - @min(a.index, b.index) < 3) continue;
            if (vec.distance(a.pos, b.pos) < partner_distance) {
                a.paired = true;
                b.paired = true;
            }
        }
    }
    for (strands.items) |candidate| {
        if (!candidate.paired) s.chains[candidate.chain].residues[candidate.index].ss = .coil;
    }

    for (s.chains) |chain| tidy(chain.residues);
}

/// Assigns every protein chain of `s` from geometry, as `assign`, if that
/// finds a strand, and returns true; else leaves `s` as it was. For an
/// entry that records helices but no strand, as predicted models do.
pub fn assignWhereStrands(gpa: std.mem.Allocator, s: *structure.Structure) std.mem.Allocator.Error!bool {
    var total: usize = 0;
    for (s.chains) |chain| total += chain.residues.len;
    const saved = try gpa.alloc(Ss, total);
    defer gpa.free(saved);
    var k: usize = 0;
    for (s.chains) |chain| {
        for (chain.residues) |r| {
            saved[k] = r.ss;
            k += 1;
        }
    }
    try assign(gpa, s);
    for (s.chains) |chain| {
        for (chain.residues) |r| {
            if (r.ss == .strand) return true;
        }
    }
    k = 0;
    for (s.chains) |chain| {
        for (chain.residues) |*r| {
            r.ss = saved[k];
            k += 1;
        }
    }
    return false;
}

/// Assigns the protein chains for which the entry records no helix and no
/// strand, and leaves the others as recorded: some entries record the
/// secondary structure of the first copy of a chain only. True if a chain
/// was assigned.
pub fn assignMissing(gpa: std.mem.Allocator, s: *structure.Structure) std.mem.Allocator.Error!bool {
    const missing = try gpa.alloc(bool, s.chains.len);
    defer gpa.free(missing);
    var any = false;
    var kept: usize = 0;
    for (s.chains, missing) |chain, *flag| {
        var protein: usize = 0;
        var recorded = false;
        for (chain.residues) |r| {
            if (r.kind == .protein) protein += 1;
            if (r.ss != .coil) recorded = true;
        }
        flag.* = protein >= 5 and !recorded;
        any = any or flag.*;
        if (!flag.*) kept += chain.residues.len;
    }
    if (!any) return false;

    // Strands are paired across chains, so everything is assigned and what
    // was recorded is put back.
    const saved = try gpa.alloc(Ss, kept);
    defer gpa.free(saved);
    var at: usize = 0;
    for (s.chains, missing) |chain, flag| {
        if (flag) continue;
        for (chain.residues) |r| {
            saved[at] = r.ss;
            at += 1;
        }
    }
    try assign(gpa, s);
    at = 0;
    for (s.chains, missing) |chain, flag| {
        if (flag) continue;
        for (chain.residues) |*r| {
            r.ss = saved[at];
            at += 1;
        }
    }
    return true;
}

fn near(value: f32, ideal: f32, tolerance: f32) bool {
    return @abs(value - ideal) < tolerance;
}

fn classify(residues: []structure.Residue) void {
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

        if (near(d15, 6.37, 2.1) and near(d14, 5.18, 2.1) and near(d25, 5.18, 2.1) and
            near(d13, 5.45, 2.1) and near(d24, 5.45, 2.1) and near(d35, 5.45, 2.1))
        {
            residues[i].ss = .helix;
        } else if (near(d15, 13.0, 1.42) and near(d14, 10.4, 1.42) and near(d25, 10.4, 1.42) and
            near(d13, 6.1, 1.42) and near(d24, 6.1, 1.42) and near(d35, 6.1, 1.42))
        {
            residues[i].ss = .strand;
        }
    }
}

fn tidy(residues: []structure.Residue) void {
    const n = residues.len;
    if (n < 3) return;
    // Absorb single-residue gaps.
    var i: usize = 1;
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
    classify(&residues);
    tidy(&residues);
    try std.testing.expectEqual(Ss.coil, residues[0].ss);
    for (residues[2..10]) |r| try std.testing.expectEqual(Ss.helix, r.ss);
}

test "a chain the entry records nothing for is assigned, the others are kept" {
    // Two copies of one helix; the entry recorded the first as a strand
    // (which geometry would not), and nothing for the second.
    var first: [12]structure.Residue = undefined;
    var second: [12]structure.Residue = undefined;
    for (&first, &second, 0..) |*a, *b, k| {
        const angle = @as(f32, @floatFromInt(k)) * std.math.degreesToRadians(100.0);
        const pos: vec.Vec3 = .{ 2.3 * @cos(angle), 2.3 * @sin(angle), 1.5 * @as(f32, @floatFromInt(k)) };
        a.* = .{ .seq = @intCast(k + 1), .kind = .protein, .trace = pos, .guide = null, .ss = .strand };
        b.* = .{ .seq = @intCast(k + 1), .kind = .protein, .trace = vec.add(pos, .{ 40, 0, 0 }), .guide = null };
    }
    var chains = [_]structure.Chain{
        .{ .asym = "A", .auth = "A", .entity = 1, .ordinal = 0, .residues = &first },
        .{ .asym = "B", .auth = "B", .entity = 1, .ordinal = 1, .residues = &second },
    };
    var s: structure.Structure = undefined;
    s.chains = &chains;
    try std.testing.expect(try assignMissing(std.testing.allocator, &s));
    for (first) |r| try std.testing.expectEqual(Ss.strand, r.ss);
    for (second[2..10]) |r| try std.testing.expectEqual(Ss.helix, r.ss);
    // Nothing is left to assign the second time.
    try std.testing.expect(!try assignMissing(std.testing.allocator, &s));
}

test "a strand needs a partner" {
    // Two antiparallel extended stretches 4.8 A apart, then one far away.
    var residues: [24]structure.Residue = undefined;
    for (&residues, 0..) |*r, k| {
        const stretch = k / 8;
        const along: f32 = 3.3 * @as(f32, @floatFromInt(k % 8));
        const side: f32 = if (k % 2 == 0) 0.9 else -0.9;
        const y: f32 = switch (stretch) {
            0 => 0,
            1 => 4.8,
            else => 60,
        };
        r.* = .{ .seq = @intCast(k + 1), .kind = .protein, .trace = .{ along, y + side, @as(f32, @floatFromInt(stretch)) * 0.1 }, .guide = null };
    }
    var chains = [_]structure.Chain{
        .{ .asym = "A", .entity = 0, .ordinal = 0, .residues = residues[0..8] },
        .{ .asym = "B", .entity = 0, .ordinal = 1, .residues = residues[8..16] },
        .{ .asym = "C", .entity = 0, .ordinal = 2, .residues = residues[16..24] },
    };
    var s: structure.Structure = .{ .arena = std.heap.ArenaAllocator.init(std.testing.allocator), .chains = &chains };
    defer s.deinit();
    try assign(std.testing.allocator, &s);
    for (residues[2..6]) |r| try std.testing.expectEqual(Ss.strand, r.ss);
    for (residues[10..14]) |r| try std.testing.expectEqual(Ss.strand, r.ss);
    for (residues[16..24]) |r| try std.testing.expectEqual(Ss.coil, r.ss);
}

test "an entry with no strands recorded is assigned only where geometry finds some" {
    // Two antiparallel extended stretches, recorded as helix.
    var residues: [16]structure.Residue = undefined;
    for (&residues, 0..) |*r, k| {
        const along: f32 = 3.3 * @as(f32, @floatFromInt(k % 8));
        const side: f32 = if (k % 2 == 0) 0.9 else -0.9;
        const y: f32 = if (k < 8) 0 else 4.8;
        r.* = .{ .seq = @intCast(k + 1), .kind = .protein, .trace = .{ along, y + side, 0 }, .guide = null, .ss = .helix };
    }
    var chains = [_]structure.Chain{
        .{ .asym = "A", .entity = 0, .ordinal = 0, .residues = residues[0..8] },
        .{ .asym = "B", .entity = 0, .ordinal = 1, .residues = residues[8..16] },
    };
    var s: structure.Structure = .{ .arena = std.heap.ArenaAllocator.init(std.testing.allocator), .chains = &chains };
    defer s.deinit();
    try std.testing.expect(try assignWhereStrands(std.testing.allocator, &s));
    try std.testing.expectEqual(Ss.strand, residues[3].ss);

    // Far apart, the stretches pair with nothing: the record stays.
    for (residues[8..]) |*r| r.trace[1] += 60;
    for (&residues) |*r| r.ss = .helix;
    try std.testing.expect(!try assignWhereStrands(std.testing.allocator, &s));
    for (residues) |r| try std.testing.expectEqual(Ss.helix, r.ss);
}
