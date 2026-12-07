//! Reading trajectory files from memory, for the HTML viewer, which has no
//! file system to give ztraj. (The command-line program reads trajectories
//! with ztraj; `movie.zig` has a test that the two agree.)
//!
//! Formats and their edge cases:
//! - GROMACS XTC (magic 1995). Positions are compressed integers at the
//!   file's precision; the decoder is the algorithm of xdrfile's
//!   `xdr3dfcoord` (Lindahl and van der Spoel). Files of more than about
//!   300 million atoms, which use magic 2023, are not read. Nanometres
//!   become angstroms.
//! - GROMACS TRR (magic 1993), single or double precision. Frames without
//!   positions (velocities or forces only) are skipped.
//! - DCD as CHARMM, NAMD and X-PLOR write it, of either byte order, with or
//!   without a unit cell block and a fourth dimension. Files with fixed
//!   atoms, which store them only in the first frame, are refused.
//! - A file that ends inside a frame ends at the frame before.
//
// The XTC decoder follows xdrfile:
// Copyright (c) 2009-2014, Erik Lindahl & David van der Spoel. All rights
// reserved. Redistribution and use in source and binary forms, with or
// without modification, are permitted provided that the following
// conditions are met: 1. Redistributions of source code must retain the
// above copyright notice, this list of conditions and the following
// disclaimer. 2. Redistributions in binary form must reproduce the above
// copyright notice, this list of conditions and the following disclaimer in
// the documentation and/or other materials provided with the distribution.
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS
// IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO,
// THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR
// PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR
// CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
// EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO,
// PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR
// PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
// LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING
// NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
// SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

const std = @import("std");

const Allocator = std.mem.Allocator;

pub const Kind = enum { xtc, trr, dcd };

pub const Error = Allocator.Error || error{ UnknownTrajectoryFormat, BadTrajectory, FixedAtomsNotSupported };

/// Tells the format from the first bytes.
pub fn detect(bytes: []const u8) ?Kind {
    if (bytes.len < 8) return null;
    const magic = std.mem.readInt(u32, bytes[0..4], .big);
    if (magic == 1995) return .xtc;
    if (magic == 1993) return .trr;
    if (std.mem.eql(u8, bytes[4..8], "CORD")) return .dcd;
    return null;
}

pub const Reader = struct {
    gpa: Allocator,
    bytes: []const u8,
    at: usize = 0,
    kind: Kind,
    atoms: usize,
    /// Positions of the frame last read, in angstroms.
    x: []f32,
    y: []f32,
    z: []f32,
    // DCD only.
    dcd_big: bool = false,
    dcd_cell: bool = false,
    dcd_fourth: bool = false,

    /// `bytes` must stay valid while the reader is used.
    pub fn init(gpa: Allocator, bytes: []const u8) Error!Reader {
        const kind = detect(bytes) orelse return error.UnknownTrajectoryFormat;
        var self: Reader = .{ .gpa = gpa, .bytes = bytes, .kind = kind, .atoms = 0, .x = &.{}, .y = &.{}, .z = &.{} };
        switch (kind) {
            .xtc => self.atoms = std.mem.readInt(u32, bytes[4..8], .big),
            .trr => {
                const header = try self.trrHeader();
                self.atoms = header.atoms;
                self.at = 0;
            },
            .dcd => try self.dcdHeader(),
        }
        if (self.atoms == 0 or self.atoms > bytes.len) return error.BadTrajectory;
        self.x = try gpa.alloc(f32, self.atoms);
        errdefer gpa.free(self.x);
        self.y = try gpa.alloc(f32, self.atoms);
        errdefer gpa.free(self.y);
        self.z = try gpa.alloc(f32, self.atoms);
        return self;
    }

    pub fn deinit(self: *Reader) void {
        self.gpa.free(self.x);
        self.gpa.free(self.y);
        self.gpa.free(self.z);
    }

    /// Reads the next frame into `x`, `y` and `z`; false at the end.
    pub fn next(self: *Reader) Error!bool {
        return switch (self.kind) {
            .xtc => self.xtcFrame(),
            .trr => self.trrFrame(),
            .dcd => self.dcdFrame(),
        };
    }

    fn take(self: *Reader, n: usize) ?[]const u8 {
        if (n > self.bytes.len - self.at) return null;
        defer self.at += n;
        return self.bytes[self.at..][0..n];
    }

    fn int(self: *Reader) ?i32 {
        const four = self.take(4) orelse return null;
        return std.mem.readInt(i32, four[0..4], .big);
    }

    fn real(self: *Reader) ?f32 {
        const four = self.take(4) orelse return null;
        return @bitCast(std.mem.readInt(u32, four[0..4], .big));
    }

    // ---- XTC ----

    fn xtcFrame(self: *Reader) Error!bool {
        const magic = self.int() orelse return false;
        if (magic != 1995) return error.BadTrajectory;
        const atoms = self.int() orelse return false;
        if (atoms != self.atoms) return error.BadTrajectory;
        // Step, time and the box.
        _ = self.take(4 + 4 + 36) orelse return false;
        const count = self.int() orelse return false;
        if (count != atoms) return error.BadTrajectory;
        if (self.atoms <= 9) {
            for (0..self.atoms) |i| {
                self.x[i] = 10 * (self.real() orelse return false);
                self.y[i] = 10 * (self.real() orelse return false);
                self.z[i] = 10 * (self.real() orelse return false);
            }
            return true;
        }
        const precision = self.real() orelse return false;
        var minint: [3]i32 = undefined;
        var maxint: [3]i32 = undefined;
        for (&minint) |*value| value.* = self.int() orelse return false;
        for (&maxint) |*value| value.* = self.int() orelse return false;
        var smallidx: usize = @intCast(std.math.clamp(self.int() orelse return false, 0, magicints.len - 1));
        const length: usize = @intCast(@max(self.int() orelse return false, 0));
        const data = self.take((length + 3) / 4 * 4) orelse return false;
        if (!(precision > 0) or smallidx < first_index) return error.BadTrajectory;

        var sizeint: [3]u32 = undefined;
        for (0..3) |k| {
            const span = @as(i64, maxint[k]) - minint[k] + 1;
            if (span <= 0 or span > std.math.maxInt(u32)) return error.BadTrajectory;
            sizeint[k] = @intCast(span);
        }
        var bitsizeint: [3]u6 = .{ 0, 0, 0 };
        var bitsize: u32 = 0;
        if ((sizeint[0] | sizeint[1] | sizeint[2]) > 0xffffff) {
            for (0..3) |k| bitsizeint[k] = sizeOfInt(sizeint[k]);
        } else {
            bitsize = sizeOfInts(sizeint);
        }
        var smaller: i32 = @intCast(magicints[@max(first_index, smallidx - 1)] / 2);
        var smallnum: i32 = @intCast(magicints[smallidx] / 2);
        var sizesmall: [3]u32 = @splat(magicints[smallidx]);
        // To angstroms.
        const unit = 10 / precision;

        var bits: Bits = .{ .data = data[0..@min(length, data.len)] };
        var i: usize = 0;
        var previous: [3]i32 = .{ 0, 0, 0 };
        var run: u32 = 0;
        while (i < self.atoms) {
            var this: [3]i32 = undefined;
            if (bitsize == 0) {
                for (0..3) |k| this[k] = @bitCast(bits.receive(bitsizeint[k]));
            } else {
                this = bits.receiveInts(bitsize, sizeint);
            }
            for (0..3) |k| this[k] +%= minint[k];
            const flag = bits.receive(1);
            var is_smaller: i32 = 0;
            // Without the flag the run length of the atom before holds.
            if (flag == 1) {
                run = bits.receive(5);
                is_smaller = @intCast(run % 3);
                run -= @intCast(is_smaller);
                is_smaller -= 1;
            }
            if (run > 0) {
                if (i + run / 3 + 1 > self.atoms) return error.BadTrajectory;
                previous = this;
                var k: u32 = 0;
                while (k < run) : (k += 3) {
                    this = bits.receiveInts(@intCast(smallidx), sizesmall);
                    for (0..3) |axis| this[axis] +%= previous[axis] -% smallnum;
                    if (k == 0) {
                        // The first two atoms of a run are stored swapped,
                        // which packs water better.
                        std.mem.swap([3]i32, &this, &previous);
                        self.put(i, previous, unit);
                        i += 1;
                    } else {
                        previous = this;
                    }
                    self.put(i, this, unit);
                    i += 1;
                }
            } else {
                self.put(i, this, unit);
                i += 1;
            }
            if (is_smaller < 0) {
                if (smallidx <= first_index) return error.BadTrajectory;
                smallidx -= 1;
                smallnum = smaller;
                smaller = if (smallidx > first_index) @intCast(magicints[smallidx - 1] / 2) else 0;
            } else if (is_smaller > 0) {
                if (smallidx + 1 >= magicints.len) return error.BadTrajectory;
                smallidx += 1;
                smaller = smallnum;
                smallnum = @intCast(magicints[smallidx] / 2);
            }
            sizesmall = @splat(magicints[smallidx]);
            if (sizesmall[0] == 0) return error.BadTrajectory;
        }
        return true;
    }

    fn put(self: *Reader, index: usize, value: [3]i32, unit: f32) void {
        self.x[index] = @as(f32, @floatFromInt(value[0])) * unit;
        self.y[index] = @as(f32, @floatFromInt(value[1])) * unit;
        self.z[index] = @as(f32, @floatFromInt(value[2])) * unit;
    }

    // ---- TRR ----

    const TrrHeader = struct { atoms: usize, double: bool, skip_before: usize, x_size: usize, skip_after: usize };

    fn trrHeader(self: *Reader) Error!TrrHeader {
        const magic = self.int() orelse return error.BadTrajectory;
        if (magic != 1993) return error.BadTrajectory;
        _ = self.int() orelse return error.BadTrajectory;
        const text_len: usize = @intCast(@max(self.int() orelse return error.BadTrajectory, 0));
        _ = self.take((text_len + 3) / 4 * 4) orelse return error.BadTrajectory;
        var sizes: [13]usize = undefined;
        for (&sizes) |*size| size.* = @intCast(@max(self.int() orelse return error.BadTrajectory, 0));
        // ir, e, box, vir, pres, top, sym, x, v, f, natoms, step, nre.
        const atoms = sizes[10];
        const box = sizes[2];
        const x_size = sizes[7];
        if (atoms == 0) return error.BadTrajectory;
        const real_size = if (box != 0) box / 9 else if (x_size != 0) x_size / (atoms * 3) else if (sizes[8] != 0) sizes[8] / (atoms * 3) else sizes[9] / (atoms * 3);
        if (real_size != 4 and real_size != 8) return error.BadTrajectory;
        // Time and lambda follow in the file's precision.
        _ = self.take(2 * real_size) orelse return error.BadTrajectory;
        return .{
            .atoms = atoms,
            .double = real_size == 8,
            .skip_before = sizes[0] + sizes[1] + box + sizes[3] + sizes[4] + sizes[5] + sizes[6],
            .x_size = x_size,
            .skip_after = sizes[8] + sizes[9],
        };
    }

    fn trrFrame(self: *Reader) Error!bool {
        while (true) {
            if (self.bytes.len - self.at < 8) return false;
            const header = self.trrHeader() catch return false;
            if (header.atoms != self.atoms) return error.BadTrajectory;
            _ = self.take(header.skip_before) orelse return false;
            const body = self.take(header.x_size) orelse return false;
            _ = self.take(header.skip_after) orelse return false;
            if (header.x_size == 0) continue;
            const width: usize = if (header.double) 8 else 4;
            if (body.len != self.atoms * 3 * width) return error.BadTrajectory;
            const arrays = [3][]f32{ self.x, self.y, self.z };
            for (0..self.atoms) |i| {
                for (arrays, 0..) |array, k| {
                    const field = body[(i * 3 + k) * width ..];
                    const nm: f64 = if (header.double)
                        @bitCast(std.mem.readInt(u64, field[0..8], .big))
                    else
                        @as(f32, @bitCast(std.mem.readInt(u32, field[0..4], .big)));
                    array[i] = @floatCast(nm * 10);
                }
            }
            return true;
        }
    }

    // ---- DCD ----

    fn dcdInt(self: *Reader, four: []const u8) u32 {
        return std.mem.readInt(u32, four[0..4], if (self.dcd_big) .big else .little);
    }

    /// One Fortran record: its length, its bytes, its length again.
    fn record(self: *Reader) ?[]const u8 {
        const head = self.take(4) orelse return null;
        const length = self.dcdInt(head);
        const body = self.take(length) orelse return null;
        const tail = self.take(4) orelse return null;
        if (self.dcdInt(tail) != length) return null;
        return body;
    }

    fn dcdHeader(self: *Reader) Error!void {
        if (std.mem.readInt(u32, self.bytes[0..4], .little) == 84) {
            self.dcd_big = false;
        } else if (std.mem.readInt(u32, self.bytes[0..4], .big) == 84) {
            self.dcd_big = true;
        } else return error.BadTrajectory;
        const header = self.record() orelse return error.BadTrajectory;
        if (header.len != 84) return error.BadTrajectory;
        if (self.dcdInt(header[36..40]) != 0) return error.FixedAtomsNotSupported;
        if (self.dcdInt(header[80..84]) != 0) {
            self.dcd_cell = self.dcdInt(header[44..48]) != 0;
            self.dcd_fourth = self.dcdInt(header[48..52]) != 0;
        }
        _ = self.record() orelse return error.BadTrajectory; // titles
        const count = self.record() orelse return error.BadTrajectory;
        if (count.len != 4) return error.BadTrajectory;
        self.atoms = self.dcdInt(count);
    }

    fn dcdFrame(self: *Reader) Error!bool {
        if (self.dcd_cell) _ = self.record() orelse return false;
        for ([3][]f32{ self.x, self.y, self.z }) |array| {
            const body = self.record() orelse return false;
            if (body.len != self.atoms * 4) return error.BadTrajectory;
            for (array, 0..) |*value, i| value.* = @bitCast(self.dcdInt(body[i * 4 ..]));
        }
        if (self.dcd_fourth) _ = self.record() orelse return false;
        return true;
    }
};

const first_index = 9;
const magicints = [_]u32{
    0,        0,        0,        0,       0,       0,       0,       0,       0,       8,
    10,       12,       16,       20,      25,      32,      40,      50,      64,      80,
    101,      128,      161,      203,     256,     322,     406,     512,     645,     812,
    1024,     1290,     1625,     2048,    2580,    3250,    4096,    5060,    6501,    8192,
    10321,    13003,    16384,    20642,   26007,   32768,   41285,   52015,   65536,   82570,
    104031,   131072,   165140,   208063,  262144,  330280,  416127,  524287,  660561,  832255,
    1048576,  1321122,  1664510,  2097152, 2642245, 3329021, 4194304, 5284491, 6658042, 8388607,
    10568983, 13316085, 16777216,
};

fn sizeOfInt(size: u32) u6 {
    var num: u64 = 1;
    var bits: u6 = 0;
    while (size >= num and bits < 32) {
        bits += 1;
        num <<= 1;
    }
    return bits;
}

/// Bits needed for three numbers below `sizes`, packed as one number.
fn sizeOfInts(sizes: [3]u32) u32 {
    var bytes: [32]u32 = undefined;
    var count: usize = 1;
    bytes[0] = 1;
    for (sizes) |size| {
        var carry: u64 = 0;
        var at: usize = 0;
        while (at < count) : (at += 1) {
            carry += @as(u64, bytes[at]) * size;
            bytes[at] = @intCast(carry & 0xff);
            carry >>= 8;
        }
        while (carry != 0) {
            bytes[at] = @intCast(carry & 0xff);
            at += 1;
            carry >>= 8;
        }
        count = at;
    }
    var num: u32 = 1;
    var bits: u32 = 0;
    count -= 1;
    while (bytes[count] >= num) {
        bits += 1;
        num *= 2;
    }
    return bits + @as(u32, @intCast(count)) * 8;
}

/// Reads bits from the most significant end; past the data it reads zeros.
const Bits = struct {
    data: []const u8,
    at: usize = 0,
    acc: u64 = 0,
    held: u6 = 0,

    fn receive(self: *Bits, count: u6) u32 {
        if (count == 0) return 0;
        while (self.held < count) {
            const byte: u64 = if (self.at < self.data.len) self.data[self.at] else 0;
            self.at += 1;
            self.acc = (self.acc << 8) | byte;
            self.held += 8;
        }
        self.held -= count;
        const mask = (@as(u64, 1) << count) - 1;
        return @intCast((self.acc >> self.held) & mask);
    }

    /// Unpacks three numbers below `sizes` from one number of `bit_count`
    /// bits.
    fn receiveInts(self: *Bits, bit_count: u32, sizes: [3]u32) [3]i32 {
        var bytes: [32]u32 = @splat(0);
        var count: usize = 0;
        var left = bit_count;
        while (left > 8) : (left -= 8) {
            bytes[count] = self.receive(8);
            count += 1;
        }
        if (left > 0) {
            bytes[count] = self.receive(@intCast(left));
            count += 1;
        }
        var out: [3]i32 = undefined;
        var i: usize = 2;
        while (i > 0) : (i -= 1) {
            var num: u64 = 0;
            var j = count;
            while (j > 0) {
                j -= 1;
                num = (num << 8) | bytes[j];
                const quotient = num / sizes[i];
                bytes[j] = @intCast(quotient);
                num -= quotient * sizes[i];
            }
            out[i] = @intCast(num);
        }
        out[0] = @bitCast(bytes[0] | (bytes[1] << 8) | (bytes[2] << 16) | (bytes[3] << 24));
        return out;
    }
};

test "a TRR frame and a DCD frame are read from memory" {
    const gpa = std.testing.allocator;
    var trr: std.Io.Writer.Allocating = .init(gpa);
    defer trr.deinit();
    {
        const w = &trr.writer;
        try w.writeInt(i32, 1993, .big);
        try w.writeInt(i32, 13, .big);
        try w.writeInt(i32, 12, .big);
        try w.writeAll("GMX_trn_file");
        for ([13]i32{ 0, 0, 36, 0, 0, 0, 0, 24, 0, 0, 2, 7, 0 }) |value| try w.writeInt(i32, value, .big);
        for (0..2 + 9) |_| try w.writeInt(u32, @bitCast(@as(f32, 0)), .big);
        for ([6]f32{ 0.1, 0.2, 0.3, 1.0, 2.0, 3.0 }) |value| try w.writeInt(u32, @bitCast(value), .big);
    }
    var reader = try Reader.init(gpa, trr.written());
    defer reader.deinit();
    try std.testing.expectEqual(@as(usize, 2), reader.atoms);
    try std.testing.expect(try reader.next());
    try std.testing.expectApproxEqAbs(@as(f32, 2), reader.y[0], 1e-5);
    try std.testing.expectApproxEqAbs(@as(f32, 30), reader.z[1], 1e-4);
    try std.testing.expect(!try reader.next());

    var dcd: std.Io.Writer.Allocating = .init(gpa);
    defer dcd.deinit();
    {
        const w = &dcd.writer;
        var header: [84]u8 = @splat(0);
        header[0..4].* = "CORD".*;
        try w.writeInt(u32, 84, .little);
        try w.writeAll(&header);
        try w.writeInt(u32, 84, .little);
        try w.writeInt(u32, 4, .little);
        try w.writeInt(u32, 0, .little);
        try w.writeInt(u32, 4, .little);
        try w.writeInt(u32, 4, .little);
        try w.writeInt(u32, 2, .little);
        try w.writeInt(u32, 4, .little);
        for ([3][2]f32{ .{ 1, 2 }, .{ 3, 4 }, .{ 5, 6 } }) |axis| {
            try w.writeInt(u32, 8, .little);
            for (axis) |value| try w.writeInt(u32, @bitCast(value), .little);
            try w.writeInt(u32, 8, .little);
        }
    }
    var second = try Reader.init(gpa, dcd.written());
    defer second.deinit();
    try std.testing.expectEqual(Kind.dcd, second.kind);
    try std.testing.expect(try second.next());
    try std.testing.expectEqual(@as(f32, 4), second.y[1]);
    try std.testing.expectEqual(@as(f32, 5), second.z[0]);
    try std.testing.expect(!try second.next());
}

test "three numbers are packed into as many bits as their ranges need" {
    try std.testing.expectEqual(@as(u6, 4), sizeOfInt(8));
    // 10 * 10 * 10 = 1000 values fit 10 bits.
    try std.testing.expectEqual(@as(u32, 10), sizeOfInts(.{ 10, 10, 10 }));
    // The packed number comes low byte first: 999 is 0xe7, then 0b11.
    var bits: Bits = .{ .data = &.{ 0xe7, 0b11000000 } };
    try std.testing.expectEqual([3]i32{ 9, 9, 9 }, bits.receiveInts(10, .{ 10, 10, 10 }));
}
