const std = @import("std");
const zdepict = @import("zdepict");
const build_options = @import("build_options");
const html = @import("html.zig");
const movie = @import("movie.zig");

const usage =
    \\Usage: zdepict [options] <input>...
    \\       zdepict view [options] [<input>]
    \\
    \\Draws biomolecular structures and small molecules as 2D images.
    \\Input is PDBx/mmCIF, BinaryCIF, PDB format or GROMACS .gro for a
    \\structure, and a Chemical Component Dictionary file, SDF or molfile,
    \\MOL2 or XYZ for a small molecule; any of them may be compressed with
    \\gzip or Zstandard. The format is told from the content.
    \\
    \\zdepict view opens the input in the viewer, in the browser: turn it,
    \\choose how it is drawn, and save pictures or the command that makes
    \\them. Without an input the viewer waits for a file to be dropped on
    \\it. The options that say how to draw are where it starts from.
    \\
    \\An option's value follows it as the next argument or after '=':
    \\--rotate 10,20,30 and --rotate=10,20,30 are the same.
    \\
    \\Output:
    \\  -o, --output <file>     Write the image here (default: standard output)
    \\      --out-dir <dir>     Write one image per input into this directory,
    \\                          named after the input. Required with several
    \\                          inputs or several components.
    \\      --inputs <file>     Read more input paths from this file, one per
    \\                          line
    \\  -j, --jobs <n>          Draw this many images at once (default: one per
    \\                          processor)
    \\      --format <name>     png, svg, html, gif, apng, mp4 or webm
    \\                          (default: from the output file's extension,
    \\                          else png). html is a self-contained viewer:
    \\                          drag to turn, change style and look, save
    \\                          PNG. Without an input it is an empty viewer
    \\                          to drop files on. gif, apng, mp4 and webm
    \\                          are movies (below).
    \\      --width <px>        Image width (default: 800)
    \\      --height <px>       Image height (default: 600)
    \\      --background <hex>  Background colour such as '#ffffff', or
    \\                          'none' for a transparent one in every look
    \\                          (default: transparent, or the look's own
    \\                          paper for blueprint, chalk, neon and hatch)
    \\
    \\What to draw:
    \\      --assembly <id>     Draw this biological assembly instead of the
    \\                          deposited coordinates
    \\      --component <id>    Draw this chemical component of a dictionary
    \\                          file, or 'all' for every one (default: the
    \\                          first)
    \\      --hydrogens         Keep the hydrogens of a small molecule
    \\      --altloc <id>       Of a residue or ligand with alternate
    \\                          positions, draw this one where it has it
    \\                          (default: the first in the file, as A); a
    \\                          water or ligand placed at another alone is
    \\                          left out. Also by selection, such as
    \\                          '/B:165-176=B,:2PG=A'
    \\
    \\Drawing:
    \\      --style <name>      auto, cartoon, backbone, putty, sticks, balls,
    \\                          atoms, residues, surface or hidden (default:
    \\                          auto;
    \\                          auto draws very large structures coarser).
    \\                          backbone is one tube per chain, putty the
    \\                          same tube made thicker where B-factors are
    \\                          higher, sticks and balls draw every atom's
    \\                          bonds, surface the molecular surface.
    \\                          hidden draws no chain but what
    \\                          --style-where and --chain-style name, and
    \\                          the ligands, such as --style hidden
    \\                          --style-where ':94,96,119=sticks'.
    \\      --backbone-scale <0.2-5>
    \\                          Multiply the radius of the tube of the
    \\                          backbone style (and of --within backbone),
    \\                          such as 0.3 for fine filaments (default: 1)
    \\      --surface-smooth <0.5-6>
    \\                          How smooth the surface is: higher melts the
    \\                          atoms into fewer, rounder lobes (a small
    \\                          protein keeps a handful even at 6), 0.5
    \\                          follows the atoms closely (default: 1)
    \\      --helix <name>      ribbon or cylinder: how a cartoon draws
    \\                          helices (default: ribbon)
    \\      --nucleic <name>    rods, slabs or rings: how the bases of a
    \\                          nucleic acid are drawn (default: rods; rings
    \\                          fills the sugar and the rings of each base)
    \\      --color <name>      auto, chain, entity, ss, rainbow, plddt,
    \\                          element, bfactor, hydrophobicity or residue
    \\                          (default: auto; chain for several chains,
    \\                          rainbow for one, element for sticks and
    \\                          balls, bfactor for putty)
    \\      --palette <name>    default, pastel, vivid, earth or colorblind
    \\      --chain-color <id>=<hex>
    \\                          Give a chain a colour of its own, such as
    \\                          'A=#d04a4a'. Several may be given, also as
    \\                          'A=#d04a4a,B=#4a7cd0' or 'A,B=#d04a4a' (also
    \\                          'A+B=#d04a4a'), and the id '*' is every
    \\                          chain not named. Of an assembly, 'A#2' is
    \\                          the second copy of A alone (--list names
    \\                          them), in --chain-style and --solid too.
    \\      --ring-colors <hex,...>
    \\                          Colour the chains, of every copy, by their
    \\                          order round the axis of --along or
    \\                          --upright-axis (else the one the picture
    \\                          looks along), seen down it, clockwise from
    \\                          the top (standing up: from the chain
    \\                          nearest the viewer, clockwise from above),
    \\                          the list over again past its end, such as
    \\                          '#d04a4a,#c8c8c8'; --chain-color is over it
    \\      --copy-colors <hex,...>
    \\                          Colour the chains of an assembly by their
    \\                          copy, the first colour for copy 1 (--list
    \\                          numbers them), the list over again past its
    \\                          end; --chain-color and --ring-colors are
    \\                          over it
    \\      --chain-style <id>=<name>
    \\                          Draw a chain in a style of its own, or not at
    \\                          all with 'hidden', such as 'A=surface' or
    \\                          'A=sticks,C=hidden'; 'E,H=surface' (or
    \\                          'E+H=surface') gives two chains one style.
    \\                          'ligands-only' hides a chain but not its
    \\                          ligands, and the id '*' is every chain not
    \\                          named.
    \\      --style-where <selection>=<name>
    \\                          Draw the residues a selection names in a
    \\                          style of their own, or not at all with
    \\                          'hidden', over their chain's, such as
    \\                          'b>=70=surface' or '/A:40-60=sticks'. A
    \\                          chain's runs of one style meet where they
    \\                          join. May be given several times; a later
    \\                          one is over an earlier one.
    \\      --see-through <0..1>
    \\                          Draw the surface this opaque over the rest,
    \\                          so that what it hides shows through, such
    \\                          as 0.35 (PNG)
    \\      --glass <hex>       With --see-through: the surface in this one
    \\                          colour, whatever the chains under it have
    \\      --glass-shade <0-1> With --see-through: how far the surface is
    \\                          shaded; 0 is its colour alone, an even veil
    \\                          with its outline (default: 1)
    \\      --glass-rim <0-1>   With --see-through: make the surface clearer
    \\                          face-on and opaque where it turns away, as
    \\                          glass and water are; 1 leaves the middle
    \\                          nearly clear (default: 0)
    \\      --glass-rim-color <hex>
    \\                          With --glass-rim: the colour the surface
    \\                          turns to where it turns away, such as white
    \\                          for a lit rim (default: its own colour)
    \\      --glass-ink <hex>   With --see-through: the colour of the
    \\                          surface's outline, such as a light one on a
    \\                          dark background
    \\      --ligands-over      With --see-through: draw the ligands over the
    \\                          surface, in their own colours undimmed
    \\      --over <selection>  With --see-through: draw these residues over
    \\                          the surface too, as sticks in their own
    \\                          colours, such as ':CRO'
    \\      --over-color <hex>  With --over: those sticks in this one colour
    \\                          (--paint is over it)
    \\      --over-scale <0.2-5>
    \\                          With --over: multiply the radius of those
    \\                          sticks; --ligand-scale does not apply to
    \\                          them (default: 1)
    \\      --within <style>    With --see-through: also draw the chains of
    \\                          the surface in this style under it, such as
    \\                          cartoon
    \\      --solid <ids>       With --see-through: keep the surface of these
    \\                          chains opaque, under the glass of the others,
    \\                          such as 'A,B'
    \\      --chain-ids <name>  label or auth: which id those two and a
    \\                          selection name a chain by, the file's own
    \\                          (label_asym_id, the default) or the authors'
    \\                          (auth_asym_id, the one papers use). A PDB
    \\                          file has one id.
    \\      --sticks <selection>
    \\                          Draw the side chains of these residues, such
    \\                          as '/A:57,102,195' or 'within 5 of :HEM'
    \\      --paint <selection>=<hex>
    \\                          Colour these atoms, over any colouring,
    \\                          such as '/A:10-20=#d04a4a' (a ribbon or
    \\                          tube takes it for the whole residue). A
    \\                          selection with an atom or element term
    \\                          paints exactly those atoms; one of whole
    \\                          residues, their carbon atoms. May be given
    \\                          several times; a later one is over an
    \\                          earlier one.
    \\                          A selection is /chain, :number, :from-to or
    \\                          :NAME, @atom, joined as in '/A:10-20@CA';
    \\                          all, protein, nucleic, polymer, ligand, ion
    \\                          or hetero; 'element O'; 'within <A> of
    \\                          <selection>'; and ~ (not), & (and), | (or)
    \\                          with parentheses, as in 'protein & @CA'.
    \\                          Names take wildcards, * and ?, as '@O*'. /A
    \\                          is the label chain id (unless --chain-ids
    \\                          auth), :30-280 the author's residue numbers.
    \\                          A selection that selects nothing is warned
    \\                          of on standard error.
    \\      --ligand-carbon <hex>
    \\                          Colour of the ligands' carbon atoms
    \\                          (default: grey)
    \\      --ligand-color <id>=<hex>,...
    \\                          One colour for each whole ligand with this
    \\                          chemical component id, such as
    \\                          'HEM=#ff3030,BCL=#30ff80', over
    \\                          --ligand-carbon and the element colours
    \\      --element-color <E=hex,...>
    \\                          Colours of elements where atoms are coloured
    \\                          by element, e.g. 'C=#f4c9a8,O=#ff7a90'; '*'
    \\                          names every element not listed, so
    \\                          '*=#ff5fa2' draws a molecule in one colour
    \\      --ligands <name>    auto (ball and stick), sticks, spheres or
    \\                          none
    \\      --ligand-scale <0.2-5>
    \\                          Multiply the radius of the ligands' sticks
    \\                          and spheres, so that ions are small stars or
    \\                          bold dots (default: 1)
    \\      --water-scale <0.2-5>
    \\                          Multiply the radius of the waters' balls in
    \\                          place of --ligand-scale, so that they are
    \\                          fine beads beside bold ions (default: that)
    \\      --waters            Draw the water of a crystal structure (HOH),
    \\                          each oxygen a small ball, as a ligand
    \\      --waters-within <A> Draw only the waters this near a polymer atom,
    \\                          such as 3.5 for those buried and in the first
    \\                          shell, without the bulk (implies --waters)
    \\      --waters-where <selection>
    \\                          Draw only the waters a selection selects,
    \\                          such as 'within 5 of :HEM' or
    \\                          ':2001-2010' (implies --waters)
    \\      --waters-buried     Draw only the buried waters, those with no
    \\                          surface a 1.4 A probe can reach past the
    \\                          other atoms (implies --waters; with
    \\                          --waters-within and --waters-where, a water
    \\                          must pass all)
    \\      --hide-ligands <ids>
    \\                          Do not draw the ligands with these chemical
    \\                          component ids, such as 'OLA,PEG,SO4'
    \\      --links <name>      Bonds between residues, from struct_conn: all,
    \\                          covalent (no metal coordination) or none
    \\                          (default: all)
    \\      --pocket <A>        Draw the side chains of the residues this many
    \\                          A or nearer to a ligand, such as 4 (default:
    \\                          0, none)
    \\      --smooth <n>        Loop smoothing passes, 0-8 (default: 1)
    \\      --ss <source>       auto, file or compute: where helices and
    \\                          strands come from: the file's records, and
    \\                          geometry for the chains they leave out; the
    \\                          records alone; or geometry alone (default:
    \\                          auto)
    \\      --reassign-ss       The same as --ss compute
    \\      --along <n>         Look down an n-fold symmetry axis, such as 5
    \\                          for the five-fold axis of a virus, in place
    \\                          of the automatic view: from the --assembly
    \\                          operators, else from chains of one entity
    \\      --upright           Stand the longest extent up the picture, its
    \\                          thinner end up, in place of across it; with
    \\                          --along, the longest extent across the axis
    \\      --upright-axis <n>  Stand an n-fold symmetry axis up the picture,
    \\                          found as for --along; with --along of
    \\                          another order, the picture is only turned
    \\                          about its centre (of the same order, it is
    \\                          an error)
    \\      --upright-end <end> thin or thick: the end that --upright puts
    \\                          up (implies it; default: thin); with
    \\                          --upright-axis, the end of the axis
    \\      --lengthwise        Lay the longest extent across the picture,
    \\                          the end --upright-end names to the right
    \\                          (implies --upright)
    \\      --rotate <x,y,z>    Turn the automatic view by these degrees about
    \\                          the picture's x, y and z axes, in that order
    \\      --mirror            Flip the finished view left for right: a
    \\                          mirror image, of the wrong handedness
    \\      --zoom <factor>     Enlarge about the centre (default: 1)
    \\      --pan <x,y>         Move the picture right and down by these parts
    \\                          of its width and height, such as 0.1,-0.05,
    \\                          after --zoom: in parts of the picture as it
    \\                          is written, not of the unzoomed one
    \\                          (default: 0,0)
    \\      --center-on <selection>
    \\                          Put the centre of the atoms of a selection
    \\                          at the middle of the picture, at any
    \\                          --zoom, such as ':HEM' (--pan then moves
    \\                          it from there; PNG)
    \\      --scale <px/A>      Draw at this many pixels per Angstrom instead
    \\                          of fitting the picture: pictures drawn with
    \\                          one scale can be laid side by side (to lay
    \\                          shots of one entry over one another, use
    \\                          --keep-frame)
    \\      --keep-frame        Fit the picture to the whole entry, whatever
    \\                          is hidden, so that pictures of its parts
    \\                          lie over one another; it leaves the room
    \\                          every look needs, so a shot of the whole is
    \\                          a few per cent smaller than without it
    \\      --trim              Make a PNG only as large as what is drawn and
    \\                          its margin; --width and --height are then
    \\                          the most it may be
    \\      --trim-margin <px>  The margin --trim leaves around what is drawn,
    \\                          its ink and its shadow; 0 for none (default:
    \\                          20)
    \\
    \\Movies:
    \\  -t, --trajectory <file> Play this trajectory (.xtc, .trr, .dcd or
    \\                          AMBER NetCDF .nc) on the input's atoms. The
    \\                          input may then also be .gro or .prmtop.
    \\                          Without a trajectory a movie turns the
    \\                          structure once around. With --out-dir and
    \\                          png or svg, numbered frames are written;
    \\                          with html, a viewer that plays the frames.
    \\      --models            Play the models of the input, such as an NMR
    \\                          ensemble, as its trajectory. (The HTML
    \\                          viewer does so by itself.)
    \\      --fps <n>           Frames per second (default: 20)
    \\      --first <n>         First frame of the trajectory (default: 1)
    \\      --last <n>          Last frame (default: the last one)
    \\      --stride <n>        Draw every n-th frame (default: 1)
    \\      --no-align          Do not superpose the frames on the first
    \\      --smooth-frames <n> Average each drawn frame with its neighbours,
    \\                          n frames in all (an odd number), to calm a
    \\                          jittery simulation (default: 1, none)
    \\      --frames <n>        Frames of a full turn (default: 72)
    \\
    \\PNG only:
    \\      --look <name>       auto, toon, flat, soft, sketch, comic, hatch,
    \\                          blueprint, chalk, neon, sticker, silhouette
    \\                          or pixel (default: auto; toon for cartoons,
    \\                          flat otherwise). sticker adds a white
    \\                          border around the whole shape; silhouette
    \\                          is flat shapes. These two apply to SVG too.
    \\      --outline <px>      Ink width; 0 for none (default: the look's own,
    \\                          1.4 for most)
    \\      --outline-color <hex>
    \\                          Colour of the outline in every look, untinted
    \\                          (default: the look's own ink, tinted as
    \\                          --ink-tint says)
    \\      --detail <0.1-10>   How readily a step in depth is inked: 2 draws
    \\                          lines at half the step, 0.5 at twice it
    \\                          (default: 1)
    \\      --ink-tint <0-1>    How much an outline, and a line of hatch,
    \\                          takes the colour of what it lies on; 0 is
    \\                          plain dark ink (default: 0.45)
    \\      --contrast <0-4>    Depth of the shading by light: 0 is flat
    \\                          colour (and no lines of hatch), 1 the look's
    \\                          own (default: 1)
    \\      --gloss <0-5>       Strength of the highlight; 0 is matt
    \\                          (default: 1)
    \\      --saturation <0-5>  Strength of the colours: 1 is the look's own.
    \\                          sketch, hatch and chalk keep more of the
    \\                          colour as it rises (default: 1)
    \\      --scale-lines       Take --outline as the width in a picture 800
    \\                          pixels wide, and widen it with the picture;
    \\                          the dots of comic and the lines of hatch
    \\                          grow with it
    \\      --fill <0-8>        How heavily the chalk and neon looks fill
    \\                          their shapes, as a multiple of their own
    \\                          (default: 1); 2 is clearly brighter
    \\      --dots <0.2-5>      Multiply the size of the dots of the comic
    \\                          look, apart from --contrast (default: 1)
    \\      --dots-color <hex>  Colour of the dots of the comic look
    \\                          (default: a darker shade of what they lie
    \\                          on); with it --contrast sets how far the
    \\                          dots spread
    \\      --dots-angle <deg>  Angle of the rows of the comic look's dots
    \\                          (default: 45)
    \\      --dots-pure         Draw the comic look in two tones: the colour
    \\                          as given, and dots of solid ink (or
    \\                          --dots-color, which then outlines too),
    \\                          without shading, gloss or depth fade
    \\      --hatch-lines <0.2-5>
    \\                          Multiply the spacing of the lines of the
    \\                          hatch look; 0.5 is twice as fine (default: 1)
    \\      --hatch-color <hex> Colour of the lines of the hatch look, and of
    \\                          its outline unless --outline-color is given
    \\                          (default: the ink's, tinted as --ink-tint
    \\                          says)
    \\      --hatch-paper <hex> The paper the hatch look's shapes are printed
    \\                          on, which their colour tints (default: the
    \\                          background)
    \\      --hatch-invert      Lay the hatch look's lines in the light
    \\                          instead of the shade: give a light
    \\                          --hatch-color on a dark --background
    \\      --hatch-angle <deg> Angle of the hatch look's first set of
    \\                          lines; the second crosses it and the third
    \\                          runs 45 degrees below it (default: 45).
    \\                          Also by chain, as --chain-color names them,
    \\                          such as 'A=30,B=120' ('*' every chain not
    \\                          named)
    \\      --glow <0-8>        Reach of the glow of the neon look, as a
    \\                          multiple of its own; 0 is none (default: 1)
    \\      --no-shadow         No drop shadow
    \\      --occlusion <0-3>   Contact shadows: darkens what lies behind its
    \\                          surroundings; 0 for none (default: 1)
    \\      --fog <0-1>         Depth fade (default: 0.3)
    \\      --supersample <n>   Antialiasing factor, 1-4 (default: 3)
    \\      --colors <n>        Palette size, 2-256, or 0 for full colour
    \\                          (default: 256; a palette makes a smaller file)
    \\
    \\      --where <selection> After drawing a PNG with --output, write a line
    \\                          for each atom of the selection on standard
    \\                          output: chain, residue name, residue number,
    \\                          atom name and x and y in pixels of the
    \\                          picture, apart by tabs, and of an assembly
    \\                          the copy; hidden atoms and those outside
    \\                          the picture are left out
    \\      --where-centroid <selection>
    \\                          The same, a line for each residue of the
    \\                          selection at the centre of its atoms there,
    \\                          without the atom name: one label a ligand
    \\      --where-copies <selection>
    \\                          A line for each chain of each copy of the
    \\                          selection at the centre of its atoms there:
    \\                          chain, x, y and the copy, one label a copy
    \\      --where-b <selection>
    \\                          As --where-centroid, for the polymer
    \\                          residues, with the B-factor of each one's
    \\                          CA (or P) after y (the pLDDT of a predicted
    \\                          model), its colour as #rrggbb and its
    \\                          secondary structure, H, E or -
    \\      --where-depth       End each line of the --where options with
    \\                          the B-factor and the depth toward the
    \\                          reader in Angstrom from the middle of the
    \\                          structure, of the atom or the mean of the
    \\                          atoms the line places
    \\      --list              Write the entry's title, chains, ligands and
    \\                          assemblies, with the ids the options take,
    \\                          and no picture
    \\  -v, --verbose           Report what was drawn on standard error
    \\  -h, --help              Show this help
    \\  -V, --version           Show the version
    \\
    \\Exit status: 0 on success, 1 if any input cannot be read or drawn,
    \\2 on a usage error.
    \\
;

const Exit = struct {
    const success: u8 = 0;
    const failure: u8 = 1;
    const usage_error: u8 = 2;
};

const max_chain_colors = 4096;

const Args = struct {
    inputs: std.ArrayList([]const u8) = .empty,
    output: ?[]const u8 = null,
    out_dir: ?[]const u8 = null,
    input_list: ?[]const u8 = null,
    jobs: ?usize = null,
    format: ?zdepict.Format = null,
    html: bool = false,
    /// `zdepict view`: the viewer, opened in the browser.
    view: bool = false,
    verbose: bool = false,
    /// Write what the entry holds instead of a picture.
    list: bool = false,
    /// A selection whose atoms' places in the picture are written.
    where: ?[]const u8 = null,
    where_centroid: ?[]const u8 = null,
    where_copies: ?[]const u8 = null,
    where_b: ?[]const u8 = null,
    all_components: bool = false,
    options: zdepict.Options = .{},
    /// What `options.draw.chain_colors` points into.
    chain_colors: [max_chain_colors]zdepict.style.ChainColor = undefined,
    chain_color_count: usize = 0,
    /// What `options.draw.ring_colors` points into.
    ring_colors: [64]zdepict.style.Rgb = undefined,
    /// What `options.draw.copy_colors` points into.
    copy_colors: [64]zdepict.style.Rgb = undefined,
    /// What `options.draw.hatch_angles` points into.
    hatch_angles: [zdepict.style.max_hatch_angles]zdepict.style.HatchAngle = undefined,
    hatch_angle_count: usize = 0,
    element_colors: [32]zdepict.style.ElementColor = undefined,
    element_color_count: usize = 0,
    chain_styles: [max_chain_colors]zdepict.style.ChainStyle = undefined,
    chain_style_count: usize = 0,
    /// `--style hidden`: every chain not named in `--chain-style` is
    /// `ligands-only` (see `settle`).
    style_hidden: bool = false,
    /// `--upright-end` was given: it implies `--upright`, unless
    /// `--upright-axis` is given, which it then turns (see `settle`).
    upright_end: bool = false,
    /// What `options.draw.style_where` points into.
    style_where: [256]zdepict.style.StyleWhere = undefined,
    style_where_count: usize = 0,
    paints: [max_chain_colors]zdepict.style.Paint = undefined,
    /// What `options.altloc_where` points into.
    altlocs: [64]zdepict.AltlocWhere = undefined,
    paint_count: usize = 0,
    ligand_colors: [256]zdepict.style.LigandColor = undefined,
    ligand_color_count: usize = 0,
    hidden_ligands: [256][]const u8 = undefined,
    hidden_ligand_count: usize = 0,
    /// What `options.solid` points into.
    solid: [max_chain_colors][]const u8 = undefined,
    solid_count: usize = 0,
    movie: ?movie.Kind = null,
    trajectory: ?[]const u8 = null,
    models: bool = false,
    fps: f32 = 20,
    first: usize = 1,
    last: ?usize = null,
    stride: usize = 1,
    superpose: bool = true,
    smooth_frames: usize = 1,
    turn_frames: usize = 72,
};

/// What `-v` says of where the secondary structure came from.
fn ssWord(summary: zdepict.Summary) []const u8 {
    if (summary.strands_missing) return "assigned (the file records no strands)";
    if (summary.assigned_ss) return "assigned";
    if (!summary.recorded_ss) return "none (the file records none)";
    return "recorded";
}

fn fail(io: std.Io, comptime format: []const u8, args: anytype) void {
    var buffer: [1024]u8 = undefined;
    const text = std.fmt.bufPrint(&buffer, "zdepict: " ++ format ++ "\n", args) catch "zdepict: error (the message was too long to print)\n";
    std.Io.File.stderr().writeStreamingAll(io, text) catch {};
}

const valued = [_][]const u8{
    "-o",             "--output",          "--format",         "--width",        "--height",         "--background",     "--style",
    "--color",        "--palette",         "--ligands",        "--links",        "--smooth",         "--look",           "--outline",
    "--fog",          "--supersample",     "--assembly",       "--colors",       "--rotate",         "--zoom",           "--component",
    "--pan",          "--out-dir",         "--inputs",         "-j",             "--jobs",           "-t",               "--trajectory",
    "--fps",          "--first",           "--last",           "--stride",       "--frames",         "--smooth-frames",  "--occlusion",
    "--chain-color",  "--ligand-carbon",   "--helix",          "--nucleic",      "--chain-style",    "--chain-ids",      "--pocket",
    "--sticks",       "--paint",           "--ink-tint",       "--detail",       "--contrast",       "--gloss",          "--glow",
    "--saturation",   "--scale",           "--element-color",  "--see-through",  "--within",         "--fill",           "--glass",
    "--hide-ligands", "--solid",           "--along",          "--upright-axis", "--ligand-color",   "--ligand-scale",   "--over",
    "--trim-margin",  "--where",           "--where-centroid", "--where-copies", "--where-b",        "--glass-shade",    "--glass-rim",
    "--glass-ink",    "--glass-rim-color", "--over-color",     "--over-scale",   "--backbone-scale", "--surface-smooth", "--dots",
    "--hatch-lines",  "--waters-within",   "--hatch-angle",    "--hatch-color",  "--dots-color",     "--dots-angle",     "--altloc",
    "--water-scale",  "--ring-colors",     "--upright-end",    "--copy-colors",  "--hatch-paper",    "--style-where",    "--outline-color",
    "--center-on",    "--waters-where",    "--ss",
};

/// The options whose value is one colour.
const one_color = [_][]const u8{
    "--background", "--ligand-carbon", "--glass",       "--glass-ink",   "--glass-rim-color",
    "--over-color", "--dots-color",    "--hatch-color", "--hatch-paper", "--outline-color",
};

/// The options whose value is a list of `id=colour` pairs, or of colours.
const color_lists = [_][]const u8{ "--chain-color", "--ligand-color", "--element-color", "--paint", "--ring-colors", "--copy-colors" };

/// The first colour in the value of option `name` that is not one, for
/// the message that refuses it; `null` where every colour is one or the
/// option takes none.
fn badColor(name: []const u8, value: []const u8) ?[]const u8 {
    const eql = std.mem.eql;
    for (one_color) |one| {
        if (!eql(u8, one, name)) continue;
        if (eql(u8, name, "--background") and eql(u8, value, "none")) return null;
        return if (zdepict.style.parseColor(value) == null) value else null;
    }
    for (color_lists) |list| {
        if (!eql(u8, list, name)) continue;
        // A selection may hold commas: its colour is after the last '='.
        if (eql(u8, name, "--paint")) {
            const at = std.mem.lastIndexOfScalar(u8, value, '=') orelse return null;
            const given = value[at + 1 ..];
            return if (zdepict.style.parseColor(given) == null) given else null;
        }
        var parts = std.mem.splitScalar(u8, value, ',');
        while (parts.next()) |part| {
            const given = if (std.mem.indexOfScalar(u8, part, '=')) |at| part[at + 1 ..] else if (std.mem.startsWith(u8, part, "#") or eql(u8, name, "--ring-colors") or eql(u8, name, "--copy-colors")) part else continue;
            if (zdepict.style.parseColor(given) == null) return given;
        }
        return null;
    }
    return null;
}

fn isValued(arg: []const u8) bool {
    for (valued) |name| {
        if (std.mem.eql(u8, arg, name)) return true;
    }
    return false;
}

/// The option's name in `arg`: all of it, or of `--name=value` what is
/// before the first `=`.
fn nameOf(arg: []const u8) []const u8 {
    if (!std.mem.startsWith(u8, arg, "--")) return arg;
    const at = std.mem.indexOfScalar(u8, arg, '=') orelse return arg;
    return arg[0..at];
}

/// Whether `text` names something: a selection, and not an empty one.
fn isSelection(text: []const u8) bool {
    if (std.mem.trim(u8, text, " \t").len == 0) return false;
    var buffer: [4096]u8 = undefined;
    var fixed: std.heap.FixedBufferAllocator = .init(&buffer);
    return zdepict.select.valid(fixed.allocator(), text);
}

/// Calls `context.add(id, value)` for each id of a list of pairs such as
/// `A=surface,B=hidden`, where several ids may share one value: as
/// `A+B=surface`, or as `A,B=surface`, an id without a value taking that of
/// the next pair. False if `add` is, or if the list ends with ids and no
/// value, or a pair names no id.
fn forEachPair(value: []const u8, context: anytype) bool {
    var waiting: [256][]const u8 = undefined;
    var count: usize = 0;
    var items = std.mem.tokenizeScalar(u8, value, ',');
    while (items.next()) |item| {
        const at = std.mem.indexOfScalar(u8, item, '=') orelse {
            if (count == waiting.len) return false;
            waiting[count] = item;
            count += 1;
            continue;
        };
        const given = item[at + 1 ..];
        for (waiting[0..count]) |id| {
            if (!context.add(id, given)) return false;
        }
        count = 0;
        var ids = std.mem.tokenizeScalar(u8, item[0..at], '+');
        var any = false;
        while (ids.next()) |id| {
            any = true;
            if (!context.add(id, given)) return false;
        }
        if (!any) return false;
    }
    return count == 0;
}

/// Applies one option that takes a value; false if the value is invalid.
fn apply(args: *Args, name: []const u8, value: []const u8) bool {
    const eql = std.mem.eql;
    const style = zdepict.style;
    const o = &args.options;
    if (eql(u8, name, "-o") or eql(u8, name, "--output")) {
        args.output = value;
    } else if (eql(u8, name, "--out-dir")) {
        args.out_dir = value;
    } else if (eql(u8, name, "--inputs")) {
        args.input_list = value;
    } else if (eql(u8, name, "-j") or eql(u8, name, "--jobs")) {
        const n = std.fmt.parseInt(usize, value, 10) catch return false;
        if (n == 0 or n > 1024) return false;
        args.jobs = n;
    } else if (eql(u8, name, "-t") or eql(u8, name, "--trajectory")) {
        args.trajectory = value;
    } else if (eql(u8, name, "--fps")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.1 and v <= 120)) return false;
        args.fps = v;
    } else if (eql(u8, name, "--smooth-frames")) {
        const n = std.fmt.parseInt(usize, value, 10) catch return false;
        if (n == 0 or n > 1001) return false;
        args.smooth_frames = n;
    } else if (eql(u8, name, "--first") or eql(u8, name, "--last") or eql(u8, name, "--stride") or eql(u8, name, "--frames")) {
        const n = std.fmt.parseInt(usize, value, 10) catch return false;
        if (n == 0) return false;
        if (eql(u8, name, "--first")) args.first = n else if (eql(u8, name, "--last")) args.last = n else if (eql(u8, name, "--stride")) args.stride = n else {
            if (n > 100000) return false;
            args.turn_frames = n;
        }
    } else if (eql(u8, name, "--format")) {
        if (eql(u8, value, "html")) {
            args.html = true;
        } else if (std.meta.stringToEnum(movie.Kind, value)) |kind| {
            if (kind == .frames) return false;
            args.movie = kind;
        } else {
            args.format = std.meta.stringToEnum(zdepict.Format, value) orelse return false;
        }
    } else if (eql(u8, name, "--width")) {
        o.width = parseSize(value) orelse return false;
    } else if (eql(u8, name, "--height")) {
        o.height = parseSize(value) orelse return false;
    } else if (eql(u8, name, "--background")) {
        if (eql(u8, value, "none")) {
            o.background = null;
            o.transparent = true;
        } else {
            o.background = style.parseColor(value) orelse return false;
            o.transparent = false;
        }
    } else if (eql(u8, name, "--style")) {
        args.style_hidden = eql(u8, value, "hidden");
        if (!args.style_hidden) o.draw.style = std.meta.stringToEnum(style.Style, value) orelse return false;
    } else if (eql(u8, name, "--color")) {
        o.draw.color = std.meta.stringToEnum(style.ColorBy, value) orelse return false;
    } else if (eql(u8, name, "--palette")) {
        o.draw.palette = std.meta.stringToEnum(style.Palette, value) orelse return false;
    } else if (eql(u8, name, "--chain-color")) {
        const Add = struct {
            args: *Args,
            fn add(self: @This(), id: []const u8, given: []const u8) bool {
                const a = self.args;
                if (a.chain_color_count == max_chain_colors) return false;
                a.chain_colors[a.chain_color_count] = .{ .asym = id, .rgb = style.parseColor(given) orelse return false };
                a.chain_color_count += 1;
                return true;
            }
        };
        if (!forEachPair(value, Add{ .args = args })) return false;
        o.draw.chain_colors = args.chain_colors[0..args.chain_color_count];
    } else if (eql(u8, name, "--ligand-color")) {
        const Add = struct {
            args: *Args,
            fn add(self: @This(), id: []const u8, given: []const u8) bool {
                const a = self.args;
                if (a.ligand_color_count == a.ligand_colors.len) return false;
                a.ligand_colors[a.ligand_color_count] = .{ .id = id, .rgb = style.parseColor(given) orelse return false };
                a.ligand_color_count += 1;
                return true;
            }
        };
        if (!forEachPair(value, Add{ .args = args })) return false;
        o.draw.ligand_colors = args.ligand_colors[0..args.ligand_color_count];
    } else if (eql(u8, name, "--element-color")) {
        const Add = struct {
            args: *Args,
            fn add(self: @This(), id: []const u8, given: []const u8) bool {
                const a = self.args;
                if (a.element_color_count == a.element_colors.len) return false;
                const rgb = style.parseColor(given) orelse return false;
                a.element_colors[a.element_color_count] = style.ElementColor.parse(id, rgb) orelse return false;
                a.element_color_count += 1;
                return true;
            }
        };
        if (!forEachPair(value, Add{ .args = args })) return false;
        o.draw.element_colors = args.element_colors[0..args.element_color_count];
    } else if (eql(u8, name, "--ss")) {
        o.ss = std.meta.stringToEnum(zdepict.SsSource, value) orelse return false;
    } else if (eql(u8, name, "--helix")) {
        o.draw.helix = std.meta.stringToEnum(style.Helix, value) orelse return false;
    } else if (eql(u8, name, "--sticks")) {
        if (!isSelection(value)) return false;
        o.draw.sticks = value;
    } else if (eql(u8, name, "--paint")) {
        const at = std.mem.lastIndexOfScalar(u8, value, '=') orelse return false;
        if (args.paint_count == max_chain_colors or !isSelection(value[0..at])) return false;
        const rgb = style.parseColor(value[at + 1 ..]) orelse return false;
        args.paints[args.paint_count] = .{ .selection = value[0..at], .rgb = rgb };
        args.paint_count += 1;
        o.draw.paints = args.paints[0..args.paint_count];
    } else if (eql(u8, name, "--pocket")) {
        const reach = std.fmt.parseFloat(f32, value) catch return false;
        if (!(reach >= 0 and reach <= 20)) return false;
        o.draw.pocket = reach;
    } else if (eql(u8, name, "--chain-ids")) {
        o.draw.chain_ids = std.meta.stringToEnum(zdepict.structure.ChainIds, value) orelse return false;
    } else if (eql(u8, name, "--nucleic")) {
        o.draw.nucleic = std.meta.stringToEnum(style.Nucleic, value) orelse return false;
    } else if (eql(u8, name, "--chain-style")) {
        const Add = struct {
            args: *Args,
            fn add(self: @This(), id: []const u8, wanted: []const u8) bool {
                const a = self.args;
                if (a.chain_style_count == max_chain_colors) return false;
                const ligands_only = std.mem.eql(u8, wanted, "ligands-only");
                const chosen: ?style.Style = if (std.mem.eql(u8, wanted, "hidden") or ligands_only) null else std.meta.stringToEnum(style.Style, wanted) orelse return false;
                a.chain_styles[a.chain_style_count] = .{ .asym = id, .style = chosen, .ligands = ligands_only };
                a.chain_style_count += 1;
                return true;
            }
        };
        if (!forEachPair(value, Add{ .args = args })) return false;
        o.draw.chain_styles = args.chain_styles[0..args.chain_style_count];
    } else if (eql(u8, name, "--style-where")) {
        const one = style.StyleWhere.parse(value) orelse return false;
        if (args.style_where_count == args.style_where.len or !isSelection(one.selection)) return false;
        args.style_where[args.style_where_count] = one;
        args.style_where_count += 1;
        o.draw.style_where = args.style_where[0..args.style_where_count];
    } else if (eql(u8, name, "--see-through")) {
        const opacity = std.fmt.parseFloat(f32, value) catch return false;
        if (!(opacity >= 0 and opacity <= 1)) return false;
        o.see_through = opacity;
    } else if (eql(u8, name, "--where")) {
        if (!isSelection(value)) return false;
        args.where = value;
    } else if (eql(u8, name, "--where-b")) {
        if (!isSelection(value)) return false;
        args.where_b = value;
    } else if (eql(u8, name, "--where-centroid")) {
        if (!isSelection(value)) return false;
        args.where_centroid = value;
    } else if (eql(u8, name, "--where-copies")) {
        if (!isSelection(value)) return false;
        args.where_copies = value;
    } else if (eql(u8, name, "--center-on")) {
        if (!isSelection(value)) return false;
        o.center_on = value;
    } else if (eql(u8, name, "--over")) {
        if (!isSelection(value)) return false;
        o.over = value;
    } else if (eql(u8, name, "--over-color")) {
        o.over_color = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--over-scale")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.2 and v <= 5)) return false;
        o.over_scale = v;
    } else if (eql(u8, name, "--glass")) {
        o.glass = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--glass-shade")) {
        const shade = std.fmt.parseFloat(f32, value) catch return false;
        if (!(shade >= 0 and shade <= 1)) return false;
        o.glass_shade = shade;
    } else if (eql(u8, name, "--glass-rim")) {
        const rim = std.fmt.parseFloat(f32, value) catch return false;
        if (!(rim >= 0 and rim <= 1)) return false;
        o.glass_rim = rim;
    } else if (eql(u8, name, "--glass-ink")) {
        o.glass_ink = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--glass-rim-color")) {
        o.glass_rim_color = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--solid")) {
        var ids = std.mem.tokenizeScalar(u8, value, ',');
        while (ids.next()) |id| {
            if (args.solid_count == max_chain_colors) return false;
            args.solid[args.solid_count] = id;
            args.solid_count += 1;
        }
        o.solid = args.solid[0..args.solid_count];
    } else if (eql(u8, name, "--within")) {
        const chosen = std.meta.stringToEnum(style.Style, value) orelse return false;
        if (chosen == .surface or chosen == .auto) return false;
        o.within = chosen;
    } else if (eql(u8, name, "--ligand-carbon")) {
        o.draw.ligand_carbon = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--links")) {
        o.draw.links = std.meta.stringToEnum(zdepict.bonds.Links, value) orelse return false;
    } else if (eql(u8, name, "--ligand-scale")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.2 and v <= 5)) return false;
        o.draw.ligand_scale = v;
    } else if (eql(u8, name, "--upright-end")) {
        if (eql(u8, value, "thick")) o.stand.thick_up = true else if (eql(u8, value, "thin")) o.stand.thick_up = false else return false;
        args.upright_end = true;
    } else if (eql(u8, name, "--water-scale")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.2 and v <= 5)) return false;
        o.draw.water_scale = v;
    } else if (eql(u8, name, "--waters-within")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v > 0 and v <= 100)) return false;
        o.waters_within = v;
    } else if (eql(u8, name, "--waters-where")) {
        if (!isSelection(value)) return false;
        o.waters_where = value;
    } else if (eql(u8, name, "--surface-smooth")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.5 and v <= 6)) return false;
        o.draw.surface_smooth = v;
    } else if (eql(u8, name, "--backbone-scale")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.2 and v <= 5)) return false;
        o.draw.backbone_scale = v;
    } else if (eql(u8, name, "--ligands")) {
        o.draw.ligands = std.meta.stringToEnum(style.Ligands, value) orelse return false;
    } else if (eql(u8, name, "--hide-ligands")) {
        var ids = std.mem.tokenizeScalar(u8, value, ',');
        while (ids.next()) |id| {
            if (args.hidden_ligand_count == args.hidden_ligands.len) return false;
            args.hidden_ligands[args.hidden_ligand_count] = id;
            args.hidden_ligand_count += 1;
        }
        o.draw.hidden_ligands = args.hidden_ligands[0..args.hidden_ligand_count];
    } else if (eql(u8, name, "--colors")) {
        const n = std.fmt.parseInt(u32, value, 10) catch return false;
        if (n == 1 or n > 256) return false;
        o.colors = n;
    } else if (eql(u8, name, "--assembly")) {
        o.assembly = value;
    } else if (eql(u8, name, "--altloc")) {
        if (std.mem.indexOfScalar(u8, value, '=') == null) {
            if (value.len == 0 or value.len > 4) return false;
            o.altloc = value;
            return true;
        }
        // Pairs `<selection>=<letter>`, split at the comma after a letter.
        var count: usize = 0;
        var start: usize = 0;
        var at: usize = 0;
        while (at < value.len) : (at += 1) {
            if (value[at] != '=') continue;
            var end = at + 1;
            while (end < value.len and std.ascii.isAlphanumeric(value[end])) end += 1;
            if (end - at - 1 == 0 or end - at - 1 > 4 or (end < value.len and value[end] != ',')) continue;
            if (count == args.altlocs.len or !isSelection(value[start..at])) return false;
            args.altlocs[count] = .{ .selection = value[start..at], .letter = value[at + 1 .. end] };
            count += 1;
            start = end + 1;
            at = end;
        }
        if (count == 0 or start < value.len) return false;
        o.altloc_where = args.altlocs[0..count];
    } else if (eql(u8, name, "--along")) {
        const n = std.fmt.parseInt(u32, value, 10) catch return false;
        if (n < 2 or n > 360) return false;
        o.along = n;
    } else if (eql(u8, name, "--upright-axis")) {
        const n = std.fmt.parseInt(u32, value, 10) catch return false;
        if (n < 2 or n > 360) return false;
        o.upright_axis = n;
    } else if (eql(u8, name, "--component")) {
        if (eql(u8, value, "all")) args.all_components = true else o.component = value;
    } else if (eql(u8, name, "--rotate")) {
        var degrees: [3]f32 = .{ 0, 0, 0 };
        var parts = std.mem.splitScalar(u8, value, ',');
        for (&degrees) |*d| {
            const part = parts.next() orelse break;
            d.* = std.fmt.parseFloat(f32, std.mem.trim(u8, part, " ")) catch return false;
            if (!std.math.isFinite(d.*)) return false;
        }
        if (parts.next() != null) return false;
        o.turn = zdepict.turnFromDegrees(degrees);
    } else if (eql(u8, name, "--pan")) {
        var parts = std.mem.splitScalar(u8, value, ',');
        for (&o.pan) |*p| {
            const part = parts.next() orelse return false;
            p.* = std.fmt.parseFloat(f32, std.mem.trim(u8, part, " ")) catch return false;
            if (!(p.* >= -10 and p.* <= 10)) return false;
        }
        if (parts.next() != null) return false;
    } else if (eql(u8, name, "--zoom")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.1 and v <= 20)) return false;
        o.zoom = v;
    } else if (eql(u8, name, "--smooth")) {
        const n = std.fmt.parseInt(u8, value, 10) catch return false;
        if (n > 8) return false;
        o.draw.loop_smoothing = n;
    } else if (eql(u8, name, "--look")) {
        o.draw.look = std.meta.stringToEnum(style.Look, value) orelse return false;
    } else if (eql(u8, name, "--outline")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 8)) return false;
        o.outline = v;
    } else if (eql(u8, name, "--outline-color")) {
        o.ink = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--ink-tint")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 1)) return false;
        o.ink_tint = v;
    } else if (eql(u8, name, "--detail")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.1 and v <= 10)) return false;
        o.detail = v;
    } else if (eql(u8, name, "--contrast")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 4)) return false;
        o.contrast = v;
    } else if (eql(u8, name, "--gloss")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 5)) return false;
        o.gloss = v;
    } else if (eql(u8, name, "--saturation")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 5)) return false;
        o.saturation = v;
    } else if (eql(u8, name, "--scale")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v > 0 and v <= 1000)) return false;
        o.scale = v;
    } else if (eql(u8, name, "--trim-margin")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 1000)) return false;
        o.trim_margin = v;
    } else if (eql(u8, name, "--fill")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 8)) return false;
        o.fill = v;
    } else if (eql(u8, name, "--dots-color")) {
        o.dots_color = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--dots-angle")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= -360 and v <= 360)) return false;
        o.dots_angle = v;
    } else if (eql(u8, name, "--hatch-color")) {
        o.hatch_color = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--hatch-paper")) {
        o.hatch_paper = style.parseColor(value) orelse return false;
    } else if (eql(u8, name, "--ring-colors")) {
        var count: usize = 0;
        var parts = std.mem.splitScalar(u8, value, ',');
        while (parts.next()) |part| {
            if (count == args.ring_colors.len) return false;
            args.ring_colors[count] = style.parseColor(std.mem.trim(u8, part, " ")) orelse return false;
            count += 1;
        }
        o.draw.ring_colors = args.ring_colors[0..count];
    } else if (eql(u8, name, "--copy-colors")) {
        var count: usize = 0;
        var parts = std.mem.splitScalar(u8, value, ',');
        while (parts.next()) |part| {
            if (count == args.copy_colors.len) return false;
            args.copy_colors[count] = style.parseColor(std.mem.trim(u8, part, " ")) orelse return false;
            count += 1;
        }
        o.draw.copy_colors = args.copy_colors[0..count];
    } else if (eql(u8, name, "--hatch-angle")) {
        if (std.mem.indexOfScalar(u8, value, '=') == null) {
            o.hatch_angle = parseAngle(value) orelse return false;
            return true;
        }
        // By chain, as `--chain-color` names them.
        const Add = struct {
            args: *Args,
            fn add(self: @This(), id: []const u8, given: []const u8) bool {
                const a = self.args;
                if (a.hatch_angle_count == a.hatch_angles.len) return false;
                a.hatch_angles[a.hatch_angle_count] = .{ .asym = id, .angle = parseAngle(given) orelse return false };
                a.hatch_angle_count += 1;
                return true;
            }
        };
        if (!forEachPair(value, Add{ .args = args })) return false;
        o.draw.hatch_angles = args.hatch_angles[0..args.hatch_angle_count];
    } else if (eql(u8, name, "--hatch-lines")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.2 and v <= 5)) return false;
        o.hatch_lines = v;
    } else if (eql(u8, name, "--dots")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0.2 and v <= 5)) return false;
        o.dots = v;
    } else if (eql(u8, name, "--glow")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 8)) return false;
        o.glow = v;
    } else if (eql(u8, name, "--occlusion")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 3)) return false;
        o.occlusion = v;
    } else if (eql(u8, name, "--fog")) {
        const v = std.fmt.parseFloat(f32, value) catch return false;
        if (!(v >= 0 and v <= 1)) return false;
        o.fog = v;
    } else if (eql(u8, name, "--supersample")) {
        const n = std.fmt.parseInt(u32, value, 10) catch return false;
        if (n < 1 or n > 4) return false;
        o.supersample = n;
    } else unreachable;
    return true;
}

/// The input's file name without its directory and without the extensions
/// that say what it is: `dir/4hhb.cif.gz` gives `4hhb`.
fn stem(path: []const u8) []const u8 {
    var name = std.fs.path.basename(path);
    for ([_][]const u8{ ".gz", ".zst" }) |extension| {
        if (std.ascii.endsWithIgnoreCase(name, extension)) name = name[0 .. name.len - extension.len];
    }
    for ([_][]const u8{ ".cif", ".mmcif", ".bcif", ".pdb", ".ent", ".gro", ".prmtop", ".parm7", ".sdf", ".mol2", ".mol", ".xyz" }) |extension| {
        if (std.ascii.endsWithIgnoreCase(name, extension)) return name[0 .. name.len - extension.len];
    }
    return name;
}

/// One image to make: an input, or one component of an input.
const Job = struct {
    path: []const u8,
    /// Text of the input when it is already in memory (a dictionary's
    /// blocks); otherwise the worker reads `path`.
    source: ?[]const u8 = null,
    /// Output file name without directory or extension.
    name: []const u8,
};

const Batch = struct {
    io: std.Io,
    gpa: std.mem.Allocator,
    jobs: []const Job,
    options: zdepict.Options,
    out_dir: std.Io.Dir,
    verbose: bool,
    html: bool = false,
    next: std.atomic.Value(usize) = .init(0),
    failed: std.atomic.Value(usize) = .init(0),

    fn work(self: *Batch) void {
        while (true) {
            const index = self.next.fetchAdd(1, .monotonic);
            if (index >= self.jobs.len) return;
            self.one(self.jobs[index]) catch |err| {
                _ = self.failed.fetchAdd(1, .monotonic);
                if (err != error.Reported) fail(self.io, "{s}: {s}", .{ self.jobs[index].name, reason(err) });
            };
        }
    }

    fn one(self: *Batch, job: Job) !void {
        const gpa = self.gpa;
        if (self.html) {
            var page: std.Io.Writer.Allocating = .init(gpa);
            defer page.deinit();
            const raw: ?[]u8 = if (job.source == null) try std.Io.Dir.cwd().readFileAlloc(self.io, job.path, gpa, .limited(zdepict.input.max_bytes)) else null;
            defer if (raw) |bytes| gpa.free(bytes);
            readable(gpa, job.source orelse raw.?, self.options) catch |err| {
                if (err != error.NoSymmetryAxis) return err;
                cannotDraw(self.io, gpa, job.name, job.source orelse raw.?, self.options, err);
                return error.Reported;
            };
            try html.write(&page.writer, job.source orelse raw.?, "", initialOf(&self.options, job.name));
            var html_name: [512]u8 = undefined;
            try self.out_dir.writeFile(self.io, .{ .sub_path = try std.fmt.bufPrint(&html_name, "{s}.html", .{job.name}), .data = page.written() });
            return;
        }
        const owned: ?[]u8 = if (job.source == null) try zdepict.input.readFile(gpa, self.io, job.path) else null;
        defer if (owned) |bytes| gpa.free(bytes);
        const source = job.source orelse owned.?;

        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        var loaded = zdepict.load(gpa, source, self.options) catch |err| {
            if (err != error.NoSymmetryAxis) return err;
            noAxis(self.io, gpa, job.name, source, self.options);
            return error.Reported;
        };
        defer loaded.deinit();
        var summary = try zdepict.write(gpa, &loaded, &out.writer, self.options);
        summary.component = null;
        warnEmpty(self.io, gpa, job.name, &loaded, self.options, &.{});

        var name_buffer: [512]u8 = undefined;
        const file_name = try std.fmt.bufPrint(&name_buffer, "{s}.{s}", .{ job.name, @tagName(self.options.format) });
        try self.out_dir.writeFile(self.io, .{ .sub_path = file_name, .data = out.written() });
        warnCut(self.io, job.name, summary);
        if (self.verbose) report(self.io, job.name, summary, out.written().len);
    }
};

/// Why an input could not be read or drawn, in words where the error's
/// name does not say it.
fn reason(err: anyerror) []const u8 {
    return switch (err) {
        error.NoSymmetryAxis => "no symmetry axis of the order --along or --upright-axis asks for: no two operators of the assembly, nor two chains of one entity, differ by that turn",
        else => @errorName(err),
    };
}

/// Says that there is no axis of the order `--along` asks for, and which
/// orders there are, so that a ring of six made as two rings of three
/// (which has a three-fold axis and no six-fold one) says what to ask for.
fn noAxis(io: std.Io, gpa: std.mem.Allocator, name: []const u8, source: []const u8, options: zdepict.Options) void {
    const found = zdepict.symmetryFolds(gpa, source, options) catch {
        fail(io, "{s}: {s}", .{ name, reason(error.NoSymmetryAxis) });
        return;
    };
    // The order missing: that of --along, unless it is found.
    const fold = if (options.along) |n| (if (n <= zdepict.orient.max_fold and found.isSet(n)) options.upright_axis orelse n else n) else options.upright_axis orelse return;
    var buffer: [512]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buffer);
    writeFolds(&w, fold, found, options.assembly != null) catch {};
    fail(io, "{s}: {s}", .{ name, w.buffered() });
}

/// The message of `noAxis`: no axis of order `fold`, and those `found`,
/// from the highest order down, with what to ask for instead.
fn writeFolds(w: *std.Io.Writer, fold: u32, found: zdepict.orient.Folds, assembly: bool) std.Io.Writer.Error!void {
    try w.print("no {d}-fold axis", .{fold});
    if (found.count() == 0) {
        try w.writeAll("; found none: no two operators of the assembly, nor two chains of one entity, differ by a turn");
        if (!assembly) try w.writeAll(" (--assembly 1 builds the biological assembly, where there may be one)");
        return;
    }
    try w.writeAll("; found: ");
    var first = true;
    var order: usize = zdepict.orient.max_fold;
    // The highest order found that divides the one asked for: a ring of
    // that many made of rings of this many.
    var part: ?usize = null;
    while (order >= 2) : (order -= 1) {
        if (!found.isSet(order)) continue;
        try w.print("{s}{d}-fold", .{ if (first) "" else ", ", order });
        first = false;
        if (part == null and fold % order == 0) part = order;
    }
    if (part) |p| try w.print(". A ring of {d} made as {d} rings of {d} has no {d}-fold axis; if this is one, --along {d} looks down its axis", .{ fold, fold / p, p, fold, p });
}

/// Says on standard error, one line each, which of the selections the
/// options give select nothing in `loaded`: those of `--paint`,
/// `--style-where`, `--over` and `--sticks`, and `wheres`, those of the
/// `--where` options. The exit status is not changed by it.
fn warnEmpty(io: std.Io, gpa: std.mem.Allocator, name: []const u8, loaded: *const zdepict.Loaded, options: zdepict.Options, wheres: []const struct { []const u8, ?[]const u8 }) void {
    const ids = options.draw.chain_ids;
    const Check = struct {
        fn one(i: std.Io, g: std.mem.Allocator, n: []const u8, l: *const zdepict.Loaded, chain_ids: zdepict.structure.ChainIds, option: []const u8, text: []const u8) void {
            if (text.len == 0) return;
            if (zdepict.selectsNothing(g, l, text, chain_ids) catch false)
                fail(i, "{s}: warning: {s} '{s}' selects nothing", .{ n, option, text });
        }
    };
    for (options.draw.paints) |paint| Check.one(io, gpa, name, loaded, ids, "--paint", paint.selection);
    for (options.draw.style_where) |one| Check.one(io, gpa, name, loaded, ids, "--style-where", one.selection);
    Check.one(io, gpa, name, loaded, ids, "--over", options.over);
    Check.one(io, gpa, name, loaded, ids, "--center-on", options.center_on);
    Check.one(io, gpa, name, loaded, ids, "--waters-where", options.waters_where);
    Check.one(io, gpa, name, loaded, ids, "--sticks", options.draw.sticks);
    for (wheres) |where_| {
        if (where_[1]) |text| Check.one(io, gpa, name, loaded, ids, where_[0], text);
    }
}

/// Says where `--trim` cut what is drawn to the width and height given, and
/// what size would hold it.
fn warnCut(io: std.Io, name: []const u8, summary: zdepict.Summary) void {
    const needs = summary.cut orelse return;
    fail(io, "{s}: warning: --trim cut the picture to {d} x {d} pixels, and what is drawn is cut off; at this scale all of it needs {d} x {d} (--width {d} --height {d})", .{
        name, summary.width, summary.height, needs[0], needs[1], needs[0], needs[1],
    });
}

fn report(io: std.Io, name: []const u8, summary: zdepict.Summary, bytes: usize) void {
    if (summary.chains == 0 and summary.residues == 0 and summary.hetero_atoms == 0) {
        fail(io, "{s}: component, {d} atoms, style {s}, look {s}, {d} bytes", .{
            name, summary.atoms, @tagName(summary.style), @tagName(summary.look), bytes,
        });
        reportSize(io, name, summary);
        return;
    }
    fail(io, "{s}: {d} chains, {d} residues, {d} atoms ({d} hetero), style {s}, look {s}, secondary structure {s}, {d} bytes", .{
        name,                   summary.chains,
        summary.residues,       summary.atoms,
        summary.hetero_atoms,   @tagName(summary.style),
        @tagName(summary.look), ssWord(summary),
        bytes,
    });
    reportSize(io, name, summary);
}

/// The size of a PNG in pixels and its scale, then what it spans in
/// Angstroms at that scale, for a scale bar.
fn reportSize(io: std.Io, name: []const u8, summary: zdepict.Summary) void {
    if (summary.scale <= 0) return;
    fail(io, "{s}: {d} x {d} pixels, {d:.3} pixels per Angstrom", .{ name, summary.width, summary.height, summary.scale });
    if (summary.mirror) fail(io, "{s}: a mirror image, left for right: its handedness is the wrong one", .{name});
    const width: f32 = @floatFromInt(summary.width);
    const height: f32 = @floatFromInt(summary.height);
    fail(io, "{s}: {d:.1} x {d:.1} Angstrom across the picture", .{ name, width / summary.scale, height / summary.scale });
    if (summary.body) |b| {
        const wide: f32 = @floatFromInt(b[2] - b[0]);
        const high: f32 = @floatFromInt(b[3] - b[1]);
        const cut = b[0] == 0 or b[1] == 0 or b[2] >= summary.width or b[3] >= summary.height;
        fail(io, "{s}: what is drawn spans {d:.1} x {d:.1} Angstrom: its shapes, outline and shadow aside{s}", .{ name, wide / summary.scale, high / summary.scale, if (cut) ", as far as the picture's edge cuts them" else "" });
    }
    fail(io, "{s}: its longest extent is {d:.1} Angstrom, between the centres of the atoms farthest apart", .{ name, summary.longest });
    const ends = summary.longest_ends;
    const atoms = &summary.longest_atoms;
    if (atoms[0].len > 0) fail(io, "{s}: those atoms are {s} and {s}", .{ name, atoms[0].text(), atoms[1].text() });
    fail(io, "{s}: those centres lie at {d:.1},{d:.1} and {d:.1},{d:.1} pixels from the top left corner, {d:.1} pixels apart in the picture", .{
        name, ends[0][0], ends[0][1], ends[1][0], ends[1][1], std.math.hypot(ends[1][0] - ends[0][0], ends[1][1] - ends[0][1]),
    });
    fail(io, "{s}: the frame it is fitted to spans {d:.1} x {d:.1} Angstrom, {d:.0} x {d:.0} pixels", .{
        name, summary.drawn[0], summary.drawn[1], summary.drawn[0] * summary.scale, summary.drawn[1] * summary.scale,
    });
    fail(io, "{s}: that frame lies {d:.0} pixels from the left and {d:.0} from the top", .{ name, summary.drawn_at[0], summary.drawn_at[1] });
    if (summary.body) |b| {
        fail(io, "{s}: its shapes cover {d} x {d} pixels, {d} from the left and {d} from the top (outline and shadow aside)", .{ name, b[2] - b[0], b[3] - b[1], b[0], b[1] });
        // In the coordinates of --where: the picture's top left corner is
        // 0,0, so that the middle of the first pixel is 0.5,0.5.
        const middle = @as(f32, @floatFromInt(b[0] + b[2])) / 2;
        fail(io, "{s}: they stand on the point {d:.1},{d} (the middle of their bottom edge, from the top left corner)", .{ name, middle, b[3] });
    }
    if (summary.b_by) |by| switch (by) {
        .plddt => fail(io, "{s}: pLDDT coloured in bands at 50, 70 and 90; the residues' values run from {d:.2} to {d:.2}", .{ name, summary.b_seen[0], summary.b_seen[1] }),
        else => fail(io, "{s}: B-factors coloured from {d:.2} (blue) to {d:.2} (red); the residues' values run from {d:.2} to {d:.2}", .{ name, summary.b_scale[0], summary.b_scale[1], summary.b_seen[0], summary.b_seen[1] }),
    };
}

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const gpa = init.gpa;
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    var args: Args = .{};
    var iterator = std.process.Args.Iterator.init(init.minimal.args);
    _ = iterator.next();
    while (iterator.next()) |arg| {
        const eql = std.mem.eql;
        if (eql(u8, arg, "-h") or eql(u8, arg, "--help")) {
            try std.Io.File.stdout().writeStreamingAll(io, usage);
            return Exit.success;
        } else if (eql(u8, arg, "-V") or eql(u8, arg, "--version")) {
            try std.Io.File.stdout().writeStreamingAll(io, "zdepict " ++ build_options.version ++ "\n");
            return Exit.success;
        } else if (eql(u8, arg, "-v") or eql(u8, arg, "--verbose")) {
            args.verbose = true;
        } else if (eql(u8, arg, "--waters-buried")) {
            args.options.waters_buried = true;
        } else if (eql(u8, arg, "--waters")) {
            args.options.waters = true;
        } else if (eql(u8, arg, "--upright")) {
            args.options.upright = true;
        } else if (eql(u8, arg, "--lengthwise")) {
            args.options.upright = true;
            args.options.stand.lengthwise = true;
        } else if (eql(u8, arg, "--reassign-ss")) {
            args.options.ss = .compute;
        } else if (eql(u8, arg, "--list")) {
            args.list = true;
        } else if (eql(u8, arg, "--ligands-over")) {
            args.options.ligands_over = true;
        } else if (eql(u8, arg, "--where-depth")) {
            args.options.where_depth = true;
        } else if (eql(u8, arg, "--keep-frame")) {
            args.options.keep_frame = true;
        } else if (eql(u8, arg, "--trim")) {
            args.options.trim = true;
        } else if (eql(u8, arg, "--scale-lines")) {
            args.options.scale_lines = true;
        } else if (eql(u8, arg, "--dots-pure")) {
            args.options.dots_pure = true;
        } else if (eql(u8, arg, "--hatch-invert")) {
            args.options.hatch_invert = true;
        } else if (eql(u8, arg, "--mirror")) {
            args.options.mirror = true;
        } else if (eql(u8, arg, "--no-shadow")) {
            args.options.shadow = false;
        } else if (eql(u8, arg, "--no-align")) {
            args.superpose = false;
        } else if (eql(u8, arg, "--models")) {
            args.models = true;
        } else if (eql(u8, arg, "--hydrogens")) {
            args.options.hydrogens = true;
        } else if (isValued(arg) or isValued(nameOf(arg))) {
            // `--name value`, or `--name=value` in one argument.
            const name = nameOf(arg);
            const value = if (name.len < arg.len) arg[name.len + 1 ..] else iterator.next() orelse {
                fail(io, "{s} needs a value", .{arg});
                return Exit.usage_error;
            };
            if (!apply(&args, name, value)) {
                var buffer: [512]u8 = undefined;
                if (badColor(name, value)) |bad|
                    fail(io, "invalid value for {s}: {s}; '{s}' is not a colour: give one as #rgb or #rrggbb, such as #d04a4a", .{ name, value, bad })
                else if (zdepict.select.suggest(&buffer, value)) |meant|
                    fail(io, "invalid value for {s}: {s}; a word and an address are joined with &, as '{s}'", .{ name, value, meant })
                else
                    fail(io, "invalid value for {s}: {s}", .{ name, value });
                return Exit.usage_error;
            }
        } else if (arg.len > 1 and arg[0] == '-') {
            fail(io, "unknown option: {s}", .{arg});
            return Exit.usage_error;
        } else if (!args.view and args.inputs.items.len == 0 and eql(u8, arg, "view")) {
            args.view = true;
        } else {
            try args.inputs.append(arena, arg);
        }
    }
    if (!settle(&args)) {
        fail(io, "too many --chain-style entries", .{});
        return Exit.usage_error;
    }
    if (args.options.along != null and args.options.along == args.options.upright_axis) {
        fail(io, "--along {d} and --upright-axis {d} name one axis, which cannot both point at the viewer and stand up the picture: give one of them", .{ args.options.along.?, args.options.along.? });
        return Exit.usage_error;
    }
    // `view` writes the viewer to a page of its own and opens it.
    if (args.view) {
        if (args.output != null or args.out_dir != null or args.format != null) {
            fail(io, "view opens a viewer: it takes no --output, --out-dir or --format", .{});
            return Exit.usage_error;
        }
        if (args.inputs.items.len > 1) {
            fail(io, "view takes one input", .{});
            return Exit.usage_error;
        }
        var salt: [4]u8 = undefined;
        io.random(&salt);
        const map = init.environ_map;
        const dir = map.get("TMPDIR") orelse map.get("TEMP") orelse map.get("TMP") orelse "/tmp";
        const name = if (args.inputs.items.len > 0) stem(args.inputs.items[0]) else "viewer";
        args.output = try std.fmt.allocPrint(arena, "{s}{s}zdepict-{s}-{x}.html", .{ dir, if (std.mem.endsWith(u8, dir, "/") or std.mem.endsWith(u8, dir, "\\")) "" else std.fs.path.sep_str, name, salt });
        args.html = true;
    }
    const code = try run(io, gpa, arena, &args);
    if (!args.view or code != Exit.success) return code;
    const page = args.output.?;
    const opener: []const []const u8 = switch (@import("builtin").os.tag) {
        .macos => &.{ "open", page },
        .windows => &.{ "cmd", "/c", "start", "", page },
        else => &.{ "xdg-open", page },
    };
    var child = std.process.spawn(io, .{ .argv = opener }) catch |err| {
        fail(io, "the viewer is at {s}, but it could not be opened: {s}", .{ page, @errorName(err) });
        return Exit.failure;
    };
    _ = child.wait(io) catch {};
    if (args.verbose) fail(io, "viewer: {s}", .{page});
    return Exit.success;
}

/// What the arguments ask for, once they are read.
fn run(io: std.Io, gpa: std.mem.Allocator, arena: std.mem.Allocator, args: *Args) !u8 {
    if (args.input_list) |list_path| {
        const text = std.Io.Dir.cwd().readFileAlloc(io, list_path, arena, .limited(1 << 30)) catch |err| {
            fail(io, "cannot read {s}: {s}", .{ list_path, @errorName(err) });
            return Exit.failure;
        };
        var lines = std.mem.tokenizeAny(u8, text, "\r\n");
        while (lines.next()) |line| {
            const path = std.mem.trim(u8, line, " \t");
            if (path.len > 0 and path[0] != '#') try args.inputs.append(arena, path);
        }
    }
    const inputs = args.inputs.items;
    if (args.format == null and !args.html) {
        if (args.output) |output| args.html = std.ascii.endsWithIgnoreCase(output, ".html");
    }
    if (args.format == null and !args.html and args.movie == null) {
        if (args.output) |output| {
            inline for (.{ "gif", "apng", "mp4", "webm" }) |extension| {
                if (std.ascii.endsWithIgnoreCase(output, "." ++ extension)) args.movie = @field(movie.Kind, extension);
            }
        }
    }
    if ((args.where != null or args.where_centroid != null or args.where_copies != null or args.where_b != null) and (args.output == null or args.out_dir != null or args.html or args.movie != null or args.list or
        (args.format orelse .png) != .png or std.ascii.endsWithIgnoreCase(args.output.?, ".svg")))
    {
        fail(io, "--where, --where-centroid, --where-copies and --where-b write where atoms are in one PNG written with --output", .{});
        return Exit.usage_error;
    }
    if (args.models and args.trajectory != null) {
        fail(io, "--models and --trajectory cannot be combined", .{});
        return Exit.usage_error;
    }
    if (args.movie != null or args.trajectory != null or (args.models and !args.html)) return film(io, gpa, args);
    if (inputs.len == 0) {
        if (args.html and args.out_dir == null) return viewer(io, gpa, args, null);
        fail(io, "no input file (see --help)", .{});
        return Exit.usage_error;
    }
    const many = inputs.len > 1 or args.all_components;
    if (many and args.out_dir == null) {
        fail(io, "several images need --out-dir", .{});
        return Exit.usage_error;
    }
    if (args.out_dir != null and args.output != null) {
        fail(io, "--output and --out-dir cannot be combined", .{});
        return Exit.usage_error;
    }
    if (args.all_components and inputs.len > 1) {
        fail(io, "--component all takes one input", .{});
        return Exit.usage_error;
    }
    args.options.format = args.format orelse blk: {
        const output = args.output orelse break :blk .png;
        break :blk if (std.ascii.endsWithIgnoreCase(output, ".svg")) .svg else .png;
    };

    const dir_path = args.out_dir orelse {
        if (args.html) return viewer(io, gpa, args, inputs[0]);
        return single(io, gpa, args);
    };

    std.Io.Dir.cwd().createDirPath(io, dir_path) catch |err| {
        fail(io, "cannot create {s}: {s}", .{ dir_path, @errorName(err) });
        return Exit.failure;
    };
    var out_dir = std.Io.Dir.cwd().openDir(io, dir_path, .{}) catch |err| {
        fail(io, "cannot open {s}: {s}", .{ dir_path, @errorName(err) });
        return Exit.failure;
    };
    defer out_dir.close(io);

    var jobs: std.ArrayList(Job) = .empty;
    if (args.all_components) {
        const text = zdepict.input.readFile(arena, io, inputs[0]) catch |err| {
            fail(io, "cannot read {s}: {s}", .{ inputs[0], @errorName(err) });
            return Exit.failure;
        };
        var blocks = zdepict.compound.BlockIterator.init(text);
        while (blocks.next()) |block| {
            if (block.id.len == 0 or std.mem.indexOfAny(u8, block.id, "/\\") != null) continue;
            try jobs.append(arena, .{ .path = inputs[0], .source = block.text, .name = block.id });
        }
    } else {
        for (inputs) |path| {
            const name = if (args.options.component) |id| try std.fmt.allocPrint(arena, "{s}-{s}", .{ stem(path), id }) else stem(path);
            try jobs.append(arena, .{ .path = path, .name = name });
        }
    }

    // Two inputs of one name would be written over each other.
    {
        var seen: std.StringHashMapUnmanaged([]const u8) = .empty;
        for (jobs.items) |job| {
            const entry = try seen.getOrPut(arena, job.name);
            if (entry.found_existing) {
                fail(io, "{s} and {s} would both be written as {s}: give them different names or directories", .{ entry.value_ptr.*, job.path, job.name });
                return Exit.failure;
            }
            entry.value_ptr.* = job.path;
        }
    }

    var batch: Batch = .{
        .io = io,
        .gpa = gpa,
        .jobs = jobs.items,
        .options = args.options,
        .out_dir = out_dir,
        .verbose = args.verbose,
        .html = args.html,
    };
    const cpus = std.Thread.getCpuCount() catch 1;
    const workers = @max(1, @min(args.jobs orelse cpus, jobs.items.len));
    const threads = try arena.alloc(std.Thread, workers - 1);
    var started: usize = 0;
    for (threads) |*thread| {
        thread.* = std.Thread.spawn(.{}, Batch.work, .{&batch}) catch break;
        started += 1;
    }
    batch.work();
    for (threads[0..started]) |thread| thread.join();

    const failed = batch.failed.load(.monotonic);
    if (args.verbose or failed > 0) {
        fail(io, "{d} of {d} images written to {s}", .{ jobs.items.len - failed, jobs.items.len, dir_path });
    }
    return if (failed > 0) Exit.failure else Exit.success;
}

/// A movie, or the numbered frames of one.
fn film(io: std.Io, gpa: std.mem.Allocator, args: *const Args) !u8 {
    const inputs = args.inputs.items;
    if (inputs.len != 1) {
        fail(io, "a movie takes one input", .{});
        return Exit.usage_error;
    }
    if (args.all_components) {
        fail(io, "a movie cannot be combined with --component all", .{});
        return Exit.usage_error;
    }
    var request: movie.Request = .{
        .input = inputs[0],
        .trajectory = args.trajectory,
        .models = args.models,
        .output = args.output,
        .name = stem(inputs[0]),
        .kind = args.movie orelse .frames,
        .options = args.options,
        .frames_per_second = args.fps,
        .first = args.first,
        .last = args.last,
        .stride = args.stride,
        .superpose = args.superpose,
        .smooth = args.smooth_frames,
        .turn_frames = args.turn_frames,
        .workers = args.jobs orelse (std.Thread.getCpuCount() catch 1),
    };
    if (args.html) {
        // A viewer that plays the trajectory.
        var packed_ = movie.pack(io, gpa, &request) catch |err| {
            switch (err) {
                error.AtomCountMismatch => fail(io, "{s} and its trajectory do not have the same number of atoms", .{inputs[0]}),
                else => fail(io, "cannot read the trajectory of {s}: {s}", .{ inputs[0], @errorName(err) }),
            }
            return Exit.failure;
        };
        defer packed_.deinit(gpa);
        var initial = initialOf(&args.options, std.fs.path.basename(inputs[0]));
        initial.fps = args.fps;
        var page: std.Io.Writer.Allocating = .init(gpa);
        defer page.deinit();
        try html.write(&page.writer, packed_.data, packed_.frames, initial);
        if (args.verbose) fail(io, "{s}: {d} frames, {d} bytes", .{ stem(inputs[0]), packed_.count, page.written().len });
        return emit(io, args, page.written());
    }
    var out_dir: ?std.Io.Dir = null;
    defer if (out_dir) |*dir| dir.close(io);
    if (request.kind == .frames) {
        const dir_path = args.out_dir orelse {
            fail(io, "a trajectory needs a movie output (.gif, .apng, .mp4, .webm) or --out-dir for numbered frames", .{});
            return Exit.usage_error;
        };
        request.options.format = args.format orelse .png;
        std.Io.Dir.cwd().createDirPath(io, dir_path) catch |err| {
            fail(io, "cannot create {s}: {s}", .{ dir_path, @errorName(err) });
            return Exit.failure;
        };
        out_dir = std.Io.Dir.cwd().openDir(io, dir_path, .{}) catch |err| {
            fail(io, "cannot open {s}: {s}", .{ dir_path, @errorName(err) });
            return Exit.failure;
        };
        request.out_dir = out_dir;
    } else {
        if (args.out_dir != null) {
            fail(io, "a movie is one file: use --output, not --out-dir", .{});
            return Exit.usage_error;
        }
        if ((request.kind == .mp4 or request.kind == .webm) and args.output == null) {
            fail(io, "{s} needs --output", .{@tagName(request.kind)});
            return Exit.usage_error;
        }
    }
    const report_ = movie.run(io, gpa, &request) catch |err| {
        switch (err) {
            error.AtomCountMismatch => fail(io, "{s} and its trajectory do not have the same number of atoms", .{inputs[0]}),
            error.OneModel => fail(io, "{s} has one model only", .{inputs[0]}),
            error.FileNotFound => fail(io, "cannot make the movie: FileNotFound (the input, the trajectory, or ffmpeg for mp4 and webm)", .{}),
            error.NoSymmetryAxis => if (zdepict.input.readFile(gpa, io, inputs[0])) |text| {
                defer gpa.free(text);
                noAxis(io, gpa, inputs[0], text, args.options);
            } else |_| fail(io, "{s}: {s}", .{ inputs[0], reason(err) }),
            else => fail(io, "cannot make the movie from {s}: {s}", .{ inputs[0], @errorName(err) }),
        }
        return Exit.failure;
    };
    if (args.verbose) fail(io, "{s}: {d} frames, {d} bytes", .{ stem(inputs[0]), report_.frames, report_.bytes });
    return Exit.success;
}

fn initialOf(options: *const zdepict.Options, name: []const u8) html.Initial {
    return .{
        .name = name,
        .style = @tagName(options.draw.style),
        .look = @tagName(options.draw.look),
        .color = @tagName(options.draw.color),
        .palette = @tagName(options.draw.palette),
        .ligands = @tagName(options.draw.ligands),
        .links = @tagName(options.draw.links),
        .helix = @tagName(options.draw.helix),
        .nucleic = @tagName(options.draw.nucleic),
        .chain_ids = @tagName(options.draw.chain_ids),
        .pocket = options.draw.pocket,
        .sticks = options.draw.sticks,
        .outline = options.outline,
        .fog = options.fog,
        .shade = options.occlusion,
        .tint = options.ink_tint,
        .detail = options.detail,
        .contrast = options.contrast,
        .gloss = options.gloss,
        .fill = options.fill,
        .see_through = options.see_through,
        .within = if (options.within) |chosen| @tagName(chosen) else "",
        .ligands_over = options.ligands_over,
        .glass = if (options.glass) |rgb| zdepict.style.pack(rgb) else null,
        .glass_shade = options.glass_shade,
        .glass_rim = options.glass_rim,
        .glass_ink = if (options.glass_ink) |rgb| zdepict.style.pack(rgb) else null,
        .glass_rim_color = if (options.glass_rim_color) |rgb| zdepict.style.pack(rgb) else null,
        .upright = options.upright,
        .waters = options.waters,
        .surface_smooth = options.draw.surface_smooth,
        .backbone_scale = options.draw.backbone_scale,
        .dots = options.dots,
        .dots_color = if (options.dots_color) |rgb| zdepict.style.pack(rgb) else null,
        .hatch_color = if (options.hatch_color) |rgb| zdepict.style.pack(rgb) else null,
        .along = options.along orelse 0,
        .waters_within = options.waters_within orelse 0,
        .waters_buried = options.waters_buried,
        .water_scale = options.draw.water_scale orelse 0,
        .altloc = options.altloc orelse "",
        .waters_where = options.waters_where,
        .center_on = options.center_on,
        .upright_axis = options.upright_axis orelse 0,
        .ss = @tagName(options.ss),
        // Settled: the axis's end, or that of --upright where it differs
        // from the usual thin one.
        .upright_end = if (options.axis_end) |thick| (if (thick) "thick" else "thin") else if (options.upright and options.stand.thick_up) "thick" else "",
        .ring_colors = .{ .list = options.draw.ring_colors },
        .copy_colors = .{ .list = options.draw.copy_colors },
        .background = if (options.background) |rgb| zdepict.style.pack(rgb) else null,
        .dots_pure = options.dots_pure,
        .hatch_invert = options.hatch_invert,
        .mirror = options.mirror,
        .hatch_angle = options.hatch_angle,
        .hatch_angles = options.draw.hatch_angles,
        .hatch_paper = if (options.hatch_paper) |rgb| zdepict.style.pack(rgb) else null,
        .outline_color = if (options.ink) |rgb| zdepict.style.pack(rgb) else null,
        .over = options.over,
        .over_color = if (options.over_color) |rgb| zdepict.style.pack(rgb) else null,
        .over_scale = options.over_scale,
        .solid = options.solid,
        .paints = options.draw.paints,
        .style_where = options.draw.style_where,
        .assembly = options.assembly orelse "",
        .component = options.component orelse "",
        .chain_colors = options.draw.chain_colors,
        .chain_styles = options.draw.chain_styles,
        .ligand_carbon = if (options.draw.ligand_carbon) |rgb| zdepict.style.pack(rgb) else null,
        .ligand_colors = options.draw.ligand_colors,
        .ligand_scale = options.draw.ligand_scale,
        .hidden_ligands = options.draw.hidden_ligands,
    };
}

/// Fails as a picture of `source` would: a viewer of a file that cannot be
/// read shows nothing, and says so only once it is opened.
fn readable(gpa: std.mem.Allocator, source: []const u8, options: zdepict.Options) !void {
    const text = try zdepict.input.decode(gpa, source);
    defer gpa.free(text);
    var loaded = try zdepict.load(gpa, text, options);
    loaded.deinit();
}

/// The HTML viewer, holding `path`'s file when there is one.
fn viewer(io: std.Io, gpa: std.mem.Allocator, args: *const Args, path: ?[]const u8) !u8 {
    // The file goes in as it is on disk; the viewer decompresses it.
    const data: []u8 = if (path) |p|
        std.Io.Dir.cwd().readFileAlloc(io, p, gpa, .limited(zdepict.input.max_bytes)) catch |err| {
            fail(io, "cannot read {s}: {s}", .{ p, @errorName(err) });
            return Exit.failure;
        }
    else
        try gpa.alloc(u8, 0);
    defer gpa.free(data);

    // Of a dictionary only the component asked for is embedded, not all
    // fifty thousand.
    var block_text: ?[]u8 = null;
    defer if (block_text) |text| gpa.free(text);
    var initial = initialOf(&args.options, if (path) |p| std.fs.path.basename(p) else "");
    if (args.options.component) |id| {
        const text = zdepict.input.decode(gpa, data) catch |err| {
            fail(io, "cannot read {s}: {s}", .{ path.?, @errorName(err) });
            return Exit.failure;
        };
        block_text = text;
        var blocks = zdepict.compound.BlockIterator.init(text);
        const found = while (blocks.next()) |block| {
            if (std.ascii.eqlIgnoreCase(block.id, id)) break block;
        } else {
            fail(io, "cannot draw {s}: ComponentNotFound", .{path.?});
            return Exit.failure;
        };
        initial.name = found.id;
        initial.component = "";
        var one = args.options;
        one.component = null;
        readable(gpa, found.text, one) catch |err| {
            cannotDraw(io, gpa, path.?, found.text, one, err);
            return Exit.failure;
        };
        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        try html.write(&out.writer, found.text, "", initial);
        return emit(io, args, out.written());
    }
    if (path) |p| readable(gpa, data, args.options) catch |err| {
        cannotDraw(io, gpa, p, data, args.options, err);
        return Exit.failure;
    };

    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    try html.write(&out.writer, data, "", initial);
    return emit(io, args, out.written());
}

/// Says why `raw`, a file as it is on disk, could not be drawn: for a
/// missing `--along` axis, with the orders there are.
fn cannotDraw(io: std.Io, gpa: std.mem.Allocator, name: []const u8, raw: []const u8, options: zdepict.Options, err: anyerror) void {
    if (err != error.NoSymmetryAxis) return fail(io, "cannot draw {s}: {s}", .{ name, @errorName(err) });
    const text = zdepict.input.decode(gpa, raw) catch return fail(io, "{s}: {s}", .{ name, reason(err) });
    defer gpa.free(text);
    noAxis(io, gpa, name, text, options);
}

fn emit(io: std.Io, args: *const Args, bytes: []const u8) !u8 {
    if (args.output) |output| {
        std.Io.Dir.cwd().writeFile(io, .{ .sub_path = output, .data = bytes }) catch |err| {
            fail(io, "cannot write {s}: {s}", .{ output, @errorName(err) });
            return Exit.failure;
        };
    } else {
        try std.Io.File.stdout().writeStreamingAll(io, bytes);
    }
    return Exit.success;
}

/// What `--where`, `--where-centroid`, `--where-copies` and `--where-b`
/// ask for, in that order.
fn writePlaces(gpa: std.mem.Allocator, loaded: *const zdepict.Loaded, args: *const Args, w: *std.Io.Writer) !void {
    if (args.where) |selection| try zdepict.where(gpa, loaded, args.options, selection, .atom, w);
    if (args.where_centroid) |selection| try zdepict.where(gpa, loaded, args.options, selection, .residue, w);
    if (args.where_copies) |selection| try zdepict.where(gpa, loaded, args.options, selection, .chain, w);
    if (args.where_b) |selection| try zdepict.where(gpa, loaded, args.options, selection, .b_factor, w);
}

/// The selections of the `--where` options, by option, for `warnEmpty`.
fn wheresOf(args: *const Args) [4]struct { []const u8, ?[]const u8 } {
    return .{ .{ "--where", args.where }, .{ "--where-centroid", args.where_centroid }, .{ "--where-copies", args.where_copies }, .{ "--where-b", args.where_b } };
}

/// One input to one output file or to standard output.
fn single(io: std.Io, gpa: std.mem.Allocator, args: *const Args) !u8 {
    const path = args.inputs.items[0];
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    // Where `--where` finds its atoms.
    var places: std.Io.Writer.Allocating = .init(gpa);
    defer places.deinit();
    var summary: zdepict.Summary = undefined;
    if (args.list) {
        const source = zdepict.input.readFile(gpa, io, path) catch |err| {
            fail(io, "cannot read {s}: {s}", .{ path, @errorName(err) });
            return Exit.failure;
        };
        defer gpa.free(source);
        // The waters are read to be counted.
        var listed = args.options;
        listed.waters = true;
        var loaded = zdepict.load(gpa, source, listed) catch |err| {
            fail(io, "cannot read {s}: {s}", .{ path, @errorName(err) });
            return Exit.failure;
        };
        defer loaded.deinit();
        try zdepict.list(&loaded, &out.writer);
        return emit(io, args, out.written());
    }
    if (movie.isForeign(path)) {
        // A format ztraj reads for us.
        var loaded = movie.loadStill(io, gpa, path, args.options) catch |err| {
            fail(io, "cannot draw {s}: {s}", .{ path, @errorName(err) });
            return Exit.failure;
        };
        defer loaded.deinit();
        summary = try zdepict.write(gpa, &loaded, &out.writer, args.options);
        try writePlaces(gpa, &loaded, args, &places.writer);
        warnEmpty(io, gpa, stem(path), &loaded, args.options, &wheresOf(args));
    } else {
        const source = zdepict.input.readFile(gpa, io, path) catch |err| {
            fail(io, "cannot read {s}: {s}", .{ path, @errorName(err) });
            return Exit.failure;
        };
        defer gpa.free(source);
        var loaded = zdepict.load(gpa, source, args.options) catch |err| {
            if (err == error.NoSymmetryAxis) noAxis(io, gpa, path, source, args.options) else fail(io, "cannot draw {s}: {s}", .{ path, reason(err) });
            return Exit.failure;
        };
        defer loaded.deinit();
        summary = try zdepict.write(gpa, &loaded, &out.writer, args.options);
        summary.component = null;
        try writePlaces(gpa, &loaded, args, &places.writer);
        warnEmpty(io, gpa, stem(path), &loaded, args.options, &wheresOf(args));
    }

    if (args.output) |output| {
        std.Io.Dir.cwd().writeFile(io, .{ .sub_path = output, .data = out.written() }) catch |err| {
            fail(io, "cannot write {s}: {s}", .{ output, @errorName(err) });
            return Exit.failure;
        };
    } else {
        try std.Io.File.stdout().writeStreamingAll(io, out.written());
    }
    warnCut(io, stem(path), summary);
    if (args.verbose) report(io, stem(path), summary, out.written().len);
    if (places.written().len > 0) try std.Io.File.stdout().writeStreamingAll(io, places.written());
    return Exit.success;
}

/// Completes `args` once every option is read: `--upright-end` stands
/// the axis of `--upright-axis` end up where that is given without
/// `--upright`, and else implies `--upright`; `--style hidden` becomes
/// `--chain-style '*=ligands-only'` after the chains given, so that a `*`
/// of theirs comes first. False where there is no room for it.
fn settle(args: *Args) bool {
    const o = &args.options;
    if (args.upright_end) {
        if (o.upright_axis != null and !o.upright) o.axis_end = o.stand.thick_up else o.upright = true;
    }
    if (!args.style_hidden) return true;
    if (args.chain_style_count == max_chain_colors) return false;
    args.chain_styles[args.chain_style_count] = .{ .asym = "*", .style = null, .ligands = true };
    args.chain_style_count += 1;
    args.options.draw.chain_styles = args.chain_styles[0..args.chain_style_count];
    return true;
}

test "upright end turns an upright axis, and else stands the structure up" {
    var alone: Args = .{};
    try std.testing.expect(apply(&alone, "--upright-end", "thick"));
    try std.testing.expect(settle(&alone));
    try std.testing.expect(alone.options.upright and alone.options.stand.thick_up);
    try std.testing.expectEqual(@as(?bool, null), alone.options.axis_end);
    var axis: Args = .{};
    try std.testing.expect(apply(&axis, "--upright-end", "thick"));
    try std.testing.expect(apply(&axis, "--upright-axis", "8"));
    try std.testing.expect(settle(&axis));
    try std.testing.expect(!axis.options.upright);
    try std.testing.expectEqual(@as(?bool, true), axis.options.axis_end);
}

test "style hidden leaves the chains to --chain-style and --style-where, and the ligands drawn" {
    var args: Args = .{};
    try std.testing.expect(apply(&args, "--style", "hidden"));
    try std.testing.expect(apply(&args, "--chain-style", "A=cartoon"));
    try std.testing.expect(settle(&args));
    const draw = args.options.draw;
    try std.testing.expectEqual(@as(?zdepict.style.Style, .cartoon), draw.chainEntry("A", 1).?.style);
    const other = draw.chainEntry("B", 1).?;
    try std.testing.expectEqual(@as(?zdepict.style.Style, null), other.style);
    try std.testing.expect(other.ligands);
    // A `*` given is over it.
    var own: Args = .{};
    try std.testing.expect(apply(&own, "--style", "hidden"));
    try std.testing.expect(apply(&own, "--chain-style", "*=hidden"));
    try std.testing.expect(settle(&own));
    try std.testing.expect(!own.options.draw.chainEntry("B", 1).?.ligands);
}

/// An angle in degrees, -360 to 360.
fn parseAngle(text: []const u8) ?f32 {
    const v = std.fmt.parseFloat(f32, std.mem.trim(u8, text, " ")) catch return null;
    return if (v >= -360 and v <= 360) v else null;
}

test "a hatch angle is one number, or given chain by chain" {
    var args: Args = .{};
    try std.testing.expect(apply(&args, "--hatch-angle", "30"));
    try std.testing.expectEqual(@as(f32, 30), args.options.hatch_angle);
    try std.testing.expect(apply(&args, "--hatch-angle", "A,B=120,*=-15,C#2=60"));
    const draw = args.options.draw;
    try std.testing.expectEqual(@as(usize, 4), draw.hatch_angles.len);
    try std.testing.expectEqual(@as(f32, 120), draw.hatch_angles[draw.hatchClass("A", 1) - 1].angle);
    try std.testing.expectEqual(@as(f32, 120), draw.hatch_angles[draw.hatchClass("B", 3) - 1].angle);
    try std.testing.expectEqual(@as(f32, -15), draw.hatch_angles[draw.hatchClass("C", 1) - 1].angle);
    try std.testing.expectEqual(@as(f32, 60), draw.hatch_angles[draw.hatchClass("C", 2) - 1].angle);
    // The plain angle is left as it was.
    try std.testing.expectEqual(@as(f32, 30), args.options.hatch_angle);
    try std.testing.expect(!apply(&args, "--hatch-angle", "A=400"));
    try std.testing.expect(!apply(&args, "--hatch-angle", "A=x"));
    try std.testing.expect(!apply(&args, "--hatch-angle", "500"));
    // Without a `*`, a chain not named is of no class.
    var named: Args = .{};
    try std.testing.expect(apply(&named, "--hatch-angle", "A=10"));
    try std.testing.expectEqual(@as(u8, 0), named.options.draw.hatchClass("B", 1));
}

fn parseSize(text: []const u8) ?u32 {
    const value = std.fmt.parseInt(u32, text, 10) catch return null;
    if (value == 0 or value > 8192) return null;
    return value;
}

test "several chains may share one style or colour" {
    var args: Args = .{};
    try std.testing.expect(apply(&args, "--chain-style", "E,H=surface,A+B=hidden,C=cartoon"));
    const styles = args.options.draw.chain_styles;
    try std.testing.expectEqual(@as(usize, 5), styles.len);
    for (styles, [_][]const u8{ "E", "H", "A", "B", "C" }) |one, id| try std.testing.expectEqualStrings(id, one.asym);
    try std.testing.expectEqual(@as(?zdepict.style.Style, .surface), styles[1].style);
    try std.testing.expectEqual(@as(?zdepict.style.Style, null), styles[3].style);
    try std.testing.expect(apply(&args, "--chain-color", "A,B=#ff0000"));
    try std.testing.expectEqual(@as(usize, 2), args.options.draw.chain_colors.len);
    // An id with nothing after it, and a value with no id, are refused.
    try std.testing.expect(!apply(&args, "--chain-style", "A=surface,B"));
    try std.testing.expect(!apply(&args, "--chain-color", "=#ff0000"));
}

test "a style is given to a selection after its last equals sign, and a later one is over an earlier one" {
    var args: Args = .{};
    try std.testing.expect(apply(&args, "--style-where", "b>=70=surface"));
    try std.testing.expect(apply(&args, "--style-where", "/A:40-60=hidden"));
    const arg = "--style-where=:10-20 & @CA=sticks";
    try std.testing.expect(apply(&args, nameOf(arg), arg[nameOf(arg).len + 1 ..]));
    const given = args.options.draw.style_where;
    try std.testing.expectEqual(@as(usize, 3), given.len);
    try std.testing.expectEqualStrings("b>=70", given[0].selection);
    try std.testing.expectEqual(@as(?zdepict.style.Style, .surface), given[0].style);
    try std.testing.expectEqualStrings("/A:40-60", given[1].selection);
    try std.testing.expectEqual(@as(?zdepict.style.Style, null), given[1].style);
    try std.testing.expectEqualStrings(":10-20 & @CA", given[2].selection);
    try std.testing.expectEqual(@as(?zdepict.style.Style, .sticks), given[2].style);
    // No style, a style that is none, and a text that is not a selection
    // are refused.
    try std.testing.expect(!apply(&args, "--style-where", "/A"));
    try std.testing.expect(!apply(&args, "--style-where", "/A=ribbons"));
    try std.testing.expect(!apply(&args, "--style-where", "/A:(=sticks"));
    try std.testing.expect(!apply(&args, "--style-where", "=sticks"));
    try std.testing.expectEqual(@as(usize, 3), args.options.draw.style_where.len);
}

test "an option's value may follow it after an equals sign" {
    try std.testing.expectEqualStrings("--rotate", nameOf("--rotate=10,20,30"));
    try std.testing.expectEqualStrings("--paint", nameOf("--paint=/A:10=#d04a4a"));
    try std.testing.expectEqualStrings("--rotate", nameOf("--rotate"));
    try std.testing.expectEqualStrings("-o", nameOf("-o"));
    var args: Args = .{};
    const arg = "--paint=/A:10=#d04a4a";
    try std.testing.expect(apply(&args, nameOf(arg), arg[nameOf(arg).len + 1 ..]));
    try std.testing.expectEqualStrings("/A:10", args.paints[0].selection);
}

test "a colour that is not one is named, in every option that takes colours" {
    var args: Args = .{};
    try std.testing.expectEqualStrings("#1bc50000", badColor("--chain-color", "A=#ffffff,B=#1bc50000").?);
    try std.testing.expect(!apply(&args, "--chain-color", "B=#1bc50000"));
    try std.testing.expectEqualStrings("red", badColor("--paint", "/A:10,12=red").?);
    try std.testing.expectEqualStrings("#12", badColor("--background", "#12").?);
    try std.testing.expectEqualStrings("#ggg", badColor("--element-color", "C,N=#ggg").?);
    try std.testing.expect(badColor("--background", "none") == null);
    try std.testing.expect(badColor("--chain-color", "A,B=#fff") == null);
    try std.testing.expect(badColor("--style", "red") == null);
    // Every option that refuses a bad colour says which.
    for (one_color) |name| try std.testing.expectEqualStrings("#12345", badColor(name, "#12345").?);
    for (color_lists) |name| try std.testing.expectEqualStrings("#12345", badColor(name, "#fff,A=#12345").?);
}

test "a missing axis is told with the orders there are and what to ask for" {
    var buffer: [512]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buffer);
    var found: zdepict.orient.Folds = .empty;
    found.set(3);
    found.set(2);
    try writeFolds(&w, 6, found, true);
    try std.testing.expectEqualStrings("no 6-fold axis; found: 3-fold, 2-fold. A ring of 6 made as 2 rings of 3 has no 6-fold axis; if this is one, --along 3 looks down its axis", w.buffered());
}

test {
    _ = movie;
    _ = html;
}
