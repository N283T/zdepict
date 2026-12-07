//! Reducing an RGBA image to a palette.
//!
//! An indexed PNG is a third to a fifth the size of a truecolour one, and the
//! looks zmolsnap draws - a few flat tones per colour - lose little in the
//! reduction. This is median cut (Heckbert 1982) over the image's distinct
//! colours, alpha included: the box with the most pixels-times-spread is
//! split at its weighted median along its longest channel until there are as
//! many boxes as palette entries, and each box becomes the weighted mean of
//! its colours. There is no dithering: dither noise compresses badly and
//! flat tones do not need it.

const std = @import("std");

const Allocator = std.mem.Allocator;

pub const Result = struct {
    /// RGBA palette entries.
    palette: [][4]u8,
    /// One palette index per pixel.
    indices: []u8,

    pub fn deinit(self: *Result, gpa: Allocator) void {
        gpa.free(self.palette);
        gpa.free(self.indices);
    }
};

const Entry = struct {
    color: [4]u8,
    count: u32,
    box: u16 = 0,
};

const alpha_emphasis = 5;

const Box = struct {
    start: usize,
    end: usize,
    weight: u64,
    /// Channel with the widest spread, and that spread.
    channel: u2,
    spread: u16,

    fn measure(entries: []const Entry, start: usize, end: usize) Box {
        var lo: [4]u8 = @splat(255);
        var hi: [4]u8 = @splat(0);
        var weight: u64 = 0;
        for (entries[start..end]) |entry| {
            weight += entry.count;
            for (0..4) |k| {
                lo[k] = @min(lo[k], entry.color[k]);
                hi[k] = @max(hi[k], entry.color[k]);
            }
        }
        var channel: u2 = 0;
        var spread: u16 = 0;
        for (0..4) |k| {
            // Steps in alpha show as rings in a soft shadow long before
            // steps of the same size in a colour show, so alpha counts for
            // more when choosing what to split.
            const factor: u16 = if (k == 3) alpha_emphasis else 1;
            const value = @as(u16, hi[k] - lo[k]) * factor;
            if (value > spread) {
                spread = value;
                channel = @intCast(k);
            }
        }
        return .{ .start = start, .end = end, .weight = weight, .channel = channel, .spread = spread };
    }
};

fn lessByChannel(channel: u2, a: Entry, b: Entry) bool {
    if (a.color[channel] != b.color[channel]) return a.color[channel] < b.color[channel];
    // A total order keeps the result independent of the sort's internals.
    return std.mem.readInt(u32, &a.color, .big) < std.mem.readInt(u32, &b.color, .big);
}

/// Reduces `rgba` to at most `max_colors` (2 to 256) colours.
pub fn reduce(gpa: Allocator, rgba: []const u8, max_colors: usize) Allocator.Error!Result {
    std.debug.assert(max_colors >= 2 and max_colors <= 256);
    const pixel_count = rgba.len / 4;

    // Distinct colours. Fully transparent pixels are one colour whatever
    // their RGB says.
    var seen: std.AutoHashMapUnmanaged(u32, u32) = .empty;
    defer seen.deinit(gpa);
    var entries: std.ArrayList(Entry) = .empty;
    defer entries.deinit(gpa);
    for (0..pixel_count) |i| {
        var color: [4]u8 = rgba[i * 4 ..][0..4].*;
        if (color[3] == 0) color = .{ 0, 0, 0, 0 };
        const key = std.mem.readInt(u32, &color, .big);
        const slot = try seen.getOrPut(gpa, key);
        if (slot.found_existing) {
            entries.items[slot.value_ptr.*].count += 1;
        } else {
            slot.value_ptr.* = @intCast(entries.items.len);
            try entries.append(gpa, .{ .color = color, .count = 1 });
        }
    }
    // Sorting makes the result independent of pixel order.
    std.mem.sort(Entry, entries.items, @as(u2, 0), lessByChannel);

    var boxes: std.ArrayList(Box) = .empty;
    defer boxes.deinit(gpa);
    try boxes.append(gpa, Box.measure(entries.items, 0, entries.items.len));
    while (boxes.items.len < max_colors) {
        // Split the box that matters most.
        var best: ?usize = null;
        var best_score: u64 = 0;
        for (boxes.items, 0..) |box, i| {
            if (box.spread == 0 or box.end - box.start < 2) continue;
            const score = box.weight * (@as(u64, box.spread) * box.spread);
            if (best == null or score > best_score) {
                best = i;
                best_score = score;
            }
        }
        const index = best orelse break;
        const box = boxes.items[index];
        const slice = entries.items[box.start..box.end];
        std.mem.sort(Entry, slice, box.channel, lessByChannel);
        var running: u64 = 0;
        var cut: usize = 1;
        for (slice, 0..) |entry, i| {
            running += entry.count;
            if (running * 2 >= box.weight) {
                cut = std.math.clamp(i + 1, 1, slice.len - 1);
                break;
            }
        }
        boxes.items[index] = Box.measure(entries.items, box.start, box.start + cut);
        try boxes.append(gpa, Box.measure(entries.items, box.start + cut, box.end));
    }

    const palette = try gpa.alloc([4]u8, boxes.items.len);
    errdefer gpa.free(palette);
    for (boxes.items, 0..) |box, b| {
        var sum: [4]u64 = @splat(0);
        for (entries.items[box.start..box.end]) |*entry| {
            entry.box = @intCast(b);
            for (0..4) |k| sum[k] += @as(u64, entry.color[k]) * entry.count;
        }
        for (0..4) |k| palette[b][k] = @intCast((sum[k] + box.weight / 2) / @max(box.weight, 1));
    }
    // Colour to palette index, through the map built above.
    for (entries.items) |entry| {
        seen.putAssumeCapacity(std.mem.readInt(u32, &entry.color, .big), entry.box);
    }
    const indices = try gpa.alloc(u8, pixel_count);
    errdefer gpa.free(indices);
    for (0..pixel_count) |i| {
        var color: [4]u8 = rgba[i * 4 ..][0..4].*;
        if (color[3] == 0) color = .{ 0, 0, 0, 0 };
        indices[i] = @intCast(seen.get(std.mem.readInt(u32, &color, .big)).?);
    }
    return .{ .palette = palette, .indices = indices };
}

test "few colours are kept exactly" {
    const pixels = [_]u8{ 255, 0, 0, 255, 0, 255, 0, 255, 255, 0, 0, 255, 9, 9, 9, 0 };
    var result = try reduce(std.testing.allocator, &pixels, 256);
    defer result.deinit(std.testing.allocator);
    try std.testing.expectEqual(@as(usize, 3), result.palette.len);
    try std.testing.expectEqual(result.indices[0], result.indices[2]);
    try std.testing.expectEqual([4]u8{ 255, 0, 0, 255 }, result.palette[result.indices[0]]);
    try std.testing.expectEqual([4]u8{ 0, 0, 0, 0 }, result.palette[result.indices[3]]);
}

test "many colours are reduced to the requested number" {
    var pixels: [1024 * 4]u8 = undefined;
    for (0..1024) |i| {
        pixels[i * 4] = @truncate(i);
        pixels[i * 4 + 1] = @truncate(i / 4);
        pixels[i * 4 + 2] = @truncate(i * 7);
        pixels[i * 4 + 3] = 255;
    }
    var result = try reduce(std.testing.allocator, &pixels, 16);
    defer result.deinit(std.testing.allocator);
    try std.testing.expectEqual(@as(usize, 16), result.palette.len);
    for (result.indices) |index| try std.testing.expect(index < 16);
}
