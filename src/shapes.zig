//! A scene's shapes in space, for a web page to paint from any angle.
//!
//! What `svg.zig` paints turns with the view: the corners, normals and
//! colours of a scene's primitives stay what they are, and only the order
//! they are painted in and how light and faded they come out follow the
//! angle. So the shapes are written once, and `spin/zdepict-spin.js` paints
//! them as `svg.zig` does, on a canvas and at whatever angle it is at.
//!
//! The file is JSON:
//!
//! - `zdepict`: 1, the version of this layout.
//! - `size`: width and height of the picture, in pixels, and `scale`: its
//!   pixels per Angstrom, the largest at which the whole turn fits.
//! - `middle`: the y, in Angstroms, at the middle of the picture. The
//!   shapes turn about x = z = 0.
//! - `lines`: width of the lines within a body and of the outer one, in
//!   pixels.
//! - `ink`, `background` (or null) and `colors`: `rrggbb`.
//! - `light`: the unit vector to the light. `grazed` and `inside`: how dark
//!   a face it grazes and the inside of a helix are. `fog`: how far the
//!   farthest shapes fade to the background (white without one), and their
//!   ink of that.
//! - `shapes`: a list for each, in the order the scene has them. Lengths are
//!   in hundredths of an Angstrom, x right, y up and z toward the reader.
//!
//!     [0, color, lined, nx, ny, nz, left0, right0, right1, left1]  ribbon
//!     [1, color, width, strip, index, from, to]                    tube
//!     [2, from, to, anchor]                                        ink
//!     [3, color, radius, center]                                   ball
//!     [3, color, radius, center, anchor]                           cap
//!
//!   Each corner is three numbers of the list; the normal is in hundredths
//!   too. Tubes of one strip with consecutive indices continue each other.
//!   An anchor is the point whose depth the shape is painted at: just over
//!   it for ink, just under it for a cap.
//!
//! A surface cannot be written: which of its faces and edges are there at
//! all depends on where it is seen from.

const std = @import("std");
const scene_mod = @import("scene.zig");
const svg = @import("svg.zig");
const paint = @import("paint.zig");
const style = @import("style.zig");
const vec = @import("vec.zig");

const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;
const Prim = scene_mod.Prim;
const Rgb = style.Rgb;
const Vec3 = vec.Vec3;

pub const Options = struct {
    width: u32 = 800,
    height: u32 = 600,
    /// Empty margin on every side, in pixels.
    margin: f32 = 16,
    /// `null` leaves the background transparent.
    background: ?Rgb = null,
    /// The point, in the scene's space, that the shapes turn about and that
    /// is put in the middle; without one they turn about the scene's own
    /// axis.
    center: ?Vec3 = null,
    /// Where the light comes from.
    light: Vec3 = scene_mod.light,
};

pub const Error = Allocator.Error || Writer.Error || error{Surface};

fn cornersOf(kind: scene_mod.Kind) usize {
    return switch (kind) {
        .ribbon, .face => 4,
        .tube, .ink => 2,
        .ball => 1,
    };
}

/// Writes the shapes of `scene`.
pub fn write(gpa: Allocator, w: *Writer, scene: *const scene_mod.Scene, options: Options) Error!void {
    const origin: Vec3 = options.center orelse .{ 0, 0, 0 };
    // What the whole turn sweeps through: as far from the axis as anything
    // is, and as high and low.
    var reach: f32 = 1e-3;
    var low = std.math.inf(f32);
    var high = -std.math.inf(f32);
    for (scene.prims) |prim| {
        if (prim.kind == .face) return error.Surface;
        const pad = if (prim.kind == .tube or prim.kind == .ball) prim.size else 0;
        const count = cornersOf(prim.kind);
        for (prim.points[0..count], prim.depths[0..count]) |p, z| {
            reach = @max(reach, std.math.hypot(p[0] - origin[0], z - origin[2]) + pad);
            low = @min(low, p[1] - origin[1] - pad);
            high = @max(high, p[1] - origin[1] + pad);
        }
    }
    if (scene.prims.len == 0) {
        low = 0;
        high = 0;
    }
    if (options.center != null) {
        high = @max(high, -low);
        low = -high;
    }
    // Placed and lined as an SVG of that extent.
    const swept: scene_mod.Scene = .{ .prims = &.{}, .min = .{ -reach, low }, .max = .{ reach, high }, .style = scene.style };
    const t = svg.transformOf(&swept, .{ .width = options.width, .height = options.height, .margin = options.margin });
    const line = svg.lineOf(t);

    try w.print("{{\"zdepict\":1,\"size\":[{d},{d}],\"scale\":{d:.4},\"middle\":{d:.3},\"lines\":[{d:.3},{d:.3}],\"ink\":\"{f}\",\"background\":", .{
        options.width, options.height, t.scale, t.cy, line * paint.inner_weight, line * paint.outer_weight, hex(style.ink),
    });
    if (options.background) |rgb| try w.print("\"{f}\"", .{hex(rgb)}) else try w.writeAll("null");
    const light = vec.normalizeOr(options.light, scene_mod.light);
    try w.print(",\"light\":[{d:.4},{d:.4},{d:.4}],\"grazed\":{d},\"inside\":{d},\"fog\":[{d},{d}],\"colors\":[", .{
        light[0], light[1], light[2], scene_mod.grazed, scene_mod.inside, scene_mod.fog_strength, scene_mod.ink_fog,
    });
    var colors: std.AutoArrayHashMapUnmanaged(Rgb, void) = .empty;
    defer colors.deinit(gpa);
    for (scene.prims) |prim| {
        if (prim.kind == .ink) continue;
        if ((try colors.getOrPut(gpa, prim.base)).found_existing) continue;
        if (colors.count() > 1) try w.writeByte(',');
        try w.print("\"{f}\"", .{hex(prim.base)});
    }
    try w.writeAll("],\"shapes\":[");
    for (scene.prims, 0..) |prim, i| {
        if (i > 0) try w.writeAll(",\n");
        const color = colors.getIndex(prim.base) orelse 0;
        switch (prim.kind) {
            .ribbon => try w.print("[0,{d},{d},{d},{d},{d}", .{ color, @intFromBool(prim.lined), hundredths(prim.normal[0]), hundredths(prim.normal[1]), hundredths(prim.normal[2]) }),
            .tube => try w.print("[1,{d},{d},{d},{d}", .{ color, hundredths(prim.size), prim.strip, prim.index }),
            .ink => try w.writeAll("[2"),
            .ball => try w.print("[3,{d},{d}", .{ color, hundredths(prim.size) }),
            .face => unreachable,
        }
        const count = cornersOf(prim.kind);
        for (prim.points[0..count], prim.depths[0..count]) |p, z| try writePoint(w, .{ p[0], p[1], z }, origin);
        if (prim.anchor) |at| try writePoint(w, at, origin);
        try w.writeByte(']');
    }
    try w.writeAll("]}\n");
}

fn writePoint(w: *Writer, p: Vec3, origin: Vec3) Writer.Error!void {
    for (p, origin) |v, o| try w.print(",{d}", .{hundredths(v - o)});
}

fn hundredths(v: f32) i32 {
    return @intFromFloat(@round(std.math.clamp(v, -1e6, 1e6) * 100));
}

const Hex = struct {
    rgb: Rgb,

    pub fn format(self: Hex, w: *Writer) Writer.Error!void {
        try w.print("{x:0>2}{x:0>2}{x:0>2}", .{ self.rgb[0], self.rgb[1], self.rgb[2] });
    }
};

fn hex(rgb: Rgb) Hex {
    return .{ .rgb = rgb };
}

test "a scene's shapes are written with the scale that holds the whole turn" {
    const gpa = std.testing.allocator;
    // A ball 10 A in front of the axis comes round to 10 A beside it.
    var prims = [_]Prim{
        .{ .kind = .ball, .z = 10, .strip = 0, .index = 0, .points = .{ .{ 0, 1 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 } }, .depths = .{ 10, 0, 0, 0 }, .size = 2, .base = .{ 255, 0, 16 } },
        .{ .kind = .tube, .z = 0, .strip = 7, .index = 3, .points = .{ .{ 0, 0 }, .{ 1.25, 0 }, .{ 0, 0 }, .{ 0, 0 } }, .size = 0.5, .base = .{ 255, 0, 16 } },
    };
    const scene: scene_mod.Scene = .{ .prims = &prims, .min = .{ -2, -1 }, .max = .{ 2, 3 }, .style = .atoms };
    var out: Writer.Allocating = .init(gpa);
    defer out.deinit();
    try write(gpa, &out.writer, &scene, .{ .width = 256, .height = 256, .margin = 8 });
    const parsed = try std.json.parseFromSlice(std.json.Value, gpa, out.written(), .{});
    defer parsed.deinit();
    const root = parsed.value.object;
    try std.testing.expectApproxEqAbs(@as(f64, 10), root.get("scale").?.float, 1e-3);
    try std.testing.expectEqual(@as(usize, 1), root.get("colors").?.array.items.len);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "\"colors\":[\"ff0010\"],\"shapes\":[[3,0,200,0,100,1000],\n[1,0,50,7,3,0,0,0,125,0,0]]}") != null);

    // Turned about a point of its own, everything is written from there.
    out.clearRetainingCapacity();
    try write(gpa, &out.writer, &scene, .{ .center = .{ 0, 1, 10 } });
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "[3,0,200,0,0,0]") != null);
}

test "a surface is refused" {
    var prims = [_]Prim{.{ .kind = .face, .z = 0, .strip = 0, .index = 0 }};
    const scene: scene_mod.Scene = .{ .prims = &prims, .min = .{ 0, 0 }, .max = .{ 1, 1 }, .style = .surface };
    var buffer: [64]u8 = undefined;
    var w: Writer = .fixed(&buffer);
    try std.testing.expectError(error.Surface, write(std.testing.allocator, &w, &scene, .{}));
}
