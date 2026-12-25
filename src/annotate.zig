//! Labels, a legend and a scale bar for a picture of a structure: what
//! `--label`, `--legend` and `--scale-bar` ask for, laid out as an
//! `overlay.Overlay` in the picture's pixels.

const std = @import("std");
const structure = @import("structure.zig");
const select = @import("select.zig");
const style = @import("style.zig");
const scene = @import("scene.zig");
const orient = @import("orient.zig");
const text = @import("text.zig");
const layout = @import("layout.zig");
const overlay = @import("overlay.zig");

const Allocator = std.mem.Allocator;
const Rgb = style.Rgb;

/// One `--label`: what it names, what it says, and where it goes.
pub const Label = struct {
    selection: []const u8,
    /// The text; `null` for the name of what it names.
    text: ?[]const u8 = null,
    /// Where the middle of the label lies from what it names, in units of
    /// the letters' size, x right and y down; `null` to place it so that
    /// it covers as little as it can.
    offset: ?[2]f32 = null,

    /// Reads `<selection>[=<text>][@<dx>,<dy>]`. The text is what follows
    /// the last `=` whose left side is a selection, so that `b>=70` and
    /// `b>=70=confident` both read; an offset may close either.
    pub fn parse(value: []const u8, valid: *const fn ([]const u8) bool) ?Label {
        var rest = value;
        var offset: ?[2]f32 = null;
        if (std.mem.lastIndexOfScalar(u8, rest, '@')) |at| {
            if (parseOffset(rest[at + 1 ..])) |o| {
                offset = o;
                rest = rest[0..at];
            }
        }
        var end = rest.len;
        while (std.mem.lastIndexOfScalar(u8, rest[0..end], '=')) |at| : (end = at) {
            if (at > 0 and valid(rest[0..at])) {
                const said = rest[at + 1 ..];
                return .{ .selection = rest[0..at], .text = if (said.len > 0) said else null, .offset = offset };
            }
        }
        if (!valid(rest)) return null;
        return .{ .selection = rest, .offset = offset };
    }
};

fn parseOffset(s: []const u8) ?[2]f32 {
    const comma = std.mem.indexOfScalar(u8, s, ',') orelse return null;
    const x = std.fmt.parseFloat(f32, s[0..comma]) catch return null;
    const y = std.fmt.parseFloat(f32, s[comma + 1 ..]) catch return null;
    if (!std.math.isFinite(x) or !std.math.isFinite(y) or @abs(x) > 1000 or @abs(y) > 1000) return null;
    return .{ x, y };
}

pub const Corner = enum {
    @"top-left",
    @"top-right",
    @"bottom-left",
    @"bottom-right",

    pub fn parse(s: []const u8) ?Corner {
        return std.meta.stringToEnum(Corner, s);
    }

    fn right(self: Corner) bool {
        return self == .@"top-right" or self == .@"bottom-right";
    }

    fn bottom(self: Corner) bool {
        return self == .@"bottom-left" or self == .@"bottom-right";
    }
};

/// Where the legend or the scale bar goes: in a corner, or with the top
/// left of its box at fractions of the picture's width and height.
pub const Place = union(enum) {
    corner: Corner,
    at: [2]f32,

    /// Reads a corner's name, or `<x>,<y>` with each from 0 to 1.
    pub fn parse(s: []const u8) ?Place {
        if (Corner.parse(s)) |corner| return .{ .corner = corner };
        const comma = std.mem.indexOfScalar(u8, s, ',') orelse return null;
        const x = std.fmt.parseFloat(f32, std.mem.trim(u8, s[0..comma], " ")) catch return null;
        const y = std.fmt.parseFloat(f32, std.mem.trim(u8, s[comma + 1 ..], " ")) catch return null;
        if (!(x >= 0 and x <= 1 and y >= 0 and y <= 1)) return null;
        return .{ .at = .{ x, y } };
    }

    /// A corner as its name, a place as `[x, y]`.
    pub fn jsonStringify(self: Place, json: anytype) !void {
        switch (self) {
            .corner => |corner| try json.write(@tagName(corner)),
            .at => |at| try json.write(at),
        }
    }

    /// The top left of a box `w` by `h` put here in a picture `width` by
    /// `height`, kept inside it; a corner leaves `margin` around it.
    fn topLeft(self: Place, w: f32, h: f32, width: f32, height: f32, margin: f32) [2]f32 {
        return switch (self) {
            .corner => |corner| .{
                if (corner.right()) width - margin - w else margin,
                if (corner.bottom()) height - margin - h else margin,
            },
            .at => |at| .{
                std.math.clamp(at[0] * width, 0, @max(width - w, 0)),
                std.math.clamp(at[1] * height, 0, @max(height - h, 0)),
            },
        };
    }
};

/// What is asked for, with the defaults it has.
pub const Asked = struct {
    labels: []const Label = &.{},
    /// Size of the letters, in pixels to the em; `null` for one that fits
    /// the picture.
    size: ?f32 = null,
    color: ?Rgb = null,
    legend: ?Place = null,
    /// The length of the scale bar in Angstroms, 0 for a round one that
    /// fits; `null` for none.
    scale_bar: ?f32 = null,
    /// Where the scale bar goes; `null` for the bottom left, or the bottom
    /// right where the legend is at the bottom left.
    scale_bar_at: ?Place = null,

    pub fn any(self: Asked) bool {
        return self.labels.len > 0 or self.legend != null or self.scale_bar != null;
    }
};

/// How the picture was drawn: what the overlay is laid over.
pub const Picture = struct {
    /// `null` for a small molecule, which has a scale bar alone.
    model: ?*const structure.Structure,
    draw: style.Options,
    /// The style drawn, resolved.
    chosen: style.Style,
    view: orient.View,
    /// Where view-space (x, y) lies: (`origin[0] + x * scale`, `origin[1]
    /// - y * scale`).
    scale: f32,
    origin: [2]f32,
    width: u32,
    height: u32,
    /// The colour behind the picture, `null` where it is transparent.
    paper: ?Rgb,
    /// Whether several structures are drawn together, or an assembly:
    /// chains are named with their copy, as `A#2`.
    copies: bool = false,
};

/// What could not be drawn as asked, for the caller to say.
pub const Notes = struct {
    /// `--legend` for a colouring that has none (`residue`).
    no_legend: bool = false,
};

/// The size of letters that fits a picture `width` wide.
pub fn sizeFor(width: u32, height: u32) f32 {
    const short: f32 = @floatFromInt(@min(width, height));
    const long: f32 = @floatFromInt(@max(width, height));
    return std.math.clamp(0.5 * (0.026 * short + 0.02 * long), 9, 400);
}

/// Lays out what `asked` asks for over `picture` into `out`.
pub fn build(gpa: Allocator, picture: Picture, asked: Asked, out: *overlay.Overlay) Allocator.Error!Notes {
    var notes: Notes = .{};
    if (!asked.any()) return notes;
    const arena = out.arena.allocator();
    var scratch_state: std.heap.ArenaAllocator = .init(gpa);
    defer scratch_state.deinit();
    const scratch = scratch_state.allocator();

    const width: f32 = @floatFromInt(picture.width);
    const height: f32 = @floatFromInt(picture.height);
    const size = asked.size orelse sizeFor(picture.width, picture.height);
    const dark = if (picture.paper) |paper| luma(paper) < 0.45 else false;
    const ink: Rgb = asked.color orelse if (dark) .{ 0xee, 0xee, 0xee } else .{ 0x22, 0x22, 0x22 };
    const rim: Rgb = picture.paper orelse if (luma(ink) < 0.5) .{ 255, 255, 255 } else .{ 0, 0, 0 };
    const edge: Rgb = style.mix(ink, rim, 0.55);
    const margin = 0.8 * size;

    out.letters = size;
    var taken: std.ArrayList(layout.Box) = .empty;
    var legend_place: ?Place = null;
    if (asked.legend) |place| if (picture.model) |model| {
        const scheme = style.Scheme.init(picture.draw, model, picture.chosen);
        if (try legendOf(arena, model, picture, scheme)) |entries| {
            const box = try writeLegend(out, entries, place, size, width, height, margin, ink, rim, edge);
            try taken.append(scratch, box);
            try out.mark(.{ .role = .legend, .box = .{ box.x0, box.y0, box.x1, box.y1 } });
            legend_place = place;
        } else notes.no_legend = true;
    };
    if (asked.scale_bar) |given| {
        // Along the bottom, at the other side from a legend there.
        const right = if (legend_place) |p| p == .corner and p.corner == .@"bottom-left" else false;
        const place = asked.scale_bar_at orelse Place{ .corner = if (right) .@"bottom-right" else .@"bottom-left" };
        const box = try writeScaleBar(out, given, picture.scale, size, width, height, margin, place, ink, rim, arena);
        if (box) |b| {
            try taken.append(scratch, b);
            try out.mark(.{ .role = .scale, .box = .{ b.x0, b.y0, b.x1, b.y1 } });
        }
    }
    const model = picture.model orelse return notes;
    if (asked.labels.len == 0) return notes;

    // What the structure covers, from the atoms drawn.
    var field = try layout.Field.init(scratch, width, height, @max(3, size / 4));
    const passes = try scene.Passes.init(scratch, model, picture.draw, picture.chosen);
    const radius = picture.scale * @as(f32, switch (picture.chosen) {
        .surface, .atoms => 2.6,
        .sticks, .balls => 1.2,
        .putty => 2.6,
        else => 2.0,
    });
    const shown = try scratch.alloc(bool, model.atoms.len);
    var sum: [2]f32 = .{ 0, 0 };
    var count: f32 = 0;
    for (model.atoms, shown, 0..) |atom, *one, index| {
        one.* = !passes.hides(model, index) and !(atom.hetero and picture.draw.ligands == .none and picture.chosen != .atoms);
        if (!one.*) continue;
        const at = project(picture, atom.pos);
        field.mark(at, @max(radius, 1.5));
        sum = .{ sum[0] + at[0], sum[1] + at[1] };
        count += 1;
    }
    const middle: [2]f32 = if (count > 0) .{ sum[0] / count, sum[1] / count } else .{ width / 2, height / 2 };

    var requests: std.ArrayList(layout.Request) = .empty;
    var strings: std.ArrayList([]const u8) = .empty;
    var sizes: std.ArrayList(f32) = .empty;
    var which: std.ArrayList(u32) = .empty;
    for (asked.labels, 0..) |label, label_index| {
        const chosen = try select.lenientAtoms(scratch, model, label.selection, picture.draw.chain_ids);
        const unit = unitOf(label.selection);
        // The atoms of each thing labelled, summed: by residue, chain or
        // structure, in the order they come.
        var groups: std.AutoArrayHashMapUnmanaged(u64, Group) = .empty;
        var chains_seen: std.AutoArrayHashMapUnmanaged(u32, void) = .empty;
        for (model.atoms, chosen, shown) |atom, picked, visible| {
            if (!picked or !visible) continue;
            const key: u64 = switch (unit) {
                .residue => atom.group,
                .chain, .stretch => atom.chain,
                .model => model.copyOf(atom.chain),
            };
            const entry = try groups.getOrPut(scratch, key);
            if (!entry.found_existing) entry.value_ptr.* = .{ .first = atom };
            const at = project(picture, atom.pos);
            entry.value_ptr.sum = .{ entry.value_ptr.sum[0] + at[0], entry.value_ptr.sum[1] + at[1] };
            entry.value_ptr.count += 1;
            try chains_seen.put(scratch, atom.chain, {});
        }
        for (groups.values()) |group| {
            const anchor: [2]f32 = .{ group.sum[0] / group.count, group.sum[1] / group.count };
            if (!(anchor[0] >= 0 and anchor[0] <= width and anchor[1] >= 0 and anchor[1] <= height)) continue;
            const string = label.text orelse try defaultText(arena, model, picture, group.first, unit, chains_seen.count() > 1, std.mem.trim(u8, label.selection, " \t"));
            try strings.append(scratch, string);
            const own = if (unit == .residue or unit == .stretch) size else 1.25 * size;
            try sizes.append(scratch, own);
            try which.append(scratch, @intCast(label_index));
            try requests.append(scratch, .{
                .anchor = anchor,
                .size = .{ text.width(string, own) + 0.5 * own, 1.25 * own },
                .offset = if (label.offset) |o| .{ o[0] * size, o[1] * size } else null,
                .on = unit == .chain or unit == .model,
            });
        }
    }
    const placed = try layout.place(scratch, requests.items, &field, width, height, taken.items, middle);
    const thickness = @max(1, size / 14);
    for (placed) |p| {
        if (p.leader) |l| try out.add(.{ .line = .{ .a = l[0], .b = l[1], .thickness = thickness, .color = ink, .rim = rim } });
    }
    for (placed, strings.items, sizes.items, requests.items, which.items) |p, string, own, request, index| {
        try out.mark(.{ .role = .label, .index = index, .box = .{ p.box.x0, p.box.y0, p.box.x1, p.box.y1 }, .anchor = request.anchor });
        const center: [2]f32 = .{ (p.box.x0 + p.box.x1) / 2, (p.box.y0 + p.box.y1) / 2 };
        try out.add(.{ .text = .{
            .at = .{ center[0], center[1] + text.capHeight(own) / 2 },
            .size = own,
            .string = string,
            .color = ink,
            .rim = rim,
            .alignment = .middle,
        } });
    }
    return notes;
}

const Group = struct { first: structure.Atom, sum: [2]f32 = .{ 0, 0 }, count: f32 = 0 };

const Unit = enum { residue, stretch, chain, model };

/// What one label stands for: a whole structure where the selection names
/// structures alone (`#2`), a chain where it names chains alone (`/A`,
/// `#2/A,B`), the stretch of each chain where it names one range of
/// residues (`/A:100-290`, `:10-20`), else each residue.
fn unitOf(selection: []const u8) Unit {
    const s = std.mem.trim(u8, selection, " \t");
    var i: usize = 0;
    var models = false;
    if (i < s.len and s[i] == '#') {
        i += 1;
        while (i < s.len and (std.ascii.isDigit(s[i]) or s[i] == ',' or s[i] == '-')) i += 1;
        models = true;
    }
    if (i == s.len) return if (models) .model else .residue;
    if (s[i] == '/') {
        i += 1;
        const start = i;
        while (i < s.len and (std.ascii.isAlphanumeric(s[i]) or s[i] == ',' or s[i] == '*' or s[i] == '?')) i += 1;
        if (i == s.len) return if (i > start) .chain else .residue;
    }
    // One range, `:from-to`, and nothing after it.
    if (s[i] != ':') return .residue;
    const range = s[i + 1 ..];
    const dash = std.mem.indexOfScalarPos(u8, range, 1, '-') orelse return .residue;
    const from = std.fmt.parseInt(i32, range[0..dash], 10) catch return .residue;
    const to = std.fmt.parseInt(i32, range[dash + 1 ..], 10) catch return .residue;
    return if (to > from) .stretch else .residue;
}

/// `His87`, `HEM`, `A` or `1HHO`, as the unit says; a residue of a label
/// that names residues in several chains says which: `His87/A`.
fn defaultText(arena: Allocator, model: *const structure.Structure, picture: Picture, atom: structure.Atom, unit: Unit, chains: bool, selection: []const u8) Allocator.Error![]const u8 {
    switch (unit) {
        .model => {
            const k = model.copyOf(atom.chain);
            if (model.models.len >= k) return model.models[k - 1].id;
            return std.fmt.allocPrint(arena, "#{d}", .{k});
        },
        .chain => return chainName(arena, model, picture, atom.chain),
        .stretch => {
            const name = try chainName(arena, model, picture, atom.chain);
            const range = selection[std.mem.lastIndexOfScalar(u8, selection, ':').? + 1 ..];
            const dash = std.mem.indexOfScalarPos(u8, range, 1, '-').?;
            return std.fmt.allocPrint(arena, "{s}–{s}{s}{s}", .{ range[0..dash], range[dash + 1 ..], if (chains) "/" else "", if (chains) name else "" });
        },
        .residue => {
            const id = model.componentId(atom.comp_key);
            var name_buffer: [8]u8 = undefined;
            var name: []const u8 = id;
            if (!atom.hetero and id.len == 3 and id.len <= name_buffer.len) {
                name_buffer[0] = id[0];
                for (id[1..], 1..) |c, k| name_buffer[k] = std.ascii.toLower(c);
                name = name_buffer[0..3];
            }
            // A ligand is known by its id, unless its residues are named
            // one by one in a chain.
            var out: std.ArrayList(u8) = .empty;
            try out.appendSlice(arena, name);
            if (!atom.hetero) {
                try out.print(arena, "{d}", .{atom.number});
                if (atom.insertion > ' ') try out.append(arena, atom.insertion);
            }
            // A ligand's own chain id names nothing a reader knows.
            if (chains and !atom.hetero) try out.print(arena, "/{s}", .{try chainName(arena, model, picture, atom.chain)});
            return out.items;
        },
    }
}

fn chainName(arena: Allocator, model: *const structure.Structure, picture: Picture, ordinal: u32) Allocator.Error![]const u8 {
    const id = model.chainId(ordinal, picture.draw.chain_ids);
    if (!picture.copies) return id;
    return std.fmt.allocPrint(arena, "{s}#{d}", .{ id, model.copyOf(ordinal) });
}

fn project(picture: Picture, pos: [3]f32) [2]f32 {
    const p = picture.view.apply(pos);
    return .{ picture.origin[0] + p[0] * picture.scale, picture.origin[1] - p[1] * picture.scale };
}

fn luma(rgb: Rgb) f32 {
    return (0.299 * @as(f32, @floatFromInt(rgb[0])) + 0.587 * @as(f32, @floatFromInt(rgb[1])) + 0.114 * @as(f32, @floatFromInt(rgb[2]))) / 255;
}

const Entry = union(enum) {
    swatch: struct { color: Rgb, name: []const u8 },
    scale: struct { stops: []const Rgb, low: []const u8, high: []const u8, title: []const u8 },
};

/// The entries of a legend for how `scheme` colours, or `null` where it
/// has none to give.
fn legendOf(arena: Allocator, model: *const structure.Structure, picture: Picture, scheme: style.Scheme) Allocator.Error!?[]const Entry {
    var entries: std.ArrayList(Entry) = .empty;
    const most = 12;
    switch (scheme.by) {
        .auto, .chain, .entity, .model => {
            const by: style.ColorBy = if (scheme.by_model) .model else scheme.by;
            var seen: std.AutoArrayHashMapUnmanaged(u32, std.ArrayList(u8)) = .empty;
            var colors: std.AutoArrayHashMapUnmanaged(u32, Rgb) = .empty;
            for (model.chains, 0..) |c, index| {
                const key: u32 = switch (by) {
                    .entity => c.entity,
                    .model => model.copyOf(c.ordinal),
                    else => c.ordinal,
                };
                const entry = try seen.getOrPut(arena, key);
                if (!entry.found_existing) {
                    entry.value_ptr.* = .empty;
                    try colors.put(arena, key, scheme.chain(c, index));
                    switch (by) {
                        .model => {
                            const k = model.copyOf(c.ordinal);
                            try entry.value_ptr.appendSlice(arena, if (model.models.len >= k) model.models[k - 1].id else "");
                            continue;
                        },
                        .entity => {},
                        else => {
                            try entry.value_ptr.appendSlice(arena, try chainName(arena, model, picture, c.ordinal));
                            continue;
                        },
                    }
                } else if (by != .entity) continue;
                if (entry.value_ptr.items.len > 0) try entry.value_ptr.appendSlice(arena, ", ");
                try entry.value_ptr.appendSlice(arena, try chainName(arena, model, picture, c.ordinal));
            }
            for (seen.values(), colors.values(), 0..) |name, color, i| {
                if (i == most) {
                    try entries.append(arena, .{ .swatch = .{ .color = color, .name = "…" } });
                    break;
                }
                try entries.append(arena, .{ .swatch = .{ .color = color, .name = name.items } });
            }
        },
        .ss => {
            try entries.append(arena, .{ .swatch = .{ .color = style.ssColor(.helix, .protein), .name = "Helix" } });
            try entries.append(arena, .{ .swatch = .{ .color = style.ssColor(.strand, .protein), .name = "Strand" } });
            try entries.append(arena, .{ .swatch = .{ .color = style.ssColor(.coil, .protein), .name = "Coil" } });
            for (model.chains) |c| {
                if (c.residues.len > 0 and c.residues[0].kind == .nucleic) {
                    try entries.append(arena, .{ .swatch = .{ .color = style.ssColor(.coil, .nucleic), .name = "Nucleic acid" } });
                    break;
                }
            }
        },
        .plddt => {
            try entries.append(arena, .{ .swatch = .{ .color = style.plddt(95), .name = "Very high (pLDDT > 90)" } });
            try entries.append(arena, .{ .swatch = .{ .color = style.plddt(80), .name = "Confident (70–90)" } });
            try entries.append(arena, .{ .swatch = .{ .color = style.plddt(60), .name = "Low (50–70)" } });
            try entries.append(arena, .{ .swatch = .{ .color = style.plddt(40), .name = "Very low (< 50)" } });
        },
        .bfactor => {
            const stops = try arena.alloc(Rgb, 9);
            for (stops, 0..) |*s, i| s.* = scheme.onRamp(@as(f32, @floatFromInt(i)) / 8);
            try entries.append(arena, .{
                .scale = .{
                    .stops = stops,
                    // The ends that were given are written as they were given.
                    .low = if (scheme.ramp_range) |ends| try std.fmt.allocPrint(arena, "{d}", .{ends[0]}) else try std.fmt.allocPrint(arena, "{d:.0}", .{scheme.b_low}),
                    .high = if (scheme.ramp_range) |ends| try std.fmt.allocPrint(arena, "{d}", .{ends[1]}) else try std.fmt.allocPrint(arena, "{d:.0}", .{scheme.b_high}),
                    .title = "B-factor (Å²)",
                },
            });
        },
        .rainbow => {
            const stops = try arena.alloc(Rgb, 9);
            for (stops, 0..) |*s, i| s.* = scheme.onRamp(@as(f32, @floatFromInt(i)) / 8);
            if (scheme.ramp_range) |ends| {
                try entries.append(arena, .{ .scale = .{
                    .stops = stops,
                    .low = try std.fmt.allocPrint(arena, "{d}", .{ends[0]}),
                    .high = try std.fmt.allocPrint(arena, "{d}", .{ends[1]}),
                    .title = "Residue",
                } });
            } else try entries.append(arena, .{ .scale = .{ .stops = stops, .low = "N", .high = "C", .title = "Chain" } });
        },
        .hydrophobicity => {
            const stops = try arena.dupe(Rgb, &.{
                style.hydrophobicityColor(structure.nameKey("ARG")),
                style.hydrophobicityColor(structure.nameKey("GLY")),
                style.hydrophobicityColor(structure.nameKey("ILE")),
            });
            try entries.append(arena, .{ .scale = .{ .stops = stops, .low = "hydrophilic", .high = "hydrophobic", .title = "Hydropathy" } });
        },
        .element => {
            // The elements of the atoms drawn, carbon apart, which is in
            // the colour of its chain.
            var found: std.AutoArrayHashMapUnmanaged([2]u8, void) = .empty;
            for (model.atoms) |atom| {
                if (std.mem.eql(u8, &atom.element, "C ") or std.mem.eql(u8, &atom.element, "H ")) continue;
                try found.put(arena, atom.element, {});
            }
            for (found.keys(), 0..) |element, i| {
                if (i == most) break;
                const name = std.mem.trimEnd(u8, &element, " ");
                var title = try arena.dupe(u8, name);
                if (title.len > 1) title[1] = std.ascii.toLower(title[1]);
                try entries.append(arena, .{ .swatch = .{ .color = style.elementColorIn(picture.draw.element_colors, element), .name = title } });
            }
            if (entries.items.len == 0) return null;
        },
        .residue => return null,
    }
    return entries.items;
}

/// Writes the legend in `corner` and gives the box it fills.
fn writeLegend(out: *overlay.Overlay, entries: []const Entry, place: Place, size: f32, width: f32, height: f32, margin: f32, ink: Rgb, rim: Rgb, edge: Rgb) Allocator.Error!layout.Box {
    const small = 0.85 * size;
    const row = 1.4 * small;
    const swatch = 0.8 * small;
    // How big it is.
    var w: f32 = 0;
    var h: f32 = 0;
    for (entries) |e| switch (e) {
        .swatch => |s| {
            w = @max(w, swatch + 0.5 * small + text.width(s.name, small));
            h += row;
        },
        .scale => |s| {
            w = @max(w, @max(7 * small, text.width(s.title, small)));
            h += 3 * row;
        },
    };
    const x0, const y0 = place.topLeft(w, h, width, height, margin);
    var y = y0;
    for (entries) |e| switch (e) {
        .swatch => |s| {
            try out.add(.{ .rect = .{ .at = .{ x0, y + (row - swatch) / 2 }, .size = .{ swatch, swatch }, .color = s.color, .edge = edge } });
            try out.add(.{ .text = .{ .at = .{ x0 + swatch + 0.5 * small, y + row / 2 + text.capHeight(small) / 2 }, .size = small, .string = s.name, .color = ink, .rim = rim, .role = .legend } });
            y += row;
        },
        .scale => |s| {
            const bar_w = 7 * small;
            try out.add(.{ .text = .{ .at = .{ x0, y + row / 2 + text.capHeight(small) / 2 }, .size = small, .string = s.title, .color = ink, .rim = rim, .role = .legend } });
            try out.add(.{ .gradient = .{ .at = .{ x0, y + row + 0.2 * small }, .size = .{ bar_w, 0.6 * small }, .stops = s.stops, .edge = edge } });
            const labels_y = y + 2 * row + 0.35 * small + text.capHeight(small) / 2;
            try out.add(.{ .text = .{ .at = .{ x0, labels_y }, .size = small, .string = s.low, .color = ink, .rim = rim, .role = .legend } });
            try out.add(.{ .text = .{ .at = .{ x0 + bar_w, labels_y }, .size = small, .string = s.high, .color = ink, .rim = rim, .alignment = .end, .role = .legend } });
            y += 3 * row;
        },
    };
    return .{ .x0 = x0, .y0 = y0, .x1 = x0 + w, .y1 = y0 + h };
}

/// A round length near a fifth of the picture's width, in Angstroms.
pub fn roundLength(width: f32, scale: f32) f32 {
    const want = 0.2 * width / @max(scale, 1e-6);
    var unit: f32 = std.math.pow(f32, 10, @floor(std.math.log10(@max(want, 1e-3))));
    for ([_]f32{ 5, 2, 1 }) |k| {
        if (k * unit <= want) return k * unit;
    }
    unit /= 10;
    return 5 * unit;
}

/// Writes the scale bar where `place` says and gives its box; none where
/// the picture has no scale. In a corner the bar itself, not its length
/// written over it, keeps the margin from the side.
fn writeScaleBar(out: *overlay.Overlay, given: f32, scale: f32, size: f32, width: f32, height: f32, margin: f32, place: Place, ink: Rgb, rim: Rgb, arena: Allocator) Allocator.Error!?layout.Box {
    if (!(scale > 0)) return null;
    const length = if (given > 0) given else roundLength(width, scale);
    const bar = length * scale;
    const thick = @max(2, size * 0.22);
    const small = 0.85 * size;
    const string = try std.fmt.allocPrint(arena, "{d} Å", .{length});
    const w = @max(bar, text.width(string, small));
    // From the top of the letters to the foot of the bar.
    const tall = 1.5 * thick + 0.35 * small + text.capHeight(small);
    const x0: f32, const y_bar: f32 = switch (place) {
        .corner => |corner| .{
            if (corner.right()) width - margin - bar else margin,
            if (corner.bottom()) height - margin - thick / 2 else margin + tall - thick / 2,
        },
        .at => at: {
            const top_left = place.topLeft(w, tall, width, height, margin);
            break :at .{ top_left[0] + w / 2 - bar / 2, top_left[1] + tall - thick / 2 };
        },
    };
    try out.add(.{ .line = .{ .a = .{ x0, y_bar }, .b = .{ x0 + bar, y_bar }, .thickness = thick, .color = ink, .rim = rim, .role = .scale } });
    try out.add(.{ .text = .{ .at = .{ x0 + bar / 2, y_bar - thick - 0.35 * small }, .size = small, .string = string, .color = ink, .rim = rim, .alignment = .middle, .role = .scale } });
    return .{ .x0 = x0 + bar / 2 - w / 2, .y0 = y_bar + thick / 2 - tall, .x1 = x0 + bar / 2 + w / 2, .y1 = y_bar + thick / 2 };
}

fn validForTest(s: []const u8) bool {
    var buffer: [4096]u8 = undefined;
    var fixed: std.heap.FixedBufferAllocator = .init(&buffer);
    return select.valid(fixed.allocator(), s);
}

test "a label reads its text and offset" {
    const plain = Label.parse("/A:87", validForTest).?;
    try std.testing.expectEqualStrings("/A:87", plain.selection);
    try std.testing.expect(plain.text == null and plain.offset == null);
    const said = Label.parse("/A:87@CA=catalytic His@1.5,-2", validForTest).?;
    try std.testing.expectEqualStrings("/A:87@CA", said.selection);
    try std.testing.expectEqualStrings("catalytic His", said.text.?);
    try std.testing.expectEqual([2]f32{ 1.5, -2 }, said.offset.?);
    const b = Label.parse("b>=70=confident", validForTest).?;
    try std.testing.expectEqualStrings("b>=70", b.selection);
    try std.testing.expectEqualStrings("confident", b.text.?);
    try std.testing.expectEqualStrings("b>=70", Label.parse("b>=70", validForTest).?.selection);
    try std.testing.expect(Label.parse("/A:(", validForTest) == null);
}

test "what a label stands for" {
    try std.testing.expectEqual(Unit.chain, unitOf("/A"));
    try std.testing.expectEqual(Unit.chain, unitOf("#2/A,B"));
    try std.testing.expectEqual(Unit.model, unitOf("#2"));
    try std.testing.expectEqual(Unit.residue, unitOf("/A:87"));
    try std.testing.expectEqual(Unit.residue, unitOf(":HEM"));
    try std.testing.expectEqual(Unit.residue, unitOf("ligand"));
    try std.testing.expectEqual(Unit.stretch, unitOf("/A:100-290"));
    try std.testing.expectEqual(Unit.stretch, unitOf(":10-20"));
    try std.testing.expectEqual(Unit.residue, unitOf(":10-20,25"));
    try std.testing.expectEqual(Unit.residue, unitOf("/A:10-20@CA"));
}

test "a place is a corner or a point of the picture" {
    try std.testing.expectEqual(Place{ .corner = .@"top-right" }, Place.parse("top-right").?);
    try std.testing.expectEqual(Place{ .at = .{ 0.25, 0.5 } }, Place.parse("0.25,0.5").?);
    try std.testing.expect(Place.parse("1.5,0") == null);
    try std.testing.expect(Place.parse("middle") == null);
    // Kept inside the picture.
    try std.testing.expectEqual([2]f32{ 80, 0 }, (Place{ .at = .{ 1, 0 } }).topLeft(20, 10, 100, 50, 5));
    try std.testing.expectEqual([2]f32{ 75, 5 }, (Place{ .corner = .@"top-right" }).topLeft(20, 10, 100, 50, 5));
}

test "round lengths" {
    try std.testing.expectEqual(@as(f32, 10), roundLength(800, 10));
    try std.testing.expectEqual(@as(f32, 20), roundLength(800, 6));
    try std.testing.expectEqual(@as(f32, 50), roundLength(800, 2.5));
}
