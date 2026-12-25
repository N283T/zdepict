//! Several structures in one picture: they are made into one `Structure`,
//! in which each is what a copy is in an assembly (`Structure.copyOf`):
//! `A#2` is chain A of the second. Everything that draws, selects and
//! lists then works on them as on one.

const std = @import("std");
const structure = @import("structure.zig");
const vec = @import("vec.zig");

const Allocator = std.mem.Allocator;
const Structure = structure.Structure;

/// The most structures drawn together.
pub const max_models = 64;

/// How many ordinals the chains and atoms of `s` use.
fn ordinalsOf(s: *const Structure) u32 {
    var most: u32 = @intCast(s.asym_names.len);
    for (s.chains) |chain| most = @max(most, chain.ordinal + 1);
    for (s.atoms) |atom| most = @max(most, atom.chain + 1);
    return most;
}

/// One structure of all of `list`, in order. They stay the caller's.
/// Nothing of the alternate locations is kept, and of the assemblies and
/// the title what the first has.
pub fn merge(gpa: Allocator, list: []const Structure) Allocator.Error!Structure {
    var out: Structure = .{ .arena = .init(gpa) };
    errdefer out.arena.deinit();
    const arena = out.arena.allocator();

    var chain_count: usize = 0;
    var atom_count: usize = 0;
    var link_count: usize = 0;
    var ordinals: usize = 0;
    for (list) |*s| {
        chain_count += s.chains.len;
        atom_count += s.atoms.len;
        out.unnumbered += s.unnumbered;
        out.waters_left = out.waters_left or s.waters_left;
        link_count += s.links.len;
        ordinals += ordinalsOf(s);
    }
    const chains = try arena.alloc(structure.Chain, chain_count);
    const atoms = try arena.alloc(structure.Atom, atom_count);
    const links = try arena.alloc(structure.Link, link_count);
    const asym_names = try arena.alloc([]const u8, ordinals);
    const auth_names = try arena.alloc([]const u8, ordinals);
    const parts = try arena.alloc(structure.Model, list.len);
    var components: std.ArrayList(structure.Component) = .empty;
    var bonds: std.ArrayList(structure.ComponentBond) = .empty;
    var listed_bonds: std.ArrayList(structure.ComponentBond) = .empty;
    var told_bonds: std.ArrayList(structure.ComponentBond) = .empty;

    var chain_at: usize = 0;
    var atom_at: u32 = 0;
    var link_at: usize = 0;
    var ordinal_at: u32 = 0;
    var entity_at: u32 = 0;
    var group_at: u32 = 0;
    out.recorded_ss = true;
    out.recorded_strands = true;
    for (list, parts) |*s, *part| {
        part.* = .{ .start = ordinal_at, .id = try arena.dupe(u8, s.id), .title = try arena.dupe(u8, s.title) };
        const own = ordinalsOf(s);
        // The names of an assembly's copies are written out for each.
        for (0..own) |i| {
            const ordinal: u32 = @intCast(i);
            asym_names[ordinal_at + i] = try arena.dupe(u8, s.chainId(ordinal, .label));
            auth_names[ordinal_at + i] = try arena.dupe(u8, s.chainId(ordinal, .auth));
        }
        var entities: u32 = 0;
        var groups: u32 = 0;
        for (s.chains) |chain| {
            const ordinal = ordinal_at + chain.ordinal;
            chains[chain_at] = .{
                .asym = asym_names[ordinal],
                .auth = auth_names[ordinal],
                .entity = entity_at + chain.entity,
                .ordinal = ordinal,
                .residues = try arena.dupe(structure.Residue, chain.residues),
                .bent = chain.bent,
                .closed = chain.closed,
            };
            chain_at += 1;
            entities = @max(entities, chain.entity + 1);
        }
        for (s.atoms, atoms[atom_at..][0..s.atoms.len]) |atom, *to| {
            to.* = atom;
            to.chain += ordinal_at;
            to.entity += entity_at;
            to.group += group_at;
            entities = @max(entities, atom.entity + 1);
            groups = @max(groups, atom.group + 1);
        }
        for (s.links) |link| {
            links[link_at] = .{ .a = atom_at + link.a, .b = atom_at + link.b, .kind = link.kind, .order = link.order };
            link_at += 1;
        }
        // A component is the same in every file: the first that tells of it
        // is taken at its word.
        for (s.components) |component| {
            const known = for (components.items) |*one| {
                if (one.key == component.key) break one;
            } else null;
            if (known) |one| {
                if (one.name.len == 0 and component.name.len > 0) one.name = try arena.dupe(u8, component.name);
            } else try components.append(arena, .{ .key = component.key, .id = try arena.dupe(u8, component.id), .name = try arena.dupe(u8, component.name) });
        }
        try addBonds(arena, &bonds, s.component_bonds);
        try addBonds(arena, &listed_bonds, s.listed_bonds);
        try addBonds(arena, &told_bonds, s.told_bonds);
        out.hetero_count += s.hetero_count;
        out.recorded_ss = out.recorded_ss and s.recorded_ss;
        out.recorded_strands = out.recorded_strands and s.recorded_strands;
        ordinal_at += own;
        entity_at += entities;
        group_at += groups;
        atom_at += @intCast(s.atoms.len);
    }
    std.mem.sort(structure.Component, components.items, {}, struct {
        fn less(_: void, a: structure.Component, b: structure.Component) bool {
            return a.key < b.key;
        }
    }.less);
    std.mem.sort(structure.ComponentBond, bonds.items, {}, structure.ComponentBond.before);
    std.mem.sort(structure.ComponentBond, listed_bonds.items, {}, structure.ComponentBond.before);
    std.mem.sort(structure.ComponentBond, told_bonds.items, {}, structure.ComponentBond.before);
    out.chains = chains;
    out.atoms = atoms;
    out.links = links;
    out.asym_names = asym_names;
    out.auth_names = auth_names;
    out.models = parts;
    out.components = components.items;
    out.component_bonds = bonds.items;
    out.listed_bonds = listed_bonds.items;
    out.told_bonds = told_bonds.items;
    if (list.len > 0) {
        out.id = parts[0].id;
        out.bent = list[0].bent;
        out.title = parts[0].title;
        out.assemblies = try arena.alloc(structure.Assembly, list[0].assemblies.len);
        for (out.assemblies, list[0].assemblies) |*to, one| to.* = .{ .id = try arena.dupe(u8, one.id), .copies = one.copies };
    }
    return out;
}

/// Which assembly each of several structures is drawn as, written as
/// `--assembly` has it: an id for all of them, `#2=1` for the second alone,
/// or both, such as `1,#3=2`. A comma parts two of these only before a `#`:
/// the ids of PDB files may hold one (`1, 2`).
pub const Assemblies = struct {
    text: []const u8,

    pub const One = struct {
        /// The structure's number, from 1, or `null` for all of them.
        model: ?u32,
        id: []const u8,
    };

    /// The next of them, or `null` at the end.
    pub fn next(self: *Assemblies) ?One {
        if (self.text.len == 0) return null;
        var end: usize = 0;
        while (end < self.text.len) : (end += 1) {
            if (self.text[end] == ',' and std.mem.startsWith(u8, std.mem.trimStart(u8, self.text[end + 1 ..], " "), "#")) break;
        }
        const part = std.mem.trim(u8, self.text[0..end], " ");
        self.text = self.text[@min(end + 1, self.text.len)..];
        // What is no `#n=id` is an id, and then one that no file has.
        const whole: One = .{ .model = null, .id = part };
        if (part.len == 0 or part[0] != '#') return whole;
        const equals = std.mem.indexOfScalar(u8, part, '=') orelse return whole;
        const model = std.fmt.parseInt(u32, std.mem.trim(u8, part[1..equals], " "), 10) catch return whole;
        const id = std.mem.trim(u8, part[equals + 1 ..], " ");
        if (model < 1 or model > max_models or id.len == 0) return whole;
        return .{ .model = model, .id = id };
    }
};

/// The assembly that structure `number`, from 1, is drawn as: its own, or
/// that of all of them; `null` for the deposited coordinates.
pub fn assemblyOf(text: ?[]const u8, number: u32) ?[]const u8 {
    var all: ?[]const u8 = null;
    var own: ?[]const u8 = null;
    var parts: Assemblies = .{ .text = text orelse return null };
    while (parts.next()) |one| {
        const model = one.model orelse {
            all = one.id;
            continue;
        };
        if (model == number) own = one.id;
    }
    return own orelse all;
}

test "an assembly is of all the structures or of one" {
    const text = "1, #3=2,#2=complete_x";
    try std.testing.expectEqualStrings("1", assemblyOf(text, 1).?);
    try std.testing.expectEqualStrings("complete_x", assemblyOf(text, 2).?);
    try std.testing.expectEqualStrings("2", assemblyOf(text, 3).?);
    try std.testing.expectEqual(@as(?[]const u8, null), assemblyOf("#2=1", 1));
    try std.testing.expectEqual(@as(?[]const u8, null), assemblyOf("", 1));
    try std.testing.expectEqual(@as(?[]const u8, null), assemblyOf(null, 1));
    // The id of a PDB file that lists several molecules in one record.
    try std.testing.expectEqualStrings("1, 2", assemblyOf("1, 2", 1).?);
    try std.testing.expectEqualStrings("1, 2", assemblyOf("#2=1, 2,#1=3", 2).?);
    // The later of two for one structure, as of any option.
    try std.testing.expectEqualStrings("4", assemblyOf("#2=1,#2=4", 2).?);
    try std.testing.expectEqualStrings("#0=1", assemblyOf("#0=1", 1).?);
}

/// How one of several structures is moved or turned: `model` is its number,
/// from 1, and `by` Angstroms or degrees along or about the x, y and z axes
/// of the coordinates.
pub const Step = struct {
    model: u32,
    by: [3]f32,
};

/// The middle of what `s` holds, its waters aside: whether they are read
/// must not change where a turn leaves it.
pub fn middle(s: *const Structure) [3]f32 {
    var sum: [3]f64 = .{ 0, 0, 0 };
    var count: f64 = 0;
    for (s.atoms) |atom| {
        if (structure.isWater(atom)) continue;
        for (0..3) |k| sum[k] += atom.pos[k];
        count += 1;
    }
    if (count == 0) return .{ 0, 0, 0 };
    return .{ @floatCast(sum[0] / count), @floatCast(sum[1] / count), @floatCast(sum[2] / count) };
}

/// Moves everything in `s`.
pub fn move(s: *Structure, motion: anytype) void {
    for (s.chains) |chain| {
        for (chain.residues) |*r| {
            r.trace = motion.apply(r.trace);
            if (r.guide) |p| r.guide = motion.apply(p);
            if (r.sugar) |p| r.sugar = motion.apply(p);
            if (r.base_tip) |p| r.base_tip = motion.apply(p);
        }
    }
    for (s.atoms) |*atom| atom.pos = motion.apply(atom.pos);
}

/// Adds those of `more` whose component `all` has nothing of yet.
fn addBonds(arena: std.mem.Allocator, all: *std.ArrayList(structure.ComponentBond), more: []const structure.ComponentBond) std.mem.Allocator.Error!void {
    const before = all.items.len;
    for (more) |bond| {
        const known = for (all.items[0..before]) |one| {
            if (one.comp == bond.comp) break true;
        } else false;
        if (!known) try all.append(arena, bond);
    }
}

const two_chains =
    \\ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C
    \\ATOM      2  CA  GLY A   2       3.800   0.000   0.000  1.00 10.00           C
    \\TER
    \\ATOM      3  CA  ALA B   1       0.000   9.000   0.000  1.00 10.00           C
    \\ATOM      4  CA  GLY B   2       3.800   9.000   0.000  1.00 10.00           C
    \\TER
    \\HETATM    5 ZN    ZN C   1       1.000   4.000   0.000  1.00 10.00          ZN
    \\END
    \\
;

test "structures merged keep their atoms, names and places" {
    const gpa = std.testing.allocator;
    var one = try structure.read(gpa, two_chains, .{});
    defer one.deinit();
    var other = try structure.read(gpa, two_chains, .{});
    defer other.deinit();
    move(&other, @import("fit.zig").Motion{ .to = .{ 100, 0, 0 } });
    var both = try merge(gpa, &.{ one, other });
    defer both.deinit();
    try std.testing.expectEqual(@as(usize, 4), both.chains.len);
    try std.testing.expectEqual(one.atoms.len * 2, both.atoms.len);
    try std.testing.expectEqual(@as(u32, 2), both.copyCount());
    try std.testing.expectEqual(@as(u32, 1), both.copyOf(both.chains[1].ordinal));
    try std.testing.expectEqual(@as(u32, 2), both.copyOf(both.chains[2].ordinal));
    try std.testing.expectEqualStrings("A", both.asymName(both.chains[2].ordinal));
    try std.testing.expectEqual(@as(f32, 100), both.chains[2].residues[0].trace[0]);
    // No residue, entity or chain of one is taken for the other's.
    const last = both.atoms[both.atoms.len - 1];
    try std.testing.expect(last.hetero);
    for (both.atoms[0..one.atoms.len]) |atom| {
        try std.testing.expect(atom.group != last.group and atom.chain != last.chain);
    }
    try std.testing.expect(both.chains[0].entity != both.chains[2].entity);
    var arena: std.heap.ArenaAllocator = .init(gpa);
    defer arena.deinit();
    const chosen = try @import("select.zig").evaluate(arena.allocator(), &both, "#2/A:1", .label);
    try std.testing.expectEqual(@as(usize, 1), std.mem.count(bool, chosen, &.{true}));
    try std.testing.expect(chosen[one.atoms.len]);
}
