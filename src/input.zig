//! Reading an input file into memory, gunzipping it when it is gzip.

const std = @import("std");
const flate = std.compress.flate;

pub const max_bytes = 4 * 1024 * 1024 * 1024;

pub fn isGzip(bytes: []const u8) bool {
    return bytes.len >= 2 and bytes[0] == 0x1f and bytes[1] == 0x8b;
}

/// Returns the text of `bytes`, which the caller owns. Gzip is recognised by
/// its magic number, not by a file name.
pub fn decode(gpa: std.mem.Allocator, bytes: []const u8) ![]u8 {
    if (!isGzip(bytes)) return gpa.dupe(u8, bytes);
    var in: std.Io.Reader = .fixed(bytes);
    var window: [flate.max_window_len]u8 = undefined;
    var decompress: flate.Decompress = .init(&in, .gzip, &window);
    return decompress.reader.allocRemaining(gpa, .limited(max_bytes)) catch |err| switch (err) {
        error.ReadFailed => return decompress.err orelse error.ReadFailed,
        else => |e| return e,
    };
}

pub fn readFile(gpa: std.mem.Allocator, io: std.Io, path: []const u8) ![]u8 {
    const raw = try std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(max_bytes));
    if (!isGzip(raw)) return raw;
    defer gpa.free(raw);
    return decode(gpa, raw);
}

test "decode gunzips" {
    // gzip.compress(b"data_demo\n_entry.id DEMO\n", mtime=0)
    const gz = [_]u8{
        0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02, 0x03,
        0x4b, 0x49, 0x2c, 0x49, 0x8c, 0x4f, 0x49, 0xcd, 0xcd, 0xe7,
        0x8a, 0x4f, 0xcd, 0x2b, 0x29, 0xaa, 0xd4, 0xcb, 0x4c, 0x51,
        0x70, 0x71, 0xf5, 0xf5, 0xe7, 0x02, 0x00, 0xf9, 0x80, 0xc4,
        0x3f, 0x19, 0x00, 0x00, 0x00,
    };
    const text = try decode(std.testing.allocator, &gz);
    defer std.testing.allocator.free(text);
    try std.testing.expectEqualStrings("data_demo\n_entry.id DEMO\n", text);
}
