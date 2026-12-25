//! The list of `--cameras`: one view of a structure on each line, as
//! `--camera` takes it.

const std = @import("std");
const zdepict = @import("zdepict");

pub const Shot = struct {
    camera: zdepict.Camera,
    /// The width and height of this picture, where the line gives them.
    size: ?[2]u32 = null,
};

/// The most cameras of one list.
pub const most = 1_000_000;

/// The numbers a camera is given by.
pub const Reading = union(enum) {
    shot: Shot,
    /// This many are given.
    count: usize,
    /// They are no numbers (`null`), or no rotation or out of range: what is
    /// wrong, for a message.
    bad: ?[]const u8,
};

/// Reads `text`, 13 numbers parted by commas or blanks, or with `sized` 15:
/// the width and the height after them.
pub fn read(text: []const u8, sized: bool) Reading {
    var numbers: [15]f32 = undefined;
    var count: usize = 0;
    var bad = false;
    // A comma parts two numbers whatever is round it, so that one left out
    // is not passed over.
    var fields = std.mem.splitScalar(u8, text, ',');
    while (fields.next()) |field| {
        var words = std.mem.tokenizeAny(u8, field, " \t\r");
        var any = false;
        while (words.next()) |word| {
            any = true;
            if (count < numbers.len) numbers[count] = std.fmt.parseFloat(f32, word) catch blk: {
                bad = true;
                break :blk 0;
            };
            count += 1;
        }
        if (!any) {
            bad = true;
            count += 1;
        }
    }
    if (count != 13 and !(sized and count == 15)) return .{ .count = count };
    if (bad) return .{ .bad = null };
    const camera = switch (zdepict.Camera.check(numbers[0..13].*)) {
        .camera => |camera| camera,
        .fault => |fault| return .{ .bad = switch (fault) {
            .number => "each has to be finite, and the 13th, the pixels per Angstrom, above 0",
            .flat => "the first nine are no rotation: its three rows have to stand square to one another, and one has no length or lies in the plane of the others",
            .mirror => "the first nine are a mirror image and no rotation: the rows are left-handed, and the third has to be the first cross the second. Turn the signs of the third row round (--mirror flips a finished picture)",
        } },
    };
    if (camera.scale > 1000) return .{ .bad = "the 13th number, the pixels per Angstrom, is at most 1000" };
    var out: Shot = .{ .camera = camera };
    if (count == 15) {
        for (numbers[13..15]) |side| if (!(side >= 1 and side <= 8192 and side == @floor(side))) return .{ .bad = "the width and the height are whole numbers from 1 to 8192" };
        out.size = .{ @intFromFloat(numbers[13]), @intFromFloat(numbers[14]) };
    }
    return .{ .shot = out };
}

/// What could not be read of a list: the line, from 1, and why.
pub const Fault = struct { line: usize, why: Reading };

/// Reads a list, past its blank lines and those that start with `#`. Where
/// one is no camera, `fault` says which and `null` is returned.
pub fn parse(gpa: std.mem.Allocator, text: []const u8, fault: *Fault) std.mem.Allocator.Error!?[]Shot {
    var out: std.ArrayList(Shot) = .empty;
    errdefer out.deinit(gpa);
    var lines = std.mem.splitScalar(u8, text, '\n');
    var number: usize = 0;
    while (lines.next()) |given| {
        number += 1;
        const line = std.mem.trim(u8, given, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        const why = read(line, true);
        if (why == .shot and out.items.len < most) {
            try out.append(gpa, why.shot);
            continue;
        }
        fault.* = .{ .line = number, .why = why };
        out.deinit(gpa);
        return null;
    }
    return try out.toOwnedSlice(gpa);
}

test "a list of cameras is read line by line, and a bad line is named" {
    const gpa = std.testing.allocator;
    var fault: Fault = undefined;
    const shots = (try parse(gpa,
        \\# a comment, and a blank line
        \\
        \\1,0,0, 0,1,0, 0,0,1, 10,5,20, 8
        \\1 0 0  0 1 0  0 0 1  10 5 20  4.5  640 480
        \\
    , &fault)).?;
    defer gpa.free(shots);
    try std.testing.expectEqual(@as(usize, 2), shots.len);
    try std.testing.expectEqual([3]f32{ 10, 5, 20 }, shots[0].camera.center);
    try std.testing.expectEqual(@as(?[2]u32, null), shots[0].size);
    try std.testing.expectEqual(@as(f32, 4.5), shots[1].camera.scale);
    try std.testing.expectEqual([2]u32{ 640, 480 }, shots[1].size.?);
    try std.testing.expectEqual(@as(?[]Shot, null), try parse(gpa, "1,0,0,0,1,0,0,0,1,10,5,20,8\n\n1,0,0,0,1,0,0,0,1,10,5,20\n", &fault));
    try std.testing.expectEqual(@as(usize, 3), fault.line);
    try std.testing.expectEqual(@as(usize, 12), fault.why.count);
    // A mirror image, a number left out, and half a pixel.
    for ([_][]const u8{ "1,0,0,0,1,0,0,0,-1,1,1,1,8", "1,0,0,0,1,0,,0,1,1,1,1,8", "1,0,0,0,1,0,0,0,1,1,1,1,8,640.5,480" }) |line| {
        try std.testing.expect(read(line, true) == .bad);
    }
    // What is wrong is said, blanks or commas between them.
    try std.testing.expect(std.mem.indexOf(u8, read("1 0 0 0 1 0 0 0 -1 1 1 1 8", true).bad.?, "mirror image") != null);
    try std.testing.expectEqual(@as(usize, 15), read("1,0,0,0,1,0,0,0,1,1,1,1,8,640,480", false).count);
}
