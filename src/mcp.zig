//! `zdepict mcp`: the viewer for a person and an AI assistant at once.
//!
//! Two servers in one process. Toward the assistant it speaks the Model
//! Context Protocol, one JSON-RPC message a line on standard input and
//! output. Toward the browser it is a small HTTP server on the loopback
//! address, which gives out the viewer page and then hands it one job at a
//! time: the page asks for the next (`next`), does it, and sends what came
//! of it (`done`). The path of every request starts with a random token, so
//! that no other page in the browser can read or drive this one.

const std = @import("std");
const build_options = @import("build_options");
const zdepict = @import("zdepict");
const html = @import("html.zig");

const Allocator = std.mem.Allocator;
const Io = std.Io;

/// How long the page is given for one job, and to open.
const job_seconds = 180;
const open_seconds = 30;
/// How long it is given to say that it has a job: a browser that was killed
/// leaves its last question open, and what answers that reaches nobody.
const take_seconds = 5;
/// How long a `next` waits for a job before it is answered empty.
const poll_seconds = 20;
/// The most a page sends back: a picture of 2048 pixels is far smaller.
const max_answer = 64 << 20;

const File = struct { name: []const u8 = "", bytes: []u8 = &.{} };

const Answer = struct { bytes: []u8, picture: bool };

/// What the two servers share. `mutex` guards everything below it.
const Bridge = struct {
    io: Io,
    gpa: Allocator,
    environ: *const std.process.Environ.Map,
    token: [32]u8,
    port: u16 = 0,

    mutex: Io.Mutex = .init,
    changed: Io.Condition = .init,
    /// Pages given out: the last one is the one that counts.
    page: u32 = 0,
    /// That page has asked for a job, and has not been closed since.
    here: bool = false,
    /// How many `next` of that page wait, and when the last one ended.
    asking: u32 = 0,
    asked_at: ?Io.Clock.Timestamp = null,
    job: u32 = 0,
    /// The job that waits to be taken, and the answer to the one that was.
    waiting: ?[]const u8 = null,
    taken: bool = false,
    answer: ?Answer = null,
    files: [2]File = .{ .{}, .{} },

    fn seconds(count: i64) Io.Timeout {
        return .{ .duration = .{ .raw = .fromSeconds(count), .clock = .awake } };
    }

    /// Whether a page is there to take a job. One that stopped without
    /// saying so asks no more.
    fn present(self: *Bridge) bool {
        if (!self.here) return false;
        if (self.asking > 0) return true;
        const at = self.asked_at orelse return true;
        return at.untilNow(self.io).raw.toSeconds() < 5;
    }

    /// Has the page do `job` (JSON, without its number) and returns what it
    /// answers, which the caller frees. Opens the page where there is none.
    fn ask(self: *Bridge, arena: Allocator, comptime job: []const u8, args: anytype) !Answer {
        const io = self.io;
        try self.mutex.lock(io);
        defer self.mutex.unlock(io);
        self.job += 1;
        const text = try std.fmt.allocPrint(arena, "{{\"job\":{d}," ++ job ++ "}}", .{self.job} ++ args);
        self.drop();
        self.taken = false;
        defer self.waiting = null;
        const page = page: {
            for (0..2) |_| {
                if (!self.present()) try self.open(arena);
                self.waiting = text;
                self.changed.broadcast(io);
                const until = seconds(take_seconds).toDeadline(io);
                while (!self.taken and self.here) self.changed.waitTimeout(io, &self.mutex, until) catch |err| switch (err) {
                    error.Timeout => break,
                    else => |e| return e,
                };
                if (self.taken) break :page self.page;
                self.here = false;
            }
            return error.NoPage;
        };
        const until = seconds(job_seconds).toDeadline(io);
        while (self.answer == null) {
            if (self.page != page or !self.here) return error.PageGone;
            self.changed.waitTimeout(io, &self.mutex, until) catch |err| switch (err) {
                error.Timeout => return error.NoAnswer,
                else => |e| return e,
            };
        }
        defer self.answer = null;
        return self.answer.?;
    }

    /// Opens the page in the browser and waits until it asks for a job.
    fn open(self: *Bridge, arena: Allocator) !void {
        const io = self.io;
        self.here = false;
        const url = try std.fmt.allocPrint(arena, "http://127.0.0.1:{d}/{s}/", .{ self.port, &self.token });
        note(io, "the viewer is at {s}", .{url});
        if (openInBrowser(io, self.environ, url)) |opener| {
            // One that is the browser itself runs for as long as it does.
            if (std.Thread.spawn(.{}, reap, .{ io, opener })) |thread| thread.detach() else |_| {}
        } else |err| note(io, "cannot open the browser: {s}", .{@errorName(err)});
        const until = seconds(open_seconds).toDeadline(io);
        while (!self.here) self.changed.waitTimeout(io, &self.mutex, until) catch |err| switch (err) {
            error.Timeout => return error.NoPage,
            else => |e| return e,
        };
    }

    fn drop(self: *Bridge) void {
        if (self.answer) |old| self.gpa.free(old.bytes);
        self.answer = null;
    }

    /// Keeps `bytes`, of `gpa`, for the page to fetch.
    fn keep(self: *Bridge, index: usize, name: []const u8, bytes: []u8) !void {
        errdefer self.gpa.free(bytes);
        const own = try self.gpa.dupe(u8, name);
        self.mutex.lockUncancelable(self.io);
        defer self.mutex.unlock(self.io);
        self.gpa.free(self.files[index].name);
        self.gpa.free(self.files[index].bytes);
        self.files[index] = .{ .name = own, .bytes = bytes };
    }
};

fn note(io: Io, comptime format: []const u8, args: anytype) void {
    var buffer: [1024]u8 = undefined;
    const text = std.fmt.bufPrint(&buffer, "zdepict: " ++ format ++ "\n", args) catch return;
    Io.File.stderr().writeStreamingAll(io, text) catch {};
}

/// Opens `target`, a page or an address, in the browser: the one the
/// environment names as `ZDEPICT_BROWSER`, else the system's. Returns the
/// opener, to be waited for.
pub fn openInBrowser(io: Io, environ: *const std.process.Environ.Map, target: []const u8) !std.process.Child {
    const system: []const []const u8 = switch (@import("builtin").os.tag) {
        .macos => &.{ "open", target },
        .windows => &.{ "cmd", "/c", "start", "", target },
        else => &.{ "xdg-open", target },
    };
    const chosen = environ.get("ZDEPICT_BROWSER") orelse "";
    // Standard output is the assistant's: what the opener says stays off it.
    return std.process.spawn(io, .{
        .argv = if (chosen.len > 0) &.{ chosen, target } else system,
        .stdin = .ignore,
        .stdout = .ignore,
        .stderr = .ignore,
    });
}

fn reap(io: Io, given: std.process.Child) void {
    var child = given;
    _ = child.wait(io) catch {};
}

// ---------------------------------------------------------------------
// Toward the browser.
// ---------------------------------------------------------------------

fn acceptAll(bridge: *Bridge, given: Io.net.Server) void {
    var server = given;
    while (true) {
        const stream = server.accept(bridge.io) catch |err| switch (err) {
            error.Canceled => return,
            else => {
                // Out of something: what is open may end and give it back.
                Io.sleep(bridge.io, .fromMilliseconds(50), .awake) catch return;
                continue;
            },
        };
        const thread = std.Thread.spawn(.{}, connection, .{ bridge, stream }) catch {
            stream.close(bridge.io);
            continue;
        };
        thread.detach();
    }
}

fn connection(bridge: *Bridge, stream: Io.net.Stream) void {
    defer stream.close(bridge.io);
    var in_buffer: [16 * 1024]u8 = undefined;
    var out_buffer: [16 * 1024]u8 = undefined;
    var in = stream.reader(bridge.io, &in_buffer);
    var out = stream.writer(bridge.io, &out_buffer);
    var server: std.http.Server = .init(&in.interface, &out.interface);
    var request = server.receiveHead() catch return;
    respond(bridge, &request) catch {};
}

const PageJob = struct { page: u32, job: u32 };

const Route = union(enum) {
    /// The page itself.
    open,
    next: u32,
    bye: u32,
    /// The page has a job, and has done it.
    took: PageJob,
    done: PageJob,
    file: usize,
};

/// What a request's path asks for; null for one without the token, or that
/// asks for nothing there is.
fn route(token: []const u8, target: []const u8) ?Route {
    if (target.len < token.len + 2 or target[0] != '/' or target[token.len + 1] != '/') return null;
    if (!std.crypto.timing_safe.eql([32]u8, target[1..33].*, token[0..32].*)) return null;
    const rest = target[token.len + 2 ..];
    if (rest.len == 0) return .open;
    var parts = std.mem.splitScalar(u8, rest, '/');
    const what = std.meta.stringToEnum(enum { next, bye, took, done, file }, parts.first()) orelse return null;
    const page = std.fmt.parseInt(u32, parts.next() orelse return null, 10) catch return null;
    const last: ?u32 = if (parts.next()) |text| std.fmt.parseInt(u32, text, 10) catch return null else null;
    if (parts.next() != null) return null;
    return switch (what) {
        .next => if (last == null) .{ .next = page } else null,
        .bye => if (last == null) .{ .bye = page } else null,
        .took => .{ .took = .{ .page = page, .job = last orelse return null } },
        .done => .{ .done = .{ .page = page, .job = last orelse return null } },
        .file => .{ .file = last orelse return null },
    };
}

fn send(request: *std.http.Server.Request, status: std.http.Status, kind: []const u8, body: []const u8) !void {
    try request.respond(body, .{
        .status = status,
        .keep_alive = false,
        .extra_headers = &.{
            .{ .name = "content-type", .value = kind },
            .{ .name = "cache-control", .value = "no-store" },
            // The token is in the address of the page.
            .{ .name = "referrer-policy", .value = "no-referrer" },
            .{ .name = "x-content-type-options", .value = "nosniff" },
        },
    });
}

fn respond(bridge: *Bridge, request: *std.http.Server.Request) !void {
    const io = bridge.io;
    const gpa = bridge.gpa;
    const asked = route(&bridge.token, request.head.target) orelse return send(request, .not_found, "text/plain", "not found\n");
    const posts = asked == .took or asked == .done or asked == .bye;
    if (request.head.method != @as(std.http.Method, if (posts) .POST else .GET)) return send(request, .method_not_allowed, "text/plain", "");
    switch (asked) {
        .open => {
            const page = page: {
                bridge.mutex.lockUncancelable(io);
                defer bridge.mutex.unlock(io);
                // It counts once it asks for a job; the one before is over.
                bridge.page += 1;
                bridge.here = false;
                bridge.changed.broadcast(io);
                break :page bridge.page;
            };
            var path: [64]u8 = undefined;
            var out: Io.Writer.Allocating = .init(gpa);
            defer out.deinit();
            try html.write(&out.writer, "", &.{}, "", .{ .assistant = try std.fmt.bufPrint(&path, "/{s}/page/{d}", .{ &bridge.token, page }) });
            try send(request, .ok, "text/html; charset=utf-8", out.written());
        },
        .next => |page| {
            var job: ?[]u8 = null;
            defer if (job) |text| gpa.free(text);
            const stale = stale: {
                bridge.mutex.lockUncancelable(io);
                defer bridge.mutex.unlock(io);
                if (page != bridge.page) break :stale true;
                bridge.here = true;
                bridge.asking += 1;
                defer {
                    bridge.asking -= 1;
                    bridge.asked_at = .now(io, .awake);
                }
                bridge.changed.broadcast(io);
                const until = Bridge.seconds(poll_seconds).toDeadline(io);
                while (bridge.waiting == null and page == bridge.page and bridge.here) {
                    bridge.changed.waitTimeout(io, &bridge.mutex, until) catch break;
                }
                if (page != bridge.page) break :stale true;
                if (bridge.waiting) |text| {
                    job = try gpa.dupe(u8, text);
                    bridge.waiting = null;
                }
                break :stale false;
            };
            if (stale) return send(request, .gone, "text/plain", "");
            if (job) |text| return send(request, .ok, "application/json", text);
            try send(request, .no_content, "text/plain", "");
        },
        .bye => |page| {
            {
                bridge.mutex.lockUncancelable(io);
                defer bridge.mutex.unlock(io);
                if (page == bridge.page) bridge.here = false;
                bridge.changed.broadcast(io);
            }
            try send(request, .no_content, "text/plain", "");
        },
        .took => |took| {
            const right = right: {
                bridge.mutex.lockUncancelable(io);
                defer bridge.mutex.unlock(io);
                if (took.page != bridge.page or took.job != bridge.job) break :right false;
                bridge.taken = true;
                bridge.changed.broadcast(io);
                break :right true;
            };
            try send(request, if (right) .no_content else .gone, "text/plain", "");
        },
        .done => |done| {
            const picture = if (request.head.content_type) |kind| std.mem.startsWith(u8, kind, "image/png") else false;
            var buffer: [4096]u8 = undefined;
            const body = try request.readerExpectContinue(&buffer);
            const bytes = try body.allocRemaining(gpa, .limited(max_answer));
            const taken = taken: {
                bridge.mutex.lockUncancelable(io);
                defer bridge.mutex.unlock(io);
                // An answer nobody waits for any more is dropped.
                if (done.page != bridge.page or done.job != bridge.job or bridge.answer != null) break :taken false;
                bridge.answer = .{ .bytes = bytes, .picture = picture };
                bridge.changed.broadcast(io);
                break :taken true;
            };
            if (!taken) gpa.free(bytes);
            try send(request, .no_content, "text/plain", "");
        },
        .file => |index| {
            if (index >= bridge.files.len) return send(request, .not_found, "text/plain", "");
            const bytes = bytes: {
                bridge.mutex.lockUncancelable(io);
                defer bridge.mutex.unlock(io);
                break :bytes try gpa.dupe(u8, bridge.files[index].bytes);
            };
            defer gpa.free(bytes);
            try send(request, .ok, "application/octet-stream", bytes);
        },
    }
}

// ---------------------------------------------------------------------
// Toward the assistant.
// ---------------------------------------------------------------------

/// The protocol's revisions that open with `initialize`, the newest first.
const legacy_versions = [_][]const u8{ "2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05" };
/// The revision whose every request names its version.
const modern_version = "2026-07-28";
const meta_version = "io.modelcontextprotocol/protocolVersion";
const meta_capabilities = "io.modelcontextprotocol/clientCapabilities";

const instructions =
    \\zdepict shows a molecular structure in a viewer in the user's browser. The user and you share that one view: the user can turn it, click on residues and change settings at any time, so read get_state (or get_picture) again rather than rely on what you set before. A residue the user clicked is "picked" there: that is what "this residue" means.
    \\
    \\Open a structure with open_structure, then change what is shown with run_commands, and look at the result with get_picture before you say what it shows. Commands are the viewer's own; the command help lists them all and how a selection is written. To give the user a file, get_state has the zdepict command line that draws the same picture, and a link to the same view.
    \\
    \\When the user asks how or where to do something in the viewer themselves, show them: run the command where with the control's name, which highlights it on their page until they use it, and say in words what to do with it. Highlight one control at a time, and do not change the setting for them unless they ask. The highlight is on the page only, not in get_picture.
;

const tools = .{
    .{
        .name = "open_structure",
        .title = "Open a structure",
        .description = "Opens a structure in the shared viewer (and the viewer in the browser, where it is not open yet), in place of the one there. Give either path or id. Returns what get_state returns.",
        .inputSchema = .{
            .type = "object",
            .properties = .{
                .path = .{ .type = "string", .description = "A file on this computer: PDBx/mmCIF, BinaryCIF, PDB, GROMACS .gro, SDF/molfile, MOL2 or XYZ, plain or compressed with gzip or Zstandard. An absolute path is safest." },
                .id = .{ .type = "string", .description = "An entry for the browser to fetch from its public archive: a PDB ID (4hhb), a UniProt accession for its AlphaFold model (P69905), or a chemical component (ATP, ccd:A1BJI). Or a molecule written as SMILES, which is given a 3D shape and not fetched: smiles:CCO, with a name after a space where it has one; smiles2d:CCO draws it flat. Or dna:GATTACA, an ideal B-DNA duplex of that sequence." },
                .trajectory = .{ .type = "string", .description = "An .xtc, .trr, .dcd or AMBER .nc file of the structure at path, or of the one that is open when path and id are left out." },
                .add = .{ .type = "boolean", .description = "Draw it together with what is open, as structure #2, #3 and on, instead of in its place. The command align then lays them over the first. Default false." },
                .picture = .{ .type = "boolean", .description = "Also return a picture of it. Default false." },
            },
            .additionalProperties = false,
        },
        .annotations = .{ .readOnlyHint = false, .destructiveHint = false, .idempotentHint = true, .openWorldHint = true },
    },
    .{
        .name = "run_commands",
        .title = "Run viewer commands",
        .description =
        \\Runs commands of the viewer in order, as if typed on its command line, and returns what each one said. Common ones:
        \\  style cartoon | surface | backbone | atoms, look toon | soft | hatch | sticker, color chain | element | plddt (a wrong value is answered with the list of right ones)
        \\  paint /A:10-20 orange, sticks within 4 of :HEM, spotlight :HEM (the rest fades), stylewhere /B surface, hide /A:1-20 (or :SO4,PEG; show /A brings it back, show alone all), chaincolor A #4a7cd0, chainstyle B hidden, through 0.4 (see-through surface), background white
        \\  focus :HEM (centre and enlarge; of several copies name one by its chain, /E), focus off, turn 0,90,0 (degrees, as seen), zoom 2, reset, defaults, clear
        \\  add 1hho (another structure together with what is open), align (each laid over the first, with the RMSD), hide #2, show #2, remove 2, chaincolor *#2 red; in a selection #2/A is chain A of the second
        \\  residues within 4 of :HEM (names them), list (chains, ligands, assemblies), assembly 1, frame 10, spin on
        \\  label /A:87 (names it in the picture), label /A:87 = proximal His, label :HEM @2,-1 (its middle that many letter heights away), unlabel, legend top-right, scalebar auto, labelsize 24, edit on (2D: the view holds still for the user to drag the labels)
        \\  where fog, where look hatch, where chain A, where snapshot (opens the panel with that control and highlights it for the user; where alone lists every control, where off ends it)
        \\  help (every command, and how selections are written), help transparent (the controls and commands for something, by any words)
        \\Selections: /chain, :number, :from-to, :NAME, @atom, joined as /A:10-20@CA; protein, nucleic, ligand, ion; helix, strand, coil; within 4 of <selection>; ~ & | and parentheses.
        ,
        .inputSchema = .{
            .type = "object",
            .properties = .{
                .commands = .{ .type = "array", .items = .{ .type = "string" }, .minItems = 1, .description = "One command each." },
                .picture = .{ .type = "boolean", .description = "Also return a picture of the view after them. Default false." },
            },
            .required = .{"commands"},
            .additionalProperties = false,
        },
        .annotations = .{ .readOnlyHint = false, .destructiveHint = false, .idempotentHint = false, .openWorldHint = true },
    },
    .{
        .name = "get_state",
        .title = "Read the viewer's state",
        .description = "What the shared viewer shows now, the user's own changes included: the file and what it holds (chains, ligands, assemblies), the residue the user has picked, the view, the trajectory's frame, the labels, legend and scale bar and where each lies on the page, the zdepict command that draws the same picture, and a link to the view.",
        .inputSchema = .{ .type = "object", .additionalProperties = false },
        .annotations = .{ .readOnlyHint = true, .openWorldHint = false },
    },
    .{
        .name = "get_picture",
        .title = "Look at the viewer",
        .description = "A PNG of the shared view as the user sees it now.",
        .inputSchema = .{
            .type = "object",
            .properties = .{
                .size = .{ .type = "integer", .minimum = 128, .maximum = 2048, .description = "The longer side, in pixels. Default 1024." },
            },
            .additionalProperties = false,
        },
        .annotations = .{ .readOnlyHint = true, .openWorldHint = false },
    },
};

const Session = struct {
    bridge: *Bridge,
    /// `initialize` was answered: requests need not name their version.
    initialized: bool = false,
};

const Code = struct {
    const parse = -32700;
    const request = -32600;
    const method = -32601;
    const params = -32602;
    const version = -32022;
};

/// `{}` in JSON, where an empty tuple is `[]`.
const Empty = struct {};

const Json = std.json.Stringify;
const Value = std.json.Value;

/// Serves until standard input ends. Does not return.
pub fn serve(io: Io, gpa: Allocator, environ: *const std.process.Environ.Map) u8 {
    var raw: [16]u8 = undefined;
    io.randomSecure(&raw) catch |err| {
        note(io, "no random numbers for the page's address: {s}", .{@errorName(err)});
        return 1;
    };
    var bridge: Bridge = .{ .io = io, .gpa = gpa, .environ = environ, .token = std.fmt.bytesToHex(raw, .lower) };
    const address: Io.net.IpAddress = .{ .ip4 = .loopback(0) };
    const server = address.listen(io, .{}) catch |err| {
        note(io, "cannot listen on the loopback address: {s}", .{@errorName(err)});
        return 1;
    };
    bridge.port = server.socket.address.getPort();
    const thread = std.Thread.spawn(.{}, acceptAll, .{ &bridge, server }) catch |err| {
        note(io, "cannot start the viewer's server: {s}", .{@errorName(err)});
        return 1;
    };
    thread.detach();

    var session: Session = .{ .bridge = &bridge };
    talk(io, gpa, &session) catch |err| {
        note(io, "the assistant's connection failed: {s}", .{@errorName(err)});
        std.process.exit(1);
    };
    // The page's connections are still open, in threads of their own.
    std.process.exit(0);
}

fn talk(io: Io, gpa: Allocator, session: *Session) !void {
    var in_buffer: [64 * 1024]u8 = undefined;
    var in = Io.File.stdin().readerStreaming(io, &in_buffer);
    while (true) {
        var line: Io.Writer.Allocating = .init(gpa);
        defer line.deinit();
        _ = try in.interface.streamDelimiterEnding(&line.writer, '\n');
        // The delimiter is left in place; at the end there is none.
        const ended = if (in.interface.takeByte()) |_| false else |err| switch (err) {
            error.EndOfStream => true,
            else => |e| return e,
        };
        const text = std.mem.trim(u8, line.written(), " \t\r\n");
        if (text.len > 0) {
            var arena: std.heap.ArenaAllocator = .init(gpa);
            defer arena.deinit();
            if (try answerTo(session, arena.allocator(), text)) |reply| {
                try Io.File.stdout().writeStreamingAll(io, reply);
                try Io.File.stdout().writeStreamingAll(io, "\n");
            }
        }
        if (ended) return;
    }
}

/// The line that answers the message `text`; null where none is due.
fn answerTo(session: *Session, arena: Allocator, text: []const u8) !?[]const u8 {
    var out: Io.Writer.Allocating = .init(arena);
    const message = std.json.parseFromSliceLeaky(Value, arena, text, .{}) catch {
        try failure(&out.writer, .null, Code.parse, "not JSON");
        return out.written();
    };
    // Revision 2025-03-26 may send several at once.
    if (message == .array and message.array.items.len > 0) {
        for (message.array.items) |one| {
            const reply = try answerOne(session, arena, one) orelse continue;
            try out.writer.writeByte(if (out.written().len == 0) '[' else ',');
            try out.writer.writeAll(reply);
        }
        if (out.written().len == 0) return null;
        try out.writer.writeByte(']');
        return out.written();
    }
    return answerOne(session, arena, message);
}

fn failure(w: *Io.Writer, id: Value, code: i32, message: []const u8) !void {
    try Json.value(.{ .jsonrpc = "2.0", .id = id, .@"error" = .{ .code = code, .message = message } }, .{}, w);
}

fn field(value: ?Value, name: []const u8) ?Value {
    const given = value orelse return null;
    return if (given == .object) given.object.get(name) else null;
}

fn string(value: ?Value) ?[]const u8 {
    const given = value orelse return null;
    return if (given == .string) given.string else null;
}

fn answerOne(session: *Session, arena: Allocator, message: Value) !?[]const u8 {
    var out: Io.Writer.Allocating = .init(arena);
    const w = &out.writer;
    const method = string(field(message, "method")) orelse {
        // An answer, to a question this server never asks.
        if (field(message, "result") != null or field(message, "error") != null) return null;
        try failure(w, .null, Code.request, "not a request");
        return out.written();
    };
    const id = field(message, "id") orelse return null;
    if (id != .string and id != .integer) {
        try failure(w, .null, Code.request, "the id is neither a string nor an integer");
        return out.written();
    }
    const params = field(message, "params");

    const eql = std.mem.eql;
    if (eql(u8, method, "initialize")) {
        const wanted = string(field(params, "protocolVersion")) orelse "";
        const version = for (legacy_versions) |known| {
            if (eql(u8, known, wanted)) break known;
        } else legacy_versions[0];
        session.initialized = true;
        try Json.value(.{ .jsonrpc = "2.0", .id = id, .result = .{
            .protocolVersion = version,
            .capabilities = .{ .tools = Empty{} },
            .serverInfo = server_info,
            .instructions = instructions,
        } }, .{ .emit_null_optional_fields = false }, w);
        return out.written();
    }

    const meta = field(params, "_meta");
    const named = string(field(meta, meta_version));
    const modern = named != null;
    if (named) |version| {
        if (!eql(u8, version, modern_version)) {
            try Json.value(.{ .jsonrpc = "2.0", .id = id, .@"error" = .{
                .code = Code.version,
                .message = "Unsupported protocol version",
                .data = .{ .supported = .{modern_version} ++ legacy_versions, .requested = version },
            } }, .{}, w);
            return out.written();
        }
        const capabilities = field(meta, meta_capabilities);
        if (capabilities == null or capabilities.? != .object) {
            try failure(w, id, Code.params, "_meta lacks " ++ meta_capabilities);
            return out.written();
        }
    } else if (!session.initialized and !eql(u8, method, "ping")) {
        try failure(w, id, Code.params, "_meta lacks " ++ meta_version ++ ", and there was no initialize");
        return out.written();
    }

    var json: Json = .{ .writer = w, .options = .{} };
    if (modern and eql(u8, method, "server/discover")) {
        try begin(&json, id, true);
        try entry(&json, "supportedVersions", .{modern_version} ++ legacy_versions);
        try entry(&json, "capabilities", .{ .tools = Empty{} });
        try entry(&json, "instructions", instructions);
        try entry(&json, "ttlMs", 3600000);
        try entry(&json, "cacheScope", "public");
    } else if (!modern and eql(u8, method, "ping")) {
        try begin(&json, id, false);
    } else if (eql(u8, method, "tools/list")) {
        try begin(&json, id, modern);
        try entry(&json, "tools", tools);
        if (modern) {
            try entry(&json, "ttlMs", 3600000);
            try entry(&json, "cacheScope", "public");
        }
    } else if (eql(u8, method, "tools/call")) {
        const name = string(field(params, "name")) orelse {
            try failure(w, id, Code.params, "tools/call without a name");
            return out.written();
        };
        const tool = std.meta.stringToEnum(Tool, name) orelse {
            try failure(w, id, Code.params, try std.fmt.allocPrint(arena, "Unknown tool: {s}", .{name}));
            return out.written();
        };
        const given = field(params, "arguments");
        if (given) |arguments| if (arguments != .object) {
            try failure(w, id, Code.params, "the arguments are not an object");
            return out.written();
        };
        const result = try call(session.bridge, arena, tool, given);
        try begin(&json, id, modern);
        try json.objectField("content");
        try json.beginArray();
        if (result.text.len > 0) try json.write(.{ .type = "text", .text = result.text });
        if (result.picture) |data| try json.write(.{ .type = "image", .data = data, .mimeType = "image/png" });
        try json.endArray();
        try entry(&json, "isError", result.failed);
    } else {
        try failure(w, id, Code.method, try std.fmt.allocPrint(arena, "Method not found: {s}", .{method}));
        return out.written();
    }
    try json.endObject();
    try json.endObject();
    return out.written();
}

const server_info = .{ .name = "zdepict", .title = "zdepict viewer", .version = build_options.version };

/// Opens an answer up to the fields of its result.
fn begin(json: *Json, id: Value, modern: bool) !void {
    try json.beginObject();
    try entry(json, "jsonrpc", "2.0");
    try entry(json, "id", id);
    try json.objectField("result");
    try json.beginObject();
    if (!modern) return;
    try entry(json, "resultType", "complete");
    try entry(json, "_meta", .{ .@"io.modelcontextprotocol/serverInfo" = server_info });
}

fn entry(json: *Json, name: []const u8, value: anytype) !void {
    try json.objectField(name);
    try json.write(value);
}

const Tool = enum { open_structure, run_commands, get_state, get_picture };

const Result = struct {
    text: []const u8 = "",
    /// A PNG in base64.
    picture: ?[]const u8 = null,
    failed: bool = false,

    fn wrong(arena: Allocator, comptime format: []const u8, args: anytype) !Result {
        return .{ .text = try std.fmt.allocPrint(arena, format, args), .failed = true };
    }
};

/// Runs a tool. What goes wrong is told to the assistant in the result.
fn call(bridge: *Bridge, arena: Allocator, tool: Tool, given: ?Value) !Result {
    return act(bridge, arena, tool, given) catch |err| switch (err) {
        error.OutOfMemory, error.Canceled => |e| return e,
        error.NoPage => .wrong(arena, "The viewer did not open in the browser within {d} seconds. Ask the user to open http://127.0.0.1:{d}/{s}/ and try again.", .{ open_seconds, bridge.port, &bridge.token }),
        error.PageGone => .wrong(arena, "The viewer's page was closed or loaded again meanwhile, and what it showed is gone. Open the structure again with open_structure.", .{}),
        error.NoAnswer => .wrong(arena, "The viewer did not answer within {d} seconds. The structure may be too large, or the browser may have put the page to sleep: ask the user to bring it to the front.", .{job_seconds}),
        else => .wrong(arena, "{s}", .{@errorName(err)}),
    };
}

fn act(bridge: *Bridge, arena: Allocator, tool: Tool, given: ?Value) !Result {
    const allowed: []const []const u8 = switch (tool) {
        .open_structure => &.{ "path", "id", "trajectory", "add", "picture" },
        .run_commands => &.{ "commands", "picture" },
        .get_state => &.{},
        .get_picture => &.{"size"},
    };
    if (given) |arguments| for (arguments.object.keys()) |key| {
        for (allowed) |known| {
            if (std.mem.eql(u8, key, known)) break;
        } else return .wrong(arena, "{s} takes no argument {s}", .{ @tagName(tool), key });
    };
    const wants_picture = if (field(given, "picture")) |value| switch (value) {
        .bool => |on| on,
        .null => false,
        else => return .wrong(arena, "picture is true or false", .{}),
    } else false;

    var result: Result = switch (tool) {
        .get_picture => {
            const size: i64 = if (field(given, "size")) |value| switch (value) {
                .integer => |n| n,
                .null => 1024,
                else => return .wrong(arena, "size is a whole number of pixels", .{}),
            } else 1024;
            if (size < 128 or size > 2048) return .wrong(arena, "size is from 128 to 2048", .{});
            return pictureOf(bridge, arena, size);
        },
        .get_state => try told(bridge, arena, try bridge.ask(arena, "\"kind\":\"state\"", .{})),
        .run_commands => commands: {
            const list = field(given, "commands") orelse return .wrong(arena, "commands is missing: an array of commands, such as [\"style surface\", \"focus :HEM\"]", .{});
            if (list != .array or list.array.items.len == 0) return .wrong(arena, "commands is an array of at least one command", .{});
            for (list.array.items) |one| if (one != .string) return .wrong(arena, "every command is a string", .{});
            break :commands try said(bridge, arena, try bridge.ask(arena, "\"kind\":\"run\",\"commands\":{f}", .{std.json.fmt(list, .{})}));
        },
        .open_structure => try open(bridge, arena, given),
    };
    if (wants_picture and !result.failed) {
        const picture = try pictureOf(bridge, arena, 1024);
        if (picture.failed) result.text = try std.fmt.allocPrint(arena, "{s}\n\nNo picture: {s}", .{ result.text, picture.text }) else result.picture = picture.picture;
    }
    return result;
}

fn open(bridge: *Bridge, arena: Allocator, given: ?Value) !Result {
    var texts: [3]?[]const u8 = undefined;
    for ([_][]const u8{ "path", "id", "trajectory" }, &texts) |name, *text| {
        const value = field(given, name) orelse Value.null;
        if (value != .null and value != .string) return .wrong(arena, "{s} is a string", .{name});
        text.* = if (string(value)) |found| if (found.len > 0) found else null else null;
    }
    const path, const id, const trajectory = texts;
    const add = if (field(given, "add")) |value| switch (value) {
        .bool => |on| on,
        .null => false,
        else => return .wrong(arena, "add is true or false", .{}),
    } else false;
    if (add and trajectory != null) return .wrong(arena, "a trajectory goes with one structure alone: leave out add", .{});
    if (path != null and id != null) return .wrong(arena, "give path or id, not both", .{});
    if (id) |wanted| {
        if (trajectory != null) return .wrong(arena, "a trajectory goes with a path: open the entry first, then its trajectory alone", .{});
        return told(bridge, arena, try bridge.ask(arena, "\"kind\":\"open\",\"add\":{},\"id\":{f}", .{ add, std.json.fmt(wanted, .{}) }));
    }
    if (path == null and trajectory == null) return .wrong(arena, "give a path or an id", .{});
    var names: [2][]const u8 = .{ "", "" };
    for ([_]?[]const u8{ path, trajectory }, &names, 0..) |one, *name, index| {
        const from = one orelse continue;
        const bytes = Io.Dir.cwd().readFileAlloc(bridge.io, from, bridge.gpa, .limited(zdepict.input.max_bytes)) catch |err|
            return .wrong(arena, "cannot read {s}: {s}", .{ from, switch (err) {
                error.FileNotFound => "there is no such file (a relative path starts where the assistant's program was started)",
                error.IsDir => "it is a directory",
                else => @errorName(err),
            } });
        name.* = std.fs.path.basename(from);
        try bridge.keep(index, name.*, bytes);
    }
    return told(bridge, arena, try bridge.ask(arena, "\"kind\":\"open\",\"add\":{},\"files\":{f}", .{ add, std.json.fmt(names, .{}) }));
}

/// The page's answer as it is, or the error it tells of.
fn told(bridge: *Bridge, arena: Allocator, answer: Answer) !Result {
    defer bridge.gpa.free(answer.bytes);
    const value = std.json.parseFromSliceLeaky(Value, arena, answer.bytes, .{ .allocate = .alloc_always }) catch return .wrong(arena, "the viewer's answer makes no sense", .{});
    if (string(field(value, "error"))) |why| return .wrong(arena, "{s}", .{why});
    return .{ .text = try std.fmt.allocPrint(arena, "{f}", .{std.json.fmt(value, .{ .whitespace = .indent_1 })}) };
}

/// What each command said, as a transcript.
fn said(bridge: *Bridge, arena: Allocator, answer: Answer) !Result {
    defer bridge.gpa.free(answer.bytes);
    const Said = struct { command: []const u8, said: []const u8, bad: bool };
    const Page = struct { @"error": ?[]const u8 = null, said: []const Said = &.{} };
    const page = std.json.parseFromSliceLeaky(Page, arena, answer.bytes, .{ .ignore_unknown_fields = true, .allocate = .alloc_always }) catch return .wrong(arena, "the viewer's answer makes no sense", .{});
    if (page.@"error") |why| return .wrong(arena, "{s}", .{why});
    var out: Io.Writer.Allocating = .init(arena);
    var failed = false;
    for (page.said) |one| {
        failed = failed or one.bad;
        try out.writer.print("> {s}\n{s}{s}\n", .{ one.command, if (one.bad) "ERROR: " else "", if (one.said.len > 0) one.said else "done" });
    }
    return .{ .text = out.written(), .failed = failed };
}

fn pictureOf(bridge: *Bridge, arena: Allocator, size: i64) !Result {
    const answer = try bridge.ask(arena, "\"kind\":\"picture\",\"size\":{d}", .{size});
    if (!answer.picture) return told(bridge, arena, answer);
    defer bridge.gpa.free(answer.bytes);
    const encoder = std.base64.standard.Encoder;
    const data = try arena.alloc(u8, encoder.calcSize(answer.bytes.len));
    return .{ .picture = encoder.encode(data, answer.bytes) };
}

test "only a path with the token leads anywhere" {
    const token = "0123456789abcdef0123456789abcdef";
    try std.testing.expectEqual(Route.open, route(token, "/" ++ token ++ "/").?);
    try std.testing.expectEqual(Route{ .next = 3 }, route(token, "/" ++ token ++ "/next/3").?);
    try std.testing.expectEqual(Route{ .file = 1 }, route(token, "/" ++ token ++ "/file/3/1").?);
    try std.testing.expectEqual(Route{ .done = .{ .page = 2, .job = 7 } }, route(token, "/" ++ token ++ "/done/2/7").?);
    for ([_][]const u8{ "/", "", "/" ++ token, "/0123456789abcdef0123456789abcdee/", "/" ++ token ++ "/next", "/" ++ token ++ "/next/x", "/" ++ token ++ "/next/1/2", "/" ++ token ++ "/../etc/passwd", "/" ++ token ++ "/done/2" }) |bad| {
        try std.testing.expectEqual(null, route(token, bad));
    }
}

/// The answer to `text` of a session that never reaches a page.
fn expectAnswer(session: *Session, text: []const u8, wanted: []const []const u8) !void {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const reply = try answerTo(session, arena.allocator(), text) orelse return std.testing.expectEqual(0, wanted.len);
    try std.testing.expect(wanted.len > 0);
    // One line, and JSON.
    try std.testing.expectEqual(null, std.mem.indexOfScalar(u8, reply, '\n'));
    _ = try std.json.parseFromSliceLeaky(Value, arena.allocator(), reply, .{});
    for (wanted) |part| if (std.mem.indexOf(u8, reply, part) == null) {
        std.debug.print("no {s} in {s}\n", .{ part, reply });
        return error.TestUnexpectedResult;
    };
}

test "an assistant of either era is answered" {
    const environ: std.process.Environ.Map = .init(std.testing.allocator);
    var bridge: Bridge = .{ .io = std.testing.io, .gpa = std.testing.allocator, .environ = &environ, .token = @splat('0') };
    const meta = "\"_meta\":{\"io.modelcontextprotocol/protocolVersion\":\"2026-07-28\",\"io.modelcontextprotocol/clientCapabilities\":{}}";

    var modern: Session = .{ .bridge = &bridge };
    try expectAnswer(&modern, "{\"jsonrpc\":\"2.0\",\"id\":\"a\",\"method\":\"server/discover\",\"params\":{" ++ meta ++ "}}", &.{ "\"id\":\"a\"", "\"resultType\":\"complete\"", "\"supportedVersions\":[\"2026-07-28\"", "\"ttlMs\"" });
    try expectAnswer(&modern, "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/list\",\"params\":{" ++ meta ++ "}}", &.{ "\"name\":\"run_commands\"", "\"cacheScope\":\"public\"" });
    try expectAnswer(&modern, "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/list\"}", &.{"-32602"});
    try expectAnswer(&modern, "{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"tools/list\",\"params\":{\"_meta\":{\"io.modelcontextprotocol/protocolVersion\":\"1900-01-01\"}}}", &.{ "-32022", "\"requested\":\"1900-01-01\"" });

    var legacy: Session = .{ .bridge = &bridge };
    try expectAnswer(&legacy, "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2025-06-18\",\"capabilities\":{}}}", &.{ "\"protocolVersion\":\"2025-06-18\"", "\"tools\":{}" });
    try expectAnswer(&legacy, "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}", &.{});
    try expectAnswer(&legacy, "[{\"jsonrpc\":\"2.0\",\"id\":5,\"method\":\"ping\"},{\"jsonrpc\":\"2.0\",\"id\":6,\"method\":\"nothing\"}]", &.{ "[{\"jsonrpc\":\"2.0\",\"id\":5,\"result\":{}},", "-32601" });
    try expectAnswer(&legacy, "{\"jsonrpc\":\"2.0\",\"id\":7,\"method\":\"tools/call\",\"params\":{\"name\":\"nope\"}}", &.{ "-32602", "Unknown tool: nope" });
    try expectAnswer(&legacy, "{\"jsonrpc\":\"2.0\",\"id\":8,\"method\":\"tools/call\",\"params\":{\"name\":\"open_structure\",\"arguments\":{\"path\":\"/no/such/file.cif\"}}}", &.{ "\"isError\":true", "there is no such file" });
    try expectAnswer(&legacy, "{\"jsonrpc\":\"2.0\",\"id\":9,\"method\":\"tools/call\",\"params\":{\"name\":\"run_commands\",\"arguments\":{\"commands\":[]}}}", &.{"\"isError\":true"});
    try expectAnswer(&legacy, "not json", &.{"-32700"});
}
