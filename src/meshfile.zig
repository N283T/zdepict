//! A mesh as a small file, for a web page to draw from any angle.
//!
//! The HTML viewer draws its moving view from the geometry of `mesh.zig`
//! with a graphics processor (`viewer/gl.js`). This writes that geometry
//! and how it is painted, so that a page can draw the same picture with
//! that painter alone, without the viewer or its WebAssembly:
//! `spin/solid.js` reads it.
//!
//! The file is gzipped. In it is a line of JSON (`Header`), then streams of
//! 32-bit integers, one after another:
//!
//! - `kinds`: the colour and layer, then the object id, of each kind of
//!   element (two streams): the bytes 16 to 24 of an element of `mesh.zig`.
//! - `vertices`: x, y, z, the three parts of the normal, and the kind of
//!   each vertex (seven streams). Vertices that are the same are there once.
//! - `corners`: the vertices of the triangles, each as how far it is before
//!   the first vertex not named yet.
//! - `spheres`: x, y, z, radius and kind of each sphere (five streams).
//!
//! Positions and radii are in units of `1 / units` Angstroms, normals of
//! 127 to the unit. Everything but the corners is written as its difference
//! from what is foretold: the one before or, in the first six streams of the
//! vertices when `ring` is not 0, the one before moved as its neighbour in
//! the ring before was (`foretold`). A difference d is written as 2d, or
//! -2d - 1 when negative, and a stream as the lowest byte of each of its
//! numbers, then the next, up to the highest: bytes that are alike lie
//! together, which is what gzip makes small.

const std = @import("std");
const mesh_mod = @import("mesh.zig");
const style = @import("style.zig");
const vec = @import("vec.zig");

const Allocator = std.mem.Allocator;
const Mesh = mesh_mod.Mesh;
const Vec3 = vec.Vec3;
const flate = std.compress.flate;

/// A colour, as JSON has it: an array of bytes would be a string there.
pub const Color = [3]u16;

pub fn colorOf(rgb: ?style.Rgb) ?Color {
    const c = rgb orelse return null;
    return .{ c[0], c[1], c[2] };
}

/// How the mesh is painted, by the names `draw` in `viewer/gl.js` has for
/// it. Lengths are in pixels of the picture.
pub const Paint = struct {
    look: []const u8,
    outline: f32,
    detail: f32,
    tint: f32,
    shade: f32,
    contrast: f32,
    gloss: f32,
    /// `null` for the usual light.
    light: ?Light,
    fog: f32,
    shadow: bool,
    paper: ?Color,
    transparent: bool,
    ink: ?Color,
    dots: f32,
    dotsColor: ?Color,
    dotsPure: bool,
    hatchInvert: bool,
    hatchAngle: f32,
    hatchAngles: []const f32,
    hatchColor: ?Color,
    hatchPaper: ?Color,
    /// 0 for the look's own.
    levels: u32,
    glass: ?Glass,

    /// Directions are of length 1: right, up and toward the reader.
    pub const Light = struct {
        from: ?[3]f32,
        color: ?Color,
        shade: ?Color,
        second: ?Second,

        pub const Second = struct { from: [3]f32, color: ?Color, strength: f32 };
    };

    pub const Glass = struct { opacity: f32, rim: f32, shade: f32, ink: ?Color, rimColor: ?Color };
};

/// Where the mesh is put in the picture.
pub const Place = struct {
    width: u32,
    height: u32,
    /// Pixels per Angstrom.
    scale: f32,
    /// The point of the mesh that it turns about, and where in the picture
    /// that is, in pixels from the top left.
    pivot: Vec3,
    at: [2]f32,
};

const Layers = struct { vertices: [4]u32, spheres: [4]u32 };

const Header = struct {
    zdepict: u32 = 1,
    /// Tells it from the shapes of `shapes.zig`.
    solid: u32 = 1,
    size: [2]u32,
    scale: f32,
    at: [2]f32,
    center: ?Vec3,
    /// Of a sphere about the mesh's origin that holds everything.
    radius: f32,
    units: f32,
    ring: u32,
    kinds: usize,
    vertices: usize,
    corners: usize,
    spheres: usize,
    /// The corners and spheres in each layer of glass, where there is glass.
    layers: ?Layers,
    paint: Paint,
};

/// The vertices around a tube, one ring after another.
const ring_size = @import("solid.zig").tube_sides;

/// What value `i` of `values` is taken to be from those before it.
fn foretold(values: []const i32, i: usize, ring: usize) i32 {
    if (i == 0) return 0;
    if (ring == 0 or i <= ring) return values[i - 1];
    return values[i - 1] +% values[i - ring] -% values[i - ring - 1];
}

const Bytes = std.ArrayList(u8);

/// Adds `numbers` to `out`, lowest bytes first.
fn putPlanes(gpa: Allocator, out: *Bytes, numbers: []const u32) Allocator.Error!void {
    for (0..4) |k| {
        const plane = try out.addManyAsSlice(gpa, numbers.len);
        for (plane, numbers) |*byte, n| byte.* = @truncate(n >> @intCast(8 * k));
    }
}

/// Adds the differences of `values` from what `foretold` has.
fn putStream(gpa: Allocator, out: *Bytes, values: []const i32, ring: usize) Allocator.Error!void {
    const folded = try gpa.alloc(u32, values.len);
    defer gpa.free(folded);
    for (folded, values, 0..) |*f, v, i| {
        const d = v -% foretold(values, i, ring);
        f.* = @bitCast((d << 1) ^ (d >> 31));
    }
    try putPlanes(gpa, out, folded);
}

fn getFloat(bytes: []const u8) f32 {
    return @bitCast(std.mem.readInt(u32, bytes[0..4], .little));
}

fn round(v: f32) i32 {
    return @intFromFloat(@round(std.math.clamp(v, -1e9, 1e9)));
}

const Kinds = std.AutoArrayHashMapUnmanaged([8]u8, void);

fn kindOf(gpa: Allocator, kinds: *Kinds, element: []const u8) Allocator.Error!i32 {
    return @intCast((try kinds.getOrPut(gpa, element[16..24].*)).index);
}

/// The file of `mesh`. The caller owns it.
pub fn write(gpa: Allocator, mesh: *const Mesh, place: Place, paint: Paint) Allocator.Error![]u8 {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    // An eighth of a pixel, but no coarser than a hundredth of an Angstrom.
    const units: f32 = @round(std.math.clamp(8 * place.scale, 100, 1000));
    var kinds: Kinds = .empty;
    var radius: f32 = 0;
    var layers: Layers = .{ .vertices = @splat(0), .spheres = @splat(0) };

    // The vertices that differ, and the corners in terms of them.
    const Vertex = [7]i32;
    var distinct: std.AutoArrayHashMapUnmanaged(Vertex, void) = .empty;
    const corners = try arena.alloc(u32, mesh.vertexCount());
    for (corners, 0..) |*corner, i| {
        const element = mesh.vertices.items[i * mesh_mod.element_size ..][0..mesh_mod.element_size];
        const p: Vec3 = .{ getFloat(element[0..]), getFloat(element[4..]), getFloat(element[8..]) };
        radius = @max(radius, @sqrt(vec.dot(p, p)));
        layers.vertices[@backingInt(mesh.vertexLayer(i))] += 1;
        var vertex: Vertex = undefined;
        for (0..3) |k| {
            vertex[k] = round(p[k] * units);
            vertex[3 + k] = @as(i8, @bitCast(element[12 + k]));
        }
        vertex[6] = try kindOf(arena, &kinds, element);
        const first_new: u32 = @intCast(distinct.count());
        const index: u32 = @intCast((try distinct.getOrPut(arena, vertex)).index);
        corner.* = first_new - index;
    }
    const spheres = try arena.alloc([5]i32, mesh.sphereCount());
    for (spheres, 0..) |*sphere, i| {
        const element = mesh.spheres.items[i * mesh_mod.element_size ..][0..mesh_mod.element_size];
        const p: Vec3 = .{ getFloat(element[0..]), getFloat(element[4..]), getFloat(element[8..]) };
        const r = getFloat(element[12..]);
        radius = @max(radius, @sqrt(vec.dot(p, p)) + r);
        layers.spheres[@backingInt(mesh.sphereLayer(i))] += 1;
        for (0..3) |k| sphere[k] = round(p[k] * units);
        sphere[3] = round(r * units);
        sphere[4] = try kindOf(arena, &kinds, element);
    }
    const glass = @backingInt(mesh_mod.Layer.glass);

    // Rings foretell a cartoon well and a surface badly: whichever is less.
    var best: ?[]u8 = null;
    errdefer if (best) |file| gpa.free(file);
    for ([_]u32{ 0, ring_size }) |ring| {
        var body: std.Io.Writer.Allocating = .init(arena);
        std.json.Stringify.value(Header{
            .size = .{ place.width, place.height },
            .scale = place.scale,
            .at = place.at,
            .center = if (vec.dot(place.pivot, place.pivot) == 0) null else place.pivot,
            .radius = radius,
            .units = units,
            .ring = ring,
            .kinds = kinds.count(),
            .vertices = distinct.count(),
            .corners = corners.len,
            .spheres = spheres.len,
            .layers = if (layers.vertices[glass] + layers.spheres[glass] > 0) layers else null,
            .paint = paint,
        }, .{}, &body.writer) catch return error.OutOfMemory;
        body.writer.writeByte('\n') catch return error.OutOfMemory;
        var out = body.toArrayList();

        const column = try arena.alloc(i32, @max(kinds.count(), distinct.count(), spheres.len));
        for (0..2) |k| {
            for (kinds.keys(), column[0..kinds.count()]) |kind, *c| c.* = std.mem.readInt(i32, kind[4 * k ..][0..4], .little);
            try putStream(arena, &out, column[0..kinds.count()], 0);
        }
        for (0..7) |k| {
            for (distinct.keys(), column[0..distinct.count()]) |vertex, *c| c.* = vertex[k];
            try putStream(arena, &out, column[0..distinct.count()], if (k < 6) ring else 0);
        }
        try putPlanes(arena, &out, corners);
        for (0..5) |k| {
            for (spheres, column[0..spheres.len]) |sphere, *c| c.* = sphere[k];
            try putStream(arena, &out, column[0..spheres.len], 0);
        }

        const file = try gzip(gpa, out.items);
        if (best) |other| {
            if (file.len >= other.len) {
                gpa.free(file);
                continue;
            }
            gpa.free(other);
        }
        best = file;
    }
    return best.?;
}

fn gzip(gpa: Allocator, bytes: []const u8) Allocator.Error![]u8 {
    var out: std.Io.Writer.Allocating = try .initCapacity(gpa, 1 << 16);
    defer out.deinit();
    const window = try gpa.alloc(u8, flate.max_window_len);
    defer gpa.free(window);
    var compress = flate.Compress.init(&out.writer, window, .gzip, .best) catch return error.OutOfMemory;
    compress.writer.writeAll(bytes) catch return error.OutOfMemory;
    compress.finish() catch return error.OutOfMemory;
    return out.toOwnedSlice();
}

const testing = std.testing;

const test_paint: Paint = .{
    .look = "toon",
    .outline = 1.4,
    .detail = 1,
    .tint = 0.45,
    .shade = 1,
    .contrast = 1,
    .gloss = 1,
    .light = null,
    .fog = 0.3,
    .shadow = true,
    .paper = null,
    .transparent = false,
    .ink = .{ 1, 2, 3 },
    .dots = 1,
    .dotsColor = null,
    .dotsPure = false,
    .hatchInvert = false,
    .hatchAngle = 45,
    .hatchAngles = &.{},
    .hatchColor = null,
    .hatchPaper = null,
    .levels = 0,
    .glass = null,
};

/// Reads the streams back, as `spin/solid.js` does.
const Reader = struct {
    bytes: []const u8,

    fn planes(self: *Reader, arena: Allocator, count: usize) ![]u32 {
        const out = try arena.alloc(u32, count);
        for (out, 0..) |*n, i| {
            n.* = 0;
            for (0..4) |k| n.* |= @as(u32, self.bytes[k * count + i]) << @intCast(8 * k);
        }
        self.bytes = self.bytes[4 * count ..];
        return out;
    }

    fn stream(self: *Reader, arena: Allocator, count: usize, ring: usize) ![]i32 {
        const folded = try self.planes(arena, count);
        const out = try arena.alloc(i32, count);
        for (folded, 0..) |f, i| out[i] = foretold(out, i, ring) +% (@as(i32, @bitCast(f >> 1)) ^ -%@as(i32, @intCast(f & 1)));
        return out;
    }
};

test "a mesh file gives back the triangles and spheres it was made from" {
    const gpa = testing.allocator;
    var mesh: Mesh = .init(gpa);
    defer mesh.deinit();
    // A tube of rings, with corners shared between its triangles.
    const point = struct {
        fn at(i: usize, j: usize) [2]Vec3 {
            const a = std.math.tau * @as(f32, @floatFromInt(j % ring_size)) / ring_size;
            const n: Vec3 = .{ @cos(a), @sin(a), 0 };
            return .{ .{ 3 * n[0] - 40, 3 * n[1], 1.7 * @as(f32, @floatFromInt(i)) }, n };
        }
    }.at;
    for (0..9) |i| for (0..ring_size) |j| {
        const q = [4][2]Vec3{ point(i, j), point(i, j + 1), point(i + 1, j), point(i + 1, j + 1) };
        const rgb: [3]u8 = .{ 200, @intCast(i), 7 };
        mesh.triangle(.{ q[0][0], q[1][0], q[2][0] }, .{ q[0][1], q[1][1], q[2][1] }, rgb, 0x80000001);
        mesh.triangle(.{ q[1][0], q[3][0], q[2][0] }, .{ q[1][1], q[3][1], q[2][1] }, rgb, 0x80000001);
    };
    mesh.sphere(.{ 1, -2, 60 }, 1.5, .{ 10, 20, 30 }, 9);
    mesh.sphere(.{ 1, -2.5, 3 }, 0.25, .{ 10, 20, 30 }, 9);

    const place: Place = .{ .width = 300, .height = 200, .scale = 4, .pivot = .{ 0, 0, 0 }, .at = .{ 150, 100 } };
    const file = try write(gpa, &mesh, place, test_paint);
    defer gpa.free(file);
    const again = try write(gpa, &mesh, place, test_paint);
    defer gpa.free(again);
    try testing.expectEqualSlices(u8, file, again);

    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var in: std.Io.Reader = .fixed(file);
    const window = try arena.alloc(u8, flate.max_window_len);
    var decompress: flate.Decompress = .init(&in, .gzip, window);
    const all = try decompress.reader.allocRemaining(arena, .limited(1 << 24));
    const end = std.mem.indexOfScalar(u8, all, '\n').?;
    try testing.expect(std.mem.startsWith(u8, all, "{\"zdepict\":1,\"solid\":1,"));
    const Read = struct { units: f32, ring: usize, radius: f32, kinds: usize, vertices: usize, corners: usize, spheres: usize, layers: ?Layers, center: ?Vec3, paint: struct { ink: ?Color } };
    const head = try std.json.parseFromSliceLeaky(Read, arena, all[0..end], .{ .ignore_unknown_fields = true });
    try testing.expectEqual(@as(?Color, .{ 1, 2, 3 }), head.paint.ink);
    try testing.expect(head.layers == null and head.center == null);
    try testing.expectApproxEqAbs(@sqrt(5.0 + 3600.0) + 1.5, head.radius, 1e-3);
    try testing.expectEqual(mesh.vertexCount(), head.corners);
    // The corners that triangles share are there once, but for the colours.
    try testing.expectEqual(@as(usize, 2 * 9 * ring_size), head.vertices);

    var reader: Reader = .{ .bytes = all[end + 1 ..] };
    var kinds: [2][]i32 = undefined;
    for (&kinds) |*one| one.* = try reader.stream(arena, head.kinds, 0);
    var vertices: [7][]i32 = undefined;
    for (&vertices, 0..) |*one, k| one.* = try reader.stream(arena, head.vertices, if (k < 6) head.ring else 0);
    const corners = try reader.planes(arena, head.corners);
    var spheres: [5][]i32 = undefined;
    for (&spheres) |*one| one.* = try reader.stream(arena, head.spheres, 0);
    try testing.expectEqual(@as(usize, 0), reader.bytes.len);

    var next: u32 = 0;
    for (corners, 0..) |back, i| {
        const index = next - back;
        if (back == 0) next += 1;
        const element = mesh.vertices.items[24 * i ..][0..24];
        for (0..3) |k| {
            try testing.expectApproxEqAbs(getFloat(element[4 * k ..]), @as(f32, @floatFromInt(vertices[k][index])) / head.units, 0.51 / head.units);
            try testing.expectEqual(@as(i8, @bitCast(element[12 + k])), vertices[3 + k][index]);
        }
        const kind: usize = @intCast(vertices[6][index]);
        for (0..2) |k| try testing.expectEqual(std.mem.readInt(i32, element[16 + 4 * k ..][0..4], .little), kinds[k][kind]);
    }
    for (0..head.spheres) |i| {
        const element = mesh.spheres.items[24 * i ..][0..24];
        for (0..4) |k| try testing.expectApproxEqAbs(getFloat(element[4 * k ..]), @as(f32, @floatFromInt(spheres[k][i])) / head.units, 0.51 / head.units);
        try testing.expectEqual(std.mem.readInt(i32, element[20..24], .little), kinds[1][@intCast(spheres[4][i])]);
    }
}

test "a mesh file of glass says what is in each layer" {
    const gpa = testing.allocator;
    var mesh: Mesh = .init(gpa);
    defer mesh.deinit();
    mesh.layer = .under;
    mesh.sphere(.{ 0, 0, 0 }, 1, .{ 1, 2, 3 }, 1);
    mesh.layer = .glass;
    const up: Vec3 = .{ 0, 0, 1 };
    mesh.triangle(.{ .{ 0, 0, 0 }, .{ 1, 0, 0 }, .{ 0, 1, 0 } }, .{ up, up, up }, .{ 1, 2, 3 }, 2);
    const file = try write(gpa, &mesh, .{ .width = 30, .height = 20, .scale = 4, .pivot = .{ 0, 1, 0 }, .at = .{ 15, 10 } }, test_paint);
    defer gpa.free(file);
    var in: std.Io.Reader = .fixed(file);
    var window: [flate.max_window_len]u8 = undefined;
    var decompress: flate.Decompress = .init(&in, .gzip, &window);
    const all = try decompress.reader.allocRemaining(gpa, .limited(1 << 20));
    defer gpa.free(all);
    try testing.expect(std.mem.indexOf(u8, all, "\"layers\":{\"vertices\":[0,0,3,0],\"spheres\":[0,1,0,0]}") != null);
    try testing.expect(std.mem.indexOf(u8, all, "\"center\":[0") != null);
}
