//! Geometry as data, for a graphics processor.
//!
//! The solid geometry of `solid.zig` goes to a `raster.Target`. A target
//! that has a `Mesh` to record into draws nothing and keeps what it is
//! handed instead: the spheres as they are, everything else as triangles.
//! The HTML viewer draws these with WebGL while the view is moving.
//!
//! Positions are in the space of the view the mesh was made for; whoever
//! draws it from another direction turns them by the difference.
//!
//! Layout, little-endian, both 24 bytes an element:
//! - a triangle vertex: position (three f32), normal (three i8 of 127 to
//!   the unit, one unused), colour (three u8, then the `Layer`), object id
//!   (u32). The corners go counter-clockwise as seen from the side the
//!   normals point to;
//! - a sphere: centre (three f32), radius (f32), colour (three u8, then
//!   the `Layer`), object id (u32).
//!
//! The top byte of an object id is the tag of what is drawn there (see
//! `raster.Target.tagged`).

const std = @import("std");
const vec = @import("vec.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;

pub const element_size = 24;

/// Which of the pictures `--see-through` lays over one another an element
/// belongs to; a picture without glass is all `whole`. The elements of a
/// mesh come in this order, each layer after the one before.
pub const Layer = enum(u8) {
    whole = 0,
    /// Under the glass: what `--within` draws of the surface's chains, the
    /// chains kept solid and every other chain.
    under = 1,
    /// The glass: the surface of the chains not kept solid.
    glass = 2,
    /// Over the glass: `--ligands-over` and `--over`.
    over = 3,
};

pub const Mesh = struct {
    gpa: Allocator,
    vertices: std.ArrayList(u8) = .empty,
    spheres: std.ArrayList(u8) = .empty,
    /// Set when memory ran out: the mesh is then incomplete.
    failed: bool = false,
    /// The layer of what is recorded next.
    layer: Layer = .whole,

    pub fn init(gpa: Allocator) Mesh {
        return .{ .gpa = gpa };
    }

    pub fn deinit(self: *Mesh) void {
        self.vertices.deinit(self.gpa);
        self.spheres.deinit(self.gpa);
    }

    pub fn vertexCount(self: *const Mesh) usize {
        return self.vertices.items.len / element_size;
    }

    pub fn sphereCount(self: *const Mesh) usize {
        return self.spheres.items.len / element_size;
    }

    fn putFloat(out: []u8, value: f32) void {
        std.mem.writeInt(u32, out[0..4], @bitCast(value), .little);
    }

    pub fn sphere(self: *Mesh, center: Vec3, radius: f32, rgb: [3]u8, id: u32) void {
        const out = self.spheres.addManyAsSlice(self.gpa, element_size) catch {
            self.failed = true;
            return;
        };
        for (0..3) |k| putFloat(out[k * 4 ..], center[k]);
        putFloat(out[12..], radius);
        out[16..20].* = .{ rgb[0], rgb[1], rgb[2], @backingInt(self.layer) };
        std.mem.writeInt(u32, out[20..24], id, .little);
    }

    pub fn triangle(self: *Mesh, p: [3]Vec3, n: [3]Vec3, rgb: [3]u8, id: u32) void {
        self.blended(p, n, .{ rgb, rgb, rgb }, id);
    }

    /// A triangle with a colour at each corner. It is recorded with its
    /// corners counter-clockwise as seen from where its normals point,
    /// however they are given, so that front and back can be told apart.
    pub fn blended(self: *Mesh, p: [3]Vec3, n: [3]Vec3, colors: [3][3]u8, id: u32) void {
        const out = self.vertices.addManyAsSlice(self.gpa, 3 * element_size) catch {
            self.failed = true;
            return;
        };
        const wound = vec.cross(vec.sub(p[1], p[0]), vec.sub(p[2], p[0]));
        const against = vec.dot(wound, vec.add(vec.add(n[0], n[1]), n[2])) < 0;
        const order: [3]usize = if (against) .{ 0, 2, 1 } else .{ 0, 1, 2 };
        for (order, 0..) |corner, at| {
            const v = out[at * element_size ..][0..element_size];
            const normal = vec.normalizeOr(n[corner], .{ 0, 0, 1 });
            for (0..3) |k| {
                putFloat(v[k * 4 ..], p[corner][k]);
                v[12 + k] = @bitCast(@as(i8, @intFromFloat(@round(std.math.clamp(normal[k], -1, 1) * 127))));
            }
            v[15] = 0;
            const rgb = colors[corner];
            v[16..20].* = .{ rgb[0], rgb[1], rgb[2], @backingInt(self.layer) };
            std.mem.writeInt(u32, v[20..24], id, .little);
        }
    }

    /// The layer of sphere `index`.
    pub fn sphereLayer(self: *const Mesh, index: usize) Layer {
        return @fromBackingInt(@intCast(self.spheres.items[index * element_size + 19]));
    }

    /// The layer of triangle vertex `index`.
    pub fn vertexLayer(self: *const Mesh, index: usize) Layer {
        return @fromBackingInt(@intCast(self.vertices.items[index * element_size + 19]));
    }

    fn getFloat(bytes: []const u8) f32 {
        return @bitCast(std.mem.readInt(u32, bytes[0..4], .little));
    }

    fn getPoint(bytes: []const u8) Vec3 {
        return .{ getFloat(bytes), getFloat(bytes[4..]), getFloat(bytes[8..]) };
    }

    /// How far along `direction` (a unit vector) from `origin` the line
    /// through them last touches the mesh: the surface that someone
    /// looking back along `direction` sees. `null` where it misses.
    pub fn farthest(self: *const Mesh, origin: Vec3, direction: Vec3) ?f32 {
        var best: ?f32 = null;
        var at: usize = 0;
        while (at + 3 * element_size <= self.vertices.items.len) : (at += 3 * element_size) {
            const a = getPoint(self.vertices.items[at..]);
            const edge1 = vec.sub(getPoint(self.vertices.items[at + element_size ..]), a);
            const edge2 = vec.sub(getPoint(self.vertices.items[at + 2 * element_size ..]), a);
            const p = vec.cross(direction, edge2);
            const det = vec.dot(edge1, p);
            if (@abs(det) < 1e-12) continue;
            const inv = 1 / det;
            const from = vec.sub(origin, a);
            const u = vec.dot(from, p) * inv;
            if (u < 0 or u > 1) continue;
            const q = vec.cross(from, edge1);
            const v = vec.dot(direction, q) * inv;
            if (v < 0 or u + v > 1) continue;
            const t = vec.dot(edge2, q) * inv;
            if (best == null or t > best.?) best = t;
        }
        at = 0;
        while (at + element_size <= self.spheres.items.len) : (at += element_size) {
            const to = vec.sub(getPoint(self.spheres.items[at..]), origin);
            const radius = getFloat(self.spheres.items[at + 12 ..]);
            const along = vec.dot(to, direction);
            const off = vec.dot(to, to) - along * along;
            if (off > radius * radius) continue;
            const t = along + @sqrt(radius * radius - off);
            if (best == null or t > best.?) best = t;
        }
        return best;
    }
};

test "a line through a mesh finds the surface nearest the eye" {
    var mesh = Mesh.init(std.testing.allocator);
    defer mesh.deinit();
    const up: Vec3 = .{ 0, 0, 1 };
    mesh.triangle(.{ .{ -1, -1, 0 }, .{ 3, -1, 0 }, .{ -1, 3, 0 } }, .{ up, up, up }, .{ 1, 2, 3 }, 1);
    mesh.triangle(.{ .{ -1, -1, 2 }, .{ 0.5, -1, 2 }, .{ -1, 0.5, 2 } }, .{ up, up, up }, .{ 1, 2, 3 }, 2);
    mesh.sphere(.{ 5, 5, 1 }, 0.5, .{ 1, 2, 3 }, 3);
    // Under both triangles the upper one is seen, beside it the lower.
    try std.testing.expectEqual(@as(?f32, 2), mesh.farthest(.{ -0.5, -0.5, 0 }, up));
    try std.testing.expectEqual(@as(?f32, 0), mesh.farthest(.{ 1, 1, 0 }, up));
    try std.testing.expectApproxEqAbs(@as(f32, 1.5), mesh.farthest(.{ 5, 5, 0 }, up).?, 1e-5);
    try std.testing.expectEqual(@as(?f32, null), mesh.farthest(.{ 9, 9, 0 }, up));
}

test "a mesh keeps spheres and triangles as 24-byte elements" {
    var mesh = Mesh.init(std.testing.allocator);
    defer mesh.deinit();
    mesh.sphere(.{ 1, 2, 3 }, 0.5, .{ 10, 20, 30 }, 7);
    const up: Vec3 = .{ 0, 0, 2 };
    mesh.triangle(.{ .{ 0, 0, 0 }, .{ 1, 0, 0 }, .{ 0, 1, 0 } }, .{ up, up, up }, .{ 1, 2, 3 }, 0x01020304);
    try std.testing.expect(!mesh.failed);
    try std.testing.expectEqual(@as(usize, 1), mesh.sphereCount());
    try std.testing.expectEqual(@as(usize, 3), mesh.vertexCount());
    try std.testing.expectEqual(@as(f32, 0.5), @as(f32, @bitCast(std.mem.readInt(u32, mesh.spheres.items[12..16], .little))));
    const second = mesh.vertices.items[element_size..][0..element_size];
    try std.testing.expectEqual(@as(f32, 1), @as(f32, @bitCast(std.mem.readInt(u32, second[0..4], .little))));
    // The normal is stored at unit length.
    try std.testing.expectEqualSlices(u8, &.{ 0, 0, 127, 0 }, second[12..16]);
    // The colour, then the layer.
    try std.testing.expectEqualSlices(u8, &.{ 1, 2, 3, 0 }, second[16..20]);
    mesh.layer = .glass;
    mesh.sphere(.{ 1, 2, 3 }, 0.5, .{ 10, 20, 30 }, 8);
    try std.testing.expectEqual(Layer.whole, mesh.sphereLayer(0));
    try std.testing.expectEqual(Layer.glass, mesh.sphereLayer(1));
    try std.testing.expectEqual(Layer.whole, mesh.vertexLayer(2));
    try std.testing.expectEqualSlices(u8, &.{ 4, 3, 2, 1 }, second[20..24]);
}
