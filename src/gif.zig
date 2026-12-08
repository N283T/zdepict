//! Animated GIF encoder.
//!
//! Every frame covers the whole picture and carries its own colour table of
//! up to 256 entries, so frames are quantized one at a time. A palette entry
//! with alpha 0 makes its pixels transparent (GIF has no partial
//! transparency); frames then replace each other instead of piling up. The
//! animation loops for ever. Delays are whole hundredths of a second, which
//! is all the format has: 20 frames a second is exact, 30 becomes 33.

const std = @import("std");

const Writer = std.Io.Writer;

pub const Encoder = struct {
    w: *Writer,
    width: u16,
    height: u16,
    /// Hundredths of a second per frame.
    delay: u16,

    pub fn begin(w: *Writer, width: u32, height: u32, frames_per_second: f32) Writer.Error!Encoder {
        const self: Encoder = .{
            .w = w,
            .width = @intCast(@min(width, 65535)),
            .height = @intCast(@min(height, 65535)),
            // Viewers treat a delay under 0.02 s as 0.1 s.
            .delay = @intFromFloat(std.math.clamp(@round(100 / @max(frames_per_second, 0.1)), 2, 65535)),
        };
        try w.writeAll("GIF89a");
        try w.writeInt(u16, self.width, .little);
        try w.writeInt(u16, self.height, .little);
        try w.writeAll(&.{ 0x70, 0, 0 }); // no global colour table
        try w.writeAll(&.{ 0x21, 0xff, 0x0b });
        try w.writeAll("NETSCAPE2.0");
        try w.writeAll(&.{ 3, 1, 0, 0, 0 }); // loop for ever
        return self;
    }

    /// `indices` holds one palette index per pixel, row by row.
    pub fn frame(self: *Encoder, indices: []const u8, palette: []const [4]u8) Writer.Error!void {
        std.debug.assert(indices.len == @as(usize, self.width) * self.height);
        std.debug.assert(palette.len >= 1 and palette.len <= 256);
        const w = self.w;
        var bits: u4 = 1;
        while ((@as(usize, 1) << bits) < palette.len) bits += 1;
        var transparent: ?u8 = null;
        for (palette, 0..) |entry, i| {
            if (entry[3] == 0) {
                transparent = @intCast(i);
                break;
            }
        }

        try w.writeAll(&.{ 0x21, 0xf9, 4 });
        // Disposal: leave the frame, or clear to the background when there
        // is transparency for the next frame to show through.
        try w.writeByte(if (transparent != null) (2 << 2) | 1 else (1 << 2));
        try w.writeInt(u16, self.delay, .little);
        try w.writeByte(transparent orelse 0);
        try w.writeByte(0);

        try w.writeByte(0x2c);
        try w.writeInt(u16, 0, .little);
        try w.writeInt(u16, 0, .little);
        try w.writeInt(u16, self.width, .little);
        try w.writeInt(u16, self.height, .little);
        try w.writeByte(0x80 | @as(u8, bits - 1));
        for (0..@as(usize, 1) << bits) |i| {
            const rgb: [3]u8 = if (i < palette.len) palette[i][0..3].* else .{ 0, 0, 0 };
            try w.writeAll(&rgb);
        }
        try lzw(w, indices, @max(bits, 2));
    }

    pub fn end(self: *Encoder) Writer.Error!void {
        try self.w.writeByte(0x3b);
    }
};

/// Packs codes of varying width, low bits first, into blocks of at most
/// 255 bytes.
const Packer = struct {
    w: *Writer,
    block: [255]u8 = undefined,
    len: usize = 0,
    acc: u32 = 0,
    acc_bits: u5 = 0,

    fn put(self: *Packer, code: u16, width: u5) Writer.Error!void {
        self.acc |= @as(u32, code) << self.acc_bits;
        self.acc_bits += width;
        while (self.acc_bits >= 8) {
            try self.byte(@truncate(self.acc));
            self.acc >>= 8;
            self.acc_bits -= 8;
        }
    }

    fn byte(self: *Packer, value: u8) Writer.Error!void {
        self.block[self.len] = value;
        self.len += 1;
        if (self.len == self.block.len) try self.flushBlock();
    }

    fn flushBlock(self: *Packer) Writer.Error!void {
        if (self.len == 0) return;
        try self.w.writeByte(@intCast(self.len));
        try self.w.writeAll(self.block[0..self.len]);
        self.len = 0;
    }

    fn finish(self: *Packer) Writer.Error!void {
        if (self.acc_bits > 0) try self.byte(@truncate(self.acc));
        try self.flushBlock();
        try self.w.writeByte(0);
    }
};

const table_size = 1 << 13;
const empty = std.math.maxInt(u32);

fn lzw(w: *Writer, indices: []const u8, min_code_size: u4) Writer.Error!void {
    try w.writeByte(min_code_size);
    var packer: Packer = .{ .w = w };
    const clear: u16 = @as(u16, 1) << min_code_size;
    const stop = clear + 1;
    // Open-addressed map from (prefix code, next index) to code.
    var keys: [table_size]u32 = @splat(empty);
    var codes: [table_size]u16 = undefined;
    var next_code: u16 = stop + 1;
    var width: u5 = @as(u5, min_code_size) + 1;

    try packer.put(clear, width);
    if (indices.len == 0) {
        try packer.put(stop, width);
        return packer.finish();
    }
    var prefix: u16 = indices[0];
    for (indices[1..]) |index| {
        const key = (@as(u32, prefix) << 8) | index;
        var slot: usize = (key *% 2654435761) >> (32 - 13);
        const found: ?u16 = while (true) : (slot = (slot + 1) & (table_size - 1)) {
            if (keys[slot] == key) break codes[slot];
            if (keys[slot] == empty) break null;
        };
        if (found) |code| {
            prefix = code;
            continue;
        }
        try packer.put(prefix, width);
        if (next_code < 4096) {
            keys[slot] = key;
            codes[slot] = next_code;
            next_code += 1;
            if (next_code > (@as(u16, 1) << @intCast(width)) and width < 12) width += 1;
        } else {
            try packer.put(clear, width);
            @memset(&keys, empty);
            next_code = stop + 1;
            width = @as(u5, min_code_size) + 1;
        }
        prefix = index;
    }
    try packer.put(prefix, width);
    try packer.put(stop, width);
    try packer.finish();
}

/// Decodes one frame's LZW data; for the tests.
fn unlzw(gpa: std.mem.Allocator, data: []const u8, pixel_count: usize) ![]u8 {
    const min_code_size: u5 = @intCast(data[0]);
    var bytes: std.ArrayList(u8) = .empty;
    defer bytes.deinit(gpa);
    var at: usize = 1;
    while (data[at] != 0) {
        const len: usize = data[at];
        try bytes.appendSlice(gpa, data[at + 1 ..][0..len]);
        at += 1 + len;
    }
    const clear: u16 = @as(u16, 1) << @intCast(min_code_size);
    const stop = clear + 1;
    var prefixes: [4096]u16 = undefined;
    var suffixes: [4096]u8 = undefined;
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    var width: u5 = min_code_size + 1;
    var next_code: u16 = stop + 1;
    var previous: ?u16 = null;
    var bit: usize = 0;
    var stack: [4096]u8 = undefined;
    while (out.items.len < pixel_count) {
        var code: u16 = 0;
        for (0..width) |k| {
            const b = (bytes.items[(bit + k) / 8] >> @intCast((bit + k) % 8)) & 1;
            code |= @as(u16, b) << @intCast(k);
        }
        bit += width;
        if (code == clear) {
            width = min_code_size + 1;
            next_code = stop + 1;
            previous = null;
            continue;
        }
        if (code == stop) break;
        var depth: usize = 0;
        var walk = code;
        if (code >= next_code) {
            // The code being defined: the previous string plus its own
            // first index.
            walk = previous.?;
            depth = 1;
        }
        while (walk >= clear) {
            stack[depth] = suffixes[walk];
            depth += 1;
            walk = prefixes[walk];
        }
        const first: u8 = @intCast(walk);
        if (code >= next_code) stack[0] = first;
        try out.append(gpa, first);
        while (depth > 0) {
            depth -= 1;
            try out.append(gpa, stack[depth]);
        }
        if (previous) |p| {
            if (next_code < 4096) {
                prefixes[next_code] = p;
                suffixes[next_code] = first;
                next_code += 1;
                if (next_code == (@as(u16, 1) << @intCast(width)) and width < 12) width += 1;
            }
        }
        previous = code;
    }
    return out.toOwnedSlice(gpa);
}

test "a frame's pixels survive the LZW coding" {
    const gpa = std.testing.allocator;
    const width = 97;
    const height = 61;
    var indices: [width * height]u8 = undefined;
    var state: u32 = 12345;
    for (&indices, 0..) |*index, i| {
        // Runs and noise, enough of both to fill the code table.
        state = state *% 1664525 +% 1013904223;
        index.* = if ((i / 40) % 2 == 0) @intCast((i / 7) % 16) else @intCast((state >> 24) % 16);
    }
    var palette: [16][4]u8 = undefined;
    for (&palette, 0..) |*entry, i| entry.* = .{ @intCast(i * 16), 0, 0, 255 };

    var out: Writer.Allocating = .init(gpa);
    defer out.deinit();
    var encoder = try Encoder.begin(&out.writer, width, height, 20);
    try encoder.frame(&indices, &palette);
    try encoder.end();
    const bytes = out.written();
    try std.testing.expectEqualStrings("GIF89a", bytes[0..6]);
    try std.testing.expectEqual(@as(u8, 0x3b), bytes[bytes.len - 1]);
    // Header 13, loop extension 19, graphic control 8, image descriptor 10,
    // colour table 16 * 3.
    const data = bytes[13 + 19 + 8 + 10 + 48 ..];
    const decoded = try unlzw(gpa, data, indices.len);
    defer gpa.free(decoded);
    try std.testing.expectEqualSlices(u8, &indices, decoded);
}
