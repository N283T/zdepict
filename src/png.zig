//! PNG encoder for 8-bit RGBA images.
//!
//! Each row gets the filter with the smallest sum of absolute residuals (the
//! heuristic libpng calls adaptive filtering), and the result is compressed
//! with the standard library's DEFLATE. Output is deterministic.

const std = @import("std");
const flate = std.compress.flate;

const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;

pub const Error = Allocator.Error || Writer.Error;

const signature = "\x89PNG\r\n\x1a\n";

fn chunk(w: *Writer, tag: *const [4]u8, data: []const u8) Writer.Error!void {
    try w.writeInt(u32, @intCast(data.len), .big);
    var crc = std.hash.Crc32.init();
    crc.update(tag);
    crc.update(data);
    try w.writeAll(tag);
    try w.writeAll(data);
    try w.writeInt(u32, crc.final(), .big);
}

fn paeth(a: u8, b: u8, c: u8) u8 {
    const p = @as(i32, a) + @as(i32, b) - @as(i32, c);
    const pa = @abs(p - a);
    const pb = @abs(p - b);
    const pc = @abs(p - c);
    if (pa <= pb and pa <= pc) return a;
    if (pb <= pc) return b;
    return c;
}

/// Writes `rgba` (`width * height * 4` bytes, straight alpha) as a PNG.
pub fn write(gpa: Allocator, w: *Writer, width: u32, height: u32, rgba: []const u8) Error!void {
    return writeAt(gpa, w, width, height, rgba, null);
}

/// `write`, recording that the picture is `dpi` pixels to the inch, where
/// given, for it to be printed at its size.
pub fn writeAt(gpa: Allocator, w: *Writer, width: u32, height: u32, rgba: []const u8, dpi: ?f32) Error!void {
    const data = try pack(gpa, width, height, rgba, 4);
    defer gpa.free(data);
    try w.writeAll(signature);
    try chunk(w, "IHDR", &header(width, height, 6));
    try density(w, dpi);
    try chunk(w, "IDAT", data);
    try chunk(w, "IEND", "");
}

/// Writes `grey`, 16 bits to a pixel, the high byte first, with `said`: keys
/// and what is recorded under them.
pub fn writeGrey16(gpa: Allocator, w: *Writer, width: u32, height: u32, grey: []const u8, said: []const [2][]const u8) Error!void {
    const data = try pack(gpa, width, height, grey, 2);
    defer gpa.free(data);
    try w.writeAll(signature);
    var head = header(width, height, 0);
    head[8] = 16;
    try chunk(w, "IHDR", &head);
    for (said) |one| {
        const text = try std.mem.concat(gpa, u8, &.{ one[0], "\x00", one[1] });
        defer gpa.free(text);
        try chunk(w, "tEXt", text);
    }
    try chunk(w, "IDAT", data);
    try chunk(w, "IEND", "");
}

/// The `pHYs` chunk: pixels to the metre, the same both ways.
fn density(w: *Writer, dpi: ?f32) Writer.Error!void {
    const given = dpi orelse return;
    const per_metre: u32 = @intFromFloat(@round(std.math.clamp(given, 1, 1e6) / 0.0254));
    var data: [9]u8 = undefined;
    std.mem.writeInt(u32, data[0..4], per_metre, .big);
    std.mem.writeInt(u32, data[4..8], per_metre, .big);
    data[8] = 1; // the unit is the metre
    try chunk(w, "pHYs", &data);
}

fn header(width: u32, height: u32, color_type: u8) [13]u8 {
    var out: [13]u8 = undefined;
    std.mem.writeInt(u32, out[0..4], width, .big);
    std.mem.writeInt(u32, out[4..8], height, .big);
    out[8] = 8; // bit depth
    out[9] = color_type;
    out[10] = 0;
    out[11] = 0;
    out[12] = 0;
    return out;
}

/// An animated PNG (APNG) of full-colour frames. Frames are kept
/// compressed until `finish`, because the file states their number before
/// the first of them.
pub const Animation = struct {
    gpa: Allocator,
    width: u32,
    height: u32,
    frames: std.ArrayList([]u8) = .empty,

    pub fn deinit(self: *Animation) void {
        for (self.frames.items) |frame| self.gpa.free(frame);
        self.frames.deinit(self.gpa);
    }

    pub fn add(self: *Animation, rgba: []const u8) Error!void {
        const data = try pack(self.gpa, self.width, self.height, rgba, 4);
        errdefer self.gpa.free(data);
        try self.frames.append(self.gpa, data);
    }

    /// Takes a frame already compressed with `packFrame`.
    pub fn addPacked(self: *Animation, data: []u8) Allocator.Error!void {
        try self.frames.append(self.gpa, data);
    }

    /// Each frame is shown for `delay_num / delay_den` seconds; the
    /// animation loops for ever.
    pub fn finish(self: *Animation, w: *Writer, delay_num: u16, delay_den: u16) Writer.Error!void {
        try w.writeAll(signature);
        try chunk(w, "IHDR", &header(self.width, self.height, 6));
        var control: [8]u8 = undefined;
        std.mem.writeInt(u32, control[0..4], @intCast(self.frames.items.len), .big);
        std.mem.writeInt(u32, control[4..8], 0, .big);
        try chunk(w, "acTL", &control);
        var sequence: u32 = 0;
        for (self.frames.items, 0..) |data, index| {
            var frame: [26]u8 = undefined;
            std.mem.writeInt(u32, frame[0..4], sequence, .big);
            sequence += 1;
            std.mem.writeInt(u32, frame[4..8], self.width, .big);
            std.mem.writeInt(u32, frame[8..12], self.height, .big);
            std.mem.writeInt(u32, frame[12..16], 0, .big);
            std.mem.writeInt(u32, frame[16..20], 0, .big);
            std.mem.writeInt(u16, frame[20..22], delay_num, .big);
            std.mem.writeInt(u16, frame[22..24], delay_den, .big);
            frame[24] = 0; // leave the frame in place
            frame[25] = 0; // replace what is under it
            try chunk(w, "fcTL", &frame);
            if (index == 0) {
                try chunk(w, "IDAT", data);
                continue;
            }
            // fdAT is IDAT with a sequence number in front.
            try w.writeInt(u32, @intCast(data.len + 4), .big);
            var number: [4]u8 = undefined;
            std.mem.writeInt(u32, &number, sequence, .big);
            sequence += 1;
            var crc = std.hash.Crc32.init();
            crc.update("fdAT");
            crc.update(&number);
            crc.update(data);
            try w.writeAll("fdAT");
            try w.writeAll(&number);
            try w.writeAll(data);
            try w.writeInt(u32, crc.final(), .big);
        }
        try chunk(w, "IEND", "");
    }
};

/// The compressed image data of one RGBA frame, for `Animation.addPacked`.
pub fn packFrame(gpa: Allocator, width: u32, height: u32, rgba: []const u8) Error![]u8 {
    return pack(gpa, width, height, rgba, 4);
}

/// Filters and compresses `rgba`, of `bpp` bytes to a pixel, into a zlib
/// stream.
fn pack(gpa: Allocator, width: u32, height: u32, rgba: []const u8, bpp: usize) Error![]u8 {
    const stride = @as(usize, width) * bpp;
    std.debug.assert(rgba.len == stride * height);

    // Filter.
    const filtered = try gpa.alloc(u8, (stride + 1) * height);
    defer gpa.free(filtered);
    const candidates = try gpa.alloc(u8, stride * 5);
    defer gpa.free(candidates);
    const zero_row = try gpa.alloc(u8, stride);
    defer gpa.free(zero_row);
    @memset(zero_row, 0);

    for (0..height) |y| {
        const row = rgba[y * stride ..][0..stride];
        const up: []const u8 = if (y > 0) rgba[(y - 1) * stride ..][0..stride] else zero_row;
        var best: usize = 0;
        var best_cost: u64 = std.math.maxInt(u64);
        for (0..5) |filter| {
            const out = candidates[filter * stride ..][0..stride];
            var cost: u64 = 0;
            for (0..stride) |i| {
                const left: u8 = if (i >= bpp) row[i - bpp] else 0;
                const up_left: u8 = if (i >= bpp) up[i - bpp] else 0;
                const predicted: u8 = switch (filter) {
                    0 => 0,
                    1 => left,
                    2 => up[i],
                    3 => @intCast((@as(u16, left) + up[i]) / 2),
                    else => paeth(left, up[i], up_left),
                };
                const residual = row[i] -% predicted;
                out[i] = residual;
                cost += @min(residual, 0 -% residual);
            }
            if (cost < best_cost) {
                best_cost = cost;
                best = filter;
            }
        }
        const line = filtered[y * (stride + 1) ..][0 .. stride + 1];
        line[0] = @intCast(best);
        @memcpy(line[1..], candidates[best * stride ..][0..stride]);
    }

    // Compress.
    var compressed: Writer.Allocating = try .initCapacity(gpa, 1 << 16);
    defer compressed.deinit();
    const window = try gpa.alloc(u8, flate.max_window_len);
    defer gpa.free(window);
    {
        var compress = try flate.Compress.init(&compressed.writer, window, .zlib, .default);
        try compress.writer.writeAll(filtered);
        try compress.finish();
    }

    return gpa.dupe(u8, compressed.written());
}

/// Writes an indexed PNG: one palette index per pixel, RGBA palette entries.
pub fn writeIndexed(gpa: Allocator, w: *Writer, width: u32, height: u32, indices: []const u8, palette: []const [4]u8) Error!void {
    return writeIndexedAt(gpa, w, width, height, indices, palette, null);
}

/// `writeIndexed`, with the resolution as `writeAt` records it.
pub fn writeIndexedAt(gpa: Allocator, w: *Writer, width: u32, height: u32, indices: []const u8, palette: []const [4]u8, dpi: ?f32) Error!void {
    std.debug.assert(indices.len == @as(usize, width) * height);
    std.debug.assert(palette.len >= 1 and palette.len <= 256);

    // Indices are not samples of a smooth signal, so no row filter helps.
    const stride: usize = width;
    const raw = try gpa.alloc(u8, (stride + 1) * height);
    defer gpa.free(raw);
    for (0..height) |y| {
        raw[y * (stride + 1)] = 0;
        @memcpy(raw[y * (stride + 1) + 1 ..][0..stride], indices[y * stride ..][0..stride]);
    }
    var compressed: Writer.Allocating = try .initCapacity(gpa, 1 << 16);
    defer compressed.deinit();
    const window = try gpa.alloc(u8, flate.max_window_len);
    defer gpa.free(window);
    {
        var compress = try flate.Compress.init(&compressed.writer, window, .zlib, .best);
        try compress.writer.writeAll(raw);
        try compress.finish();
    }

    try w.writeAll(signature);
    try chunk(w, "IHDR", &header(width, height, 3));
    try density(w, dpi);
    var colors: [256 * 3]u8 = undefined;
    var alphas: [256]u8 = undefined;
    var opaque_all = true;
    for (palette, 0..) |entry, i| {
        colors[i * 3 ..][0..3].* = entry[0..3].*;
        alphas[i] = entry[3];
        opaque_all = opaque_all and entry[3] == 255;
    }
    try chunk(w, "PLTE", colors[0 .. palette.len * 3]);
    if (!opaque_all) try chunk(w, "tRNS", alphas[0..palette.len]);
    try chunk(w, "IDAT", compressed.written());
    try chunk(w, "IEND", "");
}

test "write produces a PNG that decodes back to the same pixels" {
    const gpa = std.testing.allocator;
    const width = 5;
    const height = 3;
    var pixels: [width * height * 4]u8 = undefined;
    for (&pixels, 0..) |*p, i| p.* = @truncate(i * 37 + 11);

    var out: Writer.Allocating = .init(gpa);
    defer out.deinit();
    try write(gpa, &out.writer, width, height, &pixels);
    const bytes = out.written();
    try std.testing.expectEqualStrings(signature, bytes[0..8]);
    try std.testing.expectEqualStrings("IHDR", bytes[12..16]);

    // Inflate the single IDAT chunk and undo the filters.
    const idat_len = std.mem.readInt(u32, bytes[33..37], .big);
    try std.testing.expectEqualStrings("IDAT", bytes[37..41]);
    var in: std.Io.Reader = .fixed(bytes[41..][0..idat_len]);
    var window: [flate.max_window_len]u8 = undefined;
    var decompress: flate.Decompress = .init(&in, .zlib, &window);
    const raw = try decompress.reader.allocRemaining(gpa, .unlimited);
    defer gpa.free(raw);
    const stride = width * 4;
    try std.testing.expectEqual(@as(usize, (stride + 1) * height), raw.len);

    var decoded: [width * height * 4]u8 = undefined;
    for (0..height) |y| {
        const filter = raw[y * (stride + 1)];
        for (0..stride) |i| {
            const left: u8 = if (i >= 4) decoded[y * stride + i - 4] else 0;
            const up: u8 = if (y > 0) decoded[(y - 1) * stride + i] else 0;
            const up_left: u8 = if (y > 0 and i >= 4) decoded[(y - 1) * stride + i - 4] else 0;
            const predicted: u8 = switch (filter) {
                0 => 0,
                1 => left,
                2 => up,
                3 => @intCast((@as(u16, left) + up) / 2),
                else => paeth(left, up, up_left),
            };
            decoded[y * stride + i] = raw[y * (stride + 1) + 1 + i] +% predicted;
        }
    }
    try std.testing.expectEqualSlices(u8, &pixels, &decoded);
}

test "a resolution is recorded in a pHYs chunk before the pixels" {
    const gpa = std.testing.allocator;
    var out: Writer.Allocating = .init(gpa);
    defer out.deinit();
    const pixels = [_]u8{ 1, 2, 3, 255 };
    try writeAt(gpa, &out.writer, 1, 1, &pixels, 300);
    const bytes = out.written();
    const at = std.mem.indexOf(u8, bytes, "pHYs").?;
    try std.testing.expect(at < std.mem.indexOf(u8, bytes, "IDAT").?);
    // 300 per inch is 11811 per metre.
    try std.testing.expectEqual(@as(u32, 11811), std.mem.readInt(u32, bytes[at + 4 ..][0..4], .big));
    try std.testing.expectEqual(@as(u8, 1), bytes[at + 12]);
    var plain: Writer.Allocating = .init(gpa);
    defer plain.deinit();
    try write(gpa, &plain.writer, 1, 1, &pixels);
    try std.testing.expect(std.mem.indexOf(u8, plain.written(), "pHYs") == null);
}
