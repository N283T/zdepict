//! Reducing an RGBA image to a palette.
//!
//! An indexed PNG is a third to a fifth the size of a truecolour one, and the
//! looks zdepict draws - a few flat tones per colour - lose little in the
//! reduction. This is median cut (Heckbert 1982) over the image's distinct
//! colours, alpha included: the box with the most pixels-times-spread is
//! split at its weighted median along its longest channel until there are as
//! many boxes as palette entries, and each box becomes the weighted mean of
//! its colours. A box can hold two hues, whose mean is neither, and a colour
//! by the edge of its box can be nearer to another box's mean; so each colour
//! then goes to the entry nearest to it, and the entries move to the means of
//! what they were given, a few times over (Lloyd's algorithm). There is no dithering: dither noise compresses badly and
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

/// Whether the translucent `color` is the rim of the letters, `rim`, over
/// nothing: the soft edge of the rim where the picture has no paper.
fn isRimEdge(rim: [3]u8, color: [4]u8) bool {
    if (color[3] == 0 or color[3] == 255) return false;
    var off: u32 = 0;
    for (0..3) |k| {
        const d = @as(i32, color[k]) - @as(i32, rim[k]);
        off += @intCast(d * d);
    }
    return off <= 6 * 6;
}

/// Evenly spaced levels of alpha of one colour, given palette entries of
/// their own: the drop shadow (translucent black) and the edge of the
/// letters' rim over nothing.
const AlphaRamp = struct {
    present: [256]bool = @splat(false),
    lo: usize = 255,
    hi: usize = 0,
    distinct: usize = 0,
    levels: usize = 0,
    index: [256]u8 = @splat(0),

    fn see(self: *AlphaRamp, alpha: u8) void {
        if (self.present[alpha]) return;
        self.present[alpha] = true;
        self.distinct += 1;
        self.lo = @min(self.lo, alpha);
        self.hi = @max(self.hi, alpha);
    }

    /// Takes at most `most` levels.
    fn plan(self: *AlphaRamp, most: usize) void {
        self.levels = @min(self.distinct, most);
    }

    /// Writes the levels as `rgb` into `palette` from `start` on, and
    /// which of them each alpha seen is.
    fn fill(self: *AlphaRamp, palette: [][4]u8, start: usize, rgb: [3]u8) void {
        const lo = self.lo;
        const hi = self.hi;
        const levels = self.levels;
        for (0..levels) |level| {
            const alpha = if (levels > 1)
                lo + (level * (hi - lo) + (levels - 1) / 2) / (levels - 1)
            else
                (lo + hi) / 2;
            palette[start + level] = .{ rgb[0], rgb[1], rgb[2], @intCast(alpha) };
        }
        if (levels > 0) for (lo..hi + 1) |alpha| {
            const level = if (hi > lo and levels > 1)
                ((alpha - lo) * (levels - 1) + (hi - lo) / 2) / (hi - lo)
            else
                0;
            self.index[alpha] = @intCast(start + level);
        };
    }
};

/// How often the colours are given to the entries nearest to them.
const rounds = 3;

/// Moves every entry of `palette` to the weighted mean of the colours it
/// has; one that has none stays.
fn toMeans(palette: [][4]u8, entries: []const Entry) void {
    var sums: [256][4]u64 = @splat(@splat(0));
    var weights: [256]u64 = @splat(0);
    for (entries) |entry| {
        weights[entry.box] += entry.count;
        for (0..4) |k| sums[entry.box][k] += @as(u64, entry.color[k]) * entry.count;
    }
    for (palette, sums[0..palette.len], weights[0..palette.len]) |*color, sum, weight| {
        if (weight == 0) continue;
        for (0..4) |k| color[k] = @intCast((sum[k] + weight / 2) / weight);
    }
}

/// Gives every colour to the entry of `palette` nearest to it, the first of
/// two as near.
fn toNearest(palette: []const [4]u8, entries: []Entry) void {
    // Sorted by the sum of the channels, which bounds the distance from
    // below, the entries that can be nearer are a few about the colour's own.
    const Place = struct { sum: i32, index: u16 };
    var places: [256]Place = undefined;
    for (palette, 0..) |color, i| places[i] = .{ .sum = channelSum(color), .index = @intCast(i) };
    const sorted = places[0..palette.len];
    std.mem.sort(Place, sorted, {}, struct {
        fn less(_: void, a: Place, b: Place) bool {
            return if (a.sum != b.sum) a.sum < b.sum else a.index < b.index;
        }
    }.less);
    for (entries) |*entry| {
        const sum = channelSum(entry.color);
        var best = entry.box;
        var least = distance(palette[best], entry.color);
        var above = std.sort.lowerBound(Place, sorted, sum, struct {
            fn order(wanted: i32, place: Place) std.math.Order {
                return std.math.order(wanted, place.sum);
            }
        }.order);
        var below = above;
        while (true) {
            // By Cauchy and Schwarz: the square of the difference of the
            // sums is at most four times the squared distance.
            const up = above < sorted.len and square(sorted[above].sum - sum) <= 4 * least;
            const down = below > 0 and square(sorted[below - 1].sum - sum) <= 4 * least;
            if (!up and !down) break;
            if (up) {
                consider(palette, entry.color, sorted[above].index, &best, &least);
                above += 1;
            }
            if (down) {
                below -= 1;
                consider(palette, entry.color, sorted[below].index, &best, &least);
            }
        }
        entry.box = best;
    }
}

fn consider(palette: []const [4]u8, color: [4]u8, index: u16, best: *u16, least: *i32) void {
    const off = distance(palette[index], color);
    if (off > least.* or (off == least.* and index >= best.*)) return;
    best.* = index;
    least.* = off;
}

fn square(value: i32) i32 {
    return value * value;
}

fn channelSum(color: [4]u8) i32 {
    return @as(i32, color[0]) + color[1] + color[2] + alpha_emphasis * @as(i32, color[3]);
}

/// The squared distance of two colours, alpha counting for more as it does
/// in the boxes.
fn distance(a: [4]u8, b: [4]u8) i32 {
    var sum: i32 = 0;
    for (0..4) |k| sum += square((@as(i32, a[k]) - b[k]) * @as(i32, if (k == 3) alpha_emphasis else 1));
    return sum;
}

/// As `reduce`, with the colours that lie between `ramp[0]` and `ramp[1]`
/// (text in the one colour set on a rim of the other, and its anti-aliased
/// edge) given evenly spaced entries of their own, so that letters keep
/// their colour among many others.
pub fn reduceAlong(gpa: Allocator, rgba: []const u8, max_colors: usize, ramp: ?[2][3]u8) Allocator.Error!Result {
    std.debug.assert(max_colors >= 2 and max_colors <= 256);
    const pixel_count = rgba.len / 4;
    const lettered = ramp != null and max_colors > 32;

    // Distinct colours. Fully transparent pixels are one colour whatever
    // their RGB says.
    // Translucent black is the drop shadow, a smooth ramp of alpha that
    // shows every step. It gets palette entries of its own, evenly spaced,
    // instead of competing with the colours for boxes. So does the soft
    // edge of the letters' rim where there is no paper under it, which
    // would otherwise be lumped with a grey of the picture.
    var shade: AlphaRamp = .{};
    var rim: AlphaRamp = .{};
    var seen: std.AutoHashMapUnmanaged(u32, u32) = .empty;
    defer seen.deinit(gpa);
    var entries: std.ArrayList(Entry) = .empty;
    defer entries.deinit(gpa);
    for (0..pixel_count) |i| {
        var color: [4]u8 = rgba[i * 4 ..][0..4].*;
        if (color[3] == 0) color = .{ 0, 0, 0, 0 };
        if (isShade(color)) {
            shade.see(color[3]);
            continue;
        }
        if (lettered) {
            if (rampLevel(ramp.?, color) != null) continue;
            if (isRimEdge(ramp.?[1], color)) {
                rim.see(color[3]);
                continue;
            }
        }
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

    shade.plan(@max(max_colors / 8, 1));
    rim.plan(@max(max_colors / 32, 1));
    const ramp_count: usize = if (lettered) ramp_levels else 0;
    const color_budget = if (entries.items.len == 0) 0 else @max(max_colors - shade.levels - rim.levels - ramp_count, 1);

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

    const palette = try gpa.alloc([4]u8, boxes.items.len + shade.levels + rim.levels + ramp_count);
    errdefer gpa.free(palette);
    shade.fill(palette, boxes.items.len, .{ 0, 0, 0 });
    if (lettered) rim.fill(palette, boxes.items.len + shade.levels, ramp.?[1]);
    const ramp_start = boxes.items.len + shade.levels + rim.levels;
    if (ramp_count > 0) for (0..ramp_levels) |level| {
        const t = @as(f32, @floatFromInt(level)) / (ramp_levels - 1);
        for (0..3) |k| palette[ramp_start + level][k] = @intFromFloat(@round(@as(f32, @floatFromInt(ramp.?[0][k])) + t * (@as(f32, @floatFromInt(ramp.?[1][k])) - @as(f32, @floatFromInt(ramp.?[0][k])))));
        palette[ramp_start + level][3] = 255;
    };
    for (boxes.items, 0..) |box, b| {
        for (entries.items[box.start..box.end]) |*entry| entry.box = @intCast(b);
    }
    toMeans(palette[0..boxes.items.len], entries.items);
    if (entries.items.len > boxes.items.len) for (0..rounds) |round| {
        toNearest(palette[0..boxes.items.len], entries.items);
        if (round + 1 < rounds) toMeans(palette[0..boxes.items.len], entries.items);
    };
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
            indices[i] = shade.index[color[3]];
            continue;
        }
        if (lettered) {
            if (rampLevel(ramp.?, color)) |level| {
                indices[i] = @intCast(ramp_start + level);
                continue;
            }
            if (isRimEdge(ramp.?[1], color)) {
                indices[i] = rim.index[color[3]];
                continue;
            }
        }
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

test "every colour takes the entry nearest to it" {
    var pixels: [4096 * 4]u8 = undefined;
    for (0..4096) |i| pixels[i * 4 ..][0..4].* = .{ @truncate(255 - i / 40), @truncate(255 - i / 20), @truncate((i * 37) % 180), @truncate(255 - i % 3) };
    var result = try reduce(std.testing.allocator, &pixels, 32);
    defer result.deinit(std.testing.allocator);
    for (0..4096) |i| {
        const color = pixels[i * 4 ..][0..4].*;
        const off = distance(result.palette[result.indices[i]], color);
        for (result.palette) |entry| try std.testing.expect(distance(entry, color) >= off);
    }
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

test "the edge of the letters' rim over nothing keeps its colour" {
    // Letters in dark grey on a white rim, over nothing, among many greys
    // of the picture: the rim's translucent edge stays white.
    // Eight levels over 100 steps of alpha: none more than 8 off.
    const ink = [3]u8{ 0x22, 0x22, 0x22 };
    const white = [3]u8{ 255, 255, 255 };
    var pixels: [400 * 4]u8 = undefined;
    for (0..300) |i| pixels[i * 4 ..][0..4].* = .{ @truncate(i), @truncate(i), @truncate(i / 2), @truncate(100 + i % 100) };
    for (300..400) |i| pixels[i * 4 ..][0..4].* = .{ 255, 255, 255, @intCast(i - 290) };
    var result = try reduceAlong(std.testing.allocator, &pixels, 256, .{ ink, white });
    defer result.deinit(std.testing.allocator);
    for (300..400) |i| {
        const entry = result.palette[result.indices[i]];
        try std.testing.expectEqual(white, entry[0..3].*);
        const wanted: i32 = @intCast(i - 290);
        try std.testing.expect(@abs(@as(i32, entry[3]) - wanted) <= 8);
    }
}
