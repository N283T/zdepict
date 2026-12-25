//! Lamps: chosen atoms that shine in a colour of their own and light what is
//! around them, up to a reach in Angstroms.
//!
//! Definitions, in the space of the picture's view and in Angstroms:
//! - A ligand, an ion or a water that is chosen is one lamp, at the middle of
//!   its chosen atoms. A polymer is one for every `run` residues.
//! - At a distance `d` a lamp of reach `R` gives (1 - (d/R)^2)^2 / (1 +
//!   3 (d/R)^2) of its light: all of it at the lamp, and none from `R` on.
//! - It lights a surface by the cosine of the angle to it, wrapped `wrap` past
//!   the terminator. Nothing casts a shadow from it but the contact shadows.
//! - Several lamps add as light does through screens: what each leaves dark
//!   is multiplied, so that they never burn out.
//! - What is drawn within `source_radius[0]` of a chosen atom is the lamp
//!   itself and shines, and less and less up to `source_radius[1]`.

const std = @import("std");
const raster = @import("raster.zig");
const select = @import("select.zig");
const structure = @import("structure.zig");
const style = @import("style.zig");
const vec = @import("vec.zig");
const orient = @import("orient.zig");

const Allocator = std.mem.Allocator;
const Rgb = style.Rgb;

/// A lamp as it is asked for.
pub const Given = struct { selection: []const u8, rgb: Rgb };

pub const default_reach: f32 = 25;
pub const max_reach: f32 = 500;

/// How many residues of a polymer make one lamp.
const run = 8;
const wrap: f32 = 0.3;
const source_radius: [2]f32 = .{ 1.7, 3.0 };
/// How strongly a lamp lights what is next to it.
const strength: f32 = 2.4;
/// How much of its light a surface of any colour gives back: a blue one
/// shows an orange lamp too.
const white: f32 = 0.30;

/// The lamps of a picture where they are in it.
pub const Placed = struct {
    lamps: []Lamp,
    sources: []Lamp,
    /// The colour of each kind, 0 to 1.
    colors: [][3]f32,
    reach: f32,
    /// How many pixels down there are for one across: not 1 where the
    /// pixels of a picture are not square.
    aspect: f32,

    pub const Lamp = struct { at: vec.Vec3, kind: u16 };

    /// `null` where nothing chosen is there.
    pub fn of(gpa: Allocator, model: *const structure.Structure, view: orient.View, given: []const Given, reach: f32, ids: structure.ChainIds, aspect: f32) Allocator.Error!?Placed {
        var arena_state: std.heap.ArenaAllocator = .init(gpa);
        defer arena_state.deinit();
        var lamps: std.ArrayList(Lamp) = .empty;
        defer lamps.deinit(gpa);
        var sources: std.ArrayList(Lamp) = .empty;
        defer sources.deinit(gpa);
        for (given, 0..) |one, kind| {
            _ = arena_state.reset(.retain_capacity);
            const chosen = try select.lenientAtoms(arena_state.allocator(), model, one.selection, ids);
            var sum: vec.Vec3 = .{ 0, 0, 0 };
            var count: f32 = 0;
            var start: ?structure.Atom = null;
            for (model.atoms, chosen) |atom, picked| {
                if (!picked) continue;
                if (start) |from| {
                    const same = atom.chain == from.chain and atom.hetero == from.hetero and
                        atom.group >= from.group and atom.group - from.group < if (atom.hetero) @as(u32, 1) else run;
                    if (!same) {
                        try lamps.append(gpa, .{ .at = vec.scale(sum, 1 / count), .kind = @intCast(kind) });
                        sum = .{ 0, 0, 0 };
                        count = 0;
                        start = atom;
                    }
                } else start = atom;
                const at = view.apply(atom.pos);
                try sources.append(gpa, .{ .at = at, .kind = @intCast(kind) });
                sum = vec.add(sum, at);
                count += 1;
            }
            if (count > 0) try lamps.append(gpa, .{ .at = vec.scale(sum, 1 / count), .kind = @intCast(kind) });
        }
        if (lamps.items.len == 0) return null;
        const colors = try gpa.alloc([3]f32, given.len);
        errdefer gpa.free(colors);
        for (colors, given) |*color, one| {
            for (color, one.rgb) |*share, c| share.* = @as(f32, @floatFromInt(c)) / 255;
        }
        const owned = try lamps.toOwnedSlice(gpa);
        errdefer gpa.free(owned);
        return .{ .lamps = owned, .sources = try sources.toOwnedSlice(gpa), .colors = colors, .reach = @max(reach, 1), .aspect = aspect };
    }

    pub fn deinit(self: *Placed, gpa: Allocator) void {
        gpa.free(self.lamps);
        gpa.free(self.sources);
        gpa.free(self.colors);
    }
};

/// The lamps as the pixels of a target meet them.
pub const Field = struct {
    placed: *const Placed,
    /// The kind of lamp each pixel shows, from 1; 0 for none.
    shining: []u16,
    /// How far each pixel is that lamp, 0 to 1.
    share: []f32,
    columns: usize,
    /// Where in `near` each tile's lamps start, and the end of the last.
    starts: []u32,
    near: []u32,

    const tile = 32;

    pub fn of(gpa: Allocator, target: *const raster.Target, placed: *const Placed) Allocator.Error!Field {
        const shining = try gpa.alloc(u16, target.width * target.height);
        errdefer gpa.free(shining);
        @memset(shining, 0);
        const share = try gpa.alloc(f32, shining.len);
        errdefer gpa.free(share);
        @memset(share, 0);
        for (placed.sources) |one| {
            const box = boxOf(target, placed.aspect, one.at, source_radius[1]) orelse continue;
            for (box[1]..box[3]) |y| {
                for (box[0]..box[2]) |x| {
                    const i = y * target.width + x;
                    if (target.id[i] == raster.background) continue;
                    const away = vec.sub(pointAt(target, placed.aspect, x, y), one.at);
                    const far = std.math.clamp((@sqrt(vec.dot(away, away)) - source_radius[0]) / (source_radius[1] - source_radius[0]), 0, 1);
                    const here = 1 - far * far * (3 - 2 * far);
                    if (here <= share[i]) continue;
                    share[i] = here;
                    shining[i] = one.kind + 1;
                }
            }
        }

        const columns = (target.width + tile - 1) / tile;
        const rows = (target.height + tile - 1) / tile;
        const starts = try gpa.alloc(u32, columns * rows + 1);
        errdefer gpa.free(starts);
        @memset(starts, 0);
        for (placed.lamps) |one| {
            const box = boxOf(target, placed.aspect, one.at, placed.reach) orelse continue;
            for (box[1] / tile..(box[3] - 1) / tile + 1) |row| {
                for (box[0] / tile..(box[2] - 1) / tile + 1) |column| starts[row * columns + column + 1] += 1;
            }
        }
        for (1..starts.len) |i| starts[i] += starts[i - 1];
        const near = try gpa.alloc(u32, starts[starts.len - 1]);
        errdefer gpa.free(near);
        const next = try gpa.dupe(u32, starts);
        defer gpa.free(next);
        for (placed.lamps, 0..) |one, k| {
            const box = boxOf(target, placed.aspect, one.at, placed.reach) orelse continue;
            for (box[1] / tile..(box[3] - 1) / tile + 1) |row| {
                for (box[0] / tile..(box[2] - 1) / tile + 1) |column| {
                    const at = &next[row * columns + column];
                    near[at.*] = @intCast(k);
                    at.* += 1;
                }
            }
        }
        return .{ .placed = placed, .shining = shining, .share = share, .columns = columns, .starts = starts, .near = near };
    }

    pub fn deinit(self: *Field, gpa: Allocator) void {
        gpa.free(self.shining);
        gpa.free(self.share);
        gpa.free(self.starts);
        gpa.free(self.near);
    }

    /// The colour of the lamp seen at pixel `i`, 0 to 1 each, or `null`.
    pub fn source(self: *const Field, i: usize) ?[3]f32 {
        return if (self.shining[i] == 0) null else self.placed.colors[self.shining[i] - 1];
    }

    /// `c`, of a surface whose own colour is `base`, with the light of the
    /// lamps on it: `open` is what the contact shadows leave.
    pub fn on(self: *const Field, target: *const raster.Target, x: usize, y: usize, base: [3]f32, c: [3]f32, open: f32) [3]f32 {
        const at = y / tile * self.columns + x / tile;
        const lamps = self.near[self.starts[at]..self.starts[at + 1]];
        if (lamps.len == 0) return c;
        const point = pointAt(target, self.placed.aspect, x, y);
        const normal = target.normal[y * target.width + x];
        var dark: [3]f32 = .{ 1, 1, 1 };
        for (lamps) |k| {
            const lamp = self.placed.lamps[k];
            const toward = vec.sub(lamp.at, point);
            const distance = @sqrt(vec.dot(toward, toward));
            const lit = received(distance / self.placed.reach, if (distance < 1e-3) 1 else vec.dot(toward, normal) / distance);
            if (lit <= 0) continue;
            for (&dark, self.placed.colors[lamp.kind], base) |*share, color, own| {
                share.* *= @exp(-strength * lit * open * color * (white + (1 - white) * own / 255));
            }
        }
        var out: [3]f32 = undefined;
        for (&out, c, dark) |*value, own, share| value.* = 255 - (255 - own) * share;
        return out;
    }

    fn received(share: f32, cosine: f32) f32 {
        if (share >= 1) return 0;
        const left = 1 - share * share;
        return left * left / (1 + 3 * share * share) * @max((cosine + wrap) / (1 + wrap), 0);
    }

    /// The colour of the lamp itself where it faces the reader by `toward`:
    /// whitest there.
    pub fn shine(color: [3]f32, toward: f32) [3]f32 {
        const core = 0.08 + 0.42 * toward * toward;
        var out: [3]f32 = undefined;
        for (&out, color) |*value, share| value.* = 255 * (share + (1 - share) * core);
        return out;
    }
};

fn pointAt(target: *const raster.Target, aspect: f32, x: usize, y: usize) vec.Vec3 {
    return .{
        (@as(f32, @floatFromInt(x)) + 0.5 - target.origin_x) / target.scale,
        (target.origin_y * aspect - @as(f32, @floatFromInt(y)) - 0.5) / (target.scale * aspect),
        target.depth[y * target.width + x],
    };
}

/// The pixels within `radius` of a point: first and one past the last, across
/// and down. `null` for none.
fn boxOf(target: *const raster.Target, aspect: f32, at: vec.Vec3, radius: f32) ?[4]usize {
    const middle: [2]f32 = .{ target.origin_x + at[0] * target.scale, (target.origin_y - at[1] * target.scale) * aspect };
    const half: [2]f32 = .{ radius * target.scale, radius * target.scale * aspect };
    const size: [2]f32 = .{ @floatFromInt(target.width), @floatFromInt(target.height) };
    var out: [4]usize = undefined;
    for (0..2) |k| {
        const lo = @max(@floor(middle[k] - half[k]), 0);
        const hi = @min(@ceil(middle[k] + half[k]) + 1, size[k]);
        if (!(lo < hi)) return null;
        out[k] = @intFromFloat(lo);
        out[k + 2] = @intFromFloat(hi);
    }
    return out;
}

test "a lamp lights what faces it within its reach" {
    try std.testing.expect(Field.received(0, 1) > 0.99);
    try std.testing.expect(Field.received(0.2, 1) > Field.received(0.6, 1));
    try std.testing.expectEqual(@as(f32, 0), Field.received(1, 1));
    try std.testing.expectEqual(@as(f32, 0), Field.received(0.1, -0.5));
    try std.testing.expect(Field.received(0.1, -0.1) > 0);
}
