//! Bonds inside hetero groups, inferred from distance.
//!
//! mmCIF entries do not list the bonds of a ligand; the chemical component
//! dictionary does, and zmolsnap does not read it. Two atoms of the same
//! hetero group are bonded when they are closer than 1.95 A, or 2.75 A when
//! either is heavier than fluorine (S, P, halogens, metals). This is a
//! drawing heuristic: it draws coordination to a metal as bonds and can miss
//! an unusually long bond.

const std = @import("std");
const structure = @import("structure.zig");
const style = @import("style.zig");
const vec = @import("vec.zig");

pub const Bond = struct { a: u32, b: u32 };

/// Returns bonds as index pairs into `atoms`. Only hetero atoms are bonded.
pub fn find(gpa: std.mem.Allocator, atoms: []const structure.Atom) std.mem.Allocator.Error![]Bond {
    var out: std.ArrayList(Bond) = .empty;
    errdefer out.deinit(gpa);
    var start: usize = 0;
    while (start < atoms.len) {
        var end = start + 1;
        while (end < atoms.len and atoms[end].group == atoms[start].group) end += 1;
        // Groups beyond a few hundred atoms are not ligands worth the
        // quadratic search (and do not occur as single residues).
        if (atoms[start].hetero and end - start <= 512) {
            for (start..end) |i| {
                for (i + 1..end) |j| {
                    const heavy = style.isMetalOrHeavy(atoms[i].element) or style.isMetalOrHeavy(atoms[j].element);
                    const limit: f32 = if (heavy) 2.75 else 1.95;
                    if (vec.distance(atoms[i].pos, atoms[j].pos) < limit) {
                        try out.append(gpa, .{ .a = @intCast(i), .b = @intCast(j) });
                    }
                }
            }
        }
        start = end;
    }
    return out.toOwnedSlice(gpa);
}

/// Whether `atoms[index]` is the only atom of its group, as an ion is.
pub fn isLone(atoms: []const structure.Atom, index: usize) bool {
    const group = atoms[index].group;
    if (index > 0 and atoms[index - 1].group == group) return false;
    if (index + 1 < atoms.len and atoms[index + 1].group == group) return false;
    return true;
}

test "find bonds within a hetero group only" {
    const atoms = [_]structure.Atom{
        .{ .pos = .{ 0, 0, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = true, .group = 1 },
        .{ .pos = .{ 1.5, 0, 0 }, .element = "O ".*, .chain = 0, .entity = 0, .hetero = true, .group = 1 },
        .{ .pos = .{ 1.5, 1.4, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = true, .group = 2 },
        .{ .pos = .{ 0, 1.4, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 3 },
    };
    const found = try find(std.testing.allocator, &atoms);
    defer std.testing.allocator.free(found);
    try std.testing.expectEqual(@as(usize, 1), found.len);
    try std.testing.expectEqual(@as(u32, 0), found[0].a);
    try std.testing.expectEqual(@as(u32, 1), found[0].b);
    try std.testing.expect(isLone(&atoms, 2));
    try std.testing.expect(!isLone(&atoms, 0));
}
