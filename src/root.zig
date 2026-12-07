//! zmolsnap: still images of biomolecular structures.
//!
//! `structure.read` turns mmCIF text into the drawing model and
//! `orient.principalView` picks the view. From there the two painters part:
//! the vector one builds flat primitives (`scene`) and writes SVG (`svg`);
//! the raster one draws solid bodies (`solid`) into a depth buffer
//! (`raster`), lights and inks it (`paint`) and writes PNG (`png`).
//! `render` runs either path.

const std = @import("std");

pub const bonds = @import("bonds.zig");
pub const cif = @import("cif.zig");
pub const input = @import("input.zig");
pub const orient = @import("orient.zig");
pub const paint = @import("paint.zig");
pub const png = @import("png.zig");
pub const quantize = @import("quantize.zig");
pub const raster = @import("raster.zig");
pub const ribbon = @import("ribbon.zig");
pub const scene = @import("scene.zig");
pub const secondary = @import("secondary.zig");
pub const solid = @import("solid.zig");
pub const structure = @import("structure.zig");
pub const style = @import("style.zig");
pub const svg = @import("svg.zig");
pub const vec = @import("vec.zig");

pub const Format = enum { svg, png };

pub const Options = struct {
    format: Format = .png,
    draw: style.Options = .{},
    /// Assign secondary structure from geometry even when the entry
    /// records it.
    reassign_ss: bool = false,
    /// Biological assembly to draw, or `null` for the deposited coordinates.
    assembly: ?[]const u8 = null,
    width: u32 = 800,
    height: u32 = 600,
    /// Empty margin on every side, in pixels.
    margin: f32 = 20,
    /// `null` leaves the background transparent.
    background: ?style.Rgb = null,
    // The rest applies to PNG only.
    /// Outline width in pixels; 0 draws no ink.
    outline: f32 = 1.4,
    shadow: bool = true,
    fog: f32 = 0.30,
    supersample: u32 = 3,
    /// Palette size of the PNG, 2 to 256, or 0 for full colour.
    colors: u32 = 256,
};

pub const Summary = struct {
    chains: usize,
    residues: usize,
    atoms: usize,
    hetero_atoms: usize,
    style: style.Style,
    look: style.Look,
    assigned_ss: bool,
};

pub const RenderError = structure.ReadError || std.Io.Writer.Error;

/// Renders mmCIF text as an image in `options.format`.
pub fn render(gpa: std.mem.Allocator, source: []const u8, w: *std.Io.Writer, options: Options) RenderError!Summary {
    var model = try structure.read(gpa, source, .{ .assembly = options.assembly });
    defer model.deinit();
    const assigned = !model.recorded_ss or options.reassign_ss;
    if (assigned) try secondary.assign(gpa, &model);

    // The view is fitted to the backbone and the ligands, which is what
    // gives a structure its shape; side chains do not change it.
    var points: std.ArrayList(vec.Vec3) = .empty;
    defer points.deinit(gpa);
    try points.ensureTotalCapacity(gpa, model.residueCount() + model.hetero_count);
    for (model.chains) |chain| {
        for (chain.residues) |residue| points.appendAssumeCapacity(residue.trace);
    }
    for (model.atoms) |atom| {
        if (atom.hetero) points.appendAssumeCapacity(atom.pos);
    }
    const view = orient.principalView(points.items);

    var summary: Summary = .{
        .chains = model.chains.len,
        .residues = model.residueCount(),
        .atoms = model.atoms.len,
        .hetero_atoms = model.hetero_count,
        .style = .auto,
        .look = .auto,
        .assigned_ss = assigned,
    };

    switch (options.format) {
        .svg => {
            var drawn = try scene.build(gpa, &model, view, options.draw);
            defer drawn.deinit(gpa);
            try svg.write(gpa, w, &drawn, .{
                .width = options.width,
                .height = options.height,
                .margin = options.margin,
                .background = options.background,
            });
            summary.style = drawn.style;
        },
        .png => {
            const ss = std.math.clamp(options.supersample, 1, 4);
            var target = try raster.Target.init(gpa, options.width * ss, options.height * ss);
            defer target.deinit(gpa);
            const chosen = solid.resolveStyle(&model, options.draw.style);
            const box = solid.extent(&model, view, chosen, options.draw.ligands);
            // Leave room for the outline and the drop shadow.
            const shadow_room: f32 = if (options.shadow) 0.02 * @as(f32, @floatFromInt(options.width)) else 0;
            const margin = (options.margin + options.outline + shadow_room) * @as(f32, @floatFromInt(ss));
            target.fit(box.min, box.max, margin);

            var draw_options = options.draw;
            draw_options.style = chosen;
            _ = try solid.draw(gpa, &target, &model, view, draw_options);

            const look: style.Look = switch (options.draw.look) {
                .auto => if (chosen == .cartoon) .toon else .flat,
                else => |given| given,
            };
            const pixels = try paint.finish(gpa, &target, .{
                .look = look,
                .supersample = ss,
                .outline = options.outline,
                .background = options.background,
                .shadow = options.shadow,
                .fog = options.fog,
            });
            defer gpa.free(pixels);
            if (options.colors == 0) {
                try png.write(gpa, w, options.width, options.height, pixels);
            } else {
                var reduced = try quantize.reduce(gpa, pixels, std.math.clamp(options.colors, 2, 256));
                defer reduced.deinit(gpa);
                try png.writeIndexed(gpa, w, options.width, options.height, reduced.indices, reduced.palette);
            }
            summary.style = chosen;
            summary.look = look;
        },
    }
    return summary;
}

test {
    std.testing.refAllDecls(@This());
}

const tiny =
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

test "render writes a deterministic SVG" {
    var first: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer first.deinit();
    const summary = try render(std.testing.allocator, tiny, &first.writer, .{ .format = .svg });
    try std.testing.expectEqual(@as(usize, 3), summary.residues);
    try std.testing.expectEqual(@as(usize, 1), summary.hetero_atoms);
    try std.testing.expect(summary.assigned_ss);
    try std.testing.expect(std.mem.startsWith(u8, first.written(), "<svg "));
    try std.testing.expect(std.mem.endsWith(u8, first.written(), "</svg>\n"));
    try std.testing.expect(std.mem.indexOf(u8, first.written(), "<circle") != null);

    var second: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer second.deinit();
    _ = try render(std.testing.allocator, tiny, &second.writer, .{ .format = .svg });
    try std.testing.expectEqualStrings(first.written(), second.written());
}

test "render writes a deterministic PNG in every style and look" {
    const gpa = std.testing.allocator;
    for (std.enums.values(style.Style)) |chosen| {
        for (std.enums.values(style.Look)) |look| {
            var first: std.Io.Writer.Allocating = .init(gpa);
            defer first.deinit();
            const options: Options = .{
                .format = .png,
                .width = 64,
                .height = 48,
                .supersample = 2,
                .colors = if (look == .soft) 0 else 64,
                .draw = .{ .style = chosen, .look = look },
            };
            _ = try render(gpa, tiny, &first.writer, options);
            try std.testing.expectEqualStrings("\x89PNG", first.written()[0..4]);
            var second: std.Io.Writer.Allocating = .init(gpa);
            defer second.deinit();
            _ = try render(gpa, tiny, &second.writer, options);
            try std.testing.expectEqualSlices(u8, first.written(), second.written());
        }
    }
}
