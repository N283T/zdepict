//! The self-contained HTML viewer: one file holding the page, the
//! WebAssembly build of zdepict and, optionally, a structure to show.

const std = @import("std");
const style = @import("zdepict").style;

const template = @embedFile("viewer/viewer.html");
const wasm = @embedFile("viewer.wasm");

pub const Initial = struct {
    /// Name shown for the embedded file.
    name: []const u8 = "",
    style: []const u8 = "",
    look: []const u8 = "",
    color: []const u8 = "",
    palette: []const u8 = "",
    ligands: []const u8 = "",
    links: []const u8 = "",
    helix: []const u8 = "",
    nucleic: []const u8 = "",
    chain_ids: []const u8 = "",
    /// A; 0 for no pocket.
    pocket: f32 = 0,
    sticks: []const u8 = "",
    /// The look's own when `null`.
    outline: ?f32 = null,
    fog: f32 = 0.30,
    shade: f32 = 1,
    tint: f32 = 0.45,
    detail: f32 = 1,
    contrast: f32 = 1,
    gloss: f32 = 1,
    fill: f32 = 1,
    /// Opacity of the surface; opaque when `null`.
    see_through: ?f32 = null,
    /// A style's name, or empty.
    within: []const u8 = "",
    ligands_over: bool = false,
    /// 0xRRGGBB.
    glass: ?u32 = null,
    /// With `see_through`: how far the glass is shaded, 0 to 1.
    glass_shade: f32 = 1,
    /// With `see_through`: how far the glass clears face-on and brightens
    /// edge-on, 0 to 1.
    glass_rim: f32 = 0,
    /// 0xRRGGBB: the colour of the glass's outline.
    glass_ink: ?u32 = null,
    /// 0xRRGGBB: the colour the glass turns to at its edge.
    glass_rim_color: ?u32 = null,
    /// Stand the longest extent up the picture.
    upright: bool = false,
    /// Draw the water.
    waters: bool = false,
    /// How smooth the surface is, 0.5 to 6.
    surface_smooth: f32 = 1,
    /// With `see_through`: a selection drawn over the glass, or empty.
    over: []const u8 = "",
    /// 0xRRGGBB: one colour for what `over` draws.
    over_color: ?u32 = null,
    /// Multiplies the radius of what `over` draws.
    over_scale: f32 = 1,
    /// With `see_through`: chains whose surface stays opaque.
    solid: []const []const u8 = &.{},
    paints: []const style.Paint = &.{},
    /// Residues drawn in a style of their own (`--style-where`).
    style_where: []const style.StyleWhere = &.{},
    /// Frames per second of an embedded trajectory.
    fps: f32 = 20,
    assembly: []const u8 = "",
    component: []const u8 = "",
    chain_colors: []const style.ChainColor = &.{},
    chain_styles: []const style.ChainStyle = &.{},
    /// 0xRRGGBB.
    ligand_carbon: ?u32 = null,
    ligand_colors: []const style.LigandColor = &.{},
    ligand_scale: f32 = 1,
    /// Multiplies the radius of the backbone style's tube.
    backbone_scale: f32 = 1,
    /// Multiplies the size of the comic look's dots.
    dots: f32 = 1,
    /// 0xRRGGBB: the colour of the comic look's dots.
    dots_color: ?u32 = null,
    /// 0xRRGGBB: the colour of the hatch look's lines.
    hatch_color: ?u32 = null,
    /// Look down an axis of this order; 0 for the usual view.
    along: u32 = 0,
    /// With `waters`: keep only those this near the polymer, in
    /// Angstroms; 0 keeps them all.
    waters_within: f32 = 0,
    /// With `waters`: keep only the buried ones.
    waters_buried: bool = false,
    /// Component ids of the ligands not drawn.
    hidden_ligands: []const []const u8 = &.{},
    /// Multiplies the radius of the waters' balls; 0 for the ligands'.
    water_scale: f32 = 0,
    /// The alternate location drawn, or empty for the first.
    altloc: []const u8 = "",
    /// With `waters`: the selection of the waters kept, or empty for all.
    waters_where: []const u8 = "",
    /// The selection whose centre is put at the middle, or empty.
    center_on: []const u8 = "",
    /// The order of the axis stood up the picture; 0 for none.
    upright_axis: u32 = 0,
    /// `--upright-end`: "thin", "thick", or empty where it is not given.
    upright_end: []const u8 = "",
    /// `--ss`: "auto", "file" or "compute".
    ss: []const u8 = "auto",
    /// The colours of the chains of a ring in turn.
    ring_colors: Colors = .{},
    /// The colours of the copies of an assembly in turn.
    copy_colors: Colors = .{},
    /// The comic look in two tones.
    dots_pure: bool = false,
    /// A mirror image (`--mirror`).
    mirror: bool = false,
    /// The hatch look's lines laid by the light.
    hatch_invert: bool = false,
    /// The angle of the hatch look's first lines, in degrees.
    hatch_angle: f32 = 45,
    /// That angle on chains of their own.
    hatch_angles: []const style.HatchAngle = &.{},
    /// 0xRRGGBB: the paper the hatch look prints on.
    hatch_paper: ?u32 = null,
    /// 0xRRGGBB: the ink of every look's outline.
    outline_color: ?u32 = null,
    /// 0xRRGGBB: the colour behind the molecule; the look's own, or none,
    /// when `null`.
    background: ?u32 = null,
};

/// A list of colours, written for the viewer as 0xRRGGBB numbers.
pub const Colors = struct {
    list: []const style.Rgb = &.{},

    pub fn jsonStringify(self: Colors, json: anytype) !void {
        try json.beginArray();
        for (self.list) |rgb| try json.write(style.pack(rgb));
        try json.endArray();
    }
};

fn base64(w: *std.Io.Writer, bytes: []const u8) std.Io.Writer.Error!void {
    const encoder = std.base64.standard.Encoder;
    var rest = bytes;
    var buffer: [4096]u8 = undefined;
    while (rest.len > 0) {
        const n = @min(rest.len, 3 * 1024);
        try w.writeAll(encoder.encode(&buffer, rest[0..n]));
        rest = rest[n..];
    }
}

/// Writes the viewer. `data` is the bytes of a structure file exactly as
/// they are on disk (the viewer decompresses them itself), or empty for a
/// viewer that waits for a file to be dropped on it. `frames` is a
/// trajectory of that structure as `movie.pack` makes it, or empty.
pub fn write(w: *std.Io.Writer, data: []const u8, frames: []const u8, initial: Initial) std.Io.Writer.Error!void {
    var rest: []const u8 = template;
    const marks = [_][]const u8{ "/*WASM*/", "/*DATA*/", "/*FRAMES*/", "/*INITIAL*/{}" };
    for (marks, 0..) |mark, index| {
        const at = std.mem.indexOf(u8, rest, mark) orelse unreachable;
        try w.writeAll(rest[0..at]);
        switch (index) {
            0 => try base64(w, wasm),
            1 => try base64(w, data),
            2 => try base64(w, frames),
            else => {
                // Inside a script a `<` can open a comment or close the
                // element, whatever JSON makes of it.
                var buffer: [8192]u8 = undefined;
                var json: std.Io.Writer = .fixed(&buffer);
                try std.json.Stringify.value(initial, .{}, &json);
                for (json.buffered()) |c| {
                    if (c == '<') try w.writeAll("\\u003c") else try w.writeByte(c);
                }
            },
        }
        rest = rest[at + mark.len ..];
    }
    try w.writeAll(rest);
}

test "a viewer page carries the notices of what it contains" {
    // THIRD_PARTY_NOTICES.md is the list; a page is passed on without it,
    // so each licence there has to be in the page's own comment.
    const head = template[0 .. std.mem.indexOf(u8, template, "-->") orelse return error.TestUnexpectedResult];
    for ([_][]const u8{
        "Copyright (c) 2026 N283T",
        "The above copyright notice and this permission notice shall be included in all",
        "Copyright (c) 2009-2014, Erik Lindahl & David van der Spoel",
        "Copyright (c) 2014, Robert T. McGibbon (mdtraj modifications)",
        "Redistributions in binary form must reproduce the above copyright notice,",
        "Y Zhang, J Skolnick. Nucl Acids Res 33, 2302-9 (2005)",
        "notices on the head, the reference information, and this copyright",
        "Copyright (c) Zig contributors",
    }) |line| {
        try std.testing.expect(std.mem.indexOf(u8, head, line) != null);
    }
}

test "a page opens with the ligand and glass settings it was written with" {
    var out: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer out.deinit();
    const colors = [_]style.LigandColor{.{ .id = "HEM", .rgb = .{ 0xff, 0x30, 0x30 } }};
    try write(&out.writer, "", "", .{
        .hidden_ligands = &.{ "SO4", "PEG" },
        .ligand_colors = &colors,
        .ligand_scale = 2,
        .over = ":CRO",
        .solid = &.{"A"},
        .glass_shade = 0,
        .glass_rim = 0.5,
        .glass_ink = 0xffffff,
        .glass_rim_color = 0xff8000,
        .upright = true,
        .waters = true,
        .surface_smooth = 2.5,
        .backbone_scale = 0.3,
        .dots = 2,
        .dots_color = 0xd0306f,
        .hatch_color = 0x2f4f8f,
        .along = 5,
        .waters_within = 3.5,
        .waters_buried = true,
        .over_color = 0xff20c0,
        .over_scale = 2,
        .water_scale = 0.5,
        .altloc = "B",
        .waters_where = "within 5 of :HEM",
        .center_on = ":HEM",
        .upright_axis = 3,
        .upright_end = "thick",
        .ss = "file",
        .ring_colors = .{ .list = &.{ .{ 0xd0, 0x4a, 0x4a }, .{ 0xc8, 0xc8, 0xc8 } } },
        .hatch_paper = 0xffffff,
        .outline_color = 0x102040,
        .copy_colors = .{ .list = &.{.{ 0x4a, 0x7c, 0xd0 }} },
        .background = 0x2a2d34,
        .dots_pure = true,
        .hatch_invert = true,
        .mirror = true,
        .hatch_angle = 30,
        .hatch_angles = &.{.{ .asym = "B", .angle = 120 }},
    });
    const page = out.written();
    for ([_][]const u8{
        "\"hidden_ligands\":[\"SO4\",\"PEG\"]",
        "\"ligand_colors\":[{\"id\":\"HEM\",\"rgb\":16724016}]",
        "\"ligand_scale\":2",
        "\"over\":\":CRO\"",
        "\"solid\":[\"A\"]",
        "\"glass_shade\":0",
        "\"glass_rim\":0.5",
        "\"glass_ink\":16777215",
        "\"glass_rim_color\":16744448",
        "\"upright\":true",
        "\"waters\":true",
        "\"surface_smooth\":2.5",
        "\"backbone_scale\":0.3",
        "\"dots\":2",
        "\"dots_color\":13643887",
        "\"hatch_color\":3100559",
        "\"along\":5",
        "\"waters_within\":3.5",
        "\"waters_buried\":true",
        "\"over_color\":16720064",
        "\"over_scale\":2",
        "\"water_scale\":0.5",
        "\"altloc\":\"B\"",
        "\"waters_where\":\"within 5 of :HEM\"",
        "\"center_on\":\":HEM\"",
        "\"upright_axis\":3",
        "\"upright_end\":\"thick\"",
        "\"ss\":\"file\"",
        "\"ring_colors\":[13650506,13158600]",
        "\"hatch_paper\":16777215",
        "\"outline_color\":1056832",
        "\"copy_colors\":[4881616]",
        "\"background\":2764084",
        "\"dots_pure\":true",
        "\"hatch_invert\":true",
        "\"mirror\":true",
        "\"hatch_angle\":30",
        "\"hatch_angles\":[{\"id\":\"B\",\"angle\":120}]",
    }) |wanted| {
        try std.testing.expect(std.mem.indexOf(u8, page, wanted) != null);
    }
}
