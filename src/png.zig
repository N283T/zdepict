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
    const bpp = 4;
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

    try w.writeAll(signature);
    var header: [13]u8 = undefined;
    std.mem.writeInt(u32, header[0..4], width, .big);
    std.mem.writeInt(u32, header[4..8], height, .big);
    header[8] = 8; // bit depth
    header[9] = 6; // colour type: RGBA
    header[10] = 0;
    header[11] = 0;
    header[12] = 0;
    try chunk(w, "IHDR", &header);
    try chunk(w, "IDAT", compressed.written());
    try chunk(w, "IEND", "");
}

/// Writes an indexed PNG: one palette index per pixel, RGBA palette entries.
pub fn writeIndexed(gpa: Allocator, w: *Writer, width: u32, height: u32, indices: []const u8, palette: []const [4]u8) Error!void {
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
    var header: [13]u8 = undefined;
    std.mem.writeInt(u32, header[0..4], width, .big);
    std.mem.writeInt(u32, header[4..8], height, .big);
    header[8] = 8; // bit depth
    header[9] = 3; // colour type: palette
    header[10] = 0;
    header[11] = 0;
    header[12] = 0;
    try chunk(w, "IHDR", &header);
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
