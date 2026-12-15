//! An entry of the PDB fetched by its ID, for `zdepict show 4hhb`: the
//! PDBx/mmCIF file, gzipped, from RCSB's file server.

const std = @import("std");

const Allocator = std.mem.Allocator;

/// Whether `text` is a PDB ID, such as 4hhb: a digit from 1 to 9 and three
/// letters or digits.
pub fn isPdbId(text: []const u8) bool {
    if (text.len != 4 or text[0] < '1' or text[0] > '9') return false;
    for (text[1..]) |c| {
        if (!std.ascii.isAlphanumeric(c)) return false;
    }
    return true;
}

/// Where an entry's file is.
pub fn urlOf(buffer: *[64]u8, id: []const u8) []const u8 {
    var upper: [4]u8 = undefined;
    _ = std.ascii.upperString(&upper, id[0..4]);
    return std.fmt.bufPrint(buffer, "https://files.rcsb.org/download/{s}.cif.gz", .{&upper}) catch unreachable;
}

pub const Error = error{ NotFound, Refused } || Allocator.Error || std.http.Client.FetchError;

/// The bytes of the entry `id`'s file, gzipped; the caller owns them.
pub fn entry(gpa: Allocator, io: std.Io, id: []const u8) Error![]u8 {
    var client: std.http.Client = .{ .allocator = gpa, .io = io };
    defer client.deinit();
    var body: std.Io.Writer.Allocating = .init(gpa);
    defer body.deinit();
    var buffer: [64]u8 = undefined;
    const result = try client.fetch(.{
        .location = .{ .url = urlOf(&buffer, id) },
        .response_writer = &body.writer,
        // The file is gzipped as it is; it is not to be unpacked twice.
        .headers = .{ .accept_encoding = .{ .override = "identity" } },
    });
    switch (result.status) {
        .ok => {},
        .not_found => return error.NotFound,
        else => return error.Refused,
    }
    return body.toOwnedSlice();
}

test "PDB IDs and their files" {
    try std.testing.expect(isPdbId("4hhb"));
    try std.testing.expect(isPdbId("1CRN"));
    try std.testing.expect(!isPdbId("0abc"));
    try std.testing.expect(!isPdbId("4hhb.cif"));
    try std.testing.expect(!isPdbId("4h-b"));
    var buffer: [64]u8 = undefined;
    try std.testing.expectEqualStrings("https://files.rcsb.org/download/4HHB.cif.gz", urlOf(&buffer, "4hhb"));
}
