//! Laying one structure over another, when nobody has done it beforehand.
//!
//! The method is that of ChimeraX's matchmaker (Meng, Pettersen, Couch,
//! Huang and Ferrin, BMC Bioinformatics 2006, 7, 339), written anew and in
//! its plain form:
//!
//! - Each chain of the one is aligned by sequence with each of the other of
//!   its kind, protein or nucleic acid, and the pair that scores highest is
//!   the one superposed. Of the chains of one entity only the first is
//!   tried. The alignment is Needleman and Wunsch's with affine gaps, free
//!   at the ends and dearer within a helix or a strand; two amino acids score seven tenths of BLOSUM62 and three
//!   tenths of how their helices and strands agree, two nucleotides 5 when
//!   they are the same and -4 when not.
//! - The trace atoms (`CA`; `P` or `C4'`) of the residues aligned are
//!   superposed (`fit.superpose`). While a pair is more than 2 A apart the
//!   worst are let go, a tenth of all or half of those too far apart,
//!   whichever is fewer, and the rest are superposed anew: what moves
//!   between the two, a hinge or a loop, does not spoil the part that does
//!   not.
//!
//! It is for a picture. A superposition to be measured from, of a chosen
//! domain or by structure alone, is better made in a program for it, and
//! its coordinates drawn as they are.

const std = @import("std");
const fit = @import("fit.zig");
const structure = @import("structure.zig");
const vec = @import("vec.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;
const Chain = structure.Chain;
const Residue = structure.Residue;

/// How far apart two residues superposed may be, in Angstroms.
pub const cutoff = 2.0;
/// Fewer residues in common than this are no likeness.
pub const min_pairs = 10;

/// What came of it.
pub const Fit = struct {
    motion: fit.Motion = .{},
    /// The chains superposed, by their places in `Structure.chains`.
    fixed: usize,
    moving: usize,
    /// Pairs of residues aligned, and how many of them were superposed in
    /// the end.
    aligned: usize,
    kept: usize,
    /// Root mean square distance of those superposed, and of all aligned.
    rmsd: f32,
    rmsd_all: f32,
    /// The share of the aligned pairs that are the same residue.
    identity: f32,
};

const amino = "ARNDCQEGHILKMFPSTWYV";
const names = [_][]const u8{ "ALA", "ARG", "ASN", "ASP", "CYS", "GLN", "GLU", "GLY", "HIS", "ILE", "LEU", "LYS", "MET", "PHE", "PRO", "SER", "THR", "TRP", "TYR", "VAL" };
/// Components that stand for one of those.
const stand_ins = [_]struct { []const u8, u8 }{
    .{ "MSE", 'M' }, .{ "SEC", 'C' }, .{ "SEP", 'S' }, .{ "TPO", 'T' }, .{ "PTR", 'Y' }, .{ "HYP", 'P' }, .{ "MLY", 'K' }, .{ "CSO", 'C' }, .{ "HSD", 'H' }, .{ "HSE", 'H' }, .{ "HID", 'H' }, .{ "HIE", 'H' }, .{ "HIP", 'H' }, .{ "CYX", 'C' },
};
const bases = [_]struct { []const u8, u8 }{
    .{ "A", 'A' }, .{ "C", 'C' }, .{ "G", 'G' }, .{ "U", 'U' }, .{ "DA", 'A' }, .{ "DC", 'C' }, .{ "DG", 'G' }, .{ "DT", 'U' }, .{ "DU", 'U' }, .{ "PSU", 'U' }, .{ "5MU", 'U' }, .{ "OMG", 'G' }, .{ "OMC", 'C' }, .{ "OMU", 'U' }, .{ "A2M", 'A' }, .{ "5MC", 'C' }, .{ "2MG", 'G' }, .{ "7MG", 'G' },
};

/// BLOSUM62, in the order of `amino`.
const blosum62 = [20][20]i8{
    .{ 4, -1, -2, -2, 0, -1, -1, 0, -2, -1, -1, -1, -1, -2, -1, 1, 0, -3, -2, 0 },
    .{ -1, 5, 0, -2, -3, 1, 0, -2, 0, -3, -2, 2, -1, -3, -2, -1, -1, -3, -2, -3 },
    .{ -2, 0, 6, 1, -3, 0, 0, 0, 1, -3, -3, 0, -2, -3, -2, 1, 0, -4, -2, -3 },
    .{ -2, -2, 1, 6, -3, 0, 2, -1, -1, -3, -4, -1, -3, -3, -1, 0, -1, -4, -3, -3 },
    .{ 0, -3, -3, -3, 9, -3, -4, -3, -3, -1, -1, -3, -1, -2, -3, -1, -1, -2, -2, -1 },
    .{ -1, 1, 0, 0, -3, 5, 2, -2, 0, -3, -2, 1, 0, -3, -1, 0, -1, -2, -1, -2 },
    .{ -1, 0, 0, 2, -4, 2, 5, -2, 0, -3, -3, 1, -2, -3, -1, 0, -1, -3, -2, -2 },
    .{ 0, -2, 0, -1, -3, -2, -2, 6, -2, -4, -4, -2, -3, -3, -2, 0, -2, -2, -3, -3 },
    .{ -2, 0, 1, -1, -3, 0, 0, -2, 8, -3, -3, -1, -2, -1, -2, -1, -2, -2, 2, -3 },
    .{ -1, -3, -3, -3, -1, -3, -3, -4, -3, 4, 2, -3, 1, 0, -3, -2, -1, -3, -1, 3 },
    .{ -1, -2, -3, -4, -1, -2, -3, -4, -3, 2, 4, -2, 2, 0, -3, -2, -1, -2, -1, 1 },
    .{ -1, 2, 0, -1, -3, 1, 1, -2, -1, -3, -2, 5, -1, -3, -1, 0, -1, -3, -2, -2 },
    .{ -1, -1, -2, -3, -1, 0, -2, -3, -2, 1, 2, -1, 5, 0, -2, -1, -1, -1, -1, 1 },
    .{ -2, -3, -3, -3, -2, -3, -3, -3, -1, 0, 0, -3, 0, 6, -4, -2, -2, 1, 3, -1 },
    .{ -1, -2, -2, -1, -3, -1, -1, -2, -2, -3, -3, -1, -2, -4, 7, -1, -1, -4, -3, -2 },
    .{ 1, -1, 1, 0, -1, 0, 0, 0, -1, -2, -2, 0, -1, -2, -1, 4, 1, -3, -2, -2 },
    .{ 0, -1, 0, -1, -1, -1, -1, -2, -2, -1, -1, -1, -1, -2, -1, 1, 5, -2, -2, 0 },
    .{ -3, -3, -4, -4, -2, -2, -3, -2, -2, -3, -2, -3, -1, 1, -4, -3, -2, 11, 2, -3 },
    .{ -2, -2, -2, -3, -2, -1, -2, -3, 2, -1, -1, -2, -1, 3, -3, -2, -2, 2, 7, -1 },
    .{ 0, -3, -3, -3, -1, -2, -2, -3, -3, 3, 1, -2, 1, -1, -2, -2, 0, -3, -1, 4 },
};

/// The code of a residue that is neither an amino acid of `amino`, whose
/// code is its place there, nor a base, whose code is its letter.
const unknown = 255;

fn codeOf(r: Residue) u8 {
    if (r.kind == .nucleic) {
        inline for (bases) |base| if (r.comp_key == comptime structure.nameKey(base[0])) return base[1];
        return unknown;
    }
    inline for (names, 0..) |name, i| {
        if (r.comp_key == comptime structure.nameKey(name)) return i;
    }
    inline for (stand_ins) |one| {
        if (r.comp_key == comptime structure.nameKey(one[0])) return comptime std.mem.indexOfScalar(u8, amino, one[1]).?;
    }
    return unknown;
}

/// How two places agree by secondary structure.
fn agreement(a: structure.SecondaryStructure, b: structure.SecondaryStructure) f32 {
    if (a == b) return if (a == .coil) 4 else 6;
    return if (a == .coil or b == .coil) -6 else -9;
}

const Sequence = struct {
    codes: []u8,
    residues: []const Residue,
    nucleic: bool,

    fn of(arena: Allocator, chain: Chain) Allocator.Error!Sequence {
        const codes = try arena.alloc(u8, chain.residues.len);
        var count: usize = 0;
        for (chain.residues, codes) |r, *code| {
            code.* = codeOf(r);
            if (r.kind == .nucleic) count += 1;
        }
        return .{ .codes = codes, .residues = chain.residues, .nucleic = count * 2 > chain.residues.len };
    }
};

fn scoreOf(a: *const Sequence, i: usize, b: *const Sequence, j: usize) f32 {
    const x = a.codes[i];
    const y = b.codes[j];
    if (a.nucleic) return if (x == unknown or y == unknown) -1 else if (x == y) 5 else -4;
    const alike: f32 = if (x >= 20 or y >= 20) -1 else @floatFromInt(blosum62[x][y]);
    return 0.7 * alike + 0.3 * agreement(a.residues[i].ss, b.residues[j].ss);
}

/// What a gap costs: to open between two residues of one helix or of one
/// strand, to open anywhere else, and for each residue after its first.
const gap_open_inside = 18.0;
const gap_open = 6.0;
const gap_extend = 1.0;
const gap_open_nucleic = 12.0;

/// What it costs to open a gap in `s` before its residue `at`.
fn opening(s: *const Sequence, at: usize) f32 {
    if (s.nucleic) return gap_open_nucleic;
    if (at == 0 or at >= s.residues.len) return gap_open;
    const ss = s.residues[at].ss;
    return if (ss != .coil and ss == s.residues[at - 1].ss) gap_open_inside else gap_open;
}

/// Where a cell of the alignment came from, for each of its three states.
const Step = packed struct(u8) {
    /// Into a pair: from a pair, a gap in b or a gap in a.
    pair: u2 = 0,
    /// Into a gap: whether it goes on from a gap.
    skip_a: bool = false,
    skip_b: bool = false,
    _: u4 = 0,
};

/// The score of the best alignment of `a` and `b`; with `pairs`, the
/// pairs of residues aligned, from the last to the first.
fn align2(arena: Allocator, a: *const Sequence, b: *const Sequence, pairs: ?*std.ArrayList([2]u32)) Allocator.Error!f32 {
    const n = a.codes.len;
    const m = b.codes.len;
    if (n == 0 or m == 0) return 0;
    const low = -1e9;
    // The scores of a row: of alignments that end in a pair, in a residue
    // of `a` alone, and in one of `b` alone.
    const in_pair = try arena.alloc(f32, m + 1);
    const in_a = try arena.alloc(f32, m + 1);
    const in_b = try arena.alloc(f32, m + 1);
    const steps: []Step = if (pairs != null) try arena.alloc(Step, (n + 1) * (m + 1)) else &.{};
    @memset(steps, .{});
    // Gaps at the ends cost nothing.
    @memset(in_pair, 0);
    @memset(in_a, low);
    @memset(in_b, low);
    // What a gap in `b` costs to open, by the residue it comes before.
    const into_b = try arena.alloc(f32, m + 1);
    for (into_b, 0..) |*cost, j| cost.* = opening(b, j);
    var best: f32 = 0;
    var best_at: [2]usize = .{ 0, 0 };
    for (1..n + 1) |i| {
        const into_a = opening(a, i);
        var diagonal: [3]f32 = .{ in_pair[0], in_a[0], in_b[0] };
        in_pair[0] = 0;
        for (1..m + 1) |j| {
            const above: [3]f32 = .{ in_pair[j], in_a[j], in_b[j] };
            var step: Step = .{};
            var from = diagonal[0];
            if (diagonal[1] > from) {
                from = diagonal[1];
                step.pair = 1;
            }
            if (diagonal[2] > from) {
                from = diagonal[2];
                step.pair = 2;
            }
            in_pair[j] = from + scoreOf(a, i - 1, b, j - 1);
            const open_a = above[0] - into_b[j];
            const on_a = above[1] - gap_extend;
            in_a[j] = @max(open_a, on_a);
            step.skip_a = on_a > open_a;
            const open_b = in_pair[j - 1] - into_a;
            const on_b = in_b[j - 1] - gap_extend;
            in_b[j] = @max(open_b, on_b);
            step.skip_b = on_b > open_b;
            if (steps.len > 0) steps[i * (m + 1) + j] = step;
            diagonal = above;
            if ((i == n or j == m) and in_pair[j] > best) {
                best = in_pair[j];
                best_at = .{ i, j };
            }
        }
    }
    const out = pairs orelse return best;
    var i, var j = best_at;
    var state: u2 = 0;
    while (i > 0 and j > 0) {
        const step = steps[i * (m + 1) + j];
        switch (state) {
            0 => {
                try out.append(arena, .{ @intCast(i - 1), @intCast(j - 1) });
                state = step.pair;
                i -= 1;
                j -= 1;
            },
            1 => {
                state = if (step.skip_a) 1 else 0;
                i -= 1;
            },
            else => {
                state = if (step.skip_b) 2 else 0;
                j -= 1;
            },
        }
    }
    return best;
}

fn rmsdOf(motion: fit.Motion, reference: []const Vec3, mobile: []const Vec3) f32 {
    var sum: f64 = 0;
    for (reference, mobile) |r, p| {
        const d = vec.distance(motion.apply(p), r);
        sum += d * d;
    }
    return @floatCast(@sqrt(sum / @as(f64, @floatFromInt(@max(reference.len, 1)))));
}

/// Whether an earlier chain of `chains` is of the same entity.
fn seenBefore(chains: []const Chain, index: usize) bool {
    for (chains[0..index]) |earlier| {
        if (earlier.entity == chains[index].entity) return true;
    }
    return false;
}

/// The motion that lays `moving` over `fixed`, or `null` where no two of
/// their chains are alike. Their helices and strands are to be known.
pub fn onto(gpa: Allocator, fixed: *const structure.Structure, moving: *const structure.Structure) Allocator.Error!?Fit {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const ours = try arena.alloc(Sequence, fixed.chains.len);
    for (ours, fixed.chains) |*one, chain| one.* = try .of(arena, chain);
    const theirs = try arena.alloc(Sequence, moving.chains.len);
    for (theirs, moving.chains) |*one, chain| one.* = try .of(arena, chain);

    var best: f32 = 0;
    var chosen: ?[2]usize = null;
    {
        var rows: std.heap.ArenaAllocator = .init(gpa);
        defer rows.deinit();
        for (ours, 0..) |*a, i| {
            if (seenBefore(fixed.chains, i)) continue;
            for (theirs, 0..) |*b, j| {
                if (a.nucleic != b.nucleic or seenBefore(moving.chains, j)) continue;
                _ = rows.reset(.retain_capacity);
                const score = try align2(rows.allocator(), a, b, null);
                if (score > best) {
                    best = score;
                    chosen = .{ i, j };
                }
            }
        }
    }
    const at = chosen orelse return null;
    const a = &ours[at[0]];
    const b = &theirs[at[1]];
    var pairs: std.ArrayList([2]u32) = .empty;
    _ = try align2(arena, a, b, &pairs);
    const count = pairs.items.len;
    if (count < min_pairs) return null;
    const reference = try arena.alloc(Vec3, count);
    const mobile = try arena.alloc(Vec3, count);
    var same: usize = 0;
    for (pairs.items, reference, mobile) |pair, *r, *p| {
        r.* = a.residues[pair[0]].trace;
        p.* = b.residues[pair[1]].trace;
        if (a.codes[pair[0]] != unknown and a.codes[pair[0]] == b.codes[pair[1]]) same += 1;
    }
    const all_reference = try arena.dupe(Vec3, reference);
    const all_mobile = try arena.dupe(Vec3, mobile);

    var kept = count;
    var motion = fit.superpose(reference, mobile);
    const Far = struct { distance: f32, index: usize };
    const far = try arena.alloc(Far, count);
    while (kept > min_pairs) {
        var too_far: usize = 0;
        for (far[0..kept], reference[0..kept], mobile[0..kept], 0..) |*one, r, p, i| {
            one.* = .{ .distance = vec.distance(motion.apply(p), r), .index = i };
            if (one.distance > cutoff) too_far += 1;
        }
        if (too_far == 0) break;
        const drop = @min(@max(1, @min(kept / 10, too_far / 2)), kept - min_pairs);
        std.mem.sort(Far, far[0..kept], {}, struct {
            fn less(_: void, x: Far, y: Far) bool {
                return x.distance > y.distance;
            }
        }.less);
        // From the last place down, so that what is moved in stays.
        std.mem.sort(Far, far[0..drop], {}, struct {
            fn less(_: void, x: Far, y: Far) bool {
                return x.index > y.index;
            }
        }.less);
        for (far[0..drop]) |one| {
            kept -= 1;
            reference[one.index] = reference[kept];
            mobile[one.index] = mobile[kept];
        }
        motion = fit.superpose(reference[0..kept], mobile[0..kept]);
    }
    return .{
        .motion = motion,
        .fixed = at[0],
        .moving = at[1],
        .aligned = count,
        .kept = kept,
        .rmsd = rmsdOf(motion, reference[0..kept], mobile[0..kept]),
        .rmsd_all = rmsdOf(motion, all_reference, all_mobile),
        .identity = @as(f32, @floatFromInt(same)) / @as(f32, @floatFromInt(count)),
    };
}

/// A helix of `sequence`, its residues numbered from 1.
fn helixOf(gpa: Allocator, sequence: []const u8, skip: usize) Allocator.Error![]Residue {
    const out = try gpa.alloc(Residue, sequence.len - skip);
    for (out, sequence[skip..], skip..) |*r, letter, k| {
        const t: f32 = @floatFromInt(k);
        const at = std.mem.indexOfScalar(u8, amino, letter).?;
        r.* = .{
            .seq = @intCast(k + 1),
            .kind = .protein,
            .trace = .{ 2.3 * @cos(t * 1.745), 2.3 * @sin(t * 1.745), 1.5 * t + 0.02 * t * t },
            .guide = null,
            .comp_key = structure.nameKey(names[at]),
        };
    }
    return out;
}

test "a chain is laid over its like, whatever is missing or bent" {
    const gpa = std.testing.allocator;
    const sequence = "MKTAYIAKQRQISFVKSHFSRQLEERLGLIEVQ";
    const fixed_residues = try helixOf(gpa, sequence, 0);
    defer gpa.free(fixed_residues);
    const moving_residues = try helixOf(gpa, sequence, 4);
    defer gpa.free(moving_residues);
    // Elsewhere, turned a quarter, and its tail bent away.
    const away: fit.Motion = .{ .rotation = .{ .{ 0, -1, 0 }, .{ 1, 0, 0 }, .{ 0, 0, 1 } }, .to = .{ 30, -12, 7 } };
    for (moving_residues) |*r| r.trace = away.apply(r.trace);
    for (moving_residues[moving_residues.len - 4 ..]) |*r| r.trace[0] += 15;
    const decoy = try helixOf(gpa, "GGGGPPPPGGGGPPPPGGGG", 0);
    defer gpa.free(decoy);
    var fixed_chains = [_]Chain{ .{ .asym = "A", .entity = 0, .ordinal = 0, .residues = decoy }, .{ .asym = "B", .entity = 1, .ordinal = 1, .residues = fixed_residues } };
    var moving_chains = [_]Chain{.{ .asym = "A", .entity = 0, .ordinal = 0, .residues = moving_residues }};
    const fixed: structure.Structure = .{ .arena = .init(gpa), .chains = &fixed_chains };
    const moving: structure.Structure = .{ .arena = .init(gpa), .chains = &moving_chains };
    const found = (try onto(gpa, &fixed, &moving)).?;
    try std.testing.expectEqual(@as(usize, 1), found.fixed);
    try std.testing.expectEqual(sequence.len - 4, found.aligned);
    try std.testing.expectEqual(sequence.len - 8, found.kept);
    try std.testing.expectApproxEqAbs(@as(f32, 0), found.rmsd, 1e-3);
    try std.testing.expect(found.rmsd_all > 3);
    try std.testing.expectApproxEqAbs(@as(f32, 1), found.identity, 1e-6);
    const back = found.motion.apply(moving_residues[0].trace);
    for (0..3) |k| try std.testing.expectApproxEqAbs(fixed_residues[4].trace[k], back[k], 1e-3);
}

test "chains with nothing in common are left where they are" {
    const gpa = std.testing.allocator;
    const short = try helixOf(gpa, "MKTAY", 0);
    defer gpa.free(short);
    var chains = [_]Chain{.{ .asym = "A", .entity = 0, .ordinal = 0, .residues = short }};
    const s: structure.Structure = .{ .arena = .init(gpa), .chains = &chains };
    try std.testing.expectEqual(@as(?Fit, null), try onto(gpa, &s, &s));
}
