//! What lies behind each pixel of a picture: how near it is and which way
//! it faces, for `--depth` and `--normals`.
//!
//! A pixel is made of several samples (`Options.supersample`). Its depth is
//! that of the nearest thing in it, since the mean of a near edge and what
//! is far behind it lies where there is nothing; its normal is the mean of
//! theirs.

const std = @import("std");
const raster = @import("raster.zig");
const png = @import("png.zig");
const Grid = @import("pixel_look.zig").Grid;

const Allocator = std.mem.Allocator;

pub const Relief = struct {
    width: u32,
    height: u32,
    /// Angstroms toward the reader from the middle of the structure;
    /// `nothing` where nothing is drawn.
    depth: []f32,
    /// Of length 1, in the picture's axes: right, up and toward the reader.
    normal: [][3]f32,

    pub const nothing = -std.math.inf(f32);

    /// Of `target`, whose blocks of `ss` samples each way are the squares
    /// of `grid`, for the picture they make.
    pub fn of(gpa: Allocator, target: *const raster.Target, ss: usize, grid: Grid) Allocator.Error!Relief {
        const n = @as(usize, grid.picture[0]) * grid.picture[1];
        const depth = try gpa.alloc(f32, n);
        errdefer gpa.free(depth);
        const normal = try gpa.alloc([3]f32, n);
        const columns = target.width / ss;
        for (depth, normal, 0..) |*d, *to, i| {
            const square = grid.at(i % grid.picture[0], i / grid.picture[0]);
            const x = square % columns;
            const y = square / columns;
            d.* = nothing;
            var sum: [3]f32 = .{ 0, 0, 0 };
            for (0..ss) |sy| {
                for (0..ss) |sx| {
                    const j = (y * ss + sy) * target.width + x * ss + sx;
                    if (target.id[j] == raster.background) continue;
                    d.* = @max(d.*, target.depth[j]);
                    for (0..3) |k| sum[k] += target.normal[j][k];
                }
            }
            const length = @sqrt(sum[0] * sum[0] + sum[1] * sum[1] + sum[2] * sum[2]);
            to.* = if (length > 1e-6) .{ sum[0] / length, sum[1] / length, sum[2] / length } else .{ 0, 0, 1 };
        }
        return .{ .width = grid.picture[0], .height = grid.picture[1], .depth = depth, .normal = normal };
    }

    pub fn deinit(self: *Relief, gpa: Allocator) void {
        gpa.free(self.depth);
        gpa.free(self.normal);
    }

    /// Takes from `other`, of the same size, what is nearer.
    pub fn nearer(self: *Relief, other: *const Relief) void {
        for (self.depth, self.normal, other.depth, other.normal) |*d, *n, d2, n2| {
            if (d2 <= d.*) continue;
            d.* = d2;
            n.* = n2;
        }
    }

    /// The farthest and the nearest depth; `null` where nothing is drawn.
    pub fn span(self: *const Relief) ?[2]f32 {
        var out: ?[2]f32 = null;
        for (self.depth) |d| {
            if (d == nothing) continue;
            const was = out orelse .{ d, d };
            out = .{ @min(was[0], d), @max(was[1], d) };
        }
        return out;
    }

    /// The depth as a PNG of 16-bit greys: the nearest 65535, the farthest
    /// 1, evenly between, and 0 where nothing is drawn. `Near` and `Far`
    /// are recorded in it, in Angstroms.
    pub fn writeDepth(self: *const Relief, gpa: Allocator, w: *std.Io.Writer) png.Error!void {
        const range = self.span() orelse .{ 0, 0 };
        const across = @max(range[1] - range[0], 1e-6);
        const bytes = try gpa.alloc(u8, self.depth.len * 2);
        defer gpa.free(bytes);
        for (self.depth, 0..) |d, i| {
            const grey: u16 = if (d == nothing) 0 else if (d >= range[1]) 65535 else 1 + @as(u16, @intFromFloat(@round(std.math.clamp((d - range[0]) / across, 0, 1) * 65534)));
            std.mem.writeInt(u16, bytes[i * 2 ..][0..2], grey, .big);
        }
        var near: [32]u8 = undefined;
        var far: [32]u8 = undefined;
        return png.writeGrey16(gpa, w, self.width, self.height, bytes, &.{
            .{ "Near", std.fmt.bufPrint(&near, "{d:.3}", .{range[1]}) catch unreachable },
            .{ "Far", std.fmt.bufPrint(&far, "{d:.3}", .{range[0]}) catch unreachable },
        });
    }

    /// The normals as a PNG: x, y and z of each from -1 to 1 as red, green
    /// and blue from 0 to 255, clear where nothing is drawn.
    pub fn writeNormals(self: *const Relief, gpa: Allocator, w: *std.Io.Writer) png.Error!void {
        const rgba = try gpa.alloc(u8, self.normal.len * 4);
        defer gpa.free(rgba);
        for (self.normal, self.depth, 0..) |n, d, i| {
            const p = rgba[i * 4 ..][0..4];
            if (d == nothing) {
                p.* = .{ 0, 0, 0, 0 };
                continue;
            }
            for (0..3) |k| p[k] = @intFromFloat(@round(std.math.clamp((n[k] + 1) / 2, 0, 1) * 255));
            p[3] = 255;
        }
        return png.write(gpa, w, self.width, self.height, rgba);
    }
};

test "a pixel is as near as the nearest of its samples, and its grey says how near" {
    const gpa = std.testing.allocator;
    var target = try raster.Target.init(gpa, 6, 2);
    defer target.deinit(gpa);
    // Three pixels of 2 x 2 samples: one with an edge, one behind, one empty.
    for ([_]usize{ 0, 1, 2, 3 }, [_]f32{ 5, -3, -3, -3 }) |j, d| {
        target.id[j] = 1;
        target.depth[j] = d;
        target.normal[j] = .{ 0, 0, 1 };
    }
    var relief: Relief = try .of(gpa, &target, 2, .plain(3, 1));
    defer relief.deinit(gpa);
    try std.testing.expectEqualSlices(f32, &.{ 5, -3, Relief.nothing }, relief.depth);
    try std.testing.expectEqual([2]f32{ -3, 5 }, relief.span().?);
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    try relief.writeDepth(gpa, &out.writer);
    // Bit depth 16, greyscale.
    try std.testing.expectEqualSlices(u8, &.{ 16, 0 }, out.written()[24..26]);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "tEXtNear\x005.000") != null);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "tEXtFar\x00-3.000") != null);
}
