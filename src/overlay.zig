//! What is drawn over a picture rather than of the structure: labels,
//! their leader lines, a legend and a scale bar. It is laid out once, in the
//! picture's pixels, and written into an SVG as text and shapes or painted
//! into a PNG with the letters of `text`.

const std = @import("std");
const text = @import("text.zig");

const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;
pub const Rgb = [3]u8;

pub const Align = enum { start, middle, end };

pub const Item = union(enum) {
    /// A line of text, its baseline through `at`, which is its left end,
    /// middle or right end as `alignment` says. `rim` is the colour of a
    /// band round the letters that keeps them readable over the picture.
    text: struct {
        at: [2]f32,
        size: f32,
        string: []const u8,
        color: Rgb,
        rim: ?Rgb = null,
        alignment: Align = .start,
        /// What the text names, for an SVG to group it by: `label`,
        /// `legend` or `scale`.
        role: Role = .label,
        /// Heavier than the font's own weight: in a PNG the letters are
        /// drawn again `boldOf` their size to the right and up.
        bold: bool = false,
    },
    line: struct {
        a: [2]f32,
        b: [2]f32,
        thickness: f32,
        color: Rgb,
        rim: ?Rgb = null,
        role: Role = .label,
    },
    rect: struct {
        at: [2]f32,
        size: [2]f32,
        color: Rgb,
        /// A thin edge, drawn inside.
        edge: ?Rgb = null,
        role: Role = .legend,
    },
    /// Colours from left to right, evenly spaced.
    gradient: struct {
        at: [2]f32,
        size: [2]f32,
        stops: []const Rgb,
        edge: ?Rgb = null,
        role: Role = .legend,
    },
};

pub const Role = enum { label, legend, scale };

/// Where something drawn over the picture lies, for a page that moves it:
/// a label (by its place among those asked for, and the point it names),
/// the legend or the scale bar, and its box: left, top, right, bottom.
pub const Mark = struct {
    role: Role,
    index: u32 = 0,
    box: [4]f32,
    anchor: [2]f32 = .{ 0, 0 },
};

pub const Overlay = struct {
    items: std.ArrayList(Item) = .empty,
    /// The colour of the text and of its rim, where there is text.
    lettering: ?[2]Rgb = null,
    /// Where each label, the legend and the scale bar went.
    marks: std.ArrayList(Mark) = .empty,
    /// The size of the letters, in pixels to the em, that a label's offset
    /// is measured in.
    letters: f32 = 0,
    arena: std.heap.ArenaAllocator,

    pub fn init(gpa: Allocator) Overlay {
        return .{ .arena = .init(gpa) };
    }

    pub fn deinit(self: *Overlay) void {
        self.arena.deinit();
    }

    pub fn add(self: *Overlay, item: Item) Allocator.Error!void {
        if (item == .text) if (item.text.rim) |rim| {
            self.lettering = .{ item.text.color, rim };
        };
        try self.items.append(self.arena.allocator(), item);
    }

    pub fn mark(self: *Overlay, one: Mark) Allocator.Error!void {
        try self.marks.append(self.arena.allocator(), one);
    }

    /// Writes the items as SVG elements, in groups by role, after what the
    /// picture has drawn.
    pub fn writeSvg(self: *const Overlay, w: *Writer) Writer.Error!void {
        if (self.items.items.len == 0) return;
        var gradients: u32 = 0;
        for (std.enums.values(Role)) |role| {
            var any = false;
            for (self.items.items) |item| {
                if (roleOf(item) != role) continue;
                if (!any) {
                    try w.print("<g id=\"{s}\" font-family=\"'Noto Sans', 'Helvetica Neue', Helvetica, Arial, sans-serif\" font-weight=\"500\">\n", .{switch (role) {
                        .label => "labels",
                        .legend => "legend",
                        .scale => "scale-bar",
                    }});
                    any = true;
                    // The rims of all lines first, so that none covers
                    // another line where two cross.
                    for (self.items.items) |under| {
                        if (under != .line or roleOf(under) != role) continue;
                        const l = under.line;
                        if (l.rim) |rim| try w.print("<line x1=\"{d:.1}\" y1=\"{d:.1}\" x2=\"{d:.1}\" y2=\"{d:.1}\" stroke=\"{f}\" stroke-width=\"{d:.2}\" stroke-linecap=\"round\"/>\n", .{ l.a[0], l.a[1], l.b[0], l.b[1], hex(rim), l.thickness * 3 });
                    }
                }
                switch (item) {
                    .text => |t| {
                        try w.print("<text x=\"{d:.1}\" y=\"{d:.1}\" font-size=\"{d:.1}\" fill=\"{f}\"", .{ t.at[0], t.at[1], t.size, hex(t.color) });
                        if (t.alignment != .start) try w.print(" text-anchor=\"{s}\"", .{@tagName(t.alignment)});
                        if (t.bold) try w.writeAll(" font-weight=\"700\"");
                        if (t.rim) |rim| try w.print(" stroke=\"{f}\" stroke-width=\"{d:.1}\" stroke-linejoin=\"round\" paint-order=\"stroke\"", .{ hex(rim), rimOf(t.size) * 2 });
                        try w.writeAll(">");
                        try writeEscaped(w, t.string);
                        try w.writeAll("</text>\n");
                    },
                    .line => |l| {
                        try w.print("<line x1=\"{d:.1}\" y1=\"{d:.1}\" x2=\"{d:.1}\" y2=\"{d:.1}\" stroke=\"{f}\" stroke-width=\"{d:.2}\" stroke-linecap=\"round\"/>\n", .{ l.a[0], l.a[1], l.b[0], l.b[1], hex(l.color), l.thickness });
                    },
                    .rect => |r| {
                        try w.print("<rect x=\"{d:.1}\" y=\"{d:.1}\" width=\"{d:.1}\" height=\"{d:.1}\" fill=\"{f}\"", .{ r.at[0], r.at[1], r.size[0], r.size[1], hex(r.color) });
                        if (r.edge) |edge| try w.print(" stroke=\"{f}\" stroke-width=\"1\"", .{hex(edge)});
                        try w.writeAll("/>\n");
                    },
                    .gradient => |g| {
                        try w.print("<linearGradient id=\"zdepict-gradient-{d}\">", .{gradients});
                        for (g.stops, 0..) |stop, i| {
                            const at = if (g.stops.len > 1) @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(g.stops.len - 1)) else 0;
                            try w.print("<stop offset=\"{d:.3}\" stop-color=\"{f}\"/>", .{ at, hex(stop) });
                        }
                        try w.print("</linearGradient>\n<rect x=\"{d:.1}\" y=\"{d:.1}\" width=\"{d:.1}\" height=\"{d:.1}\" fill=\"url(#zdepict-gradient-{d})\"", .{ g.at[0], g.at[1], g.size[0], g.size[1], gradients });
                        if (g.edge) |edge| try w.print(" stroke=\"{f}\" stroke-width=\"1\"", .{hex(edge)});
                        try w.writeAll("/>\n");
                        gradients += 1;
                    },
                }
            }
            if (any) try w.writeAll("</g>\n");
        }
    }

    /// Paints the items into `rgba` (straight alpha, `width` by `height`).
    pub fn paint(self: *const Overlay, gpa: Allocator, rgba: []u8, width: u32, height: u32) Allocator.Error!void {
        // Rims first, all of them, so that no rim covers the text or line
        // of another item.
        for ([_]bool{ true, false }) |rims| {
            for (self.items.items) |item| {
                var path: text.Path = .{};
                defer path.deinit(gpa);
                var color: Rgb = undefined;
                var rim_width: f32 = 0;
                var bold: f32 = 0;
                switch (item) {
                    .text => |t| {
                        if (rims and t.rim == null) continue;
                        const x = switch (t.alignment) {
                            .start => t.at[0],
                            .middle => t.at[0] - text.width(t.string, t.size) / 2,
                            .end => t.at[0] - text.width(t.string, t.size),
                        };
                        try path.text(gpa, t.string, x, t.at[1], t.size);
                        if (t.bold) {
                            // Drawn again a little to the right and up, as
                            // a font is made bold where it has no bold.
                            bold = boldOf(t.size);
                            for ([_][2]f32{ .{ 1, 0 }, .{ 0.5, -0.5 }, .{ 1, -0.5 } }) |d| try path.text(gpa, t.string, x + d[0] * bold, t.at[1] + d[1] * bold, t.size);
                        }
                        color = if (rims) t.rim.? else t.color;
                        rim_width = rimOf(t.size);
                    },
                    .line => |l| {
                        if (rims and l.rim == null) continue;
                        try path.stroke(gpa, l.a, l.b, if (rims) l.thickness * 3 else l.thickness);
                        color = if (rims) l.rim.? else l.color;
                    },
                    .rect => |r| {
                        if (rims) continue;
                        try path.rect(gpa, r.at[0], r.at[1], r.size[0], r.size[1]);
                        color = r.color;
                    },
                    .gradient => |g| {
                        if (rims) continue;
                        paintGradient(rgba, width, height, g.at, g.size, g.stops);
                        if (g.edge) |edge| try frame(gpa, rgba, width, height, g.at, g.size, edge);
                        continue;
                    },
                }
                var mask = try text.Mask.fill(gpa, &path);
                defer mask.deinit(gpa);
                if (rims and rim_width > 0) {
                    var grown = try mask.grown(gpa, rim_width);
                    defer grown.deinit(gpa);
                    grown.paint(rgba, width, height, color, 1);
                } else mask.paint(rgba, width, height, color, 1);
                if (!rims) if (item == .rect) if (item.rect.edge) |edge| try frame(gpa, rgba, width, height, item.rect.at, item.rect.size, edge);
            }
        }
    }
};

/// How much heavier bold letters of `size` are drawn than the font's own:
/// as much as takes Noto Sans from its medium weight near its bold.
pub fn boldOf(size: f32) f32 {
    return 0.045 * size;
}

/// Half the width of the band round text of `size`.
fn rimOf(size: f32) f32 {
    return @max(1.2, size * 0.13);
}

fn roleOf(item: Item) Role {
    return switch (item) {
        inline else => |one| one.role,
    };
}

/// A line a pixel wide just inside the box.
fn frame(gpa: Allocator, rgba: []u8, width: u32, height: u32, at: [2]f32, size: [2]f32, color: Rgb) Allocator.Error!void {
    var path: text.Path = .{};
    defer path.deinit(gpa);
    try path.rect(gpa, at[0], at[1], size[0], size[1]);
    // The inner edge runs the other way round: what lies between is filled.
    try path.begin(gpa, .{ at[0] + 1, at[1] + 1 });
    try path.lineTo(gpa, .{ at[0] + 1, at[1] + size[1] - 1 });
    try path.lineTo(gpa, .{ at[0] + size[0] - 1, at[1] + size[1] - 1 });
    try path.lineTo(gpa, .{ at[0] + size[0] - 1, at[1] + 1 });
    var mask = try text.Mask.fill(gpa, &path);
    defer mask.deinit(gpa);
    mask.paint(rgba, width, height, color, 1);
}

fn paintGradient(rgba: []u8, width: u32, height: u32, at: [2]f32, size: [2]f32, stops: []const Rgb) void {
    const x0: i32 = @intFromFloat(@round(at[0]));
    const y0: i32 = @intFromFloat(@round(at[1]));
    const w: i32 = @intFromFloat(@round(size[0]));
    const h: i32 = @intFromFloat(@round(size[1]));
    var y = @max(y0, 0);
    while (y < @min(y0 + h, @as(i32, @intCast(height)))) : (y += 1) {
        var x = @max(x0, 0);
        while (x < @min(x0 + w, @as(i32, @intCast(width)))) : (x += 1) {
            const t = (@as(f32, @floatFromInt(x - x0)) + 0.5) / @as(f32, @floatFromInt(@max(w, 1)));
            const rgb = along(stops, t);
            const px = rgba[(@as(usize, @intCast(y)) * width + @as(usize, @intCast(x))) * 4 ..][0..4];
            px[0..3].* = rgb;
            px[3] = 255;
        }
    }
}

/// The colour `t` (0 to 1) of the way along evenly spaced `stops`.
pub fn along(stops: []const Rgb, t: f32) Rgb {
    if (stops.len == 1) return stops[0];
    const x = std.math.clamp(t, 0, 1) * @as(f32, @floatFromInt(stops.len - 1));
    const i: usize = @min(@as(usize, @intFromFloat(x)), stops.len - 2);
    const f = x - @as(f32, @floatFromInt(i));
    var out: Rgb = undefined;
    for (0..3) |k| {
        const a: f32 = @floatFromInt(stops[i][k]);
        const b: f32 = @floatFromInt(stops[i + 1][k]);
        out[k] = @intFromFloat(std.math.clamp(a + (b - a) * f + 0.5, 0, 255));
    }
    return out;
}

pub fn writeEscaped(w: *Writer, s: []const u8) Writer.Error!void {
    for (s) |c| switch (c) {
        '<' => try w.writeAll("&lt;"),
        '>' => try w.writeAll("&gt;"),
        '&' => try w.writeAll("&amp;"),
        '"' => try w.writeAll("&quot;"),
        else => try w.writeByte(c),
    };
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

test "an overlay is written as SVG and painted" {
    const gpa = std.testing.allocator;
    var o: Overlay = .init(gpa);
    defer o.deinit();
    try o.add(.{ .text = .{ .at = .{ 10, 30 }, .size = 16, .string = "His87 <a&b>", .color = .{ 0, 0, 0 }, .rim = .{ 255, 255, 255 } } });
    try o.add(.{ .line = .{ .a = .{ 5, 5 }, .b = .{ 40, 20 }, .thickness = 1.5, .color = .{ 0, 0, 0 } } });
    try o.add(.{ .gradient = .{ .at = .{ 2, 40 }, .size = .{ 30, 6 }, .stops = &.{ .{ 0, 0, 255 }, .{ 255, 0, 0 } } } });
    var buffer: [4096]u8 = undefined;
    var w: Writer = .fixed(&buffer);
    try o.writeSvg(&w);
    const svg = w.buffered();
    try std.testing.expect(std.mem.indexOf(u8, svg, "His87 &lt;a&amp;b&gt;</text>") != null);
    try std.testing.expect(std.mem.indexOf(u8, svg, "<g id=\"legend\"") != null);
    const rgba = try gpa.alloc(u8, 64 * 64 * 4);
    defer gpa.free(rgba);
    @memset(rgba, 0);
    try o.paint(gpa, rgba, 64, 64);
    var inked: usize = 0;
    for (0..64 * 64) |i| {
        if (rgba[i * 4 + 3] > 0) inked += 1;
    }
    try std.testing.expect(inked > 200);
}
