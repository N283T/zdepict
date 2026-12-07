//! zmolsnap: still images of biomolecular structures.
//!
//! The pipeline is `structure.read` (mmCIF text to the drawing model),
//! `orient.principalView` (the view), `scene.build` (flat primitives with
//! their colours) and `svg.write` (the picture). `render` runs all four.

const std = @import("std");

pub const cif = @import("cif.zig");
pub const input = @import("input.zig");
pub const orient = @import("orient.zig");
pub const scene = @import("scene.zig");
pub const structure = @import("structure.zig");
pub const svg = @import("svg.zig");
pub const vec = @import("vec.zig");

pub const Options = struct {
    scene: scene.Options = .{},
    svg: svg.Options = .{},
};

pub const Summary = struct {
    chains: usize,
    residues: usize,
    hetero_atoms: usize,
    primitives: usize,
    style: scene.Style,
};

pub const RenderError = structure.ReadError || std.Io.Writer.Error;

/// Renders mmCIF text as SVG.
pub fn render(gpa: std.mem.Allocator, source: []const u8, w: *std.Io.Writer, options: Options) RenderError!Summary {
    var model = try structure.read(gpa, source);
    defer model.deinit();

    // The view is fitted to what gets drawn: trace atoms and hetero atoms.
    var points: std.ArrayList(vec.Vec3) = .empty;
    defer points.deinit(gpa);
    try points.ensureTotalCapacity(gpa, model.residueCount() + model.hetero.len);
    for (model.chains) |chain| {
        for (chain.residues) |residue| points.appendAssumeCapacity(residue.trace);
    }
    for (model.hetero) |atom| points.appendAssumeCapacity(atom.pos);
    const view = orient.principalView(points.items);

    var drawn = try scene.build(gpa, &model, view, options.scene);
    defer drawn.deinit(gpa);
    try svg.write(gpa, w, &drawn, options.svg);

    return .{
        .chains = model.chains.len,
        .residues = model.residueCount(),
        .hetero_atoms = model.hetero.len,
        .primitives = drawn.prims.len,
        .style = drawn.style,
    };
}

test {
    std.testing.refAllDecls(@This());
}

test "render writes a deterministic SVG" {
    const source =
        \\data_T
        \\loop_
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\C CA ALA A 1 0.0 0.0 0.0
        \\C CA ALA A 2 3.8 0.0 0.0
        \\C CA ALA A 3 7.0 2.0 0.5
        \\ZN ZN ZN B . 3.0 4.0 1.0
        \\
    ;
    var first: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer first.deinit();
    const summary = try render(std.testing.allocator, source, &first.writer, .{});
    try std.testing.expectEqual(@as(usize, 3), summary.residues);
    try std.testing.expectEqual(@as(usize, 1), summary.hetero_atoms);
    try std.testing.expect(std.mem.startsWith(u8, first.written(), "<svg "));
    try std.testing.expect(std.mem.endsWith(u8, first.written(), "</svg>\n"));
    try std.testing.expect(std.mem.indexOf(u8, first.written(), "<circle") != null);

    var second: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer second.deinit();
    _ = try render(std.testing.allocator, source, &second.writer, .{});
    try std.testing.expectEqualStrings(first.written(), second.written());
}
