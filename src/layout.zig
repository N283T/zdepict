//! Where labels go in a picture: each is tried at places all round what it
//! names, and the one is kept that covers least of the structure, of the
//! labels already placed and of what else is drawn over the picture, stays
//! inside the picture, and has the shortest leader line that crosses no
//! other label. A label given an offset goes where that says.

const std = @import("std");

const Allocator = std.mem.Allocator;

pub const Box = struct {
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,

    pub fn around(center: [2]f32, size: [2]f32) Box {
        return .{ .x0 = center[0] - size[0] / 2, .y0 = center[1] - size[1] / 2, .x1 = center[0] + size[0] / 2, .y1 = center[1] + size[1] / 2 };
    }

    pub fn grow(self: Box, by: f32) Box {
        return .{ .x0 = self.x0 - by, .y0 = self.y0 - by, .x1 = self.x1 + by, .y1 = self.y1 + by };
    }

    fn area(self: Box) f32 {
        return @max(self.x1 - self.x0, 0) * @max(self.y1 - self.y0, 0);
    }

    fn overlap(self: Box, other: Box) f32 {
        const w = @min(self.x1, other.x1) - @max(self.x0, other.x0);
        const h = @min(self.y1, other.y1) - @max(self.y0, other.y0);
        return if (w > 0 and h > 0) w * h else 0;
    }

    fn holds(self: Box, p: [2]f32) bool {
        return p[0] >= self.x0 and p[0] <= self.x1 and p[1] >= self.y0 and p[1] <= self.y1;
    }

    /// The point of the box's edge nearest `p`, or `p` inside it.
    pub fn nearest(self: Box, p: [2]f32) [2]f32 {
        return .{ std.math.clamp(p[0], self.x0, self.x1), std.math.clamp(p[1], self.y0, self.y1) };
    }

    /// Whether the segment from `a` to `b` passes through the box.
    fn crossed(self: Box, a: [2]f32, b: [2]f32) bool {
        // Liang and Barsky's clipping.
        var t0: f32 = 0;
        var t1: f32 = 1;
        const d: [2]f32 = .{ b[0] - a[0], b[1] - a[1] };
        const ps = [4]f32{ -d[0], d[0], -d[1], d[1] };
        const qs = [4]f32{ a[0] - self.x0, self.x1 - a[0], a[1] - self.y0, self.y1 - a[1] };
        for (ps, qs) |p, q| {
            if (p == 0) {
                if (q < 0) return false;
                continue;
            }
            const r = q / p;
            if (p < 0) t0 = @max(t0, r) else t1 = @min(t1, r);
            if (t0 > t1) return false;
        }
        return true;
    }
};

/// Which parts of the picture the structure covers, in square cells.
pub const Field = struct {
    cell: f32,
    cols: usize,
    rows: usize,
    covered: []bool,

    pub fn init(gpa: Allocator, width: f32, height: f32, cell: f32) Allocator.Error!Field {
        const cols: usize = @intFromFloat(@ceil(width / cell) + 1);
        const rows: usize = @intFromFloat(@ceil(height / cell) + 1);
        const covered = try gpa.alloc(bool, cols * rows);
        @memset(covered, false);
        return .{ .cell = cell, .cols = cols, .rows = rows, .covered = covered };
    }

    pub fn deinit(self: *Field, gpa: Allocator) void {
        gpa.free(self.covered);
    }

    /// Marks the cells within `radius` of `p`.
    pub fn mark(self: *Field, p: [2]f32, radius: f32) void {
        const r = radius / self.cell;
        const cx = p[0] / self.cell;
        const cy = p[1] / self.cell;
        const x0: i64 = @intFromFloat(@floor(cx - r));
        const x1: i64 = @intFromFloat(@ceil(cx + r));
        const y0: i64 = @intFromFloat(@floor(cy - r));
        const y1: i64 = @intFromFloat(@ceil(cy + r));
        var y = @max(y0, 0);
        while (y <= @min(y1, @as(i64, @intCast(self.rows)) - 1)) : (y += 1) {
            var x = @max(x0, 0);
            while (x <= @min(x1, @as(i64, @intCast(self.cols)) - 1)) : (x += 1) {
                const dx = @as(f32, @floatFromInt(x)) + 0.5 - cx;
                const dy = @as(f32, @floatFromInt(y)) + 0.5 - cy;
                if (dx * dx + dy * dy <= (r + 0.5) * (r + 0.5)) self.covered[@intCast(y * @as(i64, @intCast(self.cols)) + x)] = true;
            }
        }
    }

    /// The share of the cells under `box` that are covered.
    fn coverOf(self: *const Field, box: Box) f32 {
        const x0: usize = @intFromFloat(std.math.clamp(@floor(box.x0 / self.cell), 0, @as(f32, @floatFromInt(self.cols - 1))));
        const x1: usize = @intFromFloat(std.math.clamp(@floor(box.x1 / self.cell), 0, @as(f32, @floatFromInt(self.cols - 1))));
        const y0: usize = @intFromFloat(std.math.clamp(@floor(box.y0 / self.cell), 0, @as(f32, @floatFromInt(self.rows - 1))));
        const y1: usize = @intFromFloat(std.math.clamp(@floor(box.y1 / self.cell), 0, @as(f32, @floatFromInt(self.rows - 1))));
        var count: f32 = 0;
        var total: f32 = 0;
        for (y0..y1 + 1) |y| {
            for (x0..x1 + 1) |x| {
                total += 1;
                if (self.covered[y * self.cols + x]) count += 1;
            }
        }
        return if (total > 0) count / total else 0;
    }
};

pub const Request = struct {
    /// What the label names, in the picture.
    anchor: [2]f32,
    /// The label's width and height.
    size: [2]f32,
    /// Where the middle of the label goes, from the anchor, if it was
    /// chosen; else it is placed here.
    offset: ?[2]f32 = null,
    /// Whether the label sits on what it names, as a chain's does, rather
    /// than beside it with a leader line.
    on: bool = false,
};

pub const Placed = struct {
    box: Box,
    /// From the anchor to the label, where it stands apart.
    leader: ?[2][2]f32 = null,
};

/// Places each of `requests` in a picture of `width` by `height`, in
/// order, avoiding `taken` and the structure as `field` has it; `middle`
/// is the middle of the structure, which labels are put away from.
pub fn place(gpa: Allocator, requests: []const Request, field: *const Field, width: f32, height: f32, taken: []const Box, middle: [2]f32) Allocator.Error![]Placed {
    const out = try gpa.alloc(Placed, requests.len);
    var boxes: std.ArrayList(Box) = .empty;
    defer boxes.deinit(gpa);
    try boxes.appendSlice(gpa, taken);
    var leaders: std.ArrayList([2][2]f32) = .empty;
    defer leaders.deinit(gpa);
    const picture: Box = .{ .x0 = 2, .y0 = 2, .x1 = width - 2, .y1 = height - 2 };
    for (requests, out) |r, *placed| {
        if (r.offset != null or r.on) {
            const o = r.offset orelse .{ 0, 0 };
            const box = Box.around(.{ r.anchor[0] + o[0], r.anchor[1] + o[1] }, r.size);
            placed.* = .{ .box = box, .leader = leaderOf(box, r.anchor, r.size[1]) };
        } else {
            var best: Placed = .{ .box = Box.around(r.anchor, r.size) };
            var best_score = std.math.inf(f32);
            const h = r.size[1];
            // Away from the middle of the structure, unless the label names
            // the middle itself.
            var out_dir: [2]f32 = .{ r.anchor[0] - middle[0], r.anchor[1] - middle[1] };
            const out_len = @sqrt(out_dir[0] * out_dir[0] + out_dir[1] * out_dir[1]);
            out_dir = if (out_len > 1) .{ out_dir[0] / out_len, out_dir[1] / out_len } else .{ 0, 0 };
            const angles = 24;
            for ([_]f32{ 0.6, 1.4, 2.4, 3.8, 5.6, 8, 11 }) |reach| {
                for (0..angles) |k| {
                    const a = @as(f32, @floatFromInt(k)) * std.math.tau / angles;
                    const dir: [2]f32 = .{ @cos(a), @sin(a) };
                    // From the anchor to the edge of the box, along `dir`.
                    const edge = @min(
                        if (@abs(dir[0]) > 1e-3) r.size[0] / 2 / @abs(dir[0]) else std.math.inf(f32),
                        if (@abs(dir[1]) > 1e-3) r.size[1] / 2 / @abs(dir[1]) else std.math.inf(f32),
                    );
                    const reach_px = reach * h;
                    const center: [2]f32 = .{ r.anchor[0] + dir[0] * (edge + reach_px), r.anchor[1] + dir[1] * (edge + reach_px) };
                    const box = Box.around(center, r.size);
                    const leader = leaderOf(box, r.anchor, h);
                    var score: f32 = 0.45 * reach;
                    const area = box.area();
                    score += 12 * (1 - box.overlap(picture) / area);
                    score += 8 * field.coverOf(box);
                    for (boxes.items) |other| {
                        score += 30 * other.overlap(box.grow(h * 0.15)) / area;
                        if (leader) |l| {
                            if (other.crossed(l[0], l[1])) score += 8;
                        }
                    }
                    for (requests) |other| {
                        if (box.grow(h * 0.2).holds(other.anchor)) score += 4;
                    }
                    if (leader) |l| {
                        for (leaders.items) |m| {
                            if (segmentsCross(l, m)) score += 4;
                        }
                    }
                    score -= 1.2 * (dir[0] * out_dir[0] + dir[1] * out_dir[1]);
                    if (score < best_score) {
                        best_score = score;
                        best = .{ .box = box, .leader = leader };
                    }
                }
            }
            placed.* = best;
        }
        try boxes.append(gpa, placed.box);
        if (placed.leader) |l| try leaders.append(gpa, l);
    }
    return out;
}

/// The leader from `anchor` to a little short of `box`, or none where the
/// box is close enough to need none.
fn leaderOf(box: Box, anchor: [2]f32, h: f32) ?[2][2]f32 {
    const end = box.grow(h * 0.12).nearest(anchor);
    const dx = end[0] - anchor[0];
    const dy = end[1] - anchor[1];
    const length = @sqrt(dx * dx + dy * dy);
    if (length < h * 0.45) return null;
    // It stops short of what it names, so as not to cover it.
    const gap = @min(h * 0.15, length * 0.3);
    return .{ .{ anchor[0] + dx / length * gap, anchor[1] + dy / length * gap }, end };
}

fn segmentsCross(a: [2][2]f32, b: [2][2]f32) bool {
    const d1 = side(b[0], b[1], a[0]);
    const d2 = side(b[0], b[1], a[1]);
    const d3 = side(a[0], a[1], b[0]);
    const d4 = side(a[0], a[1], b[1]);
    return d1 * d2 < 0 and d3 * d4 < 0;
}

fn side(a: [2]f32, b: [2]f32, p: [2]f32) f32 {
    return (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]);
}

test "labels keep off the structure and each other" {
    const gpa = std.testing.allocator;
    var field = try Field.init(gpa, 400, 300, 4);
    defer field.deinit(gpa);
    // A disc of structure in the middle.
    field.mark(.{ 200, 150 }, 80);
    const requests = [_]Request{
        .{ .anchor = .{ 250, 150 }, .size = .{ 60, 18 } },
        .{ .anchor = .{ 252, 152 }, .size = .{ 60, 18 } },
        .{ .anchor = .{ 150, 140 }, .size = .{ 60, 18 }, .offset = .{ -10, -40 } },
    };
    const placed = try place(gpa, &requests, &field, 400, 300, &.{}, .{ 200, 150 });
    defer gpa.free(placed);
    try std.testing.expect(placed[0].box.overlap(placed[1].box) == 0);
    for (placed[0..2]) |p| {
        try std.testing.expect(field.coverOf(p.box) < 0.5);
        try std.testing.expect(p.leader != null);
        try std.testing.expect(p.box.x0 >= 0 and p.box.x1 <= 400 and p.box.y0 >= 0 and p.box.y1 <= 300);
    }
    try std.testing.expectEqual(@as(f32, 140), (placed[2].box.x0 + placed[2].box.x1) / 2);
    try std.testing.expectEqual(@as(f32, 100), (placed[2].box.y0 + placed[2].box.y1) / 2);
}
