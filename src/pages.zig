//! The allocator of the WebAssembly build.
//!
//! `std.heap.wasm_allocator` rounds a large block up to a power of two of
//! pages and keeps what is freed for blocks of that same size. That is
//! fast, and it is what small blocks still get here. But an entry of
//! millions of atoms is a few blocks of hundreds of megabytes each, the
//! text among them, and rounded up they do not fit into the four
//! gigabytes a browser gives: 1.2 GB of text alone would take two of
//! them. Blocks of a megabyte and more are therefore given whole pages,
//! exactly as many as they need; freed pages are kept in a list, joined
//! with their neighbours, and given out again to whatever fits. A block
//! grows in place when the pages after it are free or it ends where the
//! memory ends.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Alignment = std.mem.Alignment;

const page = 64 * 1024;
/// Blocks of this many bytes and more are ours.
const threshold = 1 << 20;
const small = std.heap.wasm_allocator;

pub const allocator: Allocator = .{
    .ptr = undefined,
    .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free },
};

/// A run of free pages, both in pages.
const Run = struct { start: usize, len: usize };
var runs: [256]Run = undefined;
var run_count: usize = 0;

fn pagesOf(len: usize) usize {
    return (len + page - 1) / page;
}

fn grow(count: usize) ?usize {
    const at = @wasmMemoryGrow(0, count);
    return if (at < 0) null else @intCast(at);
}

fn drop(index: usize) void {
    run_count -= 1;
    runs[index] = runs[run_count];
}

/// `count` pages: the smallest free run that holds them, else new memory,
/// which a free run at the end of the memory is made part of.
fn take(count: usize) ?usize {
    var best: ?usize = null;
    for (runs[0..run_count], 0..) |run, i| {
        if (run.len >= count and (best == null or run.len < runs[best.?].len)) best = i;
    }
    if (best) |i| {
        const start = runs[i].start;
        if (runs[i].len == count) drop(i) else {
            runs[i].start += count;
            runs[i].len -= count;
        }
        return start;
    }
    const end = @wasmMemorySize(0);
    for (runs[0..run_count], 0..) |run, i| {
        if (run.start + run.len != end) continue;
        _ = grow(count - run.len) orelse return null;
        drop(i);
        return run.start;
    }
    return grow(count);
}

/// Pages back to the list, joined with the runs they touch. Where the list
/// is full they are lost, which wastes them and breaks nothing.
fn give(start: usize, count: usize) void {
    var from = start;
    var len = count;
    var i: usize = 0;
    while (i < run_count) {
        const run = runs[i];
        if (run.start + run.len == from) {
            from = run.start;
            len += run.len;
            drop(i);
        } else if (from + len == run.start) {
            len += run.len;
            drop(i);
        } else i += 1;
    }
    if (run_count == runs.len) return;
    runs[run_count] = .{ .start = from, .len = len };
    run_count += 1;
}

fn alloc(_: *anyopaque, len: usize, alignment: Alignment, ra: usize) ?[*]u8 {
    if (len < threshold or alignment.toByteUnits() > page) return small.rawAlloc(len, alignment, ra);
    const start = take(pagesOf(len)) orelse return null;
    return @ptrFromInt(start * page);
}

fn resize(_: *anyopaque, memory: []u8, alignment: Alignment, new_len: usize, ra: usize) bool {
    const ours = memory.len >= threshold and alignment.toByteUnits() <= page;
    // A block does not change hands: its bytes are then copied by the caller.
    if (!ours) return new_len < threshold and small.rawResize(memory, alignment, new_len, ra);
    if (new_len < threshold) return false;
    const start = @intFromPtr(memory.ptr) / page;
    const old = pagesOf(memory.len);
    const new = pagesOf(new_len);
    if (new <= old) {
        if (new < old) give(start + new, old - new);
        return true;
    }
    const more = new - old;
    const next = start + old;
    for (runs[0..run_count], 0..) |run, i| {
        if (run.start != next) continue;
        if (run.len >= more) {
            if (run.len == more) drop(i) else {
                runs[i].start += more;
                runs[i].len -= more;
            }
            return true;
        }
        // Not enough after it, unless the run ends where the memory does.
        if (run.start + run.len != @wasmMemorySize(0)) return false;
        _ = grow(more - run.len) orelse return false;
        drop(i);
        return true;
    }
    if (next != @wasmMemorySize(0)) return false;
    return grow(more) != null;
}

fn remap(context: *anyopaque, memory: []u8, alignment: Alignment, new_len: usize, ra: usize) ?[*]u8 {
    return if (resize(context, memory, alignment, new_len, ra)) memory.ptr else null;
}

fn free(_: *anyopaque, memory: []u8, alignment: Alignment, ra: usize) void {
    if (memory.len < threshold or alignment.toByteUnits() > page) return small.rawFree(memory, alignment, ra);
    give(@intFromPtr(memory.ptr) / page, pagesOf(memory.len));
}
