//! A figure: several pictures laid out in a grid of panels, each with its
//! letter (A, B, C...), as one PNG or one SVG. `zdepict figure` draws one
//! of several inputs, and the sheet of `--views` is one of several views.

const std = @import("std");
const zdepict = @import("zdepict");
const svg = zdepict.svg;
const overlay = zdepict.overlay;
const text = zdepict.lettering;

const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;
const Rgb = zdepict.style.Rgb;
const Corner = zdepict.annotate.Corner;

/// The size of a panel where neither the figure's width nor its height is
/// given: that of a picture drawn alone.
pub const default_cell = [2]u32{ 800, 600 };

/// Where the panels are: `columns` of them in each of `rows`, each `cell`
/// in size, `gap` apart.
pub const Layout = struct {
    columns: usize,
    rows: usize,
    cell: [2]u32,
    gap: u32,
    width: u32,
    height: u32,

    /// The layout of `count` panels in `columns`, in a figure of the width
    /// and height given, or else of panels of `default_cell`; where only
    /// the width is given, the panels are three quarters as high as they
    /// are wide. `null` where the panels would have no room.
    pub fn of(count: usize, columns: usize, size: [2]?u32, gap: u32) ?Layout {
        const rows = (count + columns - 1) / columns;
        var out: Layout = .{ .columns = columns, .rows = rows, .cell = default_cell, .gap = gap, .width = 0, .height = 0 };
        const spans = [2]usize{ columns, rows };
        for (0..2) |axis| {
            const between = gap * @as(u32, @intCast(spans[axis] - 1));
            if (size[axis]) |whole| {
                if (whole <= between) return null;
                out.cell[axis] = (whole - between) / @as(u32, @intCast(spans[axis]));
                if (out.cell[axis] == 0) return null;
            } else if (axis == 1 and size[0] != null) {
                out.cell[1] = @max(1, out.cell[0] * 3 / 4);
            }
            const whole = size[axis] orelse out.cell[axis] * @as(u32, @intCast(spans[axis])) + between;
            if (axis == 0) out.width = whole else out.height = whole;
        }
        return out;
    }

    /// The top left corner of panel `index`, from the figure's.
    pub fn at(self: Layout, index: usize) [2]u32 {
        const column: u32 = @intCast(index % self.columns);
        const row: u32 = @intCast(index / self.columns);
        return .{ column * (self.cell[0] + self.gap), row * (self.cell[1] + self.gap) };
    }
};

/// The letters of the panels.
pub const Letters = struct {
    /// How one is written: `A`, `a`, `(a)`... (`cli.letterOf`).
    form: []const u8,
    /// Pixels to the em.
    size: f32,
    place: Corner = .@"top-left",
    bold: bool = true,
    /// `null` for dark ink on light paper and light ink on dark.
    color: ?Rgb = null,

    /// How far a letter is from the edges of its panel's corner.
    pub fn inset(self: Letters) f32 {
        return 0.4 * self.size;
    }

    /// The margin a panel keeps for what it draws to stay clear of its
    /// letter.
    pub fn clearance(self: Letters) f32 {
        return self.inset() + text.capHeight(self.size) + 0.3 * self.size;
    }

    /// The letter of panel `index` (from 0), in `buffer`.
    pub fn of(self: Letters, buffer: *[32]u8, index: usize) []const u8 {
        const at = std.mem.indexOfAny(u8, self.form, "Aa").?;
        @memcpy(buffer[0..self.form.len], self.form);
        buffer[at] = self.form[at] + @as(u8, @intCast(index % 26));
        return buffer[0..self.form.len];
    }

    /// The letter of panel `index`, in a panel at `corner` of `cell`, on
    /// `paper`.
    fn item(self: Letters, string: []const u8, corner: [2]u32, cell: [2]u32, paper: ?Rgb) overlay.Item {
        const left: f32 = @floatFromInt(corner[0]);
        const top: f32 = @floatFromInt(corner[1]);
        const wide: f32 = @floatFromInt(cell[0]);
        const high: f32 = @floatFromInt(cell[1]);
        const right = self.place == .@"top-right" or self.place == .@"bottom-right";
        const bottom = self.place == .@"bottom-left" or self.place == .@"bottom-right";
        return .{ .text = .{
            .at = .{
                if (right) left + wide - self.inset() else left + self.inset(),
                if (bottom) top + high - self.inset() else top + self.inset() + text.capHeight(self.size),
            },
            .size = self.size,
            .string = string,
            .color = self.color orelse inkOn(paper),
            .alignment = if (right) .end else .start,
            .bold = self.bold,
        } };
    }
};

/// Dark ink on light paper or none, light ink on dark paper.
fn inkOn(paper: ?Rgb) Rgb {
    const p = paper orelse return .{ 0x11, 0x11, 0x11 };
    const luma = (0.2126 * @as(f32, @floatFromInt(p[0])) + 0.7152 * @as(f32, @floatFromInt(p[1])) + 0.0722 * @as(f32, @floatFromInt(p[2]))) / 255;
    return if (luma < 0.45) .{ 0xf2, 0xf2, 0xf2 } else .{ 0x11, 0x11, 0x11 };
}

/// What is behind the whole figure: the paper of the panels where they
/// all have one and the same, else nothing.
pub fn paperOf(papers: []const ?Rgb) ?Rgb {
    const first = papers[0] orelse return null;
    for (papers[1..]) |one| {
        const p = one orelse return null;
        if (!std.mem.eql(u8, &p, &first)) return null;
    }
    return first;
}

/// Lays `tiles` out as `layout` says, each in the middle of its panel, on
/// `paper` or on nothing, and paints their letters. `papers` is what is
/// behind each, for the colour of its letter.
pub fn compose(gpa: Allocator, tiles: []const zdepict.Image, layout: Layout, paper: ?Rgb, papers: []const ?Rgb, letters: ?Letters) Allocator.Error!zdepict.Image {
    const width: usize = layout.width;
    const height: usize = layout.height;
    const rgba = try gpa.alloc(u8, width * height * 4);
    errdefer gpa.free(rgba);
    const under: [4]u8 = if (paper) |p| .{ p[0], p[1], p[2], 255 } else .{ 0, 0, 0, 0 };
    for (0..width * height) |i| rgba[4 * i ..][0..4].* = under;
    for (tiles, 0..) |tile, i| {
        const corner = layout.at(i);
        // A tile larger than its panel is cut down about its middle.
        const wide = @min(tile.width, layout.cell[0]);
        const high = @min(tile.height, layout.cell[1]);
        const from_x = (tile.width - wide) / 2;
        const from_y = (tile.height - high) / 2;
        const left = corner[0] + (layout.cell[0] - wide) / 2;
        const top = corner[1] + (layout.cell[1] - high) / 2;
        for (0..high) |y| {
            const source = tile.rgba[((from_y + y) * tile.width + from_x) * 4 ..][0 .. @as(usize, wide) * 4];
            @memcpy(rgba[((top + y) * width + left) * 4 ..][0..source.len], source);
        }
    }
    var out: zdepict.Image = .{ .width = layout.width, .height = layout.height, .rgba = rgba, .style = tiles[0].style, .look = tiles[0].look, .scale = tiles[0].scale, .lettering = letteringOf(tiles) };
    const given = letters orelse return out;
    var over: overlay.Overlay = .init(gpa);
    defer over.deinit();
    const arena = over.arena.allocator();
    for (0..tiles.len) |i| {
        var buffer: [32]u8 = undefined;
        const string = try arena.dupe(u8, given.of(&buffer, i));
        try over.add(given.item(string, layout.at(i), layout.cell, papers[i]));
    }
    try over.paint(gpa, rgba, layout.width, layout.height);
    if (out.lettering == null) {
        const ink = given.color orelse inkOn(paper);
        out.lettering = .{ ink, paper orelse ink };
    }
    return out;
}

/// The colours of the letters drawn over the tiles, for the palette to
/// keep: those of the first tile that has letters (a label, a legend or a
/// scale bar), whichever panel that is.
fn letteringOf(tiles: []const zdepict.Image) ?[2]Rgb {
    for (tiles) |tile| if (tile.lettering) |l| return l;
    return null;
}

/// Writes the figure as an SVG of the panels' own SVGs in `panels`, each in
/// a group of its own (`panel-a`, `panel-b`...) with its letter as text.
/// Their styles and ids are made the group's own, so that one panel's
/// do not apply to another's. With `dpi`, the figure is as wide and high
/// in millimetres.
pub fn writeSvg(w: *Writer, panels: []const []const u8, layout: Layout, paper: ?Rgb, papers: []const ?Rgb, letters: ?Letters, dpi: ?f32) Writer.Error!void {
    try svg.writeOpen(w, layout.width, layout.height, dpi);
    if (paper) |p| try w.print("<rect width=\"100%\" height=\"100%\" fill=\"{f}\"/>\n", .{hex(p)});
    for (panels, 0..) |one, i| {
        var name_buffer: [16]u8 = undefined;
        const name = std.fmt.bufPrint(&name_buffer, "panel-{c}", .{@as(u8, 'a') + @as(u8, @intCast(i % 26))}) catch unreachable;
        const corner = layout.at(i);
        try w.print("<g id=\"{s}\">\n", .{name});
        try scoped(w, one, name, corner, layout.cell);
        if (letters) |given| {
            var buffer: [32]u8 = undefined;
            const t = given.item(given.of(&buffer, i), corner, layout.cell, papers[i]).text;
            try w.print("<text x=\"{d:.1}\" y=\"{d:.1}\" font-family=\"'Noto Sans', 'Helvetica Neue', Helvetica, Arial, sans-serif\" font-weight=\"{s}\" font-size=\"{d:.1}\" fill=\"{f}\"", .{ t.at[0], t.at[1], if (t.bold) "700" else "500", t.size, hex(t.color) });
            if (t.alignment == .end) try w.writeAll(" text-anchor=\"end\"");
            try w.writeAll(">");
            for (t.string) |c| switch (c) {
                '<' => try w.writeAll("&lt;"),
                '>' => try w.writeAll("&gt;"),
                '&' => try w.writeAll("&amp;"),
                else => try w.writeByte(c),
            };
            try w.writeAll("</text>\n");
        }
        try w.writeAll("</g>\n");
    }
    try w.writeAll("</svg>\n");
}

/// Writes `picture`, an SVG, as one nested in the figure at `corner`,
/// `cell` in size, its ids prefixed with `name` and its styles applied
/// only within the element of that id.
fn scoped(w: *Writer, picture: []const u8, name: []const u8, corner: [2]u32, cell: [2]u32) Writer.Error!void {
    const open = std.mem.indexOf(u8, picture, "<svg") orelse return;
    const close = std.mem.indexOfScalarPos(u8, picture, open, '>') orelse return;
    const end = std.mem.lastIndexOf(u8, picture, "</svg>") orelse picture.len;
    try w.print("<svg x=\"{d}\" y=\"{d}\" width=\"{d}\" height=\"{d}\" viewBox=\"0 0 {d} {d}\">", .{ corner[0], corner[1], cell[0], cell[1], cell[0], cell[1] });
    var rest = picture[close + 1 .. end];
    const marks = [_][]const u8{ "<style>", " id=\"", "url(#" };
    while (rest.len > 0) {
        var first: usize = rest.len;
        var which: usize = 0;
        for (marks, 0..) |mark, k| {
            if (std.mem.indexOf(u8, rest, mark)) |at| if (at < first) {
                first = at;
                which = k;
            };
        }
        try w.writeAll(rest[0..first]);
        if (first == rest.len) break;
        const mark = marks[which];
        try w.writeAll(mark);
        rest = rest[first + mark.len ..];
        switch (which) {
            0 => {
                const stop = std.mem.indexOf(u8, rest, "</style>") orelse rest.len;
                try scopeStyle(w, rest[0..stop], name);
                rest = rest[stop..];
            },
            else => try w.print("{s}-", .{name}),
        }
    }
    try w.writeAll("</svg>\n");
}

/// Writes the rules of `css` each for the element `#name` and what is in
/// it alone.
fn scopeStyle(w: *Writer, css: []const u8, name: []const u8) Writer.Error!void {
    var rest = css;
    while (std.mem.indexOfScalar(u8, rest, '{')) |brace| {
        var selectors = std.mem.splitScalar(u8, rest[0..brace], ',');
        var first = true;
        while (selectors.next()) |selector| {
            const one = std.mem.trim(u8, selector, " \n");
            if (one.len == 0) continue;
            if (!first) try w.writeByte(',');
            try w.print("#{s} {s}", .{ name, one });
            first = false;
        }
        const stop = std.mem.indexOfScalarPos(u8, rest, brace, '}') orelse rest.len - 1;
        try w.writeAll(rest[brace .. stop + 1]);
        rest = rest[stop + 1 ..];
    }
    try w.writeAll(rest);
}

const Hex = struct {
    rgb: Rgb,
    pub fn format(self: Hex, w: *Writer) Writer.Error!void {
        try w.print("#{x:0>2}{x:0>2}{x:0>2}", .{ self.rgb[0], self.rgb[1], self.rgb[2] });
    }
};

fn hex(rgb: Rgb) Hex {
    return .{ .rgb = rgb };
}

test "a layout fills the width given, or is made of panels of their own size" {
    const own = Layout.of(3, 2, .{ null, null }, 10).?;
    try std.testing.expectEqual(@as(usize, 2), own.rows);
    try std.testing.expectEqual(@as(u32, 1610), own.width);
    try std.testing.expectEqual(@as(u32, 1210), own.height);
    try std.testing.expectEqual([2]u32{ 810, 610 }, own.at(3));
    const wide = Layout.of(4, 2, .{ 1000, null }, 20).?;
    try std.testing.expectEqual([2]u32{ 490, 367 }, wide.cell);
    try std.testing.expectEqual(@as(u32, 1000), wide.width);
    try std.testing.expectEqual(@as(u32, 754), wide.height);
    const both = Layout.of(2, 1, .{ 600, 900 }, 0).?;
    try std.testing.expectEqual([2]u32{ 600, 450 }, both.cell);
    try std.testing.expectEqual(@as(?Layout, null), Layout.of(4, 4, .{ 30, null }, 10));
}

test "letters are written as their form says" {
    var buffer: [32]u8 = undefined;
    const upper: Letters = .{ .form = "A", .size = 20 };
    try std.testing.expectEqualStrings("C", upper.of(&buffer, 2));
    const round: Letters = .{ .form = "(a)", .size = 20 };
    try std.testing.expectEqualStrings("(b)", round.of(&buffer, 1));
}

test "a panel's styles and ids are its own in the figure" {
    var out: Writer.Allocating = .init(std.testing.allocator);
    defer out.deinit();
    const one = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 10 10\" width=\"10\" height=\"10\">\n" ++
        "<style>.e,.h{fill:none}[class^=c]{stroke-width:.6}</style>\n<g id=\"legend\"><rect fill=\"url(#zdepict-gradient-0)\"/></g>\n</svg>\n";
    const layout = Layout.of(2, 2, .{ null, null }, 0).?;
    try writeSvg(&out.writer, &.{ one, one }, layout, .{ 255, 255, 255 }, &.{ null, null }, .{ .form = "A", .size = 20 }, 300);
    const written = out.written();
    try std.testing.expect(std.mem.indexOf(u8, written, "#panel-b .e,#panel-b .h{fill:none}#panel-b [class^=c]{stroke-width:.6}") != null);
    try std.testing.expect(std.mem.indexOf(u8, written, "id=\"panel-a-legend\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, written, "url(#panel-b-zdepict-gradient-0)") != null);
    try std.testing.expect(std.mem.indexOf(u8, written, "<svg x=\"800\" y=\"0\" width=\"800\" height=\"600\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, written, ">B</text>") != null);
    // 1600 pixels at 300 to the inch.
    try std.testing.expect(std.mem.indexOf(u8, written, "width=\"135.47mm\"") != null);
    try std.testing.expectEqual(@as(usize, 3), std.mem.count(u8, written, "</svg>"));
}

test "tiles are laid out in their panels, and the letters painted over them" {
    const gpa = std.testing.allocator;
    var pixels: [40 * 30 * 4]u8 = undefined;
    for (0..40 * 30) |i| pixels[4 * i ..][0..4].* = .{ 200, 0, 0, 255 };
    const tile: zdepict.Image = .{ .width = 40, .height = 30, .rgba = &pixels, .style = .cartoon, .look = .toon };
    const layout = Layout.of(2, 2, .{ null, null }, 4).?;
    var custom = layout;
    custom.cell = .{ 50, 40 };
    custom.width = 104;
    custom.height = 40;
    var out = try compose(gpa, &.{ tile, tile }, custom, .{ 255, 255, 255 }, &.{ null, null }, .{ .form = "A", .size = 12 });
    defer out.deinit(gpa);
    try std.testing.expectEqual(@as(u32, 104), out.width);
    // The gap is paper, the middle of a tile is the tile's.
    try std.testing.expectEqual(@as(u8, 255), out.rgba[(20 * 104 + 51) * 4 + 1]);
    try std.testing.expectEqual(@as(u8, 0), out.rgba[(20 * 104 + 25) * 4 + 1]);
    // The letter darkens the corner.
    var dark: usize = 0;
    for (0..12) |y| for (0..12) |x| {
        if (out.rgba[(y * 104 + x) * 4] < 100) dark += 1;
    };
    try std.testing.expect(dark > 5);
}

test "the letters of any panel are kept, not only those of the first" {
    const gpa = std.testing.allocator;
    var pixels: [4 * 4 * 4]u8 = @splat(255);
    const plain: zdepict.Image = .{ .width = 4, .height = 4, .rgba = &pixels, .style = .cartoon, .look = .toon };
    var lettered = plain;
    lettered.lettering = .{ .{ 0x22, 0x22, 0x22 }, .{ 255, 255, 255 } };
    const layout = Layout.of(3, 3, .{ null, null }, 4).?;
    var out = try compose(gpa, &.{ plain, plain, lettered }, layout, null, &.{ null, null, null }, null);
    defer out.deinit(gpa);
    try std.testing.expectEqual(lettered.lettering, out.lettering);
}
