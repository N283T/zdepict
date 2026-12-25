//! The self-contained HTML viewer: one file holding the page, the
//! WebAssembly build of zdepict and, optionally, a structure to show.

const std = @import("std");
const style = @import("zdepict").style;

const template = @embedFile("viewer/viewer.html");
/// Its painter of the moving view, which `spin-3d` shares.
const gl = @embedFile("viewer/gl.js");
const wasm = @embedFile("viewer.wasm.gz");

pub const Initial = @import("initial.zig").Initial;
pub const Colors = @import("initial.zig").Colors;

/// The longest `Initial.orders`; what does not fit the page tells from the
/// coordinates.
pub const most_orders = 32768;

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
/// `others` are the files drawn together with it, `initial.with` their
/// names.
pub fn write(w: *std.Io.Writer, data: []const u8, others: []const []const u8, frames: []const u8, initial: Initial) std.Io.Writer.Error!void {
    var rest: []const u8 = template;
    const marks = [_][]const u8{ "/*GL*/", "/*WASM*/", "/*DATA*/", "/*FRAMES*/", "/*INITIAL*/{}" };
    for (marks, 0..) |mark, index| {
        const at = std.mem.indexOf(u8, rest, mark) orelse unreachable;
        try w.writeAll(rest[0..at]);
        switch (index) {
            0 => try w.writeAll(gl),
            1 => try base64(w, wasm),
            2 => {
                try base64(w, data);
                for (others) |other| {
                    // No character of base64.
                    try w.writeByte(',');
                    try base64(w, other);
                }
            },
            3 => try base64(w, frames),
            else => {
                // Inside a script a `<` can open a comment or close the
                // element, whatever JSON makes of it.
                var buffer: [32768 + 2 * most_orders]u8 = undefined;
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
        "Copyright (c) 2006-2015, Rational Discovery LLC, Greg Landrum, and Julie Penzotti and others",
        "Merck and Co., Inc., 1994,",
        "Copyright (c) 2018, Arm Limited",
    }) |line| {
        try std.testing.expect(std.mem.indexOf(u8, head, line) != null);
    }
}

test "a page opens with the ligand and glass settings it was written with" {
    var out: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer out.deinit();
    const colors = [_]style.LigandColor{.{ .id = "HEM", .rgb = .{ 0xff, 0x30, 0x30 } }};
    try write(&out.writer, "", &.{}, "", .{
        .hide = &.{ .{ .selection = ":SO4,PEG" }, .{ .selection = "/B", .shown = true } },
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
        .nucleic_scale = 1.5,
        .dots = 2,
        .dots_color = 0xd0306f,
        .hatch_color = 0x2f4f8f,
        .along = 5,
        .waters_within = 3.5,
        .waters_buried = true,
        .over_color = 0xff20c0,
        .over_scale = 2,
        .over_style = .cartoon,
        .water_scale = 0.5,
        .altloc = "B",
        .waters_where = "within 5 of :HEM",
        .center_on = ":HEM",
        .upright_axis = 3,
        .upright_end = "thick",
        .ss = "file",
        .component_coords = "model",
        .zoom = 2,
        .shadow = false,
        .ring_colors = .{ .list = &.{ .{ 0xd0, 0x4a, 0x4a }, .{ 0xc8, 0xc8, 0xc8 } } },
        .hatch_paper = 0xffffff,
        .snow = 0x010203,
        .outline_color = 0x102040,
        .light = .{ 0, 1, 0 },
        .light_color = 0x000102,
        .second_light_strength = 0.5,
        .copy_colors = .{ .list = &.{.{ 0x4a, 0x7c, 0xd0 }} },
        .strand_colors = .{ .list = &.{ .{ 0, 0, 2 }, .{ 0, 2, 0 } } },
        .strands = 5,
        .ramp = .{ .list = &.{ .{ 0, 0, 1 }, .{ 0, 1, 0 } } },
        .ramp_range = .{ 0.5, 2 },
        .background = 0x2a2d34,
        .dots_pure = true,
        .rime = true,
        .hatch_invert = true,
        .mirror = true,
        .hatch_angle = 30,
        .metal = .silver,
        .levels = 9,
        .pixel_columns = 48,
        .pixel_aspect = 2,
        .pixel_colors = .{ .list = &.{ .{ 0, 0, 4 }, .{ 0, 4, 0 } } },
        .turns = &.{.{ .model = 2, .by = .{ 0, 0, 90 } }},
        .bends = &.{.{ .path = .ring, .text = "ring" }},
        .hatch_angles = &.{.{ .asym = "B", .angle = 120 }},
    });
    const page = out.written();
    for ([_][]const u8{
        "\"hide\":[{\"selection\":\":SO4,PEG\",\"shown\":false},{\"selection\":\"/B\",\"shown\":true}]",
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
        "\"nucleic_scale\":1.5",
        "\"dots\":2",
        "\"dots_color\":13643887",
        "\"hatch_color\":3100559",
        "\"along\":5",
        "\"waters_within\":3.5",
        "\"waters_buried\":true",
        "\"over_color\":16720064",
        "\"over_scale\":2",
        "\"over_style\":\"cartoon\"",
        "\"water_scale\":0.5",
        "\"altloc\":\"B\"",
        "\"waters_where\":\"within 5 of :HEM\"",
        "\"center_on\":\":HEM\"",
        "\"upright_axis\":3",
        "\"upright_end\":\"thick\"",
        "\"ss\":\"file\"",
        "\"component_coords\":\"model\"",
        "\"zoom\":2",
        "\"shadow\":false",
        "\"turn\":[1,0,0,0,1,0,0,0,1]",
        "\"ring_colors\":[13650506,13158600]",
        "\"hatch_paper\":16777215",
        "\"light\":[0,1,0]",
        "\"light_color\":258",
        "\"shade_color\":null",
        "\"second_light\":null",
        "\"second_light_strength\":0.5",
        "\"snow\":66051",
        "\"outline_color\":1056832",
        "\"copy_colors\":[4881616]",
        "\"ramp\":[1,256]",
        "\"strand_colors\":[2,512]",
        "\"strands\":5",
        "\"pixel_columns\":48",
        "\"pixel_aspect\":2",
        "\"pixel_colors\":[4,1024]",
        "\"ramp_range\":[0.5,2]",
        "\"background\":2764084",
        "\"dots_pure\":true",
        "\"rime\":true",
        "\"hatch_invert\":true",
        "\"mirror\":true",
        "\"hatch_angle\":30",
        "\"metal\":\"silver\"",
        "\"levels\":9",
        "\"bends\":[{\"model\":1,\"text\":\"ring\"}]",
        "\"turns\":[{\"model\":2,\"by\":[0,0,90]}]",
        "\"hatch_angles\":[{\"id\":\"B\",\"angle\":120}]",
    }) |wanted| {
        try std.testing.expect(std.mem.indexOf(u8, page, wanted) != null);
    }
}
