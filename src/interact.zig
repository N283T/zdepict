//! `zdepict show -i`: the structure drawn in Braille (`braille.zig`) over
//! the whole terminal, turned and zoomed with keys until it is quit.
//!
//! The terminal is put in raw mode (no line editing, no echo, keys read
//! one by one, Ctrl-C read as a key) on its alternate screen with the
//! cursor hidden, and given back as it was however the loop ends. Each key
//! redraws the picture from the vector painter's scene for the new turn,
//! in place, and the size of the terminal is read again each time, so a
//! window made larger is filled at the next key.

const std = @import("std");
const builtin = @import("builtin");
const zdepict = @import("zdepict");
const terminal = @import("terminal.zig");

const Allocator = std.mem.Allocator;
const Mat3 = zdepict.vec.Mat3;

/// Degrees turned by an arrow key.
const step: f32 = 10;
/// The zoom of a `+` key; `-` undoes it.
const zoom_step: f32 = 1.25;

pub const Key = enum { left, right, up, down, roll_left, roll_right, zoom_in, zoom_out, reset, quit, other };

/// The key at the start of `bytes`, as read from a terminal in raw mode,
/// and how many bytes it takes: keys pressed quickly come in one read.
pub fn nextKey(bytes: []const u8) struct { Key, usize } {
    if (bytes.len == 0) return .{ .other, 0 };
    if (bytes.len >= 3 and bytes[0] == 0x1b and (bytes[1] == '[' or bytes[1] == 'O')) {
        // A sequence ends at its first letter or tilde, as `ESC [ 5 ~`.
        var end: usize = 2;
        while (end < bytes.len and !std.ascii.isAlphabetic(bytes[end]) and bytes[end] != '~') end += 1;
        const key: Key = if (end == 2) switch (bytes[2]) {
            'A' => .up,
            'B' => .down,
            'C' => .right,
            'D' => .left,
            else => .other,
        } else .other;
        return .{ key, @min(end + 1, bytes.len) };
    }
    return .{ keyOf(bytes[0..1]), 1 };
}

/// The key of one byte, or of a lone escape.
fn keyOf(bytes: []const u8) Key {
    if (bytes.len == 0) return .other;
    if (bytes.len >= 3 and bytes[0] == 0x1b) return nextKey(bytes)[0];
    return switch (bytes[0]) {
        'q', 'Q', 0x03, 0x04 => .quit,
        0x1b => if (bytes.len == 1) .quit else .other,
        'h', 'a', 'H', 'A' => .left,
        'l', 'd', 'L', 'D' => .right,
        'k', 'w', 'K', 'W' => .up,
        'j', 's', 'J', 'S' => .down,
        ',', '<', 'z', 'Z' => .roll_left,
        '.', '>', 'x', 'X' => .roll_right,
        '+', '=' => .zoom_in,
        '-', '_' => .zoom_out,
        'r', 'R', '0' => .reset,
        else => .other,
    };
}

/// `a` then `b`: the turn that applies `b` after `a`.
fn after(b: Mat3, a: Mat3) Mat3 {
    var out: Mat3 = undefined;
    for (0..3) |i| for (0..3) |j| {
        out[i][j] = b[i][0] * a[0][j] + b[i][1] * a[1][j] + b[i][2] * a[2][j];
    };
    return out;
}

/// The turn and zoom after `key`, from `turn` and `zoom`; the start ones
/// for a reset.
pub fn apply(key: Key, turn: *Mat3, zoom: *f32, start: Mat3) void {
    const degrees: ?[3]f32 = switch (key) {
        // Left and right turn the picture about its upright axis, up and
        // down about its across one, the near side going the arrow's way.
        .left => .{ 0, -step, 0 },
        .right => .{ 0, step, 0 },
        .up => .{ -step, 0, 0 },
        .down => .{ step, 0, 0 },
        .roll_left => .{ 0, 0, step },
        .roll_right => .{ 0, 0, -step },
        else => null,
    };
    if (degrees) |d| {
        turn.* = after(zdepict.turnFromDegrees(d), turn.*);
        return;
    }
    switch (key) {
        .zoom_in => zoom.* = @min(zoom.* * zoom_step, 40),
        .zoom_out => zoom.* = @max(zoom.* / zoom_step, 0.1),
        .reset => {
            turn.* = start;
            zoom.* = 1;
        },
        else => {},
    }
}

pub const Error = Allocator.Error || std.Io.Writer.Error || error{ NotATerminal, Unsupported };

/// Shows `loaded` drawn with `options` until the reader quits.
pub fn run(
    io: std.Io,
    gpa: Allocator,
    environ: *const std.process.Environ.Map,
    loaded: *const zdepict.Loaded,
    options: zdepict.Options,
    title: []const u8,
    color: zdepict.ascii.TextColor,
) Error!void {
    if (builtin.os.tag == .windows or builtin.os.tag == .wasi) return error.Unsupported;
    const posix = std.posix;
    const stdin: posix.fd_t = 0;
    const saved = posix.tcgetattr(stdin) catch return error.NotATerminal;
    var raw = saved;
    raw.lflag.ICANON = false;
    raw.lflag.ECHO = false;
    raw.lflag.ISIG = false;
    raw.lflag.IEXTEN = false;
    raw.iflag.IXON = false;
    raw.iflag.ICRNL = false;
    raw.cc[@backingInt(posix.V.MIN)] = 1;
    raw.cc[@backingInt(posix.V.TIME)] = 0;
    posix.tcsetattr(stdin, .FLUSH, raw) catch return error.NotATerminal;
    defer posix.tcsetattr(stdin, .FLUSH, saved) catch {};

    const stdout = std.Io.File.stdout();
    stdout.writeStreamingAll(io, "\x1b[?1049h\x1b[?25l") catch {};
    defer stdout.writeStreamingAll(io, "\x1b[?25h\x1b[?1049l") catch {};

    const dark = terminal.isDark(environ);
    const start = options.turn;
    var turn = start;
    var zoom: f32 = 1;
    var fixed: ?f32 = null;
    var fixed_for: [2]u32 = .{ 0, 0 };
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    while (true) {
        const size = terminal.sizeOf(io, environ);
        var now = options;
        now.turn = turn;
        var drawn = try zdepict.sceneOf(gpa, loaded, now);
        defer drawn.deinit(gpa);
        out.clearRetainingCapacity();
        const w = &out.writer;
        try w.writeAll("\x1b[H");
        var shown: zdepict.braille.Options = .{
            .columns = size.columns,
            .rows = size.rows -| 1,
            .color = if (color == .none) .truecolor else color,
            .dark = dark,
            .zoom = zoom,
            .fill = true,
        };
        // The scale of the first picture, with room to turn in, is kept
        // until the terminal changes size.
        if (fixed == null or size.columns != fixed_for[0] or size.rows != fixed_for[1]) {
            fixed = 0.9 * zdepict.braille.scaleOf(&drawn, shown);
            fixed_for = .{ size.columns, size.rows };
        }
        shown.scale = fixed;
        try zdepict.braille.write(gpa, w, &drawn, shown);
        // The last line: what is shown and the keys, cut to the width.
        var status: [256]u8 = undefined;
        const line = std.fmt.bufPrint(&status, " {s}  arrows/hjkl turn  , . roll  + - zoom  r reset  q quit", .{title}) catch status[0..0];
        try w.writeAll("\x1b[7m");
        try w.writeAll(line[0..@min(line.len, size.columns)]);
        try w.writeAll("\x1b[0m\x1b[K");
        stdout.writeStreamingAll(io, out.written()) catch return;

        var buffer: [16]u8 = undefined;
        const n = posix.read(stdin, &buffer) catch return;
        if (n == 0) return;
        // A lone escape is the Escape key; one followed by more begins a
        // sequence such as an arrow's.
        if (n == 1 and buffer[0] == 0x1b) return;
        var at: usize = 0;
        while (at < n) {
            const key, const used = nextKey(buffer[at..n]);
            if (key == .quit) return;
            apply(key, &turn, &zoom, start);
            at += @max(used, 1);
        }
    }
}

test "keys read together are each taken" {
    const bytes = "l\x1b[Ah\x1b[5~+";
    var at: usize = 0;
    var keys: [5]Key = undefined;
    var count: usize = 0;
    while (at < bytes.len) {
        const key, const used = nextKey(bytes[at..]);
        keys[count] = key;
        count += 1;
        at += used;
    }
    try std.testing.expectEqualSlices(Key, &.{ .right, .up, .left, .other, .zoom_in }, keys[0..count]);
}

test "keys from a raw terminal" {
    try std.testing.expectEqual(Key.up, keyOf("\x1b[A"));
    try std.testing.expectEqual(Key.left, keyOf("\x1bOD"));
    try std.testing.expectEqual(Key.quit, keyOf("\x1b"));
    try std.testing.expectEqual(Key.quit, keyOf("\x03"));
    try std.testing.expectEqual(Key.zoom_in, keyOf("+"));
    try std.testing.expectEqual(Key.right, keyOf("l"));
    try std.testing.expectEqual(Key.other, keyOf("\x1b[5~"));
}

test "a turn and back is where it began; reset undoes all" {
    var turn = zdepict.vec.identity;
    var zoom: f32 = 1;
    apply(.left, &turn, &zoom, zdepict.vec.identity);
    apply(.up, &turn, &zoom, zdepict.vec.identity);
    apply(.down, &turn, &zoom, zdepict.vec.identity);
    apply(.right, &turn, &zoom, zdepict.vec.identity);
    for (0..3) |i| for (0..3) |j| {
        const expected: f32 = if (i == j) 1 else 0;
        try std.testing.expectApproxEqAbs(expected, turn[i][j], 1e-5);
    };
    apply(.zoom_in, &turn, &zoom, zdepict.vec.identity);
    apply(.roll_left, &turn, &zoom, zdepict.vec.identity);
    try std.testing.expect(zoom > 1);
    apply(.reset, &turn, &zoom, zdepict.vec.identity);
    try std.testing.expectEqual(@as(f32, 1), zoom);
    try std.testing.expectEqual(@as(f32, 1), turn[0][0]);
}
