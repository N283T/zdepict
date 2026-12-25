const std = @import("std");
const builtin = @import("builtin");
const zdepict = @import("zdepict");
const build_options = @import("build_options");
const html = @import("html.zig");
const mcp = @import("mcp.zig");
const movie = @import("movie.zig");
const molecule = @import("molecule.zig");
const input_source = @import("source.zig");
const views = @import("views.zig");
const cameras = @import("cameras.zig");
const terminal = @import("terminal.zig");
const interact = @import("interact.zig");
const fetch = @import("fetch.zig");
const figure = @import("figure.zig");
const cli = @import("cli.zig");
const console = @import("console.zig");
const Args = cli.Args;
const apply = cli.apply;
const settle = cli.settle;
const initialOf = cli.initialOf;
const isValued = cli.isValued;
const nameOf = cli.nameOf;
const badColor = cli.badColor;
const one_color = cli.one_color;
const color_lists = cli.color_lists;

pub const usage =
    \\Usage: zdepict [options] <input>...
    \\       zdepict view [options] [<input>]
    \\       zdepict show [options] <input>
    \\       zdepict figure [options] [<input>]... [--panel '<input> [options]']...
    \\       zdepict mcp
    \\
    \\Draws biomolecular structures and small molecules as 2D images.
    \\Input is PDBx/mmCIF, BinaryCIF, PDB format or GROMACS .gro for a
    \\structure, and a Chemical Component Dictionary file, SDF or molfile,
    \\MOL2 or XYZ for a small molecule; any of them may be compressed with
    \\gzip or Zstandard. The format is told from the content.
    \\In place of a file, smiles:CCO is a molecule written as SMILES, given a
    \\3D shape, and smiles2d:CCO the same drawn flat. A name may follow the
    \\SMILES after a space: 'smiles:CCO ethanol'. dna:GATTACA is a straight,
    \\ideal B-DNA duplex of that sequence, a structure as from a file.
    \\
    \\zdepict view opens the input in the viewer, in the browser: turn it,
    \\choose how it is drawn, and save pictures or the command that makes
    \\them. Without an input the viewer waits for a file to be dropped on
    \\it. The options that say how to draw are where it starts from.
    \\
    \\zdepict show draws the input in the terminal, sized to it: as an image
    \\where the terminal shows images (kitty, Ghostty, iTerm2, WezTerm, or
    \\sixel), else as coloured lines of Braille dots, else in characters
    \\(--look ascii). An input that is no file but a PDB ID, such as 4hhb,
    \\is fetched from RCSB. Without --output, a picture written to a
    \\terminal is shown the same way. zdepict show -i draws it in Braille
    \\over the whole terminal, to turn with the arrow keys (or h j k l),
    \\roll with , and ., zoom with + and -, reset with r and quit with q.
    \\
    \\zdepict figure lays several pictures out as the panels of one figure,
    \\PNG or SVG, each with its letter: an input given alone is drawn with
    \\the options given outside the panels, and --panel '<input> [options]'
    \\with its own options as well (see Figures below).
    \\
    \\zdepict mcp is the same viewer shared with an AI assistant: a Model
    \\Context Protocol server for the assistant's program to start, which
    \\opens structures, runs the viewer's commands and looks at the picture
    \\in the page the user has open.
    \\
    \\An option's value follows it as the next argument or after '=':
    \\--rotate 10,20,30 and --rotate=10,20,30 are the same.
    \\
    \\Output:
    \\  -o, --output <file>     Write the image here (default: standard output)
    \\      --out-dir <dir>     Write one image per input into this directory,
    \\                          named after the input. Required with several
    \\                          inputs or several components. With --views,
    \\                          one for each view.
    \\      --inputs <file>     Read more input paths from this file, one per
    \\                          line
    \\  -j, --jobs <n>          Draw this many images at once (default: one per
    \\                          processor)
    \\      --format <name>     png, svg, text, html, gif, apng, mp4, webm,
    \\                          spin, spin-svg or spin-3d
    \\                          (default: from the output file's extension,
    \\                          .txt for text, else png). text is the
    \\                          characters of --look ascii, in colour when
    \\                          written to a terminal. html is a
    \\                          self-contained viewer: drag to turn, change
    \\                          style and look, save PNG. Without an input
    \\                          it is an empty viewer to drop files on.
    \\                          gif, apng, mp4 and webm are movies, and
    \\                          spin, spin-svg and spin-3d turntables for a
    \\                          web page (below).
    \\      --width <px>        Image width (default: 800)
    \\      --height <px>       Image height (default: 600)
    \\      --size <size>       Width and height at once, for print: 85mm,
    \\                          85x60mm, or the same in cm, in or px (the
    \\                          default unit). Without a height, it is
    \\                          three quarters of the width. In mm, cm or
    \\                          in, the pixels are counted at --dpi
    \\      --dpi <n>           Pixels to the inch (default with --size in
    \\                          mm, cm or in: 300). A PNG records it and an
    \\                          SVG is given its width and height in mm.
    \\                          The labels are then 7 pt and the lines
    \\                          widen with the picture (--scale-lines), so
    \\                          that it prints alike at any resolution
    \\      --svg <kind>        How an SVG is drawn: shaded, with the light,
    \\                          shadows and lines of a PNG as shapes; chains,
    \\                          the same with a named group for each chain and
    \\                          ligand; or plain, flat shapes in a smaller file
    \\                          (default: shaded; the looks silhouette,
    \\                          cutout and ascii have a drawing of their own)
    \\      --background <hex>  Background colour such as '#ffffff', or
    \\                          'none' for a transparent one in every look
    \\                          (default: transparent, or the look's own
    \\                          paper for blueprint, chalk, neon, cyber,
    \\                          hatch, line, engraving and ascii)
    \\      --terminal <mode>   How show draws in the terminal: auto, kitty,
    \\                          iterm, sixel, braille, blocks (half blocks)
    \\                          or ascii (default: auto, the best the
    \\                          terminal is known to have from TERM,
    \\                          TERM_PROGRAM and the like). NO_COLOR leaves
    \\                          ascii uncoloured; COLORFGBG tells braille a
    \\                          light background.
    \\  -i, --interactive       With show: turn and zoom the picture with
    \\                          keys until q (Braille, macOS and Linux)
    \\
    \\What to draw:
    \\      --assembly <id>     Draw this biological assembly instead of the
    \\                          deposited coordinates. '#2=<id>' is that of
    \\                          the first --with alone, and '#1=<id>' of the
    \\                          input; may be repeated
    \\      --with <file>       Draw this structure together with the input;
    \\                          may be repeated. Each is coloured apart
    \\                          (--color model) and drawn where its file
    \\                          has it. The input is #1, the first of these
    \\                          #2: '#2/A' selects chain A of it, and 'A#2'
    \\                          or '*#2' names its chain A or all its
    \\                          chains in --chain-color and --chain-style
    \\      --align             Lay each structure of --with over the input,
    \\                          by the chains whose sequences and secondary
    \\                          structure are most alike. -v says how well
    \\                          they fit. For one that is to be measured,
    \\                          align the files beforehand
    \\      --bend <curve>      Lay a duplex, a helix or a filament along a
    \\                          curve: 'ring', closed with a whole number of
    \\                          turns; an arc of this many degrees; or the
    \\                          curve through two or more points, such as
    \\                          '0,0 50,20 100,0', scaled to its length and
    \\                          closed if the last is the first. '#2=ring'
    \\                          bends the first --with. The bent coordinates
    \\                          are a drawing, not a determined structure
    \\      --turn <#n>=<x,y,z> Turn the n-th of the structures drawn together
    \\                          (#1 the input, #2 the first --with) by these
    \\                          degrees about the x, y and z axes of the
    \\                          coordinates, in that order, about its own
    \\                          middle, such as '#2=0,0,90'. May be repeated
    \\      --move <#n>=<x,y,z> Move it by these Angstroms along the axes of
    \\                          the coordinates, such as '#2=40,0,0', after
    \\                          every --turn and --align. May be repeated
    \\      --component <id>    Draw this chemical component of a dictionary
    \\                          file, or 'all' for every one (default: the
    \\                          first)
    \\      --component-coords <set>
    \\                          ideal or model: which coordinates of a
    \\                          chemical component's definition to draw;
    \\                          where any atom lacks them, the other set,
    \\                          with a warning (default: ideal)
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
    \\      --nucleic-scale <0.2-5>
    \\                          Multiply the thickness of the nucleic acid of a
    \\                          cartoon, backbone tubes and bases alike: 1.6
    \\                          keeps DNA bold in a small picture (default: 1)
    \\      --color <name>      auto, chain, entity, ss, rainbow, plddt,
    \\                          element, bfactor, hydrophobicity, residue
    \\                          or model
    \\                          (default: auto; chain for several chains,
    \\                          rainbow for one, element for sticks and
    \\                          balls, bfactor for putty, model with
    \\                          --with)
    \\      --ramp <hex,...>    Colours of your own for the scale of --color
    \\                          bfactor and rainbow, two or more, from its low
    \\                          end to its high one, evenly spaced, such as
    \\                          '#ffe98a,#ff8a12,#d8280c'
    \\      --ramp-range <low>,<high>
    \\                          What the ends of that scale stand for, with or
    \\                          without --ramp: values of the B-factor column
    \\                          for bfactor (default: the entry's mean, two
    \\                          standard deviations either side), residue
    \\                          numbers for rainbow (default: the ends of each
    \\                          chain). What lies beyond has the end's colour
    \\      --palette <name>    default, pastel, vivid, earth or colorblind
    \\      --chain-color <id>=<hex>
    \\                          Give a chain a colour of its own, such as
    \\                          'A=#d04a4a'. Several may be given, also as
    \\                          'A=#d04a4a,B=#4a7cd0' or 'A,B=#d04a4a' (also
    \\                          'A+B=#d04a4a'), and the id '*' is every
    \\                          chain not named. Of an assembly, 'A#2' is
    \\                          the second copy of A alone (--list names
    \\                          them), and 'S*' every chain whose id starts
    \\                          with S: an id is over such a pattern, and of
    \\                          two that fit the later counts. All this goes
    \\                          for --chain-style and --solid too.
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
    \\      --strand-colors [<n>:]<hex,...>
    \\                          Colour the copies of a helical assembly by its
    \\                          strands, seen as a helix of n strands (an
    \\                          n-start helix; without n, as many as there are
    \\                          colours), such as '5:#d3142a,#ffffff'. The first
    \\                          colour is for the strand of copy 1, the list
    \\                          over again past its end. Without an assembly it
    \\                          is the chains of one entity that are ordered.
    \\                          --chain-color and --ring-colors are over it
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
    \\                          style of their own, over their chain's,
    \\                          such as 'b>=70=surface' or
    \\                          '/A:40-60=sticks'. A chain's runs of one
    \\                          style meet where they join. May be given
    \\                          several times; a later one is over an
    \\                          earlier one.
    \\      --hide <selection>  Do not draw the residues a selection names,
    \\                          polymer or ligand, such as '/A:1-50',
    \\                          ':SO4,PEG' or '~(within 8 of :HEM)'
    \\      --show <selection>  Draw again what an earlier --hide left out,
    \\                          such as --hide all --show '/A | :HEM'.
    \\                          --hide and --show may be given several
    \\                          times; a later one is over an earlier one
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
    \\      --over-style <style>
    \\                          With --over: the style of those residues, such
    \\                          as cartoon; with --over polymer and
    \\                          --see-through 1 the fold lies on an opaque
    \\                          surface (default: sticks)
    \\      --over-color <hex>  With --over: those residues in this one colour
    \\                          (--paint is over it)
    \\      --over-scale <0.2-5>
    \\                          With --over: multiply the radius of those
    \\                          sticks, or of a backbone's tubes; --ligand-scale
    \\                          and --backbone-scale do not apply to them
    \\                          (default: 1)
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
    \\                          A selection is /chain, :number, :from-to
    \\                          (:52A with an insertion code) or :NAME, @atom,
    \\                          joined as in '/A:10-20@CA'; all, protein,
    \\                          nucleic, polymer, ligand, ion or hetero;
    \\                          helix, strand or coil; 'element O'; 'within <A>
    \\                          of <selection>'; and ~ (not), & (and), | (or)
    \\                          with parentheses, as in 'protein & @CA'.
    \\                          Names take wildcards, * and ?, as '@O*' or
    \\                          '/S*'. /A is the label chain id (unless
    \\                          --chain-ids auth), :30-280 the author's
    \\                          residue numbers.
    \\                          A selection that selects nothing is warned
    \\                          of on standard error.
    \\      --spotlight <selection>
    \\                          Keep the colours of these residues and let the
    \\                          rest fade to pale grey, the less the nearer it
    \\                          is to them, such as ':HEM' or '/A'. Dark looks
    \\                          and backgrounds fade it to dark
    \\      --spotlight-reach <0-20>
    \\                          How far the light reaches past them, in
    \\                          Angstroms; 0 stops it at their edge
    \\                          (default: 8)
    \\      --spotlight-dim <0-1>
    \\                          How far the rest fades (default: 1)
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
    \\      --camera <list>     Give the view outright instead of the automatic
    \\                          one: 13 numbers, the rows of a rotation (the
    \\                          picture's x, y and z axes in the structure's
    \\                          coordinates), the point at the picture's
    \\                          middle and the pixels per Angstrom, such as
    \\                          1,0,0,0,1,0,0,0,1,10,5,20,8. The add-ons for
    \\                          ChimeraX and PyMOL write it; --rotate, --zoom
    \\                          and --pan apply after it (PNG)
    \\      --cameras <file>    Draw a picture for each camera in this file,
    \\                          one a line as --camera takes it, its numbers
    \\                          parted by commas or blanks; the input is read
    \\                          once, and its surface made once. --out-dir
    \\                          numbers them (4hhb-00001.png), and there a
    \\                          line may end with a width and a height of its
    \\                          own; --output x.mp4, .webm, .gif or .apng
    \\                          makes them a movie. Lines that start with # are
    \\                          passed over. -v gives the camera of a picture
    \\      --views <list>      Draw several views in one go, all at one
    \\                          scale: front, right, back, left, top,
    \\                          bottom or corner; six for the first six;
    \\                          a number for that many round the upright
    \\                          axis; or turns such as y30x-20. Each
    \\                          starts from the view the other options
    \\                          give, such as 'front,top' or '8'.
    \\                          --output puts them on one PNG, each
    \\                          --width by --height; --out-dir writes
    \\                          each to a file, such as 4hhb-front.png
    \\      --columns <n>       Columns of that one PNG, or of the panels of
    \\                          a figure (default: what leaves the fewest
    \\                          places empty). --letters, --letter-size,
    \\                          --letter-place, --letter-style and --gap
    \\                          lay the views out as a figure's panels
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
    \\      --steady            Fit the picture to the sphere round the
    \\                          structure, as the viewer does, rather than
    \\                          to what is drawn, so that its scale is the
    \\                          same from any side; the viewer's Command
    \\                          writes it, to draw what the page shows
    \\      --trim              Make a PNG only as large as what is drawn and
    \\                          its margin; --width and --height are then
    \\                          the most it may be
    \\      --trim-margin <px>  The margin --trim leaves around what is drawn,
    \\                          its ink and its shadow; 0 for none (default:
    \\                          20)
    \\
    \\Labels:
    \\      --label <selection>[=<text>][@<x>,<y>]
    \\                          Name what a selection names in the
    \\                          picture, with a leader line: each residue,
    \\                          as His87 or HEM; each chain where it names
    \\                          chains alone (/A), each structure where
    \\                          it names structures alone (#2). The text
    \\                          after = replaces the name; @x,y puts the
    \\                          label's middle that far from what it
    \\                          names, in letter heights, x right and y
    \\                          down, else it goes where it covers least.
    \\                          May be given again, such as
    \\                          --label '/A:87=proximal His'
    \\      --label-size <size> Size of the letters, in pixels or, with
    \\                          --dpi, such as 8pt or 3mm (default: 7pt
    \\                          with --dpi, else what fits the picture, 18
    \\                          in one 800 by 600)
    \\      --label-color <hex> Colour of the labels, the legend, the
    \\                          scale bar and the letters of panels
    \\                          (default: dark, or light on a dark
    \\                          background)
    \\      --legend <corner>   What the colours stand for, in a corner:
    \\                          top-left, top-right, bottom-left or
    \\                          bottom-right; or x,y, each 0 to 1, for
    \\                          its top left as parts of the width and
    \\                          height
    \\      --scale-bar <A>     A bar this many Angstroms long at the
    \\                          bottom left, or auto for a round length
    \\      --scale-bar-at <corner>
    \\                          Where the scale bar goes: a corner, or x,y
    \\                          as for --legend (implies --scale-bar auto)
    \\
    \\Figures:
    \\  In zdepict figure, --output, --format, --size, --width, --height,
    \\  --dpi, --columns, --jobs, --verbose and the options below are of the
    \\  figure as a whole; every other option is given to each panel. The
    \\  panels share the figure's size; without one each is 800 by 600, and
    \\  with a width alone three quarters as high as it is wide.
    \\      --panel <input and options>
    \\                          One panel: an input and the options it
    \\                          alone is drawn with, in one argument, such
    \\                          as --panel '1abc.cif --look comic'. May be
    \\                          given again; an input given alone is a
    \\                          panel too, in the order given
    \\      --gap <size>        Space between the panels, in pixels or, with
    \\                          --dpi, such as 2mm (default: 0)
    \\      --letters <form>    How the panels are lettered: A, a, (a), A.
    \\                          or other text whose first A or a counts
    \\                          up; none for no letters (default: A)
    \\      --letter-size <size>
    \\                          Size of the letters, in pixels or, with
    \\                          --dpi, such as 10pt (default: 10pt with
    \\                          --dpi, else what fits a panel)
    \\      --letter-place <corner>
    \\                          top-left, top-right, bottom-left or
    \\                          bottom-right (default: top-left). What a
    \\                          panel draws keeps clear of its letter
    \\      --letter-style <style>
    \\                          bold or plain (default: bold)
    \\      --same-scale        Draw every panel at one scale, the largest
    \\                          at which each one fits, so that the panels
    \\                          can be compared: one --scale-bar holds for
    \\                          all. A panel's --zoom enlarges it past it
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
    \\      --no-whole          Leave the molecules the periodic box has cut
    \\                          in pieces. They are put together where the
    \\                          trajectory has a box
    \\      --smooth-frames <n> Average each drawn frame with its neighbours,
    \\                          n frames in all (an odd number), to calm a
    \\                          jittery simulation (default: 1, none)
    \\      --frames <n>        Frames of a full turn (default: 72)
    \\      --spin-fine <deg>   With --format spin, draw a frame for every
    \\                          degree this far to either side of the first
    \\                          view (default: 45; 180 for all the turn)
    \\
    \\  --format spin --out-dir <dir> writes a turntable for a web page: the
    \\  frames as WebP with a transparent background (made by ffmpeg),
    \\  zdepict-spin.js, which plays them as a <zdepict-spin> element that
    \\  rocks, turns toward the pointer and turns when dragged, and a page
    \\  that shows it. --format spin-svg writes the shapes of an SVG in place
    \\  of the frames, for the element to paint: a far smaller file, sharp at
    \\  any size and without steps, that looks as --svg plain does. It has no
    \\  looks, surfaces or labels, and needs no ffmpeg. --format spin-3d writes
    \\  the solid geometry, which the element draws with WebGL as the HTML
    \\  viewer draws its moving view: shaded, in every look but those of
    \\  pixels alone and ascii, surfaces and glass included.
    \\
    \\PNG, and an SVG that is shaded:
    \\      --look <name>       auto, toon, flat, soft, sketch, comic, hatch,
    \\                          blueprint, chalk, neon, cyber, sticker,
    \\                          silhouette, cutout, line, contour, papercut,
    \\                          stained, engraving, origami, wagara, pixel,
    \\                          metal, glaze, lantern, velvet, gingerbread,
    \\                          knit or ascii (default: auto; toon for
    \\                          cartoons, flat otherwise).
    \\                          sticker adds a white border around the whole
    \\                          shape; silhouette is flat shapes; cutout is cut
    \\                          paper, a clear gap where one part passes in
    \\                          front of another. line is outlines alone, in
    \\                          an SVG strokes; contour is a map with a line
    \\                          along each level of depth; papercut is sheets
    \\                          of paper laid by depth; stained is stained
    \\                          glass; engraving is lines that bend over the
    \\                          form, as on a banknote; origami is folded
    \\                          paper in flat faces; wagara gives each chain a
    \\                          pattern of Japanese textiles, told apart
    \\                          without colour too. metal is cast in --metal;
    \\                          glaze is soft under a clear coat; lantern is
    \\                          lit from within, on a dark background; velvet
    \\                          is a smooth surface in a deep colour with its
    \\                          cartoon laid on it; gingerbread is a biscuit
    \\                          in the shape of the structure, iced in the
    \\                          colours of its chains, with the cartoon piped
    \\                          on it in white; knit is stocking stitch in a
    \\                          few colours: these are of pixels alone, not
    \\                          in an SVG. ascii is characters: a
    \\                          ramp of them for tone and - _ / | \ for
    \\                          edges, set in Noto Sans Mono in a PNG and as
    \\                          rows of text in an SVG, on dark paper.
    \\      --metal <name>      What the metal look is cast in: gold, silver,
    \\                          copper or bronze (default: gold)
    \\      --rime              A white frost along the edges of the velvet
    \\                          look, for a dark background
    \\      --ascii-columns <n> Columns of characters of the ascii look
    \\                          (default: one for every 8 pixels of the
    \\                          width; the rows follow from the height)
    \\      --outline <0-8>     Ink width in pixels, and of cutout the width of
    \\                          the gaps; 0 for none (default: the look's own,
    \\                          1.4 for most). --scale-lines widens it with
    \\                          the picture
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
    \\      --light <from>      Where the light comes from: left or right,
    \\                          top or bottom, front or back, joined as in
    \\                          top-left or bottom-right-back, or x,y,z,
    \\                          a direction: right, up and toward the
    \\                          reader, such as -1,0.2,0.3 for a raking
    \\                          light. The drop shadow falls away from it
    \\      --light-color <hex> Colour of the light, on what it falls on, in
    \\                          the toon, soft, sticker, sketch, flat,
    \\                          pixel and wagara looks (default: white)
    \\      --shade-color <hex> Colour of the shade in the same looks, such
    \\                          as '#4d6bd1' for the blue of dusk
    \\                          (default: none; it only darkens)
    \\      --second-light <from>
    \\                          A second light, from where --light says, that
    \\                          fills what the first leaves in the shade
    \\      --second-light-color <hex>
    \\                          Its colour, where the light has one
    \\                          (default: white)
    \\      --second-light-strength <0-1>
    \\                          How far it lights the shade (default: 0.6)
    \\      --lighting <name>   Lights that go together: dusk is a warm light
    \\                          and a blue shade; candle a warm light from
    \\                          below and a little blue from above, on a
    \\                          dark background; night a dim blue one, on a
    \\                          dark background; usual the light as it is.
    \\                          Any of the options above is over it. Best
    \\                          in the soft and toon looks
    \\      --snow <hex>        A colour settled on what faces up in the
    \\                          picture, such as '#f1f7fd' for snow or
    \\                          '#7a9a3a' for moss; in the looks that take
    \\                          the colours of the light and in metal, but
    \\                          not in an SVG
    \\      --lamp <selection>=<hex>  Atoms that shine in a colour and light
    \\                          what is around them, such as
    \\                          ':HEM=#ff9a3c'; repeatable. With
    \\                          --lighting night unless another is given;
    \\                          --glow sets the halo. In PNG and movies,
    \\                          and the looks that take the colours of
    \\                          the light
    \\      --lamp-reach <1-500>  How far the light of a lamp reaches, in
    \\                          Angstroms (default: 25)
    \\      --saturation <0-5>  Strength of the colours: 1 is the look's own.
    \\                          sketch, hatch and chalk keep more of the
    \\                          colour as it rises (default: 1)
    \\      --scale-lines       Take --outline as the width in a picture 800
    \\                          pixels wide, and widen it with the picture;
    \\                          the dots of comic and the lines of hatch
    \\                          and engraving grow with it
    \\      --fill <0-8>        How heavily the chalk, neon and cyber looks
    \\                          fill their shapes, as a multiple of their own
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
    \\                          hatch and engraving looks, and the size of
    \\                          the patterns of wagara; 0.5 is twice as fine
    \\                          (default: 1)
    \\      --hatch-color <hex> Colour of the lines of the hatch and engraving
    \\                          looks, and of their outline unless
    \\                          --outline-color is given (default: the ink's,
    \\                          tinted as --ink-tint says; for engraving a
    \\                          dark shade of what they lie on), or of the
    \\                          figures of wagara (default: pale, or on a
    \\                          pale chain dark)
    \\      --hatch-paper <hex> The paper the shapes of the hatch and engraving
    \\                          looks are printed on, which their colour tints
    \\                          (default: the background)
    \\      --hatch-invert      Lay the hatch look's lines in the light
    \\                          instead of the shade: give a light
    \\                          --hatch-color on a dark --background
    \\      --hatch-angle <deg> Angle of the hatch look's first set of
    \\                          lines; the second crosses it and the third
    \\                          runs 45 degrees below it (default: 45).
    \\                          Also by chain, as --chain-color names them,
    \\                          such as 'A=30,B=120' ('*' every chain not
    \\                          named)
    \\      --pixel-columns <4-2000>
    \\                          Of the pixel look: so many squares across the
    \\                          picture (default: 110 along its shorter side, or
    \\                          a little more); of knit, stitches (default: 96)
    \\      --pixel-aspect <0.25-4>
    \\                          Of the pixel look: how many times as wide as
    \\                          high a square is, such as 1.3 for a knitted
    \\                          stitch (default: 1; a stitch of knit is 1.25)
    \\      --pixel-colors <hex,...>
    \\                          Of the pixel look: only these colours, up to 64,
    \\                          each square in the nearest; the background keeps
    \\                          its own (default: 28 of the picture's); of knit,
    \\                          the yarns (default: 16)
    \\      --levels <2-40>     Levels of depth of the contour look (default:
    \\                          16), or sheets of the papercut look (default:
    \\                          7)
    \\      --glow <0-8>        Reach of the glow of the neon, cyber and lantern
    \\                          looks, as a multiple of their own; 0 is none
    \\                          (default: 1)
    \\      --no-shadow         No drop shadow
    \\      --occlusion <0-3>   Contact shadows: darkens what lies behind its
    \\                          surroundings; 0 for none (default: 1)
    \\      --fog <0-1>         Depth fade: how far what lies at the back goes
    \\                          into the background, or into white where
    \\                          there is none (default: 0.3)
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
    \\      --depth             Also write how near each pixel is, beside the
    \\                          PNG x.png as x.depth.png: 16-bit greys, 65535
    \\                          the nearest and 1 the farthest thing drawn, 0
    \\                          nothing. What these two are in Angstrom, by
    \\                          the measure of --where-depth, goes to standard
    \\                          error and into the file (Near, Far)
    \\      --normals           Also write which way each pixel faces, as
    \\                          x.normals.png: right, up and toward the reader
    \\                          from -1 to 1 as red, green and blue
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

pub const Exit = struct {
    pub const success: u8 = 0;
    pub const failure: u8 = 1;
    pub const usage_error: u8 = 2;
};

/// What `-v` says of where the secondary structure came from.
fn ssWord(summary: zdepict.Summary) []const u8 {
    if (summary.strands_missing) return "assigned (the file records no strands)";
    if (summary.assigned_ss) return "assigned";
    if (!summary.recorded_ss) return "none (the file records none)";
    return "recorded";
}

fn fail(io: std.Io, comptime format: []const u8, args: anytype) void {
    // What does not fit is cut.
    var buffer: [4096]u8 = undefined;
    const cut = " ... (cut)\n";
    var w: std.Io.Writer = .fixed(buffer[0 .. buffer.len - cut.len]);
    var end = cut.len;
    if (w.print("zdepict: " ++ format ++ "\n", args)) |_| {
        end = 0;
    } else |_| {}
    const len = w.buffered().len;
    @memcpy(buffer[len..][0..end], cut[0..end]);
    console.err(io, buffer[0 .. len + end]);
}

/// The input's file name without its directory and without the extensions
/// that say what it is: `dir/4hhb.cif.gz` gives `4hhb`.
fn stem(path: []const u8) []const u8 {
    if (molecule.written(path)) |one| {
        if (one.name.len > 0) return one.name;
        // A sequence can be thousands of letters long.
        return if (one.layout == .dna) one.smiles[0..@min(one.smiles.len, 40)] else one.smiles;
    }
    var name = std.fs.path.basename(path);
    for ([_][]const u8{ ".gz", ".zst" }) |extension| {
        if (std.ascii.endsWithIgnoreCase(name, extension)) name = name[0 .. name.len - extension.len];
    }
    for ([_][]const u8{ ".cif", ".mmcif", ".bcif", ".pdb", ".ent", ".gro", ".prmtop", ".parm7", ".sdf", ".mol2", ".mol", ".xyz" }) |extension| {
        if (std.ascii.endsWithIgnoreCase(name, extension)) return name[0 .. name.len - extension.len];
    }
    return name;
}

/// `stem`, for use as a file's name.
fn fileStem(arena: std.mem.Allocator, path: []const u8) ![]const u8 {
    const one = molecule.written(path) orelse return stem(path);
    var buffer: [64]u8 = undefined;
    return arena.dupe(u8, molecule.fileName(&buffer, one));
}

/// Says that an input cannot be read, where that has not been said.
fn cannotRead(io: std.Io, path: []const u8, err: anyerror) void {
    if (err != error.Reported) fail(io, "cannot read {s}: {s}", .{ path, @errorName(err) });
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

/// The files of `--with`, drawn together with each input.
const Others = struct {
    /// As they were given, and as a page calls them.
    names: []const []const u8 = &.{},
    shown: []const []const u8 = &.{},
    /// What is in them: as on disk for a page, else decompressed.
    bytes: []const []const u8 = &.{},

    /// Reads them into `arena`, or says why one cannot be and returns
    /// `null`.
    fn read(io: std.Io, arena: std.mem.Allocator, args: *const Args) !?Others {
        const names = args.with[0..args.with_count];
        const shown = try arena.alloc([]const u8, names.len);
        const bytes = try arena.alloc([]const u8, names.len);
        for (names, shown, bytes) |name, *one, *text| {
            one.* = std.fs.path.basename(name);
            text.* = (if (args.html) input_source.raw(arena, io, name) else input_source.text(arena, io, name)) catch |err| {
                cannotRead(io, name, err);
                return null;
            };
        }
        return .{ .names = names, .shown = shown, .bytes = bytes };
    }

    /// `text`, the input's, read with them; or says why it cannot be and
    /// returns `null`.
    fn load(self: Others, io: std.Io, gpa: std.mem.Allocator, name: []const u8, text: []const u8, options: zdepict.Options) !?zdepict.Loaded {
        const sources = try std.mem.concat(gpa, []const u8, &.{ &.{text}, self.bytes });
        defer gpa.free(sources);
        var at: usize = 0;
        return zdepict.loadSeveral(gpa, sources, options, &at) catch |err| {
            if (err == error.NoSymmetryAxis) noAxis(io, gpa, name, sources, options) else fail(io, "cannot draw {s}: {s}", .{ if (at == 0) name else self.names[at - 1], reason(err) });
            return null;
        };
    }

    fn leftApart(io: std.Io, name: []const u8, other: []const u8) void {
        fail(io, "{s}: warning: {s} is left where it was: no chain of it is like one of {s}", .{ name, other, name });
    }

    /// How `--align` laid them over the input `name`.
    fn report(self: Others, io: std.Io, name: []const u8, loaded: *const zdepict.Loaded, ids: zdepict.structure.ChainIds, verbose: bool) void {
        for (loaded.bends, 0..) |bent, i| if (bent) |one| tellBend(io, if (i == 0) name else self.shown[i - 1], one);
        for (loaded.fits, self.shown, 1..) |fit, other, model| {
            const one = fit orelse {
                leftApart(io, name, other);
                continue;
            };
            if (!verbose) continue;
            const s = &loaded.subject.entry;
            // The chains are by their places in their own files.
            var first: usize = 0;
            while (first < s.chains.len and s.copyOf(s.chains[first].ordinal) <= model) first += 1;
            fail(io, "{s}: {s} laid over it, chain {s} on chain {s}: {d} of {d} residue pairs within {d} A superposed, RMSD {d:.2} A ({d:.2} A over all of them), {d:.0} % identical", .{
                name,                                 other,
                s.chains[first + one.moving].id(ids), s.chains[one.fixed].id(ids),
                one.kept,                             one.aligned,
                zdepict.alignment.cutoff,             one.rmsd,
                one.rmsd_all,                         one.identity * 100,
            });
        }
    }
};

const Batch = struct {
    io: std.Io,
    gpa: std.mem.Allocator,
    jobs: []const Job,
    options: zdepict.Options,
    out_dir: std.Io.Dir,
    verbose: bool,
    /// Whether the depth and the normals are written too.
    relief: [2]bool = .{ false, false },
    html: bool = false,
    /// What is drawn together with each input.
    others: Others = .{},
    /// Each input is drawn once for each of these, where there are any.
    views: []const views.View = &.{},
    /// Views of one input drawn at a time.
    view_workers: usize = 1,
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
            const raw: ?[]u8 = if (job.source == null) try input_source.raw(gpa, self.io, job.path) else null;
            defer if (raw) |bytes| gpa.free(bytes);
            var orders_buffer: [html.most_orders]u8 = undefined;
            var orders: std.Io.Writer = .fixed(&orders_buffer);
            if (!try readable(self.io, gpa, job.name, job.source orelse raw.?, self.others, self.options, &orders)) return error.Reported;
            var initial = initialOf(&self.options, job.name);
            initial.orders = orders.buffered();
            initial.with = self.others.shown;
            var shown: [80]u8 = undefined;
            nameMolecule(&initial, &shown, job.path);
            try html.write(&page.writer, job.source orelse raw.?, self.others.bytes, "", initial);
            var html_name: [512]u8 = undefined;
            try self.out_dir.writeFile(self.io, .{ .sub_path = try std.fmt.bufPrint(&html_name, "{s}.html", .{job.name}), .data = page.written() });
            return;
        }
        const owned: ?[]u8 = if (job.source == null) try input_source.text(gpa, self.io, job.path) else null;
        defer if (owned) |bytes| gpa.free(bytes);
        const source = job.source orelse owned.?;

        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        var loaded = try self.others.load(self.io, gpa, job.name, source, self.options) orelse return error.Reported;
        defer loaded.deinit();
        self.others.report(self.io, job.name, &loaded, self.options.draw.chain_ids, self.verbose);
        var name_buffer: [512]u8 = undefined;
        if (self.views.len > 0) {
            var arena_state: std.heap.ArenaAllocator = .init(gpa);
            defer arena_state.deinit();
            const shots = try Shot.drawAll(gpa, arena_state.allocator(), &loaded, self.options, self.views, false, self.relief[0] or self.relief[1], self.view_workers);
            defer for (shots) |*shot| shot.deinit(gpa);
            warnEmpty(self.io, gpa, job.name, &loaded, self.options, &.{});
            for (shots, self.views, 0..) |*shot, view, i| {
                if (shot.failure) |err| return err;
                const file_name = try std.fmt.bufPrint(&name_buffer, "{s}-{s}.{s}", .{ job.name, view.name, @tagName(self.options.format) });
                try self.out_dir.writeFile(self.io, .{ .sub_path = file_name, .data = shot.out.written() });
                const shown = file_name[0 .. file_name.len - @tagName(self.options.format).len - 1];
                if (shot.relief) |*relief| try writeRelief(self.io, gpa, self.out_dir, file_name, relief, self.relief);
                warnCut(self.io, shown, shot.summary);
                warnSurface(self.io, shown, shot.summary.surface_spacing, shot.summary.surface_cell);
                warnNothing(self.io, shown, shot.summary.empty, self.options);
                if (i == 0) warnCoords(self.io, job.name, shot.summary);
                if (i == 0) warnLegend(self.io, job.name, shot.summary);
                if (self.verbose) report(self.io, shown, shot.summary, shot.out.written().len);
            }
            return;
        }
        var relief: ?zdepict.Relief = null;
        defer if (relief) |*one_| one_.deinit(gpa);
        var summary = try zdepict.writeKeeping(gpa, &loaded, &out.writer, self.options, if (self.relief[0] or self.relief[1]) &relief else null);
        summary.component = null;
        warnEmpty(self.io, gpa, job.name, &loaded, self.options, &.{});

        const file_name = try std.fmt.bufPrint(&name_buffer, "{s}.{s}", .{ job.name, @tagName(self.options.format) });
        try self.out_dir.writeFile(self.io, .{ .sub_path = file_name, .data = out.written() });
        if (relief) |*kept| try writeRelief(self.io, gpa, self.out_dir, file_name, kept, self.relief);
        warnCut(self.io, job.name, summary);
        warnSurface(self.io, job.name, summary.surface_spacing, summary.surface_cell);
        warnNothing(self.io, job.name, summary.empty, self.options);
        warnCoords(self.io, job.name, summary);
        warnLegend(self.io, job.name, summary);
        if (self.verbose) report(self.io, job.name, summary, out.written().len);
    }
};

/// One of the views of a structure, drawn.
const Shot = struct {
    options: zdepict.Options,
    /// The file, where the views are written one by one.
    out: std.Io.Writer.Allocating,
    /// The picture, where they are put on one sheet.
    image: ?zdepict.Image = null,
    /// Its depth and normals, where they are kept.
    keeping: bool = false,
    relief: ?zdepict.Relief = null,
    summary: zdepict.Summary = undefined,
    failure: ?anyerror = null,

    const Round = struct {
        gpa: std.mem.Allocator,
        loaded: *const zdepict.Loaded,
        shots: []Shot,
        pictures: bool,
        next: std.atomic.Value(usize) = .init(0),

        fn work(self: *Round) void {
            while (true) {
                const index = self.next.fetchAdd(1, .monotonic);
                if (index >= self.shots.len) return;
                const shot = &self.shots[index];
                shot.draw(self.gpa, self.loaded, self.pictures) catch |err| {
                    shot.failure = err;
                };
            }
        }
    };

    fn draw(self: *Shot, gpa: std.mem.Allocator, loaded: *const zdepict.Loaded, picture: bool) !void {
        if (picture) {
            const options = try zdepict.centered(gpa, loaded, self.options);
            self.image = try zdepict.rasterizeAnnotated(gpa, loaded, zdepict.sized(loaded, options), null);
        } else {
            self.summary = try zdepict.writeKeeping(gpa, loaded, &self.out.writer, self.options, if (self.keeping) &self.relief else null);
            self.summary.component = null;
        }
    }

    /// Draws `list` with up to `workers` threads. The shots are in `arena`,
    /// what they hold is `gpa`'s: `deinit` each.
    fn drawAll(gpa: std.mem.Allocator, arena: std.mem.Allocator, loaded: *const zdepict.Loaded, options: zdepict.Options, list: []const views.View, pictures: bool, keeping: bool, workers: usize) ![]Shot {
        const each = try views.optionsOf(arena, loaded, options, list);
        const shots = try arena.alloc(Shot, list.len);
        for (shots, each) |*shot, one| shot.* = .{ .options = one, .keeping = keeping, .out = .init(gpa) };
        var round: Round = .{ .gpa = gpa, .loaded = loaded, .shots = shots, .pictures = pictures };
        const threads = try arena.alloc(std.Thread, @max(1, @min(workers, list.len)) - 1);
        var started: usize = 0;
        for (threads) |*thread| {
            thread.* = std.Thread.spawn(.{}, Round.work, .{&round}) catch break;
            started += 1;
        }
        round.work();
        for (threads[0..started]) |thread| thread.join();
        return shots;
    }

    fn deinit(self: *Shot, gpa: std.mem.Allocator) void {
        self.out.deinit();
        if (self.relief) |*relief| relief.deinit(gpa);
        if (self.image) |*image| image.deinit(gpa);
    }
};

/// The picture of `loaded`, or with `--views` the sheet of all of them.
fn drawPicture(io: std.Io, gpa: std.mem.Allocator, loaded: *const zdepict.Loaded, args: *const Args, w: *std.Io.Writer, relief: *?zdepict.Relief) !zdepict.Summary {
    const text = args.views orelse return zdepict.writeKeeping(gpa, loaded, w, args.options, if (args.depth or args.normals) relief else null);
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const list = (try views.parse(arena, text)).?;
    const letters = lettersOf(args, .{ args.options.width, args.options.height });
    var options = args.options;
    if (letters) |given| options.margin = @max(zdepict.marginOf(options), given.clearance());
    const shots = try Shot.drawAll(gpa, arena, loaded, options, list, true, false, args.jobs orelse (std.Thread.getCpuCount() catch 1));
    defer for (shots) |*shot| shot.deinit(gpa);
    const tiles = try arena.alloc(zdepict.Image, shots.len);
    const papers = try arena.alloc(?zdepict.style.Rgb, shots.len);
    var cell: [2]u32 = .{ 1, 1 };
    for (tiles, papers, shots) |*tile, *paper, *shot| {
        if (shot.failure) |err| return err;
        tile.* = shot.image.?;
        paper.* = zdepict.paperOf(args.options, tile.look);
        cell = .{ @max(cell[0], tile.width), @max(cell[1], tile.height) };
    }
    const columns = @min(args.columns orelse views.columnsFor(tiles.len), tiles.len);
    const rows = (tiles.len + columns - 1) / columns;
    const gap = gapOf(args);
    // The panels are as large as the largest picture.
    const layout = figure.Layout.of(tiles.len, columns, .{ cell[0] * @as(u32, @intCast(columns)) + gap * @as(u32, @intCast(columns - 1)), cell[1] * @as(u32, @intCast(rows)) + gap * @as(u32, @intCast(rows - 1)) }, gap).?;
    var sheet = try figure.compose(gpa, tiles, layout, papers[0], papers, letters);
    defer sheet.deinit(gpa);
    sheet.dpi = args.options.dpi;
    try zdepict.writePng(gpa, w, &sheet, args.options.colors);
    if (args.verbose) {
        fail(io, "{s}: {d} views in {d} columns, {d} x {d} pixels, {d:.3} pixels per Angstrom", .{ stem(args.inputs.items[0]), tiles.len, columns, sheet.width, sheet.height, sheet.scale });
        for (list, 0..) |view, i| fail(io, "{s}: row {d}, column {d}: {s}", .{ stem(args.inputs.items[0]), i / columns + 1, i % columns + 1, view.name });
    }
    var summary = loaded.summary();
    summary.component = null;
    return summary;
}

/// The gap between the panels of a figure or the sheet of `--views`, in
/// pixels.
fn gapOf(args: *const Args) u32 {
    const length = args.gap orelse return 0;
    return @intFromFloat(@round(@min(length.pixels(args.dpi).?, 4096)));
}

/// The letters of the panels of a figure or the sheet of `--views`, each
/// panel `cell` in size; `null` for none. A figure has them unless
/// `--letters none`, a sheet only where `--letters` asks.
fn lettersOf(args: *const Args, cell: [2]u32) ?figure.Letters {
    const form = args.letters orelse if (args.figure) "A" else return null;
    if (std.mem.eql(u8, form, "none")) return null;
    const size = if (args.letter_size) |length| length.pixels(args.dpi).? else if (args.dpi) |dpi| letter_points * dpi / 72 else 1.6 * zdepict.annotate.sizeFor(cell[0], cell[1]);
    return .{ .form = form, .size = std.math.clamp(size, 4, 1000), .place = args.letter_place, .bold = args.letter_bold, .color = args.options.annotations.color };
}

/// The size of the panels' letters on paper where none is given, in
/// points.
const letter_points = 10;

/// What the options of figures cannot be given with, or `null`.
fn figureRefused(args: *const Args) ?[]const u8 {
    if (args.figure) return null;
    if (args.panel_count > 0) return "--panel is a panel of a figure: zdepict figure --panel '<input> [options]'";
    if (args.same_scale) return "--same-scale is of a figure: the views of --views are at one scale already";
    if (args.views == null and (args.letters != null or args.gap != null or args.letter_size != null)) return "--letters, --letter-size and --gap are of a figure, or of the sheet of --views";
    return null;
}

/// What `--cameras` cannot be given with, or `null`.
fn camerasRefusal(args: *const Args) ?[]const u8 {
    if (args.cameras == null) return null;
    if (args.options.camera != null) return "--camera gives one view and --cameras many: give one of them";
    if (args.trajectory != null or args.models) return "--cameras looks at a still structure, not at --trajectory or --models";
    if (args.show or args.html or args.views != null or args.list) return "--cameras draws pictures or a movie: not with a viewer, show, --views or --list";
    if (args.movie) |kind| {
        if (kind.isSpin()) return "--cameras cannot make a spin, which turns once around";
    } else if (args.out_dir == null) return "--cameras needs --out-dir for its numbered pictures, or a movie to write (.gif, .apng, .mp4, .webm)";
    if (args.format) |format| if (format != .png) return "--cameras draws PNG pictures or a movie";
    return null;
}

/// What `--depth` and `--normals` cannot be given with, or `null`.
/// `args.options.format` is settled.
fn reliefRefusal(args: *const Args) ?[]const u8 {
    if (!args.depth and !args.normals) return null;
    if (args.show or args.html or args.movie != null or args.trajectory != null or (args.models and !args.html) or args.list or args.options.format != .png)
        return "--depth and --normals go with a PNG: not with an SVG, a viewer, a movie, text, show or --list";
    if (args.views != null and args.out_dir == null) return "--depth and --normals go with single pictures: give --views an --out-dir";
    if (args.output == null and args.out_dir == null) return "--depth and --normals are written beside the picture: give --output or --out-dir";
    return null;
}

/// Writes the depth and the normals that `args` asks for beside a picture:
/// `x.depth.png` and `x.normals.png` for the `x` of `path`, in `dir`; and
/// says what the greys stand for.
fn writeRelief(io: std.Io, gpa: std.mem.Allocator, dir: std.Io.Dir, path: []const u8, relief: *const zdepict.Relief, wanted: [2]bool) !void {
    const base = if (std.ascii.endsWithIgnoreCase(path, ".png")) path[0 .. path.len - 4] else path;
    for (wanted, [_][]const u8{ "depth", "normals" }, 0..) |on, what, i| {
        if (!on) continue;
        const name = try std.fmt.allocPrint(gpa, "{s}.{s}.png", .{ base, what });
        defer gpa.free(name);
        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        if (i == 0) try relief.writeDepth(gpa, &out.writer) else try relief.writeNormals(gpa, &out.writer);
        dir.writeFile(io, .{ .sub_path = name, .data = out.written() }) catch |err| {
            fail(io, "cannot write {s}: {s}", .{ name, @errorName(err) });
            return error.Reported;
        };
        if (i > 0) continue;
        if (relief.span()) |span| {
            fail(io, "{s}: 65535 is {d:.3} A toward the reader from the middle and 1 is {d:.3} A, evenly between; 0 is nothing", .{ name, span[1], span[0] });
        } else fail(io, "{s}: nothing is drawn", .{name});
    }
}

/// Why the look, which is of pixels alone, cannot be drawn in what is asked
/// for, or `null`. `format` is settled.
fn pixelsRefusal(args: *const Args, format: @TypeOf(args.options.format)) ?[]const u8 {
    if (args.options.snow != null) {
        const paged = if (args.movie) |kind| kind == .@"spin-svg" or kind == .@"spin-3d" else false;
        if (paged or args.movie == null and format == .svg) return "--snow is laid on pixels: a PNG, a movie or the viewer, not an SVG or the pages of spin-svg and spin-3d";
    }
    if (args.options.draw.look.isWhole() and args.options.see_through != null and !args.html) return "this look has no glass, and gingerbread and velvet show the cartoon as they are: leave out --see-through";
    if (!args.options.draw.look.onlyPixels()) return null;
    const shapes = "this look is of pixels alone: a PNG, a movie or the viewer, not an SVG (but for --svg plain, which has no looks)";
    if (args.movie) |kind| return if (kind == .@"spin-svg" or kind == .@"spin-3d") "this look is of pixels alone: for a page, use --format spin" else null;
    return if (format == .svg and args.options.svg != .plain) shapes else null;
}

/// What `--lamp` cannot be given with, or `null`. `format` is settled.
fn lampRefusal(args: *const Args, format: @TypeOf(args.options.format)) ?[]const u8 {
    if (args.options.lamps.len == 0) return null;
    if (args.html or args.view) return "--lamp lights pictures and movies: the viewer has no lamps";
    if (args.movie) |kind| if (kind == .@"spin-svg" or kind == .@"spin-3d") return "--lamp lights pictures and movies: for a page, use --format spin";
    if (args.movie == null and format != .png) return "--lamp lights pictures of pixels: a PNG or a movie, not an SVG or text";
    return null;
}

/// Why an `--assembly`, `--bend`, `--turn` or `--move` has no structure to be
/// of, or `null`.
fn stepsRefusal(arena: std.mem.Allocator, args: *const Args) !?[]const u8 {
    var assemblies: zdepict.models.Assemblies = .{ .text = args.options.assembly orelse "" };
    while (assemblies.next()) |one| {
        const model = one.model orelse continue;
        if (model > args.with_count + 1) return try std.fmt.allocPrint(arena, "--assembly names #{d}, and there {s} {d} structure{s}", .{ model, if (args.with_count == 0) "is" else "are", args.with_count + 1, if (args.with_count == 0) "" else "s" });
    }
    if (args.options.bends.len > 0 and (args.trajectory != null or args.models)) return "--bend cannot be combined with --trajectory or --models";
    for (args.options.bends) |one| {
        if (one.model > args.with_count + 1) return try std.fmt.allocPrint(arena, "--bend names #{d}, and there {s} {d} structure{s}", .{ one.model, if (args.with_count == 0) "is" else "are", args.with_count + 1, if (args.with_count == 0) "" else "s" });
    }
    for ([_][]const zdepict.models.Step{ args.options.turns, args.options.moves }, [_][]const u8{ "--turn", "--move" }) |steps, option| {
        for (steps) |one| {
            if (args.with_count == 0) return try std.fmt.allocPrint(arena, "{s} places one of several structures: give the others by --with", .{option});
            if (one.model > args.with_count + 1) return try std.fmt.allocPrint(arena, "{s} names #{d}, and there are {d} structures", .{ option, one.model, args.with_count + 1 });
        }
    }
    return null;
}

/// What `--views` cannot be given with, or `null`.
fn viewsRefused(args: *const Args) ?[]const u8 {
    if (args.views == null) return if (args.columns != null) "--columns lays out the sheet of --views" else null;
    if (args.view or args.html) return "--views draws pictures: a viewer turns by itself";
    if (args.movie != null or args.trajectory != null or args.models) return "--views cannot be combined with a movie, --trajectory or --models";
    if (args.list) return "--views cannot be combined with --list";
    if (args.out_dir != null) return if (args.columns != null) "--columns lays out one sheet: use --output, not --out-dir" else null;
    if (args.where != null or args.where_centroid != null or args.where_copies != null or args.where_b != null) return "the --where options place atoms in one picture, not in the sheet of --views";
    if ((args.format orelse .png) == .svg or (args.output != null and std.ascii.endsWithIgnoreCase(args.output.?, ".svg"))) return "the sheet of --views is a PNG: with --out-dir, each view is an SVG of its own";
    return null;
}

/// One panel of a figure: what it draws, and what it came to.
const Pane = struct {
    /// Its letter, or for a figure without letters its number, for
    /// messages.
    name: []const u8,
    /// Its input's stem.
    stem: []const u8,
    args: *Args,
    options: zdepict.Options,
    source: ?[]u8 = null,
    loaded: ?zdepict.Loaded = null,
    out: std.Io.Writer.Allocating,
    image: ?zdepict.Image = null,
    summary: zdepict.Summary = undefined,
    failure: ?anyerror = null,

    const Round = struct {
        gpa: std.mem.Allocator,
        panes: []Pane,
        next: std.atomic.Value(usize) = .init(0),

        fn work(self: *Round) void {
            while (true) {
                const index = self.next.fetchAdd(1, .monotonic);
                if (index >= self.panes.len) return;
                const pane = &self.panes[index];
                pane.draw(self.gpa) catch |err| {
                    pane.failure = err;
                };
            }
        }
    };

    fn draw(self: *Pane, gpa: std.mem.Allocator) !void {
        const loaded = &self.loaded.?;
        switch (self.options.format) {
            .png => {
                const options = try zdepict.centered(gpa, loaded, self.options);
                self.summary = loaded.summary();
                self.image = try zdepict.rasterizeAnnotated(gpa, loaded, zdepict.sized(loaded, options), &self.summary.annotated);
            },
            .svg => self.summary = try zdepict.write(gpa, loaded, &self.out.writer, self.options),
            .text => unreachable,
        }
    }

    fn deinit(self: *Pane, gpa: std.mem.Allocator) void {
        self.out.deinit();
        if (self.image) |*image| image.deinit(gpa);
        if (self.loaded) |*loaded| loaded.deinit();
        if (self.source) |bytes| gpa.free(bytes);
    }
};

/// `zdepict figure`: the panels, each drawn with the options all share
/// and its own, laid out in one PNG or SVG. `list` is the arguments as
/// given, for the options the panels share.
fn drawFigure(io: std.Io, gpa: std.mem.Allocator, arena: std.mem.Allocator, args: *Args, list: []const []const u8) !u8 {
    const count = args.panel_count;
    const why: ?[]const u8 = if (count == 0)
        "figure needs panels: give inputs, or --panel '<input> [options]' for each"
    else if (args.out_dir != null or args.input_list != null)
        "a figure is one picture: give it --output, not --out-dir or --inputs"
    else if (args.views != null or args.movie != null or args.trajectory != null or args.models or args.list or args.html)
        "a figure is made of pictures: not of --views, a movie, --trajectory, --models, --list or a viewer"
    else if (args.where != null or args.where_centroid != null or args.where_copies != null or args.where_b != null)
        "the --where options place atoms in one picture, not in a figure"
    else if (args.with_count > 0)
        "--with draws structures together in one panel: give it in that --panel"
    else
        null;
    if (why) |text| {
        fail(io, "{s}", .{text});
        return Exit.usage_error;
    }
    if (args.format == null) if (args.output) |output| {
        if (std.ascii.endsWithIgnoreCase(output, ".svg")) args.format = .svg;
    };
    const format = args.format orelse .png;
    if (format == .text) {
        fail(io, "a figure is a PNG or an SVG, not text", .{});
        return Exit.usage_error;
    }
    const columns = @min(args.columns orelse views.columnsFor(count), count);
    const gap = gapOf(args);
    const given: [2]?u32 = .{ if (args.sized[0]) args.options.width else null, if (args.sized[1]) args.options.height else null };
    const layout = figure.Layout.of(count, columns, given, gap) orelse {
        fail(io, "the figure is too small for {d} panels in {d} columns, {d} pixels apart", .{ count, columns, gap });
        return Exit.usage_error;
    };
    const letters = lettersOf(args, layout.cell);
    const shared = try cli.sharedOf(arena, list);

    const panes = try arena.alloc(Pane, count);
    var made: usize = 0;
    defer for (panes[0..made]) |*pane| pane.deinit(gpa);
    for (panes, args.panels[0..count], 0..) |*pane, panel, i| {
        var letter_buffer: [32]u8 = undefined;
        const name = if (letters) |l| try arena.dupe(u8, l.of(&letter_buffer, i)) else try std.fmt.allocPrint(arena, "{d}", .{i + 1});
        const own: []const []const u8 = if (panel.spec) (try cli.split(arena, panel.text) orelse {
            fail(io, "panel {s}: a quote is left open in '{s}'", .{ name, panel.text });
            return Exit.usage_error;
        }) else try arena.dupe([]const u8, &.{panel.text});
        if (cli.figureOnlyIn(own)) |option| {
            fail(io, "panel {s}: {s} is of the whole figure: give it outside --panel", .{ name, option });
            return Exit.usage_error;
        }
        const one = try arena.create(Args);
        one.reset();
        one.help = usage;
        one.dpi = args.dpi;
        const tokens = try std.mem.concat(arena, []const u8, &.{ shared, own });
        switch (try cli.parse(one, arena, tokens)) {
            .go => {},
            .usage => |message| {
                fail(io, "panel {s}: {s}", .{ name, message });
                return Exit.usage_error;
            },
            .help, .version => {
                fail(io, "panel {s}: -h and -V are not options of a panel", .{name});
                return Exit.usage_error;
            },
        }
        const refused: ?[]const u8 = if (one.inputs.items.len != 1)
            "give one input in each panel"
        else if (one.view or one.mcp or one.figure or one.views != null or one.movie != null or one.trajectory != null or one.cameras != null or one.models or one.list)
            "a panel is one picture: not a viewer, --views, --cameras, a movie, --trajectory, --models or --list"
        else if (one.where != null or one.where_centroid != null or one.where_copies != null or one.where_b != null)
            "the --where options place atoms in one picture, not in a figure"
        else if (one.depth or one.normals)
            "--depth and --normals go with one picture, not with a figure"
        else
            lampRefusal(one, format) orelse pixelsRefusal(one, format) orelse try stepsRefusal(arena, one);
        if (refused) |text| {
            fail(io, "panel {s}: {s}", .{ name, text });
            return Exit.usage_error;
        }
        var options = one.options;
        options.format = format;
        options.width = layout.cell[0];
        options.height = layout.cell[1];
        options.dpi = null;
        if (letters) |l| options.margin = @max(zdepict.marginOf(options), l.clearance());
        pane.* = .{ .name = name, .stem = stem(one.inputs.items[0]), .args = one, .options = options, .out = .init(gpa) };
        made += 1;
    }

    // Each panel's structure, read.
    for (panes) |*pane| {
        const path = pane.args.inputs.items[0];
        const others = try Others.read(io, arena, pane.args) orelse return Exit.failure;
        if (movie.isForeign(path)) {
            pane.loaded = movie.loadStill(io, gpa, path, pane.options) catch |err| {
                fail(io, "panel {s}: cannot draw {s}: {s}", .{ pane.name, path, @errorName(err) });
                return Exit.failure;
            };
        } else {
            pane.source = input_source.text(gpa, io, path) catch |err| {
                cannotRead(io, path, err);
                return Exit.failure;
            };
            pane.loaded = try others.load(io, gpa, path, pane.source.?, pane.options) orelse return Exit.failure;
            others.report(io, pane.stem, &pane.loaded.?, pane.options.draw.chain_ids, args.verbose);
        }
        warnEmpty(io, gpa, pane.stem, &pane.loaded.?, pane.options, &.{});
    }
    if (args.same_scale) {
        var least = std.math.inf(f32);
        for (panes) |*pane| least = @min(least, zdepict.fittedScale(&pane.loaded.?, pane.options));
        for (panes) |*pane| pane.options.scale = least;
    }

    var round: Pane.Round = .{ .gpa = gpa, .panes = panes };
    const workers = @max(1, @min(args.jobs orelse (std.Thread.getCpuCount() catch 1), count));
    const threads = try arena.alloc(std.Thread, workers - 1);
    var started: usize = 0;
    for (threads) |*thread| {
        thread.* = std.Thread.spawn(.{}, Pane.Round.work, .{&round}) catch break;
        started += 1;
    }
    round.work();
    for (threads[0..started]) |thread| thread.join();
    for (panes) |*pane| {
        if (pane.failure) |err| {
            fail(io, "panel {s}: cannot draw {s}: {s}", .{ pane.name, pane.stem, reason(err) });
            return Exit.failure;
        }
        warnCoords(io, pane.stem, pane.summary);
        warnLegend(io, pane.stem, pane.summary);
    }

    const papers = try arena.alloc(?zdepict.style.Rgb, count);
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    switch (format) {
        .png => {
            const tiles = try arena.alloc(zdepict.Image, count);
            for (tiles, papers, panes) |*tile, *paper, *pane| {
                tile.* = pane.image.?;
                paper.* = zdepict.paperOf(pane.options, tile.look);
            }
            var whole = try figure.compose(gpa, tiles, layout, figure.paperOf(papers), papers, letters);
            defer whole.deinit(gpa);
            whole.dpi = args.dpi;
            try zdepict.writePng(gpa, &out.writer, &whole, args.options.colors);
        },
        .svg => {
            const pictures = try arena.alloc([]const u8, count);
            for (pictures, papers, panes) |*picture, *paper, *pane| {
                picture.* = pane.out.written();
                paper.* = pane.options.background;
            }
            try figure.writeSvg(&out.writer, pictures, layout, figure.paperOf(papers), papers, letters, args.dpi);
        },
        .text => unreachable,
    }
    const code = try emit(io, args, out.written());
    for (panes) |*pane| if (pane.image) |image| warnSurface(io, pane.stem, image.surface_spacing, image.surface_spacing * image.scale);
    if (code != Exit.success or !args.verbose) return code;
    fail(io, "figure: {d} panels in {d} columns, {d} x {d} pixels", .{ count, columns, layout.width, layout.height });
    if (args.dpi) |dpi| fail(io, "figure: {d:.1} x {d:.1} mm at {d} dpi", .{ @as(f32, @floatFromInt(layout.width)) * 25.4 / dpi, @as(f32, @floatFromInt(layout.height)) * 25.4 / dpi, dpi });
    for (panes) |*pane| {
        if (pane.image) |image| {
            fail(io, "panel {s}: {s}, {d} x {d} pixels, {d:.3} pixels per Angstrom", .{ pane.name, pane.stem, image.width, image.height, image.scale });
        } else fail(io, "panel {s}: {s}", .{ pane.name, pane.stem });
    }
    return code;
}

/// Why an input could not be read or drawn, in words where the error's
/// name does not say it.
/// Says how `--bend` laid a structure along a curve, and that what is drawn
/// is no longer what was determined.
fn tellBend(io: std.Io, name: []const u8, one: zdepict.bend.Report) void {
    var buffer: [512]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buffer);
    writeBend(&w, one) catch {};
    fail(io, "{s}: {s}", .{ name, w.buffered() });
    if (one.radius < one.own_radius)
        fail(io, "{s}: warning: the curve bends with a radius of {d:.0} A, less than the {d:.0} A the structure reaches from its axis: its inside runs through itself", .{ name, one.radius, one.own_radius });
}

fn writeBend(w: *std.Io.Writer, one: zdepict.bend.Report) std.Io.Writer.Error!void {
    try w.print("bent along a {s}curve of {d:.0} A", .{ if (one.closed) "closed " else "", one.length });
    if (std.math.isFinite(one.radius)) try w.print(" with a radius of {d:.0} A{s}", .{ one.radius, if (one.closed) "" else " at the least" });
    if (one.closed) try w.print(", each {s} wound by {d:.2} degrees more to make {d:.0} whole turns", .{ if (one.subunits) "subunit" else "residue", one.wound, one.turns });
    try w.writeAll(". The bent coordinates are a drawing, not a determined structure");
}

test "a bend is told, and that it is a drawing" {
    var buffer: [512]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buffer);
    try writeBend(&w, .{ .closed = true, .length = 353.6, .radius = 56.3, .own_radius = 11, .levels = 104, .subunits = false, .wound = -1.385, .turns = 10 });
    try std.testing.expectEqualStrings("bent along a closed curve of 354 A with a radius of 56 A, each residue wound by -1.39 degrees more to make 10 whole turns. The bent coordinates are a drawing, not a determined structure", w.buffered());
}

fn reason(err: anyerror) []const u8 {
    return switch (err) {
        error.SmallMolecule => "it is a small molecule: several files drawn together are structures",
        error.NoHelix => "--bend lays a helix along a curve, and it is none: neither one duplex or helix, nor subunits that lie on one (--assembly may build a filament of them)",
        error.NoSymmetryAxis => "no symmetry axis of the order --along or --upright-axis asks for: no two operators of the assembly, nor two chains of one entity, differ by that turn",
        else => @errorName(err),
    };
}

/// Says that there is no axis of the order `--along` asks for, and which
/// orders there are, so that a ring of six made as two rings of three
/// (which has a three-fold axis and no six-fold one) says what to ask for.
fn noAxis(io: std.Io, gpa: std.mem.Allocator, name: []const u8, sources: []const []const u8, options: zdepict.Options) void {
    const found = zdepict.symmetryFolds(gpa, sources, options) catch {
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
/// `--style-where`, `--hide`, `--show`, `--over`, `--sticks` and `--spotlight`, and
/// `wheres`, those of the
/// `--where` options. So are the chains and the ligands that options name by
/// id and that are not there, and first what the file itself lacks. The exit status is not changed by it.
fn warnEmpty(io: std.Io, gpa: std.mem.Allocator, name: []const u8, loaded: *const zdepict.Loaded, options: zdepict.Options, wheres: []const struct { []const u8, ?[]const u8 }) void {
    warnUnnumbered(io, name, loaded);
    warnPieces(io, name, loaded, options);
    const ids = options.draw.chain_ids;
    const Check = struct {
        fn one(i: std.Io, g: std.mem.Allocator, n: []const u8, l: *const zdepict.Loaded, chain_ids: zdepict.structure.ChainIds, option: []const u8, text: []const u8) void {
            if (text.len == 0) return;
            if (!(zdepict.selectsNothing(g, l, text, chain_ids) catch false)) return;
            // Waters are left out as they are read, and to hide them too is
            // to ask for what is so.
            const waters = zdepict.namesUnreadWaters(l, text);
            if (waters and std.mem.eql(u8, option, "--hide")) return;
            fail(i, "{s}: warning: {s} '{s}' selects nothing{s}", .{ n, option, text, if (waters) ": its waters are read with --waters" else "" });
        }
    };
    for (options.draw.paints) |paint| Check.one(io, gpa, name, loaded, ids, "--paint", paint.selection);
    for (options.draw.style_where) |one| Check.one(io, gpa, name, loaded, ids, "--style-where", one.selection);
    for (options.draw.hide) |one| Check.one(io, gpa, name, loaded, ids, if (one.shown) "--show" else "--hide", one.selection);
    for (options.lamps) |one| Check.one(io, gpa, name, loaded, ids, "--lamp", one.selection);
    Check.one(io, gpa, name, loaded, ids, "--over", options.over);
    Check.one(io, gpa, name, loaded, ids, "--center-on", options.center_on);
    Check.one(io, gpa, name, loaded, ids, "--waters-where", options.waters_where);
    Check.one(io, gpa, name, loaded, ids, "--sticks", options.draw.sticks);
    Check.one(io, gpa, name, loaded, ids, "--spotlight", options.draw.spotlight.selection);
    for (options.annotations.labels) |label| Check.one(io, gpa, name, loaded, ids, "--label", label.selection);
    for (wheres) |where_| {
        if (where_[1]) |text| Check.one(io, gpa, name, loaded, ids, where_[0], text);
    }
    const draw = options.draw;
    var absent: Absent = .{};
    for (draw.chain_colors) |one| absent.check(one.asym, zdepict.namesNoChain(loaded, one.asym, ids, .polymer));
    absent.warn(io, name, "--chain-color", "no polymer chain");
    for (draw.chain_styles) |one| absent.check(one.asym, zdepict.namesNoChain(loaded, one.asym, ids, .any));
    absent.warn(io, name, "--chain-style", "no chain");
    for (draw.hatch_angles) |one| absent.check(one.asym, zdepict.namesNoChain(loaded, one.asym, ids, .any));
    absent.warn(io, name, "--hatch-angle", "no chain");
    for (options.solid) |one| absent.check(one, zdepict.namesNoChain(loaded, one, ids, .polymer));
    absent.warn(io, name, "--solid", "no polymer chain");
    for (draw.ligand_colors) |one| absent.check(one.id, zdepict.namesNoLigand(loaded, one.id));
    absent.warn(io, name, "--ligand-color", "no ligand");
    warnRamp(io, name, loaded, draw);
    warnStrands(io, name, loaded, draw);
}

/// Says that the strands of a helix were to be coloured where there is no
/// helix, or not one of so many strands.
fn warnStrands(io: std.Io, name: []const u8, loaded: *const zdepict.Loaded, draw: zdepict.style.Options) void {
    if (draw.strand_colors.len == 0) return;
    const lattice = switch (loaded.subject) {
        .entry => |*model| model.lattice,
        .compound => null,
    } orelse return fail(io, "{s}: warning: --strand-colors colours nothing: neither the copies of an assembly (--assembly) nor the chains of one entity lie on a helix", .{name});
    const fold = lattice.helix.fold;
    if (draw.strandCount() % fold != 0)
        fail(io, "{s}: warning: --strand-colors colours nothing: this helix has {d} subunits at each height, so its strands are {d}, {d} and so on, not {d}", .{ name, fold, fold, 2 * fold, draw.strandCount() });
}

/// Says that a colour scale was asked for where nothing is coloured by one.
fn warnRamp(io: std.Io, name: []const u8, loaded: *const zdepict.Loaded, draw: zdepict.style.Options) void {
    if (draw.ramp.len == 0 and draw.ramp_range == null) return;
    switch (loaded.subject) {
        .entry => |*model| {
            const own = zdepict.solid.resolveStyle(model, draw.style);
            if (zdepict.style.Scheme.init(draw, model, own).ramped()) return;
            // The putty of a chain or of some residues is coloured so too.
            for (draw.chain_styles) |one| if (one.style) |chosen| {
                if (zdepict.style.Scheme.init(draw, model, chosen).ramped()) return;
            };
            for (draw.style_where) |one| if (one.style) |chosen| {
                if (zdepict.style.Scheme.init(draw, model, chosen).ramped()) return;
            };
        },
        .compound => {},
    }
    fail(io, "{s}: warning: {s} colours nothing: it is for --color bfactor and rainbow", .{ name, if (draw.ramp.len > 0) "--ramp" else "--ramp-range" });
}

/// Says where residues of a polymer are drawn as ligands because the file
/// gives them no place in the sequence.
fn warnUnnumbered(io: std.Io, name: []const u8, loaded: *const zdepict.Loaded) void {
    const model = switch (loaded.subject) {
        .entry => |*model| model,
        .compound => return,
    };
    if (model.unnumbered == 0) return;
    fail(io, "{s}: warning: {d} amino acids or nucleotides are drawn as ligands: their ATOM records have no label_seq_id, which mmCIF leaves out for ligands alone", .{ name, model.unnumbered });
}

/// Says which chains fall to pieces because their residues lie farther apart
/// than bonded ones can, as in a stretched or a coarse model.
fn warnPieces(io: std.Io, name: []const u8, loaded: *const zdepict.Loaded, options: zdepict.Options) void {
    const model = switch (loaded.subject) {
        .entry => |*model| model,
        .compound => return,
    };
    if (!zdepict.solid.resolveStyle(model, options.draw.style).traced()) return;
    var buffer: [512]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buffer);
    var pieces: Pieces = .{};
    for (model.chains) |chain| pieces.add(model.chainId(chain.ordinal, options.draw.chain_ids), chain.residues[0].kind, zdepict.scene.stepsOf(chain));
    if (pieces.steps.long == 0) return;
    pieces.write(&w) catch {};
    fail(io, "{s}: warning: {s}", .{ name, w.buffered() });
}

/// The chains that fall to pieces, for one line of warning.
const Pieces = struct {
    first: []const u8 = "",
    chains: usize = 0,
    limit: f32 = 0,
    steps: zdepict.scene.Steps = .{},

    fn add(self: *Pieces, id: []const u8, kind: zdepict.structure.ResidueKind, steps: zdepict.scene.Steps) void {
        if (!steps.many()) return;
        if (self.chains == 0) self.first = id;
        self.chains += 1;
        self.limit = @max(self.limit, if (kind == .protein) zdepict.scene.protein_break else zdepict.scene.nucleic_break);
        self.steps.all += steps.all;
        self.steps.long += steps.long;
    }

    fn write(self: *const Pieces, w: *std.Io.Writer) std.Io.Writer.Error!void {
        try w.print("chain '{s}'", .{self.first});
        if (self.chains > 1) try w.print(" and {d} more are", .{self.chains - 1}) else try w.writeAll(" is");
        try w.print(" drawn in pieces: {d} of {d} steps from one residue to the next are longer than {d:.1} Angstrom, too long for a bonded pair", .{ self.steps.long, self.steps.all, self.limit });
    }
};

test "chains that fall to pieces are told in one line" {
    var buffer: [512]u8 = undefined;
    var pieces: Pieces = .{};
    pieces.add("A", .protein, .{ .all = 100, .long = 1 });
    try std.testing.expectEqual(@as(usize, 0), pieces.chains);
    pieces.add("B", .protein, .{ .all = 19, .long = 19 });
    var w: std.Io.Writer = .fixed(&buffer);
    try pieces.write(&w);
    try std.testing.expectEqualStrings("chain 'B' is drawn in pieces: 19 of 19 steps from one residue to the next are longer than 4.5 Angstrom, too long for a bonded pair", w.buffered());
    pieces.add("C", .protein, .{ .all = 10, .long = 5 });
    w = .fixed(&buffer);
    try pieces.write(&w);
    try std.testing.expect(std.mem.startsWith(u8, w.buffered(), "chain 'B' and 1 more are drawn in pieces: 24 of 29 steps"));
}

/// The ids one option gives that name nothing, for one line of warning:
/// the first few by name, and how many more there are.
const Absent = struct {
    first: [8][]const u8 = undefined,
    count: usize = 0,

    fn check(self: *Absent, id: []const u8, absent: bool) void {
        if (!absent) return;
        if (self.count < self.first.len) self.first[self.count] = id;
        self.count += 1;
    }

    fn write(self: *const Absent, w: *std.Io.Writer, option: []const u8, what: []const u8) std.Io.Writer.Error!void {
        try w.print("{s} ", .{option});
        const shown = @min(self.count, self.first.len);
        for (self.first[0..shown], 0..) |id, i| try w.print("{s}'{s}'", .{ if (i > 0) ", " else "", id });
        if (self.count > shown) try w.print(" and {d} more", .{self.count - shown});
        try w.print(" {s} {s}", .{ if (self.count > 1) "name" else "names", what });
    }

    /// Says so of `option`, whose ids name `what`, and starts anew.
    fn warn(self: *Absent, io: std.Io, name: []const u8, option: []const u8, what: []const u8) void {
        defer self.count = 0;
        if (self.count == 0) return;
        var buffer: [512]u8 = undefined;
        var w: std.Io.Writer = .fixed(&buffer);
        // Longer than the buffer, it is cut.
        self.write(&w, option, what) catch {};
        fail(io, "{s}: warning: {s}", .{ name, w.buffered() });
    }
};

test "ids that name nothing are told in one line" {
    var buffer: [512]u8 = undefined;
    var absent: Absent = .{};
    absent.check("A", false);
    absent.check("Q", true);
    var w: std.Io.Writer = .fixed(&buffer);
    try absent.write(&w, "--chain-color", "no polymer chain");
    try std.testing.expectEqualStrings("--chain-color 'Q' names no polymer chain", w.buffered());
    for (0..9) |_| absent.check("A#9", true);
    w = .fixed(&buffer);
    try absent.write(&w, "--chain-style", "no chain");
    try std.testing.expectEqualStrings("--chain-style 'Q', 'A#9', 'A#9', 'A#9', 'A#9', 'A#9', 'A#9', 'A#9' and 2 more name no chain", w.buffered());
}

/// Says where a chemical component is drawn from the other set of
/// coordinates than `--component-coords` asks for, which it lacks.
fn warnCoords(io: std.Io, name: []const u8, summary: zdepict.Summary) void {
    if (!summary.coords_fallback) return;
    const drawn = summary.coords orelse return;
    const other: []const u8 = if (drawn == .ideal) "model" else "ideal";
    fail(io, "{s}: warning: the component has no {s} coordinates for every atom: drawn from its {s} ones", .{ name, other, @tagName(drawn) });
}

/// Says where `--legend` has nothing to say of the colouring.
fn warnLegend(io: std.Io, name: []const u8, summary: zdepict.Summary) void {
    if (summary.annotated.no_legend) fail(io, "{s}: warning: --legend has no key for --color residue: twenty colours, one for each amino acid", .{name});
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

/// A picture without one shape in it, and what to give for the side chains
/// of `--sticks`, which are drawn on a ribbon or not at all.
fn warnNothing(io: std.Io, name: []const u8, empty: bool, options: zdepict.Options) void {
    if (!empty) return;
    if (options.draw.sticks.len > 0)
        fail(io, "{s}: warning: nothing is drawn in the picture; --sticks draws side chains on chains that are shown, --style-where '{s}=sticks' residues of a hidden one too", .{ name, options.draw.sticks })
    else
        fail(io, "{s}: warning: nothing is drawn in the picture", .{name});
}

/// The pixels between the points of a coarse surface's grid from which its
/// faces and lumps are plain to see.
const coarse_cell = 10;

/// A surface whose grid is coarse in the picture: a close-up of a large
/// scene, or a scene of parts far apart.
fn warnSurface(io: std.Io, name: []const u8, spacing: f32, cell: f32) void {
    if (spacing <= zdepict.surface.fine or cell < coarse_cell) return;
    fail(io, "{s}: warning: the surface is coarse, sampled every {d:.1} Angstrom ({d:.0} pixels), as one grid holds all of it; --hide what the picture does not need", .{ name, spacing, cell });
}

/// How coarse the grid of a surface is, where it is coarser than usual.
fn reportSurface(io: std.Io, name: []const u8, summary: zdepict.Summary) void {
    if (summary.surface_spacing <= zdepict.surface.fine) return;
    fail(io, "{s}: its surface is sampled every {d:.1} Angstrom, {d:.1} pixels, where a smaller one is every {d:.1}", .{ name, summary.surface_spacing, summary.surface_cell, zdepict.surface.fine });
}

/// The size of a PNG in pixels and its scale, then what it spans in
/// Angstroms at that scale, for a scale bar.
fn reportSize(io: std.Io, name: []const u8, summary: zdepict.Summary) void {
    reportSurface(io, name, summary);
    if (summary.scale <= 0) return;
    fail(io, "{s}: {d} x {d} pixels, {d:.3} pixels per Angstrom", .{ name, summary.width, summary.height, summary.scale });
    if (summary.camera) |camera| {
        const r = camera.rotation;
        const c = camera.center;
        fail(io, "{s}: its view is --camera {d},{d},{d},{d},{d},{d},{d},{d},{d},{d:.3},{d:.3},{d:.3},{d:.4}{s}", .{ name, r[0][0], r[0][1], r[0][2], r[1][0], r[1][1], r[1][2], r[2][0], r[2][1], r[2][2], c[0], c[1], c[2], camera.scale, if (summary.mirror) " --mirror" else "" });
    }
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
    if (summary.helix) |helix| {
        var beside: [48]u8 = undefined;
        fail(io, "{s}: its {d} {s} lie on a {s}-handed helix{s}, {d:.2} Angstrom and {d:.2} degrees from one to the next", .{
            name,
            helix.units,
            if (summary.helix_of_copies) "copies" else "chains of one entity",
            if (helix.twist < 0) "left" else "right",
            if (helix.fold > 1) std.fmt.bufPrint(&beside, ", {d} at each height", .{helix.fold}) catch "" else "",
            helix.rise,
            @abs(helix.twist),
        });
    }
    if (summary.b_by) |by| switch (by) {
        .plddt => fail(io, "{s}: pLDDT coloured in bands at 50, 70 and 90; the residues' values run from {d:.2} to {d:.2}", .{ name, summary.b_seen[0], summary.b_seen[1] }),
        else => if (summary.b_ends) |colors| fail(io, "{s}: B-factors coloured from {d:.2} (#{x:0>6}) to {d:.2} (#{x:0>6}); the residues' values run from {d:.2} to {d:.2}", .{
            name, summary.b_scale[0], zdepict.style.pack(colors[0]), summary.b_scale[1], zdepict.style.pack(colors[1]), summary.b_seen[0], summary.b_seen[1],
        }) else fail(io, "{s}: B-factors coloured from {d:.2} (blue) to {d:.2} (red); the residues' values run from {d:.2} to {d:.2}", .{ name, summary.b_scale[0], summary.b_scale[1], summary.b_seen[0], summary.b_seen[1] }),
    };
}

pub fn main(init: std.process.Init) u8 {
    return program(init) catch |err| {
        if (err != error.Reported) fail(init.io, "{s}", .{@errorName(err)});
        return Exit.failure;
    };
}

fn program(init: std.process.Init) !u8 {
    const io = init.io;
    const gpa = init.gpa;
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    var args: Args = .{ .help = usage };
    var list: std.ArrayList([]const u8) = .empty;
    // Windows hands over one command line, which only the allocating
    // iterator can split; it does the same as the plain one elsewhere.
    var iterator = try std.process.Args.Iterator.initAllocator(init.minimal.args, arena);
    _ = iterator.next();
    while (iterator.next()) |arg| try list.append(arena, arg);
    switch (try cli.parse(&args, arena, list.items)) {
        .go => {},
        .help => {
            try console.out(io, usage);
            return Exit.success;
        },
        .version => {
            try console.out(io, "zdepict " ++ build_options.version ++ "\n");
            return Exit.success;
        },
        .usage => |message| {
            fail(io, "{s}", .{message});
            return Exit.usage_error;
        },
    }
    if (args.mcp) return mcp.serve(io, gpa, init.environ_map);
    if (args.figure) return drawFigure(io, gpa, arena, &args, list.items);
    // `view` writes the viewer to a page of its own and opens it.
    if (args.view) {
        if (args.output != null or args.out_dir != null or args.format != null) {
            fail(io, "view opens a viewer: it takes no --output, --out-dir or --format", .{});
            return Exit.usage_error;
        }
        // Several inputs are shown together.
        if (args.inputs.items.len > 1) {
            const rest = args.inputs.items[1..];
            if (rest.len + args.with_count > args.with.len) {
                fail(io, "view shows {d} structures together at most", .{args.with.len + 1});
                return Exit.usage_error;
            }
            std.mem.copyBackwards([]const u8, args.with[rest.len..][0..args.with_count], args.with[0..args.with_count]);
            @memcpy(args.with[0..rest.len], rest);
            args.with_count += rest.len;
            args.inputs.shrinkRetainingCapacity(1);
        }
        var salt: [4]u8 = undefined;
        io.random(&salt);
        const map = init.environ_map;
        const dir = map.get("TMPDIR") orelse map.get("TEMP") orelse map.get("TMP") orelse "/tmp";
        const name = if (args.inputs.items.len > 0) try fileStem(arena, args.inputs.items[0]) else "viewer";
        args.output = try std.fmt.allocPrint(arena, "{s}{s}zdepict-{s}-{x}.html", .{ dir, if (std.mem.endsWith(u8, dir, "/") or std.mem.endsWith(u8, dir, "\\")) "" else std.fs.path.sep_str, name, salt });
        args.html = true;
    }
    const code = try run(io, gpa, arena, &args, init.environ_map);
    if (!args.view or code != Exit.success) return code;
    const page = args.output.?;
    var opener = mcp.openInBrowser(io, init.environ_map, page) catch |err| {
        fail(io, "the viewer is at {s}, but it could not be opened: {s}", .{ page, @errorName(err) });
        return Exit.failure;
    };
    _ = opener.wait(io) catch {};
    if (args.verbose) fail(io, "viewer: {s}", .{page});
    return Exit.success;
}

/// What the arguments ask for, once they are read.
pub fn run(io: std.Io, gpa: std.mem.Allocator, arena: std.mem.Allocator, args: *Args, environ: *const std.process.Environ.Map) !u8 {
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
    if (figureRefused(args) orelse viewsRefused(args)) |why| {
        fail(io, "{s}", .{why});
        return Exit.usage_error;
    }
    if (args.options.annotations.any() and (args.movie != null or args.trajectory != null or args.models)) {
        fail(io, "--label, --legend and --scale-bar are drawn on pictures, PNG or SVG, and in the viewer: not yet on a movie", .{});
        return Exit.usage_error;
    }
    if (args.models and args.trajectory != null) {
        fail(io, "--models and --trajectory cannot be combined", .{});
        return Exit.usage_error;
    }
    for (inputs) |path| {
        if (molecule.written(path) == null) continue;
        const why = if (args.trajectory != null) "--trajectory" else if (args.models) "--models" else if (args.options.component != null or args.all_components) "--component" else continue;
        fail(io, "{s} goes with a file, not with a molecule written in place of one", .{why});
        return Exit.usage_error;
    }
    if (args.options.superpose and args.with_count == 0) {
        fail(io, "--align lays the structures of --with over the input: give at least one", .{});
        return Exit.usage_error;
    }
    if (try stepsRefusal(arena, args)) |text| {
        fail(io, "{s}", .{text});
        return Exit.usage_error;
    }
    if (args.with_count > 0) {
        const why: ?[]const u8 = if (args.options.component != null or args.all_components)
            "--with cannot be combined with --component"
        else if (inputs.len == 0)
            "--with needs an input to draw its structures with"
        else
            null;
        if (why) |text| {
            fail(io, "{s}", .{text});
            return Exit.usage_error;
        }
        for ([_][]const []const u8{ inputs, args.with[0..args.with_count] }) |paths| for (paths) |path| {
            if (if (molecule.written(path)) |one| one.isStructure() else !movie.isForeign(path)) continue;
            fail(io, "{s} cannot be drawn together with others: --with takes structures in PDBx/mmCIF, BinaryCIF or PDB", .{path});
            return Exit.usage_error;
        };
    }
    if (args.interactive and !args.show) {
        fail(io, "-i turns the picture of show: zdepict show -i <input>", .{});
        return Exit.usage_error;
    }
    if (args.show) {
        const why: ?[]const u8 = if (args.output != null or args.out_dir != null or args.format != null or args.html)
            "show draws in the terminal: it takes no --output, --out-dir or --format"
        else if (inputs.len != 1)
            "show takes one input"
        else if (args.movie != null or args.trajectory != null or args.models or args.views != null or args.list)
            "show draws one picture: not a movie, --views or --list"
        else
            null;
        if (why) |text| {
            fail(io, "{s}", .{text});
            return Exit.usage_error;
        }
    }
    if (camerasRefusal(args)) |text| {
        fail(io, "{s}", .{text});
        return Exit.usage_error;
    }
    if (args.show or args.html or args.movie != null or args.trajectory != null or args.models) if (lampRefusal(args, .png) orelse pixelsRefusal(args, .png)) |text| {
        fail(io, "{s}", .{text});
        return Exit.usage_error;
    };
    if (args.show or args.movie != null or args.trajectory != null or (args.models and !args.html)) if (reliefRefusal(args)) |text| {
        fail(io, "{s}", .{text});
        return Exit.usage_error;
    };
    const others = try Others.read(io, arena, args) orelse return Exit.failure;
    if (args.show) return showInTerminal(io, gpa, args, others, environ);
    if (args.movie != null or args.trajectory != null or args.cameras != null or (args.models and !args.html)) return film(io, gpa, args, others);
    if (inputs.len == 0) {
        if (args.html and args.out_dir == null) return viewer(io, gpa, args, null, others);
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
        break :blk if (std.ascii.endsWithIgnoreCase(output, ".svg")) .svg else if (std.ascii.endsWithIgnoreCase(output, ".txt")) .text else .png;
    };
    if (args.options.format == .text and args.options.annotations.any()) {
        fail(io, "--label, --legend and --scale-bar are drawn on pictures, PNG or SVG: not on text", .{});
        return Exit.usage_error;
    }

    if (reliefRefusal(args) orelse lampRefusal(args, args.options.format) orelse pixelsRefusal(args, args.options.format)) |text| {
        fail(io, "{s}", .{text});
        return Exit.usage_error;
    }

    const dir_path = args.out_dir orelse {
        if (args.html) return viewer(io, gpa, args, inputs[0], others);
        // A picture for a terminal is shown there, not written as bytes.
        const places = args.where != null or args.where_centroid != null or args.where_copies != null or args.where_b != null;
        if (args.output == null and args.format == null and args.views == null and !args.list and !places and
            console.isTty(io)) return showInTerminal(io, gpa, args, others, environ);
        return single(io, gpa, args, others);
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
            const name = if (args.options.component) |id| try std.fmt.allocPrint(arena, "{s}-{s}", .{ stem(path), id }) else try fileStem(arena, path);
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
        .relief = .{ args.depth, args.normals },
        .html = args.html,
        .others = others,
        .views = if (args.views) |text| (try views.parse(arena, text)).? else &.{},
    };
    const cpus = std.Thread.getCpuCount() catch 1;
    const workers = @max(1, @min(args.jobs orelse cpus, jobs.items.len));
    batch.view_workers = @max(1, (args.jobs orelse cpus) / workers);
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
        const each = @max(1, batch.views.len);
        fail(io, "{d} of {d} images written to {s}", .{ (jobs.items.len - failed) * each, jobs.items.len * each, dir_path });
    }
    return if (failed > 0) Exit.failure else Exit.success;
}

/// A movie, or the numbered frames of one.
fn film(io: std.Io, gpa: std.mem.Allocator, args: *const Args, others: Others) !u8 {
    const inputs = args.inputs.items;
    if (inputs.len != 1) {
        fail(io, "{s} takes one input", .{if (args.cameras != null) "--cameras" else "a movie"});
        return Exit.usage_error;
    }
    if (args.with_count > 0 and (args.trajectory != null or args.models)) {
        fail(io, "--with goes with a still structure or a turning one, not with --trajectory or --models", .{});
        return Exit.usage_error;
    }
    if (args.all_components) {
        fail(io, "a movie cannot be combined with --component all", .{});
        return Exit.usage_error;
    }
    var name_buffer: [64]u8 = undefined;
    var request: movie.Request = .{
        .input = inputs[0],
        .others = others.bytes,
        .trajectory = args.trajectory,
        .models = args.models,
        .output = args.output,
        .name = if (molecule.written(inputs[0])) |one| molecule.fileName(&name_buffer, one) else stem(inputs[0]),
        .kind = args.movie orelse .frames,
        .options = args.options,
        .frames_per_second = args.fps,
        .first = args.first,
        .last = args.last,
        .stride = args.stride,
        .superpose = args.superpose,
        .whole = args.whole,
        .smooth = args.smooth_frames,
        .turn_frames = args.turn_frames,
        .spin_fine = args.spin_fine,
        .workers = args.jobs orelse (std.Thread.getCpuCount() catch 1),
    };
    var taken: ?[]cameras.Shot = null;
    defer if (taken) |list| gpa.free(list);
    if (args.cameras) |path| {
        const text = std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(1 << 30)) catch |err| {
            cannotRead(io, path, err);
            return Exit.failure;
        };
        defer gpa.free(text);
        var fault: cameras.Fault = undefined;
        taken = try cameras.parse(gpa, text, &fault) orelse {
            switch (fault.why) {
                .count => |count| fail(io, "{s}: line {d}: a camera is 13 numbers (a rotation row by row, the point in the middle, pixels per Angstrom), or 15 with the width and height, and {d} {s} given", .{ path, fault.line, count, if (count == 1) "is" else "are" }),
                .bad => |wrong| fail(io, "{s}: line {d}: this is no camera: {s}", .{ path, fault.line, wrong orelse "not all of it are numbers" }),
                .shot => fail(io, "{s}: more than {d} cameras", .{ path, cameras.most }),
            }
            return Exit.failure;
        };
        request.cameras = taken.?;
        if (request.cameras.len == 0) {
            fail(io, "{s}: no camera in it", .{path});
            return Exit.failure;
        }
        if (args.movie != null) for (request.cameras, 1..) |one, number| {
            if (one.size == null) continue;
            fail(io, "{s}: camera {d} has a size of its own: the frames of a movie are all --width by --height", .{ path, number });
            return Exit.failure;
        };
        // The chains keep one order, as the first camera sees them.
        request.options.camera = request.cameras[0].camera;
        request.relief = .{ args.depth, args.normals };
        if (args.depth) fail(io, "each .depth.png says in itself what its greys stand for (Near, Far): it is not the same for all", .{});
    }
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
        initial.orders = packed_.orders;
        var page: std.Io.Writer.Allocating = .init(gpa);
        defer page.deinit();
        try html.write(&page.writer, packed_.data, &.{}, packed_.frames, initial);
        if (args.verbose) fail(io, "{s}: {d} frames, {d} bytes", .{ stem(inputs[0]), packed_.count, page.written().len });
        return emit(io, args, page.written());
    }
    var out_dir: ?std.Io.Dir = null;
    defer if (out_dir) |*dir| dir.close(io);
    if (request.kind.isSpin() and (args.trajectory != null or args.models)) {
        fail(io, "--format {s} turns a still structure, not --trajectory or --models", .{@tagName(request.kind)});
        return Exit.usage_error;
    }
    if (request.kind == .@"spin-svg") {
        // The looks an SVG has are traced from one view of the structure.
        switch (args.options.draw.look) {
            .sticker, .silhouette, .cutout, .ascii => |look| {
                fail(io, "--format spin-svg cannot draw --look {s}: use --format {s}", .{ @tagName(look), if (look == .ascii) "spin" else "spin-3d" });
                return Exit.usage_error;
            },
            else => {},
        }
    }
    if (request.kind == .@"spin-3d") {
        // What the viewer's painter of the moving view has not.
        const o = &args.options;
        const left_out: ?[]const u8 = if (o.draw.look == .pixel)
            "--look pixel"
        else if (o.draw.look == .ascii)
            "--look ascii"
        else if (o.draw.look == .sticker and o.see_through != null)
            "--see-through with --look sticker"
        else if (o.fill != 1)
            "--fill"
        else if (o.glow != 1)
            "--glow"
        else if (o.saturation != 1)
            "--saturation"
        else if (o.dots_angle != 45)
            "--dots-angle"
        else if (o.hatch_lines != 1)
            "--hatch-lines"
        else
            null;
        if (left_out) |name| {
            fail(io, "--format spin-3d cannot draw {s}: use --format spin", .{name});
            return Exit.usage_error;
        }
    }
    if (request.kind == .spin and 360 % args.turn_frames != 0) {
        fail(io, "--format spin names its frames after whole degrees: --frames has to divide 360", .{});
        return Exit.usage_error;
    }
    if (request.kind == .frames or (request.kind.isSpin() and args.out_dir != null)) {
        request.out_path = args.out_dir;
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
        if (request.kind.isSpin()) {
            fail(io, "--format {s} writes a folder: use --out-dir", .{@tagName(request.kind)});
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
            error.Surface => fail(io, "--format spin-svg cannot draw a surface: use --format spin-3d", .{}),
            error.OneModel => fail(io, "{s} has one model only", .{inputs[0]}),
            error.FileNotFound => fail(io, "cannot make the movie: FileNotFound (the input, the trajectory, or ffmpeg for mp4, webm and spin)", .{}),
            error.Reported => {},
            error.NoHelix => fail(io, "cannot draw {s}: {s}", .{ inputs[0], reason(err) }),
            error.NoSymmetryAxis => if (input_source.text(gpa, io, inputs[0])) |text| {
                defer gpa.free(text);
                noAxis(io, gpa, inputs[0], &.{text}, args.options);
            } else |_| fail(io, "{s}: {s}", .{ inputs[0], reason(err) }),
            else => fail(io, "cannot make the movie from {s}: {s}", .{ inputs[0], @errorName(err) }),
        }
        return Exit.failure;
    };
    for (others.shown, 0..) |other, i| {
        if (report_.apart.isSet(i)) Others.leftApart(io, stem(inputs[0]), other);
    }
    warnNothing(io, stem(inputs[0]), report_.empty, args.options);
    for (report_.bends, 0..) |bent, i| if (bent) |one| tellBend(io, if (i == 0) stem(inputs[0]) else others.shown[i - 1], one);
    if (args.verbose) fail(io, "{s}: {d} frames, {d} bytes", .{ stem(inputs[0]), report_.frames, report_.bytes });
    return Exit.success;
}

/// Whether a picture of `source` and `others`, as they are on disk, could
/// be drawn; says why where not. A viewer of a file that cannot be read
/// shows nothing, and says so only once it is opened.
fn readable(io: std.Io, gpa: std.mem.Allocator, name: []const u8, source: []const u8, others: Others, options: zdepict.Options, orders: ?*std.Io.Writer) !bool {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const text = zdepict.input.decode(arena, source) catch |err| {
        fail(io, "cannot read {s}: {s}", .{ name, @errorName(err) });
        return false;
    };
    var plain = others;
    const bytes = try arena.alloc([]const u8, others.bytes.len);
    for (others.bytes, others.names, bytes) |one, other, *to| to.* = zdepict.input.decode(arena, one) catch |err| {
        fail(io, "cannot read {s}: {s}", .{ other, @errorName(err) });
        return false;
    };
    plain.bytes = bytes;
    var loaded = try plain.load(io, gpa, name, text, options) orelse return false;
    defer loaded.deinit();
    plain.report(io, stem(name), &loaded, options.draw.chain_ids, false);
    if (orders) |w| {
        if (loaded.subject == .entry) try zdepict.dictionary.write(gpa, &loaded.subject.entry, w);
    }
    return true;
}

/// What a page calls a molecule that was written as SMILES, and what it
/// asks for when it makes a link to it.
fn nameMolecule(initial: *html.Initial, buffer: *[80]u8, path: []const u8) void {
    const one = molecule.written(path) orelse return;
    var name: [64]u8 = undefined;
    initial.name = std.fmt.bufPrint(buffer, "{s}{s}", .{ molecule.fileName(&name, one), one.extension() }) catch unreachable;
    initial.id = path;
}

/// The HTML viewer, holding `path`'s file when there is one.
fn viewer(io: std.Io, gpa: std.mem.Allocator, args: *const Args, path: ?[]const u8, others: Others) !u8 {
    // The file goes in as it is on disk; the viewer decompresses it.
    const data: []u8 = if (path) |p|
        input_source.raw(gpa, io, p) catch |err| {
            cannotRead(io, p, err);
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
    var shown: [80]u8 = undefined;
    if (path) |p| nameMolecule(&initial, &shown, p);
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
        if (!try readable(io, gpa, path.?, found.text, .{}, one, null)) return Exit.failure;
        var out: std.Io.Writer.Allocating = .init(gpa);
        defer out.deinit();
        try html.write(&out.writer, found.text, &.{}, "", initial);
        return emit(io, args, out.written());
    }
    var orders_buffer: [html.most_orders]u8 = undefined;
    var orders: std.Io.Writer = .fixed(&orders_buffer);
    if (path) |p| {
        if (!try readable(io, gpa, p, data, others, args.options, &orders)) return Exit.failure;
    }
    initial.orders = orders.buffered();
    initial.with = others.shown;

    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    try html.write(&out.writer, data, others.bytes, "", initial);
    return emit(io, args, out.written());
}

fn emit(io: std.Io, args: *const Args, bytes: []const u8) !u8 {
    if (args.output) |output| {
        std.Io.Dir.cwd().writeFile(io, .{ .sub_path = output, .data = bytes }) catch |err| {
            fail(io, "cannot write {s}: {s}", .{ output, @errorName(err) });
            return Exit.failure;
        };
    } else {
        try console.out(io, bytes);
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

/// The text of the input of `show`: its file, or, where there is no such
/// file and it is a PDB ID, the entry fetched from RCSB.
fn shownText(io: std.Io, gpa: std.mem.Allocator, path: []const u8, verbose: bool) ![]u8 {
    return input_source.text(gpa, io, path) catch |err| {
        if (err != error.FileNotFound or !fetch.isPdbId(path)) return err;
        var buffer: [64]u8 = undefined;
        if (verbose) fail(io, "fetching {s}", .{fetch.urlOf(&buffer, path)});
        const bytes = fetch.entry(gpa, io, path) catch |fetched| {
            switch (fetched) {
                error.NotFound => fail(io, "{s} is no file, and RCSB has no entry {s}", .{ path, path }),
                else => fail(io, "{s} is no file, and the entry could not be fetched from {s}: {s}", .{ path, fetch.urlOf(&buffer, path), @errorName(fetched) }),
            }
            return error.Reported;
        };
        defer gpa.free(bytes);
        return zdepict.input.decode(gpa, bytes);
    };
}

/// One input drawn in the terminal, sized to it, the best way it has
/// (`terminal.zig`): `zdepict show`, or a picture written to a terminal.
fn showInTerminal(io: std.Io, gpa: std.mem.Allocator, args: *const Args, others: Others, environ: *const std.process.Environ.Map) !u8 {
    const path = args.inputs.items[0];
    const source = shownText(io, gpa, path, args.verbose) catch |err| {
        cannotRead(io, path, err);
        return Exit.failure;
    };
    defer gpa.free(source);
    var loaded = try others.load(io, gpa, path, source, args.options) orelse return Exit.failure;
    defer loaded.deinit();
    others.report(io, stem(path), &loaded, args.options.draw.chain_ids, args.verbose);

    const stdout = std.Io.File.stdout();
    const tty = stdout.isTty(io) catch false;
    if (builtin.os.tag == .windows and tty) stdout.enableAnsiEscapeCodes(io) catch {};
    const color = terminal.colorOf(environ);
    if (args.interactive) {
        if (!tty) {
            fail(io, "show -i draws on a terminal: standard output is none", .{});
            return Exit.usage_error;
        }
        interact.run(io, gpa, environ, &loaded, zdepict.sized(&loaded, args.options), stem(path), color) catch |err| switch (err) {
            error.Unsupported => {
                fail(io, "show -i is not available on this system: zdepict show draws the picture once", .{});
                return Exit.usage_error;
            },
            error.NotATerminal => {
                fail(io, "show -i reads keys from a terminal: standard input is none", .{});
                return Exit.usage_error;
            },
            else => |e| return e,
        };
        return Exit.success;
    }
    // Asked for, a way is written whatever standard output is; else what is
    // not a terminal has plain characters.
    const forced = args.terminal != null and args.terminal.? != .auto;
    const mode: cli.Terminal = if (forced)
        args.terminal.?
    else if (!tty or color == .none or args.options.draw.look == .ascii)
        .ascii
    else
        terminal.detect(environ);
    const size = terminal.sizeOf(environ);
    // A line for the prompt after the picture, and one to spare.
    const rows = @max(size.rows -| 2, 4);
    var options = args.options;
    // Fitted to the terminal, and cut to what is drawn.
    options.trim = true;
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    var summary = loaded.summary();
    switch (mode) {
        .auto => unreachable,
        .ascii => {
            const columns = options.columns orelse size.columns;
            options.columns = null;
            options.format = .text;
            options.text_color = if (tty or forced) color else .none;
            const cell: u32 = @intFromFloat(zdepict.ascii.default_cell);
            options.width = columns * cell;
            options.height = rows * cell * 2;
            summary = try zdepict.write(gpa, &loaded, &out.writer, options);
        },
        .braille => {
            const shown = zdepict.sized(&loaded, options);
            var drawn = try zdepict.sceneOf(gpa, &loaded, shown);
            defer drawn.deinit(gpa);
            try zdepict.braille.write(gpa, &out.writer, &drawn, .{
                .columns = options.columns orelse size.columns,
                .rows = rows,
                .color = if (color == .none) .truecolor else color,
                .dark = terminal.isDark(environ),
            });
            summary.style = drawn.style;
        },
        .blocks => {
            // Drawn four times as large each way and shrunk, so that each
            // half block is the mean of what it covers.
            const k = 4;
            options.width = size.columns * k;
            options.height = rows * 2 * k;
            var image = try zdepict.rasterizeAnnotated(gpa, &loaded, zdepict.sized(&loaded, options), &summary.annotated);
            defer image.deinit(gpa);
            const small = try terminal.shrink(gpa, image.rgba, image.width, image.height, k);
            defer gpa.free(small.rgba);
            try terminal.writeBlocks(&out.writer, small.rgba, small.width, small.height, if (color == .none) .truecolor else color);
        },
        .kitty, .iterm, .sixel => {
            const cell: [2]u32 = if (size.cell_width > 0 and size.cell_height > 0) .{ size.cell_width, size.cell_height } else terminal.guessed_cell;
            // At most 3000 pixels wide; a cell then holds fewer of them.
            const wide = size.columns * cell[0];
            const shrunk = @min(1, 3000 / @as(f32, @floatFromInt(wide)));
            const per_column = @as(f32, @floatFromInt(cell[0])) * shrunk;
            options.width = @intFromFloat(@as(f32, @floatFromInt(wide)) * shrunk);
            options.height = @intFromFloat(@as(f32, @floatFromInt(rows * cell[1])) * shrunk);
            if (mode == .sixel) {
                var image = try zdepict.rasterizeAnnotated(gpa, &loaded, zdepict.sized(&loaded, options), &summary.annotated);
                defer image.deinit(gpa);
                try terminal.writeSixel(gpa, &out.writer, image.rgba, image.width, image.height);
            } else {
                options.format = .png;
                var png: std.Io.Writer.Allocating = .init(gpa);
                defer png.deinit();
                summary = try zdepict.write(gpa, &loaded, &png.writer, options);
                const columns: u32 = @max(1, @as(u32, @intFromFloat(@ceil(@as(f32, @floatFromInt(summary.width)) / per_column))));
                if (mode == .kitty) {
                    try terminal.writeKitty(&out.writer, png.written(), columns);
                } else {
                    try terminal.writeIterm(&out.writer, png.written(), columns);
                }
            }
        },
    }
    try stdout.writeStreamingAll(io, out.written());
    warnLegend(io, stem(path), summary);
    if (args.verbose) fail(io, "{s}: shown as {s} in a terminal of {d} x {d} characters", .{ stem(path), @tagName(mode), size.columns, size.rows });
    return Exit.success;
}

/// One input to one output file or to standard output.
fn single(io: std.Io, gpa: std.mem.Allocator, args: *const Args, others: Others) !u8 {
    const path = args.inputs.items[0];
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    // Where `--where` finds its atoms.
    var places: std.Io.Writer.Allocating = .init(gpa);
    defer places.deinit();
    var summary: zdepict.Summary = undefined;
    var relief: ?zdepict.Relief = null;
    defer if (relief) |*kept| kept.deinit(gpa);
    if (args.list) {
        const source = input_source.text(gpa, io, path) catch |err| {
            cannotRead(io, path, err);
            return Exit.failure;
        };
        defer gpa.free(source);
        // The waters are read to be counted.
        var listed = args.options;
        listed.waters = true;
        var loaded = try others.load(io, gpa, path, source, listed) orelse return Exit.failure;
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
        summary = try drawPicture(io, gpa, &loaded, args, &out.writer, &relief);
        try writePlaces(gpa, &loaded, args, &places.writer);
        warnEmpty(io, gpa, stem(path), &loaded, args.options, &wheresOf(args));
    } else {
        const source = input_source.text(gpa, io, path) catch |err| {
            cannotRead(io, path, err);
            return Exit.failure;
        };
        defer gpa.free(source);
        var loaded = try others.load(io, gpa, path, source, args.options) orelse return Exit.failure;
        defer loaded.deinit();
        others.report(io, stem(path), &loaded, args.options.draw.chain_ids, args.verbose);
        summary = try drawPicture(io, gpa, &loaded, args, &out.writer, &relief);
        summary.component = null;
        try writePlaces(gpa, &loaded, args, &places.writer);
        warnEmpty(io, gpa, stem(path), &loaded, args.options, &wheresOf(args));
    }

    if (args.output) |output| {
        std.Io.Dir.cwd().writeFile(io, .{ .sub_path = output, .data = out.written() }) catch |err| {
            fail(io, "cannot write {s}: {s}", .{ output, @errorName(err) });
            return Exit.failure;
        };
        if (relief) |*kept| writeRelief(io, gpa, .cwd(), output, kept, .{ args.depth, args.normals }) catch |err| {
            if (err == error.Reported) return Exit.failure;
            return err;
        };
    } else {
        try console.out(io, out.written());
    }
    warnCut(io, stem(path), summary);
    warnSurface(io, stem(path), summary.surface_spacing, summary.surface_cell);
    warnNothing(io, stem(path), summary.empty, args.options);
    warnCoords(io, stem(path), summary);
    warnLegend(io, stem(path), summary);
    if (args.verbose and args.views == null) report(io, stem(path), summary, out.written().len);
    if (places.written().len > 0) try console.out(io, places.written());
    return Exit.success;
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

test "any number of chains may share one style or colour" {
    var text: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer text.deinit();
    for (1..601) |i| try text.writer.print("{s}{d}", .{ if (i > 1) "," else "", i });
    try text.writer.writeAll("=#ff0000,Z=#00ff00");
    var args: Args = .{};
    try std.testing.expect(apply(&args, "--chain-color", text.written()));
    const given = args.options.draw.chain_colors;
    try std.testing.expectEqual(@as(usize, 601), given.len);
    try std.testing.expectEqualStrings("1", given[0].asym);
    try std.testing.expectEqualStrings("600", given[599].asym);
    try std.testing.expectEqual([3]u8{ 255, 0, 0 }, given[599].rgb);
    try std.testing.expectEqual([3]u8{ 0, 255, 0 }, given[600].rgb);
}

test "a refused value too long to read is cut, and the reason is still told" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var args: Args = .{};
    var value: [1405]u8 = undefined;
    for (value[0..1400], 0..) |*c, i| c.* = if (i % 2 == 0) 'A' else ',';
    @memcpy(value[1400..], "B=red");
    const message = (try cli.parse(&args, arena.allocator(), &.{ "--chain-color", &value })).usage;
    try std.testing.expect(message.len < 400);
    try std.testing.expect(std.mem.indexOf(u8, message, "B=red (1405 characters); 'red' is not a colour") != null);
}

test "--cameras is told apart from what it cannot go with" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    for ([_]struct { []const []const u8, bool }{
        .{ &.{ "x.cif", "--cameras", "c.txt", "--out-dir", "d" }, true },
        .{ &.{ "x.cif", "--cameras", "c.txt" }, false },
        .{ &.{ "x.cif", "--cameras", "c.txt", "--out-dir", "d", "--views", "six" }, false },
        .{ &.{ "x.cif", "--cameras", "c.txt", "--out-dir", "d", "--models" }, false },
        .{ &.{ "x.cif", "--cameras", "c.txt", "--out-dir", "d", "--camera", "1,0,0,0,1,0,0,0,1,0,0,0,5" }, false },
        .{ &.{ "x.cif", "--cameras", "c.txt", "--out-dir", "d", "--format", "spin" }, false },
    }) |case| {
        const args = try arena.allocator().create(Args);
        args.reset();
        try std.testing.expect(try cli.parse(args, arena.allocator(), case[0]) == .go);
        try std.testing.expectEqual(case[1], camerasRefusal(args) == null);
    }
}

test "a --camera of too few or too many numbers is told how many it takes" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const takes = "invalid value for --camera: it takes 13 numbers (a rotation row by row, the point in the middle, pixels per Angstrom), and ";
    for ([_][2][]const u8{
        .{ "1,0,0,0,1,0,0,0,1", takes ++ "9 are given" },
        .{ "5", takes ++ "1 is given" },
        .{ "1,0,0,0,1,0,0,0,1,0,0,0,1,1", takes ++ "14 are given" },
        .{ "1,0,0,0,1,0,0,0,x,0,0,0,1", "invalid value for --camera: 1,0,0,0,1,0,0,0,x,0,0,0,1" },
        .{ "1,0,0,0,1,0,0,0,-1,0,0,0,1", "invalid value for --camera: 1,0,0,0,1,0,0,0,-1,0,0,0,1; the first nine are a mirror image and no rotation: the rows are left-handed, and the third has to be the first cross the second. Turn the signs of the third row round (--mirror flips a finished picture)" },
        .{ "1,0,0,2,0,0,0,0,1,0,0,0,1", "invalid value for --camera: 1,0,0,2,0,0,0,0,1,0,0,0,1; the first nine are no rotation: its three rows have to stand square to one another, and one has no length or lies in the plane of the others" },
        .{ "1,0,0,0,1,0,0,0,1,0,0,0,0", "invalid value for --camera: 1,0,0,0,1,0,0,0,1,0,0,0,0; each has to be finite, and the 13th, the pixels per Angstrom, above 0" },
        .{ "1,0,0,0,1,0,0,0,1,0,0,0,2000", "invalid value for --camera: 1,0,0,0,1,0,0,0,1,0,0,0,2000; the 13th number, the pixels per Angstrom, is at most 1000" },
    }) |case| {
        var args: Args = .{};
        try std.testing.expectEqualStrings(case[1], (try cli.parse(&args, arena.allocator(), &.{ "--camera", case[0] })).usage);
    }
}

test "a number out of range is refused with the range, as the help gives it" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    for ([_][3][]const u8{
        .{ "--outline", "8.1", "invalid value for --outline: 8.1; it takes a number from 0 to 8" },
        .{ "--dots", "9", "invalid value for --dots: 9; it takes a number from 0.2 to 5" },
        .{ "--ramp", "#fff", "invalid value for --ramp: #fff; it takes 2 to 32 colours, such as '#ffe98a,#d8280c'" },
        .{ "--ramp", "#fff,red", "invalid value for --ramp: #fff,red; 'red' is not a colour: give one as #rgb or #rrggbb, such as #d04a4a" },
        .{ "--strand-colors", "0:#fff", "invalid value for --strand-colors: 0:#fff; it takes colours, or how many strands there are (1 to 360), a colon and colours, such as '5:#d3142a,#ffffff'" },
        .{ "--strand-colors", "5:#fff,red", "invalid value for --strand-colors: 5:#fff,red; 'red' is not a colour: give one as #rgb or #rrggbb, such as #d04a4a" },
        .{ "--move", "2=1,2,3", "invalid value for --move: 2=1,2,3; it takes the number of a structure and Angstroms along x, y and z, such as '#2=40,0,0'" },
        .{ "--assembly", "#2", "invalid value for --assembly: #2; it takes an assembly's id, or with the number of a structure before it that of one alone, such as '#2=1'" },
        .{ "--bend", "round", "invalid value for --bend: round; it takes ring, an angle of up to 360 degrees, or two or more points such as '0,0 50,20 100,0'; with '#2=' before it, for the second structure" },
        .{ "--turn", "#2=90", "invalid value for --turn: #2=90; it takes the number of a structure and degrees about x, y and z, such as '#2=0,0,90'" },
        .{ "--pixel-columns", "3", "invalid value for --pixel-columns: 3; it takes a whole number from 4 to 2000" },
        .{ "--pixel-colors", "#fff,red", "invalid value for --pixel-colors: #fff,red; 'red' is not a colour: give one as #rgb or #rrggbb, such as #d04a4a" },
        .{ "--over-style", "surface", "invalid value for --over-style: surface" },
        .{ "--ramp-range", "9,3", "invalid value for --ramp-range: 9,3; it takes a low and a higher number, such as 10,60" },
        .{ "--lighting", "noon", "invalid value for --lighting: noon; it takes usual, dusk, candle or night" },
        .{ "--metal", "tin", "invalid value for --metal: tin; it takes gold, silver, copper or bronze" },
        .{ "--lamp", ":HEM", "invalid value for --lamp: :HEM; it takes a selection and a colour, such as ':HEM=#ff9a3c'" },
        .{ "--lamp-reach", "0", "invalid value for --lamp-reach: 0; it takes Angstroms, 1 to 500" },
        .{ "--light", "up", "invalid value for --light: up; it takes where the light comes from: x,y,z (right, up, toward the reader), or left or right, top or bottom, front or back, joined as in top-left" },
        .{ "--second-light-strength", "2", "invalid value for --second-light-strength: 2; it takes a number from 0 to 1" },
        .{ "--shade-color", "blue", "invalid value for --shade-color: blue; 'blue' is not a colour: give one as #rgb or #rrggbb, such as #d04a4a" },
        .{ "--see-through", "2", "invalid value for --see-through: 2; it takes a number from 0 to 1" },
    }) |case| {
        var args: Args = .{ .help = usage };
        try std.testing.expectEqualStrings(case[2], (try cli.parse(&args, arena.allocator(), case[0..2])).usage);
    }
    // The ends of every range of the help are taken.
    var some: usize = 0;
    for (cli.valued) |name| {
        const ends = cli.rangeIn(usage, name) orelse continue;
        some += 1;
        for (ends) |end| {
            var args: Args = .{};
            try std.testing.expect(apply(&args, name, end));
        }
    }
    try std.testing.expect(some > 20);
}

test "lights by name are under the options given, and a candle has its own background" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const cases = [_]struct { []const []const u8, ?zdepict.style.Rgb }{
        .{ &.{ "--lighting", "candle" }, zdepict.light.Named.candle.background() },
        .{ &.{ "--background", "#ffffff", "--lighting", "candle" }, .{ 255, 255, 255 } },
        .{ &.{ "--lighting", "candle", "--background", "none" }, null },
        .{ &.{ "--lighting", "dusk" }, null },
    };
    for (cases) |case| {
        var args: Args = .{ .help = usage };
        try std.testing.expectEqual(cli.Parsed.go, try cli.parse(&args, arena.allocator(), case[0]));
        try std.testing.expectEqual(case[1], args.options.background);
        try std.testing.expect(args.options.draw.lighting.color != null);
    }
    var args: Args = .{ .help = usage };
    _ = try cli.parse(&args, arena.allocator(), &.{ "--light-color", "#010203", "--lighting", "dusk" });
    try std.testing.expectEqual(zdepict.style.Rgb{ 1, 2, 3 }, args.options.draw.lighting.color.?);
}

test "a lamp is lit at night, and only where pixels are drawn" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const lamp = [_][]const u8{ "--lamp", "/A:HEM=#ff9a3c", "--lamp-reach", "40" };
    var args: Args = .{ .help = usage };
    _ = try cli.parse(&args, arena.allocator(), &lamp);
    try std.testing.expectEqualStrings("/A:HEM", args.options.lamps[0].selection);
    try std.testing.expectEqual(@as(f32, 40), args.options.lamp_reach);
    try std.testing.expectEqual(zdepict.light.Named.night.background(), args.options.background);
    try std.testing.expect(lampRefusal(&args, .png) == null);
    try std.testing.expect(lampRefusal(&args, .svg) != null);
    try std.testing.expect(lampRefusal(&args, .text) != null);

    const cases = [_]struct { []const []const u8, bool }{
        .{ &.{ "--format", "html" }, true },
        .{ &.{ "--format", "spin-3d" }, true },
        .{ &.{ "--format", "spin-svg" }, true },
        .{ &.{ "--format", "spin" }, false },
        .{ &.{ "-o", "turn.mp4" }, false },
    };
    for (cases) |case| {
        var other: Args = .{ .help = usage };
        _ = try cli.parse(&other, arena.allocator(), try std.mem.concat(arena.allocator(), []const u8, &.{ &lamp, case[0] }));
        try std.testing.expectEqual(case[1], lampRefusal(&other, .png) != null);
    }
    var snowy: Args = .{ .help = usage };
    _ = try cli.parse(&snowy, arena.allocator(), &.{ "--snow", "#f1f7fd" });
    try std.testing.expect(pixelsRefusal(&snowy, .svg) != null and pixelsRefusal(&snowy, .png) == null);
    var folded: Args = .{ .help = usage };
    _ = try cli.parse(&folded, arena.allocator(), &.{ "--look", "velvet", "--rime" });
    try std.testing.expect(folded.options.rime and pixelsRefusal(&folded, .svg) != null and pixelsRefusal(&folded, .png) == null);
    try std.testing.expectEqual(zdepict.style.Style.surface, folded.options.draw.style);
    try std.testing.expectEqual(@as(f32, 3.5), folded.options.draw.surface_smooth);
    var iced: Args = .{ .help = usage };
    _ = try cli.parse(&iced, arena.allocator(), &.{ "--look", "gingerbread" });
    try std.testing.expectEqual(zdepict.style.ColorBy.chain, iced.options.draw.color);
    try std.testing.expectEqual(zdepict.style.Ligands.none, iced.options.draw.ligands);
    var glassy: Args = .{ .help = usage };
    _ = try cli.parse(&glassy, arena.allocator(), &.{ "--look", "knit", "--see-through", "0.4" });
    try std.testing.expect(pixelsRefusal(&glassy, .png) != null);
    var cast: Args = .{ .help = usage };
    _ = try cli.parse(&cast, arena.allocator(), &.{ "--look", "metal", "--metal", "copper" });
    try std.testing.expect(pixelsRefusal(&cast, .svg) != null and pixelsRefusal(&cast, .png) == null);
    var day: Args = .{ .help = usage };
    _ = try cli.parse(&day, arena.allocator(), &.{ "--lamp", ":HEM=#ff9a3c", "--lighting", "usual" });
    try std.testing.expect(day.options.background == null and day.options.draw.lighting.color == null);
}

test "a style is given to a selection after its last equals sign, and a later one is over an earlier one" {
    var args: Args = .{};
    try std.testing.expect(apply(&args, "--style-where", "b>=70=surface"));
    try std.testing.expect(apply(&args, "--style-where", "/A:40-60=atoms"));
    const arg = "--style-where=:10-20 & @CA=sticks";
    try std.testing.expect(apply(&args, nameOf(arg), arg[nameOf(arg).len + 1 ..]));
    const given = args.options.draw.style_where;
    try std.testing.expectEqual(@as(usize, 3), given.len);
    try std.testing.expectEqualStrings("b>=70", given[0].selection);
    try std.testing.expectEqual(@as(?zdepict.style.Style, .surface), given[0].style);
    try std.testing.expectEqualStrings("/A:40-60", given[1].selection);
    try std.testing.expectEqual(@as(?zdepict.style.Style, .atoms), given[1].style);
    try std.testing.expectEqualStrings(":10-20 & @CA", given[2].selection);
    try std.testing.expectEqual(@as(?zdepict.style.Style, .sticks), given[2].style);
    // No style, a style that is none, hidden (that is --hide), and a text
    // that is not a selection are refused.
    try std.testing.expect(!apply(&args, "--style-where", "/A"));
    try std.testing.expect(!apply(&args, "--style-where", "/A=hidden"));
    try std.testing.expect(!apply(&args, "--style-where", "/A=ribbons"));
    try std.testing.expect(!apply(&args, "--style-where", "/A:(=sticks"));
    try std.testing.expect(!apply(&args, "--style-where", "=sticks"));
    try std.testing.expectEqual(@as(usize, 3), args.options.draw.style_where.len);
}

test "--hide and --show keep their order, and take only a selection" {
    var args: Args = .{};
    try std.testing.expect(apply(&args, "--hide", "/A:1-50"));
    try std.testing.expect(apply(&args, "--show", ":HEM"));
    try std.testing.expect(apply(&args, "--hide", "within 5 of :HEM"));
    try std.testing.expect(!apply(&args, "--hide", "/A:("));
    try std.testing.expect(!apply(&args, "--show", ""));
    const given = args.options.draw.hide;
    try std.testing.expectEqual(@as(usize, 3), given.len);
    try std.testing.expectEqualStrings("/A:1-50", given[0].selection);
    try std.testing.expect(!given[0].shown and given[1].shown and !given[2].shown);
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
    _ = mcp;
    _ = views;
    _ = terminal;
    _ = interact;
    _ = fetch;
    _ = figure;
}
