//! The WebAssembly face of zmolsnap, for the HTML viewer.
//!
//! The page hands over a file's bytes once (`zs_load`) and then asks for
//! pictures of it from any direction (`zs_render`). Options live in a block
//! of 32-bit slots the page writes directly; `zs_names` tells it which
//! number stands for which style, look, colouring and palette, so the page
//! holds no copy of those lists.

const std = @import("std");
const zmolsnap = @import("root.zig");

const gpa = std.heap.wasm_allocator;

pub const std_options: std.Options = .{ .logFn = noLog };

fn noLog(comptime _: std.log.Level, comptime _: @EnumLiteral(), comptime _: []const u8, _: anytype) void {}

/// Slots of the options block. Integers unless noted.
const Slot = enum(usize) {
    style,
    look,
    color,
    palette,
    ligands,
    supersample,
    shadow,
    has_background,
    /// 0xRRGGBB.
    background,
    smooth,
    hydrogens,
    /// f32 from here on.
    outline,
    fog,
    zoom,
    /// Nine slots, row by row.
    turn,
};
const slot_count = @backingInt(Slot.turn) + 9;

var slots: [slot_count]u32 = @splat(0);
var loaded: ?zmolsnap.Loaded = null;
var image: []u8 = &.{};
var message: []const u8 = "";
var info_buffer: [512]u8 = undefined;

fn int(slot: Slot) u32 {
    return slots[@backingInt(slot)];
}

fn float(slot: Slot, offset: usize) f32 {
    return @bitCast(slots[@backingInt(slot) + offset]);
}

fn enumOf(comptime T: type, slot: Slot) T {
    const values = std.enums.values(T);
    return values[@min(int(slot), values.len - 1)];
}

fn options(width: u32, height: u32) zmolsnap.Options {
    var turn: zmolsnap.vec.Mat3 = undefined;
    for (0..3) |i| {
        for (0..3) |j| turn[i][j] = float(.turn, i * 3 + j);
    }
    const bg = int(.background);
    return .{
        .draw = .{
            .style = enumOf(zmolsnap.style.Style, .style),
            .look = enumOf(zmolsnap.style.Look, .look),
            .color = enumOf(zmolsnap.style.ColorBy, .color),
            .palette = enumOf(zmolsnap.style.Palette, .palette),
            .ligands = enumOf(zmolsnap.style.Ligands, .ligands),
            .loop_smoothing = @intCast(@min(int(.smooth), 8)),
        },
        .turn = turn,
        .zoom = float(.zoom, 0),
        .steady = true,
        .width = width,
        .height = height,
        .background = if (int(.has_background) != 0) .{ @truncate(bg >> 16), @truncate(bg >> 8), @truncate(bg) } else null,
        .outline = float(.outline, 0),
        .shadow = int(.shadow) != 0,
        .fog = float(.fog, 0),
        .supersample = std.math.clamp(int(.supersample), 1, 4),
    };
}

export fn zs_alloc(len: usize) ?[*]u8 {
    const bytes = gpa.alloc(u8, len) catch return null;
    return bytes.ptr;
}

export fn zs_free(ptr: [*]u8, len: usize) void {
    gpa.free(ptr[0..len]);
}

export fn zs_slots() [*]u32 {
    return &slots;
}

export fn zs_slot_count() usize {
    return slot_count;
}

/// Reads a file. `assembly` and `component` may be empty. Returns 1 on
/// success; on failure `zs_message` says why.
export fn zs_load(
    ptr: [*]const u8,
    len: usize,
    assembly_ptr: [*]const u8,
    assembly_len: usize,
    component_ptr: [*]const u8,
    component_len: usize,
) u32 {
    if (loaded) |*old| old.deinit();
    loaded = null;
    const text = zmolsnap.input.decode(gpa, ptr[0..len]) catch |err| {
        message = @errorName(err);
        return 0;
    };
    defer gpa.free(text);
    loaded = zmolsnap.load(gpa, text, .{
        .assembly = if (assembly_len > 0) assembly_ptr[0..assembly_len] else null,
        .component = if (component_len > 0) component_ptr[0..component_len] else null,
        .hydrogens = int(.hydrogens) != 0,
    }) catch |err| {
        message = @errorName(err);
        return 0;
    };
    message = "";
    return 1;
}

export fn zs_message() [*]const u8 {
    return message.ptr;
}

export fn zs_message_len() usize {
    return message.len;
}

/// Draws the loaded structure. Returns `width * height * 4` bytes of
/// straight-alpha RGBA that stay valid until the next call, or null.
export fn zs_render(width: u32, height: u32) ?[*]const u8 {
    const subject = &(loaded orelse return null);
    gpa.free(image);
    image = &.{};
    var drawn = zmolsnap.rasterize(gpa, subject, options(width, height)) catch {
        message = "OutOfMemory";
        return null;
    };
    if (drawn.width != width or drawn.height != height) {
        drawn.deinit(gpa);
        return null;
    }
    image = drawn.rgba;
    return image.ptr;
}

const names = blk: {
    var text: []const u8 = "{";
    const lists = .{
        .{ "style", zmolsnap.style.Style },
        .{ "look", zmolsnap.style.Look },
        .{ "color", zmolsnap.style.ColorBy },
        .{ "palette", zmolsnap.style.Palette },
        .{ "ligands", zmolsnap.style.Ligands },
        .{ "slot", Slot },
    };
    for (lists, 0..) |list, i| {
        text = text ++ (if (i > 0) "," else "") ++ "\"" ++ list[0] ++ "\":[";
        for (std.enums.values(list[1]), 0..) |value, j| {
            text = text ++ (if (j > 0) "," else "") ++ "\"" ++ @tagName(value) ++ "\"";
        }
        text = text ++ "]";
    }
    break :blk text ++ "}";
};

/// JSON: for each option, its values in slot-number order.
export fn zs_names() [*]const u8 {
    return names.ptr;
}

export fn zs_names_len() usize {
    return names.len;
}

/// JSON describing what is loaded; its length is `zs_info_len`.
var info_len: usize = 0;

export fn zs_info() [*]const u8 {
    info_len = 0;
    const subject = &(loaded orelse return &info_buffer);
    const summary = subject.summary();
    const text = std.fmt.bufPrint(&info_buffer, "{{\"chains\":{d},\"residues\":{d},\"atoms\":{d},\"hetero\":{d},\"component\":\"{s}\"}}", .{
        summary.chains, summary.residues, summary.atoms, summary.hetero_atoms, summary.component orelse "",
    }) catch return &info_buffer;
    info_len = text.len;
    return &info_buffer;
}

export fn zs_info_len() usize {
    return info_len;
}
