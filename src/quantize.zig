//! Reducing an RGBA image to a palette.
//!
//! An indexed PNG is a third to a fifth the size of a truecolour one, and the
//! looks zdepict draws - a few flat tones per colour - lose little in the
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

fn isShade(color: [4]u8) bool {
    return color[0] == 0 and color[1] == 0 and color[2] == 0 and color[3] != 0 and color[3] != 255;
}

fn lessByChannel(channel: u2, a: Entry, b: Entry) bool {
    if (a.color[channel] != b.color[channel]) return a.color[channel] < b.color[channel];
    // A total order keeps the result independent of the sort's internals.
    return std.mem.readInt(u32, &a.color, .big) < std.mem.readInt(u32, &b.color, .big);
}

/// Reduces `rgba` to at most `max_colors` (2 to 256) colours.
pub fn reduce(gpa: Allocator, rgba: []const u8, max_colors: usize) Allocator.Error!Result {
    return reduceAlong(gpa, rgba, max_colors, null);
}

/// Levels kept for the colours between the two ends of `reduceAlong`.
const ramp_levels = 12;

/// The level of the ramp from `ends[0]` to `ends[1]` that the opaque
/// `color` lies on, or `null` where it lies off it.
fn rampLevel(ends: [2][3]u8, color: [4]u8) ?usize {
    if (color[3] != 255) return null;
    var along: f32 = 0;
    var length: f32 = 0;
    for (0..3) |k| {
        const d = @as(f32, @floatFromInt(ends[1][k])) - @as(f32, @floatFromInt(ends[0][k]));
        along += d * (@as(f32, @floatFromInt(color[k])) - @as(f32, @floatFromInt(ends[0][k])));
        length += d * d;
    }
    if (length < 1) return null;
    const t = std.math.clamp(along / length, 0, 1);
    var off: f32 = 0;
    for (0..3) |k| {
        const on = @as(f32, @floatFromInt(ends[0][k])) + t * (@as(f32, @floatFromInt(ends[1][k])) - @as(f32, @floatFromInt(ends[0][k])));
        const d = on - @as(f32, @floatFromInt(color[k]));
        off += d * d;
    }
    if (off > 4 * 4) return null;
    return @intFromFloat(@round(t * (ramp_levels - 1)));
}

/// As `reduce`, with the colours that lie between `ramp[0]` and `ramp[1]`
/// (text in the one colour set on a rim of the other, and its anti-aliased
/// edge) given evenly spaced entries of their own, so that letters keep
/// their colour among many others.
pub fn reduceAlong(gpa: Allocator, rgba: []const u8, max_colors: usize, ramp: ?[2][3]u8) Allocator.Error!Result {
    std.debug.assert(max_colors >= 2 and max_colors <= 256);
    const pixel_count = rgba.len / 4;

    // Distinct colours. Fully transparent pixels are one colour whatever
    // their RGB says.
    // Translucent black is the drop shadow, a smooth ramp of alpha that
    // shows every step. It gets palette entries of its own, evenly spaced,
    // instead of competing with the colours for boxes.
    var shade_present: [256]bool = @splat(false);
    var seen: std.AutoHashMapUnmanaged(u32, u32) = .empty;
    defer seen.deinit(gpa);
    var entries: std.ArrayList(Entry) = .empty;
    defer entries.deinit(gpa);
    for (0..pixel_count) |i| {
        var color: [4]u8 = rgba[i * 4 ..][0..4].*;
        if (color[3] == 0) color = .{ 0, 0, 0, 0 };
        if (isShade(color)) {
            shade_present[color[3]] = true;
            continue;
        }
        if (ramp) |ends| if (rampLevel(ends, color) != null) continue;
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

    var shade_lo: usize = 255;
    var shade_hi: usize = 0;
    var shade_distinct: usize = 0;
    for (shade_present, 0..) |present, alpha| {
        if (!present) continue;
        shade_distinct += 1;
        shade_lo = @min(shade_lo, alpha);
        shade_hi = @max(shade_hi, alpha);
    }
    const shade_levels = @min(shade_distinct, @max(max_colors / 8, 1));
    const ramp_count: usize = if (ramp != null and max_colors > 32) ramp_levels else 0;
    const color_budget = if (entries.items.len == 0) 0 else @max(max_colors - shade_levels - ramp_count, 1);

    var boxes: std.ArrayList(Box) = .empty;
    defer boxes.deinit(gpa);
    if (entries.items.len > 0) try boxes.append(gpa, Box.measure(entries.items, 0, entries.items.len));
    while (boxes.items.len < color_budget) {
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

    const palette = try gpa.alloc([4]u8, boxes.items.len + shade_levels + ramp_count);
    errdefer gpa.free(palette);
    const ramp_start = boxes.items.len + shade_levels;
    if (ramp_count > 0) for (0..ramp_levels) |level| {
        const t = @as(f32, @floatFromInt(level)) / (ramp_levels - 1);
        for (0..3) |k| palette[ramp_start + level][k] = @intFromFloat(@round(@as(f32, @floatFromInt(ramp.?[0][k])) + t * (@as(f32, @floatFromInt(ramp.?[1][k])) - @as(f32, @floatFromInt(ramp.?[0][k])))));
        palette[ramp_start + level][3] = 255;
    };
    var shade_index: [256]u8 = @splat(0);
    for (0..shade_levels) |level| {
        const alpha = if (shade_levels > 1)
            shade_lo + (level * (shade_hi - shade_lo) + (shade_levels - 1) / 2) / (shade_levels - 1)
        else
            (shade_lo + shade_hi) / 2;
        palette[boxes.items.len + level] = .{ 0, 0, 0, @intCast(alpha) };
    }
    if (shade_distinct > 0) for (shade_lo..shade_hi + 1) |alpha| {
        const level = if (shade_hi > shade_lo)
            ((alpha - shade_lo) * (shade_levels - 1) + (shade_hi - shade_lo) / 2) / (shade_hi - shade_lo)
        else
            0;
        shade_index[alpha] = @intCast(boxes.items.len + level);
    };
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
        if (isShade(color)) {
            indices[i] = shade_index[color[3]];
            continue;
        }
        if (ramp_count > 0) if (rampLevel(ramp.?, color)) |level| {
            indices[i] = @intCast(ramp_start + level);
            continue;
        };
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

test "a shadow ramp keeps evenly spaced levels" {
    // 60 levels of translucent black and 300 opaque colours into 64 entries.
    var pixels: [360 * 4]u8 = undefined;
    for (0..60) |i| pixels[i * 4 ..][0..4].* = .{ 0, 0, 0, @intCast(i + 1) };
    for (60..360) |i| pixels[i * 4 ..][0..4].* = .{ @truncate(i), @truncate(i * 3), @truncate(i * 5), 255 };
    var result = try reduce(std.testing.allocator, &pixels, 64);
    defer result.deinit(std.testing.allocator);
    try std.testing.expect(result.palette.len <= 64);
    var worst: u8 = 0;
    for (0..60) |i| {
        const entry = result.palette[result.indices[i]];
        try std.testing.expectEqual([3]u8{ 0, 0, 0 }, entry[0..3].*);
        const wanted: u8 = @intCast(i + 1);
        worst = @max(worst, if (entry[3] > wanted) entry[3] - wanted else wanted - entry[3]);
    }
    // 8 levels over 59 steps of alpha: no pixel is more than 5 off.
    try std.testing.expect(worst <= 5);
}
