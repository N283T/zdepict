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
//!   the unit, one unused), colour (three u8, one unused), object id (u32);
//! - a sphere: centre (three f32), radius (f32), colour (three u8, one
//!   unused), object id (u32).

const std = @import("std");
const vec = @import("vec.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;

pub const element_size = 24;

pub const Mesh = struct {
    gpa: Allocator,
    vertices: std.ArrayList(u8) = .empty,
    spheres: std.ArrayList(u8) = .empty,
    /// Set when memory ran out: the mesh is then incomplete.
    failed: bool = false,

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
        out[16..20].* = .{ rgb[0], rgb[1], rgb[2], 255 };
        std.mem.writeInt(u32, out[20..24], id, .little);
    }

    pub fn triangle(self: *Mesh, p: [3]Vec3, n: [3]Vec3, rgb: [3]u8, id: u32) void {
        self.blended(p, n, .{ rgb, rgb, rgb }, id);
    }

    /// A triangle with a colour at each corner.
    pub fn blended(self: *Mesh, p: [3]Vec3, n: [3]Vec3, colors: [3][3]u8, id: u32) void {
        const out = self.vertices.addManyAsSlice(self.gpa, 3 * element_size) catch {
            self.failed = true;
            return;
        };
        for (0..3) |corner| {
            const v = out[corner * element_size ..][0..element_size];
            const normal = vec.normalizeOr(n[corner], .{ 0, 0, 1 });
            for (0..3) |k| {
                putFloat(v[k * 4 ..], p[corner][k]);
                v[12 + k] = @bitCast(@as(i8, @intFromFloat(@round(std.math.clamp(normal[k], -1, 1) * 127))));
            }
            v[15] = 0;
            const rgb = colors[corner];
            v[16..20].* = .{ rgb[0], rgb[1], rgb[2], 255 };
            std.mem.writeInt(u32, v[20..24], id, .little);
        }
    }
};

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
    try std.testing.expectEqualSlices(u8, &.{ 4, 3, 2, 1 }, second[20..24]);
}
