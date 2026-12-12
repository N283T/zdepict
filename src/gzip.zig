//! A step of the build: writes a file's bytes gzipped. The viewer's
//! WebAssembly goes into every page that way (`build.zig`, `html.zig`).

const std = @import("std");

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    if (args.len != 3) return error.Usage;
    const cwd = std.Io.Dir.cwd();
    const bytes = try cwd.readFileAlloc(init.io, args[1], arena, .limited(1 << 28));
    var zipped: std.Io.Writer.Allocating = try .initCapacity(arena, 1 << 16);
    const window = try arena.alloc(u8, std.compress.flate.max_window_len);
    var compress = try std.compress.flate.Compress.init(&zipped.writer, window, .gzip, .best);
    try compress.writer.writeAll(bytes);
    try compress.finish();
    try cwd.writeFile(init.io, .{ .sub_path = args[2], .data = zipped.written() });
}
