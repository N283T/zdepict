//! Where the program's output and messages go: standard output and
//! standard error, or, when the shared library (`capi.zig`) runs the
//! program, into memory that it hands back to its caller.

const std = @import("std");

/// What one run of the shared library writes, in place of standard output
/// and standard error.
pub const Capture = struct {
    out: *std.Io.Writer,
    err: *std.Io.Writer,
    /// Messages may come from several threads at once (`--out-dir`).
    mutex: std.Io.Mutex = .init,
};

/// Set while the shared library runs the program; `null` otherwise.
pub var capture: ?*Capture = null;

/// Writes `bytes` to standard output, or to the capture.
pub fn out(io: std.Io, bytes: []const u8) !void {
    if (capture) |c| {
        c.mutex.lockUncancelable(io);
        defer c.mutex.unlock(io);
        return c.out.writeAll(bytes) catch error.OutOfMemory;
    }
    try std.Io.File.stdout().writeStreamingAll(io, bytes);
}

/// Writes `bytes`, a message ending with a line break, to standard error,
/// or to the capture.
pub fn err(io: std.Io, bytes: []const u8) void {
    if (capture) |c| {
        c.mutex.lockUncancelable(io);
        defer c.mutex.unlock(io);
        c.err.writeAll(bytes) catch {};
        return;
    }
    std.Io.File.stderr().writeStreamingAll(io, bytes) catch {};
}

/// Whether standard output is a terminal: never while it is captured.
pub fn isTty(io: std.Io) bool {
    if (capture != null) return false;
    return std.Io.File.stdout().isTty(io) catch false;
}
