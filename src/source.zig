//! What an input given to the program holds: a file, or a molecule
//! written in its place (`smiles:CCO`, `dna:GATTACA`, see `molecule.zig`).

const std = @import("std");
const zdepict = @import("zdepict");
const molecule = @import("molecule.zig");
const console = @import("console.zig");

const Allocator = std.mem.Allocator;

/// The bytes as they are on disk, or the molecule's molfile. The caller's,
/// from `gpa`. A molecule that cannot be made is told of here, as only
/// here is it known why, and is `error.Reported`.
pub fn raw(gpa: Allocator, io: std.Io, input: []const u8) ![]u8 {
    if (molecule.written(input)) |one| return make(gpa, io, one);
    return std.Io.Dir.cwd().readFileAlloc(io, input, gpa, .limited(zdepict.input.max_bytes));
}

/// The text, decompressed.
pub fn text(gpa: Allocator, io: std.Io, input: []const u8) ![]u8 {
    if (molecule.written(input)) |one| return make(gpa, io, one);
    return zdepict.input.readFile(gpa, io, input);
}

fn make(gpa: Allocator, io: std.Io, one: molecule.Written) ![]u8 {
    var trouble: molecule.Trouble = .{};
    return molecule.molfile(gpa, one, &trouble) catch |err| {
        var buffer: [1024]u8 = undefined;
        var line: std.Io.Writer = .fixed(&buffer);
        // What does not fit is left off.
        if (one.smiles.len == 0) line.writeAll("zdepict: ") catch {} else line.print("zdepict: cannot make {s} of {s}: ", .{ if (one.layout == .dna) "DNA" else "a molecule", one.smiles[0..@min(one.smiles.len, 500)] }) catch {};
        trouble.write(&line, err) catch {};
        line.writeByte('\n') catch {};
        console.err(io, line.buffered());
        return error.Reported;
    };
}
