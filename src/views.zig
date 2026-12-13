//! Several views of one structure (`--views`): which there are, the frame
//! they share, and how they are laid out on one sheet.

const std = @import("std");
const zdepict = @import("zdepict");
const vec = zdepict.vec;

/// One way to look at the structure.
pub const View = struct {
    /// Ends the name of its file, such as `front` or `y045`.
    name: []const u8,
    /// Applied after `Options.turn`.
    turn: vec.Mat3,
};

/// The most views of one structure.
pub const max_views = 72;

const Named = struct { []const u8, [3]f32 };

/// The six sides. The turn that brings a side to the front: the right one
/// is what the reader would see from the structure's right.
const sides = [_]Named{
    .{ "front", .{ 0, 0, 0 } },
    .{ "right", .{ 0, -90, 0 } },
    .{ "back", .{ 0, 180, 0 } },
    .{ "left", .{ 0, 90, 0 } },
    .{ "top", .{ 90, 0, 0 } },
    .{ "bottom", .{ -90, 0, 0 } },
};

/// From the front, the right and above at once.
const corner: Named = .{ "corner", .{ 0, -45, 0 } };
const corner_tilt = 35.264;

/// Reads a list such as `front,top`, `six`, `8` (that many round the
/// picture's upright axis) or `y30x-20` (turns about the picture's axes, in
/// the order written). `null` where it is not one, names one view twice or
/// has more than `max_views`.
pub fn parse(arena: std.mem.Allocator, text: []const u8) std.mem.Allocator.Error!?[]const View {
    var out: std.ArrayList(View) = .empty;
    var items = std.mem.splitScalar(u8, text, ',');
    while (items.next()) |given| {
        const item = std.mem.trim(u8, given, " ");
        if (std.mem.eql(u8, item, "six")) {
            for (sides) |side| try out.append(arena, .{ .name = side[0], .turn = zdepict.turnFromDegrees(side[1]) });
        } else if (std.mem.eql(u8, item, corner[0])) {
            const tilt = zdepict.turnFromDegrees(.{ corner_tilt, 0, 0 });
            try out.append(arena, .{ .name = corner[0], .turn = vec.product(tilt, zdepict.turnFromDegrees(corner[1])) });
        } else if (sideOf(item)) |side| {
            try out.append(arena, .{ .name = side[0], .turn = zdepict.turnFromDegrees(side[1]) });
        } else if (std.fmt.parseInt(u32, item, 10)) |count| {
            if (count < 2 or count > max_views) return null;
            for (0..count) |i| {
                // As a movie turns.
                const angle = 360 * @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(count));
                try out.append(arena, .{
                    .name = try std.fmt.allocPrint(arena, "y{d:0>3}", .{@as(u32, @intFromFloat(@round(angle)))}),
                    .turn = zdepict.turnFromDegrees(.{ 0, angle, 0 }),
                });
            }
        } else |_| {
            const turn = turnsOf(item) orelse return null;
            try out.append(arena, .{ .name = item, .turn = turn });
        }
        if (out.items.len > max_views) return null;
    }
    for (out.items, 0..) |one, i| {
        for (out.items[0..i]) |other| {
            if (std.mem.eql(u8, one.name, other.name)) return null;
        }
    }
    return out.items;
}

/// Whether `parse` reads `text`.
pub fn valid(text: []const u8) bool {
    var buffer: [32 * 1024]u8 = undefined;
    var fixed: std.heap.FixedBufferAllocator = .init(&buffer);
    return (parse(fixed.allocator(), text) catch return false) != null;
}

fn sideOf(name: []const u8) ?Named {
    for (sides) |side| {
        if (std.mem.eql(u8, side[0], name)) return side;
    }
    return null;
}

/// `y30x-20`: an axis and its degrees, one after the other.
fn turnsOf(text: []const u8) ?vec.Mat3 {
    if (text.len == 0) return null;
    var turn = vec.identity;
    var at: usize = 0;
    while (at < text.len) {
        const axis: usize = switch (text[at]) {
            'x' => 0,
            'y' => 1,
            'z' => 2,
            else => return null,
        };
        const end = std.mem.indexOfAnyPos(u8, text, at + 1, "xyz") orelse text.len;
        for (text[at + 1 .. end]) |c| {
            if (!std.ascii.isDigit(c) and c != '-' and c != '.') return null;
        }
        const angle = std.fmt.parseFloat(f32, text[at + 1 .. end]) catch return null;
        if (!(angle >= -360 and angle <= 360)) return null;
        var degrees: [3]f32 = .{ 0, 0, 0 };
        degrees[axis] = angle;
        turn = vec.product(zdepict.turnFromDegrees(degrees), turn);
        at = end;
    }
    return turn;
}

/// The options that draw each of `views`: all in frames of one size, that
/// of the largest, so that they share one scale, each with its own middle.
pub fn optionsOf(arena: std.mem.Allocator, loaded: *const zdepict.Loaded, options: zdepict.Options, views: []const View) std.mem.Allocator.Error![]zdepict.Options {
    const out = try arena.alloc(zdepict.Options, views.len);
    var size: [2]f32 = .{ 0, 0 };
    for (out, views) |*one, view| {
        one.* = options;
        one.turn = vec.product(view.turn, options.turn);
        const box = zdepict.extent(loaded, one.*);
        for (&size, box.min, box.max) |*most, low, high| most.* = @max(most.*, high - low);
        one.box = box;
    }
    for (out) |*one| {
        const box = &one.box.?;
        for (&box.min, &box.max, size) |*low, *high, most| {
            const middle = 0.5 * (low.* + high.*);
            low.* = middle - 0.5 * most;
            high.* = middle + 0.5 * most;
        }
    }
    return out;
}

/// The columns of a sheet of `count` pictures: about as many as rows, and
/// few places left empty.
pub fn columnsFor(count: usize) usize {
    var least: usize = 1;
    while (least * least < count) least += 1;
    var best = least;
    for (least..@min(least + 3, count + 1)) |columns| {
        if (emptyOf(count, columns) < emptyOf(count, best)) best = columns;
    }
    return best;
}

fn emptyOf(count: usize, columns: usize) usize {
    return (columns - count % columns) % columns;
}

/// Lays `tiles` out in rows of `columns`, each in the middle of its place,
/// on `paper` or, without one, on nothing.
pub fn sheet(gpa: std.mem.Allocator, tiles: []const zdepict.Image, columns: usize, paper: ?zdepict.style.Rgb) std.mem.Allocator.Error!zdepict.Image {
    var wide: usize = 0;
    var high: usize = 0;
    for (tiles) |tile| {
        wide = @max(wide, tile.width);
        high = @max(high, tile.height);
    }
    const rows = (tiles.len + columns - 1) / columns;
    const width = wide * columns;
    const height = high * rows;
    const rgba = try gpa.alloc(u8, width * height * 4);
    const under: [4]u8 = if (paper) |p| .{ p[0], p[1], p[2], 255 } else .{ 0, 0, 0, 0 };
    for (0..width * height) |i| rgba[4 * i ..][0..4].* = under;
    for (tiles, 0..) |tile, i| {
        const left = (i % columns) * wide + (wide - tile.width) / 2;
        const top = (i / columns) * high + (high - tile.height) / 2;
        const row = @as(usize, tile.width) * 4;
        for (0..tile.height) |y| @memcpy(rgba[((top + y) * width + left) * 4 ..][0..row], tile.rgba[y * row ..][0..row]);
    }
    return .{ .width = @intCast(width), .height = @intCast(height), .rgba = rgba, .style = tiles[0].style, .look = tiles[0].look, .scale = tiles[0].scale, .lettering = tiles[0].lettering };
}

fn expectFront(text: []const u8, side: vec.Vec3) !void {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const views = (try parse(arena.allocator(), text)).?;
    const at = vec.apply(views[0].turn, side);
    try std.testing.expectApproxEqAbs(@as(f32, 1), at[2], 1e-3);
}

test "each side is turned to the reader" {
    try expectFront("front", .{ 0, 0, 1 });
    try expectFront("right", .{ 1, 0, 0 });
    try expectFront("left", .{ -1, 0, 0 });
    try expectFront("back", .{ 0, 0, -1 });
    try expectFront("top", .{ 0, 1, 0 });
    try expectFront("bottom", .{ 0, -1, 0 });
    const c: f32 = 1.0 / @sqrt(3.0);
    try expectFront("corner", .{ c, c, c });
    // About y, then about x.
    try expectFront("y-90x0", .{ 1, 0, 0 });
    try expectFront("y-45x35.264", .{ c, c, c });
}

test "a list of views is read, and what is none refused" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const round = (try parse(arena, "8,top")).?;
    try std.testing.expectEqual(@as(usize, 9), round.len);
    try std.testing.expectEqualStrings("y045", round[1].name);
    try std.testing.expectEqualStrings("top", round[8].name);
    try std.testing.expectEqual(@as(usize, 6), (try parse(arena, "six")).?.len);
    for ([_][]const u8{ "", "front,", "side", "1", "73", "front,six", "y", "y30q", "30y", "y400", "ynan", "72,top", "x/../1" }) |bad| try std.testing.expect(!valid(bad));
    try std.testing.expect(valid("72"));
}

test "a sheet has few empty places" {
    for ([_][2]usize{ .{ 1, 1 }, .{ 2, 2 }, .{ 3, 3 }, .{ 4, 2 }, .{ 5, 5 }, .{ 6, 3 }, .{ 7, 4 }, .{ 8, 4 }, .{ 9, 3 }, .{ 10, 5 }, .{ 12, 4 } }) |pair| {
        try std.testing.expectEqual(pair[1], columnsFor(pair[0]));
    }
}

test "pictures are laid out in rows, and the rest is paper" {
    const gpa = std.testing.allocator;
    var one = [_]u8{ 1, 1, 1, 255, 1, 1, 1, 255 };
    var two = [_]u8{ 2, 2, 2, 255, 2, 2, 2, 255 };
    const blank: zdepict.Image = .{ .width = 2, .height = 1, .rgba = &one, .style = .cartoon, .look = .toon };
    var other = blank;
    other.rgba = &two;
    var out = try sheet(gpa, &.{ blank, other, other }, 2, .{ 9, 9, 9 });
    defer out.deinit(gpa);
    try std.testing.expectEqual(@as(u32, 4), out.width);
    try std.testing.expectEqual(@as(u32, 2), out.height);
    var first: [8]u8 = undefined;
    for (&first, 0..) |*c, i| c.* = out.rgba[4 * i];
    try std.testing.expectEqualSlices(u8, &.{ 1, 1, 2, 2, 2, 2, 9, 9 }, &first);
}
