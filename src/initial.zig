//! What a viewer page opens with: the options it was written with, as the
//! page reads them (`INITIAL` in `viewer/viewer.html`).

const std = @import("std");
const style = @import("zdepict").style;
const annotate = @import("zdepict").annotate;
const models = @import("zdepict").models;
const bend = @import("zdepict").bend;
const coat = @import("zdepict").coat;

pub const Initial = struct {
    /// Name shown for the embedded file.
    name: []const u8 = "",
    /// What the viewer asks for to have the embedded file again, where it
    /// has a way: `smiles:CCO`.
    id: []const u8 = "",
    /// Names of the files embedded after the first, drawn together with it
    /// (`--with`), and whether they are laid over it (`--align`).
    with: []const []const u8 = &.{},
    superpose: bool = false,
    /// `--bend`: the structure and the path as it was written.
    bends: []const bend.Bend = &.{},
    /// `--turn` and `--move`.
    turns: []const models.Step = &.{},
    moves: []const models.Step = &.{},
    /// Bonds of their components the page's own table lacks
    /// (`dictionary.write`).
    orders: []const u8 = "",
    style: []const u8 = "",
    look: []const u8 = "",
    color: []const u8 = "",
    palette: []const u8 = "",
    ligands: []const u8 = "",
    links: []const u8 = "",
    helix: []const u8 = "",
    nucleic: []const u8 = "",
    chain_ids: []const u8 = "",
    /// A; 0 for no pocket.
    pocket: f32 = 0,
    sticks: []const u8 = "",
    /// What keeps its colours while the rest fades, or empty; how far the
    /// light reaches past it, in Angstroms, and how far the rest fades.
    spotlight: []const u8 = "",
    spotlight_reach: f32 = 8,
    spotlight_dim: f32 = 1,
    /// The look's own when `null`.
    outline: ?f32 = null,
    fog: f32 = 0.30,
    shade: f32 = 1,
    tint: f32 = 0.45,
    detail: f32 = 1,
    contrast: f32 = 1,
    gloss: f32 = 1,
    /// Where the light comes from: right, up and toward the reader; `null`
    /// for the usual one.
    light: ?[3]f32 = null,
    /// 0xRRGGBB.
    light_color: ?u32 = null,
    /// 0xRRGGBB.
    shade_color: ?u32 = null,
    /// `null` for no second light.
    second_light: ?[3]f32 = null,
    /// 0xRRGGBB.
    second_light_color: ?u32 = null,
    second_light_strength: f32 = 0.6,
    fill: f32 = 1,
    /// Opacity of the surface; opaque when `null`.
    see_through: ?f32 = null,
    /// A style's name, or empty.
    within: []const u8 = "",
    ligands_over: bool = false,
    /// 0xRRGGBB.
    glass: ?u32 = null,
    /// With `see_through`: how far the glass is shaded, 0 to 1.
    glass_shade: f32 = 1,
    /// With `see_through`: how far the glass clears face-on and brightens
    /// edge-on, 0 to 1.
    glass_rim: f32 = 0,
    /// 0xRRGGBB: the colour of the glass's outline.
    glass_ink: ?u32 = null,
    /// 0xRRGGBB: the colour the glass turns to at its edge.
    glass_rim_color: ?u32 = null,
    /// Stand the longest extent up the picture.
    upright: bool = false,
    /// Draw the water.
    waters: bool = false,
    /// How smooth the surface is, 0.5 to 6.
    surface_smooth: f32 = 1,
    /// With `see_through`: a selection drawn over the glass, or empty.
    over: []const u8 = "",
    /// 0xRRGGBB: one colour for what `over` draws.
    over_color: ?u32 = null,
    /// The style of what `over` draws.
    over_style: style.Style = .sticks,
    /// Multiplies the radius of what `over` draws.
    over_scale: f32 = 1,
    /// With `see_through`: chains whose surface stays opaque.
    solid: []const []const u8 = &.{},
    paints: []const style.Paint = &.{},
    /// Residues drawn in a style of their own (`--style-where`).
    style_where: []const style.StyleWhere = &.{},
    /// Frames per second of an embedded trajectory.
    fps: f32 = 20,
    assembly: []const u8 = "",
    component: []const u8 = "",
    chain_colors: []const style.ChainColor = &.{},
    chain_styles: []const style.ChainStyle = &.{},
    /// 0xRRGGBB.
    ligand_carbon: ?u32 = null,
    ligand_colors: []const style.LigandColor = &.{},
    ligand_scale: f32 = 1,
    /// Multiplies the radius of the backbone style's tube.
    backbone_scale: f32 = 1,
    /// Multiplies the thickness of nucleic acid in a cartoon.
    nucleic_scale: f32 = 1,
    /// Multiplies the size of the comic look's dots.
    dots: f32 = 1,
    /// 0xRRGGBB: the colour of the comic look's dots.
    dots_color: ?u32 = null,
    /// 0xRRGGBB: the colour of the hatch look's lines.
    hatch_color: ?u32 = null,
    /// Look down an axis of this order; 0 for the usual view.
    along: u32 = 0,
    /// With `waters`: keep only those this near the polymer, in
    /// Angstroms; 0 keeps them all.
    waters_within: f32 = 0,
    /// With `waters`: keep only the buried ones.
    waters_buried: bool = false,
    /// Residues left out, or brought back (`--hide`, `--show`).
    hide: []const style.Hide = &.{},
    /// Multiplies the radius of the waters' balls; 0 for the ligands'.
    water_scale: f32 = 0,
    /// The alternate location drawn, or empty for the first.
    altloc: []const u8 = "",
    /// With `waters`: the selection of the waters kept, or empty for all.
    waters_where: []const u8 = "",
    /// The selection whose centre is put at the middle, or empty.
    center_on: []const u8 = "",
    /// The order of the axis stood up the picture; 0 for none.
    upright_axis: u32 = 0,
    /// `--upright-end`: "thin", "thick", or empty where it is not given.
    upright_end: []const u8 = "",
    /// `--ss`: "auto", "file" or "compute".
    ss: []const u8 = "auto",
    /// `--component-coords`: "ideal" or "model".
    component_coords: []const u8 = "ideal",
    /// The turn of the view, row by row (`--rotate`), as the page keeps it.
    turn: [9]f32 = .{ 1, 0, 0, 0, 1, 0, 0, 0, 1 },
    /// `--zoom` and `--pan`.
    zoom: f32 = 1,
    pan: [2]f32 = .{ 0, 0 },
    /// The drop shadow (`--no-shadow` turns it off).
    shadow: bool = true,
    /// The colours of the chains of a ring in turn.
    ring_colors: Colors = .{},
    /// The colours of the copies of an assembly in turn.
    copy_colors: Colors = .{},
    /// The colours of the strands of a helix, and how many there are, 0 for
    /// as many as colours.
    strand_colors: Colors = .{},
    strands: u32 = 0,
    /// The colours of the scale of `bfactor` and `rainbow`, and what its
    /// ends stand for.
    ramp: Colors = .{},
    ramp_range: ?[2]f32 = null,
    /// The comic look in two tones.
    dots_pure: bool = false,
    rime: bool = false,
    /// A mirror image (`--mirror`).
    mirror: bool = false,
    /// The hatch look's lines laid by the light.
    hatch_invert: bool = false,
    /// The angle of the hatch look's first lines, in degrees.
    hatch_angle: f32 = 45,
    /// That angle on chains of their own.
    hatch_angles: []const style.HatchAngle = &.{},
    /// `--pixel-columns`, 0 for the look's own number, `--pixel-aspect` and
    /// `--pixel-colors`.
    pixel_columns: u32 = 0,
    pixel_aspect: f32 = 1,
    pixel_colors: Colors = .{},
    metal: coat.Metal = .gold,
    /// 0xRRGGBB: `--snow`.
    snow: ?u32 = null,
    /// `--levels`; 0 for the look's own.
    levels: u32 = 0,
    /// 0xRRGGBB: the paper the hatch look prints on.
    hatch_paper: ?u32 = null,
    /// 0xRRGGBB: the ink of every look's outline.
    outline_color: ?u32 = null,
    /// 0xRRGGBB: the colour behind the molecule; the look's own, or none,
    /// when `null`.
    background: ?u32 = null,
    /// `--label`, each as its selection, its text (`null` for the name of
    /// what it names) and its offset (`null` to be placed).
    labels: []const annotate.Label = &.{},
    /// `--label-size`; `null` for the size that fits the picture.
    label_size: ?f32 = null,
    /// 0xRRGGBB: `--label-color`.
    label_color: ?u32 = null,
    /// `--legend`: a corner's name, or `[x, y]`.
    legend: ?annotate.Place = null,
    /// `--scale-bar`: Angstroms, 0 for a round length.
    scale_bar: ?f32 = null,
    /// `--scale-bar-at`: a corner's name, or `[x, y]`.
    scale_bar_at: ?annotate.Place = null,
    /// Where `zdepict mcp` takes what the page has to say, as the path of a
    /// server on this computer; empty in every other page.
    assistant: []const u8 = "",
};

/// A list of colours, written for the viewer as 0xRRGGBB numbers.
pub const Colors = struct {
    list: []const style.Rgb = &.{},

    pub fn jsonStringify(self: Colors, json: anytype) !void {
        try json.beginArray();
        for (self.list) |rgb| try json.write(style.pack(rgb));
        try json.endArray();
    }
};
