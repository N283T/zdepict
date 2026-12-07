//! Moving pictures: a trajectory played frame by frame, or a still
//! structure turned once around.
//!
//! This is part of the command-line program, not of the library: reading
//! trajectories is ztraj's work (`ztraj-io`), and the library stays free of
//! dependencies.
//!
//! Definitions and edge cases:
//! - The input file gives the atoms and a trajectory (`.xtc`, `.trr`,
//!   `.dcd`, AMBER NetCDF `.nc`) gives their positions, frame after frame.
//!   Atom n of a frame is coordinate row n of the input, so both have to
//!   hold the same atoms in the same order, solvent included.
//! - The input is anything zmolsnap reads (PDB format, mmCIF, BinaryCIF),
//!   or GROMACS `.gro` or AMBER `.prmtop`/`.parm7`, which ztraj reads.
//!   Those two say neither what is a polymer nor where chains end: a
//!   residue with a `CA`, `P` or `C4'` is traced, everything else is drawn
//!   as a hetero group, and chains are cut where consecutive residues are
//!   too far apart to be bonded.
//! - Water and the ions of the bath are left out by name
//!   (`structure.Options.solvent_names`).
//! - Frames are superposed on the first one drawn, over the trace atoms
//!   (`CA`, `P`), so that the molecule holds still while it moves
//!   internally; `align = false` shows the frames as they are stored.
//!   Molecules broken across periodic boundaries are not made whole.
//! - The view, the scale and the secondary structure are those of the
//!   first frame drawn. The scale leaves a tenth of the picture's size
//!   free around that frame; what moves further out is cut off.
//! - Without a trajectory the structure turns once about the picture's
//!   vertical axis in `turn_frames` frames, at the scale that holds the
//!   whole turn.
//! - GIF, MP4 and WebM have no (or no dependable) transparency: frames are
//!   laid on the background colour, white unless given. APNG keeps the
//!   transparent background. MP4 and WebM are encoded by `ffmpeg`, which
//!   has to be on the PATH; GIF and APNG are written here.

const std = @import("std");
const zmolsnap = @import("zmolsnap");
const ztraj = @import("ztraj-io");

const Allocator = std.mem.Allocator;
const structure = zmolsnap.structure;
const vec = zmolsnap.vec;

pub const Kind = enum { gif, apng, mp4, webm, frames };

pub const Request = struct {
    input: []const u8,
    trajectory: ?[]const u8 = null,
    /// The movie file; `null` writes GIF or APNG to standard output.
    output: ?[]const u8 = null,
    /// Where numbered frame images go (`Kind.frames`).
    out_dir: ?std.Io.Dir = null,
    /// What numbered frames are called.
    name: []const u8 = "frame",
    kind: Kind,
    options: zmolsnap.Options,
    frames_per_second: f32 = 20,
    /// First and last frame of the trajectory to draw, counted from 1.
    first: usize = 1,
    last: ?usize = null,
    stride: usize = 1,
    superpose: bool = true,
    turn_frames: usize = 72,
    workers: usize = 1,
};

pub const Report = struct { frames: usize, bytes: usize };

const Trajectory = union(enum) {
    xtc: ztraj.xtc.XtcReader,
    trr: ztraj.trr.TrrReader,
    dcd: ztraj.dcd.DcdReader,
    nc: ztraj.nc.NcReader,

    fn open(io: std.Io, gpa: Allocator, path: []const u8) !Trajectory {
        const ends = std.ascii.endsWithIgnoreCase;
        if (ends(path, ".xtc")) return .{ .xtc = try .open(io, gpa, path) };
        if (ends(path, ".trr")) return .{ .trr = try .open(io, gpa, path) };
        if (ends(path, ".dcd")) return .{ .dcd = try .open(io, gpa, path) };
        if (ends(path, ".nc") or ends(path, ".ncdf") or ends(path, ".netcdf")) return .{ .nc = try .open(io, gpa, path) };
        return error.UnknownTrajectoryFormat;
    }

    fn deinit(self: *Trajectory) void {
        switch (self.*) {
            inline else => |*reader| reader.deinit(),
        }
    }

    fn next(self: *Trajectory) !?*const ztraj.types.Frame {
        return switch (self.*) {
            inline else => |*reader| try reader.next(),
        };
    }
};

/// What the atoms are, apart from where they are.
const Topology = union(enum) {
    /// Text of a file zmolsnap reads itself.
    own: []u8,
    foreign: ztraj.types.Topology,

    fn open(io: std.Io, gpa: Allocator, path: []const u8) !Topology {
        const ends = std.ascii.endsWithIgnoreCase;
        const text = try zmolsnap.input.readFile(gpa, io, path);
        errdefer gpa.free(text);
        if (ends(path, ".gro")) {
            var parsed = try ztraj.gro.parse(gpa, text);
            parsed.frame.deinit();
            gpa.free(text);
            return .{ .foreign = parsed.topology };
        }
        if (ends(path, ".prmtop") or ends(path, ".parm7")) {
            const topology = try ztraj.prmtop.parseTopology(gpa, text);
            gpa.free(text);
            return .{ .foreign = topology };
        }
        return .{ .own = text };
    }

    fn deinit(self: *Topology, gpa: Allocator) void {
        switch (self.*) {
            .own => |text| gpa.free(text),
            .foreign => |*topology| topology.deinit(),
        }
    }

    fn build(self: *const Topology, gpa: Allocator, positions: structure.Positions) !structure.Structure {
        switch (self.*) {
            .own => |text| return structure.read(gpa, text, .{ .positions = positions, .solvent_names = true }),
            .foreign => |*topology| {
                if (topology.atoms.len != positions.x.len) return error.AtomCountMismatch;
                var scratch_arena = std.heap.ArenaAllocator.init(gpa);
                defer scratch_arena.deinit();
                var builder: structure.Builder = .{ .scratch = scratch_arena.allocator(), .pdb_rules = true, .solvent_names = true };
                for (topology.atoms, 0..) |*atom, i| {
                    const residue = &topology.residues[atom.residue_index];
                    const chain = topology.chains[residue.chain_index].name.slice();
                    const name = atom.name.slice();
                    const symbol = atom.element.symbol();
                    try builder.atomRow(.{
                        .pos = .{ positions.x[i], positions.y[i], positions.z[i] },
                        .asym = if (chain.len > 0) chain else "A",
                        .name = name,
                        .comp = residue.name.slice(),
                        .element = structure.elementOf(if (std.mem.eql(u8, symbol, "X")) null else symbol, name),
                        .seq = residue.resid,
                        .residue_key = @as(u64, atom.residue_index) +% 0x9e3779b97f4a7c15,
                    });
                }
                return structure.finish(gpa, &builder, .{});
            },
        }
    }
};

/// One frame to draw and what came of it.
const Shot = struct {
    x: []f32 = &.{},
    y: []f32 = &.{},
    z: []f32 = &.{},
    /// Draw the reference itself instead of building from positions.
    still: bool = false,
    turn: vec.Mat3,
    bytes: []u8 = &.{},
    palette: [][4]u8 = &.{},
    failure: ?anyerror = null,

    fn free(self: *Shot, gpa: Allocator) void {
        gpa.free(self.x);
        gpa.free(self.y);
        gpa.free(self.z);
        gpa.free(self.bytes);
        gpa.free(self.palette);
    }
};

const Studio = struct {
    gpa: Allocator,
    kind: Kind,
    options: zmolsnap.Options,
    topology: ?*const Topology,
    reference: *const zmolsnap.Loaded,
    shots: []Shot = &.{},
    next: std.atomic.Value(usize) = .init(0),

    fn work(self: *Studio) void {
        while (true) {
            const index = self.next.fetchAdd(1, .monotonic);
            if (index >= self.shots.len) return;
            self.one(&self.shots[index]) catch |err| {
                self.shots[index].failure = err;
            };
        }
    }

    fn one(self: *Studio, shot: *Shot) !void {
        const gpa = self.gpa;
        var built: ?zmolsnap.Loaded = null;
        defer if (built) |*loaded| loaded.deinit();
        const loaded: *const zmolsnap.Loaded = if (shot.still) self.reference else blk: {
            const model = try self.topology.?.build(gpa, .{ .x = shot.x, .y = shot.y, .z = shot.z });
            built = try zmolsnap.adopt(gpa, model, self.options, self.reference);
            break :blk &built.?;
        };
        var options = self.options;
        options.turn = shot.turn;

        if (self.kind == .frames) {
            var out: std.Io.Writer.Allocating = .init(gpa);
            defer out.deinit();
            _ = try zmolsnap.write(gpa, loaded, &out.writer, options);
            shot.bytes = try gpa.dupe(u8, out.written());
            return;
        }
        var image = try zmolsnap.rasterize(gpa, loaded, options);
        defer image.deinit(gpa);
        if (self.kind == .apng) {
            shot.bytes = try zmolsnap.png.packFrame(gpa, image.width, image.height, image.rgba);
            return;
        }
        flatten(image.rgba, options.background orelse .{ 255, 255, 255 });
        if (self.kind == .gif) {
            const reduced = try zmolsnap.quantize.reduce(gpa, image.rgba, 256);
            shot.bytes = reduced.indices;
            shot.palette = reduced.palette;
        } else {
            shot.bytes = image.rgba;
            image.rgba = &.{};
        }
    }

    /// Draws every shot, on up to `workers` threads.
    fn develop(self: *Studio, shots: []Shot, workers: usize, threads: []std.Thread) void {
        self.shots = shots;
        self.next.store(0, .monotonic);
        var started: usize = 0;
        for (threads[0..@min(threads.len, @min(workers, shots.len) -| 1)]) |*thread| {
            thread.* = std.Thread.spawn(.{}, work, .{self}) catch break;
            started += 1;
        }
        self.work();
        for (threads[0..started]) |thread| thread.join();
    }
};

/// Lays straight-alpha pixels on a background colour.
fn flatten(rgba: []u8, background: zmolsnap.style.Rgb) void {
    var i: usize = 0;
    while (i + 4 <= rgba.len) : (i += 4) {
        const alpha: u32 = rgba[i + 3];
        if (alpha == 255) continue;
        for (0..3) |k| {
            rgba[i + k] = @intCast((@as(u32, rgba[i + k]) * alpha + @as(u32, background[k]) * (255 - alpha) + 127) / 255);
        }
        rgba[i + 3] = 255;
    }
}

fn product(a: vec.Mat3, b: vec.Mat3) vec.Mat3 {
    var out: vec.Mat3 = undefined;
    for (0..3) |i| {
        for (0..3) |j| out[i][j] = a[i][0] * b[0][j] + a[i][1] * b[1][j] + a[i][2] * b[2][j];
    }
    return out;
}

/// Where finished frames go.
const Sink = struct {
    io: std.Io,
    gpa: Allocator,
    request: *const Request,
    width: u32,
    height: u32,
    out: std.Io.Writer.Allocating,
    gif: ?zmolsnap.gif.Encoder = null,
    apng: ?zmolsnap.png.Animation = null,
    child: ?std.process.Child = null,
    frames: usize = 0,
    bytes: usize = 0,

    fn begin(self: *Sink) !void {
        const request = self.request;
        switch (request.kind) {
            .gif => self.gif = try .begin(&self.out.writer, self.width, self.height, request.frames_per_second),
            .apng => self.apng = .{ .gpa = self.gpa, .width = self.width, .height = self.height },
            .frames => {},
            .mp4, .webm => {
                var size: [32]u8 = undefined;
                var rate: [32]u8 = undefined;
                const codec: []const []const u8 = if (request.kind == .mp4)
                    &.{ "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18", "-movflags", "+faststart" }
                else
                    &.{ "-c:v", "libvpx-vp9", "-pix_fmt", "yuv420p", "-crf", "30", "-b:v", "0" };
                var argv: std.ArrayList([]const u8) = .empty;
                defer argv.deinit(self.gpa);
                try argv.appendSlice(self.gpa, &.{
                    "ffmpeg", "-loglevel",                                                          "error",    "-y",
                    "-f",     "rawvideo",                                                           "-pix_fmt", "rgba",
                    "-s",     try std.fmt.bufPrint(&size, "{d}x{d}", .{ self.width, self.height }), "-r",       try std.fmt.bufPrint(&rate, "{d:.3}", .{request.frames_per_second}),
                    "-i",     "-",
                    // These codecs want even sides.
                                                                                     "-vf",      "pad=ceil(iw/2)*2:ceil(ih/2)*2:color=white",
                });
                try argv.appendSlice(self.gpa, codec);
                try argv.append(self.gpa, request.output.?);
                self.child = try std.process.spawn(self.io, .{ .argv = argv.items, .stdin = .pipe });
            },
        }
    }

    fn add(self: *Sink, shot: *Shot) !void {
        self.frames += 1;
        switch (self.request.kind) {
            .gif => try self.gif.?.frame(shot.bytes, shot.palette),
            .apng => {
                try self.apng.?.addPacked(shot.bytes);
                shot.bytes = &.{};
            },
            .mp4, .webm => try self.child.?.stdin.?.writeStreamingAll(self.io, shot.bytes),
            .frames => {
                var name: [512]u8 = undefined;
                const file_name = try std.fmt.bufPrint(&name, "{s}-{d:0>5}.{s}", .{ self.request.name, self.frames, @tagName(self.request.options.format) });
                try self.request.out_dir.?.writeFile(self.io, .{ .sub_path = file_name, .data = shot.bytes });
                self.bytes += shot.bytes.len;
            },
        }
    }

    fn finish(self: *Sink) !void {
        const request = self.request;
        switch (request.kind) {
            .gif => try self.gif.?.end(),
            .apng => {
                const hundredths: u16 = @intFromFloat(std.math.clamp(@round(request.frames_per_second * 100), 1, 65535));
                try self.apng.?.finish(&self.out.writer, 100, hundredths);
            },
            .frames => return,
            .mp4, .webm => {
                var child = &self.child.?;
                child.stdin.?.close(self.io);
                child.stdin = null;
                const term = try child.wait(self.io);
                self.child = null;
                if (term != .exited or term.exited != 0) return error.FfmpegFailed;
                return;
            },
        }
        const bytes = self.out.written();
        self.bytes = bytes.len;
        if (request.output) |output| {
            try std.Io.Dir.cwd().writeFile(self.io, .{ .sub_path = output, .data = bytes });
        } else {
            try std.Io.File.stdout().writeStreamingAll(self.io, bytes);
        }
    }

    fn deinit(self: *Sink) void {
        if (self.apng) |*animation| animation.deinit();
        if (self.child) |*child| child.kill(self.io);
        self.out.deinit();
    }
};

pub fn run(io: std.Io, gpa: Allocator, request: *const Request) !Report {
    var options = request.options;
    var sink: Sink = .{
        .io = io,
        .gpa = gpa,
        .request = request,
        .width = options.width,
        .height = options.height,
        .out = .init(gpa),
    };
    defer sink.deinit();

    const workers = @max(request.workers, 1);
    const threads = try gpa.alloc(std.Thread, workers - 1);
    defer gpa.free(threads);
    var shots: std.ArrayList(Shot) = .empty;
    defer {
        for (shots.items) |*shot| shot.free(gpa);
        shots.deinit(gpa);
    }
    const batch = workers * 2;

    const path = request.trajectory orelse {
        // A turntable.
        const source = try zmolsnap.input.readFile(gpa, io, request.input);
        defer gpa.free(source);
        var loaded = try zmolsnap.load(gpa, source, options);
        defer loaded.deinit();
        // Fit to everything the turn sweeps through.
        var sweep = zmolsnap.extent(&loaded, options);
        for (1..36) |step| {
            var turned_options = options;
            turned_options.turn = product(zmolsnap.turnFromDegrees(.{ 0, 10 * @as(f32, @floatFromInt(step)), 0 }), request.options.turn);
            const box = zmolsnap.extent(&loaded, turned_options);
            for (0..2) |k| {
                sweep.min[k] = @min(sweep.min[k], box.min[k]);
                sweep.max[k] = @max(sweep.max[k], box.max[k]);
            }
        }
        options.box = sweep;
        var studio: Studio = .{ .gpa = gpa, .kind = request.kind, .options = options, .topology = null, .reference = &loaded };
        try sink.begin();
        const count = @max(request.turn_frames, 1);
        var done: usize = 0;
        while (done < count) {
            const n = @min(batch, count - done);
            for (0..n) |k| {
                const angle = 360.0 * @as(f32, @floatFromInt(done + k)) / @as(f32, @floatFromInt(count));
                try shots.append(gpa, .{ .still = true, .turn = product(zmolsnap.turnFromDegrees(.{ 0, angle, 0 }), request.options.turn) });
            }
            studio.develop(shots.items, workers, threads);
            for (shots.items) |*shot| {
                if (shot.failure) |err| return err;
                try sink.add(shot);
                shot.free(gpa);
            }
            shots.clearRetainingCapacity();
            done += n;
        }
        try sink.finish();
        return .{ .frames = sink.frames, .bytes = sink.bytes };
    };

    var topology = try Topology.open(io, gpa, request.input);
    defer topology.deinit(gpa);
    var trajectory = try Trajectory.open(io, gpa, path);
    defer trajectory.deinit();

    var reference: ?zmolsnap.Loaded = null;
    defer if (reference) |*loaded| loaded.deinit();
    var studio: ?Studio = null;
    // Trace atoms of the reference, and room for a frame's.
    var fixed: []vec.Vec3 = &.{};
    defer gpa.free(fixed);
    var moving: []vec.Vec3 = &.{};
    defer gpa.free(moving);

    var index: usize = 0;
    var ended = false;
    while (!ended) {
        while (shots.items.len < batch) {
            const frame = (try trajectory.next()) orelse {
                ended = true;
                break;
            };
            index += 1;
            if (index < request.first) continue;
            if (request.last) |last| {
                if (index > last) {
                    ended = true;
                    break;
                }
            }
            if ((index - request.first) % @max(request.stride, 1) != 0) continue;

            var shot: Shot = .{ .turn = request.options.turn };
            errdefer shot.free(gpa);
            shot.x = try gpa.dupe(f32, frame.x);
            shot.y = try gpa.dupe(f32, frame.y);
            shot.z = try gpa.dupe(f32, frame.z);
            if (reference == null) {
                const model = try topology.build(gpa, .{ .x = shot.x, .y = shot.y, .z = shot.z });
                reference = try zmolsnap.adopt(gpa, model, options, null);
                // A fixed frame around the first picture, with room to move.
                const box = zmolsnap.extent(&reference.?, options);
                const pad = 0.1 * @max(box.max[0] - box.min[0], box.max[1] - box.min[1]);
                options.box = .{
                    .min = .{ box.min[0] - pad, box.min[1] - pad },
                    .max = .{ box.max[0] + pad, box.max[1] + pad },
                };
                const rows = reference.?.subject.entry.trace_rows;
                if (request.superpose and rows.len >= 3) {
                    fixed = try gpa.alloc(vec.Vec3, rows.len);
                    moving = try gpa.alloc(vec.Vec3, rows.len);
                    for (rows, fixed) |row, *point| point.* = .{ shot.x[row], shot.y[row], shot.z[row] };
                }
                studio = .{ .gpa = gpa, .kind = request.kind, .options = options, .topology = &topology, .reference = &reference.? };
                shot.still = true;
                try sink.begin();
            } else if (fixed.len > 0) {
                if (shot.x.len != frame.x.len or frame.x.len <= std.mem.max(u32, reference.?.subject.entry.trace_rows)) return error.AtomCountMismatch;
                for (reference.?.subject.entry.trace_rows, moving) |row, *point| point.* = .{ shot.x[row], shot.y[row], shot.z[row] };
                const motion = zmolsnap.fit.superpose(fixed, moving);
                for (shot.x, shot.y, shot.z) |*x, *y, *z| {
                    const moved = motion.apply(.{ x.*, y.*, z.* });
                    x.* = moved[0];
                    y.* = moved[1];
                    z.* = moved[2];
                }
            }
            try shots.append(gpa, shot);
        }
        if (shots.items.len == 0) break;
        studio.?.develop(shots.items, workers, threads);
        for (shots.items) |*shot| {
            if (shot.failure) |err| return err;
            try sink.add(shot);
            shot.free(gpa);
        }
        shots.clearRetainingCapacity();
    }
    if (reference == null) return error.NoFrames;
    try sink.finish();
    return .{ .frames = sink.frames, .bytes = sink.bytes };
}
