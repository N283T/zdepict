//! A molecule written as SMILES, given coordinates by zchem and handed on
//! as the text of a molfile, which is read as any other (`small.zig`).

const std = @import("std");
const zchem = @import("zchem");

const Allocator = std.mem.Allocator;

/// How the atoms are placed.
pub const Layout = enum {
    /// One conformer: distance geometry with ETKDG's torsions, then MMFF94
    /// or, for a molecule it has no types for, UFF.
    conformer,
    /// Flat, as on paper.
    flat,
};

/// What an input that is a molecule and not a file starts with.
const prefixes = [_]struct { []const u8, Layout }{
    .{ "smiles:", .conformer },
    .{ "smiles2d:", .flat },
};

pub const Written = struct {
    layout: Layout,
    smiles: []const u8,
    /// What follows the SMILES after a space; "" for none.
    name: []const u8,
};

/// Reads `smiles:CCO ethanol`; `null` for a path.
pub fn written(input: []const u8) ?Written {
    for (prefixes) |prefix| {
        if (!std.ascii.startsWithIgnoreCase(input, prefix[0])) continue;
        const rest = std.mem.trim(u8, input[prefix[0].len..], " \t\r\n");
        const end = std.mem.indexOfAny(u8, rest, " \t\r\n") orelse rest.len;
        return .{ .layout = prefix[1], .smiles = rest[0..end], .name = std.mem.trim(u8, rest[end..], " \t\r\n") };
    }
    return null;
}

/// The name of its picture: the one given, else the SMILES, with `_` for
/// what a file name had better not hold.
pub fn fileName(buffer: *[64]u8, one: Written) []const u8 {
    const from = if (one.name.len > 0) one.name else one.smiles;
    const n = @min(from.len, buffer.len);
    for (buffer[0..n], from[0..n]) |*out, c| out.* = if (std.ascii.isAlphanumeric(c) or c == '-') c else '_';
    return buffer[0..n];
}

/// The most atoms, hydrogens not counted, that are given a conformer: the
/// time taken grows with the cube of the size.
pub const max_atoms = 200;

pub const Error = Allocator.Error || error{
    /// Not a SMILES, or not a molecule: `Trouble` says why.
    InvalidSmiles,
    /// No conformer with the stereo written was found.
    NoConformer,
    TooManyAtoms,
};

/// Why a SMILES was refused.
pub const Trouble = struct {
    message: []const u8 = "",
    /// The character it is about, from 1, where there is one.
    at: ?usize = null,
    /// The atom it is about, from 1.
    atom: ?usize = null,

    pub fn write(self: Trouble, w: *std.Io.Writer, err: Error) std.Io.Writer.Error!void {
        switch (err) {
            error.NoConformer => try w.writeAll("no 3D shape was found for it; smiles2d: draws it flat"),
            error.TooManyAtoms => try w.print("it has more than {d} atoms, too many to find a 3D shape for; smiles2d: draws it flat", .{max_atoms}),
            error.OutOfMemory => try w.writeAll("out of memory"),
            error.InvalidSmiles => {
                try w.writeAll(if (self.message.len > 0) self.message else "not a SMILES");
                if (self.at) |at| try w.print(" (character {d})", .{at}) else if (self.atom) |atom| try w.print(" (atom {d})", .{atom});
            },
        }
    }
};

/// The molfile of a molecule: the caller's, from `gpa`.
pub fn molfile(gpa: Allocator, one: Written, trouble: *Trouble) Error![]u8 {
    var why: zchem.Diagnostic = .{};
    if (one.smiles.len == 0) {
        trouble.* = .{ .message = "there is no SMILES after the colon" };
        return error.InvalidSmiles;
    }
    var mol = zchem.parseSmiles(gpa, one.smiles, .{ .cx_extensions = false, .diagnostic = &why }) catch |err| {
        if (err == error.OutOfMemory) return error.OutOfMemory;
        trouble.* = .{
            .message = why.message,
            .at = if (why.pos) |at| at + 1 else null,
            .atom = if (why.atom) |atom| @as(usize, atom) + 1 else null,
        };
        return error.InvalidSmiles;
    };
    defer mol.deinit();
    if (mol.numAtoms() == 0) {
        trouble.* = .{ .message = "it has no atoms" };
        return error.InvalidSmiles;
    }
    switch (one.layout) {
        .flat => {
            _ = try zchem.compute2DCoords(gpa, &mol, .{});
            return text(gpa, &mol, one.name, trouble);
        },
        .conformer => {
            if (mol.numAtoms() > max_atoms) return error.TooManyAtoms;
            var placed = try embed(gpa, &mol, .mmff94) orelse (try embed(gpa, &mol, .uff)).?;
            defer placed.deinit();
            return text(gpa, &placed, one.name, trouble);
        },
    }
}

/// One conformer, always the same of one molecule; `null` where `field`
/// is MMFF94 and did not optimize it.
fn embed(gpa: Allocator, mol: *const zchem.Mol, field: zchem.embed.ForceFieldKind) Error!?zchem.Mol {
    var happened: zchem.embed.Diagnostic = .{};
    var placed = zchem.embed.embed(gpa, mol, .{ .torsions = .etkdg_v3, .force_field = field, .diagnostic = &happened }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.EmbedFailed => return error.NoConformer,
    };
    if (field == .mmff94 and !happened.optimized) {
        placed.deinit();
        return null;
    }
    return placed;
}

fn text(gpa: Allocator, mol: *zchem.Mol, name: []const u8, trouble: *Trouble) Error![]u8 {
    return zchem.writeMolfile(gpa, mol, .{ .name = name }) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => {
            trouble.* = .{ .message = "it has something a molfile cannot hold" };
            return error.InvalidSmiles;
        },
    };
}

test "an input is a molecule by its prefix" {
    try std.testing.expectEqual(@as(?Written, null), written("CCO"));
    try std.testing.expectEqual(@as(?Written, null), written("smiles.mol"));
    const ethanol = written("smiles:CCO  ethyl alcohol ").?;
    try std.testing.expectEqualStrings("CCO", ethanol.smiles);
    try std.testing.expectEqualStrings("ethyl alcohol", ethanol.name);
    try std.testing.expectEqual(Layout.flat, written("SMILES2D:C/C=C/C").?.layout);
    var buffer: [64]u8 = undefined;
    try std.testing.expectEqualStrings("ethyl_alcohol", fileName(&buffer, ethanol));
    try std.testing.expectEqualStrings("C_C_C_C", fileName(&buffer, written("smiles:C/C=C/C").?));
}

test "a molecule is given coordinates, the same each time" {
    const gpa = std.testing.allocator;
    var trouble: Trouble = .{};
    const one = try molfile(gpa, written("smiles:C[C@H](N)C(=O)O alanine").?, &trouble);
    defer gpa.free(one);
    const again = try molfile(gpa, written("smiles:C[C@H](N)C(=O)O alanine").?, &trouble);
    defer gpa.free(again);
    try std.testing.expectEqualStrings(one, again);
    try std.testing.expect(std.mem.startsWith(u8, one, "alanine"));
    // Six heavy atoms and seven hydrogens.
    try std.testing.expect(std.mem.indexOf(u8, one, " 13 12 ") != null);
}

test "what is no molecule is refused with the reason" {
    const gpa = std.testing.allocator;
    for ([_][]const u8{ "smiles:", "smiles:C1CC", "smiles:C(C)(C)(C)(C)C", "smiles:hello" }) |bad| {
        var trouble: Trouble = .{};
        try std.testing.expectError(error.InvalidSmiles, molfile(gpa, written(bad).?, &trouble));
        try std.testing.expect(trouble.message.len > 0);
    }
}
