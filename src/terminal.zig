//! Pictures shown in a terminal, the best way it has: an image through the
//! kitty graphics protocol, iTerm2's inline images or sixel, else the
//! picture as lines of Unicode Braille dots in colour (`braille.zig`), else
//! the `ascii` look in ANSI colour; half blocks, the pixels two to a
//! character, when asked for. Which one a terminal has is told from its
//! environment, as no terminal is asked; `--terminal` names one instead.
//!
//! The protocols, as written here:
//!
//! - kitty (https://sw.kovidgoyal.net/kitty/graphics-protocol/): the PNG,
//!   base64, in chunks of at most 4096 bytes, each `ESC _ G <keys> ;
//!   <chunk> ESC \`. The first has `a=T` (transmit and show), `f=100`
//!   (PNG), `q=2` (no reply), `c=<columns>` (shown over that many columns,
//!   the rows following from the image's shape) and `m=1`; the others
//!   `m=1` but for the last, `m=0`.
//! - iTerm2 (https://iterm2.com/documentation-images.html): `ESC ] 1337 ;
//!   File = inline=1;size=<bytes>;width=<columns>;preserveAspectRatio=1 :
//!   <base64 PNG> BEL`.
//! - sixel (DEC's VT330/VT340 graphics, as xterm and foot read it):
//!   `ESC P 0;1;0 q`, the second parameter 1 leaving the pixels of no
//!   colour as they are, then `"1;1;<width>;<height>`, the colours as
//!   `#<n>;2;<r>;<g>;<b>` in percent, and the pixels in bands six rows
//!   high: for each colour in the band `#<n>` and a character for each
//!   column, 63 plus a bit for each row the colour has there (the top row
//!   the lowest bit), runs written `!<count><char>`; `$` returns to the
//!   band's start and `-` goes to the next band; `ESC \` ends it.
//! - half blocks: a character cell holds two pixels, one above the other:
//!   `▀` in the upper's colour on the lower's, or on the terminal's own
//!   background where the lower is empty, `▄` where only the lower has one.

const std = @import("std");
const builtin = @import("builtin");
const zdepict = @import("zdepict");
const cli = @import("cli.zig");

const Allocator = std.mem.Allocator;
const Rgb = zdepict.style.Rgb;
const TextColor = zdepict.ascii.TextColor;
pub const Mode = cli.Terminal;

/// The terminal's size in characters, and of a character in pixels where
/// the terminal says (0 where not).
pub const Size = struct {
    columns: u32 = 80,
    rows: u32 = 24,
    cell_width: u32 = 0,
    cell_height: u32 = 0,
};

/// The size of the terminal standard output is: from the terminal itself
/// (TIOCGWINSZ), else `COLUMNS` and `LINES`, else 80 by 24.
pub fn sizeOf(environ: *const std.process.Environ.Map) Size {
    var size: Size = .{};
    if (environ.get("COLUMNS")) |text| size.columns = std.fmt.parseInt(u32, text, 10) catch size.columns;
    if (environ.get("LINES")) |text| size.rows = std.fmt.parseInt(u32, text, 10) catch size.rows;
    if (builtin.os.tag != .windows and builtin.os.tag != .wasi) {
        // The system's ioctl itself: through `std.Io`'s `device_io_control`
        // the call failed with ENOTTY from the second time on in `show -i`,
        // which reads the size before each picture.
        var ws: std.posix.winsize = .{ .row = 0, .col = 0, .xpixel = 0, .ypixel = 0 };
        const rc = std.posix.system.ioctl(std.Io.File.stdout().handle, @bitCast(@as(u32, @intCast(std.posix.T.IOCGWINSZ))), @intFromPtr(&ws));
        if (std.posix.errno(rc) == .SUCCESS and ws.col > 0 and ws.row > 0) {
            size.columns = ws.col;
            size.rows = ws.row;
            size.cell_width = ws.xpixel / ws.col;
            size.cell_height = ws.ypixel / ws.row;
        }
    }
    size.columns = std.math.clamp(size.columns, 8, 1000);
    size.rows = std.math.clamp(size.rows, 4, 1000);
    return size;
}

fn eql(a: ?[]const u8, b: []const u8) bool {
    return if (a) |text| std.mem.eql(u8, text, b) else false;
}

fn startsWith(a: ?[]const u8, b: []const u8) bool {
    return if (a) |text| std.mem.startsWith(u8, text, b) else false;
}

/// The best way the terminal standard output is shows a picture, told
/// from its environment.
pub fn detect(environ: *const std.process.Environ.Map) Mode {
    const term = environ.get("TERM");
    const program = environ.get("TERM_PROGRAM");
    if (eql(term, "dumb")) return .ascii;
    const truecolor = eql(environ.get("COLORTERM"), "truecolor") or eql(environ.get("COLORTERM"), "24bit");
    // Within tmux or screen an image would need passing through: blocks
    // are drawn by any of them.
    const multiplexed = environ.get("TMUX") != null or startsWith(term, "screen") or startsWith(term, "tmux");
    if (!multiplexed) {
        if (environ.get("KITTY_WINDOW_ID") != null or eql(term, "xterm-kitty") or
            eql(program, "ghostty") or eql(term, "xterm-ghostty") or environ.get("KONSOLE_VERSION") != null) return .kitty;
        if (eql(program, "iTerm.app") or eql(environ.get("LC_TERMINAL"), "iTerm2") or eql(program, "WezTerm")) return .iterm;
        if (startsWith(term, "foot") or startsWith(term, "mlterm") or startsWith(term, "contour") or
            (if (term) |t| std.mem.indexOf(u8, t, "sixel") != null else false)) return .sixel;
    }
    if (truecolor or eql(program, "iTerm.app") or eql(program, "WezTerm") or eql(program, "vscode") or
        environ.get("WT_SESSION") != null or environ.get("KITTY_WINDOW_ID") != null) return .braille;
    return .ascii;
}

/// Whether the terminal's background is dark, from `COLORFGBG` (as rxvt,
/// Konsole and iTerm2 set it: the foreground and background colour
/// numbers, such as `15;0`) where it is set, else dark, as most are.
pub fn isDark(environ: *const std.process.Environ.Map) bool {
    const text = environ.get("COLORFGBG") orelse return true;
    const last = std.mem.lastIndexOfScalar(u8, text, ';') orelse return true;
    const background = std.fmt.parseInt(u8, text[last + 1 ..], 10) catch return true;
    return !(background == 7 or background >= 9);
}

/// The colour a terminal is written in: none where `NO_COLOR` is set or
/// the terminal is dumb, 24-bit where it says it has it, else xterm's 256.
pub fn colorOf(environ: *const std.process.Environ.Map) TextColor {
    if (environ.get("NO_COLOR")) |text| if (text.len > 0) return .none;
    if (eql(environ.get("TERM"), "dumb")) return .none;
    if (eql(environ.get("COLORTERM"), "truecolor") or eql(environ.get("COLORTERM"), "24bit")) return .truecolor;
    const program = environ.get("TERM_PROGRAM");
    if (eql(program, "iTerm.app") or eql(program, "WezTerm") or eql(program, "vscode") or eql(program, "ghostty") or
        environ.get("KITTY_WINDOW_ID") != null or environ.get("WT_SESSION") != null) return .truecolor;
    return .ansi256;
}

/// The size, in pixels, of a character of a terminal that does not say.
pub const guessed_cell: [2]u32 = .{ 10, 20 };

/// Writes `png` to be shown through the kitty graphics protocol over
/// `columns` columns.
pub fn writeKitty(w: *std.Io.Writer, png: []const u8, columns: u32) std.Io.Writer.Error!void {
    const encoder = std.base64.standard.Encoder;
    // 3072 bytes of PNG are 4096 of base64.
    const piece = 3072;
    var at: usize = 0;
    var first = true;
    while (true) {
        const end = @min(at + piece, png.len);
        const more = end < png.len;
        if (first) {
            try w.print("\x1b_Ga=T,f=100,q=2,c={d},m={d};", .{ columns, @intFromBool(more) });
        } else {
            try w.print("\x1b_Gm={d};", .{@intFromBool(more)});
        }
        var buffer: [4096]u8 = undefined;
        try w.writeAll(encoder.encode(&buffer, png[at..end]));
        try w.writeAll("\x1b\\");
        first = false;
        at = end;
        if (!more) break;
    }
    try w.writeByte('\n');
}

/// Writes `png` as an inline image of iTerm2, `columns` columns wide.
pub fn writeIterm(w: *std.Io.Writer, png: []const u8, columns: u32) std.Io.Writer.Error!void {
    try w.print("\x1b]1337;File=inline=1;size={d};width={d};preserveAspectRatio=1:", .{ png.len, columns });
    const encoder = std.base64.standard.Encoder;
    var at: usize = 0;
    while (at < png.len) {
        const end = @min(at + 3072, png.len);
        var buffer: [4096]u8 = undefined;
        try w.writeAll(encoder.encode(&buffer, png[at..end]));
        at = end;
    }
    try w.writeAll("\x07\n");
}

/// Writes straight-alpha `rgba`, `width` by `height`, as sixel. Pixels
/// that are more than half transparent are left out, so that the
/// terminal's background shows.
pub fn writeSixel(gpa: Allocator, w: *std.Io.Writer, rgba: []const u8, width: u32, height: u32) (Allocator.Error || std.Io.Writer.Error)!void {
    // The colours: at most 255, with one for what is left out.
    const flat = try gpa.dupe(u8, rgba);
    defer gpa.free(flat);
    for (0..flat.len / 4) |i| flat[i * 4 + 3] = if (flat[i * 4 + 3] >= 128) 255 else 0;
    var reduced = try zdepict.quantize.reduce(gpa, flat, 255);
    defer reduced.deinit(gpa);
    try w.print("\x1bP0;1;0q\"1;1;{d};{d}", .{ width, height });
    for (reduced.palette, 0..) |c, n| {
        if (c[3] < 128) continue;
        try w.print("#{d};2;{d};{d};{d}", .{ n, percent(c[0]), percent(c[1]), percent(c[2]) });
    }
    const used = try gpa.alloc(bool, reduced.palette.len);
    defer gpa.free(used);
    const row_bits = try gpa.alloc(u8, width);
    defer gpa.free(row_bits);
    var band: u32 = 0;
    while (band < height) : (band += 6) {
        const rows = @min(6, height - band);
        @memset(used, false);
        for (0..rows) |dy| {
            for (0..width) |x| used[reduced.indices[(band + dy) * width + x]] = true;
        }
        var first = true;
        for (used, 0..) |is_used, n| {
            if (!is_used or reduced.palette[n][3] < 128) continue;
            @memset(row_bits, 0);
            for (0..rows) |dy| {
                for (0..width) |x| {
                    if (reduced.indices[(band + dy) * width + x] == n) row_bits[x] |= @as(u8, 1) << @intCast(dy);
                }
            }
            // A colour's trailing columns of nothing are left off.
            var end: usize = width;
            while (end > 0 and row_bits[end - 1] == 0) end -= 1;
            if (end == 0) continue;
            if (!first) try w.writeByte('$');
            first = false;
            try w.print("#{d}", .{n});
            var x: usize = 0;
            while (x < end) {
                var run: usize = 1;
                while (x + run < end and row_bits[x + run] == row_bits[x]) run += 1;
                const char = 63 + row_bits[x];
                if (run > 3) {
                    try w.print("!{d}{c}", .{ run, char });
                } else {
                    for (0..run) |_| try w.writeByte(char);
                }
                x += run;
            }
        }
        try w.writeByte('-');
    }
    try w.writeAll("\x1b\\\n");
}

fn percent(v: u8) u32 {
    return (@as(u32, v) * 100 + 127) / 255;
}

/// Writes straight-alpha `rgba`, `width` by `height`, as lines of half
/// blocks, two pixels to a character, in `color` (not `none`).
pub fn writeBlocks(w: *std.Io.Writer, rgba: []const u8, width: u32, height: u32, color: TextColor) std.Io.Writer.Error!void {
    const Pixel = ?Rgb;
    const pixelAt = struct {
        fn of(data: []const u8, wide: u32, high: u32, x: usize, y: usize) Pixel {
            if (y >= high) return null;
            const p = data[(y * wide + x) * 4 ..][0..4];
            return if (p[3] >= 128) .{ p[0], p[1], p[2] } else null;
        }
    }.of;
    // Rows of nothing above and below are left out.
    const rows = (height + 1) / 2;
    var first: usize = rows;
    var last: usize = 0;
    for (0..rows) |row| {
        for (0..width) |x| {
            if (pixelAt(rgba, width, height, x, 2 * row) != null or pixelAt(rgba, width, height, x, 2 * row + 1) != null) {
                first = @min(first, row);
                last = row;
                break;
            }
        }
    }
    if (first > last) return;
    for (first..last + 1) |row| {
        var end: usize = width;
        while (end > 0 and pixelAt(rgba, width, height, end - 1, 2 * row) == null and pixelAt(rgba, width, height, end - 1, 2 * row + 1) == null) end -= 1;
        var fg: Pixel = null;
        var bg: Pixel = null;
        var plain = true;
        for (0..end) |x| {
            const top = pixelAt(rgba, width, height, x, 2 * row);
            const bottom = pixelAt(rgba, width, height, x, 2 * row + 1);
            if (top == null and bottom == null) {
                if (!plain) try w.writeAll("\x1b[0m");
                plain = true;
                fg = null;
                bg = null;
                try w.writeByte(' ');
                continue;
            }
            // `▀` where the top has a colour, `▄` where only the bottom has.
            const ink = top orelse bottom.?;
            const under: Pixel = if (top != null) bottom else null;
            if (fg == null or !std.mem.eql(u8, &fg.?, &ink)) {
                try setColor(w, ink, color, false);
                fg = ink;
            }
            if (under) |u| {
                if (bg == null or !std.mem.eql(u8, &bg.?, &u)) {
                    try setColor(w, u, color, true);
                    bg = u;
                }
            } else if (bg != null) {
                try w.writeAll("\x1b[49m");
                bg = null;
            }
            plain = false;
            try w.writeAll(if (top != null) "\u{2580}" else "\u{2584}");
        }
        if (!plain) try w.writeAll("\x1b[0m");
        try w.writeByte('\n');
    }
}

fn setColor(w: *std.Io.Writer, rgb: Rgb, color: TextColor, background: bool) std.Io.Writer.Error!void {
    const layer: u8 = if (background) 48 else 38;
    switch (color) {
        .none, .truecolor => try w.print("\x1b[{d};2;{d};{d};{d}m", .{ layer, rgb[0], rgb[1], rgb[2] }),
        .ansi256 => try w.print("\x1b[{d};5;{d}m", .{ layer, zdepict.ascii.xterm256(rgb) }),
    }
}

/// `rgba`, `width` by `height`, shrunk `k` times each way, averaged in
/// premultiplied alpha. The caller owns the result.
pub fn shrink(gpa: Allocator, rgba: []const u8, width: u32, height: u32, k: u32) Allocator.Error!struct { rgba: []u8, width: u32, height: u32 } {
    const out_w = (width + k - 1) / k;
    const out_h = (height + k - 1) / k;
    const out = try gpa.alloc(u8, @as(usize, out_w) * out_h * 4);
    for (0..out_h) |oy| {
        for (0..out_w) |ox| {
            var sum: [4]f32 = .{ 0, 0, 0, 0 };
            var n: f32 = 0;
            for (oy * k..@min(oy * k + k, height)) |y| {
                for (ox * k..@min(ox * k + k, width)) |x| {
                    const p = rgba[(y * width + x) * 4 ..][0..4];
                    const a: f32 = @floatFromInt(p[3]);
                    for (0..3) |c| sum[c] += @as(f32, @floatFromInt(p[c])) * a;
                    sum[3] += a;
                    n += 1;
                }
            }
            const o = out[(oy * out_w + ox) * 4 ..][0..4];
            for (0..3) |c| o[c] = if (sum[3] > 0) @intFromFloat(@min(sum[c] / sum[3] + 0.5, 255)) else 0;
            o[3] = @intFromFloat(@min(sum[3] / n + 0.5, 255));
        }
    }
    return .{ .rgba = out, .width = out_w, .height = out_h };
}

fn testEnv(pairs: []const [2][]const u8) !std.process.Environ.Map {
    var map: std.process.Environ.Map = .init(std.testing.allocator);
    for (pairs) |pair| try map.put(pair[0], pair[1]);
    return map;
}

test "the terminal is told from its environment" {
    const cases = [_]struct { Mode, []const [2][]const u8 }{
        .{ .kitty, &.{.{ "KITTY_WINDOW_ID", "1" }} },
        .{ .kitty, &.{.{ "TERM", "xterm-ghostty" }} },
        .{ .iterm, &.{ .{ "TERM_PROGRAM", "iTerm.app" }, .{ "TERM", "xterm-256color" } } },
        .{ .sixel, &.{.{ "TERM", "foot" }} },
        .{ .braille, &.{ .{ "TERM", "xterm-256color" }, .{ "COLORTERM", "truecolor" } } },
        .{ .braille, &.{ .{ "KITTY_WINDOW_ID", "1" }, .{ "TMUX", "/tmp/x" } } },
        .{ .ascii, &.{.{ "TERM", "xterm-256color" }} },
        .{ .ascii, &.{.{ "TERM", "dumb" }} },
    };
    for (cases) |case| {
        var map = try testEnv(case[1]);
        defer map.deinit();
        try std.testing.expectEqual(case[0], detect(&map));
    }
    var plain = try testEnv(&.{ .{ "NO_COLOR", "1" }, .{ "COLORTERM", "truecolor" } });
    defer plain.deinit();
    try std.testing.expectEqual(TextColor.none, colorOf(&plain));
}

test "a light background is told from COLORFGBG" {
    var env = try testEnv(&.{.{ "COLORFGBG", "0;15" }});
    defer env.deinit();
    try std.testing.expect(!isDark(&env));
    var dark = try testEnv(&.{.{ "COLORFGBG", "15;default;0" }});
    defer dark.deinit();
    try std.testing.expect(isDark(&dark));
    var unset = try testEnv(&.{});
    defer unset.deinit();
    try std.testing.expect(isDark(&unset));
}

test "kitty and iTerm2 escapes carry the PNG whole" {
    const gpa = std.testing.allocator;
    const png = try gpa.alloc(u8, 7000);
    defer gpa.free(png);
    for (png, 0..) |*b, i| b.* = @truncate(i * 31);
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    try writeKitty(&out.writer, png, 40);
    const written = out.written();
    try std.testing.expect(std.mem.startsWith(u8, written, "\x1b_Ga=T,f=100,q=2,c=40,m=1;"));
    // Three chunks, the last ending the transfer.
    try std.testing.expectEqual(@as(usize, 3), std.mem.count(u8, written, "\x1b_G"));
    try std.testing.expectEqual(@as(usize, 1), std.mem.count(u8, written, "\x1b_Gm=0;"));
    // The payload decodes to the PNG.
    var decoded: std.ArrayList(u8) = .empty;
    defer decoded.deinit(gpa);
    var parts = std.mem.splitSequence(u8, written, "\x1b\\");
    while (parts.next()) |part| {
        const start = std.mem.indexOfScalar(u8, part, ';') orelse continue;
        const text = part[start + 1 ..];
        const size = try std.base64.standard.Decoder.calcSizeForSlice(text);
        const at = decoded.items.len;
        try decoded.resize(gpa, at + size);
        try std.base64.standard.Decoder.decode(decoded.items[at..], text);
    }
    try std.testing.expectEqualSlices(u8, png, decoded.items);

    out.clearRetainingCapacity();
    try writeIterm(&out.writer, png, 40);
    const iterm = out.written();
    try std.testing.expect(std.mem.startsWith(u8, iterm, "\x1b]1337;File=inline=1;size=7000;width=40;preserveAspectRatio=1:"));
    try std.testing.expect(std.mem.endsWith(u8, iterm, "\x07\n"));
}

test "sixel bands and half blocks" {
    const gpa = std.testing.allocator;
    // 3 by 7: red on the top row, the rest empty but one blue pixel in
    // the second band.
    var rgba: [3 * 7 * 4]u8 = @splat(0);
    for (0..3) |x| rgba[x * 4 ..][0..4].* = .{ 255, 0, 0, 255 };
    rgba[(6 * 3 + 1) * 4 ..][0..4].* = .{ 0, 0, 255, 255 };
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    try writeSixel(gpa, &out.writer, &rgba, 3, 7);
    const sixel = out.written();
    try std.testing.expect(std.mem.startsWith(u8, sixel, "\x1bP0;1;0q\"1;1;3;7"));
    try std.testing.expect(std.mem.endsWith(u8, sixel, "\x1b\\\n"));
    // Two bands; red is the top row, bit 1: '@' three times.
    try std.testing.expectEqual(@as(usize, 2), std.mem.count(u8, sixel, "-"));
    try std.testing.expect(std.mem.indexOf(u8, sixel, "@@@") != null);
    try std.testing.expect(std.mem.indexOf(u8, sixel, ";2;100;0;0") != null);

    out.clearRetainingCapacity();
    try writeBlocks(&out.writer, &rgba, 3, 7, .truecolor);
    const blocks = out.written();
    // The first line is red tops over nothing; the rows of nothing go.
    try std.testing.expect(std.mem.startsWith(u8, blocks, "\x1b[38;2;255;0;0m\u{2580}\u{2580}\u{2580}\x1b[0m\n"));
    try std.testing.expect(std.mem.endsWith(u8, blocks, " \x1b[38;2;0;0;255m\u{2580}\x1b[0m\n"));
}
