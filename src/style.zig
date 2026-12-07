//! What a picture can look like: the choices a caller makes and the colours
//! that follow from them.

const std = @import("std");
const structure = @import("structure.zig");

pub const Rgb = [3]u8;

/// What is drawn.
pub const Style = enum {
    /// `cartoon` for ordinary structures, something coarser for huge ones;
    /// each output format decides where that line is.
    auto,
    /// Ribbons for helices and strands, tubes for the rest.
    cartoon,
    /// One sphere per heavy atom at its van der Waals radius.
    atoms,
    /// One sphere per residue.
    residues,
};

/// How it is lit and inked. Only the raster painter has looks.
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
    /// An engraving: tone built from crossed lines on cream paper.
    hatch,
    /// White line on drafting blue, over a grid.
    blueprint,
    /// Coloured chalk on a blackboard.
    chalk,
    /// Glowing outlines on black.
    neon,
};

pub const ColorBy = enum {
    /// `chain` when there are several polymer chains, `rainbow` for one.
    auto,
    chain,
    /// Chains of the same entity share a colour.
    entity,
    ss,
    /// Blue at the first residue of a chain to red at its last.
    rainbow,
    /// AlphaFold's confidence bands, read from the B-factor column.
    plddt,
};

pub const Palette = enum { default, pastel, vivid, earth };

pub const Ligands = enum { auto, sticks, spheres, none };

/// Everything a caller chooses about the drawing itself, as opposed to the
/// file it is written to.
pub const Options = struct {
    style: Style = .auto,
    look: Look = .auto,
    color: ColorBy = .auto,
    palette: Palette = .default,
    ligands: Ligands = .auto,
    /// Which bonds between residues are drawn with the ligands.
    links: @import("bonds.zig").Links = .all,
    /// How many times coil residues are averaged with their neighbours.
    /// 0 keeps loops through their CA atoms; more makes them flow.
    loop_smoothing: u8 = 1,
    /// An atom (index into the structure's atoms) whose residue or hetero
    /// group is picked out in the highlight colour.
    mark: ?u32 = null,
};

pub const highlight: Rgb = .{ 0xff, 0xd2, 0x1f };

pub const ink: Rgb = .{ 0x22, 0x22, 0x28 };

const palettes = struct {
    const default = [_]Rgb{
        .{ 0x4c, 0x8e, 0xc9 }, .{ 0xe8, 0x8a, 0x3c }, .{ 0x5d, 0xae, 0x6b }, .{ 0xd4, 0x5d, 0x79 },
        .{ 0x8e, 0x7c, 0xc3 }, .{ 0xc9, 0xa2, 0x3a }, .{ 0x45, 0xa9, 0xa5 }, .{ 0xb0, 0x6a, 0x4a },
        .{ 0x7f, 0x9b, 0x3c }, .{ 0xc8, 0x6f, 0xb5 }, .{ 0x6c, 0x7f, 0x93 }, .{ 0xd9, 0x6c, 0x4f },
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
};

pub fn paletteColor(palette: Palette, index: usize) Rgb {
    const colors: []const Rgb = switch (palette) {
        .default => &palettes.default,
        .pastel => &palettes.pastel,
        .vivid => &palettes.vivid,
        .earth => &palettes.earth,
    };
    const base = colors[index % colors.len];
    // Past one lap of the palette, alternate lighter and darker versions so
    // that a 60-chain assembly is not twelve colours repeated five times.
    const lap = index / colors.len;
    if (lap == 0) return base;
    return if (lap % 2 == 1) mix(base, .{ 255, 255, 255 }, 0.28) else mix(base, .{ 0, 0, 0 }, 0.22);
}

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
    const x = std.math.clamp(t, 0, 1) * @as(f32, rainbow_stops.len - 1);
    const i: usize = @min(@as(usize, @intFromFloat(x)), rainbow_stops.len - 2);
    return mix(rainbow_stops[i], rainbow_stops[i + 1], x - @as(f32, @floatFromInt(i)));
}

pub fn plddt(value: f32) Rgb {
    if (value > 90) return .{ 0x00, 0x53, 0xd6 };
    if (value > 70) return .{ 0x65, 0xcb, 0xf3 };
    if (value > 50) return .{ 0xff, 0xdb, 0x13 };
    return .{ 0xff, 0x7d, 0x45 };
}

pub fn ssColor(ss: structure.SecondaryStructure, kind: structure.ResidueKind) Rgb {
    if (kind == .nucleic) return .{ 0x8e, 0x7c, 0xc3 };
    return switch (ss) {
        .helix => .{ 0xd4, 0x5d, 0x79 },
        .strand => .{ 0xe2, 0xb0, 0x3c },
        .coil => .{ 0xa9, 0xb1, 0xba },
    };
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
    for ([_][]const u8{ "C ", "N ", "O ", "F " }) |light| {
        if (std.mem.eql(u8, light, &element)) return false;
    }
    return true;
}

/// Colour choices resolved against one structure.
pub const Scheme = struct {
    by: ColorBy,
    palette: Palette,
    /// The atom whose residue or group is highlighted.
    mark: ?structure.Atom = null,

    pub fn setMark(self: *Scheme, s: *const structure.Structure, atom_index: ?u32) void {
        const index = atom_index orelse return;
        if (index < s.atoms.len) self.mark = s.atoms[index];
    }

    fn marksResidue(self: Scheme, c: structure.Chain, seq: i32) bool {
        const m = self.mark orelse return false;
        return !m.hetero and m.chain == c.ordinal and m.seq == seq;
    }

    /// Colour of a ligand's atom: by element, or the highlight colour for
    /// the group that is marked (and for the polymer residue that is,
    /// where a link shows its side chain).
    pub fn ligand(self: Scheme, a: structure.Atom) Rgb {
        const base = elementColor(a.element);
        const m = self.mark orelse return base;
        const marked = if (a.hetero) m.hetero and m.group == a.group else !m.hetero and m.chain == a.chain and m.seq == a.seq;
        return if (marked) mix(base, highlight, 0.7) else base;
    }

    pub fn init(by: ColorBy, palette: Palette, s: *const structure.Structure) Scheme {
        const resolved: ColorBy = if (by == .auto) (if (s.chains.len > 1) .chain else .rainbow) else by;
        return .{ .by = resolved, .palette = palette };
    }

    pub fn chain(self: Scheme, c: structure.Chain, chain_index: usize) Rgb {
        return paletteColor(self.palette, if (self.by == .entity) c.entity else chain_index);
    }

    /// Colour of residue `index` of chain `c`, the `chain_index`-th chain.
    pub fn residue(self: Scheme, c: structure.Chain, chain_index: usize, index: usize) Rgb {
        const r = c.residues[index];
        if (self.marksResidue(c, r.seq)) return highlight;
        return switch (self.by) {
            .auto, .chain, .entity => self.chain(c, chain_index),
            .ss => ssColor(r.ss, r.kind),
            .rainbow => rainbow(if (c.residues.len > 1)
                @as(f32, @floatFromInt(index)) / @as(f32, @floatFromInt(c.residues.len - 1))
            else
                0.5),
            .plddt => plddt(r.b_factor),
        };
    }

    /// Colour of an atom in a space-filling picture: the colour of its
    /// residue (`residue_index` in its chain, when known) or else of its
    /// chain, with carbon a little lighter than the rest so that the
    /// surface has texture without a second hue. Hetero atoms take a
    /// contrasting set.
    pub fn atom(self: Scheme, a: structure.Atom, s: *const structure.Structure, chain_index: ?usize, residue_index: ?usize) Rgb {
        if (self.mark) |m| {
            const marked = if (a.hetero) m.hetero and m.group == a.group else !m.hetero and m.chain == a.chain and m.seq == a.seq;
            if (marked) return highlight;
        }
        if (a.hetero or chain_index == null) {
            const base: Rgb = .{ 0xe8, 0x4a, 0x4a };
            if (std.mem.eql(u8, &a.element, "C ")) return mix(base, .{ 255, 255, 255 }, 0.25);
            if (isMetalOrHeavy(a.element)) return elementColor(a.element);
            return base;
        }
        const base = if (residue_index) |r|
            self.residue(s.chains[chain_index.?], chain_index.?, r)
        else
            paletteColor(self.palette, if (self.by == .entity) a.entity else chain_index.?);
        if (std.mem.eql(u8, &a.element, "C ")) return mix(base, .{ 255, 255, 255 }, 0.22);
        return mix(base, .{ 0, 0, 0 }, 0.06);
    }
};

/// Colour of an atom of a chemical component: by element, with carbon in
/// the palette's first colour when a colour mode other than `auto` asks.
pub fn compoundColor(element: [2]u8, options: Options) Rgb {
    if (std.mem.eql(u8, &element, "C ")) {
        return if (options.color == .auto) .{ 0x8e, 0x94, 0x9c } else paletteColor(options.palette, 0);
    }
    return elementColor(element);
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

test "rainbow runs blue to red" {
    try std.testing.expectEqual(rainbow_stops[0], rainbow(0));
    try std.testing.expectEqual(rainbow_stops[rainbow_stops.len - 1], rainbow(1));
}
