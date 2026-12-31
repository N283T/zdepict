//! What a picture can look like: the choices a caller makes and the colours
//! that follow from them.

const std = @import("std");
const light = @import("light.zig");
const select = @import("select.zig");
const structure = @import("structure.zig");

pub const Rgb = [3]u8;

/// What is drawn.
pub const Style = enum {
    /// `cartoon` for ordinary structures, something coarser for huge ones;
    /// each output format decides where that line is.
    auto,
    /// Ribbons for helices and strands, tubes for the rest.
    cartoon,
    /// One smooth tube along each chain, whatever its secondary structure.
    backbone,
    /// The same tube, thin where B-factors are low and thick where they
    /// are high.
    putty,
    /// Every heavy atom's bonds as thick sticks (licorice).
    sticks,
    /// Balls for the atoms and thin sticks for their bonds.
    balls,
    /// One sphere per heavy atom at its van der Waals radius.
    atoms,
    /// One sphere per residue.
    residues,
    /// The molecular surface of the polymer (see `surface.zig`).
    surface,

    /// Whether the polymer's atoms are drawn one by one.
    pub fn atomic(self: Style) bool {
        return self == .atoms or self == .sticks or self == .balls or self == .surface;
    }

    /// Whether the polymer is drawn along its trace.
    pub fn traced(self: Style) bool {
        return self == .cartoon or self == .backbone or self == .putty;
    }
};

/// How it is lit and inked.
pub const Look = enum {
    /// `toon` for cartoons, `flat` for atoms and residues.
    auto,
    /// Two-tone cel shading with ink outlines.
    toon,
    /// Unlit colour with ink outlines and soft contact shadows, after
    /// David Goodsell's molecular illustrations.
    flat,
    /// Smooth shading with a highlight and no ink.
    soft,
    /// Ink on paper: outlines and hatching-free shading in grey.
    sketch,
    /// Pixel art: large square pixels and a short palette.
    pixel,
    /// Saturated colour, heavy black ink and a screen of dots for shade.
    comic,
    /// Pen and ink: tone built from crossed lines on cream paper.
    hatch,
    /// White line on drafting blue, over a grid.
    blueprint,
    /// Coloured chalk on a blackboard.
    chalk,
    /// Glowing outlines on black.
    neon,
    /// A hologram on a display: glowing outlines and lit rims over dim
    /// fills, scan lines, colour fringes and a grid on dark blue.
    cyber,
    /// A die-cut sticker: bright cel shading and bold ink inside a white
    /// border that follows the silhouette and closes its small gaps.
    sticker,
    /// Flat shapes: every body in its plain colour, with ink only around
    /// it. As SVG, a few smooth paths.
    silhouette,
    /// Cut paper: flat colour without a line, and where one part passes in
    /// front of another a gap cut clear through the one behind, so that
    /// front and back are told apart in a single colour. As SVG, a few
    /// smooth paths.
    cutout,
    /// A drawing in line alone: where parts end, with nothing between the
    /// lines. As SVG, strokes whose width and colour can be changed.
    line,
    /// A map: each body in steps of depth, paler the farther, with a line
    /// along every level and a heavier one along every fifth.
    contour,
    /// Sheets of coloured paper, one over another by depth, each with a
    /// shadow on what is under it. As SVG, one group for each sheet.
    papercut,
    /// Stained glass: panes of plain colour in lead.
    stained,
    /// A banknote's portrait: lines that bend over the form and swell with
    /// the shade, in a dark ink of each body's own colour.
    engraving,
    /// Folded paper: every body in flat faces, with a light line where the
    /// paper is folded towards the viewer and a dark one where it is folded
    /// away.
    origami,
    /// Printed cloth: each chain in a pattern of Japanese textiles of its
    /// own (`motif.zig`), told apart without colour too.
    wagara,
    /// Cast metal: the tones of a ramp from dark to light, by the shade and
    /// by a studio the smooth form mirrors (`coat.zig`). The colours of the
    /// structure do not show.
    metal,
    /// A clear coat of sugar or enamel: `soft`, with highlights that follow
    /// the form and not every atom.
    glaze,
    /// Lit from within: soft and bright, without ink, whitest where it faces
    /// the reader, with a halo.
    lantern,
    /// A body in one deep colour with its fold laid on it (`velvet.zig`).
    velvet,
    /// A biscuit iced in the colours of the chains (`biscuit.zig`).
    gingerbread,
    /// Few colours worked in stocking stitch (`knit.zig`).
    knit,
    /// Characters, as text art: tone from a ramp of characters, edges
    /// drawn with `- _ / | \`, each in the colour of what it covers (see
    /// `ascii.zig`). A PNG sets them in Noto Sans Mono, an SVG as rows of
    /// text that can be copied, and the text format writes them as text.
    ascii,

    /// Whether the look is of pixels alone, with nothing for an SVG to trace
    /// or for the viewer's painter of the moving view.
    pub fn onlyPixels(self: Look) bool {
        return switch (self) {
            .metal, .glaze, .lantern, .velvet, .gingerbread, .knit => true,
            else => false,
        };
    }

    /// Whether the look is made of the picture as a whole, so that no glass
    /// is laid over it: what `see_through` asks for is left out.
    pub fn isWhole(self: Look) bool {
        return self.folds() or self == .knit;
    }

    /// Whether the look draws the cartoon of a surface over it, from a
    /// drawing of its own.
    pub fn folds(self: Look) bool {
        return self == .velvet or self == .gingerbread;
    }
};

pub const ColorBy = enum {
    /// `chain` when there are several polymer chains, `rainbow` for one;
    /// `element` for sticks and balls.
    auto,
    chain,
    /// Chains of the same entity share a colour.
    entity,
    ss,
    /// Blue at the first residue of a chain to red at its last.
    rainbow,
    /// AlphaFold's confidence bands, read from the B-factor column.
    plddt,
    /// By element, with carbon in the colour of its chain. Where no atoms
    /// are drawn (a cartoon) it is `chain`.
    element,
    /// Blue for the lowest B-factors of the entry through white to red for
    /// the highest, by residue.
    bfactor,
    /// Kyte and Doolittle's hydropathy of each amino acid: blue for the
    /// most hydrophilic through white to orange for the most hydrophobic.
    hydrophobicity,
    /// A colour for each kind of amino acid and nucleotide.
    residue,
    /// A colour for each of several structures drawn together, and for each
    /// copy of an assembly.
    model,

    /// Whether residues of one chain differ in colour.
    pub fn perResidue(self: ColorBy) bool {
        return switch (self) {
            .auto, .chain, .entity, .element, .model => false,
            .ss, .rainbow, .plddt, .bfactor, .hydrophobicity, .residue => true,
        };
    }
};

pub const Palette = enum {
    default,
    pastel,
    vivid,
    earth,
    /// Okabe and Ito's eight colours, told apart with any colour vision.
    colorblind,
};

/// A colour given to every chain with this `label_asym_id` (or `*`, every
/// chain that has no colour of its own), over whatever the colouring would
/// give its residues.
pub const ChainColor = struct {
    asym: []const u8,
    rgb: Rgb,

    /// As the HTML viewer takes it: the id and the colour as 0xRRGGBB.
    pub fn jsonStringify(self: ChainColor, json: anytype) !void {
        try json.beginObject();
        try json.objectField("id");
        try json.write(self.asym);
        try json.objectField("rgb");
        try json.write(pack(self.rgb));
        try json.endObject();
    }
};

/// One colour for every atom of the ligands with this chemical component
/// id, such as `HEM`; letter case does not matter.
pub const LigandColor = struct {
    id: []const u8,
    rgb: Rgb,

    /// As the HTML viewer takes it: the id and the colour as 0xRRGGBB.
    pub fn jsonStringify(self: LigandColor, json: anytype) !void {
        try json.beginObject();
        try json.objectField("id");
        try json.write(self.id);
        try json.objectField("rgb");
        try json.write(pack(self.rgb));
        try json.endObject();
    }
};

/// A colour for the residues of a selection.
pub const Paint = struct {
    selection: []const u8,
    rgb: Rgb,

    /// As the HTML viewer takes it.
    pub fn jsonStringify(self: Paint, json: anytype) !void {
        try json.beginObject();
        try json.objectField("selection");
        try json.write(self.selection);
        try json.objectField("rgb");
        try json.write(pack(self.rgb));
        try json.endObject();
    }
};

/// `Options.paints` resolved against one structure: the colour of each
/// residue that has one, and of each atom where they name some of a
/// residue's atoms and not the rest.
pub const Painted = struct {
    /// By `Atom.group`: the colour of the residue, where a paint names any
    /// of its atoms.
    groups: []const ?Rgb = &.{},
    /// By polymer chain, then by residue of that chain.
    chains: []const []const ?Rgb = &.{},
    /// By `Atom.group`: whether its atoms are painted one by one, as the
    /// paints name some of them and not others, or give them different
    /// colours.
    split: []const bool = &.{},
    /// The colours of the atoms of the split groups, by `atomKey`.
    atoms: std.AutoHashMapUnmanaged(u64, Rgb) = .empty,
    /// By `atomKey`, the atoms a paint names by name or by element
    /// (`select.namesAtoms`), and its colour: those take it whatever
    /// their element, not on their carbon alone.
    exact: std.AutoHashMapUnmanaged(u64, Rgb) = .empty,
    /// What `Options.spotlight` leaves of each colour, painted or not.
    lit: Lit = .{},

    pub fn group(self: Painted, index: u32) ?Rgb {
        return if (index < self.groups.len) self.groups[index] else null;
    }

    pub fn isSplit(self: Painted, index: u32) bool {
        return index < self.split.len and self.split[index];
    }

    /// The colour of atom `a` itself, where it is drawn by itself (as a
    /// stick, a ball or a sphere): its own where its residue is split,
    /// else the residue's.
    pub fn atom(self: Painted, a: structure.Atom) ?Rgb {
        if (!self.isSplit(a.group)) return self.group(a.group);
        return self.atoms.get(atomKey(a));
    }

    /// The key of atom `a` in `atoms`: its group and its name.
    pub fn atomKey(a: structure.Atom) u64 {
        return @as(u64, a.group) << 32 | a.name_key;
    }

    /// The colour of atom `a` where a paint names it by name or element.
    pub fn exactAtom(self: Painted, a: structure.Atom) ?Rgb {
        if (self.exact.count() == 0) return null;
        return self.exact.get(atomKey(a));
    }

    pub fn residue(self: Painted, chain_index: usize, index: usize) ?Rgb {
        if (chain_index >= self.chains.len) return null;
        const of_chain = self.chains[chain_index];
        return if (index < of_chain.len) of_chain[index] else null;
    }
};

/// A part of the picture kept in its colours while the rest fades to pale
/// grey, the less the nearer it is to that part, as round a pool of light.
pub const Spotlight = struct {
    /// What is lit; empty for no spotlight. Residues are lit whole.
    selection: []const u8 = "",
    /// How far the light reaches past them, in angstroms; 0 for no further.
    reach: f32 = 8,
    /// How far the rest fades, 0 to 1.
    dim: f32 = 1,
    /// The colour the rest fades towards; `null` for the picture's paper.
    ground: ?Rgb = null,

    pub const max_reach = 20;
};

/// A `Spotlight` resolved against one structure.
pub const Lit = struct {
    /// How much of its colour each residue keeps, 0 to 1: by `Atom.group`,
    /// and by polymer chain, then by residue of it. Empty where all do.
    groups: []const f32 = &.{},
    chains: []const []const f32 = &.{},
    dim: f32 = 1,
    ground: Rgb = .{ 255, 255, 255 },

    /// How much a residue `away` angstroms from what is lit keeps. What
    /// touches it keeps a good part, yet is told from it.
    pub fn kept(away: f32, reach: f32) f32 {
        const touching = 3.5;
        if (away <= 0) return 1;
        if (away >= reach) return 0;
        const t = std.math.clamp((away - touching) / @max(reach - touching, 1e-3), 0, 1);
        return 0.6 * (1 - t * t * (3 - 2 * t));
    }

    fn group(self: Lit, index: u32) f32 {
        return if (index < self.groups.len) self.groups[index] else 1;
    }

    fn residue(self: Lit, chain_index: usize, index: usize) f32 {
        if (chain_index >= self.chains.len or index >= self.chains[chain_index].len) return 1;
        return self.chains[chain_index][index];
    }

    /// `rgb` of what keeps `share` of its colour. Out of the light it is a
    /// grey near the ground's, in which dark and light are still told
    /// apart, with a trace of its hue.
    fn faded(self: Lit, rgb: Rgb, share: f32) Rgb {
        const lost = (1 - share) * std.math.clamp(self.dim, 0, 1);
        if (lost <= 0) return rgb;
        const tone = luma(rgb);
        var out: Rgb = undefined;
        for (&out, rgb, self.ground) |*k, own, under| {
            const given: f32 = @floatFromInt(own);
            const paper: f32 = @floatFromInt(under);
            const grey = 118 + 0.35 * (tone - 128) + 0.18 * (given - tone);
            const pale = grey + (paper - grey) * 0.60;
            k.* = @intFromFloat(std.math.clamp(@round(given + (pale - given) * lost), 0, 255));
        }
        return out;
    }

    fn luma(rgb: Rgb) f32 {
        return 0.30 * @as(f32, @floatFromInt(rgb[0])) + 0.59 * @as(f32, @floatFromInt(rgb[1])) + 0.11 * @as(f32, @floatFromInt(rgb[2]));
    }
};

/// The angle of the first set of lines of the `hatch` look on the chains
/// with this id (see `Options.chain_ids`), or `*` for every chain that has
/// no entry of its own; `A#2` names one copy of an assembly, as in
/// `ChainStyle`.
pub const HatchAngle = struct {
    asym: []const u8,
    /// Degrees anticlockwise from the picture's x axis.
    angle: f32,

    /// As the HTML viewer takes it: the id and the angle.
    pub fn jsonStringify(self: HatchAngle, json: anytype) !void {
        try json.beginObject();
        try json.objectField("id");
        try json.write(self.asym);
        try json.objectField("angle");
        try json.write(self.angle);
        try json.endObject();
    }
};

/// The most entries `Options.hatch_angles` may have: a class of the
/// raster's tags is seven bits (`raster.fine_tag`).
pub const max_hatch_angles = 127;

/// How the chains with this id (see `Options.chain_ids`) are drawn, where that is not
/// as the rest: in a style of their own, or (`null`) not at all.
pub const ChainStyle = struct {
    /// A chain's id, or `*` for every chain that has no entry of its own.
    asym: []const u8,
    style: ?Style,
    /// For a hidden chain: whether the ligands deposited with it are
    /// drawn all the same.
    ligands: bool = false,

    /// As the HTML viewer takes it: the id and the style's name,
    /// "hidden" or "ligands-only".
    pub fn jsonStringify(self: ChainStyle, json: anytype) !void {
        try json.beginObject();
        try json.objectField("id");
        try json.write(self.asym);
        try json.objectField("style");
        try json.write(if (self.style) |chosen| @tagName(chosen) else if (self.ligands) "ligands-only" else "hidden");
        try json.endObject();
    }
};

/// The residues a selection names drawn in a style of their own, or
/// (`null`) not at all, whatever their chain is drawn in.
pub const StyleWhere = struct {
    selection: []const u8,
    style: ?Style,

    /// Reads `<selection>=<style>`: the style is after the last `=`, as a
    /// selection may hold one (`b>=70`). Not `hidden`: that is `--hide`.
    /// `null` where the text is not one; whether the selection is one is
    /// for the caller to check.
    pub fn parse(text: []const u8) ?StyleWhere {
        const at = std.mem.lastIndexOfScalar(u8, text, '=') orelse return null;
        const selection = std.mem.trim(u8, text[0..at], " ");
        if (selection.len == 0) return null;
        const name = std.mem.trim(u8, text[at + 1 ..], " ");
        const chosen = std.meta.stringToEnum(Style, name) orelse return null;
        return .{ .selection = selection, .style = chosen };
    }

    /// As the HTML viewer takes it: the selection and the style's name,
    /// or "hidden".
    pub fn jsonStringify(self: StyleWhere, json: anytype) !void {
        try json.beginObject();
        try json.objectField("selection");
        try json.write(self.selection);
        try json.objectField("style");
        try json.write(if (self.style) |chosen| @tagName(chosen) else "hidden");
        try json.endObject();
    }
};

/// Residues a selection names left out of the picture (`--hide`), or
/// brought back (`--show`), whatever draws them: a later one is over an
/// earlier one. `--show` brings back only what a `--hide` left out.
pub const Hide = struct {
    selection: []const u8,
    shown: bool = false,

    pub fn jsonStringify(self: Hide, json: anytype) !void {
        try json.beginObject();
        try json.objectField("selection");
        try json.write(self.selection);
        try json.objectField("shown");
        try json.write(self.shown);
        try json.endObject();
    }
};

/// Which of the pictures that `--see-through` lays over each other the
/// residues' own styles (`Options.style_where`) are drawn for, as the
/// chains' own are rewritten for each.
pub const Layer = enum {
    /// One picture: as they are.
    whole,
    /// Under the glass: a residue of the surface in `Options.layer_within`
    /// (`null` for none), but on a chain kept solid.
    under,
    /// The glass: the residues of the surface alone, but on a chain kept
    /// solid.
    over,
    /// No residue: the ligands alone, laid over the glass.
    bare,
    /// Every residue drawn as sticks, for `--over`.
    lifted,
};

/// 0xRRGGBB.
pub fn pack(rgb: Rgb) u32 {
    return (@as(u32, rgb[0]) << 16) | (@as(u32, rgb[1]) << 8) | rgb[2];
}

pub const Ligands = enum { auto, sticks, spheres, none };

/// How the bases of a nucleic acid are drawn along its backbone tube.
pub const Nucleic = enum {
    /// A rod from the backbone to the far end of the base.
    rods,
    /// A flat box over each base.
    slabs,
    /// The sugar and the rings of the base, filled.
    rings,
};

/// How a cartoon draws helices.
pub const Helix = enum {
    /// A ribbon that follows the helix around.
    ribbon,
    /// A straight cylinder along the helix's axis.
    cylinder,
};

/// Everything a caller chooses about the drawing itself, as opposed to the
/// file it is written to.
pub const Options = struct {
    style: Style = .auto,
    look: Look = .auto,
    color: ColorBy = .auto,
    palette: Palette = .default,
    ligands: Ligands = .auto,
    nucleic: Nucleic = .rods,
    helix: Helix = .ribbon,
    /// Which bonds between residues are drawn with the ligands.
    links: @import("bonds.zig").Links = .all,
    /// How many times coil residues are averaged with their neighbours.
    /// 0 keeps loops through their CA atoms; more makes them flow.
    loop_smoothing: u8 = 1,
    /// An atom (index into the structure's atoms) whose residue or hetero
    /// group is picked out in the highlight colour.
    mark: ?u32 = null,
    /// Colours chosen for single chains.
    chain_colors: []const ChainColor = &.{},
    /// Colours for the polymer chains, of every copy, in their order round
    /// the axis the picture looks along (`structure.Structure.ring_rank`),
    /// the list over again past its end; under `chain_colors` but over the
    /// one for `*`.
    ring_colors: []const Rgb = &.{},
    /// Colours for the chains by the copy of an assembly they belong to,
    /// the first for copy 1, the list over again past its end; under
    /// `chain_colors` and `ring_colors` but over the one for `*`.
    copy_colors: []const Rgb = &.{},
    /// Colours for the strands of the helix the copies or the chains lie
    /// on (`structure.Structure.lattice`), the list over again past its
    /// end; under `chain_colors` and `ring_colors`, over `copy_colors` and
    /// the one for `*`.
    strand_colors: []const Rgb = &.{},
    /// How many strands the helix is seen as; 0 for as many as there are
    /// colours.
    strands: u32 = 0,
    /// The colours of the scale of `bfactor` and of `rainbow`, evenly spaced
    /// from the low end to the high one, at least two; empty for the
    /// scale's own.
    ramp: []const Rgb = &.{},
    /// What the ends of that scale stand for: B-factors for `bfactor`,
    /// residue numbers (`structure.Residue.number`) for `rainbow`. What is
    /// beyond them has the colour of the end. `null` for the spread of the
    /// entry's B-factors, and for the ends of each chain.
    ramp_range: ?[2]f32 = null,
    /// Chains drawn in a style of their own, or hidden.
    chain_styles: []const ChainStyle = &.{},
    /// Polymer residues drawn in a style of their own, or hidden, over
    /// their chain's; a later one is over an earlier one. A chain is drawn
    /// in pieces, one for each run of its residues in one style.
    style_where: []const StyleWhere = &.{},
    /// Which picture of `--see-through` `style_where` is drawn for.
    layer: Layer = .whole,
    /// With `layer` `under`: the style of the residues of the surface.
    layer_within: ?Style = null,
    /// With `layer` `lifted`: the style of the residues laid over the glass.
    layer_over: Style = .sticks,
    /// With `layer` `under` or `over`: the chains whose surface is kept
    /// solid (`--solid`).
    layer_solid: []const []const u8 = &.{},
    /// Side chains are drawn for the residues this many A or nearer to a
    /// ligand; 0 for none. See `bonds.zig`.
    pocket: f32 = 0,
    /// A selection (see `select.zig`) whose polymer residues have their
    /// side chains drawn, as a pocket's are.
    sticks: []const u8 = "",
    /// Colours given to selections, over every colouring; a later one is
    /// over an earlier one.
    paints: []const Paint = &.{},
    /// Keeps the colours of one part and lets the rest fade.
    spotlight: Spotlight = .{},
    /// Where the light comes from, and its colours.
    lighting: light.Options = .{},
    /// Which id `chain_colors`, `chain_styles` and selections name chains
    /// by.
    chain_ids: structure.ChainIds = .label,
    /// Residues left out, polymer and hetero alike, or brought back (see
    /// `Hide`).
    hide: []const Hide = &.{},
    /// A selection (see `select.zig`): where given, only the residues it
    /// names are drawn, of the atoms drawn one by one and of the ligands;
    /// cartoons, surfaces and residue spheres are not drawn at all.
    only: []const u8 = "",
    /// Draw the surface as one body, whatever chains it is made of, so
    /// that no ink falls where two chains meet: a glass of one colour.
    one_surface: bool = false,

    /// Colour of the carbon atoms of ligands; `null` for the usual grey.
    ligand_carbon: ?Rgb = null,
    /// Ligands drawn in one colour each, over `ligand_carbon` and the
    /// colours of their elements.
    ligand_colors: []const LigandColor = &.{},
    /// Multiplies the radius of the ligands' sticks and spheres.
    ligand_scale: f32 = 1,
    /// Multiplies the radius of the waters' balls in place of
    /// `ligand_scale`; `null` for that.
    water_scale: ?f32 = null,
    /// Multiplies the radius of the sticks and balls of the `sticks` and
    /// `balls` styles, and of the side chains and links drawn beside any.
    stick_scale: f32 = 1,
    /// Multiplies the radius of the tube of the `backbone` style, of
    /// protein and nucleic acid alike.
    backbone_scale: f32 = 1,
    /// Multiplies the radius of the backbone tubes, and the thickness of
    /// the bases, of nucleic acid in a cartoon (and in `putty`).
    nucleic_scale: f32 = 1,
    /// How smooth the `surface` style is, 0.5 to 6: see `surface.build`.
    surface_smooth: f32 = 1,
    /// Every atom drawn by itself (sticks, balls, ligands) in this one
    /// colour, but where it is painted.
    one_color: ?Rgb = null,
    /// Colours that replace the built-in ones of the elements named.
    element_colors: []const ElementColor = &.{},
    /// Leave the waters out of what the picture is fitted to, as a kept
    /// frame does, whichever of them are read.
    unframed_waters: bool = false,
    /// Angles of the `hatch` look's lines on chains of their own, at most
    /// `max_hatch_angles`; the rest keep the picture's own.
    hatch_angles: []const HatchAngle = &.{},

    /// These options as a look that brings a style of its own has them: a
    /// surface where none is asked for, and smooth where it is as it comes.
    /// `gingerbread` has the colours of chains too, and no ligands.
    pub fn dressed(self: Options) Options {
        var out = self;
        if (!self.look.folds()) return out;
        if (out.style == .auto) out.style = .surface;
        if (out.surface_smooth == 1) out.surface_smooth = if (self.look == .velvet) 3.5 else 3;
        if (self.look == .gingerbread) {
            // Icing is of one colour, and a biscuit has no crumbs beside it.
            if (out.color == .auto) out.color = .chain;
            if (out.ligands == .auto) out.ligands = .none;
        }
        return out;
    }

    /// The entry of `hatch_angles` for the chains with this id in copy
    /// `copy`, counted from 1, chosen as `chainEntry` chooses; 0 for none.
    pub fn hatchClass(self: Options, id: []const u8, copy: u32) u8 {
        var best: u8 = 0;
        var closest: Match = .none;
        var star: u8 = 0;
        for (self.hatch_angles[0..@min(self.hatch_angles.len, max_hatch_angles)], 1..) |one, k| {
            const how = chainMatch(one.asym, id, copy);
            if (how.over(closest)) {
                best = @intCast(k);
                closest = how;
            }
            if (star == 0 and std.mem.eql(u8, one.asym, "*")) star = @intCast(k);
        }
        return if (best > 0) best else star;
    }

    /// What multiplies the radius of the ball of hetero atom `atom`:
    /// `water_scale` for a water where it is given, else `ligand_scale`.
    pub fn heteroScale(self: Options, atom: structure.Atom) f32 {
        if (self.water_scale) |scale| {
            if (structure.isWater(atom)) return scale;
        }
        return self.ligand_scale;
    }

    /// The style of the chains with this id in copy `copy` of an assembly
    /// (1 for the deposited coordinates), where `default` is the picture's;
    /// `null` when they are hidden.
    pub fn chainStyle(self: Options, id: []const u8, copy: u32, default: Style) ?Style {
        const one = self.chainEntry(id, copy) orelse return default;
        const chosen = one.style orelse return null;
        return if (chosen == .auto) default else chosen;
    }

    /// What was asked for the chains with this id in copy `copy`: the
    /// entry for that copy alone (`A#2`), else for every copy (`A`), else
    /// for a family it is of (`S*`), else the one for `*`.
    pub fn chainEntry(self: Options, id: []const u8, copy: u32) ?ChainStyle {
        var best: ?ChainStyle = null;
        var closest: Match = .none;
        for (self.chain_styles) |one| {
            const how = chainMatch(one.asym, id, copy);
            if (how.over(closest)) {
                best = one;
                closest = how;
            }
        }
        if (best) |one| return one;
        for (self.chain_styles) |one| {
            if (std.mem.eql(u8, one.asym, "*")) return one;
        }
        return null;
    }

    /// `own`, the style of a residue of the chains with this id in copy
    /// `copy`, as `layer` draws it.
    pub fn layered(self: Options, own: ?Style, id: []const u8, copy: u32) ?Style {
        const glass = own != null and own.? == .surface and for (self.layer_solid) |one| {
            if (chainMatch(one, id, copy) != .none) break false;
        } else true;
        return switch (self.layer) {
            .whole => own,
            .under => if (glass) self.layer_within else own,
            .over => if (glass) .surface else null,
            .bare => null,
            .lifted => if (own == null) null else self.layer_over,
        };
    }

    /// How many strands `strand_colors` are for.
    pub fn strandCount(self: Options) u32 {
        return if (self.strands > 0) self.strands else @intCast(self.strand_colors.len);
    }

    /// Whether residues are styled or hidden one by one, past their
    /// chains: then a picture finds them with `scene.Passes`.
    pub fn byResidue(self: Options) bool {
        return self.style_where.len > 0 or self.hide.len > 0;
    }

    /// Whether the chains with this id in copy `copy` are hidden together
    /// with their ligands.
    pub fn hidesLigandsOf(self: Options, id: []const u8, copy: u32) bool {
        const one = self.chainEntry(id, copy) orelse return false;
        return one.style == null and !one.ligands;
    }
};

/// How closely a chain is named (`chainMatch`), the closest last.
pub const Match = enum {
    none,
    /// `*#2`: every chain of its copy.
    copy,
    /// `S*`: one of a family of chains.
    pattern,
    /// `S*#2`: that, in its copy alone.
    pattern_copy,
    /// `A`: the chain, in every copy.
    name,
    /// `A#2`: the chain in its copy alone.
    name_copy,

    /// Whether an entry that names the chain this closely takes the place of
    /// one before it that names it as `other` says: the closer one, and of
    /// two patterns the later, as they may both fit.
    pub fn over(self: Match, other: Match) bool {
        if (self == other) return self == .pattern or self == .pattern_copy;
        return @backingInt(self) > @backingInt(other);
    }
};

/// How closely `name`, a chain as an option names it, names the chain
/// with id `id` in copy `copy` of an assembly: `A#2` names the second copy
/// of chain A alone, `A` every copy of it. `S*` and `S?` name every chain
/// whose id fits (`select.fits`), less closely than the id itself. A chain
/// id holds no `#`, so the two cannot be confused. `*#2` names every chain
/// of the second copy, less closely still; a lone `*` is `none`, as it
/// stands for the chains that nothing else names. Copies are also what
/// several structures drawn together are to each other
/// (`Structure.copyOf`).
pub fn chainMatch(name: []const u8, id: []const u8, copy: u32) Match {
    if (std.mem.indexOfScalar(u8, name, '#')) |at| {
        const chain = name[0..at];
        const how: Match = if (std.mem.eql(u8, chain, id)) .name_copy else if (std.mem.eql(u8, chain, "*")) .copy else if (select.isPattern(chain) and select.fits(chain, id)) .pattern_copy else return .none;
        const asked = std.fmt.parseInt(u32, name[at + 1 ..], 10) catch return .none;
        return if (asked == copy) how else .none;
    }
    if (std.mem.eql(u8, name, id)) return .name;
    if (std.mem.eql(u8, name, "*")) return .none;
    return if (select.isPattern(name) and select.fits(name, id)) .pattern else .none;
}

test "a water is scaled by its own scale where one is given, else as a ligand" {
    var water: structure.Atom = .{ .pos = .{ 0, 0, 0 }, .element = "O ".*, .chain = 0, .entity = 0, .group = 0, .hetero = true, .comp_key = structure.nameKey("HOH") };
    const ion: structure.Atom = .{ .pos = .{ 0, 0, 0 }, .element = "ZN".*, .chain = 0, .entity = 0, .group = 1, .hetero = true, .comp_key = structure.nameKey("ZN") };
    try std.testing.expect(structure.isWater(water));
    const options: Options = .{ .ligand_scale = 2 };
    try std.testing.expectEqual(@as(f32, 2), options.heteroScale(water));
    const own: Options = .{ .ligand_scale = 2, .water_scale = 0.5 };
    try std.testing.expectEqual(@as(f32, 0.5), own.heteroScale(water));
    try std.testing.expectEqual(@as(f32, 2), own.heteroScale(ion));
    water.comp_key = structure.nameKey("DOD");
    try std.testing.expectEqual(@as(f32, 0.5), own.heteroScale(water));
}

test "a chain is named by a pattern, less closely than by its id" {
    try std.testing.expectEqual(Match.pattern, chainMatch("S*", "S1", 1));
    try std.testing.expectEqual(Match.pattern, chainMatch("S?A", "S1A", 1));
    try std.testing.expectEqual(Match.pattern_copy, chainMatch("S*#2", "S1", 2));
    try std.testing.expectEqual(Match.none, chainMatch("S*#2", "S1", 1));
    // Letter case tells chains apart.
    try std.testing.expectEqual(Match.none, chainMatch("s*", "S1", 1));
    try std.testing.expectEqual(Match.none, chainMatch("*", "S1", 1));

    const styles = [_]ChainStyle{
        .{ .asym = "S1A", .style = .putty },
        .{ .asym = "S*", .style = .surface },
        .{ .asym = "*", .style = null },
        .{ .asym = "S*A", .style = .backbone },
        .{ .asym = "*#2", .style = .sticks },
    };
    const options: Options = .{ .chain_styles = &styles };
    // The id, then the later of the patterns that fit, then the copy, then
    // the rest.
    try std.testing.expectEqual(@as(?Style, .putty), options.chainStyle("S1A", 1, .cartoon));
    try std.testing.expectEqual(@as(?Style, .backbone), options.chainStyle("S2A", 1, .cartoon));
    try std.testing.expectEqual(@as(?Style, .surface), options.chainStyle("S2B", 2, .cartoon));
    try std.testing.expectEqual(@as(?Style, .sticks), options.chainStyle("T", 2, .cartoon));
    try std.testing.expectEqual(@as(?Style, null), options.chainStyle("T", 1, .cartoon));
}

test "a chain is named for every copy or for one" {
    try std.testing.expectEqual(Match.name, chainMatch("A", "A", 3));
    try std.testing.expectEqual(Match.name_copy, chainMatch("A#3", "A", 3));
    try std.testing.expectEqual(Match.none, chainMatch("A#2", "A", 3));
    try std.testing.expectEqual(Match.none, chainMatch("B#3", "A", 3));
    try std.testing.expectEqual(Match.copy, chainMatch("*#3", "A", 3));
    try std.testing.expectEqual(Match.none, chainMatch("*#2", "A", 3));
    const styles = [_]ChainStyle{ .{ .asym = "*", .style = null }, .{ .asym = "A", .style = .cartoon }, .{ .asym = "A#2", .style = .surface } };
    const options: Options = .{ .chain_styles = &styles };
    try std.testing.expectEqual(@as(?Style, .cartoon), options.chainStyle("A", 1, .atoms));
    try std.testing.expectEqual(@as(?Style, .surface), options.chainStyle("A", 2, .atoms));
    try std.testing.expectEqual(@as(?Style, null), options.chainStyle("B", 2, .atoms));
}

pub const highlight: Rgb = .{ 0xff, 0xd2, 0x1f };

pub const ink: Rgb = .{ 0x22, 0x22, 0x28 };

const palettes = struct {
    // Lightness steps mid, light, dark (CIE L* about 57, 77, 46) from one
    // chain to the next, so that chains stay apart in grey and in print;
    // see bench/legibility.
    const default = [_]Rgb{
        .{ 0x4c, 0x8e, 0xc9 }, .{ 0xfe, 0xac, 0x6c }, .{ 0x29, 0x7c, 0x3e }, .{ 0xd9, 0x62, 0x7d },
        .{ 0xe2, 0xb9, 0x51 }, .{ 0x73, 0x63, 0xa7 }, .{ 0x2f, 0x97, 0x93 }, .{ 0xfa, 0xac, 0x89 },
        .{ 0x5a, 0x76, 0x17 }, .{ 0xc2, 0x6a, 0xb0 }, .{ 0xad, 0xc0, 0xd6 }, .{ 0xb4, 0x4d, 0x33 },
    };
    const pastel = [_]Rgb{
        .{ 0x9c, 0xc4, 0xe8 }, .{ 0xf4, 0xc4, 0x96 }, .{ 0xae, 0xdb, 0xa8 }, .{ 0xf0, 0xa8, 0xba },
        .{ 0xc6, 0xb8, 0xec }, .{ 0xee, 0xdf, 0x94 }, .{ 0x9f, 0xdc, 0xd6 }, .{ 0xe0, 0xb8, 0xa0 },
        .{ 0xc8, 0xdc, 0x98 }, .{ 0xe8, 0xb4, 0xe0 }, .{ 0xb8, 0xc6, 0xd4 }, .{ 0xf6, 0xb0, 0x9c },
    };
    const vivid = [_]Rgb{
        .{ 0x1f, 0x77, 0xd0 }, .{ 0xff, 0x7a, 0x0e }, .{ 0x23, 0xa8, 0x4a }, .{ 0xe0, 0x2a, 0x5c },
        .{ 0x7d, 0x4f, 0xd6 }, .{ 0xe6, 0xb4, 0x00 }, .{ 0x00, 0xaa, 0xb4 }, .{ 0xb4, 0x4a, 0x1e },
        .{ 0x6a, 0xa8, 0x00 }, .{ 0xd8, 0x3c, 0xc0 }, .{ 0x3c, 0x5a, 0x7c }, .{ 0xf0, 0x4a, 0x2a },
    };
    const earth = [_]Rgb{
        .{ 0x5b, 0x7f, 0x95 }, .{ 0xc9, 0x8b, 0x56 }, .{ 0x7c, 0x95, 0x6b }, .{ 0xb0, 0x62, 0x5e },
        .{ 0x8a, 0x79, 0x9c }, .{ 0xc2, 0xa8, 0x62 }, .{ 0x5f, 0x93, 0x8c }, .{ 0x94, 0x6f, 0x57 },
        .{ 0x9a, 0xa0, 0x6a }, .{ 0xa8, 0x76, 0x8e }, .{ 0x7a, 0x84, 0x8c }, .{ 0xc0, 0x7a, 0x62 },
    };
    const colorblind = [_]Rgb{
        .{ 0x00, 0x72, 0xb2 }, .{ 0xe6, 0x9f, 0x00 }, .{ 0x00, 0x9e, 0x73 }, .{ 0xcc, 0x79, 0xa7 },
        .{ 0x56, 0xb4, 0xe9 }, .{ 0xd5, 0x5e, 0x00 }, .{ 0xf0, 0xe4, 0x42 }, .{ 0x8a, 0x8a, 0x8a },
    };
};

pub fn paletteColor(palette: Palette, index: usize) Rgb {
    const colors: []const Rgb = switch (palette) {
        .default => &palettes.default,
        .pastel => &palettes.pastel,
        .vivid => &palettes.vivid,
        .earth => &palettes.earth,
        .colorblind => &palettes.colorblind,
    };
    const base = colors[index % colors.len];
    // Past one lap of the palette, alternate lighter and darker versions so
    // that a 60-chain assembly is not twelve colours repeated five times.
    const lap = index / colors.len;
    if (lap == 0) return base;
    return if (lap % 2 == 1) mix(base, .{ 255, 255, 255 }, 0.28) else mix(base, .{ 0, 0, 0 }, 0.22);
}

/// A few colours that say what a colouring looks like, for a page to show
/// beside its name: steps of a scale, or some of its kinds. `auto` has
/// none, as it is one of the others.
pub fn sampleColors(by: ColorBy) []const Rgb {
    return color_samples[@backingInt(by)];
}

const color_samples = blk: {
    @setEvalBranchQuota(200000);
    const values = std.enums.values(ColorBy);
    var out: [values.len][]const Rgb = undefined;
    for (values, 0..) |by, i| {
        const colors: []const Rgb = switch (by) {
            .auto => &.{},
            .chain => palettes.default[0..5],
            .model => &.{ palettes.default[0], palettes.default[1], palettes.default[2] },
            .entity => &.{ palettes.default[0], palettes.default[0], palettes.default[1], palettes.default[1], palettes.default[2] },
            .ss => &.{ ssColor(.helix, .protein), ssColor(.strand, .protein), ssColor(.coil, .protein) },
            .rainbow => &.{ rainbow(0), rainbow(0.25), rainbow(0.5), rainbow(0.75), rainbow(1) },
            .plddt => &.{ plddt(40), plddt(60), plddt(80), plddt(95) },
            .element => &.{ elementColor("C ".*), elementColor("N ".*), elementColor("O ".*), elementColor("S ".*), elementColor("P ".*) },
            .bfactor => &.{ bfactor(0), bfactor(0.25), bfactor(0.5), bfactor(0.75), bfactor(1) },
            .hydrophobicity => &.{ hydrophobicityColor(structure.nameKey("ARG")), hydrophobicityColor(structure.nameKey("GLY")), hydrophobicityColor(structure.nameKey("ILE")) },
            .residue => &.{ residueColor(structure.nameKey("ASP")), residueColor(structure.nameKey("LYS")), residueColor(structure.nameKey("SER")), residueColor(structure.nameKey("CYS")), residueColor(structure.nameKey("LEU")), residueColor(structure.nameKey("PHE")) },
        };
        out[i] = colors;
    }
    break :blk out;
};

pub fn mix(a: Rgb, b: Rgb, t: f32) Rgb {
    var out: Rgb = undefined;
    for (0..3) |k| {
        const x: f32 = @floatFromInt(a[k]);
        const y: f32 = @floatFromInt(b[k]);
        out[k] = @intFromFloat(std.math.clamp(x + (y - x) * t, 0, 255));
    }
    return out;
}

pub fn scaled(c: Rgb, s: f32) Rgb {
    var out: Rgb = undefined;
    for (0..3) |k| out[k] = @intFromFloat(std.math.clamp(@as(f32, @floatFromInt(c[k])) * s, 0, 255));
    return out;
}

const rainbow_stops = [_]Rgb{
    .{ 0x3f, 0x5f, 0xd8 }, .{ 0x35, 0xa8, 0xd8 }, .{ 0x3f, 0xc0, 0x8a }, .{ 0x8f, 0xcc, 0x44 },
    .{ 0xe6, 0xc8, 0x2f }, .{ 0xee, 0x8c, 0x2e }, .{ 0xdc, 0x45, 0x3c },
};

/// `t` runs from 0 (blue) to 1 (red).
pub fn rainbow(t: f32) Rgb {
    return along(&rainbow_stops, t);
}

/// The colour at `t`, 0 to 1, of a scale through `stops`, two or more,
/// evenly spaced.
fn along(stops: []const Rgb, t: f32) Rgb {
    const x = std.math.clamp(t, 0, 1) * @as(f32, @floatFromInt(stops.len - 1));
    const i: usize = @min(@as(usize, @intFromFloat(x)), stops.len - 2);
    return mix(stops[i], stops[i + 1], x - @as(f32, @floatFromInt(i)));
}

pub fn plddt(value: f32) Rgb {
    if (value > 90) return .{ 0x00, 0x53, 0xd6 };
    if (value > 70) return .{ 0x65, 0xcb, 0xf3 };
    if (value > 50) return .{ 0xff, 0xdb, 0x13 };
    return .{ 0xff, 0x7d, 0x45 };
}

/// What `ssColor` gives a loop.
pub const coil_color: Rgb = .{ 0xa9, 0xb1, 0xba };

pub fn ssColor(ss: structure.SecondaryStructure, kind: structure.ResidueKind) Rgb {
    if (kind == .nucleic) return .{ 0x8e, 0x7c, 0xc3 };
    return switch (ss) {
        .helix => .{ 0xd4, 0x5d, 0x79 },
        .strand => .{ 0xe2, 0xb0, 0x3c },
        .coil => coil_color,
    };
}

/// `t` runs from 0 to 1 through three colours.
fn diverging(low: Rgb, middle: Rgb, high: Rgb, t: f32) Rgb {
    const x = std.math.clamp(t, 0, 1);
    return if (x < 0.5) mix(low, middle, 2 * x) else mix(middle, high, 2 * x - 1);
}

/// `t` runs from 0 (the lowest B-factor, blue) to 1 (the highest, red).
pub fn bfactor(t: f32) Rgb {
    return diverging(.{ 0x3a, 0x5f, 0xcd }, .{ 0xee, 0xee, 0xee }, .{ 0xd8, 0x3a, 0x34 }, t);
}

const ResidueEntry = struct {
    key: u32,
    /// Kyte and Doolittle (1982), -4.5 (arginine) to 4.5 (isoleucine).
    hydropathy: f32,
    color: Rgb,
};

fn residueEntry(comptime name: []const u8, hydropathy: f32, color: Rgb) ResidueEntry {
    return .{ .key = structure.nameKey(name), .hydropathy = hydropathy, .color = color };
}

/// The amino acids, with a colour each: hues by chemistry (acids red,
/// bases blue, amides and hydroxyls green and teal, sulfur yellow,
/// aliphatic grey-green, aromatic violet), a shade for each within.
const residue_table = blk: {
    @setEvalBranchQuota(20000);
    break :blk [_]ResidueEntry{
        residueEntry("ALA", 1.8, .{ 0xa8, 0xc0, 0x9a }),  residueEntry("ARG", -4.5, .{ 0x2f, 0x55, 0xd4 }),
        residueEntry("ASN", -3.5, .{ 0x3f, 0xb8, 0xb0 }), residueEntry("ASP", -3.5, .{ 0xe0, 0x3a, 0x3a }),
        residueEntry("CYS", 2.5, .{ 0xe3, 0xc8, 0x2f }),  residueEntry("GLN", -3.5, .{ 0x2f, 0x98, 0x98 }),
        residueEntry("GLU", -3.5, .{ 0xb8, 0x2a, 0x4a }), residueEntry("GLY", -0.4, .{ 0xd8, 0xd8, 0xd0 }),
        residueEntry("HIS", -3.2, .{ 0x7a, 0x8c, 0xe8 }), residueEntry("ILE", 4.5, .{ 0x4f, 0x8a, 0x4a }),
        residueEntry("LEU", 3.8, .{ 0x6a, 0xa2, 0x5a }),  residueEntry("LYS", -3.9, .{ 0x4a, 0x7c, 0xe8 }),
        residueEntry("MET", 1.9, .{ 0xd8, 0xa8, 0x2a }),  residueEntry("PHE", 2.8, .{ 0x7a, 0x5a, 0xc0 }),
        residueEntry("PRO", -1.6, .{ 0xd8, 0x90, 0x70 }), residueEntry("SER", -0.8, .{ 0xf0, 0xa0, 0x3a }),
        residueEntry("THR", -0.7, .{ 0xe0, 0x80, 0x2a }), residueEntry("TRP", -0.9, .{ 0xb0, 0x60, 0xc8 }),
        residueEntry("TYR", -1.3, .{ 0x9a, 0x7a, 0xe0 }), residueEntry("VAL", 4.2, .{ 0x86, 0xb0, 0x70 }),
        residueEntry("MSE", 1.9, .{ 0xd8, 0xa8, 0x2a }),  residueEntry("SEC", 2.5, .{ 0xe3, 0xc8, 0x2f }),
        residueEntry("PYL", -3.9, .{ 0x4a, 0x7c, 0xe8 }),
    };
};

const nucleotide_table = blk: {
    @setEvalBranchQuota(20000);
    const Entry = struct { key: u32, color: Rgb };
    const a: Rgb = .{ 0xd8, 0x4a, 0x4a };
    const c: Rgb = .{ 0xe8, 0xb0, 0x30 };
    const g: Rgb = .{ 0x4a, 0xa8, 0x5a };
    const t: Rgb = .{ 0x3f, 0x7f, 0xd8 };
    const u: Rgb = .{ 0x3f, 0xb0, 0xc8 };
    break :blk [_]Entry{
        .{ .key = structure.nameKey("A"), .color = a }, .{ .key = structure.nameKey("DA"), .color = a },
        .{ .key = structure.nameKey("C"), .color = c }, .{ .key = structure.nameKey("DC"), .color = c },
        .{ .key = structure.nameKey("G"), .color = g }, .{ .key = structure.nameKey("DG"), .color = g },
        .{ .key = structure.nameKey("T"), .color = t }, .{ .key = structure.nameKey("DT"), .color = t },
        .{ .key = structure.nameKey("U"), .color = u }, .{ .key = structure.nameKey("DU"), .color = u },
    };
};

/// What a residue with no entry in the tables gets.
const unknown_residue: Rgb = .{ 0xb4, 0xb8, 0xc0 };

/// Colour of a kind of residue, by its component's `nameKey`.
pub fn residueColor(comp_key: u32) Rgb {
    for (residue_table) |entry| {
        if (entry.key == comp_key) return entry.color;
    }
    for (nucleotide_table) |entry| {
        if (entry.key == comp_key) return entry.color;
    }
    return unknown_residue;
}

/// Colour of a residue by how hydrophobic its side chain is.
pub fn hydrophobicityColor(comp_key: u32) Rgb {
    for (residue_table) |entry| {
        if (entry.key != comp_key) continue;
        return diverging(.{ 0x2f, 0x6f, 0xd0 }, .{ 0xf0, 0xf0, 0xf0 }, .{ 0xe0, 0x82, 0x20 }, (entry.hydropathy + 4.5) / 9);
    }
    return unknown_residue;
}

/// One element's colour as `--element-color` gives it. The element is
/// upper case and padded with a space, as atoms have it; `* ` stands for
/// every element that is not named.
pub const ElementColor = struct {
    element: [2]u8,
    rgb: Rgb,

    /// `C`, `Fe`, `CL` or `*`; null for anything else.
    pub fn parse(name: []const u8, rgb: Rgb) ?ElementColor {
        if (name.len == 0 or name.len > 2) return null;
        var element: [2]u8 = "  ".*;
        for (name, 0..) |c, i| {
            if (c != '*' and !std.ascii.isAlphabetic(c)) return null;
            element[i] = std.ascii.toUpper(c);
        }
        if (element[0] == '*' and name.len != 1) return null;
        return .{ .element = element, .rgb = rgb };
    }
};

/// The colour of `element` where `chosen` may replace the built-in one:
/// the entry that names it, else the `*` entry, else `elementColor`.
pub fn elementColorIn(chosen: []const ElementColor, element: [2]u8) Rgb {
    var rest: ?Rgb = null;
    for (chosen) |entry| {
        if (std.mem.eql(u8, &entry.element, &element)) return entry.rgb;
        if (entry.element[0] == '*') rest = entry.rgb;
    }
    return rest orelse elementColor(element);
}

pub fn elementColor(element: [2]u8) Rgb {
    const Entry = struct { []const u8, Rgb };
    const table = [_]Entry{
        .{ "C ", .{ 0x9a, 0x9a, 0x9a } }, .{ "N ", .{ 0x3f, 0x66, 0xd8 } },
        .{ "O ", .{ 0xe0, 0x43, 0x3a } }, .{ "S ", .{ 0xe3, 0xc0, 0x2f } },
        .{ "P ", .{ 0xe8, 0x8a, 0x2e } }, .{ "FE", .{ 0xd0, 0x6a, 0x2a } },
        .{ "ZN", .{ 0x7d, 0x80, 0xb0 } }, .{ "MG", .{ 0x6f, 0xc0, 0x4a } },
        .{ "CA", .{ 0x4f, 0xb0, 0x5a } }, .{ "MN", .{ 0x9c, 0x7a, 0xc7 } },
        .{ "CL", .{ 0x3f, 0xc0, 0x4f } }, .{ "NA", .{ 0xab, 0x5c, 0xf2 } },
        .{ "K ", .{ 0x8f, 0x40, 0xd4 } }, .{ "CU", .{ 0xc8, 0x80, 0x33 } },
        .{ "F ", .{ 0x7f, 0xc8, 0x4f } }, .{ "BR", .{ 0xa6, 0x29, 0x29 } },
        .{ "I ", .{ 0x94, 0x00, 0x94 } }, .{ "H ", .{ 0xf2, 0xf2, 0xf2 } },
        .{ "D ", .{ 0xf2, 0xf2, 0xf2 } }, .{ "B ", .{ 0xf0, 0xb0, 0xa8 } },
        .{ "SE", .{ 0xe8, 0xa0, 0x20 } }, .{ "SI", .{ 0xd8, 0xc0, 0x98 } },
        .{ "CO", .{ 0xe0, 0x80, 0x98 } }, .{ "NI", .{ 0x60, 0xc0, 0x60 } },
    };
    for (table) |entry| {
        if (std.mem.eql(u8, entry[0], &element)) return entry[1];
    }
    return .{ 0xd9, 0x7a, 0xa8 };
}

/// Van der Waals radius in Angstroms (Bondi 1964 for the common elements).
pub fn vdwRadius(element: [2]u8) f32 {
    const Entry = struct { []const u8, f32 };
    const table = [_]Entry{
        .{ "C ", 1.70 }, .{ "N ", 1.55 }, .{ "O ", 1.52 }, .{ "S ", 1.80 },
        .{ "P ", 1.80 }, .{ "F ", 1.47 }, .{ "CL", 1.75 }, .{ "BR", 1.85 },
        .{ "I ", 1.98 }, .{ "SE", 1.90 }, .{ "H ", 1.10 }, .{ "D ", 1.10 },
    };
    for (table) |entry| {
        if (std.mem.eql(u8, entry[0], &element)) return entry[1];
    }
    return 1.6;
}

pub fn isMetalOrHeavy(element: [2]u8) bool {
    for ([_][]const u8{ "C ", "N ", "O ", "F " }) |one| {
        if (std.mem.eql(u8, one, &element)) return false;
    }
    return true;
}

/// The B-factors a picture treats as its lowest and highest: two standard
/// deviations either side of the residues' mean, within what occurs, so
/// that one wild value does not flatten the rest.
pub fn bRange(s: *const structure.Structure) [2]f32 {
    var n: f64 = 0;
    var sum: f64 = 0;
    var squares: f64 = 0;
    var lowest = std.math.inf(f32);
    var highest = -std.math.inf(f32);
    for (s.chains) |c| {
        for (c.residues) |r| {
            n += 1;
            sum += r.b_factor;
            squares += @as(f64, r.b_factor) * r.b_factor;
            lowest = @min(lowest, r.b_factor);
            highest = @max(highest, r.b_factor);
        }
    }
    if (n == 0) return .{ 0, 1 };
    const mean = sum / n;
    const spread: f32 = @floatCast(2 * @sqrt(@max(squares / n - mean * mean, 0)));
    const middle: f32 = @floatCast(mean);
    return .{ @max(lowest, middle - spread), @min(highest, middle + spread) };
}

/// Where `b_factor` lies in `range`, 0 to 1; the middle when the range is
/// empty.
pub fn bLevel(range: [2]f32, b_factor: f32) f32 {
    if (!(range[1] > range[0])) return 0.5;
    return std.math.clamp((b_factor - range[0]) / (range[1] - range[0]), 0, 1);
}

/// Colour choices resolved against one structure.
pub const Scheme = struct {
    by: ColorBy,
    /// Chains take the colour of the structure, or the copy, they are in.
    by_model: bool = false,
    palette: Palette,
    /// The atom whose residue or group is highlighted.
    mark: ?structure.Atom = null,
    chain_colors: []const ChainColor = &.{},
    ring_colors: []const Rgb = &.{},
    copy_colors: []const Rgb = &.{},
    strand_colors: []const Rgb = &.{},
    /// How many strands there are, 1 or more where they have colours.
    strands: u32 = 0,
    chain_ids: structure.ChainIds = .label,
    /// Set by whoever draws, from `Options.paints`.
    painted: Painted = .{},
    ligand_carbon: ?Rgb = null,
    ligand_colors: []const LigandColor = &.{},
    /// What `ligand_colors` name their ligands in.
    model: ?*const structure.Structure = null,
    /// Colours that replace the built-in ones of the elements named.
    element_colors: []const ElementColor = &.{},
    /// Atoms are drawn one by one as sticks or balls: all but carbon keep
    /// the colour of their element.
    by_atom: bool = false,
    /// See `Options.one_color`.
    one_color: ?Rgb = null,
    /// The B-factors that `bfactor` draws blue and red.
    b_low: f32 = 0,
    b_high: f32 = 1,
    /// See `Options.ramp`.
    ramp: []const Rgb = &.{},
    /// See `Options.ramp_range`.
    ramp_range: ?[2]f32 = null,

    /// Whether the colouring is one that `Options.ramp` recolours.
    pub fn ramped(self: Scheme) bool {
        return self.by == .bfactor or self.by == .rainbow;
    }

    /// The colour at `t`, 0 to 1, of the scale of a colouring that is
    /// `ramped`.
    pub fn onRamp(self: Scheme, t: f32) Rgb {
        if (self.ramp.len >= 2) return along(self.ramp, t);
        return if (self.by == .bfactor) bfactor(t) else rainbow(t);
    }

    pub fn setMark(self: *Scheme, s: *const structure.Structure, atom_index: ?u32) void {
        const index = atom_index orelse return;
        if (index < s.atoms.len) self.mark = s.atoms[index];
    }

    fn marksResidue(self: Scheme, c: structure.Chain, seq: i32) bool {
        const m = self.mark orelse return false;
        return !m.hetero and m.chain == c.ordinal and m.seq == seq;
    }

    fn marks(self: Scheme, a: structure.Atom) bool {
        const m = self.mark orelse return false;
        return if (a.hetero) m.hetero and m.group == a.group else !m.hetero and m.chain == a.chain and m.seq == a.seq;
    }

    /// Colour of a ligand's atom: by element, or the highlight colour for
    /// the group that is marked (and for the polymer residue that is,
    /// where a link shows its side chain).
    pub fn ligand(self: Scheme, a: structure.Atom) Rgb {
        return self.inLight(a, self.ligandOwn(a));
    }

    /// `rgb`, the colour of atom `a` or of what is drawn for it, as
    /// `Options.spotlight` leaves it.
    pub fn inLight(self: Scheme, a: structure.Atom, rgb: Rgb) Rgb {
        if (self.painted.lit.groups.len == 0 or self.marks(a)) return rgb;
        return self.painted.lit.faded(rgb, self.painted.lit.group(a.group));
    }

    fn ligandOwn(self: Scheme, a: structure.Atom) Rgb {
        if (self.one_color) |one| return if (self.marks(a)) highlight else self.painted.atom(a) orelse one;
        if (self.ligandColor(a)) |own| return if (self.marks(a)) mix(own, highlight, 0.7) else own;
        // A water is its oxygen alone, so paint colours the whole of it.
        if (structure.isWater(a)) {
            if (self.painted.atom(a)) |chosen| return if (self.marks(a)) mix(chosen, highlight, 0.7) else chosen;
        }
        var base = self.elementOf(a);
        if (std.mem.eql(u8, &a.element, "C ")) {
            if (a.hetero) {
                if (self.ligand_carbon) |chosen| base = chosen;
            }
            // A painted residue drawn as sticks has the colour on its
            // carbon atoms; the others keep telling the elements apart.
            if (self.painted.atom(a)) |chosen| base = chosen;
        }
        return if (self.marks(a)) mix(base, highlight, 0.7) else base;
    }

    /// The one colour asked for the ligand `a` belongs to, if any; a
    /// painted ligand has the paint instead.
    pub fn ligandColor(self: Scheme, a: structure.Atom) ?Rgb {
        if (!a.hetero or self.ligand_colors.len == 0) return null;
        const model = self.model orelse return null;
        const id = model.componentId(a.comp_key);
        for (self.ligand_colors) |one| {
            if (std.ascii.eqlIgnoreCase(one.id, id)) return self.painted.atom(a) orelse one.rgb;
        }
        return null;
    }

    /// Whether `element_colors` give `element` a colour, by name or as `*`.
    fn namesElement(self: Scheme, element: [2]u8) bool {
        for (self.element_colors) |entry| {
            if (entry.element[0] == '*' or std.mem.eql(u8, &entry.element, &element)) return true;
        }
        return false;
    }

    /// Whether `element_colors` name carbon itself: `*`, the elements not
    /// named, leaves a polymer's carbon the colour of its chain.
    fn namesCarbon(self: Scheme) bool {
        for (self.element_colors) |entry| {
            if (std.mem.eql(u8, &entry.element, "C ")) return true;
        }
        return false;
    }

    /// The colour of an atom's element: the built-in one, or the one
    /// `element_colors` gives it, unless the atom's residue is painted,
    /// which is over `element_colors` where they name its element.
    fn elementOf(self: Scheme, a: structure.Atom) Rgb {
        if (self.painted.exactAtom(a)) |chosen| return chosen;
        if (self.painted.atom(a)) |chosen| {
            for (self.element_colors) |entry| {
                if (entry.element[0] == '*' or std.mem.eql(u8, &entry.element, &a.element)) return chosen;
            }
        }
        return elementColorIn(self.element_colors, a.element);
    }

    /// `chosen` is the style that will be drawn, already resolved.
    pub fn init(options: Options, s: *const structure.Structure, chosen: Style) Scheme {
        const by_atom = chosen == .sticks or chosen == .balls;
        var resolved: ColorBy = options.color;
        if (resolved == .auto) {
            // Flat shapes are one colour a body.
            resolved = if (options.look == .silhouette or options.look == .cutout) .chain else if (by_atom) .element else if (chosen == .putty) .bfactor else if (s.models.len > 1) .model else if (s.chains.len > 1) .chain else .rainbow;
        }
        if (resolved == .element and !chosen.atomic()) resolved = .chain;
        var scheme: Scheme = .{
            .by = resolved,
            .by_model = resolved == .model or (s.models.len > 1 and (options.color == .auto or options.color == .element)),
            .palette = options.palette,
            .chain_colors = options.chain_colors,
            .ring_colors = options.ring_colors,
            .copy_colors = options.copy_colors,
            .strand_colors = options.strand_colors,
            .strands = options.strandCount(),
            .chain_ids = options.chain_ids,
            .ligand_carbon = options.ligand_carbon,
            .ligand_colors = options.ligand_colors,
            .model = s,
            .element_colors = options.element_colors,
            .by_atom = by_atom,
            .one_color = options.one_color,
            .ramp = options.ramp,
            .ramp_range = options.ramp_range,
        };
        if (resolved == .bfactor) {
            const range = options.ramp_range orelse bRange(s);
            scheme.b_low = range[0];
            scheme.b_high = range[1];
        }
        return scheme;
    }

    /// Whether residues of one chain differ in colour.
    pub fn perResidue(self: Scheme) bool {
        return self.by.perResidue() or self.painted.chains.len > 0 or self.painted.lit.chains.len > 0;
    }

    /// The colour chosen for this chain by itself, if one was (for its copy
    /// of an assembly alone, `A#2`, before every copy, `A`), else its
    /// colour by its place in a ring (`ring_colors`), else by its strand of
    /// a helix (`strand_colors`), else by its copy
    /// (`copy_colors`), else the one chosen for `*`, every chain not named.
    fn given(self: Scheme, c: structure.Chain) ?Rgb {
        const copy = if (self.model) |model| model.copyOf(c.ordinal) else 1;
        var rest: ?Rgb = null;
        var best: ?Rgb = null;
        var closest: Match = .none;
        for (self.chain_colors) |one| {
            const how = chainMatch(one.asym, c.id(self.chain_ids), copy);
            if (how.over(closest)) {
                best = one.rgb;
                closest = how;
            }
            if (std.mem.eql(u8, one.asym, "*")) rest = one.rgb;
        }
        if (best == null and self.ring_colors.len > 0) {
            if (self.model) |model| {
                if (c.ordinal < model.ring_rank.len and model.ring_rank[c.ordinal] != structure.no_rank)
                    return self.ring_colors[model.ring_rank[c.ordinal] % self.ring_colors.len];
            }
        }
        if (best == null and self.strand_colors.len > 0) {
            if (self.model) |model| {
                if (model.lattice) |*lattice| {
                    if (lattice.strand(c.ordinal, self.strands)) |strand| return self.strand_colors[strand % self.strand_colors.len];
                }
            }
        }
        if (best == null and self.copy_colors.len > 0) return self.copy_colors[(copy - 1) % self.copy_colors.len];
        return best orelse rest;
    }

    pub fn chain(self: Scheme, c: structure.Chain, chain_index: usize) Rgb {
        if (self.given(c)) |rgb| return rgb;
        if (self.by_model) {
            if (self.model) |model| return paletteColor(self.palette, model.copyOf(c.ordinal) - 1);
        }
        return paletteColor(self.palette, if (self.by == .entity) c.entity else chain_index);
    }

    /// Colour of residue `index` of chain `c`, the `chain_index`-th chain.
    pub fn residue(self: Scheme, c: structure.Chain, chain_index: usize, index: usize) Rgb {
        if (self.marksResidue(c, c.residues[index].seq)) return highlight;
        const own = self.residueOwn(c, chain_index, index);
        if (self.painted.lit.chains.len == 0) return own;
        return self.painted.lit.faded(own, self.painted.lit.residue(chain_index, index));
    }

    fn residueOwn(self: Scheme, c: structure.Chain, chain_index: usize, index: usize) Rgb {
        if (self.painted.residue(chain_index, index)) |rgb| return rgb;
        return self.unpainted(c, chain_index, index);
    }

    /// The colour of residue `index` of chain `c` where atom `a` of it is:
    /// the residue's, or where the paint is laid atom by atom on it
    /// (`Painted.split`), the atom's paint or else the residue's colour
    /// without paint.
    pub fn residueAt(self: Scheme, a: structure.Atom, c: structure.Chain, chain_index: usize, index: usize) Rgb {
        if (self.marksResidue(c, c.residues[index].seq)) return highlight;
        return self.inLight(a, self.residueAtOwn(a, c, chain_index, index));
    }

    fn residueAtOwn(self: Scheme, a: structure.Atom, c: structure.Chain, chain_index: usize, index: usize) Rgb {
        if (!self.painted.isSplit(a.group)) return self.residueOwn(c, chain_index, index);
        return self.painted.atom(a) orelse self.unpainted(c, chain_index, index);
    }

    /// The colour of residue `index` of chain `c` without paint.
    fn unpainted(self: Scheme, c: structure.Chain, chain_index: usize, index: usize) Rgb {
        const r = c.residues[index];
        if (self.one_color) |one| return one;
        // A colour chosen for the chain is over every colouring.
        if (self.given(c)) |rgb| return rgb;
        return switch (self.by) {
            .auto, .chain, .entity, .element, .model => self.chain(c, chain_index),
            .ss => ssColor(r.ss, r.kind),
            .rainbow => self.onRamp(if (self.ramp_range) |range|
                bLevel(range, @floatFromInt(r.number))
            else if (c.residues.len > 1)
                @as(f32, @floatFromInt(index)) / @as(f32, @floatFromInt(c.residues.len - 1))
            else
                0.5),
            .plddt => plddt(r.b_factor),
            .bfactor => self.onRamp(bLevel(.{ self.b_low, self.b_high }, r.b_factor)),
            .hydrophobicity => hydrophobicityColor(r.comp_key),
            .residue => residueColor(r.comp_key),
        };
    }

    /// Colour of an atom drawn by itself. As a sphere of a space-filling
    /// picture it has the colour of its residue (`residue_index` in its
    /// chain, when known) or else of its chain, with carbon a little
    /// lighter than the rest so that the surface has texture without a
    /// second hue, and hetero atoms take a contrasting set. As a stick or
    /// a ball, and in any style when colouring by element, only carbon has
    /// that colour and every other atom the colour of its element.
    pub fn atom(self: Scheme, a: structure.Atom, s: *const structure.Structure, chain_index: ?usize, residue_index: ?usize) Rgb {
        if (self.marks(a)) return highlight;
        return self.inLight(a, self.atomOwn(a, s, chain_index, residue_index));
    }

    fn atomOwn(self: Scheme, a: structure.Atom, s: *const structure.Structure, chain_index: ?usize, residue_index: ?usize) Rgb {
        if (self.one_color) |one| return self.painted.atom(a) orelse one;
        const by_element = self.by_atom or self.by == .element;
        if (a.hetero or chain_index == null) {
            if (by_element) return self.ligandOwn(a);
            if (self.ligandColor(a)) |own| return own;
            // A water is the colour of oxygen, and an element given a
            // colour of its own has it, as they have in every style; paint
            // is over both on a water.
            if (structure.isWater(a)) return self.painted.atom(a) orelse self.elementOf(a);
            if (self.namesElement(a.element)) return self.elementOf(a);
            const base: Rgb = self.painted.atom(a) orelse .{ 0xe8, 0x4a, 0x4a };
            if (std.mem.eql(u8, &a.element, "C ")) return mix(base, .{ 255, 255, 255 }, 0.25);
            if (isMetalOrHeavy(a.element)) return self.elementOf(a);
            return base;
        }
        const carbon = std.mem.eql(u8, &a.element, "C ");
        if (by_element and !carbon) return self.elementOf(a);
        const c = s.chains[chain_index.?];
        // Carbon asked for by name has that colour where atoms are coloured
        // by element, but on a chain that was given a colour of its own.
        if (carbon and self.by == .element and self.namesCarbon() and self.given(c) == null) return self.elementOf(a);
        const base = self.painted.atom(a) orelse
            if (residue_index) |r| self.residueAtOwn(a, c, chain_index.?, r) else self.chain(c, chain_index.?);
        if (by_element) return base;
        if (carbon) return mix(base, .{ 255, 255, 255 }, 0.22);
        return mix(base, .{ 0, 0, 0 }, 0.06);
    }
};

/// Colour of an atom of a chemical component: by element, with carbon in
/// `ligand_carbon` when that is given, else in the palette's first colour
/// when a colour mode other than `auto` asks. `element_colors` come first.
pub fn compoundColor(element: [2]u8, options: Options) Rgb {
    const carbon = std.mem.eql(u8, &element, "C ");
    var named = false;
    for (options.element_colors) |entry| {
        if (std.mem.eql(u8, &entry.element, &element)) named = true;
        // Carbon has colours of its own to fall back on, so `*` reaches
        // it only when nothing more specific was asked for it.
        if (entry.element[0] == '*' and !(carbon and options.ligand_carbon != null)) named = true;
    }
    if (named) return elementColorIn(options.element_colors, element);
    if (carbon) {
        if (options.ligand_carbon) |chosen| return chosen;
        return if (options.color == .auto) .{ 0x8e, 0x94, 0x9c } else paletteColor(options.palette, 0);
    }
    return elementColor(element);
}

test "a component's colours can be chosen by element" {
    const carbon: [2]u8 = "C ".*;
    const oxygen: [2]u8 = "O ".*;
    const pink: Rgb = .{ 0xff, 0x66, 0xaa };
    const teal: Rgb = .{ 0x10, 0x90, 0x90 };
    try std.testing.expectEqual(pink, compoundColor(carbon, .{ .ligand_carbon = pink }));
    try std.testing.expectEqual(elementColor(oxygen), compoundColor(oxygen, .{ .ligand_carbon = pink }));
    const all = [_]ElementColor{ElementColor.parse("*", teal).?};
    try std.testing.expectEqual(teal, compoundColor(carbon, .{ .element_colors = &all }));
    try std.testing.expectEqual(teal, compoundColor(oxygen, .{ .element_colors = &all }));
    try std.testing.expectEqual(pink, compoundColor(carbon, .{ .element_colors = &all, .ligand_carbon = pink }));
    const some = [_]ElementColor{ ElementColor.parse("o", pink).?, ElementColor.parse("Fe", teal).? };
    try std.testing.expectEqual(pink, compoundColor(oxygen, .{ .element_colors = &some }));
    try std.testing.expectEqual(teal, elementColorIn(&some, "FE".*));
    try std.testing.expectEqual(elementColor("N ".*), elementColorIn(&some, "N ".*));
    try std.testing.expect(ElementColor.parse("Xyz", pink) == null);
    try std.testing.expect(ElementColor.parse("*C", pink) == null);
}

test "a chain colour for * is every chain's that has none of its own" {
    const red: Rgb = .{ 255, 0, 0 };
    const grey: Rgb = .{ 90, 90, 90 };
    const chosen = [_]ChainColor{ .{ .asym = "*", .rgb = grey }, .{ .asym = "B", .rgb = red } };
    const scheme: Scheme = .{ .by = .chain, .palette = .default, .chain_colors = &chosen };
    const a: structure.Chain = .{ .asym = "A", .entity = 0, .ordinal = 0, .residues = &.{} };
    const b: structure.Chain = .{ .asym = "B", .entity = 0, .ordinal = 1, .residues = &.{} };
    try std.testing.expectEqual(grey, scheme.chain(a, 0));
    try std.testing.expectEqual(red, scheme.chain(b, 1));
}

test "carbon asked for by name takes its colour on a chain coloured by element" {
    const gpa = std.testing.allocator;
    var model = try structure.read(gpa,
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
        \\C CA ALA A 1 0.0 0.0 0.0
        \\
    , .{});
    defer model.deinit();
    const pink: Rgb = .{ 0xff, 0x5f, 0xa2 };
    const red: Rgb = .{ 0xff, 0, 0 };
    const carbon = model.atoms[0];
    const named = [_]ElementColor{ElementColor.parse("C", pink).?};
    const rest = [_]ElementColor{ElementColor.parse("*", pink).?};
    const chains = [_]ChainColor{.{ .asym = "A", .rgb = red }};
    const colorOf = struct {
        fn f(s: *const structure.Structure, a: structure.Atom, options: Options, drawn: Style) Rgb {
            return Scheme.init(options, s, drawn).atom(a, s, 0, 0);
        }
    }.f;
    try std.testing.expectEqual(pink, colorOf(&model, carbon, .{ .element_colors = &named }, .sticks));
    try std.testing.expectEqual(pink, colorOf(&model, carbon, .{ .element_colors = &named, .color = .element }, .atoms));
    // `*` leaves it, and a colour of the chain's own or another colouring
    // is over it.
    try std.testing.expect(!std.mem.eql(u8, &pink, &colorOf(&model, carbon, .{ .element_colors = &rest }, .sticks)));
    try std.testing.expectEqual(red, colorOf(&model, carbon, .{ .element_colors = &named, .chain_colors = &chains }, .sticks));
    try std.testing.expect(!std.mem.eql(u8, &pink, &colorOf(&model, carbon, .{ .element_colors = &named, .color = .ss }, .sticks)));
}

test "a ligand coloured by its component id is one colour, whatever its elements" {
    const gpa = std.testing.allocator;
    var model = try structure.read(gpa,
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
        \\C CA ALA A 1 0.0 0.0 0.0
        \\C C1 HEM B . 3.0 4.0 1.0
        \\FE FE HEM B . 3.0 5.0 1.0
        \\C C1 SO4 C . 6.0 4.0 1.0
        \\
    , .{});
    defer model.deinit();
    const green: Rgb = .{ 0x30, 0xff, 0x80 };
    const chosen = [_]LigandColor{.{ .id = "hem", .rgb = green }};
    const scheme = Scheme.init(.{ .ligand_colors = &chosen, .ligand_carbon = .{ 1, 2, 3 } }, &model, .sticks);
    for (model.atoms) |atom| {
        if (!atom.hetero) continue;
        const own = std.mem.eql(u8, model.componentId(atom.comp_key), "HEM");
        try std.testing.expectEqual(own, std.mem.eql(u8, &scheme.ligand(atom), &green));
    }
}

test "a painted ligand takes the paint over the element colours asked for" {
    const red: Rgb = .{ 0xd1, 0x2a, 0x1f };
    const black: Rgb = .{ 0x1d, 0x1d, 0x1d };
    const all = [_]ElementColor{ElementColor.parse("*", black).?};
    const painted = [_]?Rgb{ null, red };
    var oxygen = std.mem.zeroes(structure.Atom);
    oxygen.element = "O ".*;
    oxygen.hetero = true;
    oxygen.group = 1;
    var scheme: Scheme = .{ .by = .element, .palette = .default, .element_colors = &all, .painted = .{ .groups = &painted } };
    try std.testing.expectEqual(red, scheme.ligand(oxygen));
    // Another ligand keeps the colour asked for, and without one asked for
    // a painted ligand's oxygen keeps its own.
    oxygen.group = 0;
    try std.testing.expectEqual(black, scheme.ligand(oxygen));
    oxygen.group = 1;
    scheme.element_colors = &.{};
    try std.testing.expectEqual(elementColor("O ".*), scheme.ligand(oxygen));
}

test "in a space-filling picture a water and an element asked for take their element's colour" {
    const green: Rgb = .{ 0, 0xff, 0 };
    const named = [_]ElementColor{ElementColor.parse("O", green).?};
    var water = std.mem.zeroes(structure.Atom);
    water.element = "O ".*;
    water.hetero = true;
    water.comp_key = structure.nameKey("HOH");
    var scheme: Scheme = .{ .by = .chain, .palette = .default };
    try std.testing.expectEqual(elementColor("O ".*), scheme.atom(water, undefined, null, null));
    scheme.element_colors = &named;
    try std.testing.expectEqual(green, scheme.atom(water, undefined, null, null));
    var sulfate = water;
    sulfate.comp_key = structure.nameKey("SO4");
    try std.testing.expectEqual(green, scheme.atom(sulfate, undefined, null, null));
}

test "a painted water takes the paint, with or without an oxygen colour asked for" {
    const green: Rgb = .{ 0, 0xff, 0 };
    const blue: Rgb = .{ 0, 0, 0xff };
    const named = [_]ElementColor{ElementColor.parse("O", blue).?};
    const painted = [_]?Rgb{ null, green };
    var water = std.mem.zeroes(structure.Atom);
    water.element = "O ".*;
    water.hetero = true;
    water.group = 1;
    water.comp_key = structure.nameKey("HOH");
    for ([_]ColorBy{ .chain, .element }) |by| {
        var scheme: Scheme = .{ .by = by, .palette = .default, .painted = .{ .groups = &painted } };
        try std.testing.expectEqual(green, scheme.ligand(water));
        try std.testing.expectEqual(green, scheme.atom(water, undefined, null, null));
        scheme.element_colors = &named;
        try std.testing.expectEqual(green, scheme.ligand(water));
        try std.testing.expectEqual(green, scheme.atom(water, undefined, null, null));
    }
}

/// Radius of an atom's ball in a ball-and-stick drawing.
pub fn ballRadius(element: [2]u8) f32 {
    if (std.mem.eql(u8, &element, "H ") or std.mem.eql(u8, &element, "D ")) return 0.22;
    return 0.36 + 0.22 * (vdwRadius(element) - 1.5);
}

/// Parses `#rgb` or `#rrggbb`.
pub fn parseColor(text: []const u8) ?Rgb {
    if (text.len == 0 or text[0] != '#') return null;
    const digits = text[1..];
    var out: Rgb = undefined;
    if (digits.len == 3) {
        for (0..3) |k| {
            const v = std.fmt.charToDigit(digits[k], 16) catch return null;
            out[k] = v * 17;
        }
        return out;
    }
    if (digits.len == 6) {
        for (0..3) |k| out[k] = std.fmt.parseInt(u8, digits[2 * k ..][0..2], 16) catch return null;
        return out;
    }
    return null;
}

test "parseColor" {
    try std.testing.expectEqual(Rgb{ 255, 255, 255 }, parseColor("#fff").?);
    try std.testing.expectEqual(Rgb{ 0x12, 0xab, 0xef }, parseColor("#12ABef").?);
    try std.testing.expect(parseColor("white") == null);
}

test "a scale of one's own is laid between the ends given" {
    const gpa = std.testing.allocator;
    var s = try structure.read(gpa,
        \\data_T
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
        \\_atom_site.B_iso_or_equiv
        \\C CA ALA A 1 101 0.0 0 0 10
        \\C CA ALA A 2 102 3.8 0 0 20
        \\C CA ALA A 3 105 7.6 0 0 90
        \\
    , .{});
    defer s.deinit();
    const c = s.chains[0];
    const ends = [_]Rgb{ .{ 0, 0, 0 }, .{ 200, 0, 0 }, .{ 200, 200, 0 } };
    // The B-factors, with their own spread and with the ends given.
    var scheme: Scheme = .init(.{ .color = .bfactor, .ramp = &ends }, &s, .cartoon);
    try std.testing.expect(scheme.ramped());
    try std.testing.expectEqual(ends[0], scheme.residue(c, 0, 0));
    try std.testing.expectEqual(ends[2], scheme.residue(c, 0, 2));
    scheme = .init(.{ .color = .bfactor, .ramp = &ends, .ramp_range = .{ 15, 25 } }, &s, .cartoon);
    try std.testing.expectEqual(ends[0], scheme.residue(c, 0, 0));
    try std.testing.expectEqual(ends[1], scheme.residue(c, 0, 1));
    try std.testing.expectEqual(ends[2], scheme.residue(c, 0, 2));
    // The usual colours take the ends too.
    scheme = .init(.{ .color = .bfactor, .ramp_range = .{ 15, 25 } }, &s, .cartoon);
    try std.testing.expectEqual(bfactor(0.5), scheme.residue(c, 0, 1));
    // A rainbow goes by the place in the chain, or by the residue's number.
    scheme = .init(.{ .color = .rainbow, .ramp = &ends }, &s, .cartoon);
    try std.testing.expectEqual(ends[1], scheme.residue(c, 0, 1));
    scheme = .init(.{ .color = .rainbow, .ramp = &ends, .ramp_range = .{ 102, 108 } }, &s, .cartoon);
    try std.testing.expectEqual(ends[0], scheme.residue(c, 0, 1));
    try std.testing.expectEqual(ends[1], scheme.residue(c, 0, 2));
    // Nothing else is on a scale.
    scheme = .init(.{ .color = .chain, .ramp = &ends }, &s, .cartoon);
    try std.testing.expect(!scheme.ramped());
    try std.testing.expectEqual(paletteColor(.default, 0), scheme.residue(c, 0, 1));
}

test "rainbow runs blue to red" {
    try std.testing.expectEqual(rainbow_stops[0], rainbow(0));
    try std.testing.expectEqual(rainbow_stops[rainbow_stops.len - 1], rainbow(1));
}
