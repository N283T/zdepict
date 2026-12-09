//! Reading an input file into memory, decompressing gzip and Zstandard.

const std = @import("std");
const flate = std.compress.flate;

/// Largest input read: 4 GiB, or all the address space of a 32-bit target.
pub const max_bytes: usize = @min(4 * 1024 * 1024 * 1024, std.math.maxInt(usize));

pub fn isGzip(bytes: []const u8) bool {
    return bytes.len >= 2 and bytes[0] == 0x1f and bytes[1] == 0x8b;
}

pub fn isZstd(bytes: []const u8) bool {
    return bytes.len >= 4 and std.mem.readInt(u32, bytes[0..4], .little) == 0xFD2FB528;
}

fn decodeZstd(gpa: std.mem.Allocator, bytes: []const u8) ![]u8 {
    const zstd = std.compress.zstd;
    var in: std.Io.Reader = .fixed(bytes);
    const window = try gpa.alloc(u8, zstd.default_window_len + zstd.block_size_max);
    defer gpa.free(window);
    var decompress: zstd.Decompress = .init(&in, window, .{});
    return decompress.reader.allocRemaining(gpa, .limited(max_bytes)) catch |err| switch (err) {
        error.ReadFailed => return decompress.err orelse error.ReadFailed,
        else => |e| return e,
    };
}

/// Returns the contents of `bytes`, which the caller owns. Gzip and
/// Zstandard are recognised by their magic numbers, not by a file name.
pub fn decode(gpa: std.mem.Allocator, bytes: []const u8) ![]u8 {
    if (isZstd(bytes)) return decodeZstd(gpa, bytes);
    if (!isGzip(bytes)) return gpa.dupe(u8, bytes);
    // A gzip file can be several members one after another, as `cat` of
    // two files or bgzip makes them: all of them are the contents.
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    // A gzip file ends with its length unpacked (modulo 4 GiB): room for
    // exactly that spares a large file the buffers it would outgrow on
    // the way. A wrong figure costs nothing but the growing it saves.
    if (bytes.len >= 18) {
        const said = std.mem.readInt(u32, bytes[bytes.len - 4 ..][0..4], .little);
        if (said >= bytes.len / 2 and said <= max_bytes) out.ensureTotalCapacityPrecise(gpa, said) catch {};
    }
    var rest = bytes;
    while (true) {
        var in: std.Io.Reader = .fixed(rest);
        var window: [flate.max_window_len]u8 = undefined;
        var decompress: flate.Decompress = .init(&in, .gzip, &window);
        // Into the room there is first; what is beyond it grows the list.
        while (out.items.len < out.capacity) {
            const n = decompress.reader.readSliceShort(out.unusedCapacitySlice()) catch return decompress.err orelse error.ReadFailed;
            if (n == 0) break;
            out.items.len += n;
        }
        if (out.items.len == out.capacity) {
            decompress.reader.appendRemaining(gpa, &out, .limited(max_bytes - out.items.len)) catch |err| switch (err) {
                error.ReadFailed => return decompress.err orelse error.ReadFailed,
                else => |e| return e,
            };
        }
        rest = rest[in.seek..];
        if (!isGzip(rest)) break;
    }
    return out.toOwnedSlice(gpa);
}

pub fn readFile(gpa: std.mem.Allocator, io: std.Io, path: []const u8) ![]u8 {
    const raw = try std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(max_bytes));
    if (!isGzip(raw) and !isZstd(raw)) return raw;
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
