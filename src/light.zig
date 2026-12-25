//! The light a picture is shaded by: where it comes from, its colour, the
//! colour of the shade, and a second light that fills what the first leaves
//! dark.
//!
//! Directions point from what is drawn to the light, in the picture's own
//! axes: right, up, and toward the reader. They stay where they are when the
//! structure is turned.
//!
//! Definitions, for a colour `F` in full light and the brightness `s` that a
//! look's tones and the contact shadows leave of it, 0 to 1:
//! - `k` is how far a place is in the light: 0 where `s` is seven eighths of
//!   what the look leaves in its deepest tone, or less, and 1 where `s` is 1.
//! - Without a colour of the shade, `F` is multiplied by `s` and by the
//!   colour of the light, the latter as far as `k`.
//! - With one, `F` is multiplied by the mix of the two colours at `k` and by
//!   0.55 + 0.45 `k`: a shade that has a colour is lit by it, and is not
//!   darkened as far.
//! - The second light moves a colour toward `F` in the light's own colour, by
//!   its strength, its tone there, the contact shadows and 1 - `k`. So it
//!   never burns out, and adds nothing where the first light is full.

const std = @import("std");
const style = @import("style.zig");

const Rgb = style.Rgb;
pub const Direction = [3]f32;

/// What is asked for. `null` is the usual light.
pub const Options = struct {
    from: ?Direction = null,
    color: ?Rgb = null,
    shade_color: ?Rgb = null,
    second: ?Direction = null,
    second_color: ?Rgb = null,
    /// `null` is `default_second_strength`.
    second_strength: ?f32 = null,

    /// What is not given, as `named` has it.
    pub fn over(self: Options, named: Options) Options {
        return .{
            .from = self.from orelse named.from,
            .color = self.color orelse named.color,
            .shade_color = self.shade_color orelse named.shade_color,
            .second = self.second orelse named.second,
            .second_color = self.second_color orelse named.second_color,
            .second_strength = self.second_strength orelse named.second_strength,
        };
    }
};

/// Lights that go together, by name.
pub const Named = enum {
    usual,
    dusk,
    candle,
    night,

    pub fn options(self: Named) Options {
        return switch (self) {
            .usual => .{},
            // A low sun, and a shade lit by the sky.
            .dusk => .{ .color = .{ 0xff, 0xeb, 0xcc }, .shade_color = .{ 0x4d, 0x6b, 0xd1 } },
            // A flame before and below, and a cool night around it.
            .candle => .{
                .from = .{ 0.12, -0.62, 0.70 },
                .color = .{ 0xff, 0xcb, 0x85 },
                .shade_color = .{ 0x4a, 0x30, 0x3c },
                .second = .{ -0.60, 0.65, 0.35 },
                .second_color = .{ 0x6f, 0x8c, 0xe0 },
                .second_strength = 0.35,
            },
            // The moon: a dark ground for lamps.
            .night => .{ .color = .{ 0x62, 0x78, 0xae }, .shade_color = .{ 0x1c, 0x28, 0x52 } },
        };
    }

    /// What is behind the picture unless a background is given.
    pub fn background(self: Named) ?Rgb {
        return switch (self) {
            .usual, .dusk => null,
            .candle => .{ 0x17, 0x10, 0x12 },
            .night => .{ 0x0b, 0x10, 0x20 },
        };
    }
};

pub const default_second_strength: f32 = 0.6;

/// The usual light, from the upper left.
pub const usual = normalized(.{ -0.42, 0.56, 0.72 });
pub const usual_half = halfOf(usual);

fn normalized(v: Direction) Direction {
    const len = @sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    return .{ v[0] / len, v[1] / len, v[2] / len };
}

/// Halfway between a light and the reader: a surface that faces there
/// mirrors the light to the reader.
fn halfOf(from: Direction) Direction {
    const sum: Direction = .{ from[0], from[1], from[2] + 1 };
    // Straight behind, no surface mirrors it.
    if (sum[0] * sum[0] + sum[1] * sum[1] + sum[2] * sum[2] < 1e-6) return .{ 0, 0, -1 };
    return normalized(sum);
}

fn dot(a: Direction, b: Direction) f32 {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

const words = [_]struct { []const u8, Direction }{
    .{ "left", .{ -0.6, 0, 0 } },
    .{ "right", .{ 0.6, 0, 0 } },
    .{ "top", .{ 0, 0.6, 0 } },
    .{ "bottom", .{ 0, -0.6, 0 } },
    .{ "front", .{ 0, 0, 0.7 } },
    .{ "back", .{ 0, 0, -1.2 } },
};

/// Three numbers `x,y,z`, or words joined by `-`: `left` or `right`, `top`
/// or `bottom`, `front` or `back`. Words without `back` light from the
/// reader's side. `null` for anything else.
pub fn parse(text: []const u8) ?Direction {
    const given = std.mem.trim(u8, text, " ");
    var sum: Direction = .{ 0, 0, 0 };
    if (std.mem.indexOfScalar(u8, given, ',') != null) {
        var parts = std.mem.splitScalar(u8, given, ',');
        for (&sum) |*one| {
            one.* = std.fmt.parseFloat(f32, std.mem.trim(u8, parts.next() orelse return null, " ")) catch return null;
            if (!(@abs(one.*) <= 1e6)) return null;
        }
        if (parts.next() != null) return null;
    } else {
        sum[2] = 0.7;
        var used: [3]bool = @splat(false);
        var parts = std.mem.splitScalar(u8, given, '-');
        next: while (parts.next()) |part| {
            for (words) |word| {
                if (!std.ascii.eqlIgnoreCase(part, word[0])) continue;
                for (word[1], &used, 0..) |k, *is, axis| {
                    if (k == 0) continue;
                    if (is.*) return null;
                    is.* = true;
                    if (axis == 2) sum[2] = 0;
                    sum[axis] += k;
                }
                continue :next;
            }
            return null;
        }
    }
    const largest = @max(@abs(sum[0]), @max(@abs(sum[1]), @abs(sum[2])));
    if (!(largest > 1e-6)) return null;
    return normalized(.{ sum[0] / largest, sum[1] / largest, sum[2] / largest });
}

/// The light, as a painter asks about it.
pub const Lighting = struct {
    from: Direction = usual,
    half: Direction = usual_half,
    /// Whether the light is where it always was, and the drop shadow too.
    moved: bool = false,
    /// Each 0 to 1.
    color: [3]f32 = .{ 1, 1, 1 },
    shade: ?[3]f32 = null,
    second: ?Second = null,
    /// Whether anything but the direction differs from the usual light.
    colored: bool = false,

    pub const Second = struct { from: Direction, half: Direction, color: [3]f32, strength: f32 };

    pub fn of(options: Options) Lighting {
        var out: Lighting = .{};
        if (options.from) |from| {
            out.from = normalized(from);
            out.half = halfOf(out.from);
            out.moved = true;
        }
        if (options.color) |rgb| out.color = shares(rgb);
        if (options.shade_color) |rgb| out.shade = shares(rgb);
        if (options.second) |from| {
            const strength = std.math.clamp(options.second_strength orelse default_second_strength, 0, 1);
            if (strength > 0) out.second = .{
                .from = normalized(from),
                .half = halfOf(normalized(from)),
                .color = if (options.second_color) |rgb| shares(rgb) else .{ 1, 1, 1 },
                .strength = strength,
            };
        }
        out.colored = options.color != null or out.shade != null or out.second != null;
        return out;
    }

    /// The same lights without their colours, for a look that lays lines or
    /// one ink by how much light there is.
    pub fn grey(self: Lighting) Lighting {
        var out = self;
        out.color = .{ 1, 1, 1 };
        out.shade = null;
        if (out.second) |*second| second.color = .{ 1, 1, 1 };
        out.colored = out.second != null;
        return out;
    }

    /// The cosine of the angle to the first light.
    pub fn first(self: *const Lighting, normal: Direction) f32 {
        return dot(normal, self.from);
    }

    /// Of the angle to its highlight.
    pub fn gloss(self: *const Lighting, normal: Direction) f32 {
        return dot(normal, self.half);
    }

    /// The light of both, as one cosine.
    pub fn both(self: *const Lighting, normal: Direction) f32 {
        const cosine = self.first(normal);
        const second = self.second orelse return cosine;
        return @max(cosine, second.strength * dot(normal, second.from));
    }

    /// `rgb` in full light as it is where `lit` is left of it by the tones
    /// and the contact shadows, `floor` being what the deepest tone leaves;
    /// `fill` is the second light there, 0 to 1.
    pub fn on(self: *const Lighting, rgb: [3]f32, lit: f32, floor: f32, fill: f32) [3]f32 {
        const k = within(lit, floor);
        const tint = self.tintAt(lit, k);
        var out: [3]f32 = undefined;
        for (&out, rgb, tint, 0..) |*c, full, share, axis| {
            c.* = full * share;
            if (self.second) |second| c.* += (full * second.color[axis] - c.*) * fill * (1 - k);
        }
        return out;
    }

    /// How far a place left `lit` is in the light, 0 to 1.
    pub fn within(lit: f32, floor: f32) f32 {
        const low = floor_share * floor;
        if (low > 0.999) return 1;
        return std.math.clamp((lit - low) / (1 - low), 0, 1);
    }

    fn tintAt(self: *const Lighting, lit: f32, k: f32) [3]f32 {
        var out: [3]f32 = undefined;
        const low = self.shade orelse [3]f32{ 1, 1, 1 };
        const bright = if (self.shade != null) 0.55 + 0.45 * k else lit;
        for (&out, low, self.color) |*share, from, to| share.* = bright * (from + (to - from) * k);
        return out;
    }

    /// The offset of the drop shadow, right and down, as shares of the
    /// picture's width: away from the light, and less for one that is nearly
    /// in front.
    pub fn cast(self: *const Lighting) [2]f32 {
        if (!self.moved) return .{ 0.012, 0.020 };
        const across = std.math.hypot(self.from[0], self.from[1]);
        const share = shadow_length / @max(across, 0.7);
        return .{ -self.from[0] * share, self.from[1] * share };
    }
};

/// Where the shade is whole, as a share of what the deepest tone leaves.
pub const floor_share: f32 = 0.875;
const shadow_length: f32 = 0.0233;

fn shares(rgb: Rgb) [3]f32 {
    var out: [3]f32 = undefined;
    for (&out, rgb) |*share, c| share.* = @as(f32, @floatFromInt(c)) / 255;
    return out;
}

test "a light is given as numbers or as words" {
    const from = parse("0,0,3").?;
    try std.testing.expectEqual(@as(f32, 1), from[2]);
    const corner = parse("bottom-right").?;
    try std.testing.expect(corner[0] > 0.3 and corner[1] < -0.3 and corner[2] > 0.3);
    try std.testing.expect(parse("top-back").?[2] < -0.5);
    try std.testing.expectEqual(@as(f32, 1), parse("front").?[2]);
    try std.testing.expect(@abs(dot(corner, corner) - 1) < 1e-5);
    // Vast and tiny numbers are directions too.
    try std.testing.expect(@abs(parse("1e6,0,0").?[0] - 1) < 1e-5);
    for ([_][]const u8{ "", "0,0,0", "1,2", "1,2,3,4", "up", "left-right", "left-left", "nan,0,1", "left-", "1" }) |text| {
        try std.testing.expectEqual(@as(?Direction, null), parse(text));
    }
}

test "the usual light changes nothing, and its colours only where they reach" {
    const plain: Lighting = .of(.{});
    try std.testing.expect(!plain.colored and !plain.moved);
    try std.testing.expectEqual(usual, plain.from);
    const grey: [3]f32 = .{ 200, 200, 200 };

    const warm: Lighting = .of(.{ .color = .{ 255, 128, 0 } });
    // Full light takes the colour, and the deepest shade none of it.
    const full = warm.on(grey, 1, 0.4, 0);
    try std.testing.expect(full[0] == 200 and full[2] == 0);
    const deep = warm.on(grey, 0.35, 0.4, 0);
    try std.testing.expect(@abs(deep[0] - 70) < 0.01 and @abs(deep[2] - 70) < 0.01);

    const dusk: Lighting = .of(.{ .shade_color = .{ 0, 0, 255 } });
    const blue = dusk.on(grey, 0.1, 0.4, 0);
    try std.testing.expect(blue[0] == 0 and @abs(blue[2] - 110) < 0.01);
}

test "a second light fills the shade and leaves the light alone" {
    const two: Lighting = .of(.{ .second = .{ 0, 0, 1 }, .second_color = .{ 0, 0, 255 }, .second_strength = 1 });
    const grey: [3]f32 = .{ 200, 200, 200 };
    try std.testing.expectEqual(grey, two.on(grey, 1, 0.4, 1));
    const filled = two.on(grey, 0.3, 0.4, 1);
    try std.testing.expect(@abs(filled[2] - 200) < 0.01 and @abs(filled[0]) < 0.01);
    // As one cosine, the stronger of the two.
    try std.testing.expectEqual(@as(f32, 1), two.both(.{ 0, 0, 1 }));
    // Of no strength it is not there.
    try std.testing.expect(!Lighting.of(.{ .second = .{ 0, 0, 1 }, .second_strength = 0 }).colored);
}

test "lights by name give way to what is given" {
    const given: Options = .{ .color = .{ 1, 2, 3 } };
    const both = given.over(Named.dusk.options());
    try std.testing.expectEqual(Rgb{ 1, 2, 3 }, both.color.?);
    try std.testing.expectEqual(Named.dusk.options().shade_color, both.shade_color);
    try std.testing.expectEqual(@as(?Direction, null), both.from);
}

test "the shadow falls away from the light" {
    const usually: Lighting = .of(.{});
    try std.testing.expectEqual([2]f32{ 0.012, 0.020 }, usually.cast());
    const right: Lighting = .of(.{ .from = .{ 1, 0, 0 } });
    try std.testing.expect(right.cast()[0] < -0.02);
    const below: Lighting = .of(.{ .from = .{ 0, -1, 0.2 } });
    try std.testing.expect(below.cast()[1] < -0.02);
    const ahead: Lighting = .of(.{ .from = .{ 0, 0, 1 } });
    try std.testing.expectEqual(@as(f32, 0), @abs(ahead.cast()[0]));
}
