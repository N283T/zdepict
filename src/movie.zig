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
//! - The input is anything zdepict reads (PDB format, mmCIF, BinaryCIF),
//!   or GROMACS `.gro` or AMBER `.prmtop`/`.parm7`, which ztraj reads.
//!   Those two say neither what is a polymer nor where chains end: a
//!   residue with a `CA`, `P` or `C4'` is traced, everything else is drawn
//!   as a hetero group, and chains are cut where consecutive residues are
//!   too far apart to be bonded.
//! - Water and the ions of the bath are left out by name
//!   (`structure.Options.solvent_names`).
//! - Frames are superposed on the first one drawn, over the trace atoms
//!   (`CA`, `P`), so that the molecule holds still while it moves
//!   internally.
//! - Molecules that the periodic box has cut are made whole first, and
//!   laid side by side (`periodic.zig`), where the trajectory has a box;
//!   `Request.whole = false` leaves them.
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
//! - A spin (`Kind.spin`) is a turntable for a web page: its frames as
//!   WebP images with their transparency, encoded by `ffmpeg`, the
//!   `<zdepict-spin>` element that plays them (`spin/zdepict-spin.js`)
//!   and a page that shows how to put it on one. It turns a still
//!   structure only. A frame is named after its angle in degrees: one
//!   every `360 / turn_frames` degrees, and one every degree within
//!   `spin_fine` of the first view, where the element rocks and looks
//!   toward the pointer and a step would show (`spinAngles`).
//! - A vector spin (`Kind.@"spin-svg"`) is the same element without
//!   frames: it is given the shapes an SVG is painted from
//!   (`shapes.zig`) and paints them itself, sharp at any size and angle.
//! - A solid spin (`Kind.@"spin-3d"`) is given the geometry of the picture
//!   instead (`meshfile.zig`), and draws it with WebGL as the HTML viewer
//!   draws its moving view (`viewer/gl.js`), in every look but two.

const std = @import("std");
const zdepict = @import("zdepict");
const ztraj = @import("zbiokit_traj");
const console = @import("console.zig");
const cameras = @import("cameras.zig");

const Allocator = std.mem.Allocator;
const structure = zdepict.structure;
const vec = zdepict.vec;

pub const Kind = enum {
    gif,
    apng,
    mp4,
    webm,
    spin,
    @"spin-svg",
    @"spin-3d",
    frames,

    /// Whether it is a folder for a web page.
    pub fn isSpin(self: Kind) bool {
        return self == .spin or self.isShaped();
    }

    /// Whether it is a spin whose page draws it, not one of frames.
    pub fn isShaped(self: Kind) bool {
        return self == .@"spin-svg" or self == .@"spin-3d";
    }
};

/// The player of every spin.
pub const spin_script = @embedFile("spin/zdepict-spin.js");
/// What it loads to draw a solid spin: the viewer's painter, and what reads
/// a mesh file and hands it to that.
pub const solid_script = "// Draws the 3D spins of zdepict-spin.js, which loads it from beside itself.\n// Written by zdepict; MIT licensed like it.\n" ++
    @embedFile("viewer/gl.js") ++ @embedFile("spin/solid.js");

/// The angles of a spin's frames, ascending: every `step` degrees, and
/// every degree within `fine` of 0.
pub fn spinAngles(step: u32, fine: u32, out: *[360]u16) []u16 {
    var n: usize = 0;
    for (0..360) |d| {
        if (d % @max(step, 1) == 0 or @min(d, 360 - d) <= fine) {
            out[n] = @intCast(d);
            n += 1;
        }
    }
    return out[0..n];
}

pub const Request = struct {
    input: []const u8,
    /// The text of what turns together with the input.
    others: []const []const u8 = &.{},
    trajectory: ?[]const u8 = null,
    /// Play the models of the input (an NMR ensemble) as the trajectory.
    models: bool = false,
    /// The movie file; `null` writes GIF or APNG to standard output.
    output: ?[]const u8 = null,
    /// Where numbered frame images and spins go.
    out_dir: ?std.Io.Dir = null,
    /// The path of `out_dir`, for `ffmpeg` (`Kind.spin`).
    out_path: ?[]const u8 = null,
    /// What numbered frames are called.
    name: []const u8 = "frame",
    kind: Kind,
    options: zdepict.Options,
    frames_per_second: f32 = 20,
    /// First and last frame of the trajectory to draw, counted from 1.
    first: usize = 1,
    last: ?usize = null,
    stride: usize = 1,
    superpose: bool = true,
    /// Put together what the periodic box has cut.
    whole: bool = true,
    /// Frames each picture is averaged over, itself in the middle (an even
    /// number counts as the next odd one); 1 for none. Takes the jitter out of a simulation.
    smooth: usize = 1,
    turn_frames: usize = 72,
    /// In place of a turn: a frame of the still structure for each.
    cameras: []const cameras.Shot = &.{},
    /// Whether numbered frames have their depth and their normals beside
    /// them.
    relief: [2]bool = .{ false, false },
    /// Degrees to either side of the first view drawn at every degree
    /// (`Kind.spin`).
    spin_fine: u32 = 45,
    workers: usize = 1,
};

pub const Report = struct {
    frames: usize,
    bytes: usize,
    /// Which of `Request.others` were to be laid over the input and have
    /// nothing like it.
    apart: std.StaticBitSet(zdepict.models.max_models) = .empty,
    /// Nothing is drawn in any frame.
    empty: bool = false,
    /// How the structures were bent, as `Loaded.bends`.
    bends: [zdepict.models.max_models]?zdepict.bend.Report = @splat(null),

    /// What there is to tell of how `loaded` was put together.
    fn tell(self: *Report, loaded: *const zdepict.Loaded) void {
        for (loaded.fits, 0..) |fit, i| {
            if (fit == null) self.apart.set(i);
        }
        @memcpy(self.bends[0..loaded.bends.len], loaded.bends);
    }
};

const Trajectory = union(enum) {
    xtc: ztraj.xtc.XtcReader,
    trr: ztraj.trr.TrrReader,
    dcd: ztraj.dcd.DcdReader,
    nc: ztraj.nc.NcReader,
    /// The models of the structure file itself.
    models: Models,

    const Models = struct {
        gpa: Allocator,
        all: structure.Ensemble,
        at: usize = 0,

        fn deinit(self: *Models) void {
            self.all.deinit(self.gpa);
        }
    };

    /// The trajectory the request names, or the models of its input.
    fn of(io: std.Io, gpa: Allocator, request: *const Request) !Trajectory {
        if (request.trajectory) |path| return open(io, gpa, path);
        const text = try zdepict.input.readFile(gpa, io, request.input);
        defer gpa.free(text);
        var all = try structure.ensemble(gpa, text);
        if (all.count < 2) {
            all.deinit(gpa);
            return error.OneModel;
        }
        return .{ .models = .{ .gpa = gpa, .all = all } };
    }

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

    /// Passes a frame over without reading its atoms; false at the end.
    /// An XTC frame says how many bytes it is, so a frame that is not
    /// drawn costs a seek, not the unpacking of every atom.
    fn skip(self: *Trajectory) !bool {
        switch (self.*) {
            .xtc => |*reader| return reader.skip(),
            else => return (try self.next()) != null,
        }
    }

    /// The next frame, which is the reader's until the one after.
    fn next(self: *Trajectory) !?Snapshot {
        switch (self.*) {
            .models => |*models| {
                if (models.at >= models.all.count) return null;
                defer models.at += 1;
                const from = models.at * models.all.rows;
                return .{ .x = models.all.x[from..][0..models.all.rows], .y = models.all.y[from..][0..models.all.rows], .z = models.all.z[from..][0..models.all.rows] };
            },
            inline else => |*reader| {
                const frame = (try reader.next()) orelse return null;
                return .{ .x = frame.x, .y = frame.y, .z = frame.z, .box = frame.box_vectors };
            },
        }
    }
};

const Snapshot = struct {
    x: []f32,
    y: []f32,
    z: []f32,
    box: ?zdepict.periodic.Box = null,

    fn positions(self: *const Snapshot) structure.Positions {
        return .{ .x = self.x, .y = self.y, .z = self.z };
    }
};

/// Puts the frames that are drawn together, one after another.
const Mender = struct {
    gpa: Allocator,
    on: bool,
    whole: ?zdepict.periodic.Whole = null,
    started: bool = false,

    fn deinit(self: *Mender) void {
        if (self.whole) |*whole| whole.deinit();
    }

    /// Changes `frame` in place.
    fn mend(self: *Mender, topology: *const Topology, frame: *const Snapshot) !void {
        if (!self.on) return;
        if (!self.started) {
            self.started = true;
            if (frame.box == null) return;
            // What is bonded is found in the frame as it is stored.
            var model = try topology.build(self.gpa, frame.positions());
            defer model.deinit();
            self.whole = try .init(self.gpa, &model, frame.box);
        }
        if (self.whole) |*whole| try whole.apply(frame.x, frame.y, frame.z, frame.box);
    }
};

/// What the atoms are, apart from where they are.
const Topology = union(enum) {
    /// Text of a file zdepict reads itself.
    own: []u8,
    foreign: ztraj.types.Topology,

    fn open(io: std.Io, gpa: Allocator, path: []const u8) !Topology {
        const ends = std.ascii.endsWithIgnoreCase;
        const text = try zdepict.input.readFile(gpa, io, path);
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

/// Whether `path` is a file only ztraj reads.
pub fn isForeign(path: []const u8) bool {
    const ends = std.ascii.endsWithIgnoreCase;
    return ends(path, ".gro") or ends(path, ".prmtop") or ends(path, ".parm7");
}

/// Reads a GROMACS `.gro` file as a still structure.
pub fn loadStill(io: std.Io, gpa: Allocator, path: []const u8, options: zdepict.Options) !zdepict.Loaded {
    if (!std.ascii.endsWithIgnoreCase(path, ".gro")) return error.NoCoordinates;
    const text = try zdepict.input.readFile(gpa, io, path);
    defer gpa.free(text);
    var parsed = try ztraj.gro.parse(gpa, text);
    defer parsed.deinit();
    const topology: Topology = .{ .foreign = parsed.topology };
    const model = try topology.build(gpa, .{ .x = parsed.frame.x, .y = parsed.frame.y, .z = parsed.frame.z });
    return zdepict.adopt(gpa, model, options, null);
}

/// A trajectory made ready for the HTML viewer.
pub const Packed = struct {
    /// The structure file to embed.
    data: []u8,
    /// The frames, as `wasm.zig` reads them.
    frames: []u8,
    count: usize,
    /// `Initial.orders` of the page.
    orders: []u8,

    pub fn deinit(self: *Packed, gpa: Allocator) void {
        gpa.free(self.orders);
        gpa.free(self.data);
        gpa.free(self.frames);
    }
};

/// The frames of a trajectory, superposed and reduced to the atoms that
/// are drawn, for the viewer to play. Positions are kept as 16-bit steps
/// (0.01 A, or coarser for a system too large for that) from the first
/// frame's centre, each frame as its difference from the one before, and
/// the whole is gzipped: layout in `wasm.zig`.
pub fn pack(io: std.Io, gpa: Allocator, request: *const Request) !Packed {
    var topology = try Topology.open(io, gpa, request.input);
    defer topology.deinit(gpa);
    var trajectory = try Trajectory.of(io, gpa, request);
    defer trajectory.deinit();

    var mender: Mender = .{ .gpa = gpa, .on = request.whole };
    defer mender.deinit();

    var reference: ?zdepict.Loaded = null;
    defer if (reference) |*loaded| loaded.deinit();
    var rows: []u32 = &.{};
    defer gpa.free(rows);
    var fixed: []vec.Vec3 = &.{};
    defer gpa.free(fixed);
    var moving: []vec.Vec3 = &.{};
    defer gpa.free(moving);
    var origin: vec.Vec3 = .{ 0, 0, 0 };
    var step: f32 = 0.01;
    var rows_total: usize = 0;
    var previous: []i16 = &.{};
    defer gpa.free(previous);
    var body: std.Io.Writer.Allocating = .init(gpa);
    defer body.deinit();
    var count: usize = 0;

    var index: usize = 0;
    while (true) {
        index += 1;
        if (request.last) |last| {
            if (index > last) break;
        }
        if (index < request.first or (index - request.first) % @max(request.stride, 1) != 0) {
            if (!try trajectory.skip()) break;
            continue;
        }
        const frame = (try trajectory.next()) orelse break;
        try mender.mend(&topology, &frame);

        var motion: zdepict.fit.Motion = .{};
        if (reference == null) {
            const model = try topology.build(gpa, frame.positions());
            reference = try zdepict.adopt(gpa, model, request.options, null);
            const entry = &reference.?.subject.entry;
            rows_total = frame.x.len;
            rows = try gpa.alloc(u32, entry.atoms.len);
            var far: f32 = 0;
            for (entry.atoms, rows) |atom, *row| {
                row.* = atom.row;
                for (0..3) |k| origin[k] += atom.pos[k] / @as(f32, @floatFromInt(entry.atoms.len));
            }
            for (entry.atoms) |atom| far = @max(far, vec.distance(atom.pos, origin));
            // Room for the molecule to move three times its own size.
            step = @max(0.01, 3 * far / 32000);
            if (request.superpose and entry.trace_rows.len >= 3) {
                fixed = try gpa.alloc(vec.Vec3, entry.trace_rows.len);
                moving = try gpa.alloc(vec.Vec3, entry.trace_rows.len);
                for (entry.trace_rows, fixed) |row, *point| point.* = .{ frame.x[row], frame.y[row], frame.z[row] };
            }
            previous = try gpa.alloc(i16, rows.len * 3);
            @memset(previous, 0);
        } else {
            if (frame.x.len != rows_total) return error.AtomCountMismatch;
            if (fixed.len > 0) {
                for (reference.?.subject.entry.trace_rows, moving) |row, *point| point.* = .{ frame.x[row], frame.y[row], frame.z[row] };
                motion = zdepict.fit.superpose(fixed, moving);
            }
        }
        for (rows, 0..) |row, i| {
            const p = motion.apply(.{ frame.x[row], frame.y[row], frame.z[row] });
            for (0..3) |k| {
                const steps = @round((p[k] - origin[k]) / step);
                const q: i16 = if (std.math.isFinite(steps)) @intFromFloat(std.math.clamp(steps, -32767, 32767)) else 0;
                try body.writer.writeInt(i16, q -% previous[i * 3 + k], .little);
                previous[i * 3 + k] = q;
            }
        }
        count += 1;
    }
    if (reference == null) return error.NoFrames;

    // A file the viewer cannot read is replaced by a PDB file of the atoms
    // that are drawn, in the order of `rows`.
    var data: []u8 = undefined;
    switch (topology) {
        .own => data = try std.Io.Dir.cwd().readFileAlloc(io, request.input, gpa, .limited(zdepict.input.max_bytes)),
        .foreign => |*foreign| {
            var text: std.Io.Writer.Allocating = .init(gpa);
            defer text.deinit();
            for (rows, 0..) |row, i| {
                const atom = &foreign.atoms[row];
                const residue = &foreign.residues[atom.residue_index];
                const name = atom.name.slice();
                const symbol = atom.element.symbol();
                var padded: [4]u8 = @splat(' ');
                // A one-letter element's name starts in the second column.
                const at: usize = if (name.len < 4 and symbol.len < 2) 1 else 0;
                @memcpy(padded[at..][0..@min(name.len, 4 - at)], name[0..@min(name.len, 4 - at)]);
                const res = residue.name.slice();
                try text.writer.print("ATOM  {d:>5} {s} {s:>3} A{d:>4}    {d:>8.3}{d:>8.3}{d:>8.3}  1.00  0.00          {s:>2}\n", .{
                    (i + 1) % 100000, &padded, res[0..@min(res.len, 3)], @mod(residue.resid, 10000), 0.0, 0.0, 0.0, symbol[0..@min(symbol.len, 2)],
                });
            }
            data = try gpa.dupe(u8, text.written());
            for (rows, 0..) |*row, i| row.* = @intCast(i);
            rows_total = rows.len;
        },
    }
    errdefer gpa.free(data);

    var orders_buffer: [@import("html.zig").most_orders]u8 = undefined;
    var orders: std.Io.Writer = .fixed(&orders_buffer);
    try zdepict.dictionary.write(gpa, &reference.?.subject.entry, &orders);

    var raw: std.Io.Writer.Allocating = .init(gpa);
    defer raw.deinit();
    const w = &raw.writer;
    try w.writeAll("ZSF1");
    try w.writeInt(u32, @intCast(rows_total), .little);
    try w.writeInt(u32, @intCast(rows.len), .little);
    try w.writeInt(u32, @intCast(count), .little);
    for (origin) |value| try w.writeInt(u32, @bitCast(value), .little);
    try w.writeInt(u32, @bitCast(step), .little);
    for (rows) |row| try w.writeInt(u32, row, .little);
    try w.writeAll(body.written());

    // The compressor needs a buffer to write into from the start.
    var zipped: std.Io.Writer.Allocating = try .initCapacity(gpa, 1 << 16);
    defer zipped.deinit();
    const window = try gpa.alloc(u8, std.compress.flate.max_window_len);
    defer gpa.free(window);
    var compress = try std.compress.flate.Compress.init(&zipped.writer, window, .gzip, .default);
    try compress.writer.writeAll(raw.written());
    try compress.finish();
    const frames = try gpa.dupe(u8, zipped.written());
    errdefer gpa.free(frames);
    return .{ .data = data, .frames = frames, .count = count, .orders = try gpa.dupe(u8, orders.buffered()) };
}

/// The surfaces of one structure drawn again and again by several threads.
pub const SharedSurfaces = struct {
    io: std.Io,
    cache: zdepict.surface.Cache,
    mutex: std.Io.Mutex = .init,

    /// Not to be moved from here on.
    pub fn start(self: *SharedSurfaces) void {
        self.cache.guard = .{ .context = self, .lock = lock, .unlock = unlock };
        zdepict.surface.cache = &self.cache;
    }

    pub fn stop(self: *SharedSurfaces) void {
        zdepict.surface.cache = null;
        self.cache.deinit();
    }

    fn lock(context: *anyopaque) void {
        const self: *SharedSurfaces = @ptrCast(@alignCast(context));
        self.mutex.lockUncancelable(self.io);
    }

    fn unlock(context: *anyopaque) void {
        const self: *SharedSurfaces = @ptrCast(@alignCast(context));
        self.mutex.unlock(self.io);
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
    camera: ?cameras.Shot = null,
    bytes: []u8 = &.{},
    /// The depth and the normals of a numbered frame, as files.
    relief: [2][]u8 = .{ &.{}, &.{} },
    palette: [][4]u8 = &.{},
    /// Nothing is drawn in it.
    empty: bool = false,
    failure: ?anyerror = null,

    fn free(self: *Shot, gpa: Allocator) void {
        gpa.free(self.x);
        gpa.free(self.y);
        gpa.free(self.z);
        gpa.free(self.bytes);
        for (&self.relief) |*one| {
            gpa.free(one.*);
            one.* = &.{};
        }
        gpa.free(self.palette);
        // Freed twice does no harm: a batch is freed shot by shot and, on
        // an error, once more as a whole.
        self.x = &.{};
        self.y = &.{};
        self.z = &.{};
        self.bytes = &.{};
        self.palette = &.{};
    }
};

/// Averages each frame with the frames around it.
const Smoother = struct {
    /// Frames taken on either side.
    half: usize,
    queue: std.ArrayList(Shot) = .empty,
    /// Number of the frame at the head of the queue, and of the next
    /// picture.
    base: usize = 0,
    next: usize = 0,

    fn deinit(self: *Smoother, gpa: Allocator) void {
        for (self.queue.items) |*shot| shot.free(gpa);
        self.queue.deinit(gpa);
    }

    /// The next picture, once the frames after it are in; with `flush`,
    /// from the frames there are, at the end of the trajectory.
    fn pull(self: *Smoother, gpa: Allocator, flush: bool) Allocator.Error!?Shot {
        const seen = self.base + self.queue.items.len;
        if (self.next >= seen) return null;
        if (!flush and self.next + self.half >= seen) return null;
        const from = self.next -| self.half;
        const to = @min(self.next + self.half + 1, seen);
        while (self.base < from) : (self.base += 1) {
            var old = self.queue.orderedRemove(0);
            old.free(gpa);
        }
        const span = self.queue.items[0 .. to - self.base];
        var out: Shot = .{ .turn = span[0].turn };
        errdefer out.free(gpa);
        const scale = 1 / @as(f32, @floatFromInt(span.len));
        inline for (.{ "x", "y", "z" }) |axis| {
            const sum = try gpa.alloc(f32, @field(span[0], axis).len);
            @field(out, axis) = sum;
            @memset(sum, 0);
            for (span) |*shot| {
                for (sum, @field(shot, axis)) |*total, value| total.* += value * scale;
            }
        }
        self.next += 1;
        return out;
    }
};

const Studio = struct {
    gpa: Allocator,
    kind: Kind,
    options: zdepict.Options,
    topology: ?*const Topology,
    reference: *const zdepict.Loaded,
    relief: [2]bool = .{ false, false },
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
        var built: ?zdepict.Loaded = null;
        defer if (built) |*loaded| loaded.deinit();
        var seen: zdepict.Loaded = undefined;
        const loaded: *const zdepict.Loaded = if (shot.camera) |from| blk: {
            seen = self.reference.seenBy(from.camera);
            break :blk &seen;
        } else if (shot.still) self.reference else blk: {
            const model = try self.topology.?.build(gpa, .{ .x = shot.x, .y = shot.y, .z = shot.z });
            built = try zdepict.adopt(gpa, model, self.options, self.reference);
            break :blk &built.?;
        };
        var options = self.options;
        options.turn = shot.turn;
        if (shot.camera) |from| {
            options.camera = from.camera;
            if (from.size) |size| {
                options.width = size[0];
                options.height = size[1];
            }
        }

        if (self.kind == .frames) {
            var out: std.Io.Writer.Allocating = .init(gpa);
            defer out.deinit();
            var relief: ?zdepict.Relief = null;
            defer if (relief) |*kept| kept.deinit(gpa);
            shot.empty = (try zdepict.writeKeeping(gpa, loaded, &out.writer, options, if (self.relief[0] or self.relief[1]) &relief else null)).empty;
            if (relief) |*kept| {
                for (self.relief, &shot.relief, 0..) |on, *to, i| {
                    if (!on) continue;
                    var file: std.Io.Writer.Allocating = .init(gpa);
                    defer file.deinit();
                    if (i == 0) try kept.writeDepth(gpa, &file.writer) else try kept.writeNormals(gpa, &file.writer);
                    to.* = try gpa.dupe(u8, file.written());
                }
            }
            shot.bytes = try gpa.dupe(u8, out.written());
            return;
        }
        // The centre of `--center-on` is found in each frame, as `write` and
        // the viewer do: what is centred on stays in the middle.
        options = try zdepict.centered(gpa, loaded, options);
        var image = try zdepict.rasterize(gpa, loaded, options);
        defer image.deinit(gpa);
        shot.empty = image.body == null;
        if (self.kind == .apng) {
            shot.bytes = try zdepict.png.packFrame(gpa, image.width, image.height, image.rgba);
            return;
        }
        if (self.kind == .spin) {
            shot.bytes = image.rgba;
            image.rgba = &.{};
            return;
        }
        zdepict.flatten(image.rgba, options.background orelse .{ 255, 255, 255 });
        if (self.kind == .gif) {
            const reduced = try zdepict.quantize.reduce(gpa, image.rgba, 256);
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
/// Where finished frames go.
const Sink = struct {
    io: std.Io,
    gpa: Allocator,
    request: *const Request,
    width: u32,
    height: u32,
    out: std.Io.Writer.Allocating,
    gif: ?zdepict.gif.Encoder = null,
    apng: ?zdepict.png.Animation = null,
    child: ?std.process.Child = null,
    frames: usize = 0,
    bytes: usize = 0,
    /// Nothing is drawn in any frame so far.
    empty: bool = true,
    /// The angle of each frame of a spin, in the order drawn.
    angles: []const u16 = &.{},

    fn begin(self: *Sink) !void {
        const request = self.request;
        switch (request.kind) {
            .gif => self.gif = try .begin(&self.out.writer, self.width, self.height, request.frames_per_second),
            .apng => self.apng = .{ .gpa = self.gpa, .width = self.width, .height = self.height },
            .frames => {},
            .@"spin-svg", .@"spin-3d" => unreachable, // have no frames
            .spin => {
                var size: [32]u8 = undefined;
                var pattern: [600]u8 = undefined;
                // Numbered in turn, and named after their angles at the end.
                const name = try std.fmt.bufPrint(&pattern, "{s}/.{s}-spin-%03d.webp", .{ request.out_path.?, request.name });
                self.child = try std.process.spawn(self.io, .{ .argv = &.{
                    "ffmpeg",        "-loglevel",                                                          "error",              "-y",
                    "-f",            "rawvideo",                                                           "-pix_fmt",           "rgba",
                    "-s",            try std.fmt.bufPrint(&size, "{d}x{d}", .{ self.width, self.height }), "-i",                 "-",
                    "-c:v",          "libwebp",                                                            "-pix_fmt",           "yuva420p",
                    "-quality",      "80",                                                                 "-compression_level", "4",
                    "-start_number", "0",                                                                  "-f",                 "image2",
                    name,
                }, .stdin = .pipe });
            },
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
        if (!shot.empty) self.empty = false;
        switch (self.request.kind) {
            .gif => try self.gif.?.frame(shot.bytes, shot.palette),
            .apng => {
                try self.apng.?.addPacked(shot.bytes);
                shot.bytes = &.{};
            },
            .mp4, .webm, .spin => try self.child.?.stdin.?.writeStreamingAll(self.io, shot.bytes),
            .@"spin-svg", .@"spin-3d" => unreachable,
            .frames => {
                var name: [512]u8 = undefined;
                const file_name = try std.fmt.bufPrint(&name, "{s}-{d:0>5}.{s}", .{ self.request.name, self.frames, @tagName(self.request.options.format) });
                try self.request.out_dir.?.writeFile(self.io, .{ .sub_path = file_name, .data = shot.bytes });
                self.bytes += shot.bytes.len;
                for (shot.relief, [_][]const u8{ "depth", "normals" }) |bytes, what| {
                    if (bytes.len == 0) continue;
                    const beside = try std.fmt.bufPrint(&name, "{s}-{d:0>5}.{s}.png", .{ self.request.name, self.frames, what });
                    try self.request.out_dir.?.writeFile(self.io, .{ .sub_path = beside, .data = bytes });
                }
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
            .frames, .@"spin-svg", .@"spin-3d" => return,
            .spin => {
                var child = &self.child.?;
                child.stdin.?.close(self.io);
                child.stdin = null;
                const term = try child.wait(self.io);
                self.child = null;
                if (term != .exited or term.exited != 0) return error.FfmpegFailed;
                const dir = request.out_dir.?;
                for (self.angles, 0..) |angle, i| {
                    var from: [300]u8 = undefined;
                    var to: [300]u8 = undefined;
                    try std.Io.Dir.rename(
                        dir,
                        try std.fmt.bufPrint(&from, ".{s}-spin-{d:0>3}.webp", .{ request.name, i }),
                        dir,
                        try std.fmt.bufPrint(&to, "{s}-{d:0>3}.webp", .{ request.name, angle }),
                        self.io,
                    );
                }
                try dir.writeFile(self.io, .{ .sub_path = "zdepict-spin.js", .data = spin_script });
                var page: std.Io.Writer.Allocating = .init(self.gpa);
                defer page.deinit();
                var attributes: [400]u8 = undefined;
                try spinPage(
                    &page.writer,
                    request.name,
                    try std.fmt.bufPrint(&attributes, "src=\"{s}-###.webp\" step=\"{d}\" fine=\"{d}\"", .{ request.name, spinStep(request), request.spin_fine }),
                    null,
                    self.width,
                );
                var file_name: [300]u8 = undefined;
                try dir.writeFile(self.io, .{ .sub_path = try std.fmt.bufPrint(&file_name, "{s}.html", .{request.name}), .data = page.written() });
                return;
            },
            .mp4, .webm => {
                var child = &self.child.?;
                child.stdin.?.close(self.io);
                child.stdin = null;
                const term = try child.wait(self.io);
                self.child = null;
                if (term != .exited or term.exited != 0) return error.FfmpegFailed;
                if (request.output) |output| {
                    const stat = std.Io.Dir.cwd().statFile(self.io, output, .{}) catch return;
                    self.bytes = @intCast(stat.size);
                }
                return;
            },
        }
        const bytes = self.out.written();
        self.bytes = bytes.len;
        if (request.output) |output| {
            try std.Io.Dir.cwd().writeFile(self.io, .{ .sub_path = output, .data = bytes });
        } else {
            try console.out(self.io, bytes);
        }
    }

    fn deinit(self: *Sink) void {
        if (self.apng) |*animation| animation.deinit();
        if (self.child) |*child| child.kill(self.io);
        self.out.deinit();
    }
};

/// Degrees between a spin's frames outside its fine range.
fn spinStep(request: *const Request) u32 {
    return @intCast(@max(360 / @max(request.turn_frames, 1), 1));
}

/// What an element holds in place of a file: the type of its script, and
/// what is in it.
const Inlined = struct { type: []const u8, data: []const u8 };

/// The page written with a spin of `width` pixels: the element with the
/// attributes that play it, and how to put it on another page. `inlined` is
/// what the element here holds instead of loading it, for the page to work
/// when it is opened as a file: a browser loads images there, but no data.
fn spinPage(w: *std.Io.Writer, name: []const u8, attributes: []const u8, inlined: ?Inlined, width: u32) std.Io.Writer.Error!void {
    try w.print(
        \\<!DOCTYPE html>
        \\<html lang="en">
        \\<head>
        \\<meta charset="utf-8">
        \\<meta name="viewport" content="width=device-width, initial-scale=1">
        \\<title>{[name]s}</title>
        \\<script src="zdepict-spin.js" defer></script>
        \\<style>
        \\  body {{ margin: 0; min-height: 100vh; display: grid; place-content: center; justify-items: center; gap: 1rem; padding: 1rem; box-sizing: border-box; background: #111; color: #ccc; font: 14px/1.6 system-ui, sans-serif; }}
        \\  p {{ max-width: 60ch; margin: 0; }}
        \\  zdepict-spin {{ width: min(90vw, 80vh, {[width]d}px); }}
        \\  code {{ color: #fff; }}
        \\</style>
        \\</head>
        \\<body>
        \\
    , .{ .name = name, .width = width });
    if (inlined) |held| {
        // Numbers and colours, or base64: nothing there closes the script.
        try w.print("<zdepict-spin alt=\"{s}, drawn by zdepict\"><script type=\"{s}\">\n{s}</script></zdepict-spin>", .{ name, held.type, held.data });
    } else {
        try w.print("<zdepict-spin {s} alt=\"{s}, drawn by zdepict\"></zdepict-spin>", .{ attributes, name });
    }
    try w.print(
        \\
        \\<p>Drag to turn it. On a page of your own:
        \\<code>&lt;script src="zdepict-spin.js" defer&gt;&lt;/script&gt;</code> and
        \\<code>&lt;zdepict-spin {[attributes]s}&gt;&lt;/zdepict-spin&gt;</code>.
        \\The comment at the top of zdepict-spin.js lists its attributes.</p>
        \\</body>
        \\</html>
        \\
    , .{ .attributes = attributes });
}

/// Writes the folder of a spin that the page draws: what it draws, the
/// element that does and a page that shows it.
fn writeShapedSpin(io: std.Io, gpa: Allocator, request: *const Request, loaded: *const zdepict.Loaded) !Report {
    const dir = request.out_dir.?;
    const solid = request.kind == .@"spin-3d";
    var options = request.options;
    var data: std.Io.Writer.Allocating = .init(gpa);
    defer data.deinit();
    const empty = if (solid) made: {
        options.box = sweepOf(loaded, options);
        const file = try zdepict.meshFile(gpa, loaded, options);
        defer gpa.free(file.bytes);
        try data.writer.writeAll(file.bytes);
        break :made file.empty;
    } else try zdepict.writeShapes(gpa, loaded, &data.writer, options);
    const bytes = data.written();

    var buffer: [300]u8 = undefined;
    const file_name = try std.fmt.bufPrint(&buffer, "{s}.{s}", .{ request.name, if (solid) "mesh" else "json" });
    try dir.writeFile(io, .{ .sub_path = file_name, .data = bytes });
    try dir.writeFile(io, .{ .sub_path = "zdepict-spin.js", .data = spin_script });
    if (solid) try dir.writeFile(io, .{ .sub_path = "zdepict-spin-3d.js", .data = solid_script });

    var page: std.Io.Writer.Allocating = .init(gpa);
    defer page.deinit();
    var attributes: [320]u8 = undefined;
    const encoder = std.base64.standard.Encoder;
    const text = try gpa.alloc(u8, if (solid) encoder.calcSize(bytes.len) else 0);
    defer gpa.free(text);
    try spinPage(
        &page.writer,
        request.name,
        try std.fmt.bufPrint(&attributes, "src=\"{s}\"", .{file_name}),
        if (solid) .{ .type = "application/octet-stream", .data = encoder.encode(text, bytes) } else .{ .type = "application/json", .data = bytes },
        options.width,
    );
    try dir.writeFile(io, .{ .sub_path = try std.fmt.bufPrint(&buffer, "{s}.html", .{request.name}), .data = page.written() });
    var report: Report = .{ .frames = 1, .bytes = bytes.len, .empty = empty };
    report.tell(loaded);
    return report;
}

/// What a whole turn of `loaded` about the picture's vertical axis covers
/// of the view plane.
fn sweepOf(loaded: *const zdepict.Loaded, options: zdepict.Options) zdepict.solid.Box {
    var sweep = zdepict.extent(loaded, options);
    for (1..36) |step| {
        var turned = options;
        turned.turn = vec.product(zdepict.turnFromDegrees(.{ 0, 10 * @as(f32, @floatFromInt(step)), 0 }), options.turn);
        const box = zdepict.extent(loaded, turned);
        for (0..2) |k| {
            sweep.min[k] = @min(sweep.min[k], box.min[k]);
            sweep.max[k] = @max(sweep.max[k], box.max[k]);
        }
    }
    return sweep;
}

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

    if (request.trajectory == null and !request.models) {
        // A turntable.
        const source = try @import("source.zig").text(gpa, io, request.input);
        defer gpa.free(source);
        const sources = try std.mem.concat(gpa, []const u8, &.{ &.{source}, request.others });
        defer gpa.free(sources);
        var at: usize = 0;
        var loaded = try zdepict.loadSeveral(gpa, sources, options, &at);
        defer loaded.deinit();
        if (request.kind.isShaped()) return writeShapedSpin(io, gpa, request, &loaded);
        // Fit to everything the turn sweeps through.
        if (request.cameras.len == 0) options.box = sweepOf(&loaded, options);
        var studio: Studio = .{ .gpa = gpa, .kind = request.kind, .options = options, .topology = null, .reference = &loaded, .relief = request.relief };
        // The atoms stay where they are: a surface is made once.
        var surfaces: SharedSurfaces = .{ .io = io, .cache = .init(gpa) };
        surfaces.start();
        defer surfaces.stop();
        // A spin's frames are at whole degrees (`spinAngles`); a movie's
        // go evenly once around.
        var spin_buffer: [360]u16 = undefined;
        if (request.kind == .spin) sink.angles = spinAngles(spinStep(request), request.spin_fine, &spin_buffer);
        try sink.begin();
        const count = if (request.cameras.len > 0) request.cameras.len else if (request.kind == .spin) sink.angles.len else @max(request.turn_frames, 1);
        var done: usize = 0;
        while (done < count) {
            const n = @min(batch, count - done);
            for (0..n) |k| {
                if (request.cameras.len > 0) {
                    try shots.append(gpa, .{ .still = true, .turn = request.options.turn, .camera = request.cameras[done + k] });
                    continue;
                }
                const angle: f32 = if (request.kind == .spin)
                    @floatFromInt(sink.angles[done + k])
                else
                    360.0 * @as(f32, @floatFromInt(done + k)) / @as(f32, @floatFromInt(count));
                try shots.append(gpa, .{ .still = true, .turn = vec.product(zdepict.turnFromDegrees(.{ 0, angle, 0 }), request.options.turn) });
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
        var report: Report = .{ .frames = sink.frames, .bytes = sink.bytes, .empty = sink.empty };
        report.tell(&loaded);
        return report;
    }

    var topology = try Topology.open(io, gpa, request.input);
    defer topology.deinit(gpa);
    var trajectory = try Trajectory.of(io, gpa, request);
    defer trajectory.deinit();

    var mender: Mender = .{ .gpa = gpa, .on = request.whole };
    defer mender.deinit();

    var reference: ?zdepict.Loaded = null;
    defer if (reference) |*loaded| loaded.deinit();
    var studio: ?Studio = null;
    // Trace atoms of the reference, and room for a frame's.
    var fixed: []vec.Vec3 = &.{};
    defer gpa.free(fixed);
    var moving: []vec.Vec3 = &.{};
    defer gpa.free(moving);

    var smoother: ?Smoother = if (request.smooth > 1) .{ .half = request.smooth / 2 } else null;
    defer if (smoother) |*s| s.deinit(gpa);

    var index: usize = 0;
    var ended = false;
    while (!ended) {
        while (shots.items.len < batch) {
            index += 1;
            if (request.last) |last| {
                if (index > last) {
                    ended = true;
                    break;
                }
            }
            if (index < request.first or (index - request.first) % @max(request.stride, 1) != 0) {
                if (try trajectory.skip()) continue;
                ended = true;
                break;
            }
            const frame = (try trajectory.next()) orelse {
                ended = true;
                break;
            };

            try mender.mend(&topology, &frame);

            var shot: Shot = .{ .turn = request.options.turn };
            var owned = true;
            errdefer if (owned) shot.free(gpa);
            shot.x = try gpa.dupe(f32, frame.x);
            shot.y = try gpa.dupe(f32, frame.y);
            shot.z = try gpa.dupe(f32, frame.z);
            if (reference == null) {
                const model = try topology.build(gpa, .{ .x = shot.x, .y = shot.y, .z = shot.z });
                reference = try zdepict.adopt(gpa, model, options, null);
                // A fixed frame around the first picture, with room to move.
                const box = zdepict.extent(&reference.?, options);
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
                shot.still = smoother == null;
                try sink.begin();
            } else if (fixed.len > 0) {
                if (shot.x.len != frame.x.len or frame.x.len <= std.mem.max(u32, reference.?.subject.entry.trace_rows)) return error.AtomCountMismatch;
                for (reference.?.subject.entry.trace_rows, moving) |row, *point| point.* = .{ shot.x[row], shot.y[row], shot.z[row] };
                const motion = zdepict.fit.superpose(fixed, moving);
                for (shot.x, shot.y, shot.z) |*x, *y, *z| {
                    const moved = motion.apply(.{ x.*, y.*, z.* });
                    x.* = moved[0];
                    y.* = moved[1];
                    z.* = moved[2];
                }
            }
            if (smoother) |*s| {
                if (s.queue.items.len > 0 and s.queue.items[0].x.len != shot.x.len) return error.AtomCountMismatch;
                try s.queue.append(gpa, shot);
                owned = false;
                while (try s.pull(gpa, false)) |smoothed| {
                    var out = smoothed;
                    errdefer out.free(gpa);
                    try shots.append(gpa, out);
                }
            } else try shots.append(gpa, shot);
        }
        if (ended) {
            if (smoother) |*s| {
                while (try s.pull(gpa, true)) |smoothed| {
                    var out = smoothed;
                    errdefer out.free(gpa);
                    try shots.append(gpa, out);
                }
            }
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
    return .{ .frames = sink.frames, .bytes = sink.bytes, .empty = sink.empty };
}

test "smoothing averages a frame with its neighbours" {
    const gpa = std.testing.allocator;
    var smoother: Smoother = .{ .half = 1 };
    defer smoother.deinit(gpa);
    var seen: [4]f32 = undefined;
    var count: usize = 0;
    for ([_]f32{ 0, 3, 6, 30 }, 0..) |value, i| {
        var shot: Shot = .{ .turn = vec.identity };
        shot.x = try gpa.dupe(f32, &.{value});
        shot.y = try gpa.dupe(f32, &.{0});
        shot.z = try gpa.dupe(f32, &.{0});
        try smoother.queue.append(gpa, shot);
        while (try smoother.pull(gpa, i == 3)) |out| {
            var smoothed = out;
            seen[count] = smoothed.x[0];
            count += 1;
            smoothed.free(gpa);
        }
    }
    // The ends have a neighbour on one side only.
    try std.testing.expectEqualSlices(f32, &.{ 1.5, 3, 13, 18 }, seen[0..count]);
}

test "a chain the box has cut is put together, unless asked not to be" {
    const gpa = std.testing.allocator;
    var text: std.Io.Writer.Allocating = .init(gpa);
    defer text.deinit();
    for (1..6) |residue| {
        try text.writer.print("ATOM  {d:>5}  CA  GLY A{d:>4}    {d:>8.3}{d:>8.3}{d:>8.3}  1.00  0.00           C\n", .{ residue, residue, 0.0, 0.0, 0.0 });
    }
    const topology: Topology = .{ .own = text.written() };
    const stored = [_]f32{ 31, 34.8, 38.6, 2.4, 6.2 };
    const box: zdepict.periodic.Box = .{ .{ 40, 0, 0 }, .{ 0, 40, 0 }, .{ 0, 0, 40 } };
    for ([_]bool{ true, false }) |on| {
        var mender: Mender = .{ .gpa = gpa, .on = on };
        defer mender.deinit();
        for (0..2) |_| {
            var x = stored;
            var y: [5]f32 = @splat(1);
            var z: [5]f32 = @splat(1);
            try mender.mend(&topology, &.{ .x = &x, .y = &y, .z = &z, .box = box });
            const last: f32 = if (on) 46.2 else 6.2;
            try std.testing.expectApproxEqAbs(last, x[4], 1e-4);
            try std.testing.expectEqual(stored[2], x[2]);
        }
    }
}

test "pack gives the viewer every model of an ensemble, gzipped" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var text: std.Io.Writer.Allocating = .init(gpa);
    defer text.deinit();
    for (0..3) |model| {
        try text.writer.print("MODEL     {d:>4}\n", .{model + 1});
        for (0..5) |residue| {
            const x = 3.8 * @as(f32, @floatFromInt(residue));
            const y = 0.5 * @as(f32, @floatFromInt(model * (residue % 2)));
            try text.writer.print("ATOM  {d:>5}  CA  GLY A{d:>4}    {d:>8.3}{d:>8.3}{d:>8.3}  1.00  0.00           C\n", .{ residue + 1, residue + 1, x, y, 0.0 });
        }
        try text.writer.writeAll("ENDMDL\n");
    }
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "models.pdb", .data = text.written() });
    var path_buf: [128]u8 = undefined;
    const path = try std.fmt.bufPrint(&path_buf, ".zig-cache/tmp/{s}/models.pdb", .{tmp.sub_path});

    var result = try pack(io, gpa, &.{ .input = path, .models = true, .kind = .gif, .options = .{} });
    defer result.deinit(gpa);
    try std.testing.expectEqual(@as(usize, 3), result.count);
    try std.testing.expectEqualSlices(u8, &.{ 0x1f, 0x8b }, result.frames[0..2]);
}

test "a movie's frames keep the selection centred on in the middle" {
    const gpa = std.testing.allocator;
    const text =
        \\data_T
        \\loop_
        \\_atom_site.group_PDB
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_entity_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\ATOM C CA ALA A 1 1 0 0 0
        \\ATOM C CA ALA A 1 2 3.8 0 0
        \\ATOM C CA ALA A 1 3 3.8 3.8 0
        \\HETATM ZN ZN ZN B 2 . 9 1 5
        \\
    ;
    const options: zdepict.Options = .{ .width = 80, .height = 60, .supersample = 1, .center_on = ":ZN" };
    var loaded = try zdepict.load(gpa, text, options);
    defer loaded.deinit();
    var studio: Studio = .{ .gpa = gpa, .kind = .spin, .options = options, .topology = null, .reference = &loaded };
    for ([_]f32{ 0, 90 }) |angle| {
        var shot: Shot = .{ .still = true, .turn = zdepict.turnFromDegrees(.{ 0, angle, 0 }) };
        defer shot.free(gpa);
        try studio.one(&shot);
        var asked = options;
        asked.turn = shot.turn;
        asked.center_on = "";
        var usual = try zdepict.rasterize(gpa, &loaded, asked);
        defer usual.deinit(gpa);
        asked.center = .{ 9, 1, 5 };
        var middle = try zdepict.rasterize(gpa, &loaded, asked);
        defer middle.deinit(gpa);
        try std.testing.expectEqualSlices(u8, middle.rgba, shot.bytes);
        try std.testing.expect(!std.mem.eql(u8, usual.rgba, shot.bytes));
    }
}

test "a movie says when nothing is drawn in it" {
    const gpa = std.testing.allocator;
    const text =
        \\data_T
        \\loop_
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\C CA ALA A 1 0 0 0
        \\C CB ALA A 1 0 1.5 0
        \\C CA ALA A 2 3.8 0 0
        \\C CA ALA A 3 3.8 3.8 0
        \\
    ;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    for ([_]bool{ false, true }) |hidden| {
        // The side chains of a chain that is not shown are not either.
        const options: zdepict.Options = .{ .width = 80, .height = 60, .supersample = 1, .draw = .{ .style = .cartoon, .chain_styles = if (hidden) &.{.{ .asym = "*", .style = null }} else &.{}, .sticks = ":1" } };
        var loaded = try zdepict.load(gpa, text, options);
        defer loaded.deinit();
        for ([_]Kind{ .@"spin-svg", .@"spin-3d" }) |kind| {
            const request: Request = .{ .input = "T", .kind = kind, .name = "T", .options = options, .out_dir = tmp.dir };
            try std.testing.expectEqual(hidden, (try writeShapedSpin(std.testing.io, gpa, &request, &loaded)).empty);
        }
        for ([_]Kind{ .frames, .apng, .gif }) |kind| {
            var studio: Studio = .{ .gpa = gpa, .kind = kind, .options = options, .topology = null, .reference = &loaded };
            var shot: Shot = .{ .still = true, .turn = vec.identity };
            defer shot.free(gpa);
            try studio.one(&shot);
            try std.testing.expectEqual(hidden, shot.empty);
        }
    }
}

test "a spin's page plays its frames with the script written beside it" {
    var buffer: [4096]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buffer);
    try spinPage(&w, "4hhb", "src=\"4hhb-###.webp\" step=\"5\" fine=\"45\"", null, 720);
    const page = w.buffered();
    try std.testing.expect(std.mem.indexOf(u8, page, "<script src=\"zdepict-spin.js\" defer></script>") != null);
    try std.testing.expect(std.mem.indexOf(u8, page, "<zdepict-spin src=\"4hhb-###.webp\" step=\"5\" fine=\"45\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, spin_script, "customElements.define(\"zdepict-spin\"") != null);
}

test "a vector spin's page holds its shapes" {
    var buffer: [4096]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buffer);
    try spinPage(&w, "4hhb", "src=\"4hhb.json\"", .{ .type = "application/json", .data = "{\"zdepict\":1}\n" }, 720);
    const page = w.buffered();
    try std.testing.expect(std.mem.indexOf(u8, page, "<script type=\"application/json\">\n{\"zdepict\":1}\n</script></zdepict-spin>") != null);
    // On another page it loads them.
    try std.testing.expect(std.mem.indexOf(u8, page, "&lt;zdepict-spin src=\"4hhb.json\"&gt;") != null);
}

test "a solid spin's script has the painter and what hands it a mesh" {
    for ([_][]const u8{ "const zdepictGl = ", "globalThis.zdepictSolid = " }) |part| {
        try std.testing.expect(std.mem.indexOf(u8, solid_script, part) != null);
    }
    // The element asks for it by the name it is written with.
    try std.testing.expect(std.mem.indexOf(u8, spin_script, "\"zdepict-spin-3d.js\"") != null);
}

test "a spin has a frame every step, and every degree near the first view" {
    var buffer: [360]u16 = undefined;
    const angles = spinAngles(5, 2, &buffer);
    try std.testing.expectEqualSlices(u16, &.{ 0, 1, 2, 5 }, angles[0..4]);
    try std.testing.expectEqualSlices(u16, &.{ 355, 358, 359 }, angles[angles.len - 3 ..]);
    try std.testing.expectEqual(@as(usize, 72 + 4), angles.len);
    try std.testing.expectEqual(@as(usize, 360), spinAngles(5, 180, &buffer).len);
    try std.testing.expectEqual(@as(usize, 72), spinAngles(5, 0, &buffer).len);
}
