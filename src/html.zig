//! The self-contained HTML viewer: one file holding the page, the
//! WebAssembly build of zdepict and, optionally, a structure to show.

const std = @import("std");
const style = @import("zdepict").style;

const template = @embedFile("viewer/viewer.html");
const wasm = @embedFile("viewer.wasm");

pub const Initial = struct {
    /// Name shown for the embedded file.
    name: []const u8 = "",
    style: []const u8 = "",
    look: []const u8 = "",
    color: []const u8 = "",
    palette: []const u8 = "",
    ligands: []const u8 = "",
    links: []const u8 = "",
    helix: []const u8 = "",
    nucleic: []const u8 = "",
    chain_ids: []const u8 = "",
    /// A; 0 for no pocket.
    pocket: f32 = 0,
    sticks: []const u8 = "",
    /// The look's own when `null`.
    outline: ?f32 = null,
    fog: f32 = 0.30,
    shade: f32 = 1,
    tint: f32 = 0.45,
    detail: f32 = 1,
    contrast: f32 = 1,
    gloss: f32 = 1,
    paints: []const style.Paint = &.{},
    /// Frames per second of an embedded trajectory.
    fps: f32 = 20,
    assembly: []const u8 = "",
    component: []const u8 = "",
    chain_colors: []const style.ChainColor = &.{},
    chain_styles: []const style.ChainStyle = &.{},
    /// 0xRRGGBB.
    ligand_carbon: ?u32 = null,
};

fn base64(w: *std.Io.Writer, bytes: []const u8) std.Io.Writer.Error!void {
    const encoder = std.base64.standard.Encoder;
    var rest = bytes;
    var buffer: [4096]u8 = undefined;
    while (rest.len > 0) {
        const n = @min(rest.len, 3 * 1024);
        try w.writeAll(encoder.encode(&buffer, rest[0..n]));
        rest = rest[n..];
    }
}

/// Writes the viewer. `data` is the bytes of a structure file exactly as
/// they are on disk (the viewer decompresses them itself), or empty for a
/// viewer that waits for a file to be dropped on it. `frames` is a
/// trajectory of that structure as `movie.pack` makes it, or empty.
pub fn write(w: *std.Io.Writer, data: []const u8, frames: []const u8, initial: Initial) std.Io.Writer.Error!void {
    var rest: []const u8 = template;
    const marks = [_][]const u8{ "/*WASM*/", "/*DATA*/", "/*FRAMES*/", "/*INITIAL*/{}" };
    for (marks, 0..) |mark, index| {
        const at = std.mem.indexOf(u8, rest, mark) orelse unreachable;
        try w.writeAll(rest[0..at]);
        switch (index) {
            0 => try base64(w, wasm),
            1 => try base64(w, data),
            2 => try base64(w, frames),
            else => {
                // Inside a script a `<` can open a comment or close the
                // element, whatever JSON makes of it.
                var buffer: [8192]u8 = undefined;
                var json: std.Io.Writer = .fixed(&buffer);
                try std.json.Stringify.value(initial, .{}, &json);
                for (json.buffered()) |c| {
                    if (c == '<') try w.writeAll("\\u003c") else try w.writeByte(c);
                }
            },
        }
        rest = rest[at + mark.len ..];
    }
    try w.writeAll(rest);
}
