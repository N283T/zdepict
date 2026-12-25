//! A molecular surface as a mesh.
//!
//! The surface is a level set of a sum of Gaussians, one per atom (the
//! Gaussian surface of Mol* and others, not the solvent-excluded surface a
//! rolling probe gives): the density at a point is the sum over atoms of
//! `exp(-sharpness * (d^2 / R^2 - 1))`, with `d` the distance to the atom
//! and `R` its van der Waals radius plus 0.3 A, and the surface is where
//! that density is 1. A lone atom's surface is a sphere of radius `R`;
//! neighbours merge smoothly and crevices narrower than an atom fill in.
//! `smooth` divides the sharpness: above 1 each atom's Gaussian reaches
//! farther, so that the atoms melt into fewer, rounder lobes (at 3 the
//! inhibitor 5pti is about eight lumps, at 6 still five or six: the
//! density grows with the atoms' number, so a protein's large knobs stay),
//! below 1 the surface follows the atoms more closely; a lone atom stays a
//! sphere of radius `R` either way. It runs from 0.5 to 6.
//! What a water molecule cannot pass is closed besides (`closeTunnels`).
//!
//! The density is sampled on a grid and the level set is meshed with
//! surface nets: every grid cell the surface passes gets one vertex, at the
//! mean of where the surface crosses the cell's edges, and every grid edge
//! the surface crosses gets a quadrilateral joining the four cells around
//! it. The grid's spacing is 0.8 A for a picture in pixels (a vector picture
//! asks for a coarser one), or more where that would need over
//! three million grid points; an atom's `R` is then at least 1.5 spacings,
//! so that a huge assembly becomes a coarse, blobby surface, not a broken
//! one.

const std = @import("std");
const vec = @import("vec.zig");
const structure = @import("structure.zig");
const style = @import("style.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;

const sharpness: f32 = 2.0;
const inflate: f32 = 0.3;
/// The grid's spacing for a picture in pixels.
pub const fine: f32 = 0.8;
/// The grid points a surface has at most, twelve bytes each, unless the
/// caller allows more.
pub const max_points: f32 = 3.0e6;
/// Beyond this many `R` an atom adds under exp(-5) and is left out.
const reach: f32 = 1.88;

pub const Mesh = struct {
    /// In the space of the atoms.
    positions: []Vec3,
    /// Unit length, pointing out of the molecule.
    normals: []Vec3,
    /// For each vertex, the atom (index into the atoms given) it belongs to:
    /// the one that adds most to the density there.
    owners: []u32,
    /// For each vertex, how much more its owner's side (see `build`) adds
    /// there than the side that adds most after it, as a difference of
    /// logarithms: zero where two sides meet, growing into each. Where they
    /// meet, the border is drawn where this falls to zero between the vertices,
    /// which is smoother than the grid the owners are sampled on.
    margins: []f32,
    quads: [][4]u32,
    /// The grid's spacing, in Angstroms.
    spacing: f32 = 0,
};

const none = std.math.maxInt(u32);

/// Surfaces made before, kept for a caller that draws the same atoms over
/// and over, as the viewer does while its view moves: a surface does not
/// depend on where it is seen from. `cached` looks here when `cache` is
/// set. A few are kept, the oldest given up first.
pub const Cache = struct {
    gpa: Allocator,
    entries: [3]?Entry = @splat(null),
    /// Where the next surface made goes.
    next: usize = 0,
    /// For callers on several threads: what keeps them apart. What is kept
    /// then stays, as another may be reading it, and a surface there is no
    /// room for is the caller's own.
    guard: ?Guard = null,

    pub const Guard = struct {
        context: *anyopaque,
        lock: *const fn (*anyopaque) void,
        unlock: *const fn (*anyopaque) void,
    };

    const Entry = struct { key: u64, arena: std.heap.ArenaAllocator, mesh: Mesh };

    pub fn init(gpa: Allocator) Cache {
        return .{ .gpa = gpa };
    }

    /// Gives up every surface kept.
    pub fn clear(self: *Cache) void {
        for (&self.entries) |*entry| {
            if (entry.*) |*kept| kept.arena.deinit();
            entry.* = null;
        }
        self.next = 0;
    }

    pub fn deinit(self: *Cache) void {
        self.clear();
    }
};

/// The surfaces kept for `cached`; `null`, as it is unless a caller sets
/// it, makes every surface anew. Callers on several threads need its
/// `guard`.
pub var cache: ?*Cache = null;

/// What a surface of `build` is made from: whatever else is the same, the
/// same key is the same surface.
fn keyOf(atoms: []const structure.Atom, skip: []const bool, sides: []const u64, finest: f32, budget: f32, smooth: f32) u64 {
    var hash = std.hash.Wyhash.init(0x5ea5_1de5);
    for ([_]f32{ finest, budget, smooth }) |value| hash.update(std.mem.asBytes(&value));
    hash.update(std.mem.asBytes(&atoms.len));
    for (atoms, skip, sides) |atom, skipped, side| {
        hash.update(&.{@intFromBool(skipped)});
        if (skipped) continue;
        hash.update(std.mem.asBytes(&atom.pos));
        hash.update(&atom.element);
        hash.update(std.mem.asBytes(&side));
    }
    return hash.final();
}

/// `build`, or the same surface from `cache` where it was made before. A
/// surface from the cache stays until the cache gives it up: the caller
/// reads it and keeps nothing of it.
pub fn cached(arena: Allocator, atoms: []const structure.Atom, skip: []const bool, sides: []const u64, finest: f32, budget: f32, smooth: f32) Allocator.Error!Mesh {
    const store = cache orelse return build(arena, atoms, skip, sides, finest, budget, smooth);
    const key = keyOf(atoms, skip, sides, finest, budget, smooth);
    if (store.guard) |guard| guard.lock(guard.context);
    defer if (store.guard) |guard| guard.unlock(guard.context);
    for (store.entries) |entry| {
        if (entry) |kept| {
            if (kept.key == key) return kept.mesh;
        }
    }
    if (store.guard != null and store.entries[store.next] != null) return build(arena, atoms, skip, sides, finest, budget, smooth);
    var made_arena: std.heap.ArenaAllocator = .init(store.gpa);
    errdefer made_arena.deinit();
    const made = try build(made_arena.allocator(), atoms, skip, sides, finest, budget, smooth);
    const slot = &store.entries[store.next];
    if (slot.*) |*old| old.arena.deinit();
    slot.* = .{ .key = key, .arena = made_arena, .mesh = made };
    store.next = (store.next + 1) % store.entries.len;
    return made;
}

/// The grid `build` samples the density on, for atoms whose centres span
/// `lo` to `hi`: its spacing, the padding around the atoms and the points
/// along each axis.
const Grid = struct { spacing: f32, pad: f32, n: [3]usize };

/// The spacing that keeps the grid within its budget, found by trying:
/// the padding around the atoms grows with the spacing.
fn gridOf(lo: Vec3, hi: Vec3, finest: f32, budget: f32, far: f32) Grid {
    var spacing = finest;
    while (true) {
        const pad = far * @max(2.0 + inflate, 1.5 * spacing) + spacing;
        var n: [3]usize = undefined;
        var total: f32 = 1;
        for (0..3) |k| {
            const cells = @ceil((hi[k] - lo[k] + 2 * pad) / spacing);
            n[k] = @as(usize, @intFromFloat(cells)) + 1;
            total *= cells + 1;
        }
        if (total <= budget) return .{ .spacing = spacing, .pad = pad, .n = n };
        spacing *= 1.12;
    }
}

/// Heavy atoms per cubic Angstrom in a folded protein (about 17 A^3 each).
const packing: f32 = 0.059;

/// How far, in Angstroms, the surface of atoms whose centres span `lo` to
/// `hi` may reach past the outermost of those centres, on the grid of a
/// picture in pixels with the usual budget (the coarsest it takes). A lone
/// atom reaches its `R`; a wide face of packed atoms farther, as the
/// Gaussians of the atoms behind it add up: the distance from a half-space
/// of atoms at a protein's packing at which their summed density falls to
/// the surface's level (its face half the atoms' spacing past the
/// outermost centres), and, on a grid coarser than the fine one, half of
/// what it is coarser by, for where the mesh lies between its points. It grows with `smooth` and with the spacing
/// that a large structure's grid takes (an atom's `R` is then larger).
pub fn reachPast(lo: Vec3, hi: Vec3, smooth: f32) f32 {
    const sharp = sharpness / std.math.clamp(smooth, 0.5, 6);
    const far = reach * @sqrt((1 + 5 / sharp) / (1 + 5 / sharpness));
    const spacing = gridOf(lo, hi, fine, max_points, far).spacing;
    // Sulfur's, the largest radius of a protein's atoms.
    const radius = @max(style.vdwRadius(.{ 'S', ' ' }) + inflate, 1.5 * spacing);
    // The density of a half-space of atoms, d past its face: each atom
    // adds e^sharp e^(-a r^2), and the integral over the half-space is
    // (pi / a) (sqrt(pi / a) / 2) erfc(d sqrt(a)).
    const a = sharp / (radius * radius);
    const whole = packing * @exp(sharp) * std.math.pi / a * 0.5 * @sqrt(std.math.pi / a);
    var near: f32 = 0;
    var past: f32 = far * radius;
    if (whole * erfc(near) > 1) {
        for (0..40) |_| {
            const mid = 0.5 * (near + past);
            if (whole * erfc(mid * @sqrt(a)) > 1) near = mid else past = mid;
        }
    }
    // The half-space's face lies half the atoms' spacing past the centres
    // of the outermost.
    return @max(radius, near + 0.5 / std.math.cbrt(packing)) + 0.5 * (spacing - fine);
}

/// The complementary error function, to about 1e-7 (Abramowitz and Stegun
/// 7.1.26), for x of 0 or more.
fn erfc(x: f32) f32 {
    const t = 1 / (1 + 0.3275911 * x);
    const poly = t * (0.254829592 + t * (-0.284496736 + t * (1.421413741 + t * (-1.453152027 + t * 1.061405429))));
    return poly * @exp(-x * x);
}

/// Meshes the surface of the atoms for which `skip` is false, on a grid of
/// `finest` Angstroms, or coarser where that would take more than `budget`
/// grid points. `sides` says what each atom is told apart by: its chain,
/// and its colour where it is painted. The mesh is the same whatever they
/// are; `Mesh.margins` measures from where two of them meet. Everything
/// returned is allocated from `arena`.
pub fn build(arena: Allocator, atoms: []const structure.Atom, skip: []const bool, sides: []const u64, finest: f32, budget: f32, smooth: f32) Allocator.Error!Mesh {
    const sharp = sharpness / std.math.clamp(smooth, 0.5, 6);
    // Where the Gaussian has fallen to exp(-5), as `reach` is for the
    // usual sharpness.
    const far = reach * @sqrt((1 + 5 / sharp) / (1 + 5 / sharpness));
    var lo: Vec3 = @splat(std.math.inf(f32));
    var hi: Vec3 = @splat(-std.math.inf(f32));
    var count: usize = 0;
    for (atoms, skip) |atom, skipped| {
        if (skipped) continue;
        count += 1;
        for (0..3) |k| {
            lo[k] = @min(lo[k], atom.pos[k]);
            hi[k] = @max(hi[k], atom.pos[k]);
        }
    }
    if (count == 0) return .{ .positions = &.{}, .normals = &.{}, .owners = &.{}, .margins = &.{}, .quads = &.{} };
    // No grid holds atoms that are nowhere or a million Angstroms apart.
    for (0..3) |k| if (!(hi[k] - lo[k] <= 1e6)) return .{ .positions = &.{}, .normals = &.{}, .owners = &.{}, .margins = &.{}, .quads = &.{} };

    const grid = gridOf(lo, hi, finest, budget, far);
    const spacing = grid.spacing;
    const pad = grid.pad;
    const n = grid.n;
    const origin: Vec3 = .{ lo[0] - pad, lo[1] - pad, lo[2] - pad };
    const nx = n[0];
    const ny = n[1];
    const nz = n[2];
    const points = nx * ny * nz;

    const density = try arena.alloc(f32, points);
    @memset(density, 0);
    // The largest single contribution at each point, and whose it is.
    const most = try arena.alloc(f32, points);
    @memset(most, 0);
    const owner = try arena.alloc(u32, points);
    @memset(owner, none);
    // The largest contribution of a side other than the owner's.
    const rival = try arena.alloc(f32, points);
    @memset(rival, 0);

    const inv = 1 / spacing;
    for (atoms, skip, 0..) |atom, skipped, index| {
        if (skipped) continue;
        const radius = @max(style.vdwRadius(atom.element) + inflate, 1.5 * spacing);
        const cut = far * radius;
        const inv_r2 = 1 / (radius * radius);
        var first: [3]usize = undefined;
        var last: [3]usize = undefined;
        for (0..3) |k| {
            const at = (atom.pos[k] - origin[k]) * inv;
            first[k] = @intFromFloat(@max(@ceil(at - cut * inv), 0));
            last[k] = @min(@as(usize, @intFromFloat(@max(@floor(at + cut * inv), 0))), n[k] - 1);
        }
        var z = first[2];
        while (z <= last[2]) : (z += 1) {
            const dz = origin[2] + @as(f32, @floatFromInt(z)) * spacing - atom.pos[2];
            var y = first[1];
            while (y <= last[1]) : (y += 1) {
                const dy = origin[1] + @as(f32, @floatFromInt(y)) * spacing - atom.pos[1];
                const row = (z * ny + y) * nx;
                var x = first[0];
                while (x <= last[0]) : (x += 1) {
                    const dx = origin[0] + @as(f32, @floatFromInt(x)) * spacing - atom.pos[0];
                    const d2 = dx * dx + dy * dy + dz * dz;
                    if (d2 > cut * cut) continue;
                    const value = @exp(-sharp * (d2 * inv_r2 - 1));
                    const i = row + x;
                    density[i] += value;
                    if (owner[i] == none or sides[owner[i]] == sides[index]) {
                        if (value > most[i]) {
                            most[i] = value;
                            owner[i] = @intCast(index);
                        }
                    } else if (value > most[i]) {
                        // What led until now is of another side, and
                        // nothing of a third side was larger than it.
                        rival[i] = most[i];
                        most[i] = value;
                        owner[i] = @intCast(index);
                    } else if (value > rival[i]) {
                        rival[i] = value;
                    }
                }
            }
        }
    }

    try closeTunnels(arena, density, owner, n, spacing);

    // One vertex in every cell the surface passes.
    const cx = nx - 1;
    const cy = ny - 1;
    const cz = nz - 1;
    const cell_vertex = try arena.alloc(u32, cx * cy * cz);
    @memset(cell_vertex, none);
    var positions: std.ArrayList(Vec3) = .empty;
    var normals: std.ArrayList(Vec3) = .empty;
    var owners: std.ArrayList(u32) = .empty;
    var margins: std.ArrayList(f32) = .empty;

    const corners = [8][3]usize{
        .{ 0, 0, 0 }, .{ 1, 0, 0 }, .{ 0, 1, 0 }, .{ 1, 1, 0 },
        .{ 0, 0, 1 }, .{ 1, 0, 1 }, .{ 0, 1, 1 }, .{ 1, 1, 1 },
    };
    const edges = [12][2]u8{
        .{ 0, 1 }, .{ 2, 3 }, .{ 4, 5 }, .{ 6, 7 },
        .{ 0, 2 }, .{ 1, 3 }, .{ 4, 6 }, .{ 5, 7 },
        .{ 0, 4 }, .{ 1, 5 }, .{ 2, 6 }, .{ 3, 7 },
    };
    for (0..cz) |z| {
        for (0..cy) |y| {
            for (0..cx) |x| {
                var values: [8]f32 = undefined;
                var inside: u32 = 0;
                var best: usize = 0;
                for (corners, 0..) |c, k| {
                    const i = ((z + c[2]) * ny + (y + c[1])) * nx + (x + c[0]);
                    values[k] = density[i] - 1;
                    if (values[k] > 0) inside += 1;
                    if (values[k] > values[best]) best = k;
                }
                if (inside == 0 or inside == 8) continue;
                var sum: Vec3 = .{ 0, 0, 0 };
                var crossings: f32 = 0;
                for (edges) |edge| {
                    const a = values[edge[0]];
                    const b = values[edge[1]];
                    if ((a > 0) == (b > 0)) continue;
                    const t = a / (a - b);
                    const ca = corners[edge[0]];
                    const cb = corners[edge[1]];
                    for (0..3) |k| {
                        const from: f32 = @floatFromInt(ca[k]);
                        const to: f32 = @floatFromInt(cb[k]);
                        sum[k] += from + (to - from) * t;
                    }
                    crossings += 1;
                }
                const local = vec.scale(sum, 1 / crossings);
                // The slope of the density across the cell; it falls
                // toward the outside.
                const gradient: Vec3 = .{
                    (values[1] + values[3] + values[5] + values[7]) - (values[0] + values[2] + values[4] + values[6]),
                    (values[2] + values[3] + values[6] + values[7]) - (values[0] + values[1] + values[4] + values[5]),
                    (values[4] + values[5] + values[6] + values[7]) - (values[0] + values[1] + values[2] + values[3]),
                };
                // A corner that a closed tunnel filled may have no atom
                // near enough to own it: take one that has.
                if (owner[((z + corners[best][2]) * ny + (y + corners[best][1])) * nx + (x + corners[best][0])] == none) {
                    for (corners, 0..) |corner, k| {
                        if (owner[((z + corner[2]) * ny + (y + corner[1])) * nx + (x + corner[0])] != none) best = k;
                    }
                }
                const c = corners[best];
                cell_vertex[(z * cy + y) * cx + x] = @intCast(positions.items.len);
                try positions.append(arena, .{
                    origin[0] + (@as(f32, @floatFromInt(x)) + local[0]) * spacing,
                    origin[1] + (@as(f32, @floatFromInt(y)) + local[1]) * spacing,
                    origin[2] + (@as(f32, @floatFromInt(z)) + local[2]) * spacing,
                });
                try normals.append(arena, vec.normalizeOr(vec.scale(gradient, -1), .{ 0, 0, 1 }));
                var mine = owner[((z + c[2]) * ny + (y + c[1])) * nx + (x + c[0])];
                // The lead of the owner's side at the vertex itself, from
                // the cell's corners: a corner another side leads counts
                // against.
                var lead: f32 = 0;
                for (corners) |corner| {
                    const i = ((z + corner[2]) * ny + (y + corner[1])) * nx + (x + corner[0]);
                    var weight: f32 = 1;
                    for (0..3) |k| weight *= if (corner[k] == 1) local[k] else 1 - local[k];
                    if (owner[i] == none or mine == none) continue;
                    const ahead = @min(@log(most[i] / @max(rival[i], 1e-12)), 8);
                    lead += weight * (if (sides[owner[i]] == sides[mine]) ahead else -ahead);
                }
                // The densest corner's side may not be the one that leads
                // at the vertex. The vertex then belongs to the side that
                // does, or the border, which runs where the lead changes
                // sign, would follow the grid's cells in steps.
                if (lead < 0 and mine != none) {
                    var rival_best: ?usize = null;
                    for (corners, 0..) |corner, k| {
                        const i = ((z + corner[2]) * ny + (y + corner[1])) * nx + (x + corner[0]);
                        if (owner[i] == none or sides[owner[i]] == sides[mine]) continue;
                        if (rival_best == null or values[k] > values[rival_best.?]) rival_best = k;
                    }
                    if (rival_best) |k| {
                        const corner = corners[k];
                        mine = owner[((z + corner[2]) * ny + (y + corner[1])) * nx + (x + corner[0])];
                        lead = -lead;
                    }
                }
                try owners.append(arena, mine);
                try margins.append(arena, lead);
            }
        }
    }

    // A quadrilateral around every grid edge the surface crosses.
    var quads: std.ArrayList([4]u32) = .empty;
    const steps = [3][3]usize{ .{ 1, 0, 0 }, .{ 0, 1, 0 }, .{ 0, 0, 1 } };
    for (1..nz - 1) |z| {
        for (1..ny - 1) |y| {
            for (1..nx - 1) |x| {
                const here = density[(z * ny + y) * nx + x] > 1;
                for (steps, 0..) |step, axis| {
                    const there = density[((z + step[2]) * ny + (y + step[1])) * nx + (x + step[0])] > 1;
                    if (here == there) continue;
                    // The four cells that share this edge, going round it.
                    const u = (axis + 1) % 3;
                    const v = (axis + 2) % 3;
                    const around = [4][2]usize{ .{ 1, 1 }, .{ 0, 1 }, .{ 0, 0 }, .{ 1, 0 } };
                    var quad: [4]u32 = undefined;
                    var whole = true;
                    for (around, &quad) |back, *corner| {
                        var cell = [3]usize{ x, y, z };
                        cell[u] -= back[0];
                        cell[v] -= back[1];
                        if (cell[0] >= cx or cell[1] >= cy or cell[2] >= cz) {
                            whole = false;
                            break;
                        }
                        corner.* = cell_vertex[(cell[2] * cy + cell[1]) * cx + cell[0]];
                        if (corner.* == none) whole = false;
                    }
                    if (whole) try quads.append(arena, quad);
                }
            }
        }
    }

    return .{
        .positions = positions.items,
        .normals = normals.items,
        .owners = owners.items,
        .margins = margins.items,
        .quads = quads.items,
        .spacing = spacing,
    };
}

/// Radius of the probe, a water molecule, that a tunnel through the
/// surface must let through to stay open.
const probe: f32 = 1.4;
/// How far short of where the probe reaches a closed tunnel's fill stops,
/// in Angstroms, so that the probe's reach, which the grid makes uneven by
/// up to half a spacing, never lifts the surface where nothing is closed.
const probe_slack: f32 = 0.5;
/// The density added per Angstrom into a closed tunnel, near the slope of
/// the density across the surface elsewhere.
const fill_slope: f32 = 2.0;

/// Closes what a probe of radius `probe` cannot pass: a tunnel through the
/// surface, or a gap in it, too narrow for water, which the sum of
/// Gaussians leaves open where a loop of chain stands round an opening of
/// an Angstrom or two. As a solvent-excluded surface does, the region
/// outside the surface is shrunk by the probe's radius to where its centre
/// may be, and grown back by it; what that does not reach, less
/// `probe_slack`, is filled, with a density that rises from the level of
/// the surface as it goes deeper. Only grid points an atom reaches are
/// filled, so that every vertex has an owner.
fn closeTunnels(arena: Allocator, density: []f32, owner: []const u32, n: [3]usize, spacing: f32) Allocator.Error!void {
    const far = std.math.inf(f32);
    const field = try arena.alloc(f32, density.len);
    for (density, field) |d, *f| f.* = if (d > 1) 0 else far;
    try distanceSquared(arena, field, n);
    // Where the probe's centre may be: a probe's radius out of the surface.
    const clear = probe / spacing;
    for (field) |*f| f.* = if (f.* >= clear * clear) 0 else far;
    try distanceSquared(arena, field, n);
    for (density, field, owner) |*d, f, mine| {
        if (mine == none or d.* > 1) continue;
        const deep = (@sqrt(f) * spacing - probe - probe_slack) * fill_slope;
        if (deep > d.* - 1) d.* = 1 + deep;
    }
    try closePinholes(arena, density, owner, field, n, clear);
}

/// Closes the tunnels so short that the slack of `closeTunnels` leaves them
/// open: where the wall is thin, all of the tunnel is within the slack of
/// where the probe reaches from one end or the other.
///
/// What the probe reaches is open, and spreads into what it does not, the
/// nearest first, but never through a point where two parts of it would
/// meet that are apart round that point. Such points are the narrowest
/// place of a tunnel, and are filled; a crease, which has one side, is left
/// as it is. `reached` is the squared distance from where the probe's
/// centre may be, and `clear` the probe's radius, both in grid spacings.
fn closePinholes(arena: Allocator, density: []f32, owner: []const u32, reached: []const f32, n: [3]usize, clear: f32) Allocator.Error!void {
    const open = try arena.alloc(bool, density.len);
    var left: std.ArrayList(u32) = .empty;
    for (density, reached, open, 0..) |d, f, *is_open, i| {
        is_open.* = d <= 1 and f <= clear * clear;
        if (d <= 1 and !is_open.*) try left.append(arena, @intCast(i));
    }
    std.mem.sort(u32, left.items, reached, struct {
        fn nearer(far: []const f32, a: u32, b: u32) bool {
            return if (far[a] != far[b]) far[a] < far[b] else a < b;
        }
    }.nearer);
    while (true) {
        const before = left.items.len;
        var kept: usize = 0;
        for (left.items) |i| {
            if (openParts(open, n, i) == 1) {
                open[i] = true;
            } else {
                left.items[kept] = i;
                kept += 1;
            }
        }
        left.shrinkRetainingCapacity(kept);
        if (kept == before) break;
    }
    for (left.items) |i| {
        if (owner[i] != none and openParts(open, n, i) > 1) density[i] = pinhole_fill;
    }
}

/// The density of a point that closes a pinhole: the skin over it is about
/// a grid spacing thick.
const pinhole_fill: f32 = 1.5;

/// How many parts of `open` touch grid point `i` with a face, counted as
/// one where they meet, face to face, within the points around it.
fn openParts(open: []const bool, n: [3]usize, i: usize) usize {
    const at = [3]usize{ i % n[0], i / n[0] % n[1], i / (n[0] * n[1]) };
    for (at, n) |x, size| if (x == 0 or x + 1 >= size) return 1;
    // The 27 points around it, itself left out; the corners touch it
    // through no face or edge and join nothing.
    var around: [27]bool = undefined;
    for (&around, 0..) |*is_open, k| {
        const off = [3]usize{ k % 3, k / 3 % 3, k / 9 };
        var middle: usize = 0;
        for (off) |o| middle += @intFromBool(o == 1);
        const there = ((at[2] + off[2] - 1) * n[1] + (at[1] + off[1] - 1)) * n[0] + (at[0] + off[0] - 1);
        is_open.* = (middle == 1 or middle == 2) and open[there];
    }
    var parts: usize = 0;
    for ([_]u8{ 4, 10, 12, 14, 16, 22 }) |face| {
        if (!around[face]) continue;
        parts += 1;
        var stack: [27]u8 = undefined;
        stack[0] = face;
        var depth: usize = 1;
        around[face] = false;
        while (depth > 0) {
            depth -= 1;
            const k = stack[depth];
            for ([_]u8{ 1, 3, 9 }) |step| {
                const x = k / step % 3;
                if (x > 0 and around[k - step]) {
                    around[k - step] = false;
                    stack[depth] = k - step;
                    depth += 1;
                }
                if (x < 2 and around[k + step]) {
                    around[k + step] = false;
                    stack[depth] = k + step;
                    depth += 1;
                }
            }
        }
    }
    return parts;
}

test "a pinhole through a thin wall is closed, and a wide hole and a dent are not" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const n = [3]usize{ 30, 30, 21 };
    const density = try arena.alloc(f32, n[0] * n[1] * n[2]);
    const owner = try arena.alloc(u32, density.len);
    @memset(owner, 0);
    const at = struct {
        fn f(x: usize, y: usize, z: usize) usize {
            return (z * n[1] + y) * n[0] + x;
        }
    }.f;
    // A wall of two points, with a slanting row of holes of one point
    // through it, a dent in its upper side and a hole of eight points.
    for (density, 0..) |*d, i| {
        const z = i / (n[0] * n[1]);
        d.* = if (z == 10 or z == 11) 2 else 0.5;
    }
    for (0..3) |k| for (10..12) |z| {
        density[at(5 + k, 5 + k, z)] = 0.5;
    };
    density[at(12, 5, 11)] = 0.5;
    for (16..24) |y| for (16..24) |x| for (10..12) |z| {
        density[at(x, y, z)] = 0.5;
    };
    try closeTunnels(arena, density, owner, n, fine);
    for (0..3) |k| try std.testing.expect(density[at(5 + k, 5 + k, 10)] > 1 or density[at(5 + k, 5 + k, 11)] > 1);
    try std.testing.expectEqual(@as(f32, 0.5), density[at(12, 5, 11)]);
    for (10..12) |z| try std.testing.expectEqual(@as(f32, 0.5), density[at(19, 19, z)]);
    // Nothing off the wall is filled.
    for (density, 0..) |d, i| {
        const z = i / (n[0] * n[1]);
        if (z < 10 or z > 11) try std.testing.expectEqual(@as(f32, 0.5), d);
    }
}

/// Replaces each value of a grid of `n` points, 0 at the points of a set
/// and infinite elsewhere, by its squared distance in grid spacings to the
/// nearest point of the set (Felzenszwalb and Huttenlocher's transform, one
/// axis at a time).
fn distanceSquared(arena: Allocator, field: []f32, n: [3]usize) Allocator.Error!void {
    const longest = @max(n[0], n[1], n[2]);
    const line = try arena.alloc(f32, longest);
    const out = try arena.alloc(f32, longest);
    const v = try arena.alloc(usize, longest);
    const z = try arena.alloc(f32, longest + 1);
    const strides = [3]usize{ 1, n[0], n[0] * n[1] };
    for (0..3) |axis| {
        const len = n[axis];
        const stride = strides[axis];
        for (0..field.len / len) |t| {
            const start = t % stride + t / stride * stride * len;
            for (line[0..len], 0..) |*value, k| value.* = field[start + k * stride];
            lowerEnvelope(line[0..len], out[0..len], v, z);
            for (out[0..len], 0..) |value, k| field[start + k * stride] = value;
        }
    }
}

/// The one-dimensional transform: `out[q]` is the least of
/// `(q - p)^2 + f[p]` over all `p`.
fn lowerEnvelope(f: []const f32, out: []f32, v: []usize, z: []f32) void {
    const far = std.math.inf(f32);
    var k: usize = 0;
    var any = false;
    for (f, 0..) |value, q| {
        if (value == far) continue;
        const qf: f32 = @floatFromInt(q);
        if (!any) {
            any = true;
            v[0] = q;
            z[0] = -far;
            z[1] = far;
            continue;
        }
        var s: f32 = undefined;
        while (true) {
            const p: f32 = @floatFromInt(v[k]);
            s = ((value + qf * qf) - (f[v[k]] + p * p)) / (2 * qf - 2 * p);
            if (s > z[k]) break;
            k -= 1;
        }
        k += 1;
        v[k] = q;
        z[k] = s;
        z[k + 1] = far;
    }
    if (!any) {
        @memset(out, far);
        return;
    }
    k = 0;
    for (out, 0..) |*o, q| {
        const qf: f32 = @floatFromInt(q);
        while (z[k + 1] < qf) k += 1;
        const p: f32 = @floatFromInt(v[k]);
        o.* = (qf - p) * (qf - p) + f[v[k]];
    }
}

/// The sides of atoms told apart by their chains alone.
fn chainsOf(atoms: anytype) [atoms.len]u64 {
    var sides: [atoms.len]u64 = undefined;
    for (atoms, &sides) |atom, *side| side.* = atom.chain;
    return sides;
}

test "a gap too narrow for water is closed and a wide one is not" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    // Two rings of carbon atoms about the z axis, one round an opening of
    // about an Angstrom, the other round one of about nine.
    for ([_]f32{ 3.0, 7.5 }, [_]bool{ true, false }) |radius, closed| {
        var atoms: [24]structure.Atom = undefined;
        for (&atoms, 0..) |*atom, k| {
            const angle = std.math.tau * @as(f32, @floatFromInt(k)) / atoms.len;
            atom.* = .{ .pos = .{ radius * @cos(angle), radius * @sin(angle), 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1 };
        }
        const skip: [atoms.len]bool = @splat(false);
        const mesh = try build(arena_state.allocator(), &atoms, &skip, &chainsOf(&atoms), fine, max_points, 1);
        // Is any of the surface near the axis, where the opening is?
        var near_axis = false;
        for (mesh.positions) |p| {
            if (p[0] * p[0] + p[1] * p[1] < 0.6 * 0.6) near_axis = true;
        }
        try std.testing.expectEqual(closed, near_axis);
    }
}

test "the surface of one atom is a closed sphere of its radius" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const atoms = [_]structure.Atom{
        .{ .pos = .{ 10, -3, 2 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1 },
    };
    const mesh = try build(arena_state.allocator(), &atoms, &.{false}, &chainsOf(&atoms), fine, max_points, 1);
    try std.testing.expect(mesh.quads.len > 50);
    const radius = style.vdwRadius("C ".*) + inflate;
    for (mesh.positions, mesh.normals, mesh.owners) |p, normal, owner| {
        const from_centre = vec.sub(p, atoms[0].pos);
        try std.testing.expectApproxEqAbs(radius, vec.length(from_centre), 0.25);
        // The normal points away from the atom.
        try std.testing.expect(vec.dot(normal, vec.normalizeOr(from_centre, .{ 0, 0, 1 })) > 0.8);
        try std.testing.expectEqual(@as(u32, 0), owner);
    }
    // Closed: every vertex is a corner of four quadrilaterals.
    const uses = try arena_state.allocator().alloc(u32, mesh.positions.len);
    @memset(uses, 0);
    for (mesh.quads) |quad| {
        for (quad) |corner| uses[corner] += 1;
    }
    for (uses) |used| try std.testing.expect(used >= 3);
}

test "a surface kept in the cache is the one built, and other atoms make another" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var atoms = [_]structure.Atom{
        .{ .pos = .{ 0, 0, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1 },
        .{ .pos = .{ 1.5, 0, 0 }, .element = "O ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1 },
    };
    const skip = [_]bool{ false, false };
    var store: Cache = .init(std.testing.allocator);
    defer store.deinit();
    cache = &store;
    defer cache = null;
    const first = try cached(arena, &atoms, &skip, &chainsOf(&atoms), fine, max_points, 1);
    const again = try cached(arena, &atoms, &skip, &chainsOf(&atoms), fine, max_points, 1);
    // The same surface, not one made anew, and the same as one built.
    try std.testing.expectEqual(first.positions.ptr, again.positions.ptr);
    const built = try build(arena, &atoms, &skip, &chainsOf(&atoms), fine, max_points, 1);
    try std.testing.expectEqualSlices(Vec3, built.positions, first.positions);
    try std.testing.expectEqualSlices([4]u32, built.quads, first.quads);
    // Moved atoms, other atoms left out or another smoothness: another.
    atoms[1].pos[0] = 1.6;
    const moved = try cached(arena, &atoms, &skip, &chainsOf(&atoms), fine, max_points, 1);
    try std.testing.expect(moved.positions.ptr != first.positions.ptr);
    const alone = try cached(arena, &atoms, &.{ false, true }, &chainsOf(&atoms), fine, max_points, 1);
    try std.testing.expect(alone.positions.len < moved.positions.len);
    const smoother = try cached(arena, &atoms, &skip, &chainsOf(&atoms), fine, max_points, 2);
    try std.testing.expect(smoother.positions.ptr != moved.positions.ptr);
    // Past the few it keeps, the oldest is given up and made again.
    _ = try cached(arena, &atoms, &skip, &chainsOf(&atoms), fine, max_points, 3);
    _ = try cached(arena, &atoms, &skip, &chainsOf(&atoms), fine, max_points, 4);
    atoms[1].pos[0] = 1.5;
    const remade = try cached(arena, &atoms, &skip, &chainsOf(&atoms), fine, max_points, 1);
    try std.testing.expectEqualSlices(Vec3, built.positions, remade.positions);
    // Without a cache every surface is made anew.
    cache = null;
    const fresh = try cached(arena, &atoms, &skip, &chainsOf(&atoms), fine, max_points, 1);
    try std.testing.expect(fresh.positions.ptr != remade.positions.ptr);
}

test "a smoother surface keeps a lone atom's sphere and fills the neck between two" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const radius = style.vdwRadius("C ".*) + inflate;
    // How far the surface reaches from the axis halfway between two atoms
    // 4.4 A apart, for each smoothness.
    var necks: [3]f32 = undefined;
    for ([_]f32{ 1, 3, 6 }, 0..) |smooth, k| {
        const lone = [_]structure.Atom{
            .{ .pos = .{ 0, 0, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1 },
        };
        const sphere = try build(arena_state.allocator(), &lone, &.{false}, &chainsOf(&lone), fine, max_points, smooth);
        for (sphere.positions) |p| try std.testing.expectApproxEqAbs(radius, vec.length(p), 0.3);

        const pair = [_]structure.Atom{
            .{ .pos = .{ -2.2, 0, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1 },
            .{ .pos = .{ 2.2, 0, 0 }, .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 2 },
        };
        const mesh = try build(arena_state.allocator(), &pair, &.{ false, false }, &chainsOf(&pair), fine, max_points, smooth);
        var neck: f32 = 0;
        for (mesh.positions) |p| {
            if (@abs(p[0]) < 0.5) neck = @max(neck, @sqrt(p[1] * p[1] + p[2] * p[2]));
        }
        necks[k] = neck;
    }
    try std.testing.expect(necks[1] > necks[0] + 0.5);
    try std.testing.expect(necks[2] > necks[1]);
}

test "a vertex belongs to the chain that leads there, so that borders do not follow the grid" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    // Two chains of three atoms side by side, off the grid's lines.
    var atoms: [6]structure.Atom = undefined;
    for (&atoms, 0..) |*atom, k| {
        const chain: u32 = @intCast(k / 3);
        const along: f32 = @floatFromInt(k % 3);
        atom.* = .{ .pos = .{ 1.37 * along + 0.31, 1.9 * @as(f32, @floatFromInt(chain)) + 0.17 * along, 0.23 }, .element = "C ".*, .chain = chain, .entity = 0, .hetero = false, .group = @intCast(k) };
    }
    for ([_]f32{ 1, 3, 6 }) |smooth| {
        const mesh = try build(arena_state.allocator(), &atoms, &@as([6]bool, @splat(false)), &chainsOf(&atoms), fine, max_points, smooth);
        var shared: usize = 0;
        for (mesh.margins) |lead| {
            try std.testing.expect(lead >= 0);
            if (lead < 1) shared += 1;
        }
        // Some vertices lie on the border.
        try std.testing.expect(shared > 0);
    }
}

test "the surface of a packed slab of atoms stays within the reach found for it" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    // Carbon atoms on a cubic lattice at a protein's packing, 12 by 12 by 5.
    const step = 1 / std.math.cbrt(packing);
    var atoms: [12 * 12 * 5]structure.Atom = undefined;
    var lo: Vec3 = @splat(std.math.inf(f32));
    var hi: Vec3 = @splat(-std.math.inf(f32));
    for (&atoms, 0..) |*atom, k| {
        const at: Vec3 = .{ @floatFromInt(k % 12), @floatFromInt(k / 12 % 12), @floatFromInt(k / 144) };
        atom.* = .{ .pos = vec.scale(at, step), .element = "C ".*, .chain = 0, .entity = 0, .hetero = false, .group = 1 };
        for (0..3) |c| {
            lo[c] = @min(lo[c], atom.pos[c]);
            hi[c] = @max(hi[c], atom.pos[c]);
        }
    }
    const skip: [atoms.len]bool = @splat(false);
    var last: f32 = 0;
    for ([_]f32{ 1, 3, 6 }) |smooth| {
        const mesh = try build(arena_state.allocator(), &atoms, &skip, &chainsOf(&atoms), fine, max_points, smooth);
        var farthest: f32 = 0;
        for (mesh.positions) |p| {
            for (0..3) |k| farthest = @max(farthest, @max(lo[k] - p[k], p[k] - hi[k]));
        }
        const allowed = reachPast(lo, hi, smooth);
        try std.testing.expect(farthest <= allowed);
        // Not by much more than it needs.
        try std.testing.expect(farthest > allowed - 1.5);
        // A smoother surface reaches farther.
        try std.testing.expect(allowed > last);
        last = allowed;
    }
}
