//! What a drawing needs from a PDBx/mmCIF entry, and the reader that fills it.
//! (`read` also takes BinaryCIF and the legacy PDB format; see `bcif.zig`
//! and `pdb.zig` for how those differ.)
//!
//! The reader is specific to drawing. Per polymer residue it keeps the few
//! atoms a cartoon is built from; per atom it keeps a position, an element and
//! which chain it belongs to, which is all a space-filling picture needs. It
//! does not keep names, occupancies or anything else of a general atom table.
//!
//! Definitions and edge cases:
//! - Only the first data block and the first model
//!   (`_atom_site.pdbx_PDB_model_num`) are read.
//! - A row is a polymer residue when `label_seq_id` is a number. Its identity
//!   is (`label_asym_id`, `label_seq_id`), so modified residues written as
//!   HETATM stay in the chain.
//! - A residue with a `CA` atom is protein and is traced through `CA`, with
//!   `O` as the guide that sets the ribbon's plane. Otherwise a residue with
//!   `P` or `C4'` is nucleic and is traced through `P` (or `C4'` where `P` is
//!   missing, as at a 5' end). A polymer residue with neither is dropped.
//! - Of a residue's alternate locations one is kept: the one
//!   `Options.altloc` names, or else the first `label_alt_id` of the file.
//!   A residue without that one keeps its first where it has several, and
//!   of one that has one other alone a polymer residue keeps it, so that its
//!   chain does not break, and a water or ligand none (it is placed only in
//!   another conformation). Every residue with alternate locations is
//!   recorded in `Structure.alternates`, whichever is kept.
//! - Water (`HOH`, `DOD`) and hydrogen atoms are dropped everywhere;
//!   `Options.waters` keeps the water, as hetero atoms of one atom each.
//! - Every other atom outside a polymer residue is a hetero atom. This
//!   includes ligands, ions and branched (carbohydrate) entities, and the
//!   residues of a polymer whose rows lack `label_seq_id`, which
//!   `Structure.unnumbered` counts. Hetero
//!   atoms of one residue (`label_asym_id`, `auth_seq_id`, `label_comp_id`)
//!   share a `group`.
//! - A nucleic residue records where its base is drawn from and to: `C1'`
//!   and the base atom furthest along it (`N1` of a purine, recognised by
//!   its `N9`; `N3` of a pyrimidine).
//! - Secondary structure comes from `struct_conf` (types starting with
//!   `HELX`) and `struct_sheet_range`. `recorded_ss` says whether the entry
//!   had either; `secondary.zig` assigns it from geometry when it had not.
//! - With `Options.assembly` set, the result is that biological assembly:
//!   every `pdbx_struct_assembly_gen` row of the assembly is expanded, each
//!   listed chain being copied once per operator. In an operator expression
//!   such as `(1-60)(61-88)` the rightmost group is applied first. Each copy
//!   is a chain of its own with the entity of its original.
//! - `chem_comp_bond`, where the entry has it, gives the bonds of its
//!   ligands (`bonds.zig`); bonds to hydrogen are not kept.
//! - `struct_conn` gives the bonds between residues (`Structure.links`): a
//!   glycan's linkages, a covalently attached ligand, disulfide bridges and
//!   coordination to a metal (`covale`, `disulf`, `metalc`; hydrogen bonds
//!   and the rest are ignored). A row is kept when both its atoms are among
//!   those read and neither is a symmetry copy (`ptnr*_symmetry` other than
//!   `1_555`). The category has to come before `atom_site`, as wwPDB writes
//!   it. In an assembly each copy carries its own links. A link from the
//!   `C` (or `O3'`) of a chain's last residue to the `N` (or `P`) of its
//!   first makes the chain a closed one (`Chain.closed`).
//! - With `Options.positions` set, the file gives the atoms and the
//!   positions come from elsewhere (a trajectory frame): the n-th coordinate
//!   row of the first model takes the n-th position, waters and hydrogens
//!   counted. It is `AtomCountMismatch` when the numbers differ. Such a
//!   file comes out of a simulation, so its solvent goes by other names:
//!   `Options.solvent_names` also drops `SOL`, `WAT`, `TIP3` and the like,
//!   and the lone ions of the bath (`NA`, `CL`, `SOD`, `CLA`, `K`, `POT`
//!   with or without a charge sign).
//! - `ensemble` gives the positions of every model of the file, for playing
//!   an NMR ensemble as a trajectory of its first model. A model whose
//!   number of coordinate rows differs from the first's is left out.
//! - `Structure.trace_rows` is the coordinate row of each residue's trace
//!   atom, in the order of the residues, for superposing frames.
//! - Tag names are matched case-sensitively, as wwPDB writes them.

const std = @import("std");
const cif = @import("cif.zig");
const pdb = @import("pdb.zig");
const gro = @import("gro.zig");
const dictionary = @import("dictionary.zig");
const bcif = @import("bcif.zig");
const vec = @import("vec.zig");
const filament = @import("filament.zig");

const Allocator = std.mem.Allocator;
const Vec3 = vec.Vec3;

pub const SecondaryStructure = enum { coil, helix, strand };
pub const ResidueKind = enum { protein, nucleic };

pub const Residue = struct {
    seq: i32,
    /// `Atom.number` of its atoms.
    number: i32 = 0,
    kind: ResidueKind,
    /// `CA` for protein, `P` or `C4'` for nucleic acid.
    trace: Vec3,
    /// Carbonyl `O` of a protein residue, when present.
    guide: ?Vec3,
    ss: SecondaryStructure = .coil,
    /// `B_iso_or_equiv` of the trace atom; pLDDT in predicted models.
    b_factor: f32 = 0,
    /// `C1'` and the far base atom of a nucleic residue.
    sugar: ?Vec3 = null,
    base_tip: ?Vec3 = null,
    /// `nameKey` of the residue's component id, as its atoms carry it.
    comp_key: u32 = 0,
};

/// Which of a chain's two ids is meant: the one the file's own bookkeeping
/// uses (`label_asym_id`), or the one the authors gave (`auth_asym_id`),
/// which is what papers and PDB files call the chain. One author id may
/// stand for several label ids: a protein, its ligands and its sugars.
pub const ChainIds = enum { label, auth };

pub const Chain = struct {
    /// `label_asym_id`.
    asym: []const u8,
    /// `auth_asym_id`; the same as `asym` where the file has only one id.
    auth: []const u8 = "",
    /// Ordinal of `label_entity_id` in order of first appearance.
    entity: u32,
    /// Ordinal of `label_asym_id` among all asym ids, hetero ones included.
    ordinal: u32,
    residues: []Residue,
    /// Laid along a curve (`bend.zig`).
    bent: bool = false,
    /// Its last residue is joined to its first: by a bond the entry gives
    /// (`closeChains`), as in a cyclic peptide, or by the curve it is laid
    /// along.
    closed: bool = false,

    pub fn id(self: Chain, which: ChainIds) []const u8 {
        return if (which == .auth and self.auth.len > 0) self.auth else self.asym;
    }
};

pub const Atom = struct {
    pos: Vec3,
    /// Element symbol, upper case, padded with a space.
    element: [2]u8,
    /// Ordinals as in `Chain`.
    chain: u32,
    entity: u32,
    hetero: bool,
    /// Residue ordinal; atoms of one residue are consecutive.
    group: u32,
    /// `label_seq_id` of a polymer atom, 0 for a hetero atom.
    seq: i32 = 0,
    /// Hashes of the atom's name and of its component's id, for looking
    /// the atom up in the component's bonds.
    name_key: u32 = 0,
    comp_key: u32 = 0,
    /// The atom's coordinate row in the file's first model, from 0.
    row: u32 = 0,
    /// The residue number people know it by: `auth_seq_id`, or failing
    /// that `label_seq_id`.
    number: i32 = 0,
    /// The insertion code that goes with `number` (`pdbx_PDB_ins_code`,
    /// column 27 of a PDB file), or a space where there is none.
    insertion: u8 = ' ',
    /// The atom's name (`label_atom_id`), padded with spaces; a longer one
    /// is cut at four letters.
    name: [4]u8 = "    ".*,
    /// `B_iso_or_equiv`; pLDDT in predicted models.
    b_factor: f32 = 0,

    /// The atom's name without its padding.
    pub fn nameText(self: *const Atom) []const u8 {
        return std.mem.trimEnd(u8, &self.name, " ");
    }
};

/// An atom's name as `Atom.name` keeps it.
pub fn packName(text: []const u8) [4]u8 {
    var out: [4]u8 = "    ".*;
    const n = @min(text.len, 4);
    @memcpy(out[0..n], text[0..n]);
    return out;
}

/// The id of a component by the hash atoms carry.
pub const Component = struct {
    key: u32,
    id: []const u8,
    /// `_chem_comp.name`, or "" where the file does not give it.
    name: []const u8 = "",
};

/// A biological assembly the file describes.
pub const Assembly = struct {
    /// `pdbx_struct_assembly.id`, which `Options.assembly` takes.
    id: []const u8,
    /// How many times an operator is applied to make it: the operators of
    /// its `pdbx_struct_assembly_gen` rows, those of rows with the same
    /// expression counted once. 1 is the deposited coordinates, or a part
    /// of them.
    copies: usize,
};

/// A bond of a component as its dictionary records it: the two atom names
/// as `nameKey` hashes.
pub const ComponentBond = struct {
    comp: u32,
    a: u32,
    b: u32,
    order: u8,

    pub fn before(_: void, x: ComponentBond, y: ComponentBond) bool {
        return x.comp < y.comp;
    }
};

pub const LinkKind = enum { covalent, disulfide, metal };

/// A bond between atoms of two residues, as indices into `Structure.atoms`.
pub const Link = struct {
    a: u32,
    b: u32,
    kind: LinkKind,
    order: u8 = 1,
};

/// One end of a `struct_conn` row.
pub const LinkEnd = struct {
    asym: []const u8,
    comp: []const u8,
    atom: []const u8,
    /// As `AtomRow.residue_key` of the atom's row.
    residue_key: u64,
    symmetry: ?[]const u8 = null,
};

fn siteKey(asym: []const u8, residue_key: u64, comp: []const u8, name: []const u8) u64 {
    var hasher = std.hash.Wyhash.init(residue_key);
    hasher.update(asym);
    hasher.update("\x00");
    hasher.update(comp);
    hasher.update("\x00");
    hasher.update(name);
    return hasher.final();
}

/// Whether `atom` is the oxygen of a water, kept with `Options.waters`.
pub fn isWater(atom: Atom) bool {
    const water = comptime nameKey("HOH");
    const heavy = comptime nameKey("DOD");
    return atom.hetero and (atom.comp_key == water or atom.comp_key == heavy);
}

/// Whether `comp` is the component id of a water.
fn isWaterName(comp: []const u8) bool {
    return std.mem.eql(u8, comp, "HOH") or std.mem.eql(u8, comp, "DOD");
}

pub fn nameKey(text: []const u8) u32 {
    return @truncate(std.hash.Wyhash.hash(0x6e616d65, text));
}

/// `Structure.ring_rank` of what is not a polymer chain.
pub const no_rank = std.math.maxInt(u32);

/// A residue of the file with alternate locations (`label_alt_id`), in
/// the asymmetric unit, whichever of them is kept.
pub const Alternate = struct {
    asym: []const u8,
    auth: []const u8,
    comp: []const u8,
    /// `Atom.number` and `Atom.insertion`.
    number: i32,
    insertion: u8 = ' ',
    /// In a polymer chain, not a ligand or a water.
    polymer: bool,
    /// Its alternate locations, in the order of the file (at most eight).
    letters: [8]Letter = undefined,
    letter_count: u8 = 0,

    pub const Letter = struct {
        bytes: [4]u8 = undefined,
        len: u8 = 0,
        /// Its rows, those of hydrogen aside.
        atoms: u32 = 0,
        /// The sum of their occupancies, of those that give one.
        occupancy_sum: f32 = 0,
        occupied: u32 = 0,

        pub fn text(self: *const Letter) []const u8 {
            return self.bytes[0..self.len];
        }

        /// The mean occupancy of its atoms, where the file gives one.
        pub fn occupancy(self: Letter) ?f32 {
            if (self.occupied == 0) return null;
            return self.occupancy_sum / @as(f32, @floatFromInt(self.occupied));
        }
    };

    pub fn all(self: *const Alternate) []const Letter {
        return self.letters[0..self.letter_count];
    }
};

/// One of several structures made into one.
pub const Model = struct {
    /// The ordinal of its first chain.
    start: u32,
    id: []const u8,
    title: []const u8,
};

pub const Structure = struct {
    arena: std.heap.ArenaAllocator,
    /// The residues of the file with alternate locations.
    alternates: []Alternate = &.{},
    /// Set when `atoms`, `residue_store` and `trace_rows` are not the
    /// arena's but this allocator's, each a block of its own.
    heap: ?Allocator = null,
    /// The residues of every chain, which `chains` slices, when `heap` is set.
    residue_store: []Residue = &.{},
    chains: []Chain = &.{},
    /// Every heavy atom that is not water, in file order.
    atoms: []Atom = &.{},
    hetero_count: usize = 0,
    /// Residues of the file that are amino acids or nucleotides written as
    /// `ATOM` and yet have no `label_seq_id`, which makes ligands of them.
    unnumbered: usize = 0,
    /// The file has waters, which were not read (`Options.waters`).
    waters_left: bool = false,
    recorded_ss: bool = false,
    /// Whether the entry records a strand (`struct_sheet_range`, `SHEET`).
    /// Predicted models record helices only.
    recorded_strands: bool = false,
    /// Bonds of the components the entry describes, sorted by component.
    component_bonds: []ComponentBond = &.{},
    /// Bonds of residues of any other component that is in the program's
    /// dictionary, sorted by `dictionary.shape`, which `ComponentBond.comp`
    /// is here.
    listed_bonds: []ComponentBond = &.{},
    /// Double and triple bonds of the residues left, sorted likewise.
    told_bonds: []ComponentBond = &.{},
    /// Bonds between residues.
    links: []Link = &.{},
    /// Coordinate row of each residue's trace atom, chain after chain. Not
    /// kept for an assembly.
    trace_rows: []u32 = &.{},
    /// Ids of the components that occur, sorted by key.
    components: []Component = &.{},
    /// `label_asym_id` by ordinal. An assembly's copies continue the
    /// ordinals, so take an atom's `chain` modulo the length.
    asym_names: [][]const u8 = &.{},
    /// `auth_asym_id` by the same ordinal.
    auth_names: [][]const u8 = &.{},
    /// `_entry.id` and `_struct.title`, each "" where the file has none.
    /// mmCIF and BinaryCIF only.
    id: []const u8 = "",
    title: []const u8 = "",
    /// Of several structures made into one (`models.merge`): what each was.
    /// `asym_names` then has a name for every ordinal.
    models: []Model = &.{},
    /// Every assembly of the file, in its order, whichever was read.
    assemblies: []Assembly = &.{},
    /// By chain ordinal: the place of the polymer chain round the axis the
    /// picture looks along, by the centre of its trace, counted clockwise
    /// from 0 for the chain nearest twelve o'clock (either side of it);
    /// `no_rank` for any other ordinal. Set by
    /// whoever chooses the view.
    ring_rank: []u32 = &.{},
    /// The helix the copies of the assembly, or the chains, lie on, where
    /// they do. Set by whoever chooses the view.
    lattice: ?filament.Lattice = null,
    /// Laid along a curve (`bend.zig`), or the first of the structures made
    /// into it was. The automatic view then looks down z, so that the curve is
    /// seen as it was given.
    bent: bool = false,
    /// Of an assembly: the rotations of the operators that made its
    /// copies of one set of chains: those of all the
    /// `pdbx_struct_assembly_gen` rows that list the same chains, of the
    /// set with the most. Two of them differ by a symmetry of the assembly.
    rotations: []vec.Mat3 = &.{},

    /// Orders the polymer chains round the axis of `view` (`ring_rank`),
    /// where `view` turns a position to the picture's x right, y up.
    pub fn rankRound(self: *Structure, view: anytype) Allocator.Error!void {
        const ordinals = (if (self.chains.len > 0) blk: {
            var most: u32 = 0;
            for (self.chains) |chain| most = @max(most, chain.ordinal);
            break :blk most + 1;
        } else 0);
        const rank = try self.arena.allocator().alloc(u32, @max(ordinals, self.asym_names.len));
        @memset(rank, no_rank);
        self.ring_rank = rank;
        if (self.chains.len == 0) return;
        const angles = try self.arena.allocator().alloc(f32, self.chains.len);
        var middle: [2]f32 = .{ 0, 0 };
        var counted: f32 = 0;
        const centres = try self.arena.allocator().alloc([2]f32, self.chains.len);
        for (self.chains, centres) |chain, *centre| {
            var sum: [2]f32 = .{ 0, 0 };
            for (chain.residues) |r| {
                const p = view.apply(r.trace);
                sum = .{ sum[0] + p[0], sum[1] + p[1] };
            }
            const n: f32 = @floatFromInt(@max(chain.residues.len, 1));
            centre.* = .{ sum[0] / n, sum[1] / n };
            middle = .{ middle[0] + centre[0], middle[1] + centre[1] };
            counted += 1;
        }
        middle = .{ middle[0] / counted, middle[1] / counted };
        // Clockwise from twelve o'clock, in [0, 2 pi).
        for (centres, angles) |centre, *angle| {
            const a = std.math.atan2(centre[0] - middle[0], centre[1] - middle[1]);
            angle.* = if (a < 0) a + 2 * std.math.pi else a;
        }
        const order = try self.arena.allocator().alloc(u32, self.chains.len);
        for (order, 0..) |*one, i| one.* = @intCast(i);
        std.mem.sort(u32, order, angles, struct {
            fn less(by: []f32, a: u32, b: u32) bool {
                return by[a] < by[b];
            }
        }.less);
        // The first is the chain nearest twelve o'clock, either side of it.
        var start: usize = 0;
        for (order, 0..) |chain_index, place| {
            const off = @min(angles[chain_index], 2 * std.math.pi - angles[chain_index]);
            const best = @min(angles[order[start]], 2 * std.math.pi - angles[order[start]]);
            if (off < best) start = place;
        }
        for (order, 0..) |chain_index, place| rank[self.chains[chain_index].ordinal] = @intCast((place + order.len - start) % order.len);
    }

    /// The id of the component with this `comp_key`, or "".
    pub fn componentId(self: *const Structure, comp: u32) []const u8 {
        for (self.components) |component| {
            if (component.key == comp) return component.id;
        }
        return "";
    }

    /// The name of the component with this `comp_key`, or "".
    pub fn componentName(self: *const Structure, comp: u32) []const u8 {
        for (self.components) |component| {
            if (component.key == comp) return component.name;
        }
        return "";
    }

    pub fn asymName(self: *const Structure, ordinal: u32) []const u8 {
        if (self.asym_names.len == 0) return "";
        return self.asym_names[ordinal % self.asym_names.len];
    }

    /// The copy of an assembly the chain with this ordinal is in, counted
    /// from 1 in the order the assembly's operators make the copies; 1 for
    /// the deposited coordinates. Of several structures drawn together it
    /// is which of them.
    pub fn copyOf(self: *const Structure, ordinal: u32) u32 {
        if (self.models.len > 0) {
            var model: u32 = 0;
            for (self.models) |one| {
                if (one.start <= ordinal) model += 1;
            }
            return @max(model, 1);
        }
        if (self.asym_names.len == 0) return 1;
        return @intCast(ordinal / self.asym_names.len + 1);
    }

    /// How many copies of its chains the structure holds: those of an
    /// assembly, or 1.
    pub fn copyCount(self: *const Structure) u32 {
        if (self.models.len > 0) return @intCast(self.models.len);
        var most: u32 = 0;
        for (self.chains) |chain| most = @max(most, chain.ordinal);
        if (self.atoms.len > 0) most = @max(most, self.atoms[self.atoms.len - 1].chain);
        return self.copyOf(most);
    }

    /// The id of the chain with this ordinal, hetero ones included.
    pub fn chainId(self: *const Structure, ordinal: u32, which: ChainIds) []const u8 {
        if (which == .auth and self.auth_names.len > 0) return self.auth_names[ordinal % self.auth_names.len];
        return self.asymName(ordinal);
    }

    pub fn deinit(self: *Structure) void {
        if (self.heap) |heap| {
            heap.free(self.atoms);
            heap.free(self.residue_store);
            heap.free(self.trace_rows);
        }
        self.arena.deinit();
    }

    /// Leaves out the waters (`isWater`) farther than `reach` A from every
    /// polymer atom, keeping those buried in the structure and its first
    /// shell; the links of the rest are kept, between the same atoms.
    /// `scratch` is for the search.
    pub fn keepWatersNear(self: *Structure, scratch: Allocator, reach: f32) Allocator.Error!void {
        const Cell = [3]i32;
        const size = @max(reach, 0.5);
        const cellOf = struct {
            fn f(p: Vec3, side: f32) Cell {
                return .{ vec.cell(p[0] / side), vec.cell(p[1] / side), vec.cell(p[2] / side) };
            }
        }.f;
        var cells: std.AutoHashMapUnmanaged(Cell, std.ArrayList(Vec3)) = .empty;
        defer {
            var lists = cells.valueIterator();
            while (lists.next()) |list| list.deinit(scratch);
            cells.deinit(scratch);
        }
        for (self.atoms) |atom| {
            if (atom.hetero) continue;
            const entry = try cells.getOrPut(scratch, cellOf(atom.pos, size));
            if (!entry.found_existing) entry.value_ptr.* = .empty;
            try entry.value_ptr.append(scratch, atom.pos);
        }
        const keeps = try scratch.alloc(bool, self.atoms.len);
        defer scratch.free(keeps);
        for (self.atoms, keeps) |atom, *keep| {
            keep.* = !isWater(atom) or near: {
                const at = cellOf(atom.pos, size);
                for (0..27) |k| {
                    const offset: Cell = .{ @as(i32, @intCast(k % 3)) - 1, @as(i32, @intCast(k / 3 % 3)) - 1, @as(i32, @intCast(k / 9)) - 1 };
                    const list = cells.get(.{ at[0] +% offset[0], at[1] +% offset[1], at[2] +% offset[2] }) orelse continue;
                    for (list.items) |p| {
                        if (vec.distance(p, atom.pos) <= reach) break :near true;
                    }
                }
                break :near false;
            };
        }
        try self.keepWaters(scratch, keeps);
    }

    /// The number of points on a water's sphere `keepWatersBuried` tries.
    pub const buried_points = 10_000;
    /// The radius of the solvent probe, in Angstrom.
    pub const probe_radius = 1.4;

    /// Bondi's van der Waals radius of an element (C, N, O, S), and 1.80
    /// Angstrom for every other.
    pub fn buriedRadius(element: [2]u8) f64 {
        return switch (element[0]) {
            'C' => if (element[1] == ' ') 1.70 else 1.80,
            'N' => if (element[1] == ' ') 1.55 else 1.80,
            'O' => if (element[1] == ' ') 1.52 else 1.80,
            else => 1.80,
        };
    }

    /// Keeps only the buried waters: those whose oxygen has no surface a
    /// solvent molecule can touch when the other atoms are there. It is
    /// the method of Shrake and Rupley: `points` points (golden-spiral,
    /// the same every time) on the sphere of the water's oxygen, 1.52
    /// Angstrom, grown by the probe's 1.4, and a water is buried when
    /// every one of them lies inside some atom's sphere grown by the
    /// probe too. The atoms are every atom that is not a water (radii from
    /// `buriedRadius`); the other waters stand aside, so that the water
    /// in a cavity full of water is buried as well.
    pub fn keepWatersBuried(self: *Structure, scratch: Allocator, points: usize) Allocator.Error!void {
        const reach = 1.52 + probe_radius;
        // Two spheres meet only within this: the water's and the largest
        // atom's, each grown by the probe.
        const side: f64 = reach + 1.80 + probe_radius;
        const Cell = [3]i64;
        const cellOf = struct {
            fn f(p: [3]f64, size: f64) Cell {
                return .{ @intFromFloat(@floor(p[0] / size)), @intFromFloat(@floor(p[1] / size)), @intFromFloat(@floor(p[2] / size)) };
            }
        }.f;
        const wide = struct {
            fn f(p: Vec3) [3]f64 {
                return .{ p[0], p[1], p[2] };
            }
        }.f;
        var cells: std.AutoHashMapUnmanaged(Cell, std.ArrayList(u32)) = .empty;
        defer {
            var lists = cells.valueIterator();
            while (lists.next()) |list| list.deinit(scratch);
            cells.deinit(scratch);
        }
        var any_water = false;
        for (self.atoms, 0..) |atom, i| {
            if (isWater(atom)) {
                any_water = true;
                continue;
            }
            const entry = try cells.getOrPut(scratch, cellOf(wide(atom.pos), side));
            if (!entry.found_existing) entry.value_ptr.* = .empty;
            try entry.value_ptr.append(scratch, @intCast(i));
        }
        if (!any_water) return;
        // The points, from pole to pole round a golden-angle spiral.
        const dots = try scratch.alloc([3]f64, @max(points, 1));
        defer scratch.free(dots);
        const turn = std.math.pi * (3 - @sqrt(5.0));
        for (dots, 0..) |*dot, k| {
            const kf: f64 = @floatFromInt(k);
            const y = 1 - (kf + 0.5) * 2 / @as(f64, @floatFromInt(dots.len));
            const r = @sqrt(1 - y * y);
            dot.* = .{ @cos(kf * turn) * r, y, @sin(kf * turn) * r };
        }
        // The atoms whose grown spheres reach the water's, their centres
        // and their grown radii squared.
        var near: std.ArrayList(struct { at: [3]f64, r2: f64 }) = .empty;
        defer near.deinit(scratch);
        const keeps = try scratch.alloc(bool, self.atoms.len);
        defer scratch.free(keeps);
        for (self.atoms, keeps) |atom, *keep| {
            if (!isWater(atom)) {
                keep.* = true;
                continue;
            }
            const c = wide(atom.pos);
            near.clearRetainingCapacity();
            const at = cellOf(c, side);
            for (0..27) |k| {
                const offset: Cell = .{ @as(i64, @intCast(k % 3)) - 1, @as(i64, @intCast(k / 3 % 3)) - 1, @as(i64, @intCast(k / 9)) - 1 };
                const list = cells.get(.{ at[0] + offset[0], at[1] + offset[1], at[2] + offset[2] }) orelse continue;
                for (list.items) |index| {
                    const other = wide(self.atoms[index].pos);
                    const grown = buriedRadius(self.atoms[index].element) + probe_radius;
                    const d = @sqrt((c[0] - other[0]) * (c[0] - other[0]) + (c[1] - other[1]) * (c[1] - other[1]) + (c[2] - other[2]) * (c[2] - other[2]));
                    if (d < reach + grown) try near.append(scratch, .{ .at = other, .r2 = grown * grown });
                }
            }
            // Buried until a point is found outside every grown sphere.
            keep.* = for (dots) |dot| {
                const p: [3]f64 = .{ c[0] + reach * dot[0], c[1] + reach * dot[1], c[2] + reach * dot[2] };
                const open = for (near.items) |one| {
                    const dx = p[0] - one.at[0];
                    const dy = p[1] - one.at[1];
                    const dz = p[2] - one.at[2];
                    if (dx * dx + dy * dy + dz * dz < one.r2) break false;
                } else true;
                if (open) break false;
            } else true;
        }
        try self.keepWaters(scratch, keeps);
    }

    /// Leaves out the waters (`isWater`) that `keep`, true or false for
    /// each atom, does not keep; the links of the rest are kept, between
    /// the same atoms.
    pub fn keepWaters(self: *Structure, scratch: Allocator, keep: []const bool) Allocator.Error!void {
        std.debug.assert(keep.len == self.atoms.len);
        // Where each atom goes, or `null` if it is left out.
        const moved = try scratch.alloc(?u32, self.atoms.len);
        defer scratch.free(moved);
        var kept: usize = 0;
        for (self.atoms, keep, moved) |atom, kept_here, *to| {
            const stays = kept_here or !isWater(atom);
            to.* = if (stays) @intCast(kept) else null;
            if (stays) kept += 1;
        }
        if (kept == self.atoms.len) return;
        const owner = self.heap orelse self.arena.allocator();
        const atoms = try owner.alloc(Atom, kept);
        for (self.atoms, moved) |atom, to| {
            if (to) |index| atoms[index] = atom;
        }
        self.hetero_count -= self.atoms.len - kept;
        if (self.heap) |heap| heap.free(self.atoms);
        self.atoms = atoms;
        var links: usize = 0;
        for (self.links) |link| {
            const a = moved[link.a] orelse continue;
            const b = moved[link.b] orelse continue;
            self.links[links] = .{ .a = a, .b = b, .kind = link.kind, .order = link.order };
            links += 1;
        }
        self.links = self.links[0..links];
    }

    /// The recorded bonds of the component with this `comp_key`, if any.
    pub fn componentBonds(self: *const Structure, comp: u32) []const ComponentBond {
        return bondsOf(self.component_bonds, comp);
    }

    /// The bonds the program's dictionary has for residues of this
    /// `dictionary.shape`, if any.
    pub fn listedBonds(self: *const Structure, shape: u32) []const ComponentBond {
        return bondsOf(self.listed_bonds, shape);
    }

    /// The order of the bond between two atoms, close enough to be bonded, of
    /// a residue whose bonds neither the entry nor the dictionary has.
    pub fn toldOrder(self: *const Structure, shape: u32, a: Atom, b: Atom) u8 {
        for (bondsOf(self.told_bonds, shape)) |bond| {
            if (bond.a == a.name_key and bond.b == b.name_key or bond.a == b.name_key and bond.b == a.name_key) return bond.order;
        }
        return 1;
    }

    fn bondsOf(all: []const ComponentBond, comp: u32) []const ComponentBond {
        var lo: usize = 0;
        var hi: usize = all.len;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            if (all[mid].comp < comp) lo = mid + 1 else hi = mid;
        }
        var end = lo;
        while (end < all.len and all[end].comp == comp) end += 1;
        return all[lo..end];
    }

    pub fn residueCount(self: *const Structure) usize {
        var n: usize = 0;
        for (self.chains) |chain| n += chain.residues.len;
        return n;
    }
};

pub const ReadError = cif.Error || bcif.Error || Allocator.Error || error{ NoCoordinates, AssemblyNotFound, BadAssembly, AtomCountMismatch };

/// Positions for every coordinate row of a file, one array per axis.
pub const Positions = struct {
    x: []const f32,
    y: []const f32,
    z: []const f32,
};

/// The coordinate rows of every model of a file, model after model.
pub const Ensemble = struct {
    /// Coordinate rows per model.
    rows: usize = 0,
    count: usize = 0,
    x: []f32 = &.{},
    y: []f32 = &.{},
    z: []f32 = &.{},

    pub fn deinit(self: *Ensemble, gpa: Allocator) void {
        gpa.free(self.x);
        gpa.free(self.y);
        gpa.free(self.z);
    }

    pub fn model(self: *const Ensemble, index: usize) Positions {
        const from = index * self.rows;
        return .{ .x = self.x[from..][0..self.rows], .y = self.y[from..][0..self.rows], .z = self.z[from..][0..self.rows] };
    }
};

/// Positions of the models as they are read.
const Collected = struct {
    x: std.ArrayList(f32) = .empty,
    y: std.ArrayList(f32) = .empty,
    z: std.ArrayList(f32) = .empty,
    /// Where each model after the first starts.
    starts: std.ArrayList(usize) = .empty,
    last: ?u64 = null,
};

pub const Options = struct {
    /// `pdbx_struct_assembly.id` to build, or `null` for the deposited
    /// coordinates.
    assembly: ?[]const u8 = null,
    /// Take the atoms' positions from here instead of from the file.
    positions: ?Positions = null,
    /// Drop what a simulation calls its water and bath ions.
    solvent_names: bool = false,
    /// Keep the water (`HOH`, `DOD`) of a crystal structure.
    waters: bool = false,
    /// The alternate location (`label_alt_id`, column 17 of a PDB file)
    /// kept: this one where a residue has it, else, of a residue that has
    /// several others, its first, and of one that has one other alone,
    /// that one in a polymer and nothing outside one; `null` is the first
    /// of the file.
    altloc: ?[]const u8 = null,
    /// The alternate location kept of some residues in place of `altloc`,
    /// by `alternateKey`.
    altloc_by_residue: ?*const AltlocByResidue = null,
};

/// Alternate locations by residue, as `alternateKey` names residues.
pub const AltlocByResidue = std.AutoHashMapUnmanaged(u64, []const u8);

/// A residue's name for `Options.altloc_by_residue`: its chain's
/// `label_asym_id`, its number and insertion code (`Atom.number`,
/// `Atom.insertion`) and its component's `nameKey`.
pub fn alternateKey(asym: []const u8, number: i32, insertion: u8, comp_key: u32) u64 {
    var hash = std.hash.Wyhash.init(0);
    hash.update(asym);
    hash.update(std.mem.asBytes(&number));
    hash.update(&.{insertion});
    hash.update(std.mem.asBytes(&comp_key));
    return hash.final();
}

const Category = enum { atom_site, struct_conf, struct_sheet_range, pdbx_struct_assembly_gen, pdbx_struct_oper_list, chem_comp_bond, struct_conn, entry, @"struct", chem_comp };

const AtomField = enum {
    group_PDB,
    type_symbol,
    label_atom_id,
    label_comp_id,
    label_asym_id,
    auth_asym_id,
    label_seq_id,
    Cartn_x,
    Cartn_y,
    Cartn_z,
    pdbx_PDB_model_num,
    label_entity_id,
    auth_seq_id,
    B_iso_or_equiv,
    occupancy,
    label_alt_id,
    pdbx_PDB_ins_code,
};
const ConfField = enum { conf_type_id, beg_label_asym_id, beg_label_seq_id, end_label_seq_id };
const SheetField = enum { beg_label_asym_id, beg_label_seq_id, end_label_seq_id };
const GenField = enum { assembly_id, oper_expression, asym_id_list };
const BondField = enum { comp_id, atom_id_1, atom_id_2, value_order };
const EntryField = enum { id };
const StructField = enum { title };
const CompField = enum { id, name };
const ConnField = enum {
    conn_type_id,
    pdbx_value_order,
    ptnr1_label_asym_id,
    ptnr1_label_comp_id,
    ptnr1_label_seq_id,
    ptnr1_auth_seq_id,
    ptnr1_label_atom_id,
    ptnr1_symmetry,
    ptnr2_label_asym_id,
    ptnr2_label_comp_id,
    ptnr2_label_seq_id,
    ptnr2_auth_seq_id,
    ptnr2_label_atom_id,
    ptnr2_symmetry,
};
const OperField = enum {
    id,
    @"matrix[1][1]",
    @"matrix[1][2]",
    @"matrix[1][3]",
    @"vector[1]",
    @"matrix[2][1]",
    @"matrix[2][2]",
    @"matrix[2][3]",
    @"vector[2]",
    @"matrix[3][1]",
    @"matrix[3][2]",
    @"matrix[3][3]",
    @"vector[3]",
};

/// Rigid transform `x -> m x + t`, rows of `m` then `t`.
const Transform = struct {
    m: [3]Vec3 = vec.identity,
    t: Vec3 = .{ 0, 0, 0 },

    fn apply(self: Transform, p: Vec3) Vec3 {
        return vec.add(vec.apply(self.m, p), self.t);
    }

    /// The transform that applies `inner` first and then `self`.
    fn after(self: Transform, inner: Transform) Transform {
        var out: Transform = undefined;
        for (0..3) |i| {
            for (0..3) |j| {
                out.m[i][j] = self.m[i][0] * inner.m[0][j] + self.m[i][1] * inner.m[1][j] + self.m[i][2] * inner.m[2][j];
            }
        }
        out.t = self.apply(inner.t);
        return out;
    }
};

const Oper = struct { id: []const u8, transform: Transform };
const Gen = struct { assembly: []const u8, expression: []const u8, asyms: []const u8 };

fn FieldOf(comptime category: Category) type {
    return switch (category) {
        .atom_site => AtomField,
        .struct_conf => ConfField,
        .struct_sheet_range => SheetField,
        .pdbx_struct_assembly_gen => GenField,
        .pdbx_struct_oper_list => OperField,
        .chem_comp_bond => BondField,
        .struct_conn => ConnField,
        .entry => EntryField,
        .@"struct" => StructField,
        .chem_comp => CompField,
    };
}

const max_fields = @max(std.enums.values(AtomField).len, std.enums.values(OperField).len, std.enums.values(ConnField).len);
const Row = [max_fields]?cif.Value;
const empty_row: Row = @splat(null);

fn fieldIndex(category: Category, item: []const u8) ?usize {
    switch (category) {
        inline else => |c| {
            const field = std.meta.stringToEnum(FieldOf(c), item) orelse return null;
            return @backingInt(field);
        },
    }
}

fn get(row: *const Row, field: anytype) ?[]const u8 {
    const value = row[@backingInt(field)] orelse return null;
    if (value.isNull()) return null;
    return value.text;
}

const Range = struct {
    asym: []const u8,
    beg: i32,
    end: i32,
    ss: SecondaryStructure,
};

/// One coordinate row, whatever format it came from.
pub const AtomRow = struct {
    pos: Vec3,
    /// Chain identity: `label_asym_id`, or the chain ID of a PDB file.
    asym: []const u8,
    /// `auth_asym_id`, when the format has one apart from `asym`.
    auth: ?[]const u8 = null,
    name: []const u8 = "",
    comp: []const u8 = "",
    element: [2]u8,
    /// Position in the polymer, or `null` for an atom outside one.
    seq: ?i32,
    /// Anything that differs between two residues of one chain.
    residue_key: u64,
    alt: ?[]const u8 = null,
    /// `null` stands for "the chain is its own entity".
    entity: ?[]const u8 = null,
    /// Anything that differs between two models.
    model: ?u64 = null,
    b_factor: f32 = 0,
    /// `occupancy`, where the file gives it.
    occupancy: ?f32 = null,
    /// `auth_seq_id`, when the format has one apart from `seq`.
    number: ?i32 = null,
    /// See `Atom.insertion`.
    insertion: u8 = ' ',
    /// `group_PDB` is `ATOM`: an atom of a polymer by what the file says.
    polymer: bool = false,
    /// A `HETATM` of a PDB file, which may be of a ligand whatever its
    /// residue looks like.
    loose: bool = false,
    /// Set by the builder: the row's place among the first model's rows.
    index: usize = 0,
};

/// The insertion code a file gives as text: its first letter, or a space
/// for none (`?`, `.` or nothing).
pub fn insertionOf(text: ?[]const u8) u8 {
    const t = text orelse return ' ';
    if (t.len == 0 or std.mem.eql(u8, t, "?") or std.mem.eql(u8, t, ".")) return ' ';
    return t[0];
}

pub fn key(text: []const u8) u64 {
    return std.hash.Wyhash.hash(0, text);
}

const Pending = struct {
    asym: []const u8,
    seq: i32,
    /// First atom of the residue in `Builder.atoms`.
    first_atom: usize,
    ca_row: u32 = 0,
    p_row: u32 = 0,
    c4_row: u32 = 0,
    ca: ?Vec3 = null,
    o: ?Vec3 = null,
    p: ?Vec3 = null,
    c4: ?Vec3 = null,
    c1: ?Vec3 = null,
    n1: ?Vec3 = null,
    n3: ?Vec3 = null,
    n9: ?Vec3 = null,
    b_ca: f32 = 0,
    b_p: f32 = 0,
    /// Every row so far was `AtomRow.loose`.
    loose: bool = true,
};

/// A residue of `AtomRow.loose` rows alone: its place among the residues and
/// its atoms.
const LooseResidue = struct { residue: usize, first: usize, end: usize };

const PendingLink = struct { a: u64, b: u64, kind: LinkKind, order: u8 };
const no_atom = std.math.maxInt(u32);

const ChainSpan = struct { asym: []const u8, entity: u32, ordinal: u32, start: usize, len: usize };

pub const Builder = struct {
    scratch: Allocator,
    /// Where the atoms, the residues and their rows are kept while they
    /// are read, when it is not `scratch`: an arena cannot give back what a
    /// growing list has outgrown, and of an entry of millions of atoms that
    /// is several times the atoms themselves. `finish` then hands these
    /// lists to the structure instead of copying them.
    heap: ?Allocator = null,
    /// Two residues with the same chain and sequence number are still two
    /// residues when their keys differ (PDB insertion codes), and a polymer
    /// residue that cannot be traced becomes a hetero group (a ligand
    /// written inside a chain). mmCIF needs neither.
    pdb_rules: bool = false,
    positions: ?Positions = null,
    solvent_names: bool = false,
    waters: bool = false,
    /// See `Options.altloc`.
    altloc: ?[]const u8 = null,
    /// See `Options.altloc_by_residue`.
    altloc_by_residue: ?*const AltlocByResidue = null,
    /// Rows of the current residue at an alternate location other than
    /// `altloc`, kept until the residue ends in case it has none at that
    /// one; and whether it has.
    deferred: std.ArrayList(AtomRow) = .empty,
    altloc_seen: bool = false,
    /// Set while the rows `deferred` held are placed.
    settling: bool = false,
    /// The residues with alternate locations, and where each is in it.
    alternates: std.ArrayList(Alternate) = .empty,
    alternate_at: std.AutoHashMapUnmanaged(u64, u32) = .empty,
    /// Coordinate rows of the first model seen so far.
    rows: usize = 0,
    trace_rows: std.ArrayList(u32) = .empty,
    loose_residues: std.ArrayList(LooseResidue) = .empty,
    residues: std.ArrayList(Residue) = .empty,
    spans: std.ArrayList(ChainSpan) = .empty,
    atoms: std.ArrayList(Atom) = .empty,
    hetero_count: usize = 0,
    /// See `Structure.unnumbered`.
    unnumbered: usize = 0,
    /// See `Structure.waters_left`.
    waters_left: bool = false,
    ranges: std.ArrayList(Range) = .empty,
    gens: std.ArrayList(Gen) = .empty,
    opers: std.ArrayList(Oper) = .empty,
    comp_bonds: std.ArrayList(ComponentBond) = .empty,
    links: std.ArrayList(PendingLink) = .empty,
    components: std.AutoHashMapUnmanaged(u32, []const u8) = .empty,
    /// `_chem_comp.name` by the component's key.
    component_names: std.AutoHashMapUnmanaged(u32, []const u8) = .empty,
    /// `_entry.id` and `_struct.title`.
    entry_id: []const u8 = "",
    title: []const u8 = "",
    /// Atom index of each site a link names, once its row has been read.
    sites: std.AutoHashMapUnmanaged(u64, u32) = .empty,
    pending: ?Pending = null,
    first_model: ?u64 = null,
    /// Set to keep the positions of every model (`ensemble`).
    collected: ?*Collected = null,
    asyms: std.StringHashMapUnmanaged(u32) = .empty,
    /// The author's chain id of each asym, by ordinal: that of its first atom.
    auths: std.ArrayList([]const u8) = .empty,
    entities: std.StringHashMapUnmanaged(u32) = .empty,
    group: u32 = 0,
    // Identity of the residue the previous atom belonged to.
    last_asym: []const u8 = "",
    last_key: u64 = 0,
    last_comp: []const u8 = "",
    /// The alternate location kept for the current residue.
    kept_alt: ?[]const u8 = null,
    pending_entity: u32 = 0,
    pending_ordinal: u32 = 0,

    fn ordinal(self: *Builder, map: *std.StringHashMapUnmanaged(u32), text: []const u8) Allocator.Error!u32 {
        const entry = try map.getOrPut(self.scratch, text);
        if (!entry.found_existing) entry.value_ptr.* = map.count() - 1;
        return entry.value_ptr.*;
    }

    fn row(self: *Builder, category: Category, values: *const Row) Allocator.Error!void {
        switch (category) {
            .atom_site => try self.atom(values),
            .struct_conf => {
                const kind = get(values, ConfField.conf_type_id) orelse return;
                if (!std.mem.startsWith(u8, kind, "HELX")) return;
                try self.range(
                    .helix,
                    get(values, ConfField.beg_label_asym_id),
                    get(values, ConfField.beg_label_seq_id),
                    get(values, ConfField.end_label_seq_id),
                );
            },
            .struct_sheet_range => try self.range(
                .strand,
                get(values, SheetField.beg_label_asym_id),
                get(values, SheetField.beg_label_seq_id),
                get(values, SheetField.end_label_seq_id),
            ),
            .pdbx_struct_assembly_gen => try self.gens.append(self.scratch, .{
                .assembly = get(values, GenField.assembly_id) orelse return,
                .expression = get(values, GenField.oper_expression) orelse return,
                .asyms = get(values, GenField.asym_id_list) orelse return,
            }),
            .entry => self.entry_id = get(values, EntryField.id) orelse return,
            .@"struct" => self.title = get(values, StructField.title) orelse return,
            .chem_comp => try self.addComponentName(
                get(values, CompField.id) orelse return,
                get(values, CompField.name) orelse return,
            ),
            .chem_comp_bond => try self.addComponentBond(
                get(values, BondField.comp_id) orelse return,
                get(values, BondField.atom_id_1) orelse return,
                get(values, BondField.atom_id_2) orelse return,
                get(values, BondField.value_order) orelse "sing",
            ),
            .struct_conn => {
                const F = ConnField;
                try self.addLink(
                    get(values, F.conn_type_id) orelse return,
                    get(values, F.pdbx_value_order) orelse "sing",
                    .{
                        .asym = get(values, F.ptnr1_label_asym_id) orelse return,
                        .comp = get(values, F.ptnr1_label_comp_id) orelse return,
                        .atom = get(values, F.ptnr1_label_atom_id) orelse return,
                        .residue_key = key(get(values, F.ptnr1_label_seq_id) orelse get(values, F.ptnr1_auth_seq_id) orelse ""),
                        .symmetry = get(values, F.ptnr1_symmetry),
                    },
                    .{
                        .asym = get(values, F.ptnr2_label_asym_id) orelse return,
                        .comp = get(values, F.ptnr2_label_comp_id) orelse return,
                        .atom = get(values, F.ptnr2_label_atom_id) orelse return,
                        .residue_key = key(get(values, F.ptnr2_label_seq_id) orelse get(values, F.ptnr2_auth_seq_id) orelse ""),
                        .symmetry = get(values, F.ptnr2_symmetry),
                    },
                );
            },
            .pdbx_struct_oper_list => {
                var numbers: [12]f32 = undefined;
                for (&numbers, 1..) |*number, index| {
                    const text = if (values[index]) |v| v.text else return;
                    number.* = std.fmt.parseFloat(f32, text) catch return;
                }
                try self.opers.append(self.scratch, .{
                    .id = get(values, OperField.id) orelse return,
                    .transform = .{
                        .m = .{ numbers[0..3].*, numbers[4..7].*, numbers[8..11].* },
                        .t = .{ numbers[3], numbers[7], numbers[11] },
                    },
                });
            },
        }
    }

    pub fn addRange(self: *Builder, ss: SecondaryStructure, asym: []const u8, beg: i32, end: i32) Allocator.Error!void {
        try self.ranges.append(self.scratch, .{ .asym = asym, .beg = @min(beg, end), .end = @max(beg, end), .ss = ss });
    }

    pub fn addComponentName(self: *Builder, comp: []const u8, name: []const u8) Allocator.Error!void {
        try self.component_names.put(self.scratch, nameKey(comp), name);
    }

    /// `order` is `value_order` text: `doub`, `trip`, anything else single.
    pub fn addComponentBond(self: *Builder, comp: []const u8, a: []const u8, b: []const u8, order: []const u8) Allocator.Error!void {
        // Bonds to hydrogen can never be drawn; the reader drops hydrogens.
        if (isHydrogenName(a) or isHydrogenName(b)) return;
        try self.comp_bonds.append(self.scratch, .{
            .comp = nameKey(comp),
            .a = nameKey(a),
            .b = nameKey(b),
            .order = if (std.ascii.eqlIgnoreCase(order, "doub")) 2 else if (std.ascii.eqlIgnoreCase(order, "trip")) 3 else 1,
        });
    }

    /// `kind` is `conn_type_id` text and `order` is `pdbx_value_order`
    /// text. Rows that are not drawn are ignored. Must be called before the
    /// atoms the link names are added.
    pub fn addLink(self: *Builder, kind: []const u8, order: []const u8, a: LinkEnd, b: LinkEnd) Allocator.Error!void {
        const link_kind: LinkKind = if (std.ascii.eqlIgnoreCase(kind, "covale"))
            .covalent
        else if (std.ascii.eqlIgnoreCase(kind, "disulf"))
            .disulfide
        else if (std.ascii.eqlIgnoreCase(kind, "metalc"))
            .metal
        else
            return;
        for ([_]LinkEnd{ a, b }) |end| {
            if (end.symmetry) |symmetry| {
                if (!std.mem.eql(u8, symmetry, "1_555")) return;
            }
        }
        const ka = siteKey(a.asym, a.residue_key, a.comp, a.atom);
        const kb = siteKey(b.asym, b.residue_key, b.comp, b.atom);
        for ([_]u64{ ka, kb }) |site| {
            const entry = try self.sites.getOrPut(self.scratch, site);
            if (!entry.found_existing) entry.value_ptr.* = no_atom;
        }
        try self.links.append(self.scratch, .{
            .a = ka,
            .b = kb,
            .kind = link_kind,
            .order = if (std.ascii.eqlIgnoreCase(order, "doub")) 2 else if (std.ascii.eqlIgnoreCase(order, "trip")) 3 else 1,
        });
    }

    fn big(self: *const Builder) Allocator {
        return self.heap orelse self.scratch;
    }

    /// Room for this many atoms, when a reader can tell beforehand.
    pub fn expectAtoms(self: *Builder, count: usize) void {
        if (self.heap == null) return;
        self.atoms.ensureTotalCapacityPrecise(self.big(), count) catch {};
    }

    /// Frees what `finish` did not hand on.
    pub fn release(self: *Builder) void {
        const heap = self.heap orelse return;
        self.atoms.deinit(heap);
        self.residues.deinit(heap);
        self.trace_rows.deinit(heap);
    }

    fn noteSite(self: *Builder, a: AtomRow) void {
        if (self.sites.count() == 0) return;
        const slot = self.sites.getPtr(siteKey(a.asym, a.residue_key, a.comp, a.name)) orelse return;
        if (slot.* == no_atom) slot.* = @intCast(self.atoms.items.len);
    }

    pub fn addGen(self: *Builder, assembly: []const u8, expression: []const u8, asyms: []const u8) Allocator.Error!void {
        try self.gens.append(self.scratch, .{ .assembly = assembly, .expression = expression, .asyms = asyms });
    }

    /// `numbers` is the 3x4 matrix row by row, rotation then translation.
    pub fn addOper(self: *Builder, id: []const u8, numbers: [12]f32) Allocator.Error!void {
        try self.opers.append(self.scratch, .{
            .id = id,
            .transform = .{
                .m = .{ numbers[0..3].*, numbers[4..7].*, numbers[8..11].* },
                .t = .{ numbers[3], numbers[7], numbers[11] },
            },
        });
    }

    fn range(
        self: *Builder,
        ss: SecondaryStructure,
        asym: ?[]const u8,
        beg: ?[]const u8,
        end: ?[]const u8,
    ) Allocator.Error!void {
        const a = asym orelse return;
        const b = std.fmt.parseInt(i32, beg orelse return, 10) catch return;
        const e = std.fmt.parseInt(i32, end orelse return, 10) catch return;
        try self.ranges.append(self.scratch, .{ .asym = a, .beg = @min(b, e), .end = @max(b, e), .ss = ss });
    }

    fn atom(self: *Builder, values: *const Row) Allocator.Error!void {
        const name = get(values, AtomField.label_atom_id) orelse "";
        const seq_text = get(values, AtomField.label_seq_id);
        try self.atomRow(.{
            .pos = .{
                std.fmt.parseFloat(f32, get(values, AtomField.Cartn_x) orelse return) catch return,
                std.fmt.parseFloat(f32, get(values, AtomField.Cartn_y) orelse return) catch return,
                std.fmt.parseFloat(f32, get(values, AtomField.Cartn_z) orelse return) catch return,
            },
            .asym = get(values, AtomField.label_asym_id) orelse return,
            .auth = get(values, AtomField.auth_asym_id),
            .name = name,
            .comp = get(values, AtomField.label_comp_id) orelse "",
            .element = elementOf(get(values, AtomField.type_symbol), name),
            .seq = if (seq_text) |text| std.fmt.parseInt(i32, text, 10) catch null else null,
            .residue_key = key(seq_text orelse get(values, AtomField.auth_seq_id) orelse ""),
            .alt = get(values, AtomField.label_alt_id),
            .entity = get(values, AtomField.label_entity_id),
            .model = if (get(values, AtomField.pdbx_PDB_model_num)) |model| key(model) else null,
            .b_factor = std.fmt.parseFloat(f32, get(values, AtomField.B_iso_or_equiv) orelse "0") catch 0,
            .occupancy = if (get(values, AtomField.occupancy)) |text| std.fmt.parseFloat(f32, text) catch null else null,
            .number = if (get(values, AtomField.auth_seq_id)) |text| std.fmt.parseInt(i32, text, 10) catch null else null,
            .insertion = insertionOf(get(values, AtomField.pdbx_PDB_ins_code)),
            .polymer = if (get(values, AtomField.group_PDB)) |text| std.mem.eql(u8, text, "ATOM") else false,
        });
    }

    /// Adds one atom. Text in `row` must outlive the builder.
    pub fn atomRow(self: *Builder, given: AtomRow) Allocator.Error!void {
        var a = given;
        if (a.model) |model| {
            if (self.first_model) |first| {
                if (first != model) {
                    const kept = self.collected orelse return;
                    if (kept.last != model) {
                        kept.last = model;
                        try kept.starts.append(self.scratch, kept.x.items.len);
                    }
                    try kept.x.append(self.scratch, a.pos[0]);
                    try kept.y.append(self.scratch, a.pos[1]);
                    try kept.z.append(self.scratch, a.pos[2]);
                    return;
                }
            } else self.first_model = model;
        }
        const this_row = self.rows;
        self.rows += 1;
        if (self.collected) |kept| {
            try kept.x.append(self.scratch, a.pos[0]);
            try kept.y.append(self.scratch, a.pos[1]);
            try kept.z.append(self.scratch, a.pos[2]);
        }
        // A row whose coordinates are not numbers, or are far beyond any
        // molecule, is no atom; in a later frame it stays where it was.
        const lost = !vec.sane(a.pos);
        if (self.positions) |positions| {
            if (this_row >= positions.x.len) return;
            const moved: Vec3 = .{ positions.x[this_row], positions.y[this_row], positions.z[this_row] };
            if (vec.sane(moved)) a.pos = moved;
        }
        if (lost) return;
        a.index = this_row;
        const comp = a.comp;
        if (!self.waters and isWaterName(comp)) {
            self.waters_left = true;
            return;
        }
        if (self.solvent_names and isSolventName(comp)) return;
        if (std.mem.eql(u8, &a.element, "H ") or std.mem.eql(u8, &a.element, "D ")) return;
        try self.place(a);
    }

    /// At the end of a residue: if it had no row at `altloc` it keeps the
    /// first alternate location it had instead where it had several, or
    /// where it had one alone and is a polymer residue, and else none: a
    /// ligand or water that exists only in another conformation is not in
    /// this one.
    fn settleAlternates(self: *Builder) Allocator.Error!void {
        defer {
            self.deferred.clearRetainingCapacity();
            self.altloc_seen = false;
        }
        if (self.altloc_seen or self.deferred.items.len == 0) return;
        const first = self.deferred.items[0].alt.?;
        const several = for (self.deferred.items[1..]) |one| {
            if (!std.mem.eql(u8, one.alt.?, first)) break true;
        } else false;
        // A polymer residue in another conformation alone is still a link
        // of its chain.
        const polymer = self.deferred.items[0].seq != null and !isWaterName(self.deferred.items[0].comp);
        if (!several and !polymer) return;
        self.settling = true;
        defer self.settling = false;
        self.kept_alt = first;
        const rows = try self.scratch.dupe(AtomRow, self.deferred.items);
        for (rows) |one| try self.place(one);
    }

    /// Counts the row `a`, at alternate location `alt`, in its residue's
    /// `Alternate`.
    fn noteAlternate(self: *Builder, a: AtomRow, alt: []const u8) Allocator.Error!void {
        var hasher = std.hash.Wyhash.init(0);
        hasher.update(a.asym);
        hasher.update(std.mem.asBytes(&a.residue_key));
        hasher.update(a.comp);
        const entry = try self.alternate_at.getOrPut(self.scratch, hasher.final());
        if (!entry.found_existing) {
            entry.value_ptr.* = @intCast(self.alternates.items.len);
            try self.alternates.append(self.scratch, .{
                .asym = a.asym,
                .auth = a.auth orelse a.asym,
                .comp = a.comp,
                .number = a.number orelse a.seq orelse 0,
                .insertion = a.insertion,
                .polymer = a.seq != null and !isWaterName(a.comp),
            });
        }
        const record = &self.alternates.items[entry.value_ptr.*];
        const letter = for (record.letters[0..record.letter_count]) |*one| {
            if (std.mem.eql(u8, one.text(), alt)) break one;
        } else add: {
            if (record.letter_count == record.letters.len or alt.len > 4) return;
            const one = &record.letters[record.letter_count];
            one.* = .{};
            @memcpy(one.bytes[0..alt.len], alt);
            one.len = @intCast(alt.len);
            record.letter_count += 1;
            break :add one;
        };
        letter.atoms += 1;
        if (a.occupancy) |occupancy| {
            letter.occupancy_sum += occupancy;
            letter.occupied += 1;
        }
    }

    /// Adds an atom that is to be drawn, but for its alternate location.
    fn place(self: *Builder, a: AtomRow) Allocator.Error!void {
        const this_row = a.index;
        const asym = a.asym;
        const comp = a.comp;
        var new_group = false;
        if (!std.mem.eql(u8, asym, self.last_asym) or a.residue_key != self.last_key or
            !std.mem.eql(u8, comp, self.last_comp))
        {
            try self.settleAlternates();
            new_group = true;
            self.group += 1;
            self.last_asym = asym;
            self.last_key = a.residue_key;
            self.last_comp = comp;
            self.kept_alt = null;
            const entry = try self.components.getOrPut(self.scratch, nameKey(comp));
            if (!entry.found_existing) entry.value_ptr.* = comp;
        }
        if (a.alt) |alt| {
            // Without a letter asked for, the file's first is the one.
            if (self.altloc == null) self.altloc = alt;
            if (!self.settling) try self.noteAlternate(a, alt);
            if (!self.settling) {
                const wanted = if (self.altloc_by_residue) |by|
                    by.get(alternateKey(asym, a.number orelse a.seq orelse 0, a.insertion, nameKey(comp))) orelse self.altloc.?
                else
                    self.altloc.?;
                if (!std.mem.eql(u8, alt, wanted)) {
                    if (!self.altloc_seen) try self.deferred.append(self.scratch, a);
                    return;
                }
                self.altloc_seen = true;
                self.deferred.clearRetainingCapacity();
            } else if (!std.mem.eql(u8, self.kept_alt.?, alt)) return;
        }
        const chain_ordinal = try self.ordinal(&self.asyms, asym);
        if (chain_ordinal == self.auths.items.len) try self.auths.append(self.scratch, a.auth orelse asym);
        const entity = try self.ordinal(&self.entities, a.entity orelse asym);

        const s = a.seq orelse {
            try self.flush();
            if (new_group and a.polymer and isStandardResidue(comp)) self.unnumbered += 1;
            self.noteSite(a);
            try self.atoms.append(self.big(), .{
                .pos = a.pos,
                .element = a.element,
                .chain = chain_ordinal,
                .entity = entity,
                .hetero = true,
                .group = self.group,
                .name_key = nameKey(a.name),
                .name = packName(a.name),
                .comp_key = nameKey(comp),
                .row = @intCast(@min(this_row, std.math.maxInt(u32))),
                .number = a.number orelse 0,
                .insertion = a.insertion,
                .b_factor = a.b_factor,
            });
            self.hetero_count += 1;
            return;
        };
        var same = if (self.pending) |p| p.seq == s and std.mem.eql(u8, p.asym, asym) else false;
        if (self.pdb_rules and new_group) same = false;
        if (!same) {
            try self.flush();
            self.pending = .{ .asym = asym, .seq = s, .first_atom = self.atoms.items.len };
            self.pending_entity = entity;
            self.pending_ordinal = chain_ordinal;
        }
        self.noteSite(a);
        try self.atoms.append(self.big(), .{
            .pos = a.pos,
            .element = a.element,
            .chain = chain_ordinal,
            .entity = entity,
            .hetero = false,
            .group = self.group,
            .seq = s,
            .name_key = nameKey(a.name),
            .name = packName(a.name),
            .comp_key = nameKey(comp),
            .row = @intCast(@min(this_row, std.math.maxInt(u32))),
            .number = a.number orelse s,
            .insertion = a.insertion,
            .b_factor = a.b_factor,
        });
        const p = &self.pending.?;
        if (!a.loose) p.loose = false;
        const slots = [_]struct { []const u8, *?Vec3 }{
            .{ "CA", &p.ca },  .{ "O", &p.o },   .{ "P", &p.p },   .{ "C4'", &p.c4 },
            .{ "C1'", &p.c1 }, .{ "N1", &p.n1 }, .{ "N3", &p.n3 }, .{ "N9", &p.n9 },
        };
        for (slots) |slot| {
            if (!std.mem.eql(u8, a.name, slot[0])) continue;
            if (slot[1].* == null) {
                slot[1].* = a.pos;
                const row_index: u32 = @intCast(@min(this_row, std.math.maxInt(u32)));
                if (slot[1] == &p.ca) {
                    p.b_ca = a.b_factor;
                    p.ca_row = row_index;
                }
                if (slot[1] == &p.p) {
                    p.b_p = a.b_factor;
                    p.p_row = row_index;
                }
                if (slot[1] == &p.c4) p.c4_row = row_index;
            }
            break;
        }
    }

    pub fn flush(self: *Builder) Allocator.Error!void {
        const p = self.pending orelse return;
        self.pending = null;
        const comp_key = if (p.first_atom < self.atoms.items.len) self.atoms.items[p.first_atom].comp_key else 0;
        const number = if (p.first_atom < self.atoms.items.len) self.atoms.items[p.first_atom].number else p.seq;
        const residue: Residue = if (p.ca) |ca|
            .{ .seq = p.seq, .number = number, .kind = .protein, .trace = ca, .guide = p.o, .b_factor = p.b_ca, .comp_key = comp_key }
        else if (p.p orelse p.c4) |trace|
            .{
                .comp_key = comp_key,
                .seq = p.seq,
                .number = number,
                .kind = .nucleic,
                .trace = trace,
                .guide = null,
                .b_factor = p.b_p,
                .sugar = p.c1,
                .base_tip = if (p.n9 != null) p.n1 else p.n3,
            }
        else {
            if (self.pdb_rules) {
                for (self.atoms.items[p.first_atom..]) |*orphan| {
                    orphan.hetero = true;
                    orphan.seq = 0;
                }
                self.hetero_count += self.atoms.items.len - p.first_atom;
            }
            return;
        };

        const continues = if (self.spans.items.len > 0)
            std.mem.eql(u8, self.spans.items[self.spans.items.len - 1].asym, p.asym)
        else
            false;
        if (continues) {
            self.spans.items[self.spans.items.len - 1].len += 1;
        } else {
            try self.spans.append(self.scratch, .{
                .asym = p.asym,
                .entity = self.pending_entity,
                .ordinal = self.pending_ordinal,
                .start = self.residues.items.len,
                .len = 1,
            });
        }
        if (p.loose) try self.loose_residues.append(self.scratch, .{ .residue = self.residues.items.len, .first = p.first_atom, .end = self.atoms.items.len });
        try self.residues.append(self.big(), residue);
        try self.trace_rows.append(self.big(), if (p.ca != null) p.ca_row else if (p.p != null) p.p_row else p.c4_row);
    }
};

/// How far apart the traces of two residues next to each other in a chain may
/// be, in Angstroms: those of nucleotides, and with room to spare those of
/// amino acids.
const beside_nucleic: f32 = 8.5;
const beside_protein: f32 = 5;

/// Makes hetero groups of the residues that are `AtomRow.loose` and have no
/// other residue of their chain next to them.
fn freeLigands(builder: *Builder) void {
    const loose = builder.loose_residues.items;
    if (loose.len == 0) return;
    const residues = builder.residues.items;
    const rows = builder.trace_rows.items;
    var kept: usize = 0;
    var next: usize = 0;
    var spans: usize = 0;
    // The trace before the one at hand, whether that is kept or not: what is
    // kept is written over what was read.
    var before: ?Residue = null;
    for (builder.spans.items) |span| {
        const start = kept;
        before = null;
        for (span.start..span.start + span.len) |at| {
            const here = residues[at];
            defer before = here;
            if (next < loose.len and loose[next].residue == at) {
                const one = loose[next];
                next += 1;
                const limit: f32 = if (here.kind == .protein) beside_protein else beside_nucleic;
                const after: ?Residue = if (at + 1 < span.start + span.len) residues[at + 1] else null;
                const joined = for ([_]?Residue{ before, after }) |other| {
                    if (other) |residue| if (vec.distance(here.trace, residue.trace) <= limit) break true;
                } else false;
                if (!joined) {
                    for (builder.atoms.items[one.first..one.end]) |*atom| {
                        atom.hetero = true;
                        atom.seq = 0;
                    }
                    builder.hetero_count += one.end - one.first;
                    continue;
                }
            }
            residues[kept] = here;
            rows[kept] = rows[at];
            kept += 1;
        }
        if (kept == start) continue;
        builder.spans.items[spans] = span;
        builder.spans.items[spans].start = start;
        builder.spans.items[spans].len = kept - start;
        spans += 1;
    }
    builder.residues.shrinkRetainingCapacity(kept);
    builder.trace_rows.shrinkRetainingCapacity(kept);
    builder.spans.shrinkRetainingCapacity(spans);
}

/// Whether `comp` is one of the twenty amino acids or the eight nucleotides.
fn isStandardResidue(comp: []const u8) bool {
    const names = [_][]const u8{
        "ALA", "ARG", "ASN", "ASP", "CYS", "GLN", "GLU", "GLY", "HIS", "ILE", "LEU", "LYS", "MET", "PHE",
        "PRO", "SER", "THR", "TRP", "TYR", "VAL", "A",   "C",   "G",   "U",   "DA",  "DC",  "DG",  "DT",
    };
    for (names) |name| {
        if (std.mem.eql(u8, comp, name)) return true;
    }
    return false;
}

/// Residue names simulation packages give water and the ions of the bath.
fn isSolventName(comp: []const u8) bool {
    const names = [_][]const u8{
        "SOL", "WAT", "TIP3", "TIP4", "TIP5", "TIP", "TP3", "T3P", "T4P", "SPC", "H2O", "OPC",
        "NA",  "CL",  "K",    "SOD",  "CLA",  "POT", "NA+", "CL-", "K+",  "Na+", "Cl-",
    };
    for (names) |name| {
        if (std.mem.eql(u8, comp, name)) return true;
    }
    return false;
}

/// Whether an atom name is a hydrogen's: `H` or `D` first, after any
/// leading digit, as the dictionary names them. (No heavy element's atoms
/// are named that way except mercury's and holmium's and the like, whose
/// components have no bonds to draw.)
fn isHydrogenName(name: []const u8) bool {
    var i: usize = 0;
    while (i < name.len and std.ascii.isDigit(name[i])) i += 1;
    return i < name.len and (name[i] == 'H' or name[i] == 'D');
}

pub fn elementOf(type_symbol: ?[]const u8, atom_name: []const u8) [2]u8 {
    var out: [2]u8 = .{ ' ', ' ' };
    const text = type_symbol orelse blk: {
        // No type_symbol column: the first letter of the atom name is right
        // for the organic elements and a guess for the rest.
        var i: usize = 0;
        while (i < atom_name.len and !std.ascii.isAlphabetic(atom_name[i])) i += 1;
        break :blk if (i < atom_name.len) atom_name[i .. i + 1] else "";
    };
    for (text[0..@min(text.len, 2)], 0..) |c, i| out[i] = std.ascii.toUpper(c);
    return out;
}

/// Expands one group of an operator expression (`1`, `1,3`, `1-60`, or a
/// mix) into transforms.
fn expandGroup(scratch: Allocator, opers: []const Oper, group: []const u8) ReadError![]Transform {
    var out: std.ArrayList(Transform) = .empty;
    var items = std.mem.tokenizeScalar(u8, group, ',');
    while (items.next()) |raw| {
        const item = std.mem.trim(u8, raw, " ");
        const dash = std.mem.indexOfScalar(u8, item, '-');
        const numeric_range = if (dash) |d| d > 0 and d + 1 < item.len else false;
        if (numeric_range) {
            const first = std.fmt.parseInt(u32, item[0..dash.?], 10) catch return error.BadAssembly;
            const last = std.fmt.parseInt(u32, item[dash.? + 1 ..], 10) catch return error.BadAssembly;
            if (last < first or last - first > 100_000) return error.BadAssembly;
            var id = first;
            while (id <= last) : (id += 1) {
                var buffer: [16]u8 = undefined;
                const text = std.fmt.bufPrint(&buffer, "{d}", .{id}) catch unreachable;
                try out.append(scratch, try findOper(opers, text));
            }
        } else {
            try out.append(scratch, try findOper(opers, item));
        }
    }
    return out.items;
}

fn findOper(opers: []const Oper, id: []const u8) ReadError!Transform {
    for (opers) |oper| {
        if (std.mem.eql(u8, oper.id, id)) return oper.transform;
    }
    return error.BadAssembly;
}

/// All transforms an operator expression stands for.
fn expandExpression(scratch: Allocator, opers: []const Oper, expression: []const u8) ReadError![]Transform {
    var result: []Transform = try scratch.dupe(Transform, &.{Transform{}});
    var rest = std.mem.trim(u8, expression, " ");
    if (std.mem.indexOfScalar(u8, rest, '(') == null) return expandGroup(scratch, opers, rest);
    while (rest.len > 0) {
        const open = std.mem.indexOfScalar(u8, rest, '(') orelse break;
        const close = std.mem.indexOfScalarPos(u8, rest, open, ')') orelse return error.BadAssembly;
        const group = try expandGroup(scratch, opers, rest[open + 1 .. close]);
        // Groups to the right are applied first: T = left * right.
        const product = try scratch.alloc(Transform, result.len * group.len);
        for (result, 0..) |left, i| {
            for (group, 0..) |right, j| product[i * group.len + j] = left.after(right);
        }
        result = product;
        rest = rest[close + 1 ..];
    }
    return result;
}

fn inList(list: []const u8, asym: []const u8) bool {
    var items = std.mem.tokenizeScalar(u8, list, ',');
    while (items.next()) |item| {
        if (std.mem.eql(u8, std.mem.trim(u8, item, " "), asym)) return true;
    }
    return false;
}

/// Replaces the deposited chains and atoms of `s` with those of an assembly.
fn buildAssembly(s: *Structure, scratch: Allocator, builder: *const Builder, assembly: []const u8) ReadError!void {
    const arena = s.arena.allocator();
    var chains: std.ArrayList(Chain) = .empty;
    var atoms: std.ArrayList(Atom) = .empty;
    var found = false;
    var next_ordinal: u32 = 0;
    var next_group: u32 = 0;
    var hetero_count: usize = 0;
    var links: std.ArrayList(Link) = .empty;
    // The rotations of the rows, gathered by the chains they list.
    var sets: std.ArrayList(struct { asyms: []const u8, rotations: std.ArrayList(vec.Mat3) }) = .empty;
    // Where each deposited atom went in the copy being made.
    const moved = try scratch.alloc(u32, s.atoms.len);

    // Asym id of each atom, by ordinal.
    const asym_names = try scratch.alloc([]const u8, builder.asyms.count());
    var it = builder.asyms.iterator();
    while (it.next()) |entry| asym_names[entry.value_ptr.*] = entry.key_ptr.*;

    for (builder.gens.items) |gen| {
        if (!std.mem.eql(u8, gen.assembly, assembly)) continue;
        found = true;
        const transforms = try expandExpression(scratch, builder.opers.items, gen.expression);
        const asyms = std.mem.trim(u8, gen.asyms, " ");
        const set = for (sets.items) |*set| {
            if (std.mem.eql(u8, set.asyms, asyms)) break set;
        } else added: {
            try sets.append(scratch, .{ .asyms = asyms, .rotations = .empty });
            break :added &sets.items[sets.items.len - 1];
        };
        for (transforms) |transform| try set.rotations.append(scratch, transform.m);
        // Which asym ordinals this row covers.
        const selected = try scratch.alloc(bool, asym_names.len);
        for (asym_names, selected) |name, *flag| flag.* = inList(gen.asyms, name);

        for (transforms) |transform| {
            const ordinal_base = next_ordinal;
            next_ordinal += @intCast(asym_names.len);
            for (s.chains) |chain| {
                if (!selected[chain.ordinal]) continue;
                const residues = try arena.dupe(Residue, chain.residues);
                for (residues) |*r| {
                    r.trace = transform.apply(r.trace);
                    if (r.guide) |p| r.guide = transform.apply(p);
                    if (r.sugar) |p| r.sugar = transform.apply(p);
                    if (r.base_tip) |p| r.base_tip = transform.apply(p);
                }
                try chains.append(scratch, .{
                    .asym = chain.asym,
                    .auth = chain.auth,
                    .entity = chain.entity,
                    .ordinal = ordinal_base + chain.ordinal,
                    .residues = residues,
                });
            }
            var last_group: ?u32 = null;
            @memset(moved, no_atom);
            for (s.atoms, moved) |atom, *to| {
                if (!selected[atom.chain]) continue;
                to.* = @intCast(atoms.items.len);
                if (last_group == null or last_group.? != atom.group) {
                    last_group = atom.group;
                    next_group += 1;
                }
                var copy = atom;
                copy.pos = transform.apply(atom.pos);
                copy.chain = ordinal_base + atom.chain;
                copy.group = next_group;
                if (copy.hetero) hetero_count += 1;
                try atoms.append(scratch, copy);
            }
            for (s.links) |link| {
                if (moved[link.a] == no_atom or moved[link.b] == no_atom) continue;
                try links.append(scratch, .{ .a = moved[link.a], .b = moved[link.b], .kind = link.kind, .order = link.order });
            }
        }
    }
    if (!found) return error.AssemblyNotFound;
    if (atoms.items.len == 0) return error.NoCoordinates;
    s.chains = try arena.dupe(Chain, chains.items);
    s.atoms = try arena.dupe(Atom, atoms.items);
    s.hetero_count = hetero_count;
    s.links = try arena.dupe(Link, links.items);
    var most: []const vec.Mat3 = &.{};
    for (sets.items) |set| {
        if (set.rotations.items.len > most.len) most = set.rotations.items;
    }
    s.rotations = try arena.dupe(vec.Mat3, most);
}

/// The assemblies a builder was told of, in the order of their first rows.
/// One whose operators cannot be found is left out.
fn assembliesOf(arena: Allocator, scratch: Allocator, builder: *const Builder) Allocator.Error![]Assembly {
    var out: std.ArrayList(Assembly) = .empty;
    const gens = builder.gens.items;
    rows: for (gens, 0..) |gen, index| {
        for (gens[0..index]) |earlier| {
            if (std.mem.eql(u8, earlier.assembly, gen.assembly)) continue :rows;
        }
        var copies: usize = 0;
        later: for (gens[index..], index..) |one, at| {
            if (!std.mem.eql(u8, one.assembly, gen.assembly)) continue;
            for (gens[index..at]) |seen| {
                if (std.mem.eql(u8, seen.assembly, gen.assembly) and std.mem.eql(u8, seen.expression, one.expression)) continue :later;
            }
            const transforms = expandExpression(scratch, builder.opers.items, one.expression) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                else => continue :rows,
            };
            copies += transforms.len;
        }
        try out.append(scratch, .{ .id = try arena.dupe(u8, gen.assembly), .copies = copies });
    }
    return arena.dupe(Assembly, out.items);
}

/// Reads the drawing model from mmCIF text. `source` only has to live until
/// this returns.
pub fn read(gpa: Allocator, source: []const u8, options: Options) ReadError!Structure {
    var scratch_arena = std.heap.ArenaAllocator.init(gpa);
    defer scratch_arena.deinit();
    const scratch = scratch_arena.allocator();

    var builder: Builder = .{ .scratch = scratch, .heap = gpa, .positions = options.positions, .solvent_names = options.solvent_names, .waters = options.waters, .altloc = options.altloc, .altloc_by_residue = options.altloc_by_residue };
    defer builder.release();
    // Of a large text file the atoms are counted first, so that their list
    // is made once: its lines begin with ATOM or HETATM in both formats.
    if (source.len > 64 << 20 and !bcif.looksLike(source)) {
        var count: usize = 0;
        var at: usize = 0;
        while (std.mem.indexOfScalarPos(u8, source, at, '\n')) |line| {
            at = line + 1;
            if (std.mem.startsWith(u8, source[at..], "ATOM") or std.mem.startsWith(u8, source[at..], "HETATM")) count += 1;
        }
        builder.expectAtoms(count);
    }
    if (bcif.looksLike(source))
        try bcif.parse(&builder, source)
    else if (gro.looksLike(source))
        // Before the PDB format: its title line is free text, and may begin
        // as one of that format's records does.
        try gro.parse(&builder, source)
    else if (pdb.looksLike(source))
        try pdb.parse(&builder, source)
    else
        try parse(&builder, source);
    return finish(gpa, &builder, options);
}

/// Reads the positions of every model of a file. Rows of the first model
/// come first within it, whatever their place in the file.
pub fn ensemble(gpa: Allocator, source: []const u8) ReadError!Ensemble {
    var scratch_arena = std.heap.ArenaAllocator.init(gpa);
    defer scratch_arena.deinit();
    var kept: Collected = .{};
    var builder: Builder = .{ .scratch = scratch_arena.allocator(), .collected = &kept };
    if (bcif.looksLike(source))
        try bcif.parse(&builder, source)
    else if (pdb.looksLike(source))
        try pdb.parse(&builder, source)
    else
        try parse(&builder, source);
    const rows = builder.rows;
    if (rows == 0) return error.NoCoordinates;

    var result: Ensemble = .{ .rows = rows };
    errdefer result.deinit(gpa);
    var count: usize = 1;
    for (kept.starts.items, 0..) |start, i| {
        const end = if (i + 1 < kept.starts.items.len) kept.starts.items[i + 1] else kept.x.items.len;
        if (end - start == rows) count += 1;
    }
    // A file that goes back to its first model later on is not an ensemble.
    if (kept.starts.items.len > 0 and kept.starts.items[0] != rows) return .{ .rows = rows, .count = 0 };
    result.x = try gpa.alloc(f32, count * rows);
    result.y = try gpa.alloc(f32, count * rows);
    result.z = try gpa.alloc(f32, count * rows);
    var at: usize = 0;
    var start: usize = 0;
    for (0..kept.starts.items.len + 1) |i| {
        const end = if (i < kept.starts.items.len) kept.starts.items[i] else kept.x.items.len;
        if (end - start == rows) {
            @memcpy(result.x[at..][0..rows], kept.x.items[start..end]);
            @memcpy(result.y[at..][0..rows], kept.y.items[start..end]);
            @memcpy(result.z[at..][0..rows], kept.z.items[start..end]);
            at += rows;
        }
        start = end;
    }
    result.count = at / rows;
    return result;
}

fn parse(builder: *Builder, source: []const u8) ReadError!void {
    const scratch = builder.scratch;
    var tokens = cif.Tokenizer.init(source);
    var columns: std.ArrayList(?usize) = .empty;

    // The single row a category written as tag-value pairs amounts to.
    var pair_category: ?Category = null;
    var pair_row: Row = empty_row;

    var blocks: usize = 0;
    var peeked: ?cif.Token = null;
    outer: while (true) {
        const token = if (peeked) |t| t else try tokens.next();
        peeked = null;
        switch (token) {
            .eof => break,
            .value => {},
            .data => {
                blocks += 1;
                if (blocks > 1) break :outer;
            },
            .tag => |tag| {
                const parts = cif.splitTag(tag);
                const category = std.meta.stringToEnum(Category, parts.category);
                if (category != pair_category) {
                    if (pair_category) |c| try builder.row(c, &pair_row);
                    pair_category = category;
                    pair_row = empty_row;
                }
                const value = try tokens.next();
                if (value != .value) {
                    peeked = value;
                    continue;
                }
                if (category) |c| {
                    if (fieldIndex(c, parts.item)) |index| pair_row[index] = value.value;
                }
            },
            .loop => {
                if (pair_category) |c| try builder.row(c, &pair_row);
                pair_category = null;
                pair_row = empty_row;

                columns.clearRetainingCapacity();
                var category: ?Category = null;
                var next = try tokens.next();
                while (next == .tag) : (next = try tokens.next()) {
                    const parts = cif.splitTag(next.tag);
                    if (columns.items.len == 0) category = std.meta.stringToEnum(Category, parts.category);
                    try columns.append(scratch, if (category) |c| fieldIndex(c, parts.item) else null);
                }
                var row: Row = empty_row;
                var column: usize = 0;
                while (next == .value) : (next = try tokens.next()) {
                    const c = category orelse continue;
                    if (columns.items[column]) |index| row[index] = next.value;
                    column += 1;
                    if (column == columns.items.len) {
                        try builder.row(c, &row);
                        row = empty_row;
                        column = 0;
                    }
                }
                peeked = next;
            },
        }
    }
    if (pair_category) |c| try builder.row(c, &pair_row);
}

/// Turns what a builder collected into a structure.
/// The chains of `spans`, one a chain: a chain that the file breaks off and
/// takes up again later (a PDB file whose `TER` ends a stretch of chain A
/// and whose later stretch is A again) is one chain, its stretches put
/// together in the file's order, the residues of `residues` moved to match.
fn joinSpans(scratch: Allocator, spans: []const ChainSpan, residues: []Residue) Allocator.Error![]const ChainSpan {
    var seen: std.AutoHashMapUnmanaged(u32, void) = .empty;
    const again = for (spans) |span| {
        if ((try seen.getOrPut(scratch, span.ordinal)).found_existing) break true;
    } else false;
    if (!again) return spans;
    const copy = try scratch.dupe(Residue, residues);
    var joined: std.ArrayList(ChainSpan) = .empty;
    var placed: std.AutoHashMapUnmanaged(u32, void) = .empty;
    var at: usize = 0;
    for (spans, 0..) |span, k| {
        if ((try placed.getOrPut(scratch, span.ordinal)).found_existing) continue;
        var one = span;
        one.start = at;
        one.len = 0;
        for (spans[k..]) |part| {
            if (part.ordinal != span.ordinal) continue;
            @memcpy(residues[at..][0..part.len], copy[part.start..][0..part.len]);
            at += part.len;
            one.len += part.len;
        }
        try joined.append(scratch, one);
    }
    return joined.items;
}

pub fn finish(gpa: Allocator, builder: *Builder, options: Options) ReadError!Structure {
    const scratch = builder.scratch;
    try builder.settleAlternates();
    try builder.flush();
    freeLigands(builder);

    if (builder.positions) |positions| {
        if (builder.rows != positions.x.len) return error.AtomCountMismatch;
    }
    if (builder.atoms.items.len == 0) return error.NoCoordinates;

    var result: Structure = .{ .arena = std.heap.ArenaAllocator.init(gpa) };
    errdefer result.deinit();
    const arena = result.arena.allocator();

    // The large lists become the structure's as they are, where they were
    // read into blocks of their own; an assembly makes its own copies.
    const handed = builder.heap != null and options.assembly == null;
    const residues = if (handed) blk: {
        const heap = builder.heap.?;
        result.heap = heap;
        result.atoms = try builder.atoms.toOwnedSlice(heap);
        result.residue_store = try builder.residues.toOwnedSlice(heap);
        result.trace_rows = try builder.trace_rows.toOwnedSlice(heap);
        break :blk result.residue_store;
    } else try arena.dupe(Residue, builder.residues.items);
    const spans = try joinSpans(builder.scratch, builder.spans.items, residues);
    const chains = try arena.alloc(Chain, spans.len);
    for (spans, chains) |span, *chain| {
        chain.* = .{
            .asym = try arena.dupe(u8, span.asym),
            .auth = try arena.dupe(u8, builder.auths.items[span.ordinal]),
            .entity = span.entity,
            .ordinal = span.ordinal,
            .residues = residues[span.start..][0..span.len],
        };
    }
    // Helices first, so a residue recorded as both ends up a strand.
    for ([_]SecondaryStructure{ .helix, .strand }) |ss| {
        for (builder.ranges.items) |r| {
            if (r.ss != ss) continue;
            for (chains) |chain| {
                if (!std.mem.eql(u8, chain.asym, r.asym)) continue;
                for (chain.residues) |*residue| {
                    if (residue.kind == .protein and residue.seq >= r.beg and residue.seq <= r.end) residue.ss = ss;
                }
            }
        }
    }
    result.chains = chains;
    const alternates = try arena.dupe(Alternate, builder.alternates.items);
    for (alternates) |*one| {
        one.asym = try arena.dupe(u8, one.asym);
        one.auth = try arena.dupe(u8, one.auth);
        one.comp = try arena.dupe(u8, one.comp);
    }
    result.alternates = alternates;
    if (!handed) result.atoms = try arena.dupe(Atom, builder.atoms.items);
    result.hetero_count = builder.hetero_count;
    result.unnumbered = builder.unnumbered;
    result.waters_left = builder.waters_left;
    result.recorded_ss = builder.ranges.items.len > 0;
    for (builder.ranges.items) |r| {
        if (r.ss == .strand) result.recorded_strands = true;
    }
    if (!handed and options.assembly == null) result.trace_rows = try arena.dupe(u32, builder.trace_rows.items);
    const component_bonds = try arena.dupe(ComponentBond, builder.comp_bonds.items);
    std.mem.sort(ComponentBond, component_bonds, {}, ComponentBond.before);
    result.component_bonds = component_bonds;
    const components = try arena.alloc(Component, builder.components.count());
    var component_it = builder.components.iterator();
    for (components) |*component| {
        const entry = component_it.next().?;
        component.* = .{
            .key = entry.key_ptr.*,
            .id = try arena.dupe(u8, entry.value_ptr.*),
            .name = try arena.dupe(u8, builder.component_names.get(entry.key_ptr.*) orelse ""),
        };
    }
    std.mem.sort(Component, components, {}, struct {
        fn less(_: void, x: Component, y: Component) bool {
            return x.key < y.key;
        }
    }.less);
    result.components = components;
    const asym_names = try arena.alloc([]const u8, builder.asyms.count());
    var asym_it = builder.asyms.iterator();
    while (asym_it.next()) |entry| asym_names[entry.value_ptr.*] = try arena.dupe(u8, entry.key_ptr.*);
    result.asym_names = asym_names;
    const auth_names = try arena.alloc([]const u8, builder.auths.items.len);
    for (auth_names, builder.auths.items) |*to, from| to.* = try arena.dupe(u8, from);
    result.auth_names = auth_names;
    var links: std.ArrayList(Link) = .empty;
    for (builder.links.items) |link| {
        const a = builder.sites.get(link.a) orelse continue;
        const b = builder.sites.get(link.b) orelse continue;
        if (a == no_atom or b == no_atom or a == b) continue;
        try links.append(scratch, .{ .a = a, .b = b, .kind = link.kind, .order = link.order });
    }
    result.links = try arena.dupe(Link, links.items);
    result.id = try arena.dupe(u8, builder.entry_id);
    result.title = try arena.dupe(u8, builder.title);
    result.assemblies = try assembliesOf(arena, scratch, builder);
    try dictionary.settle(gpa, &result);
    if (options.assembly) |assembly| try buildAssembly(&result, scratch, builder, assembly);
    closeChains(&result);
    return result;
}

/// Which end of a bond along a chain comes first, by the names of its atoms:
/// that with the `C` of a peptide bond or the `O3'` of a phosphodiester.
/// `null` for any other bond.
pub fn alongChain(a: Atom, b: Atom) ?enum { a, b } {
    const names = comptime [_][2]u32{ .{ nameKey("C"), nameKey("N") }, .{ nameKey("O3'"), nameKey("P") } };
    if (a.hetero or b.hetero) return null;
    for (names) |pair| {
        if (a.name_key == pair[0] and b.name_key == pair[1]) return .a;
        if (b.name_key == pair[0] and a.name_key == pair[1]) return .b;
    }
    return null;
}

/// Marks the chains whose last residue a link joins to their first.
fn closeChains(s: *Structure) void {
    for (s.links) |link| {
        const first = alongChain(s.atoms[link.a], s.atoms[link.b]) orelse continue;
        const from = s.atoms[if (first == .a) link.a else link.b];
        const to = s.atoms[if (first == .a) link.b else link.a];
        if (from.chain != to.chain) continue;
        for (s.chains) |*chain| {
            if (chain.ordinal != from.chain) continue;
            const n = chain.residues.len;
            if (n > 2 and from.seq == chain.residues[n - 1].seq and to.seq == chain.residues[0].seq) chain.closed = true;
            break;
        }
    }
}

const demo =
    \\data_DEMO
    \\_struct_conf.conf_type_id HELX_P
    \\_struct_conf.id HELX_P1
    \\_struct_conf.beg_label_asym_id A
    \\_struct_conf.beg_label_seq_id 1
    \\_struct_conf.end_label_asym_id A
    \\_struct_conf.end_label_seq_id 2
    \\loop_
    \\_atom_site.group_PDB
    \\_atom_site.id
    \\_atom_site.type_symbol
    \\_atom_site.label_atom_id
    \\_atom_site.label_alt_id
    \\_atom_site.label_comp_id
    \\_atom_site.label_asym_id
    \\_atom_site.label_seq_id
    \\_atom_site.Cartn_x
    \\_atom_site.Cartn_y
    \\_atom_site.Cartn_z
    \\_atom_site.pdbx_PDB_model_num
    \\ATOM 1 N N . ALA A 1 0.0 0.0 0.0 1
    \\ATOM 2 C CA A ALA A 1 1.0 0.0 0.0 1
    \\ATOM 3 C CA B ALA A 1 9.0 9.0 9.0 1
    \\ATOM 4 O O . ALA A 1 1.0 1.0 0.0 1
    \\ATOM 5 C CA . GLY A 2 4.0 0.0 0.0 1
    \\ATOM 6 C CA . GLY A 3 7.0 0.0 0.0 1
    \\ATOM 7 P P . DA B 1 0.0 5.0 0.0 1
    \\ATOM 8 C "C4'" . DA B 1 0.0 6.0 0.0 1
    \\HETATM 9 ZN ZN . ZN C . 3.0 3.0 3.0 1
    \\HETATM 10 O O . HOH D . 5.0 5.0 5.0 1
    \\HETATM 11 H H1 . LIG E . 5.0 5.0 5.0 1
    \\ATOM 12 C CA . ALA A 1 2.0 0.0 0.0 2
    \\#
    \\
;

test "polymer residues without label_seq_id are ligands, and are counted" {
    const gpa = std.testing.allocator;
    var s = try read(gpa,
        \\data_T
        \\loop_
        \\_atom_site.group_PDB
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.auth_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\ATOM   N  N  ALA A . 1 0.0 0.0 0.0
        \\ATOM   C  CA ALA A . 1 1.4 0.0 0.0
        \\ATOM   C  CA GLY A . 2 5.0 0.0 0.0
        \\HETATM C  CA GLY B . 1 9.0 0.0 0.0
        \\HETATM ZN ZN ZN  C . 1 9.0 4.0 0.0
        \\
    , .{});
    defer s.deinit();
    try std.testing.expectEqual(@as(usize, 0), s.chains.len);
    try std.testing.expectEqual(@as(usize, 5), s.hetero_count);
    try std.testing.expectEqual(@as(usize, 2), s.unnumbered);
}

test "read keeps traces, hetero atoms and helix ranges of the first model" {
    var s = try read(std.testing.allocator, demo, .{});
    defer s.deinit();

    try std.testing.expectEqual(@as(usize, 2), s.chains.len);
    const a = s.chains[0];
    try std.testing.expectEqualStrings("A", a.asym);
    try std.testing.expectEqual(@as(usize, 3), a.residues.len);
    try std.testing.expectEqual(@as(f32, 1.0), a.residues[0].trace[0]);
    try std.testing.expectEqual(@as(f32, 1.0), a.residues[0].guide.?[1]);
    try std.testing.expectEqual(SecondaryStructure.helix, a.residues[0].ss);
    try std.testing.expectEqual(SecondaryStructure.helix, a.residues[1].ss);
    try std.testing.expectEqual(SecondaryStructure.coil, a.residues[2].ss);

    const b = s.chains[1];
    try std.testing.expectEqual(ResidueKind.nucleic, b.residues[0].kind);
    try std.testing.expectEqual(@as(f32, 5.0), b.residues[0].trace[1]);

    try std.testing.expectEqual(@as(usize, 1), s.hetero_count);
    // N, CA (alternate A only) and O of ALA 1, two GLY CA, P and C4' of DA,
    // and the zinc; the water and the hydrogen are dropped.
    try std.testing.expectEqual(@as(usize, 8), s.atoms.len);
    const zinc = s.atoms[s.atoms.len - 1];
    try std.testing.expectEqualStrings("ZN", &zinc.element);
    try std.testing.expect(zinc.hetero);
    try std.testing.expect(s.recorded_ss);
    try std.testing.expectEqual(@as(u32, 0), s.atoms[0].chain);
    try std.testing.expectEqual(@as(u32, 2), zinc.chain);
}

test "the alternate location asked for is kept where a residue has it, and what exists only at another is not" {
    const alternates =
        \\data_ALT
        \\loop_
        \\_atom_site.group_PDB
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_alt_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\ATOM C CA A ALA A 1 1.0 0.0 0.0
        \\ATOM C CA B ALA A 1 1.0 2.0 0.0
        \\ATOM C CA A GLY A 2 4.0 0.0 0.0
        \\ATOM C CA . GLY A 3 7.0 0.0 0.0
        \\ATOM C CA C SER A 4 10.0 0.0 0.0
        \\ATOM C CA D SER A 4 10.0 1.0 0.0
        \\HETATM C C1 A LIG B . 0.0 9.0 0.0
        \\HETATM C C1 B LIG B . 0.0 9.0 3.0
        \\HETATM C C2 A LIG B . 1.0 9.0 0.0
        \\HETATM C C2 B LIG B . 1.0 9.0 3.0
        \\HETATM O O A HOH C . 5.0 5.0 5.0
        \\HETATM O O B HOH D . 6.0 5.0 5.0
        \\HETATM O O . HOH E . 7.0 5.0 5.0
        \\
    ;
    var first = try read(std.testing.allocator, alternates, .{ .waters = true });
    defer first.deinit();
    var second = try read(std.testing.allocator, alternates, .{ .altloc = "B", .waters = true });
    defer second.deinit();
    // The first water is at A alone, and is left out at B; the second
    // water is at B alone, and is left out by default. GLY 2, at A alone,
    // is kept at B too, being in the chain, so that the chain does not
    // break. SER 4, at C and D, keeps C either way.
    try std.testing.expectEqual(@as(usize, 8), first.atoms.len);
    try std.testing.expectEqual(@as(usize, 8), second.atoms.len);
    try std.testing.expectEqual(@as(usize, 4), first.chains[0].residues.len);
    try std.testing.expectEqual(@as(usize, 4), second.chains[0].residues.len);
    try std.testing.expectEqual(@as(f32, 0), first.chains[0].residues[0].trace[1]);
    try std.testing.expectEqual(@as(f32, 2), second.chains[0].residues[0].trace[1]);
    try std.testing.expectEqual(@as(f32, 4), second.chains[0].residues[1].trace[0]);
    try std.testing.expectEqual(@as(f32, 7), second.chains[0].residues[2].trace[0]);
    try std.testing.expectEqual(@as(f32, 0), second.chains[0].residues[3].trace[1]);
    var waters = [2][2]f32{ .{ 0, 0 }, .{ 0, 0 } };
    for ([_]*const Structure{ &first, &second }, &waters) |s, *xs| {
        var k: usize = 0;
        for (s.atoms) |a| {
            if (!isWater(a)) continue;
            xs[k] = a.pos[0];
            k += 1;
        }
        try std.testing.expectEqual(@as(usize, 2), k);
    }
    try std.testing.expectEqual([2]f32{ 5, 7 }, waters[0]);
    try std.testing.expectEqual([2]f32{ 6, 7 }, waters[1]);
    // The ligand's two atoms, at A and at B.
    for (first.atoms[4..6], second.atoms[4..6]) |a, b| {
        try std.testing.expect(a.hetero and b.hetero and !isWater(a) and !isWater(b));
        try std.testing.expectEqual(@as(f32, 0), a.pos[2]);
        try std.testing.expectEqual(@as(f32, 3), b.pos[2]);
    }
    // Every residue with alternates is recorded, whichever was kept.
    for ([_]*const Structure{ &first, &second }) |s| {
        try std.testing.expectEqual(@as(usize, 6), s.alternates.len);
        const ser = s.alternates[2];
        try std.testing.expectEqualStrings("SER", ser.comp);
        try std.testing.expect(ser.polymer);
        try std.testing.expectEqual(@as(usize, 2), ser.all().len);
        try std.testing.expectEqualStrings("D", ser.all()[1].text());
        const lig = s.alternates[3];
        try std.testing.expect(!lig.polymer);
        try std.testing.expectEqual(@as(u32, 2), lig.all()[0].atoms);
        try std.testing.expectEqual(@as(?f32, null), lig.all()[0].occupancy());
    }
}

test "alternates record their occupancies" {
    const file =
        \\data_OCC
        \\loop_
        \\_atom_site.group_PDB
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_alt_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\_atom_site.occupancy
        \\ATOM C CA . ALA A 1 1.0 0.0 0.0 1.00
        \\HETATM S S B SO4 B . 0.0 9.0 0.0 0.40
        \\HETATM O O1 B SO4 B . 1.0 9.0 0.0 0.30
        \\
    ;
    var s = try read(std.testing.allocator, file, .{ .altloc = "A" });
    defer s.deinit();
    // The sulphate is at B alone, and not drawn at A, but recorded.
    try std.testing.expectEqual(@as(usize, 1), s.atoms.len);
    try std.testing.expectEqual(@as(usize, 1), s.alternates.len);
    const letter = s.alternates[0].all()[0];
    try std.testing.expectEqualStrings("B", letter.text());
    try std.testing.expectApproxEqAbs(@as(f32, 0.35), letter.occupancy().?, 1e-5);
}

test "the water is kept when asked for, as a hetero atom of its own" {
    var s = try read(std.testing.allocator, demo, .{ .waters = true });
    defer s.deinit();
    try std.testing.expectEqual(@as(usize, 9), s.atoms.len);
    try std.testing.expectEqual(@as(usize, 2), s.hetero_count);
    var waters: usize = 0;
    for (s.atoms) |atom| {
        if (isWater(atom)) waters += 1;
    }
    try std.testing.expectEqual(@as(usize, 1), waters);
    try std.testing.expect(!isWater(s.atoms[0]));
}

test "an atom keeps the insertion code of its residue number" {
    const text =
        \\data_INS
        \\loop_
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.auth_seq_id
        \\_atom_site.pdbx_PDB_ins_code
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\C CA ASP A 1 56 ? 0.0 0.0 0.0
        \\C CA ARG A 2 56 A 3.8 0.0 0.0
        \\
    ;
    var s = try read(std.testing.allocator, text, .{});
    defer s.deinit();
    try std.testing.expectEqual(@as(i32, 56), s.atoms[1].number);
    try std.testing.expectEqual(@as(u8, ' '), s.atoms[0].insertion);
    try std.testing.expectEqual(@as(u8, 'A'), s.atoms[1].insertion);
}

test "only the waters near the polymer are kept when asked for" {
    // The water is 7.07 A from the nearest polymer atom, the P of DA.
    var s = try read(std.testing.allocator, demo, .{ .waters = true });
    defer s.deinit();
    try s.keepWatersNear(std.testing.allocator, 7.2);
    try std.testing.expectEqual(@as(usize, 9), s.atoms.len);
    try s.keepWatersNear(std.testing.allocator, 7.0);
    try std.testing.expectEqual(@as(usize, 8), s.atoms.len);
    try std.testing.expectEqual(@as(usize, 1), s.hetero_count);
    try std.testing.expectEqualStrings("ZN", &s.atoms[7].element);
}

test "a chain has the authors' id beside the file's own" {
    const text =
        \\data_AUTH
        \\loop_
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.auth_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\C CA ALA A H 1 0.0 0.0 0.0
        \\C CA GLY A H 2 3.8 0.0 0.0
        \\C CA ALA B L 1 0.0 5.0 0.0
        \\ZN ZN ZN C H . 3.0 3.0 3.0
        \\#
        \\
    ;
    var s = try read(std.testing.allocator, text, .{});
    defer s.deinit();
    try std.testing.expectEqualStrings("A", s.chains[0].id(.label));
    try std.testing.expectEqualStrings("H", s.chains[0].id(.auth));
    try std.testing.expectEqualStrings("L", s.chains[1].id(.auth));
    // The zinc has an asym of its own and the id of the chain it is with.
    const zinc = s.atoms[s.atoms.len - 1];
    try std.testing.expectEqualStrings("C", s.chainId(zinc.chain, .label));
    try std.testing.expectEqualStrings("H", s.chainId(zinc.chain, .auth));

    // A file with one id has it under both names.
    var plain = try read(std.testing.allocator, demo, .{});
    defer plain.deinit();
    try std.testing.expectEqualStrings("B", plain.chains[1].id(.auth));
}

test "read rejects text without coordinates" {
    try std.testing.expectError(error.NoCoordinates, read(std.testing.allocator, "data_X\n_entry.id X\n", .{}));
}

test "an assembly copies its chains once per operator" {
    const source = demo ++
        \\loop_
        \\_pdbx_struct_oper_list.id
        \\_pdbx_struct_oper_list.matrix[1][1]
        \\_pdbx_struct_oper_list.matrix[1][2]
        \\_pdbx_struct_oper_list.matrix[1][3]
        \\_pdbx_struct_oper_list.vector[1]
        \\_pdbx_struct_oper_list.matrix[2][1]
        \\_pdbx_struct_oper_list.matrix[2][2]
        \\_pdbx_struct_oper_list.matrix[2][3]
        \\_pdbx_struct_oper_list.vector[2]
        \\_pdbx_struct_oper_list.matrix[3][1]
        \\_pdbx_struct_oper_list.matrix[3][2]
        \\_pdbx_struct_oper_list.matrix[3][3]
        \\_pdbx_struct_oper_list.vector[3]
        \\1 1 0 0 0 0 1 0 0 0 0 1 0
        \\2 -1 0 0 100 0 -1 0 0 0 0 1 0
        \\_pdbx_struct_assembly_gen.assembly_id 1
        \\_pdbx_struct_assembly_gen.oper_expression 1,2
        \\_pdbx_struct_assembly_gen.asym_id_list A,C
        \\
    ;
    var s = try read(std.testing.allocator, source, .{ .assembly = "1" });
    defer s.deinit();
    try std.testing.expectEqual(@as(usize, 2), s.rotations.len);
    // Chain A twice; chain B is not part of the assembly.
    try std.testing.expectEqual(@as(usize, 2), s.chains.len);
    try std.testing.expectEqual(@as(f32, 1.0), s.chains[0].residues[0].trace[0]);
    try std.testing.expectEqual(@as(f32, 99.0), s.chains[1].residues[0].trace[0]);
    try std.testing.expect(s.chains[0].ordinal != s.chains[1].ordinal);
    try std.testing.expectEqual(s.chains[0].entity, s.chains[1].entity);
    try std.testing.expectEqual(@as(usize, 2), s.hetero_count);
    // 5 atoms of chain A and the zinc, twice.
    try std.testing.expectEqual(@as(usize, 12), s.atoms.len);

    try std.testing.expectError(error.AssemblyNotFound, read(std.testing.allocator, source, .{ .assembly = "9" }));
}

test "the title, the components' names and the assemblies are kept" {
    const source = demo ++
        \\_entry.id DEMO
        \\_struct.title
        \\;A title
        \\;
        \\loop_
        \\_chem_comp.id
        \\_chem_comp.name
        \\ALA ALANINE
        \\ZN 'ZINC ION'
        \\loop_
        \\_pdbx_struct_oper_list.id
        \\_pdbx_struct_oper_list.matrix[1][1]
        \\_pdbx_struct_oper_list.matrix[1][2]
        \\_pdbx_struct_oper_list.matrix[1][3]
        \\_pdbx_struct_oper_list.vector[1]
        \\_pdbx_struct_oper_list.matrix[2][1]
        \\_pdbx_struct_oper_list.matrix[2][2]
        \\_pdbx_struct_oper_list.matrix[2][3]
        \\_pdbx_struct_oper_list.vector[2]
        \\_pdbx_struct_oper_list.matrix[3][1]
        \\_pdbx_struct_oper_list.matrix[3][2]
        \\_pdbx_struct_oper_list.matrix[3][3]
        \\_pdbx_struct_oper_list.vector[3]
        \\1 1 0 0 0 0 1 0 0 0 0 1 0
        \\2 -1 0 0 0 0 -1 0 0 0 0 1 0
        \\loop_
        \\_pdbx_struct_assembly_gen.assembly_id
        \\_pdbx_struct_assembly_gen.oper_expression
        \\_pdbx_struct_assembly_gen.asym_id_list
        \\1 1 A
        \\2 1,2 A
        \\2 1,2 B
        \\3 9 A
        \\
    ;
    var s = try read(std.testing.allocator, source, .{});
    defer s.deinit();
    try std.testing.expectEqualStrings("DEMO", s.id);
    try std.testing.expectEqualStrings("A title", s.title);
    try std.testing.expectEqualStrings("ALANINE", s.componentName(nameKey("ALA")));
    try std.testing.expectEqualStrings("", s.componentName(nameKey("XXX")));
    // Assembly 3 names an operator the file lacks.
    try std.testing.expectEqual(@as(usize, 2), s.assemblies.len);
    try std.testing.expectEqualStrings("1", s.assemblies[0].id);
    try std.testing.expectEqual(@as(usize, 1), s.assemblies[0].copies);
    try std.testing.expectEqual(@as(usize, 2), s.assemblies[1].copies);
}

test "operator groups multiply, rightmost first" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const shift: Transform = .{ .t = .{ 10, 0, 0 } };
    const flip: Transform = .{ .m = .{ .{ -1, 0, 0 }, .{ 0, -1, 0 }, .{ 0, 0, 1 } } };
    const opers = [_]Oper{ .{ .id = "1", .transform = shift }, .{ .id = "2", .transform = flip }, .{ .id = "3", .transform = .{} } };
    const all = try expandExpression(arena_state.allocator(), &opers, "(1)(2,3)");
    try std.testing.expectEqual(@as(usize, 2), all.len);
    // flip first, then shift: (1,0,0) -> (-1,0,0) -> (9,0,0)
    try std.testing.expectEqual(@as(f32, 9), all[0].apply(.{ 1, 0, 0 })[0]);
    const ranged = try expandExpression(arena_state.allocator(), &opers, "1-3");
    try std.testing.expectEqual(@as(usize, 3), ranged.len);
}

test "struct_conn links atoms of two residues" {
    const source =
        \\data_LINK
        \\loop_
        \\_struct_conn.id
        \\_struct_conn.conn_type_id
        \\_struct_conn.ptnr1_label_asym_id
        \\_struct_conn.ptnr1_label_comp_id
        \\_struct_conn.ptnr1_label_seq_id
        \\_struct_conn.ptnr1_label_atom_id
        \\_struct_conn.ptnr1_auth_seq_id
        \\_struct_conn.ptnr1_symmetry
        \\_struct_conn.ptnr2_label_asym_id
        \\_struct_conn.ptnr2_label_comp_id
        \\_struct_conn.ptnr2_label_seq_id
        \\_struct_conn.ptnr2_label_atom_id
        \\_struct_conn.ptnr2_auth_seq_id
        \\_struct_conn.ptnr2_symmetry
        \\covale1 covale A ASN 1 ND2 17 1_555 B NAG . C1 501 1_555
        \\metalc1 metalc A ASN 1 OD1 17 1_555 C ZN . ZN 601 2_655
        \\hydrog1 hydrog A ASN 1 N 17 1_555 B NAG . O3 501 1_555
        \\loop_
        \\_atom_site.type_symbol
        \\_atom_site.label_atom_id
        \\_atom_site.label_comp_id
        \\_atom_site.label_asym_id
        \\_atom_site.label_seq_id
        \\_atom_site.auth_seq_id
        \\_atom_site.Cartn_x
        \\_atom_site.Cartn_y
        \\_atom_site.Cartn_z
        \\C CA ASN A 1 17 0.0 0.0 0.0
        \\N ND2 ASN A 1 17 2.0 0.0 0.0
        \\C C1 NAG B . 501 3.4 0.0 0.0
        \\ZN ZN ZN C . 601 9.0 0.0 0.0
        \\#
        \\
    ;
    var s = try read(std.testing.allocator, source, .{});
    defer s.deinit();
    // The symmetry copy and the hydrogen bond are not kept.
    try std.testing.expectEqual(@as(usize, 1), s.links.len);
    try std.testing.expectEqual(@as(u32, 1), s.links[0].a);
    try std.testing.expectEqual(@as(u32, 2), s.links[0].b);
    try std.testing.expectEqual(LinkKind.covalent, s.links[0].kind);
}

test "a peptide bond from the last residue to the first closes the chain" {
    const gpa = std.testing.allocator;
    const Case = struct { from: []const u8, to: []const u8, closed: bool };
    for ([_]Case{
        .{ .from = "4 C", .to = "1 N", .closed = true },
        .{ .from = "1 N", .to = "4 C", .closed = true },
        // Along the chain, to a residue inside it, and by another atom.
        .{ .from = "1 C", .to = "2 N", .closed = false },
        .{ .from = "4 C", .to = "2 N", .closed = false },
        .{ .from = "4 C", .to = "1 CA", .closed = false },
    }) |case| {
        var text: std.Io.Writer.Allocating = .init(gpa);
        defer text.deinit();
        const w = &text.writer;
        try w.writeAll("data_RING\nloop_\n_struct_conn.id\n_struct_conn.conn_type_id\n" ++
            "_struct_conn.ptnr1_label_asym_id\n_struct_conn.ptnr1_label_comp_id\n_struct_conn.ptnr1_label_seq_id\n_struct_conn.ptnr1_label_atom_id\n" ++
            "_struct_conn.ptnr2_label_asym_id\n_struct_conn.ptnr2_label_comp_id\n_struct_conn.ptnr2_label_seq_id\n_struct_conn.ptnr2_label_atom_id\n");
        try w.print("covale1 covale A GLY {s} A GLY {s}\n", .{ case.from, case.to });
        try w.writeAll("_pdbx_struct_assembly_gen.assembly_id 1\n_pdbx_struct_assembly_gen.oper_expression 1,2\n_pdbx_struct_assembly_gen.asym_id_list A\n" ++
            "loop_\n_pdbx_struct_oper_list.id\n" ++
            "_pdbx_struct_oper_list.matrix[1][1]\n_pdbx_struct_oper_list.matrix[1][2]\n_pdbx_struct_oper_list.matrix[1][3]\n_pdbx_struct_oper_list.vector[1]\n" ++
            "_pdbx_struct_oper_list.matrix[2][1]\n_pdbx_struct_oper_list.matrix[2][2]\n_pdbx_struct_oper_list.matrix[2][3]\n_pdbx_struct_oper_list.vector[2]\n" ++
            "_pdbx_struct_oper_list.matrix[3][1]\n_pdbx_struct_oper_list.matrix[3][2]\n_pdbx_struct_oper_list.matrix[3][3]\n_pdbx_struct_oper_list.vector[3]\n" ++
            "1 1 0 0 0 0 1 0 0 0 0 1 0\n2 1 0 0 0 0 1 0 0 0 0 1 30\n");
        try w.writeAll("loop_\n_atom_site.type_symbol\n_atom_site.label_atom_id\n_atom_site.label_comp_id\n_atom_site.label_asym_id\n" ++
            "_atom_site.label_seq_id\n_atom_site.Cartn_x\n_atom_site.Cartn_y\n_atom_site.Cartn_z\n");
        for ([_][2]f32{ .{ 0, 0 }, .{ 3.8, 0 }, .{ 3.8, 3.8 }, .{ 0, 3.8 } }, 1..) |at, seq| {
            for ([_][]const u8{ "N", "CA", "C" }, 0..) |name, i| {
                try w.print("{c} {s} GLY A {d} {d:.1} {d:.1} {d}\n", .{ name[0], name, seq, at[0], at[1], i });
            }
        }
        for ([_]?[]const u8{ null, "1" }, [_]usize{ 1, 2 }) |assembly, copies| {
            var s = try read(gpa, text.written(), .{ .assembly = assembly });
            defer s.deinit();
            try std.testing.expectEqual(copies, s.chains.len);
            for (s.chains) |chain| try std.testing.expectEqual(case.closed, chain.closed);
        }
    }
}

test "positions replace the file's coordinates, row by row" {
    // Rows of the first model: 11, of which the water and the hydrogen are
    // counted but not kept.
    var x: [11]f32 = undefined;
    for (&x, 0..) |*value, i| value.* = @floatFromInt(100 + i);
    const zero: [11]f32 = @splat(0);
    var s = try read(std.testing.allocator, demo, .{ .positions = .{ .x = &x, .y = &zero, .z = &zero } });
    defer s.deinit();
    try std.testing.expectEqual(@as(f32, 101), s.chains[0].residues[0].trace[0]);
    try std.testing.expectEqual(@as(f32, 108), s.atoms[s.atoms.len - 1].pos[0]);
    try std.testing.expectEqualSlices(u32, &.{ 1, 4, 5, 6 }, s.trace_rows);
    try std.testing.expectError(error.AtomCountMismatch, read(std.testing.allocator, demo, .{
        .positions = .{ .x = x[0..5], .y = zero[0..5], .z = zero[0..5] },
    }));
}

test "ensemble gives the positions of every model" {
    const gpa = std.testing.allocator;
    const source =
        \\MODEL        1
        \\ATOM      1  N   GLY A   1       1.000   2.000   3.000  1.00  0.00           N
        \\ATOM      2  CA  GLY A   1       2.000   2.000   3.000  1.00  0.00           C
        \\HETATM    3  O   HOH A   2       9.000   9.000   9.000  1.00  0.00           O
        \\ENDMDL
        \\MODEL        2
        \\ATOM      1  N   GLY A   1       1.500   2.500   3.500  1.00  0.00           N
        \\ATOM      2  CA  GLY A   1       2.500   2.500   3.500  1.00  0.00           C
        \\HETATM    3  O   HOH A   2       8.000   8.000   8.000  1.00  0.00           O
        \\ENDMDL
        \\MODEL        3
        \\ATOM      1  N   GLY A   1       1.500   2.500   3.500  1.00  0.00           N
        \\ENDMDL
        \\END
    ;
    var models = try ensemble(gpa, source);
    defer models.deinit(gpa);
    // The third model is short of atoms and left out.
    try std.testing.expectEqual(@as(usize, 2), models.count);
    try std.testing.expectEqual(@as(usize, 3), models.rows);
    try std.testing.expectApproxEqAbs(@as(f32, 2.5), models.model(1).x[1], 1e-6);
    try std.testing.expectApproxEqAbs(@as(f32, 9), models.model(0).z[2], 1e-6);
}
