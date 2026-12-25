//! The `ascii` look: the picture as a grid of characters, as text art is
//! made. Each cell of the grid takes the characters that cover it:
//!
//! - Tone: the light on what is drawn there, read from a picture painted in
//!   grey (`paint.finish` in the `soft` look, which has the contact
//!   shadows), picks a character from a ramp, denser for more light on dark
//!   paper and for more shade on light paper.
//! - Edges: where the silhouette runs through a cell, or a long step in
//!   depth crosses it, the edge's direction picks one of `- _ / | \` in
//!   place of the tone. The direction is that of the structure tensor of
//!   the edge's normals in the cell; `_` is a level edge in the lower part
//!   of its cell.
//! - Colour: the usual colouring, the mean of what the cell covers, a
//!   little darker where the light is less.
//!
//! The grid is then written as text (with ANSI colour or without), as SVG
//! (a `<text>` element a row, so that the characters can be copied), or
//! painted in Noto Sans Mono as pixels.

const std = @import("std");
const lighting_mod = @import("light.zig");
const raster = @import("raster.zig");
const paint = @import("paint.zig");
const style = @import("style.zig");
const text = @import("text.zig");

const Allocator = std.mem.Allocator;
const Rgb = style.Rgb;
const Target = raster.Target;

/// The tone ramp, from least ink to most.
pub const ramp = ".:;=+*#%@";

/// The characters of edges.
pub const edge_chars = "-_/|\\";

/// A cell of the grid is twice as high as it is wide, as a character of a
/// terminal or of Noto Sans Mono set solid with some leading is.
pub const aspect: f32 = 2;

/// Width of a cell, in pixels of the picture, unless the columns are given.
pub const default_cell: f32 = 8;

/// The paper of the look: a terminal's dark grey.
pub const paper: Rgb = paint.ascii_paper;

pub const Cell = struct {
    /// ' ' where nothing is drawn.
    char: u8 = ' ',
    rgb: Rgb = .{ 0, 0, 0 },
};

/// The characters of a picture, row by row from the top, and where they lie
/// on the picture `width` by `height` pixels it was drawn as.
pub const Grid = struct {
    columns: u32,
    rows: u32,
    cells: []Cell,
    /// Size of a cell, in pixels of the picture.
    cell_width: f32,
    cell_height: f32,
    /// The top left corner of the first cell: the grid is centred on the
    /// picture.
    left: f32,
    top: f32,
    width: u32,
    height: u32,

    pub fn deinit(self: *Grid, gpa: Allocator) void {
        gpa.free(self.cells);
    }

    pub fn at(self: *const Grid, column: usize, row: usize) Cell {
        return self.cells[row * self.columns + column];
    }

    /// The characters of a row, without colour.
    pub fn line(self: *const Grid, buffer: []u8, row: usize) []const u8 {
        const n = @min(buffer.len, self.columns);
        for (buffer[0..n], self.cells[row * self.columns ..][0..n]) |*b, c| b.* = c.char;
        return buffer[0..n];
    }
};

/// The columns of a picture `width` pixels wide: `asked` where given, else
/// one for every `cell` pixels; at least one.
pub fn columnsOf(width: u32, asked: ?u32, cell: f32) u32 {
    const w: f32 = @floatFromInt(width);
    return @max(1, asked orelse @as(u32, @intFromFloat(@min(@floor(w / @max(cell, 1)), 1e6))));
}

/// The rows a picture `width` by `height` pixels has in `columns` columns;
/// at least one.
pub fn rowsOf(width: u32, height: u32, columns: u32) u32 {
    const cell_w = @as(f32, @floatFromInt(width)) / @as(f32, @floatFromInt(columns));
    return @max(1, @as(u32, @intFromFloat(@floor(@as(f32, @floatFromInt(height)) / (cell_w * aspect)))));
}

pub const Options = struct {
    /// Columns of the grid; `null` follows the width (`columnsOf`).
    columns: ?u32 = null,
    /// The width of a cell, in pixels, where the columns follow the width.
    cell: f32 = default_cell,
    /// Supersampling factor the target was drawn at.
    supersample: u32 = 3,
    /// Draw edges with `- _ / | \`; without them the grid is tone alone.
    edges: bool = true,
    /// How readily a step in depth is an edge (`paint.Options.detail`).
    detail: f32 = 1,
    /// How far the tone fades with depth: on dark paper toward no ink, on
    /// light paper toward the paper.
    fog: f32 = 0.30,
    occlusion: f32 = 1,
    /// Stretches the tones apart about their middle.
    contrast: f32 = 1,
    gloss: f32 = 1,
    /// The lights, which have no colours here.
    lighting: lighting_mod.Lighting = .{},
    saturation: f32 = 1,
    /// What the characters are set on. The ramp runs from light to dark on
    /// light paper and the other way on dark paper or none.
    paper: ?Rgb = null,
    /// The colour of the edges; `null` is the colour of what they are of.
    ink: ?Rgb = null,
};

/// Whether characters on `rgb` are lighter than it.
pub fn isDarkPaper(rgb: ?Rgb) bool {
    const c = rgb orelse return true;
    return luminance(c) < 0.5;
}

fn luminance(c: Rgb) f32 {
    return (0.2126 * @as(f32, @floatFromInt(c[0])) + 0.7152 * @as(f32, @floatFromInt(c[1])) + 0.0722 * @as(f32, @floatFromInt(c[2]))) / 255;
}

/// The grid of what `target` holds, a picture `width` by `height` pixels
/// drawn at `options.supersample` samples a pixel each way.
pub fn cells(gpa: Allocator, target: *const Target, width: u32, height: u32, options: Options) Allocator.Error!Grid {
    const ss: usize = @max(options.supersample, 1);
    std.debug.assert(target.width == width * ss and target.height == height * ss);
    const columns = columnsOf(width, options.columns, options.cell);
    const rows = rowsOf(width, height, columns);
    const cell_w = @as(f32, @floatFromInt(width)) / @as(f32, @floatFromInt(columns));
    const cell_h = cell_w * aspect;
    const top = (@as(f32, @floatFromInt(height)) - cell_h * @as(f32, @floatFromInt(rows))) / 2;
    const grid_cells = try gpa.alloc(Cell, @as(usize, columns) * rows);
    errdefer gpa.free(grid_cells);
    @memset(grid_cells, .{});
    var grid: Grid = .{
        .columns = columns,
        .rows = rows,
        .cells = grid_cells,
        .cell_width = cell_w,
        .cell_height = cell_h,
        .left = 0,
        .top = top,
        .width = width,
        .height = height,
    };

    // The light on each pixel: the picture painted with every colour grey.
    const grey = try gpa.alloc(Rgb, target.albedo.len);
    defer gpa.free(grey);
    @memset(grey, .{ grey_level, grey_level, grey_level });
    var plain = target.*;
    plain.albedo = grey;
    const lit = try paint.finish(gpa, &plain, .{
        .look = .soft,
        .supersample = @intCast(ss),
        .outline = 0,
        .shadow = false,
        .transparent = true,
        .fog = 0,
        .occlusion = options.occlusion,
        .gloss = options.gloss,
        .lighting = options.lighting,
    });
    defer gpa.free(lit);

    var z_min = std.math.inf(f32);
    var z_max = -std.math.inf(f32);
    for (target.depth, target.id) |d, id| {
        if (id == raster.background) continue;
        z_min = @min(z_min, d);
        z_max = @max(z_max, d);
    }
    if (z_min > z_max) return grid;
    const z_range = @max(z_max - z_min, 1e-3);
    // A step in depth this large, in Angstroms, is an edge. It is larger
    // than where the ink of `toon` starts: a character is coarse, and the
    // creases within a cartoon would fill it with edges.
    const step = edge_step / @max(options.detail, 0.05);

    const tw = target.width;
    const th = target.height;
    const dark = isDarkPaper(options.paper);
    const ss_f: f32 = @floatFromInt(ss);
    for (0..rows) |row| {
        const y0f = (top + @as(f32, @floatFromInt(row)) * cell_h) * ss_f;
        const y0: usize = @intFromFloat(@max(@round(y0f), 0));
        const y1: usize = @min(@as(usize, @intFromFloat(@max(@round(y0f + cell_h * ss_f), 0))), th);
        for (0..columns) |column| {
            const x0f = @as(f32, @floatFromInt(column)) * cell_w * ss_f;
            const x0: usize = @intFromFloat(@round(x0f));
            const x1: usize = @min(@as(usize, @intFromFloat(@round(x0f + cell_w * ss_f))), tw);
            if (x1 <= x0 or y1 <= y0) continue;
            var covered: f32 = 0;
            var color: [3]f32 = .{ 0, 0, 0 };
            var depth: f32 = 0;
            // The structure tensor of the edges' normals, and how many
            // samples and how low in the cell they lie.
            var jxx: f32 = 0;
            var jyy: f32 = 0;
            var jxy: f32 = 0;
            var edge_count: f32 = 0;
            var edge_y: f32 = 0;
            for (y0..y1) |y| {
                for (x0..x1) |x| {
                    const i = y * tw + x;
                    const id = target.id[i];
                    if (id == raster.background) continue;
                    covered += 1;
                    for (0..3) |k| color[k] += @floatFromInt(target.albedo[i][k]);
                    depth += target.depth[i];
                    if (!options.edges) continue;
                    // The normal of an edge points to its other side: the
                    // neighbours that are background, or nearer by a step,
                    // or of another object and nearer at all.
                    var nx: f32 = 0;
                    var ny: f32 = 0;
                    const d = target.depth[i];
                    for ([_][2]i32{ .{ 1, 0 }, .{ -1, 0 }, .{ 0, 1 }, .{ 0, -1 }, .{ 1, 1 }, .{ -1, -1 }, .{ 1, -1 }, .{ -1, 1 } }) |o| {
                        const xx = @as(i64, @intCast(x)) + o[0];
                        const yy = @as(i64, @intCast(y)) + o[1];
                        if (xx < 0 or yy < 0 or xx >= tw or yy >= th) continue;
                        const j = @as(usize, @intCast(yy)) * tw + @as(usize, @intCast(xx));
                        const other = target.id[j];
                        const beyond = other == raster.background or target.depth[j] - d > step;
                        if (!beyond) continue;
                        nx += @floatFromInt(o[0]);
                        ny += @floatFromInt(o[1]);
                    }
                    const length = @sqrt(nx * nx + ny * ny);
                    if (length < 1e-3) continue;
                    nx /= length;
                    ny /= length;
                    jxx += nx * nx;
                    jyy += ny * ny;
                    jxy += nx * ny;
                    edge_count += 1;
                    edge_y += (@as(f32, @floatFromInt(y)) + 0.5 - y0f) / (cell_h * ss_f);
                }
            }
            const total: f32 = @floatFromInt((x1 - x0) * (y1 - y0));
            const share = covered / total;
            if (share < 0.12) continue;
            for (&color) |*c| c.* /= covered;
            depth /= covered;

            // The light, from the grey picture's pixels in the cell.
            var light: f32 = 0;
            var weight: f32 = 0;
            const px0 = x0 / ss;
            const px1 = @max((x1 + ss - 1) / ss, px0 + 1);
            const py0 = y0 / ss;
            const py1 = @max((y1 + ss - 1) / ss, py0 + 1);
            for (py0..@min(py1, height)) |py| {
                for (px0..@min(px1, width)) |px| {
                    const p = lit[(py * width + px) * 4 ..][0..4];
                    const a: f32 = @as(f32, @floatFromInt(p[3])) / 255;
                    light += a * @as(f32, @floatFromInt(p[0])) / grey_level;
                    weight += a;
                }
            }
            if (weight > 0) light /= weight;
            var tone = std.math.clamp((light - tone_low) / (tone_high - tone_low), 0, 1);
            tone = std.math.clamp(0.5 + (tone - 0.5) * options.contrast, 0, 1);
            // Far is fainter.
            const far = (z_max - depth) / z_range * std.math.clamp(options.fog, 0, 1);
            tone *= 1 - far;

            var cell: Cell = .{};
            // A cell the silhouette runs through, partly covered, is an
            // edge where the edge in it runs one way: a thin tube becomes a
            // line of edges along its course. A covered cell is one only
            // where a long step in depth crosses it, and the rest are tone.
            const coherent = coherence(jxx, jyy, jxy);
            const partial = share < 0.8;
            const enough = edge_count >= (if (partial) @as(f32, 0.25) else 0.6) * cell_w * ss_f;
            if (enough and coherent > (if (partial) @as(f32, 0.3) else 0.5)) {
                cell.char = edgeChar(jxx, jyy, jxy, edge_y / edge_count);
            } else {
                // Less of the cell covered is less ink.
                const amount = if (dark) tone else 1 - tone;
                const inked = amount * @min(share / 0.6, 1);
                const index: usize = @intFromFloat(@round(inked * @as(f32, ramp.len - 1)));
                cell.char = ramp[@min(index, ramp.len - 1)];
            }
            const is_edge = std.mem.indexOfScalar(u8, edge_chars, cell.char) != null;
            cell.rgb = shaded(color, tone, far, dark, options, is_edge);
            grid.cells[row * columns + column] = cell;
        }
    }
    return grid;
}

/// The step in depth, in Angstroms, that is an edge at `detail` 1.
const edge_step: f32 = 3;

/// The grey every colour is painted in to read the light.
const grey_level: f32 = 180;

/// The light, as a share of the grey, that is the least and the most tone.
const tone_low: f32 = 0.25;
const tone_high: f32 = 1.0;

/// How much the edges in a cell run one way: 0 for none or every way, 1
/// for one.
fn coherence(jxx: f32, jyy: f32, jxy: f32) f32 {
    const sum = jxx + jyy;
    if (sum <= 0) return 0;
    return @sqrt((jxx - jyy) * (jxx - jyy) + 4 * jxy * jxy) / sum;
}

/// The character of an edge whose normals have the structure tensor given,
/// `low` of the way down its cell (0 is the top).
fn edgeChar(jxx: f32, jyy: f32, jxy: f32, low: f32) u8 {
    // The normals' direction, in the picture's rows (y down), and the
    // edge's at a right angle to it, as an angle up from the right.
    const normal = 0.5 * std.math.atan2(2 * jxy, jxx - jyy);
    var angle = std.math.radiansToDegrees(-(normal + std.math.pi / 2.0));
    angle = @mod(angle, 180);
    // A `/` in a cell twice as high as it is wide stands at about 63
    // degrees; the bins are about halfway between the characters.
    if (angle < 25 or angle >= 155) return if (low > 0.62) '_' else '-';
    if (angle < 72) return '/';
    if (angle < 108) return '|';
    return '\\';
}

/// The colour of a cell's character.
fn shaded(color: [3]f32, tone: f32, far: f32, dark: bool, options: Options, edge: bool) Rgb {
    if (edge) if (options.ink) |given| return given;
    var c = color;
    // Toward grey for less saturation.
    const grey = 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
    const s = std.math.clamp(options.saturation, 0, 5);
    for (&c) |*v| v.* = std.math.clamp(grey + (v.* - grey) * s, 0, 255);
    const ground: [3]f32 = if (options.paper) |p| .{ @floatFromInt(p[0]), @floatFromInt(p[1]), @floatFromInt(p[2]) } else .{ paper[0], paper[1], paper[2] };
    if (dark) {
        // Lit colour on dark paper, dimmer in the shade and far off.
        const lift: f32 = if (edge) 1.0 else 0.62 + 0.38 * tone;
        for (&c) |*v| v.* *= lift;
    } else {
        // Darker colour on light paper, to stand out from it.
        const keep: f32 = if (edge) 0.45 else 0.55 + 0.25 * tone;
        for (&c) |*v| v.* *= keep;
    }
    var out: Rgb = undefined;
    for (&out, c, ground) |*o, v, g| o.* = @intFromFloat(std.math.clamp(v + (g - v) * far * 0.6 + 0.5, 0, 255));
    return out;
}

/// How colour is written with text.
pub const TextColor = enum {
    /// Characters alone.
    none,
    /// The 256 colours of xterm.
    ansi256,
    /// 24-bit colour.
    truecolor,
};

/// Writes the grid as lines of text, without the blank lines above and
/// below it and without the spaces that end a line.
pub fn writeText(w: *std.Io.Writer, grid: *const Grid, color: TextColor) std.Io.Writer.Error!void {
    var first: usize = grid.rows;
    var last: usize = 0;
    for (0..grid.rows) |row| {
        if (lineEnd(grid, row) == 0) continue;
        first = @min(first, row);
        last = row;
    }
    if (first > last) return;
    for (first..last + 1) |row| {
        const end = lineEnd(grid, row);
        var current: ?Rgb = null;
        for (0..end) |column| {
            const cell = grid.at(column, row);
            if (color != .none and cell.char != ' ') {
                if (current == null or !std.mem.eql(u8, &current.?, &cell.rgb)) {
                    try writeColor(w, cell.rgb, color);
                    current = cell.rgb;
                }
            }
            try w.writeByte(cell.char);
        }
        if (current != null) try w.writeAll("\x1b[0m");
        try w.writeByte('\n');
    }
}

/// How many characters of `row` there are up to its last that is not a
/// space.
fn lineEnd(grid: *const Grid, row: usize) usize {
    var end: usize = grid.columns;
    while (end > 0 and grid.at(end - 1, row).char == ' ') end -= 1;
    return end;
}

/// The escape that sets the colour of what follows to `rgb`.
pub fn writeColor(w: *std.Io.Writer, rgb: Rgb, color: TextColor) std.Io.Writer.Error!void {
    switch (color) {
        .none => {},
        .truecolor => try w.print("\x1b[38;2;{d};{d};{d}m", .{ rgb[0], rgb[1], rgb[2] }),
        .ansi256 => try w.print("\x1b[38;5;{d}m", .{xterm256(rgb)}),
    }
}

/// The nearest of the 256 colours of xterm, from its 6 by 6 by 6 cube and
/// its 24 greys.
pub fn xterm256(rgb: Rgb) u8 {
    const levels = [_]u8{ 0, 95, 135, 175, 215, 255 };
    var cube: [3]u8 = undefined;
    var cube_rgb: [3]i32 = undefined;
    for (rgb, &cube, &cube_rgb) |v, *index, *level| {
        var best: usize = 0;
        for (levels, 0..) |l, k| {
            if (@abs(@as(i32, l) - @as(i32, v)) < @abs(@as(i32, levels[best]) - @as(i32, v))) best = k;
        }
        index.* = @intCast(best);
        level.* = levels[best];
    }
    const mean: i32 = @divTrunc(@as(i32, rgb[0]) + rgb[1] + rgb[2], 3);
    const grey_index: i32 = std.math.clamp(@divTrunc(mean - 8 + 5, 10), 0, 23);
    const grey_level_ = 8 + 10 * grey_index;
    const distance = struct {
        fn of(a: Rgb, b: [3]i32) i32 {
            var sum: i32 = 0;
            for (a, b) |x, y| sum += (@as(i32, x) - y) * (@as(i32, x) - y);
            return sum;
        }
    }.of;
    const cube_index: u8 = 16 + 36 * cube[0] + 6 * cube[1] + cube[2];
    if (distance(rgb, .{ grey_level_, grey_level_, grey_level_ }) < distance(rgb, cube_rgb)) return @intCast(232 + grey_index);
    return cube_index;
}

/// The font families an SVG names for its characters, Noto Sans Mono
/// first, as the PNG is drawn in.
const families = "'Noto Sans Mono', 'DejaVu Sans Mono', Menlo, Consolas, monospace";

/// Writes the grid as an SVG of the picture's size: a `<text>` element a
/// row, held to the width of the grid, with a `<tspan>` for each run of one
/// colour, so that the rows can be copied as text.
pub fn writeSvg(w: *std.Io.Writer, grid: *const Grid, background: ?Rgb) std.Io.Writer.Error!void {
    return writeSvgAt(w, grid, background, null);
}

/// `writeSvg`, its width and height in millimetres at `dpi` where given
/// (`svg.writeOpen`).
pub fn writeSvgAt(w: *std.Io.Writer, grid: *const Grid, background: ?Rgb, dpi: ?f32) std.Io.Writer.Error!void {
    try @import("svg.zig").writeOpen(w, grid.width, grid.height, dpi);
    if (background) |bg| try w.print("<rect width=\"100%\" height=\"100%\" fill=\"#{x:0>2}{x:0>2}{x:0>2}\"/>\n", .{ bg[0], bg[1], bg[2] });
    const size = fontSize(grid);
    try w.print("<g font-family=\"{s}\" font-size=\"{d:.2}\" xml:space=\"preserve\">\n", .{ families, size });
    for (0..grid.rows) |row| {
        const end = lineEnd(grid, row);
        if (end == 0) continue;
        const baseline = baselineOf(grid, row);
        // Held to the grid's width, the row's characters stay in their
        // columns in any monospace font.
        try w.print("<text x=\"{d:.2}\" y=\"{d:.2}\" textLength=\"{d:.2}\" lengthAdjust=\"spacing\">", .{ grid.left, baseline, grid.cell_width * @as(f32, @floatFromInt(end)) });
        var current: ?Rgb = null;
        var open = false;
        for (0..end) |column| {
            const cell = grid.at(column, row);
            if (cell.char != ' ' and (current == null or !std.mem.eql(u8, &current.?, &cell.rgb))) {
                if (open) try w.writeAll("</tspan>");
                try w.print("<tspan fill=\"#{x:0>2}{x:0>2}{x:0>2}\">", .{ cell.rgb[0], cell.rgb[1], cell.rgb[2] });
                open = true;
                current = cell.rgb;
            }
            switch (cell.char) {
                '<' => try w.writeAll("&lt;"),
                '>' => try w.writeAll("&gt;"),
                '&' => try w.writeAll("&amp;"),
                else => |c| try w.writeByte(c),
            }
        }
        if (open) try w.writeAll("</tspan>");
        try w.writeAll("</text>\n");
    }
    try w.writeAll("</g>\n</svg>\n");
}

/// The size of the characters, in pixels to the em: a cell is as wide as
/// a character of Noto Sans Mono.
fn fontSize(grid: *const Grid) f32 {
    return grid.cell_width * text.mono.units_per_em / mono_advance;
}

/// The advance of every character of Noto Sans Mono.
const mono_advance: f32 = 600;

/// The baseline of `row`: the capitals stand in the middle of the cell.
fn baselineOf(grid: *const Grid, row: usize) f32 {
    const size = fontSize(grid);
    const middle = grid.top + (@as(f32, @floatFromInt(row)) + 0.5) * grid.cell_height;
    return middle + 0.5 * @as(f32, text.mono.cap_height) * size / text.mono.units_per_em;
}

/// The characters of the look, each at a small atlas's slot: the ramp,
/// then the edges. A cell's character is drawn as the slot it has here.
pub const chars = ramp ++ edge_chars;

/// Each character of `chars` filled as `paintOver` fills it, for a grid
/// whose cells are `cell_width` pixels wide: a square slot each, side by
/// side, its baseline origin at `origin` in its slot. `baseline` is how far
/// below the middle of its cell a row's baseline lies.
pub const Atlas = struct {
    slot: u32,
    origin: [2]i32,
    baseline: f32,
    /// Coverage, 0 to 255, `chars.len` slots wide and one high.
    cover: []u8,

    pub fn deinit(self: *Atlas, gpa: Allocator) void {
        gpa.free(self.cover);
    }
};

pub fn atlas(gpa: Allocator, cell_width: f32) Allocator.Error!Atlas {
    const size = cell_width * text.mono.units_per_em / mono_advance;
    const slot: u32 = @intFromFloat(@ceil(2.2 * size) + 4);
    const origin: [2]i32 = .{ @intFromFloat(@ceil(0.4 * size) + 2), @intFromFloat(@ceil(1.4 * size) + 2) };
    const width = slot * chars.len;
    const cover = try gpa.alloc(u8, @as(usize, width) * slot);
    errdefer gpa.free(cover);
    @memset(cover, 0);
    for (chars, 0..) |char, k| {
        var path: text.Path = .{};
        defer path.deinit(gpa);
        try path.monoText(gpa, &.{char}, 0, 0, size);
        var mask = try text.Mask.fill(gpa, &path);
        defer mask.deinit(gpa);
        for (0..mask.h) |my| {
            const y = origin[1] + mask.y + @as(i32, @intCast(my));
            if (y < 0 or y >= slot) continue;
            for (0..mask.w) |mx| {
                const x = origin[0] + mask.x + @as(i32, @intCast(mx));
                if (x < 0 or x >= slot) continue;
                const at = @as(usize, @intCast(y)) * width + k * slot + @as(usize, @intCast(x));
                cover[at] = @intFromFloat(std.math.clamp(mask.cover[my * mask.w + mx] * 255 + 0.5, 0, 255));
            }
        }
    }
    return .{ .slot = slot, .origin = origin, .baseline = 0.5 * @as(f32, text.mono.cap_height) * size / text.mono.units_per_em, .cover = cover };
}

/// Paints the grid's characters in Noto Sans Mono over `rgba` (straight
/// alpha, the grid's size), which holds the paper.
pub fn paintOver(gpa: Allocator, rgba: []u8, grid: *const Grid) Allocator.Error!void {
    const size = fontSize(grid);
    // Each character is filled once, at the top left, and laid where it
    // is wanted to the pixel.
    var masks: [128]?text.Mask = @splat(null);
    defer for (&masks) |*m| if (m.*) |*mask| mask.deinit(gpa);
    for (0..grid.rows) |row| {
        const baseline = baselineOf(grid, row);
        for (0..grid.columns) |column| {
            const cell = grid.at(column, row);
            if (cell.char == ' ' or cell.char >= 128) continue;
            if (masks[cell.char] == null) {
                var path: text.Path = .{};
                defer path.deinit(gpa);
                try path.monoText(gpa, &.{cell.char}, 0, 0, size);
                masks[cell.char] = try text.Mask.fill(gpa, &path);
            }
            var mask = masks[cell.char].?;
            mask.x += @intFromFloat(@round(grid.left + @as(f32, @floatFromInt(column)) * grid.cell_width));
            mask.y += @intFromFloat(@round(baseline));
            mask.paint(rgba, grid.width, grid.height, cell.rgb, 1);
        }
    }
}

test "the ramp and the edges are told apart" {
    for (ramp) |c| try std.testing.expect(std.mem.indexOfScalar(u8, edge_chars, c) == null);
    // A level edge low in its cell is `_`, high in it `-`.
    try std.testing.expectEqual(@as(u8, '_'), edgeChar(0, 1, 0, 0.9));
    try std.testing.expectEqual(@as(u8, '-'), edgeChar(0, 1, 0, 0.1));
    // A normal along x is a standing edge.
    try std.testing.expectEqual(@as(u8, '|'), edgeChar(1, 0, 0, 0.5));
    // Normals toward the lower right (y down) are of an edge that runs up
    // to the right: `/`.
    try std.testing.expectEqual(@as(u8, '/'), edgeChar(0.5, 0.5, 0.5, 0.5));
    try std.testing.expectEqual(@as(u8, '\\'), edgeChar(0.5, 0.5, -0.5, 0.5));
}

test "the nearest xterm colour" {
    try std.testing.expectEqual(@as(u8, 196), xterm256(.{ 255, 0, 0 }));
    try std.testing.expectEqual(@as(u8, 16), xterm256(.{ 0, 0, 0 }));
    try std.testing.expectEqual(@as(u8, 231), xterm256(.{ 255, 255, 255 }));
    try std.testing.expectEqual(@as(u8, 244), xterm256(.{ 128, 128, 128 }));
}

test "a disc is a ring of edges round a filled middle" {
    const gpa = std.testing.allocator;
    const w = 160;
    const h = 160;
    var target = try Target.init(gpa, w, h);
    defer target.deinit(gpa);
    for (0..h) |y| {
        for (0..w) |x| {
            const dx = @as(f32, @floatFromInt(x)) + 0.5 - 80;
            const dy = @as(f32, @floatFromInt(y)) + 0.5 - 80;
            const r2 = (dx * dx + dy * dy) / (60 * 60);
            if (r2 > 1) continue;
            const i = y * w + x;
            const z = @sqrt(1 - r2);
            target.id[i] = 1;
            target.depth[i] = 30 * z;
            target.normal[i] = .{ dx / 60, -dy / 60, z };
            target.albedo[i] = .{ 200, 60, 60 };
        }
    }
    var grid = try cells(gpa, &target, w, h, .{ .supersample = 1, .columns = 20 });
    defer grid.deinit(gpa);
    try std.testing.expectEqual(@as(u32, 20), grid.columns);
    try std.testing.expectEqual(@as(u32, 10), grid.rows);
    var buffer: [64]u8 = undefined;
    // The middle row: edges at both ends, tone between, nothing outside.
    const middle = grid.line(&buffer, 5);
    try std.testing.expectEqual(@as(u8, ' '), middle[0]);
    try std.testing.expect(std.mem.indexOfScalar(u8, "|/\\", middle[2]) != null);
    try std.testing.expect(std.mem.indexOfScalar(u8, ramp, middle[10]) != null);
    try std.testing.expect(std.mem.indexOfScalar(u8, "|/\\", middle[17]) != null);
    // The colour is the disc's, lit.
    try std.testing.expect(grid.at(10, 5).rgb[0] > grid.at(10, 5).rgb[2]);

    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    try writeText(&out.writer, &grid, .none);
    // No blank lines above or below and no spaces at the ends of lines.
    const written = out.written();
    try std.testing.expect(written[0] != '\n');
    try std.testing.expect(std.mem.indexOf(u8, written, " \n") == null);
    try std.testing.expect(std.mem.indexOfScalar(u8, written, 0x1b) == null);
    out.clearRetainingCapacity();
    try writeText(&out.writer, &grid, .truecolor);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "\x1b[38;2;") != null);
    try std.testing.expect(std.mem.endsWith(u8, out.written(), "\x1b[0m\n"));
    out.clearRetainingCapacity();
    try writeSvg(&out.writer, &grid, paper);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "<tspan fill=\"#") != null);
}

test "the atlas holds every character whole in its slot" {
    const gpa = std.testing.allocator;
    for ([_]f32{ 4, 8, 16, 24 }) |cell| {
        var made = try atlas(gpa, cell);
        defer made.deinit(gpa);
        const width = made.slot * chars.len;
        for (0..chars.len) |k| {
            var sum: usize = 0;
            for (0..made.slot) |y| {
                for (0..made.slot) |x| {
                    const v = made.cover[y * width + k * made.slot + x];
                    sum += v;
                    // Nothing at the slot's border: the character is whole.
                    if (x == 0 or y == 0 or x == made.slot - 1 or y == made.slot - 1) try std.testing.expectEqual(@as(u8, 0), v);
                }
            }
            try std.testing.expect(sum > 0);
        }
    }
}
