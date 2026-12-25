//! What the looks made of lines and flat shapes are made of: `line`,
//! `contour`, `papercut`, `stained`, `origami` and `engraving`.
//!
//! The other looks work out a colour for each sample, and an SVG of them
//! traces what comes out (`shaded.zig`). These begin with the shapes: the
//! line along an edge, the sheet of paper, the pane of glass. Both painters
//! draw the same ones, a PNG by filling samples and an SVG by writing them
//! down, so a line here is the middle of a line with a width beside it, not
//! the outline of a black shape.
//!
//! Definitions:
//! - A crack is the border between two samples side by side. A line runs
//!   along cracks: those where a nearer part ends, where a level of depth is
//!   crossed, or where two panes meet.
//! - Cracks that meet end to end are one line. Where three or more meet, the
//!   two that go on straightest are one.
//! - Points are in samples: the centre of sample (x, y) is (x + 0.5, y + 0.5).

const std = @import("std");
const raster = @import("raster.zig");
const paint = @import("paint.zig");
const quantize = @import("quantize.zig");
const style = @import("style.zig");
const trace = @import("trace.zig");

const Allocator = std.mem.Allocator;
const Target = raster.Target;
const Point = trace.Point;

/// Whether the lines of `look` are strokes along cracks.
pub fn strokes(look: style.Look) bool {
    return switch (look) {
        .line, .contour, .stained, .origami => true,
        else => false,
    };
}

/// What a line is there for.
pub const Kind = enum(u8) {
    none,
    /// A level of depth in `contour`, and every fifth of them.
    contour,
    index,
    /// Where the paper of `origami` is folded away from the viewer, and
    /// where towards.
    valley,
    ridge,
    /// Where a part ends in front of another part of the same body.
    fold,
    /// Where a body ends; between two panes of `stained`.
    outline,

    pub const drawn = [_]Kind{ .contour, .index, .valley, .ridge, .fold, .outline };
};

/// How wide a line is, in units of the outline's width, and how much of its
/// ink it has.
pub const Pen = struct {
    width: f32,
    strength: f32 = 1,
    /// Its own colour, where that is not the ink's.
    color: ?[3]f32 = null,

    pub fn of(look: style.Look, kind: Kind) Pen {
        return switch (kind) {
            .none => .{ .width = 0 },
            .contour => .{ .width = 0.55, .strength = 0.55 },
            .index => .{ .width = 1.0, .strength = 0.75 },
            .valley => .{ .width = 0.5, .strength = 0.38 },
            .ridge => .{ .width = 0.5, .strength = 0.60, .color = .{ 255, 255, 255 } },
            .fold => .{ .width = switch (look) {
                .stained => 1,
                .origami => 0.5,
                else => paint.inner_weight,
            }, .strength = if (look == .origami) 0.6 else 1 },
            .outline => .{ .width = switch (look) {
                .stained => 1,
                .origami => 0.6,
                else => paint.outer_weight,
            }, .strength = if (look == .origami) 0.75 else 1 },
        };
    }
};

pub const Stroke = struct {
    kind: Kind,
    closed: bool,
    curves: []trace.Cubic,
    /// The part (`raster.Parts`) it goes with: that in front of it.
    part: u16 = 0,
};

/// The kind of line along each crack: that to the right of a sample, and
/// that below it.
pub const Cracks = struct {
    width: usize,
    height: usize,
    right: []Kind,
    below: []Kind,

    fn init(arena: Allocator, width: usize, height: usize) Allocator.Error!Cracks {
        const out: Cracks = .{ .width = width, .height = height, .right = try arena.alloc(Kind, width * height), .below = try arena.alloc(Kind, width * height) };
        @memset(out.right, .none);
        @memset(out.below, .none);
        return out;
    }

    /// The four cracks that meet at corner (`x`, `y`): up, down, left and
    /// right of it, each with the corner at its other end.
    fn around(self: *const Cracks, x: usize, y: usize) [4]?struct { crack: usize, to: [2]usize } {
        const w = self.width;
        const h = self.height;
        return .{
            if (x > 0 and x < w and y > 0) .{ .crack = 2 * ((y - 1) * w + x - 1), .to = .{ x, y - 1 } } else null,
            if (x > 0 and x < w and y < h) .{ .crack = 2 * (y * w + x - 1), .to = .{ x, y + 1 } } else null,
            if (y > 0 and y < h and x > 0) .{ .crack = 2 * ((y - 1) * w + x - 1) + 1, .to = .{ x - 1, y } } else null,
            if (y > 0 and y < h and x < w) .{ .crack = 2 * ((y - 1) * w + x) + 1, .to = .{ x + 1, y } } else null,
        };
    }

    fn at(self: *const Cracks, crack: usize) Kind {
        return if (crack % 2 == 0) self.right[crack / 2] else self.below[crack / 2];
    }

    fn set(self: *Cracks, crack: usize, kind: Kind) void {
        if (crack % 2 == 0) self.right[crack / 2] = kind else self.below[crack / 2] = kind;
    }

    /// The two samples a crack lies between; `null` past the picture's edge.
    fn sides(self: *const Cracks, crack: usize) ?[2]usize {
        const i = crack / 2;
        if (crack % 2 == 0) return if (i % self.width + 1 < self.width) .{ i, i + 1 } else null;
        return if (i + self.width < self.right.len) .{ i, i + self.width } else null;
    }
};

/// The cracks where a part ends in front of what is behind it. A step in
/// depth within a body is one where it is large for the look
/// (`paint.tuning`), and on from there while it is at least a third of that:
/// a line does not break off where the two parts it lies between come
/// nearer to each other for a while.
pub fn edges(arena: Allocator, target: *const Target, options: paint.Options) Allocator.Error!Cracks {
    const w = target.width;
    const h = target.height;
    var out: Cracks = try .init(arena, w, h);
    const least, const sure = steps(target, options);
    const strong = try arena.alloc(bool, 2 * w * h);
    @memset(strong, false);
    for (0..2 * w * h) |crack| {
        const a, const b = out.sides(crack) orelse continue;
        const ia = target.id[a];
        const ib = target.id[b];
        if (ia == raster.background and ib == raster.background) continue;
        if (ia != ib) {
            out.set(crack, .outline);
            continue;
        }
        // A slope is no edge however steep: what counts is how much larger
        // the step is than those before and after it.
        const step = @abs(target.depth[a] - target.depth[b]);
        if (step < least) continue;
        const along: usize = if (crack % 2 == 0) 1 else w;
        const before = if (a >= along and target.id[a - along] == ia) @abs(target.depth[a] - target.depth[a - along]) else 0;
        const after = if (b + along < w * h and target.id[b + along] == ib) @abs(target.depth[b + along] - target.depth[b]) else 0;
        const jump = step - 1.5 * @max(before, after);
        if (jump < least) continue;
        out.set(crack, .fold);
        strong[crack] = jump >= sure;
    }
    // What is not joined to a sure step is none.
    var stack: std.ArrayList(u32) = .empty;
    for (strong, 0..) |is, crack| {
        if (is) try stack.append(arena, @intCast(crack));
    }
    while (stack.pop()) |crack| {
        for (ends(crack, w)) |corner| {
            for (out.around(corner[0], corner[1])) |near| {
                const next = (near orelse continue).crack;
                if (strong[next] or out.at(next) != .fold) continue;
                strong[next] = true;
                try stack.append(arena, @intCast(next));
            }
        }
    }
    for (strong, 0..) |is, crack| {
        if (!is and out.at(crack) == .fold) out.set(crack, .none);
    }
    return out;
}

/// The step in depth a line may go on along, and the one that starts it.
fn steps(target: *const Target, options: paint.Options) [2]f32 {
    const tune = paint.tuning(options.look);
    const detail = std.math.clamp(options.detail, 0.1, 10);
    const footprint = 1.2 * @as(f32, @floatFromInt(options.supersample)) / target.scale;
    const from = @max(tune.ink_from / detail, footprint);
    const full = @max(tune.ink_full / detail, from + 2 * footprint + 0.3);
    const sure = 0.5 * (from + full);
    return .{ @min(0.33 * sure, from), sure };
}

/// The two corners a crack lies between.
fn ends(crack: usize, w: usize) [2][2]usize {
    const x = crack / 2 % w;
    const y = crack / 2 / w;
    return if (crack % 2 == 0) .{ .{ x + 1, y }, .{ x + 1, y + 1 } } else .{ .{ x, y + 1 }, .{ x + 1, y + 1 } };
}

/// The levels of depth of `contour` and `papercut`: equal steps from the
/// farthest to the nearest that is drawn.
pub const Levels = struct {
    low: f32,
    step: f32,
    count: u32,

    pub fn of(span: [2]f32, options: paint.Options) Levels {
        const count = std.math.clamp(options.levels orelse ownLevels(options.look), 2, 40);
        return .{ .low = span[0], .step = @max(span[1] - span[0], 1e-3) / @as(f32, @floatFromInt(count)), .count = count };
    }

    pub fn at(self: Levels, depth: f32) u32 {
        const k = @floor((depth - self.low) / self.step);
        return @intFromFloat(std.math.clamp(k, 0, @as(f32, @floatFromInt(self.count - 1))));
    }

    /// How far back a level lies, from 1 for the farthest to 0.
    pub fn back(self: Levels, level: u32) f32 {
        return 1 - @as(f32, @floatFromInt(level)) / @as(f32, @floatFromInt(self.count - 1));
    }

    fn ownLevels(look: style.Look) u32 {
        return if (look == .papercut) 7 else 16;
    }
};

/// How far the colour of a level this far `back` fades toward the background: the
/// depth fade, in the steps of the levels, and stronger, as it is all that
/// tells one level from the next.
pub fn levelFade(options: paint.Options, back: f32) f32 {
    return std.math.clamp(1.7 * options.fog * back, 0, 0.92);
}

/// The lines of `line`, `contour` and `stained`. `panes` are those of
/// `stained`.
pub fn lines(arena: Allocator, target: *const Target, options: paint.Options, span: [2]f32, panes: ?*const Panes) Allocator.Error![]Stroke {
    if (options.outline <= 0) return &.{};
    var cracks = try edges(arena, target, options);
    if (options.look == .contour) {
        const levels: Levels = .of(span, options);
        for (0..2 * target.id.len) |crack| {
            if (cracks.at(crack) != .none) continue;
            const a, const b = cracks.sides(crack) orelse continue;
            if (target.id[a] == raster.background or target.id[b] == raster.background) continue;
            const la = levels.at(target.depth[a]);
            const lb = levels.at(target.depth[b]);
            if (la == lb) continue;
            cracks.set(crack, if (@max(la, lb) % 5 == 0) .index else .contour);
        }
    }
    if (panes) |given| for (0..2 * target.id.len) |crack| {
        const a, const b = cracks.sides(crack) orelse continue;
        const la = given.labels[a];
        const lb = given.labels[b];
        if (la == lb) continue;
        if (options.look == .stained) cracks.set(crack, .outline) else if (cracks.at(crack) == .none) cracks.set(crack, given.bends.get(.{ @min(la, lb), @max(la, lb) }) orelse .none);
    };
    if (panes != null) try cutThrough(arena, &cracks);
    return join(arena, target, &cracks, @floatFromInt(options.supersample));
}

/// Takes away the folds that end in the middle of a pane or a face: glass is
/// cut, and paper folded, from one edge to another or not at all.
fn cutThrough(arena: Allocator, cracks: *Cracks) Allocator.Error!void {
    var stack: std.ArrayList(u32) = .empty;
    for (0..2 * cracks.right.len) |crack| {
        if (cracks.at(crack) == .fold) try stack.append(arena, @intCast(crack));
    }
    while (stack.pop()) |crack| {
        if (cracks.at(crack) != .fold) continue;
        const loose = for (ends(crack, cracks.width)) |corner| {
            const joins = for (cracks.around(corner[0], corner[1])) |near| {
                const next = (near orelse continue).crack;
                if (next != crack and cracks.at(next) != .none) break true;
            } else false;
            if (!joins) break true;
        } else false;
        if (!loose) continue;
        cracks.set(crack, .none);
        for (ends(crack, cracks.width)) |corner| {
            for (cracks.around(corner[0], corner[1])) |near| {
                const next = (near orelse continue).crack;
                if (cracks.at(next) == .fold) try stack.append(arena, @intCast(next));
            }
        }
    }
}

/// The part in front along most of a run of cracks through `corners`.
fn frontOf(target: *const Target, cracks: *const Cracks, corners: []const [2]usize) u16 {
    const parts = if (target.parts) |*given| given else return 0;
    // The one that outvotes the others, if any has more than half.
    var best: u16 = 0;
    var votes: usize = 0;
    for (corners[1..], corners[0 .. corners.len - 1]) |a, b| {
        const crack = for (cracks.around(a[0], a[1])) |near| {
            const one = near orelse continue;
            if (std.meta.eql(one.to, b)) break one.crack;
        } else continue;
        const pair = cracks.sides(crack) orelse continue;
        const front = if (target.id[pair[1]] == raster.background or (target.id[pair[0]] != raster.background and target.depth[pair[0]] >= target.depth[pair[1]])) pair[0] else pair[1];
        const part = parts.of[front];
        if (votes == 0) best = part;
        if (part == best) votes += 1 else votes -= 1;
    }
    return best;
}

/// How long a line is at least, in pixels.
fn shortest(kind: Kind) f32 {
    return switch (kind) {
        .none => 0,
        .outline => 2.5,
        .fold => 8,
        .contour, .index, .valley, .ridge => 4,
    };
}

/// Joins cracks of a kind into lines as smooth curves. `ss` is samples to a
/// pixel.
fn join(arena: Allocator, target: *const Target, cracks: *const Cracks, ss: f32) Allocator.Error![]Stroke {
    const w = cracks.width;
    var out: std.ArrayList(Stroke) = .empty;
    const seen = try arena.alloc(bool, 2 * w * cracks.height);
    for (Kind.drawn) |kind| {
        @memset(seen, false);
        // Runs of cracks between the corners where they end, meet or cross,
        // and then those that go round.
        var runs: std.ArrayList([]const [2]usize) = .empty;
        for ([_]bool{ true, false }) |open| {
            for (0..seen.len) |crack| {
                if (seen[crack] or cracks.at(crack) != kind) continue;
                for (ends(crack, w)) |start| {
                    if (seen[crack] or (open and degree(cracks, start, kind) == 2)) continue;
                    try runs.append(arena, try walk(arena, cracks, seen, kind, start, crack));
                }
            }
        }
        const parts = try arena.alloc(u16, runs.items.len);
        for (parts, runs.items) |*part, run| part.* = frontOf(target, cracks, run);
        for (try joined(arena, runs.items, parts)) |corners| {
            const closed = corners.len > 2 and std.meta.eql(corners[0], corners[corners.len - 1]);
            const points = try smoothed(arena, corners, closed, @intFromFloat(3 * ss));
            var length: f32 = 0;
            for (points[1..], points[0 .. points.len - 1]) |p, q| length += std.math.hypot(p[0] - q[0], p[1] - q[1]);
            if (length < shortest(kind) * ss) continue;
            const curves = if (closed) try trace.fit(arena, points, 0.6) else try trace.fitOpen(arena, points, 0.6);
            if (curves.len == 0) continue;
            try out.append(arena, .{ .kind = kind, .closed = closed, .curves = curves, .part = frontOf(target, cracks, corners) });
        }
    }
    return out.items;
}

fn degree(cracks: *const Cracks, corner: [2]usize, kind: Kind) usize {
    var count: usize = 0;
    for (cracks.around(corner[0], corner[1])) |near| {
        if (near) |one| count += @intFromBool(cracks.at(one.crack) == kind);
    }
    return count;
}

/// The corners from `start` along `first` to where the line does not go on
/// in one way, or back to `start`.
fn walk(arena: Allocator, cracks: *const Cracks, seen: []bool, kind: Kind, start: [2]usize, first: usize) Allocator.Error![]const [2]usize {
    var out: std.ArrayList([2]usize) = .empty;
    try out.append(arena, start);
    var here = start;
    var crack = first;
    while (true) {
        seen[crack] = true;
        const pair = ends(crack, cracks.width);
        here = if (std.meta.eql(pair[0], here)) pair[1] else pair[0];
        try out.append(arena, here);
        if (std.meta.eql(here, start) or degree(cracks, here, kind) != 2) break;
        crack = for (cracks.around(here[0], here[1])) |near| {
            const one = near orelse continue;
            if (cracks.at(one.crack) == kind and !seen[one.crack]) break one.crack;
        } else break;
    }
    return out.items;
}

/// `runs`, those joined at each corner where three or more meet that go on
/// straightest and are of one of `parts`.
fn joined(arena: Allocator, runs: []const []const [2]usize, parts: []const u16) Allocator.Error![]const []const [2]usize {
    // The ends of run k are 2k, its first corner, and 2k + 1.
    const none = std.math.maxInt(u32);
    const link = try arena.alloc(u32, 2 * runs.len);
    @memset(link, none);
    var meeting: std.AutoArrayHashMapUnmanaged([2]usize, std.ArrayList(u32)) = .empty;
    for (runs, 0..) |run, k| {
        if (std.meta.eql(run[0], run[run.len - 1])) continue;
        for ([2][2]usize{ run[0], run[run.len - 1] }, 0..) |corner, side| {
            const entry = try meeting.getOrPutValue(arena, corner, .empty);
            try entry.value_ptr.append(arena, @intCast(2 * k + side));
        }
    }
    for (meeting.values()) |list| {
        while (true) {
            var best: f32 = -0.4;
            var pair: ?[2]u32 = null;
            for (list.items, 0..) |a, i| for (list.items[i + 1 ..]) |b| {
                if (link[a] != none or link[b] != none or parts[a / 2] != parts[b / 2]) continue;
                const from = heading(runs[a / 2], a % 2 == 1);
                const to = heading(runs[b / 2], b % 2 == 1);
                const turn = from[0] * to[0] + from[1] * to[1];
                if (turn < best) {
                    best = turn;
                    pair = .{ a, b };
                }
            };
            const found = pair orelse break;
            link[found[0]] = found[1];
            link[found[1]] = found[0];
        }
    }
    var out: std.ArrayList([]const [2]usize) = .empty;
    const used = try arena.alloc(bool, runs.len);
    @memset(used, false);
    for ([_]bool{ true, false }) |open| for (0..runs.len) |k| for (0..2) |side| {
        if (used[k] or (open and link[2 * k + side] != none)) continue;
        // From this end on, over each link to the next run.
        var line: std.ArrayList([2]usize) = .empty;
        var from: u32 = @intCast(2 * k + side);
        while (true) {
            const run = runs[from / 2];
            used[from / 2] = true;
            const skip = @intFromBool(line.items.len > 0);
            for (skip..run.len) |n| try line.append(arena, run[if (from % 2 == 0) n else run.len - 1 - n]);
            from = link[from ^ 1];
            if (from == none or used[from / 2]) break;
        }
        try out.append(arena, line.items);
    };
    return out.items;
}

/// Which way a run leaves one of its ends.
fn heading(run: []const [2]usize, last: bool) Point {
    const reach = @min(run.len - 1, 8);
    const from = if (last) run[run.len - 1] else run[0];
    const to = if (last) run[run.len - 1 - reach] else run[reach];
    const x = @as(f32, @floatFromInt(to[0])) - @as(f32, @floatFromInt(from[0]));
    const y = @as(f32, @floatFromInt(to[1])) - @as(f32, @floatFromInt(from[1]));
    const len = @max(std.math.hypot(x, y), 1e-6);
    return .{ x / len, y / len };
}

/// The line along `corners` without its stairs: through the middles of the
/// cracks, evened out `passes` times. The ends of an open line stay.
fn smoothed(arena: Allocator, corners: []const [2]usize, closed: bool, passes: usize) Allocator.Error![]Point {
    var points: std.ArrayList(Point) = .empty;
    if (!closed) try points.append(arena, floated(corners[0]));
    for (corners[1..], corners[0 .. corners.len - 1]) |a, b| {
        const p = floated(a);
        const q = floated(b);
        try points.append(arena, .{ 0.5 * (p[0] + q[0]), 0.5 * (p[1] + q[1]) });
    }
    if (!closed) try points.append(arena, floated(corners[corners.len - 1]));
    const n = points.items.len;
    if (n < 3) return points.items;
    var here = points.items;
    var next = try arena.dupe(Point, here);
    for (0..passes) |_| {
        for (0..n) |i| {
            if (!closed and (i == 0 or i == n - 1)) continue;
            const a = here[(i + n - 1) % n];
            const b = here[(i + 1) % n];
            for (0..2) |k| next[i][k] = 0.25 * (a[k] + 2 * here[i][k] + b[k]);
        }
        std.mem.swap([]Point, &here, &next);
    }
    return here;
}

fn floated(corner: [2]usize) Point {
    return .{ @floatFromInt(corner[0]), @floatFromInt(corner[1]) };
}

/// How much of each sample the lines of `kind` cover, 0 to 1, where they
/// are `width` samples wide. `parts`, where given, takes the part of the
/// line that covers most of each.
pub fn cover(arena: Allocator, drawn: []const Stroke, kind: Kind, w: usize, h: usize, width: f32, parts: ?[]u16) Allocator.Error![]f32 {
    const out = try arena.alloc(f32, w * h);
    @memset(out, 0);
    const r = 0.5 * width;
    for (drawn) |stroke| {
        if (stroke.kind != kind) continue;
        for (stroke.curves) |curve| {
            const p = curve.p;
            const length = std.math.hypot(p[1][0] - p[0][0], p[1][1] - p[0][1]) + std.math.hypot(p[2][0] - p[1][0], p[2][1] - p[1][1]) + std.math.hypot(p[3][0] - p[2][0], p[3][1] - p[2][1]);
            const pieces: usize = @intFromFloat(std.math.clamp(@ceil(length / 3), 1, 400));
            var a = p[0];
            for (1..pieces + 1) |k| {
                const b = curve.at(@as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(pieces)));
                stamp(out, w, h, a, b, r, if (parts) |given| .{ given, stroke.part } else null);
                a = b;
            }
        }
    }
    return out;
}

/// Lays a straight piece of a line with round ends, `r` to either side.
fn stamp(out: []f32, w: usize, h: usize, a: Point, b: Point, r: f32, part: ?struct { []u16, u16 }) void {
    const x0, const x1 = reached(a[0], b[0], r + 1, w) orelse return;
    const y0, const y1 = reached(a[1], b[1], r + 1, h) orelse return;
    const d: Point = .{ b[0] - a[0], b[1] - a[1] };
    const len2 = d[0] * d[0] + d[1] * d[1];
    for (y0..y1) |y| for (out[y * w + x0 .. y * w + x1], x0..) |*value, x| {
        const p: Point = .{ @as(f32, @floatFromInt(x)) + 0.5 - a[0], @as(f32, @floatFromInt(y)) + 0.5 - a[1] };
        const t = if (len2 > 0) std.math.clamp((p[0] * d[0] + p[1] * d[1]) / len2, 0, 1) else 0;
        const away = std.math.hypot(p[0] - t * d[0], p[1] - t * d[1]);
        const covered = std.math.clamp(r + 0.5 - away, 0, 1);
        if (covered <= value.*) continue;
        value.* = covered;
        if (part) |given| given[0][y * w + x] = given[1];
    };
}

/// The samples from the first to past the last that a piece reaches.
fn reached(a: f32, b: f32, by: f32, count: usize) ?[2]usize {
    const most: f32 = @floatFromInt(count);
    const lo = std.math.clamp(@floor(@min(a, b) - by), 0, most);
    const hi = std.math.clamp(@ceil(@max(a, b) + by), 0, most);
    return if (hi > lo) .{ @intFromFloat(lo), @intFromFloat(hi) } else null;
}

/// The panes of `stained`: what is drawn, cut into pieces about as wide as
/// each other. A pane is of one body and one hue, its colour the mean of
/// what it covers, and as bright as the light on it is in the mean, so that
/// the panes together show the form.
pub const Panes = struct {
    /// The pane of each sample, from 1; 0 for none.
    labels: []u32,
    colors: []style.Rgb,
    /// How the paper of `origami` is folded between two faces.
    bends: std.AutoHashMapUnmanaged([2]u32, Kind) = .empty,

    pub fn of(arena: Allocator, target: *const Target, options: paint.Options) Allocator.Error!Panes {
        const w = target.width;
        const side = @max(0.075 * @as(f32, @floatFromInt(w)), 1);
        // A pane that the lead around it would hide joins the one it shares
        // most of its edge with.
        const lead = options.outline * @as(f32, @floatFromInt(options.supersample));
        const labels, const count = try cellsOf(arena, target, side, @max(24 * lead * lead, 0.05 * side * side), std.math.inf(f32));

        const sums = try arena.alloc([5]f64, count + 1);
        @memset(sums, @splat(0));
        for (labels, 0..) |label, i| {
            if (label == 0) continue;
            for (0..3) |k| sums[label][k] += @floatFromInt(target.albedo[i][k]);
            sums[label][3] += @max(options.lighting.both(target.normal[i]), 0);
            sums[label][4] += 1;
        }
        const paints: paint.Paints = .of(options);
        const colors = try arena.alloc(style.Rgb, count + 1);
        for (colors, sums, 0..) |*rgb, sum, label| {
            rgb.* = .{ 0, 0, 0 };
            if (sum[4] == 0) continue;
            var own: [3]f32 = undefined;
            for (&own, sum[0..3]) |*k, total| k.* = @floatCast(total / sum[4]);
            const rounded: style.Rgb = .{ @intFromFloat(@round(own[0])), @intFromFloat(@round(own[1])), @intFromFloat(@round(own[2])) };
            // No two panes of glass are quite alike.
            const chance = 0.10 * (paint.grain(label, 17) - 0.5);
            const lit: f32 = @floatCast(sum[3] / sum[4]);
            const bright = 1 - (1 - (0.62 + 0.52 * lit)) * options.contrast + chance;
            var c = paints.base(rounded);
            for (&c) |*k| k.* *= @max(@min(bright, 1), 0);
            // Past full light a pane turns pale.
            const pale = std.math.clamp(bright - 1, 0, 1) * 1.6;
            for (rgb, c) |*byte, k| byte.* = @intFromFloat(std.math.clamp(@round(k + (255 - k) * pale), 0, 255));
        }
        return .{ .labels = labels, .colors = colors };
    }

    /// Cuts what is drawn into pieces about `side` samples wide, each of one
    /// body and hue and none smaller than `least`, that hold together where
    /// the depth steps by no more than `tear`: the piece of each sample, from
    /// 1, and how many numbers there are.
    fn cellsOf(arena: Allocator, target: *const Target, side: f32, least: f32, tear: f32) Allocator.Error!struct { []u32, u32 } {
        const w = target.width;
        const h = target.height;
        const n = w * h;
        const hues = try huesOf(arena, target);
        // What a sample's pane is told by: body, hue and cell.
        const Key = struct { u32, u8, u32 };
        const keys = try arena.alloc(Key, n);
        for (keys, 0..) |*key, i| {
            key.* = if (target.id[i] == raster.background) .{ raster.background, 0, 0 } else .{ target.id[i], hues[i], cellAt(@floatFromInt(i % w), @floatFromInt(i / w), side, w) };
        }
        const labels = try arena.alloc(u32, n);
        @memset(labels, 0);
        var stack: std.ArrayList(u32) = .empty;
        var count: u32 = 0;
        for (0..n) |start| {
            if (labels[start] != 0 or target.id[start] == raster.background) continue;
            count += 1;
            labels[start] = count;
            try stack.append(arena, @intCast(start));
            while (stack.pop()) |i| for (beside(i, w, h)) |near| {
                const j = near orelse continue;
                if (labels[j] != 0 or !std.meta.eql(keys[j], keys[start]) or @abs(target.depth[j] - target.depth[i]) > tear) continue;
                labels[j] = count;
                try stack.append(arena, @intCast(j));
            };
        }
        try merge(arena, target, labels, count, least);
        return .{ labels, count };
    }

    /// The faces of `origami`. The middles of cells that meet are the corners
    /// of the paper: three cells that meet in a point make a triangle, whose
    /// edges are the folds. Cells at the edge of a body have their corner
    /// there. What lies outside every triangle goes to the nearest one of its
    /// cell, and a cell without any, as on a ribbon narrower than one, is a
    /// face itself.
    pub fn folded(arena: Allocator, target: *const Target, options: paint.Options) Allocator.Error!Panes {
        const w = target.width;
        const h = target.height;
        const n = w * h;
        const tear = steps(target, options)[0];
        // The faces are as wide as the bodies are in the mean, within
        // bounds, so that a ribbon has folds too.
        var area: f32 = 0;
        var round: f32 = 0;
        for (target.id, 0..) |id, i| {
            if (id == raster.background) continue;
            area += 1;
            for (beside(@intCast(i), w, h)) |near| {
                const j = near orelse continue;
                if (target.id[j] != id or @abs(target.depth[j] - target.depth[i]) > tear) round += 1;
            }
        }
        const width: f32 = @floatFromInt(w);
        const side = @max(std.math.clamp(2.4 * area / @max(round, 1), 0.024 * width, 0.048 * width), 1);
        const least = 0.10 * side * side;
        const cells, const count = try cellsOf(arena, target, side, least, tear);

        // The corner of each cell: its middle, or for one at an edge the
        // point there nearest to where the way out from the body leads.
        const Sum = struct { x: f64 = 0, y: f64 = 0, count: f64 = 0, rim: [2]f64 = .{ 0, 0 }, rims: f64 = 0 };
        const sums = try arena.alloc(Sum, count + 1);
        @memset(sums, .{});
        const rim = try arena.alloc(bool, n);
        for (cells, rim, 0..) |cell, *is, i| {
            is.* = false;
            if (cell == 0) continue;
            const x: f64 = @floatFromInt(i % w);
            const y: f64 = @floatFromInt(i / w);
            const sum = &sums[cell];
            sum.x += x;
            sum.y += y;
            sum.count += 1;
            is.* = for (beside(@intCast(i), w, h)) |near| {
                const j = near orelse continue;
                if (target.id[j] != target.id[i] or @abs(target.depth[j] - target.depth[i]) > tear) break true;
            } else false;
            if (!is.*) continue;
            sum.rim[0] += x;
            sum.rim[1] += y;
            sum.rims += 1;
        }
        const corners = try arena.alloc(Point, count + 1);
        const nearest = try arena.alloc(f32, count + 1);
        for (corners, nearest, sums) |*corner, *away, sum| {
            const by = @max(sum.count, 1);
            corner.* = .{ @floatCast(sum.x / by), @floatCast(sum.y / by) };
            away.* = std.math.inf(f32);
        }
        for (cells, rim, 0..) |cell, is, i| {
            if (!is) continue;
            const sum = sums[cell];
            // Only where a good part of the way round is an edge.
            if (sum.rims < 0.6 * @sqrt(sum.count)) continue;
            const x: f32 = @floatFromInt(i % w);
            const y: f32 = @floatFromInt(i / w);
            const away = std.math.hypot(x - @as(f32, @floatCast(sum.rim[0] / sum.rims)), y - @as(f32, @floatCast(sum.rim[1] / sum.rims)));
            if (away >= nearest[cell]) continue;
            nearest[cell] = away;
            corners[cell] = .{ x, y };
        }

        // The triangles.
        var known: std.AutoArrayHashMapUnmanaged([3]u32, void) = .empty;
        for (0..h - 1) |y| for (0..w - 1) |x| {
            const i = y * w + x;
            const four = [4]usize{ i, i + 1, i + w + 1, i + w };
            var met: [4]u32 = undefined;
            var some: usize = 0;
            const whole = for (four) |j| {
                if (cells[j] == 0 or target.id[j] != target.id[i] or @abs(target.depth[j] - target.depth[i]) > 2 * tear) break false;
                if (std.mem.indexOfScalar(u32, met[0..some], cells[j]) != null) continue;
                met[some] = cells[j];
                some += 1;
            } else true;
            if (!whole or some < 3) continue;
            for (0..some - 2) |k| {
                var three = [3]u32{ met[0], met[k + 1], met[k + 2] };
                std.mem.sort(u32, &three, {}, std.sort.asc(u32));
                try known.put(arena, three, {});
            }
        };
        const labels = try arena.alloc(u32, n);
        @memset(labels, 0);
        const of_cell = try arena.alloc(std.ArrayList(u32), count + 1);
        @memset(of_cell, .empty);
        const triangles = try arena.alloc([3]Point, known.count());
        for (known.keys(), triangles, 1..) |three, *triangle, number| {
            for (three, triangle) |cell, *corner| {
                corner.* = corners[cell];
                try of_cell[cell].append(arena, @intCast(number));
            }
            const body = target.id[idAt(corners[three[0]], w)];
            const x0, const x1 = reached(@min(triangle[0][0], triangle[1][0], triangle[2][0]), @max(triangle[0][0], triangle[1][0], triangle[2][0]), 1, w) orelse continue;
            const y0, const y1 = reached(@min(triangle[0][1], triangle[1][1], triangle[2][1]), @max(triangle[0][1], triangle[1][1], triangle[2][1]), 1, h) orelse continue;
            for (y0..y1) |y| for (x0..x1) |x| {
                const i = y * w + x;
                if (labels[i] != 0 or cells[i] == 0 or target.id[i] != body) continue;
                if (past(triangle.*, .{ @floatFromInt(x), @floatFromInt(y) }) <= 0) labels[i] = @intCast(number);
            };
        }
        const faces: u32 = @intCast(triangles.len + count);
        for (labels, cells, 0..) |*label, cell, i| {
            if (label.* != 0 or cell == 0) continue;
            label.* = @as(u32, @intCast(triangles.len)) + cell;
            var best = std.math.inf(f32);
            for (of_cell[cell].items) |number| {
                const away = past(triangles[number - 1], .{ @floatFromInt(i % w), @floatFromInt(i / w) });
                if (away >= best) continue;
                best = away;
                label.* = number;
            }
        }
        try merge(arena, target, labels, faces, 0.35 * least);
        return colorFaces(arena, target, options, labels, faces);
    }

    fn idAt(p: Point, w: usize) usize {
        return @as(usize, @intFromFloat(p[1])) * w + @as(usize, @intFromFloat(p[0]));
    }

    /// How far a point lies past a triangle: 0 or less inside.
    fn past(t: [3]Point, p: Point) f32 {
        var best = std.math.inf(f32);
        var signs: [3]f32 = undefined;
        for (0..3) |k| {
            const a = t[k];
            const b = t[(k + 1) % 3];
            const d: Point = .{ b[0] - a[0], b[1] - a[1] };
            const e: Point = .{ p[0] - a[0], p[1] - a[1] };
            signs[k] = d[0] * e[1] - d[1] * e[0];
            const len2 = @max(d[0] * d[0] + d[1] * d[1], 1e-6);
            const at = std.math.clamp((e[0] * d[0] + e[1] * d[1]) / len2, 0, 1);
            best = @min(best, std.math.hypot(e[0] - at * d[0], e[1] - at * d[1]));
        }
        const inside = (signs[0] >= 0 and signs[1] >= 0 and signs[2] >= 0) or (signs[0] <= 0 and signs[1] <= 0 and signs[2] <= 0);
        return if (inside) -best else best;
    }

    /// A flat colour for each face, by the light on it, and the way each two
    /// that meet are folded. A face over the border of two colours takes the
    /// one that covers more of it, not a mixture that is neither.
    fn colorFaces(arena: Allocator, target: *const Target, options: paint.Options, labels: []u32, count: u32) Allocator.Error!Panes {
        const w = target.width;
        const h = target.height;
        const Face = struct { color: [3]f64 = @splat(0), normal: [3]f64 = @splat(0), at: [2]f64 = @splat(0), depth: f64 = 0, count: f64 = 0, hue: u8 = 0, colored: f64 = 0 };
        const faces = try arena.alloc(Face, count + 1);
        @memset(faces, .{});
        // The hue that covers most of each face; of two alike, the first.
        const hues = try huesOf(arena, target);
        const kinds = @as(usize, std.mem.max(u8, hues)) + 1;
        const covered = try arena.alloc(u32, faces.len * kinds);
        @memset(covered, 0);
        for (labels, hues) |label, hue| covered[label * kinds + hue] += 1;
        for (faces, 0..) |*face, label| face.hue = @intCast(std.mem.indexOfMax(u32, covered[label * kinds ..][0..kinds]));
        for (labels, 0..) |label, i| {
            if (label == 0) continue;
            const face = &faces[label];
            if (hues[i] == face.hue) {
                for (&face.color, target.albedo[i]) |*k, own| k.* += @floatFromInt(own);
                face.colored += 1;
            }
            for (&face.normal, target.normal[i]) |*k, own| k.* += own;
            face.at[0] += @floatFromInt(i % w);
            face.at[1] -= @floatFromInt(i / w);
            face.count += 1;
        }
        const paints: paint.Paints = .of(options);
        const span = paint.depthSpan(target, options.depth) orelse .{ 0, 1 };
        for (labels, target.depth) |label, depth| faces[label].depth += depth;
        const colors = try arena.alloc(style.Rgb, count + 1);
        for (faces, colors) |*face, *rgb| {
            rgb.* = .{ 0, 0, 0 };
            if (face.count == 0) continue;
            for (&face.color) |*k| k.* /= face.colored;
            for (&face.at) |*k| k.* /= face.count;
            const long = @max(@sqrt(face.normal[0] * face.normal[0] + face.normal[1] * face.normal[1] + face.normal[2] * face.normal[2]), 1e-6);
            for (&face.normal) |*k| k.* /= long;
            var own: style.Rgb = undefined;
            for (&own, face.color) |*k, mean| k.* = @intFromFloat(@round(mean));
            const normal: [3]f32 = .{ @floatCast(face.normal[0]), @floatCast(face.normal[1]), @floatCast(face.normal[2]) };
            const lit = 1 - (1 - (0.50 + 0.62 * @max(options.lighting.both(normal), 0))) * options.contrast;
            const back = 1 - (@as(f32, @floatCast(face.depth / face.count)) - span[0]) / @max(span[1] - span[0], 1e-3);
            var c = paints.base(own);
            for (&c) |*k| {
                k.* *= std.math.clamp(lit, 0, 1);
                k.* += (255 - k.*) * std.math.clamp(1.4 * (lit - 1), 0, 0.5);
            }
            for (&c, paints.far) |*k, far| k.* += (far - k.*) * std.math.clamp(options.fog * back, 0, 1);
            for (rgb, c) |*byte, k| byte.* = @intFromFloat(std.math.clamp(@round(k), 0, 255));
        }
        var out: Panes = .{ .labels = labels, .colors = colors };
        for (labels, 0..) |a, i| for (beside(@intCast(i), w, h)) |near| {
            const j = near orelse continue;
            const b = labels[j];
            if (j < i or a == b or a == 0 or b == 0 or target.id[i] != target.id[j]) continue;
            const entry = try out.bends.getOrPut(arena, .{ @min(a, b), @max(a, b) });
            if (entry.found_existing) continue;
            // Two faces bend towards the viewer where each turns from the
            // other.
            const one = &faces[a];
            const two = &faces[b];
            const apart = @max(std.math.hypot(two.at[0] - one.at[0], two.at[1] - one.at[1]), 1e-6);
            const bend = ((two.normal[0] - one.normal[0]) * (two.at[0] - one.at[0]) + (two.normal[1] - one.normal[1]) * (two.at[1] - one.at[1])) / apart;
            entry.value_ptr.* = if (bend > 0.05) .ridge else if (bend < -0.05) .valley else .none;
        };
        return out;
    }

    /// A number for the hue of each sample, near colours together.
    fn huesOf(arena: Allocator, target: *const Target) Allocator.Error![]u8 {
        var index: std.AutoArrayHashMapUnmanaged(style.Rgb, void) = .empty;
        const out = try arena.alloc(u8, target.id.len);
        @memset(out, 0);
        for (target.albedo, target.id) |rgb, id| {
            if (id != raster.background) try index.put(arena, rgb, {});
        }
        if (index.count() < 2) return out;
        const rgba = try arena.alloc(u8, 4 * index.count());
        for (index.keys(), 0..) |rgb, k| rgba[4 * k ..][0..4].* = .{ rgb[0], rgb[1], rgb[2], 255 };
        const reduced = try quantize.reduce(arena, rgba, 10);
        for (out, target.albedo, target.id) |*hue, rgb, id| {
            if (id != raster.background) hue.* = reduced.indices[index.getIndex(rgb).?];
        }
        return out;
    }

    /// The cell a point is in, of cells about `side` wide around points that
    /// lie one in each square of a grid, moved about in it.
    fn cellAt(x: f32, y: f32, side: f32, w: usize) u32 {
        const column: i32 = @intFromFloat(@floor(x / side));
        const row: i32 = @intFromFloat(@floor(y / side));
        const across: i32 = @as(i32, @intFromFloat(@as(f32, @floatFromInt(w)) / side)) + 4;
        var best: f32 = std.math.inf(f32);
        var cell: u32 = 0;
        var b = row - 1;
        while (b <= row + 1) : (b += 1) {
            var a = column - 1;
            while (a <= column + 1) : (a += 1) {
                const u: usize = @intCast(a + 1);
                const v: usize = @intCast(b + 1);
                const cx = (@as(f32, @floatFromInt(a)) + 0.15 + 0.7 * paint.grain(u, 3 * v + 1)) * side;
                const cy = (@as(f32, @floatFromInt(b)) + 0.15 + 0.7 * paint.grain(u + 101, 3 * v + 2)) * side;
                const away = (x - cx) * (x - cx) + (y - cy) * (y - cy);
                if (away < best) {
                    best = away;
                    cell = @intCast((b + 1) * across + a + 1);
                }
            }
        }
        return cell;
    }

    fn merge(arena: Allocator, target: *const Target, labels: []u32, count: u32, least: f32) Allocator.Error!void {
        const w = target.width;
        const h = target.height;
        const sizes = try arena.alloc(u32, count + 1);
        const into = try arena.alloc(u32, count + 1);
        for (0..5) |_| {
            @memset(sizes, 0);
            for (labels) |label| sizes[label] += 1;
            // The edge each small pane shares with each other of its body.
            var shared: std.AutoArrayHashMapUnmanaged([2]u32, u32) = .empty;
            for (labels, 0..) |label, i| {
                if (label == 0 or @as(f32, @floatFromInt(sizes[label])) >= least) continue;
                for (beside(@intCast(i), w, h)) |near| {
                    const j = near orelse continue;
                    if (labels[j] == 0 or labels[j] == label or target.id[j] != target.id[i]) continue;
                    const entry = try shared.getOrPutValue(arena, .{ label, labels[j] }, 0);
                    entry.value_ptr.* += 1;
                }
            }
            if (shared.count() == 0) return;
            for (into, 0..) |*to, label| to.* = @intCast(label);
            const most = try arena.alloc(u32, count + 1);
            @memset(most, 0);
            for (shared.keys(), shared.values()) |pair, length| {
                if (length <= most[pair[0]]) continue;
                // Of two small ones the one numbered later joins the other.
                const other = @as(f32, @floatFromInt(sizes[pair[1]])) < least;
                if (other and pair[1] > pair[0]) continue;
                most[pair[0]] = length;
                into[pair[0]] = pair[1];
            }
            for (labels) |*label| {
                while (into[label.*] != label.*) label.* = into[label.*];
            }
        }
    }
};

pub fn beside(i: u32, w: usize, h: usize) [4]?u32 {
    const x = i % w;
    const y = i / w;
    const row: u32 = @intCast(w);
    return .{ if (x > 0) i - 1 else null, if (x + 1 < w) i + 1 else null, if (y > 0) i - row else null, if (y + 1 < h) i + row else null };
}

/// The sheets of `papercut`: one for each level of depth, of all that lies
/// at that level or nearer, cut along smooth lines. Each lies on the one
/// before, on which its shadow falls, and that of the first on the ground.
pub const Sheets = struct {
    levels: Levels,
    /// Where each sheet is, from the farthest: over a half.
    masks: [][]f32,
    /// The nearest sheet at each sample, from 1; 0 for none.
    top: []u32,
    /// The cover of each, blurred, for its shadow.
    covers: [][]f32,
    dx: isize,
    dy: isize,
    width: usize,
    height: usize,

    /// How dark a shadow is at its darkest.
    pub const shade: f32 = 0.42;

    pub fn of(arena: Allocator, target: *const Target, options: paint.Options, span: [2]f32) Allocator.Error!Sheets {
        const w = target.width;
        const h = target.height;
        const width: f32 = @floatFromInt(w);
        const levels: Levels = .of(span, options);
        const masks = try arena.alloc([]f32, levels.count);
        const covers = try arena.alloc([]f32, levels.count);
        const top = try arena.alloc(u32, w * h);
        @memset(top, 0);
        const spread: usize = @max(1, @as(usize, @intFromFloat(0.0014 * width)));
        const reach: usize = @max(1, @as(usize, @intFromFloat(0.0050 * width)));
        const least = 0.0075 * width * 0.0075 * width;
        // The usual shadow, or a third of the drop shadow away from the light.
        const cast_ = options.lighting.cast();
        const across: f32 = if (options.lighting.moved) cast_[0] / 3 else 0.0040;
        const down: f32 = if (options.lighting.moved) cast_[1] / 3 else 0.0068;
        for (masks, covers, 0..) |*mask, *cast, k| {
            const field = try arena.alloc(f32, w * h);
            for (field, target.id, target.depth) |*value, id, depth| {
                value.* = if (id != raster.background and levels.at(depth) >= k) 1 else 0;
            }
            if (k == 0) mask.* = field else {
                mask.* = try paint.blur(arena, field, w, h, spread);
                // A sheet lies on the one before.
                for (mask.*, masks[k - 1]) |*value, under| value.* = @min(value.*, under);
                try tidy(arena, mask.*, w, h, least);
            }
            for (field, mask.*, top) |*value, there, *one| {
                value.* = if (there >= 0.5) 1 else 0;
                if (there >= 0.5) one.* = @intCast(k + 1);
            }
            cast.* = if (options.shadow) try paint.blur(arena, field, w, h, reach) else &.{};
        }
        return .{ .levels = levels, .masks = masks, .top = top, .covers = covers, .dx = @intFromFloat(across * width), .dy = @intFromFloat(down * width), .width = w, .height = h };
    }

    /// How dark the shadow of sheet `k` is at (`x`, `y`), on the one before.
    pub fn shadow(self: *const Sheets, k: usize, x: usize, y: usize) f32 {
        if (self.covers[k].len == 0) return 0;
        const from_x: usize = @intCast(std.math.clamp(@as(isize, @intCast(x)) - self.dx, 0, @as(isize, @intCast(self.width)) - 1));
        const from_y: usize = @intCast(std.math.clamp(@as(isize, @intCast(y)) - self.dy, 0, @as(isize, @intCast(self.height)) - 1));
        return shade * self.covers[k][from_y * self.width + from_x];
    }

    /// Takes away the pieces and closes the holes of `mask` that are smaller
    /// than `least` samples: too small to cut.
    fn tidy(arena: Allocator, mask: []f32, w: usize, h: usize, least: f32) Allocator.Error!void {
        const seen = try arena.alloc(bool, mask.len);
        @memset(seen, false);
        var members: std.ArrayList(u32) = .empty;
        for (0..mask.len) |start| {
            if (seen[start]) continue;
            const is = mask[start] >= 0.5;
            members.clearRetainingCapacity();
            seen[start] = true;
            try members.append(arena, @intCast(start));
            var at: usize = 0;
            while (at < members.items.len) : (at += 1) for (beside(members.items[at], w, h)) |near| {
                const j = near orelse continue;
                if (seen[j] or (mask[j] >= 0.5) != is) continue;
                seen[j] = true;
                try members.append(arena, j);
            };
            if (@as(f32, @floatFromInt(members.items.len)) >= least) continue;
            for (members.items) |i| mask[i] = if (is) 0 else 1;
        }
    }
};

/// The lines of `engraving`: they lie where planes tilted into the picture
/// cut the surface, so they bend over its form as the lines on a banknote
/// do, and swell with the shade. Where the surface turns away and they
/// crowd, every other one runs out, and where it lies flat to the planes
/// more come in: they are always about as far apart. In deep shade a second
/// set, tilted the other way, crosses them.
pub const Burin = struct {
    target: *const Target,
    /// From one line to the next on a surface that faces the viewer, in
    /// samples.
    gap: f32,
    sets: [2][3]f32,
    contrast: f32,
    /// Half the width of the finest line, in samples: one a little finer is
    /// drawn as wide as this, and one finer still not at all.
    least: f32 = 0,

    /// How far into the picture the planes are tilted.
    const tilt = 0.85;

    pub fn of(target: *const Target, options: paint.Options) Burin {
        const ss: f32 = @floatFromInt(options.supersample);
        const width: f32 = @floatFromInt(target.width / options.supersample);
        const gap = options.hatch_gap orelse @max(3.2, paint.hatch_gap_share * width);
        var sets: [2][3]f32 = undefined;
        for (&sets, [2]f32{ -18, 42 }, [2]f32{ tilt, -tilt }) |*set, angle, into| {
            const across = std.math.degreesToRadians(90 - angle);
            set.* = .{ @cos(across), @sin(across), into * target.scale };
        }
        return .{ .target = target, .gap = gap * std.math.clamp(options.hatch_scale, 0.2, 5) * ss, .sets = sets, .contrast = options.contrast };
    }

    /// The shade the lines stand for, 0 to 1.
    pub fn shade(self: *const Burin, lambert: f32, occlusion: f32, fog: f32) f32 {
        const lighted = (0.12 + 0.88 * paint.smoothstep(-0.25, 0.95, lambert)) * (1 - occlusion);
        return std.math.clamp((1 - lighted) * self.contrast * (1 - 0.7 * fog), 0, 1);
    }

    /// How far inside a line the point (`x`, `y`) is, of the surface at
    /// sample `i`, whose normal is `n` and where the shade is `dark`, in
    /// samples: under 0 between lines.
    pub fn inside(self: *const Burin, i: usize, x: f32, y: f32, n: [3]f32, dark: f32) f32 {
        const steep = @max(n[2], 0.12);
        var most = -self.gap;
        for (self.sets, 0..) |set, layer| {
            // The share of the paper this set covers.
            const share: f32 = if (layer == 0) 0.62 * std.math.clamp((dark - 0.05) / 0.85, 0, 1) else 0.40 * std.math.clamp((dark - 0.60) / 0.40, 0, 1);
            if (share <= 0.03) continue;
            const at = (x * set[0] + y * set[1] + set[2] * self.target.depth[i]) / self.gap;
            // How fast that changes from sample to sample, in spacings of a
            // surface that faces the viewer.
            const into = set[2] / self.target.scale;
            const rate = std.math.clamp(std.math.hypot(set[0] - into * n[0] / steep, set[1] + into * n[1] / steep), 0.25, 8);
            const octave = @floor(std.math.log2(rate));
            const every = std.math.exp2(octave);
            // From here to where every other line has run out.
            const gone = paint.smoothstep(0.25, 0.9, std.math.log2(rate) - octave);
            const k = @round(at / every);
            const odd = @mod(k, 2) != 0;
            const width = if (odd) share * (1 - gone) else share * (1 + gone);
            const spacing = self.gap * every / rate;
            const half = 0.5 * width * spacing;
            if (half < 0.4 * self.least) continue;
            most = @max(most, @max(half, self.least) - @abs(at / every - k) * spacing);
        }
        return most;
    }
};

/// The mean of `field` around each sample, over those `reach` samples each
/// way that are of the same part as it: evens out the grain of a quantity
/// without carrying it over an outline.
pub fn evened(comptime T: type, arena: Allocator, target: *const Target, field: []const T, reach: usize) Allocator.Error![]T {
    const w = target.width;
    const h = target.height;
    const n = if (T == f32) 1 else @typeInfo(T).array.len;
    const Sum = @Vector(n, f32);
    const across = try arena.alloc(T, field.len);
    const out = try arena.alloc(T, field.len);
    for ([2][]const T{ field, across }, [2][]T{ across, out }, [2]usize{ 1, w }, 0..) |from, to, step, way| {
        for (0..h) |y| for (0..w) |x| {
            const i = y * w + x;
            to[i] = from[i];
            if (target.id[i] == raster.background) continue;
            const place = if (way == 0) x else y;
            const last = (if (way == 0) w else h) - 1;
            var sum: Sum = @bitCast(from[i]);
            var count: f32 = 1;
            for (1..reach + 1) |k| {
                if (place < k or target.id[i - k * step] != target.id[i]) break;
                sum += @bitCast(from[i - k * step]);
                count += 1;
            }
            for (1..reach + 1) |k| {
                if (place + k > last or target.id[i + k * step] != target.id[i]) break;
                sum += @bitCast(from[i + k * step]);
                count += 1;
            }
            to[i] = @bitCast(sum / @as(Sum, @splat(count)));
        };
    }
    return out;
}

/// What `lines` and the shapes of a look come to, for both painters.
pub const Plan = struct {
    options: paint.Options,
    paints: paint.Paints,
    span: ?[2]f32,
    strokes: []const Stroke = &.{},
    levels: Levels = undefined,
    panes: ?Panes = null,
    sheets: ?Sheets = null,

    pub fn of(arena: Allocator, target: *const Target, options: paint.Options) Allocator.Error!Plan {
        var out: Plan = .{ .options = options, .paints = .of(options), .span = paint.depthSpan(target, options.depth) };
        const span = out.span orelse return out;
        out.levels = .of(span, options);
        switch (options.look) {
            .stained => out.panes = try .of(arena, target, options),
            .origami => out.panes = try .folded(arena, target, options),
            .papercut => out.sheets = try .of(arena, target, options, span),
            else => {},
        }
        if (strokes(options.look)) out.strokes = try lines(arena, target, options, span, if (out.panes) |*panes| panes else null);
        return out;
    }

    /// The flat colour of sample `i`, which is drawn on; `null` where there
    /// is nothing between the lines.
    pub fn color(self: *const Plan, target: *const Target, i: usize) ?[3]f32 {
        const level = switch (self.options.look) {
            .line => return null,
            .stained, .origami => return paint.floats(self.panes.?.colors[self.panes.?.labels[i]]),
            .papercut => self.sheets.?.top[i] - 1,
            else => self.levels.at(target.depth[i]),
        };
        return self.levelColor(target.albedo[i], level);
    }

    pub fn levelColor(self: *const Plan, albedo: style.Rgb, level: u32) [3]f32 {
        var c = self.paints.base(albedo);
        const fade = levelFade(self.options, self.levels.back(level));
        for (&c, self.paints.far) |*k, far| k.* += (far - k.*) * fade;
        return c;
    }

    /// Whether the picture casts a shadow on its background as one.
    pub fn shadowed(self: *const Plan) bool {
        return self.options.shadow and (self.options.look == .contour or self.options.look == .stained or self.options.look == .origami);
    }
};

/// Paints what `target` holds in one of these looks, as `paint.finish` does.
pub fn finish(gpa: Allocator, target: *const Target, options: paint.Options) Allocator.Error![]u8 {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const w = target.width;
    const h = target.height;
    const ss: usize = options.supersample;
    const plan: Plan = try .of(arena, target, options);
    const paints = plan.paints;

    const width = paint.inkWidth(target, options);
    var inks: [Kind.drawn.len][]const f32 = @splat(&.{});
    for (Kind.drawn, &inks) |kind, *ink| {
        for (plan.strokes) |stroke| {
            if (stroke.kind != kind) continue;
            ink.* = try cover(arena, plan.strokes, kind, w, h, width * Pen.of(options.look, kind).width, null);
            break;
        }
    }
    var cast: ?paint.Shadow = null;
    if (plan.shadowed()) {
        const mask = try arena.alloc(f32, w * h);
        for (mask, target.id) |*value, id| value.* = if (id != raster.background) 1 else 0;
        cast = .of(try paint.blur(arena, mask, w, h, paint.Shadow.radius(w)), w, h, plan.options.lighting);
    }

    const out_w = w / ss;
    const out_h = h / ss;
    const out = try gpa.alloc(u8, out_w * out_h * 4);
    errdefer gpa.free(out);
    const samples: f32 = @floatFromInt(ss * ss);
    for (0..out_h) |oy| for (0..out_w) |ox| {
        var sum: [4]f32 = @splat(0); // premultiplied
        for (0..ss) |sy| for (0..ss) |sx| {
            const x = ox * ss + sx;
            const y = oy * ss + sy;
            const i = y * w + x;
            var c: [3]f32 = @splat(0);
            var alpha: f32 = 0;
            const flat = if (target.id[i] != raster.background) plan.color(target, i) else null;
            if (flat) |given| {
                c = given;
                alpha = 1;
            } else if (paints.background != null) {
                c = paints.paper;
                alpha = 1;
            }
            // Shadows, on what is under what casts them.
            var clear: f32 = 1;
            if (plan.sheets) |*sheets| {
                if (sheets.top[i] < sheets.levels.count) clear = 1 - sheets.shadow(sheets.top[i], x, y);
            } else if (flat == null) if (cast) |shadow| {
                clear = 1 - paint.Shadow.strength * shadow.at(x, y);
            };
            for (&c) |*k| k.* *= clear;
            alpha = 1 - (1 - alpha) * clear;
            // Lines, over all of it.
            for (Kind.drawn, inks) |kind, ink| {
                if (ink.len == 0 or ink[i] == 0) continue;
                const e = ink[i] * Pen.of(options.look, kind).strength;
                const total = e + alpha * (1 - e);
                for (&c, Pen.of(options.look, kind).color orelse paints.plain_ink) |*k, line| k.* = (line * e + k.* * alpha * (1 - e)) / total;
                alpha = total;
            }
            for (0..3) |k| sum[k] += c[k] * alpha;
            sum[3] += alpha;
        };
        const to = out[(oy * out_w + ox) * 4 ..][0..4];
        for (0..3) |k| to[k] = if (sum[3] > 0) @intFromFloat(std.math.clamp(@round(sum[k] / sum[3]), 0, 255)) else 0;
        to[3] = @intFromFloat(std.math.clamp(@round(sum[3] / samples * 255), 0, 255));
    };
    return out;
}

fn ball(target: *Target, cx: f32, cy: f32, r: f32, z: f32, id: u32) void {
    for (0..target.height) |y| for (0..target.width) |x| {
        const dx = @as(f32, @floatFromInt(x)) + 0.5 - cx;
        const dy = @as(f32, @floatFromInt(y)) + 0.5 - cy;
        const d2 = dx * dx + dy * dy;
        if (d2 >= r * r) continue;
        const i = y * target.width + x;
        const up = @sqrt(r * r - d2);
        const depth = z + up / target.scale;
        if (depth <= target.depth[i]) continue;
        target.depth[i] = depth;
        target.normal[i] = .{ dx / r, -dy / r, up / r };
        target.albedo[i] = .{ 200, 80, 60 };
        target.id[i] = id;
    };
}

test "the outline of two balls is two lines, that of the nearer one whole" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var target = try Target.init(std.testing.allocator, 120, 80);
    defer target.deinit(std.testing.allocator);
    target.scale = 10;
    ball(&target, 45, 40, 25, 0, 1);
    ball(&target, 75, 40, 25, 8, 2);
    const options: paint.Options = .{ .look = .line, .supersample = 1 };
    const found = try lines(arena, &target, options, .{ 0, 10 }, null);
    try std.testing.expectEqual(@as(usize, 2), found.len);
    var closed: usize = 0;
    for (found) |stroke| {
        try std.testing.expectEqual(Kind.outline, stroke.kind);
        if (!stroke.closed) continue;
        closed += 1;
        // A circle, within less than a sample.
        for (stroke.curves) |curve| for ([_]f32{ 0, 0.5 }) |t| {
            const p = curve.at(t);
            try std.testing.expectApproxEqAbs(@as(f32, 25), std.math.hypot(p[0] - 75, p[1] - 40), 0.9);
        };
    }
    try std.testing.expectEqual(@as(usize, 1), closed);
    const inked = try cover(arena, found, .outline, 120, 80, 3, null);
    try std.testing.expectEqual(@as(f32, 1), inked[40 * 120 + 50]);
    try std.testing.expectEqual(@as(f32, 0), inked[40 * 120 + 75]);
}

test "a slope is no edge however steep" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    var target = try Target.init(std.testing.allocator, 60, 60);
    defer target.deinit(std.testing.allocator);
    target.scale = 2;
    for (target.depth, target.id, target.normal, 0..) |*depth, *id, *normal, i| {
        depth.* = 3 * @as(f32, @floatFromInt(i % 60)) + @as(f32, if (i / 60 >= 30) 8 else 0);
        id.* = 1;
        normal.* = .{ 0, 0, 1 };
    }
    const cracks = try edges(arena_state.allocator(), &target, .{ .look = .line, .supersample = 1 });
    for (0..target.id.len) |i| {
        try std.testing.expectEqual(Kind.none, cracks.right[i]);
        try std.testing.expectEqual(if (i / 60 == 29) Kind.fold else .none, cracks.below[i]);
    }
}

test "the levels of a ball are rings, and its sheets lie within one another" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var target = try Target.init(std.testing.allocator, 200, 200);
    defer target.deinit(std.testing.allocator);
    target.scale = 10;
    ball(&target, 100, 100, 80, 0, 1);
    const found = try lines(arena, &target, .{ .look = .contour, .supersample = 1, .levels = 4 }, .{ 0, 8 }, null);
    var rings: usize = 0;
    for (found) |stroke| rings += @intFromBool(stroke.kind == .contour and stroke.closed);
    try std.testing.expectEqual(@as(usize, 3), rings);

    const sheets: Sheets = try .of(arena, &target, .{ .look = .papercut, .supersample = 1, .levels = 4 }, .{ 0, 8 });
    try std.testing.expectEqual(@as(u32, 4), sheets.top[100 * 200 + 100]);
    for (sheets.masks[1..], sheets.masks[0 .. sheets.masks.len - 1]) |over, under| {
        for (over, under) |a, b| if (a >= 0.5) try std.testing.expect(b >= 0.5);
    }
}

test "a face of folded paper is of one of the colours it covers" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var target = try Target.init(arena, 400, 400);
    target.fit(.{ -1, -1 }, .{ 1, 1 }, 20);
    target.sphere(.{ 0, 0, 0 }, 1, .{ 200, 0, 0 }, 1);
    // One half of the ball is of another colour.
    for (target.albedo, target.id, 0..) |*rgb, id, i| {
        if (id != raster.background and i % 400 > 190) rgb.* = .{ 0, 0, 200 };
    }
    const panes: Panes = try .folded(arena, &target, .{ .look = .origami, .supersample = 1, .fog = 0 });
    var seen: [2]bool = @splat(false);
    for (panes.labels, 0..) |label, i| {
        if (label == 0) continue;
        const rgb = panes.colors[label];
        // Lit past full light a face turns pale, by as much in both.
        try std.testing.expectEqual(@min(rgb[0], rgb[2]), rgb[1]);
        if (i % 400 < 100) seen[0] = seen[0] or rgb[0] > rgb[2];
        if (i % 400 > 300) seen[1] = seen[1] or rgb[2] > rgb[0];
    }
    try std.testing.expect(seen[0] and seen[1]);
}

test "panes are of one body and none is too small to see" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var target = try Target.init(std.testing.allocator, 300, 200);
    defer target.deinit(std.testing.allocator);
    target.scale = 10;
    ball(&target, 100, 100, 70, 0, 1);
    ball(&target, 200, 100, 70, 2, 2);
    const panes: Panes = try .of(arena, &target, .{ .look = .stained, .supersample = 1, .outline = 2 });
    const sizes = try arena.alloc(usize, panes.colors.len);
    const bodies = try arena.alloc(u32, panes.colors.len);
    @memset(sizes, 0);
    @memset(bodies, 0);
    var count: usize = 0;
    for (panes.labels, target.id) |label, id| {
        try std.testing.expectEqual(id == raster.background, label == 0);
        if (label == 0) continue;
        if (bodies[label] == 0) count += 1 else try std.testing.expectEqual(bodies[label], id);
        bodies[label] = id;
        sizes[label] += 1;
    }
    try std.testing.expect(count > 20);
    for (sizes) |size| try std.testing.expect(size == 0 or size >= 90);
}
