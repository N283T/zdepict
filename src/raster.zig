//! The raster target: what is visible at each pixel.
//!
//! Solid geometry is drawn into a depth buffer with an orthographic camera.
//! Each pixel keeps the depth, surface normal, unlit colour and object id of
//! the nearest surface; lighting, shadows and ink are applied afterwards by
//! `paint.zig` from those four buffers. Pixels here are supersampled ones.

const std = @import("std");
const vec = @import("vec.zig");
const Mesh = @import("mesh.zig").Mesh;

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;

pub const Rgb = [3]u8;

/// Id of a pixel nothing was drawn on.
pub const background: u32 = 0;

/// The bit of a tag (`Target.tags`) that marks fine geometry: the balls
/// and sticks of atoms drawn one by one, as opposed to cartoons, tubes,
/// surfaces and space-filling spheres. The rest of the tag is a class of
/// the chain drawn there (`Target.chain_tags`), 0 for none.
pub const fine_tag: u8 = 0x80;

/// What a picture is made of, as one would take it apart: its chains, and
/// its ligands by name and chain.
pub const Parts = struct {
    /// Holds the names and the two tables below.
    names: std.heap.ArenaAllocator,
    /// The name of each part; part k is the entry before the kth.
    list: []const Name = &.{},
    /// The part of a polymer chain by its ordinal, and that of a ligand by
    /// its residue's.
    chains: []const u16 = &.{},
    groups: []const u16 = &.{},
    /// The part of each pixel, from 1; 0 for one of none.
    of: []u16,
    /// That of what is drawn next.
    now: u16 = 0,
    /// Where not empty, the part each pixel is of in a drawing of the same
    /// size: a pixel then takes what is of that part alone. Not owned.
    under: []const u16 = &.{},

    pub const Name = struct {
        /// Unique, and fit to be an id in an SVG: `chain-A`.
        id: []const u8,
        /// For people: `Chain A`.
        title: []const u8,
    };

    fn deinit(self: *Parts, gpa: Allocator) void {
        self.names.deinit();
        gpa.free(self.of);
    }

    /// Whether pixel `i` does not take what is drawn next (`under`).
    fn hides(self: *const Parts, i: usize) bool {
        return self.under.len > 0 and self.under[i] != self.now;
    }

    fn ofChain(self: *const Parts, ordinal: usize) u16 {
        return if (ordinal < self.chains.len) self.chains[ordinal] else 0;
    }
};

pub const Target = struct {
    width: usize,
    height: usize,
    /// Pixels per Angstrom.
    scale: f32,
    /// Pixel position of the view-space origin.
    origin_x: f32,
    origin_y: f32,
    /// View-space z of the nearest surface; larger is nearer.
    depth: []f32,
    normal: [][3]f32,
    albedo: []Rgb,
    id: []u32,
    /// When set, nothing is drawn: what the target is handed goes to the
    /// mesh instead.
    record: ?*Mesh = null,
    /// A tag for each pixel, where they are kept (`keepTags`): `tag` as it
    /// was when the pixel was drawn. Empty otherwise. A mesh keeps the tag
    /// in the top byte of each object id.
    tags: []u8 = &.{},
    /// The tag of what is drawn next: a chain's class and `fine_tag`.
    tag: u8 = 0,
    /// The class of each chain by its ordinal, for `setChain`; a chain
    /// past its end is of class 0.
    chain_tags: []const u8 = &.{},
    /// Whether the ids of the triangles drawn now are chain ordinals plus
    /// one, as those of a surface are: each pixel then takes the class of
    /// its own id's chain, where a triangle spans two chains.
    ids_are_chains: bool = false,
    /// The spacing in Angstroms of the coarsest grid a surface drawn here
    /// was sampled on; 0 where there is none.
    surface_spacing: f32 = 0,
    /// Whether each pixel is of a molecular surface, whose bumps are those
    /// of its atoms, where that is kept (`keepBumps`); else empty.
    bumps: []bool = &.{},
    /// Whether the triangles drawn now are a molecular surface's.
    bumpy: bool = false,
    /// The part each pixel is of, where these are kept (`keepParts`).
    parts: ?Parts = null,

    pub fn init(gpa: Allocator, width: usize, height: usize) Allocator.Error!Target {
        const n = std.math.mul(usize, width, height) catch return error.OutOfMemory;
        const depth = try gpa.alloc(f32, n);
        errdefer gpa.free(depth);
        const normal = try gpa.alloc([3]f32, n);
        errdefer gpa.free(normal);
        const albedo = try gpa.alloc(Rgb, n);
        errdefer gpa.free(albedo);
        const id = try gpa.alloc(u32, n);
        @memset(depth, -std.math.inf(f32));
        @memset(id, background);
        return .{
            .width = width,
            .height = height,
            .scale = 1,
            .origin_x = 0,
            .origin_y = 0,
            .depth = depth,
            .normal = normal,
            .albedo = albedo,
            .id = id,
        };
    }

    /// A target without pixels that records into `mesh`.
    pub fn recording(mesh: *Mesh) Target {
        return .{
            .width = 0,
            .height = 0,
            .scale = 1,
            .origin_x = 0,
            .origin_y = 0,
            .depth = &.{},
            .normal = &.{},
            .albedo = &.{},
            .id = &.{},
            .record = mesh,
        };
    }

    pub fn deinit(self: *Target, gpa: Allocator) void {
        gpa.free(self.depth);
        gpa.free(self.normal);
        gpa.free(self.albedo);
        gpa.free(self.id);
        gpa.free(self.tags);
        gpa.free(self.bumps);
        if (self.parts) |*parts| parts.deinit(gpa);
    }

    /// Keeps a tag for each pixel from now on (see `tags`).
    pub fn keepTags(self: *Target, gpa: Allocator) Allocator.Error!void {
        if (self.tags.len > 0 or self.record != null) return;
        self.tags = try gpa.alloc(u8, self.id.len);
        @memset(self.tags, 0);
    }

    /// Keeps from now on which pixels are of a molecular surface.
    pub fn keepBumps(self: *Target, gpa: Allocator) Allocator.Error!void {
        if (self.bumps.len > 0 or self.record != null) return;
        self.bumps = try gpa.alloc(bool, self.id.len);
        @memset(self.bumps, false);
    }

    /// Keeps the part of each pixel from now on (see `parts`).
    pub fn keepParts(self: *Target, gpa: Allocator) Allocator.Error!void {
        if (self.parts != null or self.record != null) return;
        const of = try gpa.alloc(u16, self.id.len);
        @memset(of, 0);
        self.parts = .{ .names = .init(gpa), .of = of };
    }

    /// The class of the chain with this ordinal (`chain_tags`).
    pub fn chainTag(self: *const Target, ordinal: usize) u8 {
        return if (ordinal < self.chain_tags.len) self.chain_tags[ordinal] else 0;
    }

    /// Tags what is drawn next with the class of the chain with this
    /// ordinal, and as fine geometry or not.
    pub fn setChain(self: *Target, ordinal: usize, fine: bool) void {
        self.tag = self.chainTag(ordinal) | (if (fine) fine_tag else 0);
        if (self.parts) |*parts| parts.now = parts.ofChain(ordinal);
    }

    /// As `setChain`, for an atom that may be of a ligand.
    pub fn setAtom(self: *Target, atom: anytype, fine: bool) void {
        self.setChain(atom.chain, fine);
        if (self.parts) |*parts| {
            if (atom.hetero and atom.group < parts.groups.len) parts.now = parts.groups[atom.group];
        }
    }

    /// The tag of a pixel drawn with object id `id`.
    fn tagOf(self: *const Target, id: u32) u8 {
        return if (self.ids_are_chains and id > 0) self.chainTag(id - 1) else self.tag;
    }

    /// `id` with the tag of what is drawn in its top byte, for a mesh.
    fn tagged(self: *const Target, id: u32) u32 {
        return (id & 0xffffff) | (@as(u32, self.tagOf(id)) << 24);
    }

    /// Takes from `other`, a target of the same size and camera, what it
    /// drew nearer than what this one drew at each pixel: two drawings
    /// made one, depth-sorted together.
    pub fn layOver(self: *Target, other: *const Target) void {
        std.debug.assert(self.id.len == other.id.len);
        for (other.id, 0..) |id, i| {
            if (id == background) continue;
            if (self.id[i] != background and self.depth[i] >= other.depth[i]) continue;
            self.depth[i] = other.depth[i];
            self.normal[i] = other.normal[i];
            self.albedo[i] = other.albedo[i];
            self.id[i] = id;
            if (self.tags.len > 0) self.tags[i] = if (other.tags.len > 0) other.tags[i] else 0;
            if (self.bumps.len > 0) self.bumps[i] = other.bumps.len > 0 and other.bumps[i];
            if (self.parts) |*parts| parts.of[i] = if (other.parts) |*given| given.of[i] else 0;
        }
    }

    /// Places the camera so that the view-space box `min`..`max` fills the
    /// target less `margin` pixels on every side.
    pub fn fit(self: *Target, min: [2]f32, max: [2]f32, margin: f32) void {
        const w: f32 = @floatFromInt(self.width);
        const h: f32 = @floatFromInt(self.height);
        const extent_x = @max(max[0] - min[0], 1e-3);
        const extent_y = @max(max[1] - min[1], 1e-3);
        self.scale = @min(@max(w - 2 * margin, 1) / extent_x, @max(h - 2 * margin, 1) / extent_y);
        self.origin_x = 0.5 * w - 0.5 * (min[0] + max[0]) * self.scale;
        self.origin_y = 0.5 * h + 0.5 * (min[1] + max[1]) * self.scale;
    }

    fn clampRange(lo: f32, hi: f32, limit: usize) ?[2]usize {
        if (!(hi >= 0) or !(lo < @as(f32, @floatFromInt(limit)))) return null;
        const first: usize = if (lo <= 0) 0 else @intFromFloat(@floor(lo));
        const last: usize = @min(limit - 1, @as(usize, @intFromFloat(@max(@ceil(hi), 0))));
        if (first > last) return null;
        return .{ first, last };
    }

    pub fn sphere(self: *Target, center: Vec3, radius: f32, rgb: Rgb, id: u32) void {
        if (self.record) |mesh| return mesh.sphere(center, radius, rgb, self.tagged(id));
        const cx = self.origin_x + center[0] * self.scale;
        const cy = self.origin_y - center[1] * self.scale;
        const r = radius * self.scale;
        const xs = clampRange(cx - r, cx + r, self.width) orelse return;
        const ys = clampRange(cy - r, cy + r, self.height) orelse return;
        const r2 = r * r;
        const inv_scale = 1 / self.scale;
        const inv_r = 1 / r;
        var y = ys[0];
        while (y <= ys[1]) : (y += 1) {
            const dy = @as(f32, @floatFromInt(y)) + 0.5 - cy;
            const row = y * self.width;
            var x = xs[0];
            while (x <= xs[1]) : (x += 1) {
                const dx = @as(f32, @floatFromInt(x)) + 0.5 - cx;
                const d2 = dx * dx + dy * dy;
                if (d2 > r2) continue;
                const dz = @sqrt(r2 - d2);
                const z = center[2] + dz * inv_scale;
                const i = row + x;
                if (z <= self.depth[i]) continue;
                if (self.parts) |*parts| if (parts.hides(i)) continue;
                self.depth[i] = z;
                self.normal[i] = .{ dx * inv_r, -dy * inv_r, dz * inv_r };
                self.albedo[i] = rgb;
                self.id[i] = id;
                if (self.tags.len > 0) self.tags[i] = self.tag;
                if (self.bumps.len > 0) self.bumps[i] = false;
                if (self.parts) |*parts| parts.of[i] = parts.now;
            }
        }
    }

    /// Draws a triangle with per-vertex normals. Both faces are visible; the
    /// stored normal always points at the viewer.
    pub fn triangle(self: *Target, p: [3]Vec3, n: [3]Vec3, rgb: Rgb, id: u32) void {
        self.blended(p, n, .{ rgb, rgb, rgb }, id);
    }

    /// A triangle with a colour at each corner, blended across it.
    pub fn blended(self: *Target, p: [3]Vec3, n: [3]Vec3, colors: [3]Rgb, id: u32) void {
        self.owned(p, n, colors, .{ id, id, id }, .{ 0, 0, 0 }, .{ 0, 0, 0 });
    }

    /// A triangle whose corners may lie on different sides of a border: of
    /// two objects, or of two colours of one object that do not blend.
    /// Between two sides, `leads` says how far inside its own side each
    /// corner is (negative when it is over the border), and the border is
    /// where that falls to zero across the triangle; with no leads, or
    /// three sides, each point takes the corner it is nearest to. Corners
    /// of one side are of one object, and blend their colours.
    pub fn owned(self: *Target, p: [3]Vec3, n: [3]Vec3, colors: [3]Rgb, ids: [3]u32, sides: [3]u64, leads: [3]f32) void {
        const id = ids[0];
        const side = sides[0];
        const shared = sides[1] != side or sides[2] != side;
        // The corner that stands for the other side, when there is one
        // other; and each corner's lead as seen from the first side.
        var other: ?usize = null;
        var signed: [3]f32 = undefined;
        if (shared) {
            const two = sides[1] == side or sides[2] == side or sides[1] == sides[2];
            const led = leads[0] != 0 or leads[1] != 0 or leads[2] != 0;
            if (two and led) {
                other = if (sides[1] != side) 1 else 2;
                for (0..3) |k| signed[k] = if (sides[k] == side) leads[k] else -leads[k];
            }
        }
        if (self.record) |mesh| return mesh.blended(p, n, colors, self.tagged(id));
        const tagging = self.tags.len > 0;
        const plain = std.mem.eql(u8, &colors[0], &colors[1]) and std.mem.eql(u8, &colors[0], &colors[2]);
        var px: [3]f32 = undefined;
        var py: [3]f32 = undefined;
        for (0..3) |k| {
            px[k] = self.origin_x + p[k][0] * self.scale;
            py[k] = self.origin_y - p[k][1] * self.scale;
        }
        const area = (px[1] - px[0]) * (py[2] - py[0]) - (px[2] - px[0]) * (py[1] - py[0]);
        if (@abs(area) < 1e-9) return;
        const xs = clampRange(@min(px[0], px[1], px[2]), @max(px[0], px[1], px[2]), self.width) orelse return;
        const ys = clampRange(@min(py[0], py[1], py[2]), @max(py[0], py[1], py[2]), self.height) orelse return;
        const inv_area = 1 / area;
        var y = ys[0];
        while (y <= ys[1]) : (y += 1) {
            const sy = @as(f32, @floatFromInt(y)) + 0.5;
            const row = y * self.width;
            var x = xs[0];
            while (x <= xs[1]) : (x += 1) {
                const sx = @as(f32, @floatFromInt(x)) + 0.5;
                const w0 = ((px[1] - sx) * (py[2] - sy) - (px[2] - sx) * (py[1] - sy)) * inv_area;
                const w1 = ((px[2] - sx) * (py[0] - sy) - (px[0] - sx) * (py[2] - sy)) * inv_area;
                const w2 = 1 - w0 - w1;
                if (w0 < 0 or w1 < 0 or w2 < 0) continue;
                const z = w0 * p[0][2] + w1 * p[1][2] + w2 * p[2][2];
                const i = row + x;
                if (z <= self.depth[i]) continue;
                if (self.parts) |*parts| if (parts.hides(i)) continue;
                var normal = vec.normalizeOr(.{
                    w0 * n[0][0] + w1 * n[1][0] + w2 * n[2][0],
                    w0 * n[0][1] + w1 * n[1][1] + w2 * n[2][1],
                    w0 * n[0][2] + w1 * n[1][2] + w2 * n[2][2],
                }, .{ 0, 0, 1 });
                if (normal[2] < 0) normal = vec.scale(normal, -1);
                self.depth[i] = z;
                self.normal[i] = normal;
                if (self.bumps.len > 0) self.bumps[i] = self.bumpy;
                if (shared) {
                    const nearest: usize = if (other) |far|
                        (if (w0 * signed[0] + w1 * signed[1] + w2 * signed[2] >= 0) 0 else far)
                    else if (w0 >= w1 and w0 >= w2) 0 else if (w1 >= w2) 1 else 2;
                    self.albedo[i] = colors[nearest];
                    self.id[i] = ids[nearest];
                    if (tagging) self.tags[i] = self.tagOf(ids[nearest]);
                    if (self.parts) |*parts| parts.of[i] = if (self.ids_are_chains) parts.ofChain(ids[nearest] -| 1) else parts.now;
                    continue;
                }
                if (tagging) self.tags[i] = self.tagOf(id);
                if (self.parts) |*parts| parts.of[i] = if (self.ids_are_chains) parts.ofChain(id -| 1) else parts.now;
                if (plain) {
                    self.albedo[i] = colors[0];
                } else {
                    for (0..3) |k| {
                        const mixed = w0 * @as(f32, @floatFromInt(colors[0][k])) + w1 * @as(f32, @floatFromInt(colors[1][k])) +
                            w2 * @as(f32, @floatFromInt(colors[2][k]));
                        self.albedo[i][k] = @intFromFloat(std.math.clamp(@round(mixed), 0, 255));
                    }
                }
                self.id[i] = id;
            }
        }
    }

    pub fn quad(self: *Target, p: [4]Vec3, n: [4]Vec3, rgb: Rgb, id: u32) void {
        self.triangle(.{ p[0], p[1], p[2] }, .{ n[0], n[1], n[2] }, rgb, id);
        self.triangle(.{ p[0], p[2], p[3] }, .{ n[0], n[2], n[3] }, rgb, id);
    }
};

test "a triangle shared by two objects is split between them" {
    var target = try Target.init(std.testing.allocator, 20, 20);
    defer target.deinit(std.testing.allocator);
    target.scale = 1;
    target.origin_x = 0;
    target.origin_y = 20;
    const up: Vec3 = .{ 0, 0, 1 };
    target.owned(.{ .{ 0, 0, 0 }, .{ 20, 0, 0 }, .{ 0, 20, 0 } }, .{ up, up, up }, .{ .{ 255, 0, 0 }, .{ 0, 0, 255 }, .{ 255, 0, 0 } }, .{ 1, 2, 1 }, .{ 1, 2, 1 }, .{ 0, 0, 0 });
    // Near the second corner the pixels are its own, unmixed; elsewhere
    // the first object's.
    const near = 18 * 20 + 16;
    try std.testing.expectEqual(@as(u32, 2), target.id[near]);
    try std.testing.expectEqual(Rgb{ 0, 0, 255 }, target.albedo[near]);
    const far = 18 * 20 + 2;
    try std.testing.expectEqual(@as(u32, 1), target.id[far]);
    try std.testing.expectEqual(Rgb{ 255, 0, 0 }, target.albedo[far]);
}

test "two colours of one object that do not blend meet in a line, under one id" {
    const gpa = std.testing.allocator;
    var target = try Target.init(gpa, 40, 40);
    defer target.deinit(gpa);
    target.scale = 1;
    target.origin_x = 0;
    target.origin_y = 40;
    const up: Vec3 = .{ 0, 0, 1 };
    const red: Rgb = .{ 255, 0, 0 };
    const blue: Rgb = .{ 0, 0, 255 };
    target.owned(.{ .{ 0, 0, 0 }, .{ 40, 0, 0 }, .{ 0, 40, 0 } }, .{ up, up, up }, .{ red, blue, red }, .{ 1, 1, 1 }, .{ 7, 8, 7 }, .{ 3, 1, 3 });
    var counts: [2]usize = .{ 0, 0 };
    for (target.id, target.albedo) |id, rgb| {
        if (id == 0) continue;
        try std.testing.expectEqual(@as(u32, 1), id);
        const is_red = std.mem.eql(u8, &rgb, &red);
        try std.testing.expect(is_red or std.mem.eql(u8, &rgb, &blue));
        counts[@intFromBool(is_red)] += 1;
    }
    try std.testing.expect(counts[1] > 3 * counts[0] and counts[0] > 0);
}

test "leads move the border between two objects off the middle" {
    var target = try Target.init(std.testing.allocator, 40, 40);
    defer target.deinit(std.testing.allocator);
    target.scale = 1;
    target.origin_x = 0;
    target.origin_y = 40;
    const up: Vec3 = .{ 0, 0, 1 };
    const red: Rgb = .{ 255, 0, 0 };
    const blue: Rgb = .{ 0, 0, 255 };
    // The first object leads by 3 at its corners, the second by 1 at its
    // own: the border lies a quarter of the way from the second's corner.
    target.owned(.{ .{ 0, 0, 0 }, .{ 40, 0, 0 }, .{ 0, 40, 0 } }, .{ up, up, up }, .{ red, blue, red }, .{ 1, 2, 1 }, .{ 1, 2, 1 }, .{ 3, 1, 3 });
    try std.testing.expectEqual(@as(u32, 1), target.id[39 * 40 + 24]);
    try std.testing.expectEqual(@as(u32, 2), target.id[39 * 40 + 34]);
}

test "a sphere covers its disc and is nearest at the centre" {
    var target = try Target.init(std.testing.allocator, 20, 20);
    defer target.deinit(std.testing.allocator);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 0);
    target.sphere(.{ 0, 0, 0 }, 1, .{ 10, 20, 30 }, 7);
    const centre = 10 * 20 + 10;
    try std.testing.expectEqual(@as(u32, 7), target.id[centre]);
    try std.testing.expect(target.depth[centre] > 0.9);
    try std.testing.expect(target.normal[centre][2] > 0.9);
    try std.testing.expectEqual(background, target.id[0]);
}

test "a nearer triangle hides a farther one" {
    var target = try Target.init(std.testing.allocator, 10, 10);
    defer target.deinit(std.testing.allocator);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 0);
    const up: Vec3 = .{ 0, 0, 1 };
    target.triangle(.{ .{ -1, -1, 0 }, .{ 1, -1, 0 }, .{ 0, 1, 0 } }, .{ up, up, up }, .{ 1, 1, 1 }, 1);
    target.triangle(.{ .{ -1, -1, 2 }, .{ 1, -1, 2 }, .{ 0, 1, 2 } }, .{ up, up, up }, .{ 2, 2, 2 }, 2);
    target.triangle(.{ .{ -1, -1, 1 }, .{ 1, -1, 1 }, .{ 0, 1, 1 } }, .{ up, up, up }, .{ 3, 3, 3 }, 3);
    try std.testing.expectEqual(@as(u32, 2), target.id[6 * 10 + 5]);
}

test "two drawings laid one over the other keep what is nearer in each pixel" {
    const gpa = std.testing.allocator;
    var near = try Target.init(gpa, 40, 40);
    defer near.deinit(gpa);
    var far = try Target.init(gpa, 40, 40);
    defer far.deinit(gpa);
    near.fit(.{ -2, -2 }, .{ 2, 2 }, 0);
    far.fit(.{ -2, -2 }, .{ 2, 2 }, 0);
    // One sphere in front of the middle, one behind it and to the side.
    near.sphere(.{ -0.5, 0, 2 }, 1, .{ 255, 0, 0 }, 1);
    far.sphere(.{ 0.5, 0, -2 }, 1, .{ 0, 0, 255 }, 2);
    // Laid either way, the middle is the nearer one's, the far side the
    // farther one's.
    var copy = try Target.init(gpa, 40, 40);
    defer copy.deinit(gpa);
    copy.fit(.{ -2, -2 }, .{ 2, 2 }, 0);
    copy.layOver(&far);
    copy.layOver(&near);
    near.layOver(&far);
    for ([_]*const Target{ &near, &copy }) |one| {
        try std.testing.expectEqual(@as(u32, 1), one.id[20 * 40 + 20]);
        try std.testing.expectEqual(@as(u32, 2), one.id[20 * 40 + 32]);
    }
}

test "a drawing under another takes what is of its part, however near the rest is" {
    const gpa = std.testing.allocator;
    var skin: [64]u16 = @splat(1);
    @memset(skin[32..], 2);
    var target = try Target.init(gpa, 8, 8);
    defer target.deinit(gpa);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 0);
    try target.keepParts(gpa);
    const parts = &target.parts.?;
    parts.under = &skin;
    // The second part is the nearer one everywhere, by a ball and by a
    // triangle, and is seen in its own half alone.
    parts.now = 1;
    target.sphere(.{ 0, 0, 0 }, 4, .{ 1, 1, 1 }, 1);
    parts.now = 2;
    target.sphere(.{ 0, 0, 5 }, 4, .{ 2, 2, 2 }, 2);
    target.triangle(.{ .{ -9, -9, 20 }, .{ 9, -9, 20 }, .{ 0, 20, 20 } }, @splat(.{ 0, 0, 1 }), .{ 3, 3, 3 }, 3);
    for (target.id, parts.of, skin) |id, of, own| {
        try std.testing.expectEqual(own, of);
        try std.testing.expectEqual(@as(u32, if (own == 1) 1 else 3), id);
    }
}
