# Command line

```bash
zdepict -o 4hhb.png 4hhb.cif.gz
```

The format follows the output file's extension, and the same input and
options always give the same bytes.

An option's value is the next argument or all that follows the first
`=`: `--rotate 10,20,30` is `--rotate=10,20,30`.

This page is about what goes in and how to run it. The options for the
picture have pages of their own, and `zdepict --help` prints them all.

| Page | Options for |
|---|---|
| [Styles](styles.md) | cartoon, surface, sticks and the rest; ligands, waters, see-through surfaces, assemblies |
| [Selections and colours](selections.md) | naming chains, residues and atoms; colours, `--paint`, `--spotlight` |
| [Looks](looks.md) | comic, hatch, neon and the rest, and what adjusts them |
| [View and labels](view.md) | turning, zooming, scale; labels, print size, figures of several panels |
| [Formats and movies](formats.md) | PNG or SVG, movies, web pages, the viewer page |

<details><summary>The full text of --help</summary>

```text
Usage: zdepict [options] <input>...
       zdepict view [options] [<input>]
       zdepict show [options] <input>
       zdepict figure [options] [<input>]... [--panel '<input> [options]']...
       zdepict mcp

Draws biomolecular structures and small molecules as 2D images.
Input is PDBx/mmCIF, BinaryCIF, PDB format or GROMACS .gro for a
structure, and a Chemical Component Dictionary file, SDF or molfile,
MOL2 or XYZ for a small molecule; any of them may be compressed with
gzip or Zstandard. The format is told from the content.
In place of a file, smiles:CCO is a molecule written as SMILES, given a
3D shape, and smiles2d:CCO the same drawn flat. A name may follow the
SMILES after a space: 'smiles:CCO ethanol'. dna:GATTACA is a straight,
ideal B-DNA duplex of that sequence, a structure as from a file.

zdepict view opens the input in the viewer, in the browser: turn it,
choose how it is drawn, and save pictures or the command that makes
them. Without an input the viewer waits for a file to be dropped on
it. The options that say how to draw are where it starts from.

zdepict show draws the input in the terminal, sized to it: as an image
where the terminal shows images (kitty, Ghostty, iTerm2, WezTerm, or
sixel), else as coloured lines of Braille dots, else in characters
(--look ascii). An input that is no file but a PDB ID, such as 4hhb,
is fetched from RCSB. Without --output, a picture written to a
terminal is shown the same way. zdepict show -i draws it in Braille
over the whole terminal, to turn with the arrow keys (or h j k l),
roll with , and ., zoom with + and -, reset with r and quit with q.

zdepict figure lays several pictures out as the panels of one figure,
PNG or SVG, each with its letter: an input given alone is drawn with
the options given outside the panels, and --panel '<input> [options]'
with its own options as well (see Figures below).

zdepict mcp is the same viewer shared with an AI assistant: a Model
Context Protocol server for the assistant's program to start, which
opens structures, runs the viewer's commands and looks at the picture
in the page the user has open.

An option's value follows it as the next argument or after '=':
--rotate 10,20,30 and --rotate=10,20,30 are the same.

Output:
  -o, --output <file>     Write the image here (default: standard output)
      --out-dir <dir>     Write one image per input into this directory,
                          named after the input. Required with several
                          inputs or several components. With --views,
                          one for each view.
      --inputs <file>     Read more input paths from this file, one per
                          line
  -j, --jobs <n>          Draw this many images at once (default: one per
                          processor)
      --format <name>     png, svg, text, html, gif, apng, mp4, webm,
                          spin, spin-svg or spin-3d
                          (default: from the output file's extension,
                          .txt for text, else png). text is the
                          characters of --look ascii, in colour when
                          written to a terminal. html is a
                          self-contained viewer: drag to turn, change
                          style and look, save PNG. Without an input
                          it is an empty viewer to drop files on.
                          gif, apng, mp4 and webm are movies, and
                          spin, spin-svg and spin-3d turntables for a
                          web page (below).
      --width <px>        Image width (default: 800)
      --height <px>       Image height (default: 600)
      --size <size>       Width and height at once, for print: 85mm,
                          85x60mm, or the same in cm, in or px (the
                          default unit). Without a height, it is
                          three quarters of the width. In mm, cm or
                          in, the pixels are counted at --dpi
      --dpi <n>           Pixels to the inch (default with --size in
                          mm, cm or in: 300). A PNG records it and an
                          SVG is given its width and height in mm.
                          The labels are then 7 pt and the lines
                          widen with the picture (--scale-lines), so
                          that it prints alike at any resolution
      --svg <kind>        How an SVG is drawn: shaded, with the light,
                          shadows and lines of a PNG as shapes; chains,
                          the same with a named group for each chain and
                          ligand; or plain, flat shapes in a smaller file
                          (default: shaded; the looks silhouette,
                          cutout and ascii have a drawing of their own)
      --background <hex>  Background colour such as '#ffffff', or
                          'none' for a transparent one in every look
                          (default: transparent, or the look's own
                          paper for blueprint, chalk, neon, cyber,
                          hatch, line, engraving and ascii)
      --terminal <mode>   How show draws in the terminal: auto, kitty,
                          iterm, sixel, braille, blocks (half blocks)
                          or ascii (default: auto, the best the
                          terminal is known to have from TERM,
                          TERM_PROGRAM and the like). NO_COLOR leaves
                          ascii uncoloured; COLORFGBG tells braille a
                          light background.
  -i, --interactive       With show: turn and zoom the picture with
                          keys until q (Braille, macOS and Linux)

What to draw:
      --assembly <id>     Draw this biological assembly instead of the
                          deposited coordinates. '#2=<id>' is that of
                          the first --with alone, and '#1=<id>' of the
                          input; may be repeated
      --with <file>       Draw this structure together with the input;
                          may be repeated. Each is coloured apart
                          (--color model) and drawn where its file
                          has it. The input is #1, the first of these
                          #2: '#2/A' selects chain A of it, and 'A#2'
                          or '*#2' names its chain A or all its
                          chains in --chain-color and --chain-style
      --align             Lay each structure of --with over the input,
                          by the chains whose sequences and secondary
                          structure are most alike. -v says how well
                          they fit. For one that is to be measured,
                          align the files beforehand
      --bend <curve>      Lay a duplex, a helix or a filament along a
                          curve: 'ring', closed with a whole number of
                          turns; an arc of this many degrees; or the
                          curve through two or more points, such as
                          '0,0 50,20 100,0', scaled to its length and
                          closed if the last is the first. '#2=ring'
                          bends the first --with. The bent coordinates
                          are a drawing, not a determined structure
      --turn <#n>=<x,y,z> Turn the n-th of the structures drawn together
                          (#1 the input, #2 the first --with) by these
                          degrees about the x, y and z axes of the
                          coordinates, in that order, about its own
                          middle, such as '#2=0,0,90'. May be repeated
      --move <#n>=<x,y,z> Move it by these Angstroms along the axes of
                          the coordinates, such as '#2=40,0,0', after
                          every --turn and --align. May be repeated
      --component <id>    Draw this chemical component of a dictionary
                          file, or 'all' for every one (default: the
                          first)
      --component-coords <set>
                          ideal or model: which coordinates of a
                          chemical component's definition to draw;
                          where any atom lacks them, the other set,
                          with a warning (default: ideal)
      --hydrogens         Keep the hydrogens of a small molecule
      --altloc <id>       Of a residue or ligand with alternate
                          positions, draw this one where it has it
                          (default: the first in the file, as A); a
                          water or ligand placed at another alone is
                          left out. Also by selection, such as
                          '/B:165-176=B,:2PG=A'

Drawing:
      --style <name>      auto, cartoon, backbone, putty, sticks, balls,
                          atoms, residues, surface or hidden (default:
                          auto;
                          auto draws very large structures coarser).
                          backbone is one tube per chain, putty the
                          same tube made thicker where B-factors are
                          higher, sticks and balls draw every atom's
                          bonds, surface the molecular surface.
                          hidden draws no chain but what
                          --style-where and --chain-style name, and
                          the ligands, such as --style hidden
                          --style-where ':94,96,119=sticks'.
      --backbone-scale <0.2-5>
                          Multiply the radius of the tube of the
                          backbone style (and of --within backbone),
                          such as 0.3 for fine filaments (default: 1)
      --surface-smooth <0.5-6>
                          How smooth the surface is: higher melts the
                          atoms into fewer, rounder lobes (a small
                          protein keeps a handful even at 6), 0.5
                          follows the atoms closely (default: 1)
      --helix <name>      ribbon or cylinder: how a cartoon draws
                          helices (default: ribbon)
      --nucleic <name>    rods, slabs or rings: how the bases of a
                          nucleic acid are drawn (default: rods; rings
                          fills the sugar and the rings of each base)
      --nucleic-scale <0.2-5>
                          Multiply the thickness of the nucleic acid of a
                          cartoon, backbone tubes and bases alike: 1.6
                          keeps DNA bold in a small picture (default: 1)
      --color <name>      auto, chain, entity, ss, rainbow, plddt,
                          element, bfactor, hydrophobicity, residue
                          or model
                          (default: auto; chain for several chains,
                          rainbow for one, element for sticks and
                          balls, bfactor for putty, model with
                          --with)
      --ramp <hex,...>    Colours of your own for the scale of --color
                          bfactor and rainbow, two or more, from its low
                          end to its high one, evenly spaced, such as
                          '#ffe98a,#ff8a12,#d8280c'
      --ramp-range <low>,<high>
                          What the ends of that scale stand for, with or
                          without --ramp: values of the B-factor column
                          for bfactor (default: the entry's mean, two
                          standard deviations either side), residue
                          numbers for rainbow (default: the ends of each
                          chain). What lies beyond has the end's colour
      --palette <name>    default, pastel, vivid, earth or colorblind
      --chain-color <id>=<hex>
                          Give a chain a colour of its own, such as
                          'A=#d04a4a'. Several may be given, also as
                          'A=#d04a4a,B=#4a7cd0' or 'A,B=#d04a4a' (also
                          'A+B=#d04a4a'), and the id '*' is every
                          chain not named. Of an assembly, 'A#2' is
                          the second copy of A alone (--list names
                          them), and 'S*' every chain whose id starts
                          with S: an id is over such a pattern, and of
                          two that fit the later counts. All this goes
                          for --chain-style and --solid too.
      --ring-colors <hex,...>
                          Colour the chains, of every copy, by their
                          order round the axis of --along or
                          --upright-axis (else the one the picture
                          looks along), seen down it, clockwise from
                          the top (standing up: from the chain
                          nearest the viewer, clockwise from above),
                          the list over again past its end, such as
                          '#d04a4a,#c8c8c8'; --chain-color is over it
      --copy-colors <hex,...>
                          Colour the chains of an assembly by their
                          copy, the first colour for copy 1 (--list
                          numbers them), the list over again past its
                          end; --chain-color and --ring-colors are
                          over it
      --strand-colors [<n>:]<hex,...>
                          Colour the copies of a helical assembly by its
                          strands, seen as a helix of n strands (an
                          n-start helix; without n, as many as there are
                          colours), such as '5:#d3142a,#ffffff'. The first
                          colour is for the strand of copy 1, the list
                          over again past its end. Without an assembly it
                          is the chains of one entity that are ordered.
                          --chain-color and --ring-colors are over it
      --chain-style <id>=<name>
                          Draw a chain in a style of its own, or not at
                          all with 'hidden', such as 'A=surface' or
                          'A=sticks,C=hidden'; 'E,H=surface' (or
                          'E+H=surface') gives two chains one style.
                          'ligands-only' hides a chain but not its
                          ligands, and the id '*' is every chain not
                          named.
      --style-where <selection>=<name>
                          Draw the residues a selection names in a
                          style of their own, over their chain's,
                          such as 'b>=70=surface' or
                          '/A:40-60=sticks'. A chain's runs of one
                          style meet where they join. May be given
                          several times; a later one is over an
                          earlier one.
      --hide <selection>  Do not draw the residues a selection names,
                          polymer or ligand, such as '/A:1-50',
                          ':SO4,PEG' or '~(within 8 of :HEM)'
      --show <selection>  Draw again what an earlier --hide left out,
                          such as --hide all --show '/A | :HEM'.
                          --hide and --show may be given several
                          times; a later one is over an earlier one
      --see-through <0..1>
                          Draw the surface this opaque over the rest,
                          so that what it hides shows through, such
                          as 0.35 (PNG)
      --glass <hex>       With --see-through: the surface in this one
                          colour, whatever the chains under it have
      --glass-shade <0-1> With --see-through: how far the surface is
                          shaded; 0 is its colour alone, an even veil
                          with its outline (default: 1)
      --glass-rim <0-1>   With --see-through: make the surface clearer
                          face-on and opaque where it turns away, as
                          glass and water are; 1 leaves the middle
                          nearly clear (default: 0)
      --glass-rim-color <hex>
                          With --glass-rim: the colour the surface
                          turns to where it turns away, such as white
                          for a lit rim (default: its own colour)
      --glass-ink <hex>   With --see-through: the colour of the
                          surface's outline, such as a light one on a
                          dark background
      --ligands-over      With --see-through: draw the ligands over the
                          surface, in their own colours undimmed
      --over <selection>  With --see-through: draw these residues over
                          the surface too, as sticks in their own
                          colours, such as ':CRO'
      --over-style <style>
                          With --over: the style of those residues, such
                          as cartoon; with --over polymer and
                          --see-through 1 the fold lies on an opaque
                          surface (default: sticks)
      --over-color <hex>  With --over: those residues in this one colour
                          (--paint is over it)
      --over-scale <0.2-5>
                          With --over: multiply the radius of those
                          sticks, or of a backbone's tubes; --ligand-scale
                          and --backbone-scale do not apply to them
                          (default: 1)
      --within <style>    With --see-through: also draw the chains of
                          the surface in this style under it, such as
                          cartoon
      --solid <ids>       With --see-through: keep the surface of these
                          chains opaque, under the glass of the others,
                          such as 'A,B'
      --chain-ids <name>  label or auth: which id those two and a
                          selection name a chain by, the file's own
                          (label_asym_id, the default) or the authors'
                          (auth_asym_id, the one papers use). A PDB
                          file has one id.
      --sticks <selection>
                          Draw the side chains of these residues, such
                          as '/A:57,102,195' or 'within 5 of :HEM'
      --paint <selection>=<hex>
                          Colour these atoms, over any colouring,
                          such as '/A:10-20=#d04a4a' (a ribbon or
                          tube takes it for the whole residue). A
                          selection with an atom or element term
                          paints exactly those atoms; one of whole
                          residues, their carbon atoms. May be given
                          several times; a later one is over an
                          earlier one.
                          A selection is /chain, :number, :from-to
                          (:52A with an insertion code) or :NAME, @atom,
                          joined as in '/A:10-20@CA'; all, protein,
                          nucleic, polymer, ligand, ion or hetero;
                          helix, strand or coil; 'element O'; 'within <A>
                          of <selection>'; and ~ (not), & (and), | (or)
                          with parentheses, as in 'protein & @CA'.
                          Names take wildcards, * and ?, as '@O*' or
                          '/S*'. /A is the label chain id (unless
                          --chain-ids auth), :30-280 the author's
                          residue numbers.
                          A selection that selects nothing is warned
                          of on standard error.
      --spotlight <selection>
                          Keep the colours of these residues and let the
                          rest fade to pale grey, the less the nearer it
                          is to them, such as ':HEM' or '/A'. Dark looks
                          and backgrounds fade it to dark
      --spotlight-reach <0-20>
                          How far the light reaches past them, in
                          Angstroms; 0 stops it at their edge
                          (default: 8)
      --spotlight-dim <0-1>
                          How far the rest fades (default: 1)
      --ligand-carbon <hex>
                          Colour of the ligands' carbon atoms
                          (default: grey)
      --ligand-color <id>=<hex>,...
                          One colour for each whole ligand with this
                          chemical component id, such as
                          'HEM=#ff3030,BCL=#30ff80', over
                          --ligand-carbon and the element colours
      --element-color <E=hex,...>
                          Colours of elements where atoms are coloured
                          by element, e.g. 'C=#f4c9a8,O=#ff7a90'; '*'
                          names every element not listed, so
                          '*=#ff5fa2' draws a molecule in one colour
      --ligands <name>    auto (ball and stick), sticks, spheres or
                          none
      --ligand-scale <0.2-5>
                          Multiply the radius of the ligands' sticks
                          and spheres, so that ions are small stars or
                          bold dots (default: 1)
      --water-scale <0.2-5>
                          Multiply the radius of the waters' balls in
                          place of --ligand-scale, so that they are
                          fine beads beside bold ions (default: that)
      --waters            Draw the water of a crystal structure (HOH),
                          each oxygen a small ball, as a ligand
      --waters-within <A> Draw only the waters this near a polymer atom,
                          such as 3.5 for those buried and in the first
                          shell, without the bulk (implies --waters)
      --waters-where <selection>
                          Draw only the waters a selection selects,
                          such as 'within 5 of :HEM' or
                          ':2001-2010' (implies --waters)
      --waters-buried     Draw only the buried waters, those with no
                          surface a 1.4 A probe can reach past the
                          other atoms (implies --waters; with
                          --waters-within and --waters-where, a water
                          must pass all)
      --links <name>      Bonds between residues, from struct_conn: all,
                          covalent (no metal coordination) or none
                          (default: all)
      --pocket <A>        Draw the side chains of the residues this many
                          A or nearer to a ligand, such as 4 (default:
                          0, none)
      --smooth <n>        Loop smoothing passes, 0-8 (default: 1)
      --ss <source>       auto, file or compute: where helices and
                          strands come from: the file's records, and
                          geometry for the chains they leave out; the
                          records alone; or geometry alone (default:
                          auto)
      --reassign-ss       The same as --ss compute
      --along <n>         Look down an n-fold symmetry axis, such as 5
                          for the five-fold axis of a virus, in place
                          of the automatic view: from the --assembly
                          operators, else from chains of one entity
      --upright           Stand the longest extent up the picture, its
                          thinner end up, in place of across it; with
                          --along, the longest extent across the axis
      --upright-axis <n>  Stand an n-fold symmetry axis up the picture,
                          found as for --along; with --along of
                          another order, the picture is only turned
                          about its centre (of the same order, it is
                          an error)
      --upright-end <end> thin or thick: the end that --upright puts
                          up (implies it; default: thin); with
                          --upright-axis, the end of the axis
      --lengthwise        Lay the longest extent across the picture,
                          the end --upright-end names to the right
                          (implies --upright)
      --rotate <x,y,z>    Turn the automatic view by these degrees about
                          the picture's x, y and z axes, in that order
      --camera <list>     Give the view outright instead of the automatic
                          one: 13 numbers, the rows of a rotation (the
                          picture's x, y and z axes in the structure's
                          coordinates), the point at the picture's
                          middle and the pixels per Angstrom, such as
                          1,0,0,0,1,0,0,0,1,10,5,20,8. The add-ons for
                          ChimeraX and PyMOL write it; --rotate, --zoom
                          and --pan apply after it (PNG)
      --cameras <file>    Draw a picture for each camera in this file,
                          one a line as --camera takes it, its numbers
                          parted by commas or blanks; the input is read
                          once, and its surface made once. --out-dir
                          numbers them (4hhb-00001.png), and there a
                          line may end with a width and a height of its
                          own; --output x.mp4, .webm, .gif or .apng
                          makes them a movie. Lines that start with # are
                          passed over. -v gives the camera of a picture
      --views <list>      Draw several views in one go, all at one
                          scale: front, right, back, left, top,
                          bottom or corner; six for the first six;
                          a number for that many round the upright
                          axis; or turns such as y30x-20. Each
                          starts from the view the other options
                          give, such as 'front,top' or '8'.
                          --output puts them on one PNG, each
                          --width by --height; --out-dir writes
                          each to a file, such as 4hhb-front.png
      --columns <n>       Columns of that one PNG, or of the panels of
                          a figure (default: what leaves the fewest
                          places empty). --letters, --letter-size,
                          --letter-place, --letter-style and --gap
                          lay the views out as a figure's panels
      --mirror            Flip the finished view left for right: a
                          mirror image, of the wrong handedness
      --zoom <factor>     Enlarge about the centre (default: 1)
      --pan <x,y>         Move the picture right and down by these parts
                          of its width and height, such as 0.1,-0.05,
                          after --zoom: in parts of the picture as it
                          is written, not of the unzoomed one
                          (default: 0,0)
      --center-on <selection>
                          Put the centre of the atoms of a selection
                          at the middle of the picture, at any
                          --zoom, such as ':HEM' (--pan then moves
                          it from there; PNG)
      --scale <px/A>      Draw at this many pixels per Angstrom instead
                          of fitting the picture: pictures drawn with
                          one scale can be laid side by side (to lay
                          shots of one entry over one another, use
                          --keep-frame)
      --keep-frame        Fit the picture to the whole entry, whatever
                          is hidden, so that pictures of its parts
                          lie over one another; it leaves the room
                          every look needs, so a shot of the whole is
                          a few per cent smaller than without it
      --steady            Fit the picture to the sphere round the
                          structure, as the viewer does, rather than
                          to what is drawn, so that its scale is the
                          same from any side; the viewer's Command
                          writes it, to draw what the page shows
      --trim              Make a PNG only as large as what is drawn and
                          its margin; --width and --height are then
                          the most it may be
      --trim-margin <px>  The margin --trim leaves around what is drawn,
                          its ink and its shadow; 0 for none (default:
                          20)

Labels:
      --label <selection>[=<text>][@<x>,<y>]
                          Name what a selection names in the
                          picture, with a leader line: each residue,
                          as His87 or HEM; each chain where it names
                          chains alone (/A), each structure where
                          it names structures alone (#2). The text
                          after = replaces the name; @x,y puts the
                          label's middle that far from what it
                          names, in letter heights, x right and y
                          down, else it goes where it covers least.
                          May be given again, such as
                          --label '/A:87=proximal His'
      --label-size <size> Size of the letters, in pixels or, with
                          --dpi, such as 8pt or 3mm (default: 7pt
                          with --dpi, else what fits the picture, 18
                          in one 800 by 600)
      --label-color <hex> Colour of the labels, the legend, the
                          scale bar and the letters of panels
                          (default: dark, or light on a dark
                          background)
      --legend <corner>   What the colours stand for, in a corner:
                          top-left, top-right, bottom-left or
                          bottom-right; or x,y, each 0 to 1, for
                          its top left as parts of the width and
                          height
      --scale-bar <A>     A bar this many Angstroms long at the
                          bottom left, or auto for a round length
      --scale-bar-at <corner>
                          Where the scale bar goes: a corner, or x,y
                          as for --legend (implies --scale-bar auto)

Figures:
  In zdepict figure, --output, --format, --size, --width, --height,
  --dpi, --columns, --jobs, --verbose and the options below are of the
  figure as a whole; every other option is given to each panel. The
  panels share the figure's size; without one each is 800 by 600, and
  with a width alone three quarters as high as it is wide.
      --panel <input and options>
                          One panel: an input and the options it
                          alone is drawn with, in one argument, such
                          as --panel '1abc.cif --look comic'. May be
                          given again; an input given alone is a
                          panel too, in the order given
      --gap <size>        Space between the panels, in pixels or, with
                          --dpi, such as 2mm (default: 0)
      --letters <form>    How the panels are lettered: A, a, (a), A.
                          or other text whose first A or a counts
                          up; none for no letters (default: A)
      --letter-size <size>
                          Size of the letters, in pixels or, with
                          --dpi, such as 10pt (default: 10pt with
                          --dpi, else what fits a panel)
      --letter-place <corner>
                          top-left, top-right, bottom-left or
                          bottom-right (default: top-left). What a
                          panel draws keeps clear of its letter
      --letter-style <style>
                          bold or plain (default: bold)
      --same-scale        Draw every panel at one scale, the largest
                          at which each one fits, so that the panels
                          can be compared: one --scale-bar holds for
                          all. A panel's --zoom enlarges it past it

Movies:
  -t, --trajectory <file> Play this trajectory (.xtc, .trr, .dcd or
                          AMBER NetCDF .nc) on the input's atoms. The
                          input may then also be .gro or .prmtop.
                          Without a trajectory a movie turns the
                          structure once around. With --out-dir and
                          png or svg, numbered frames are written;
                          with html, a viewer that plays the frames.
      --models            Play the models of the input, such as an NMR
                          ensemble, as its trajectory. (The HTML
                          viewer does so by itself.)
      --fps <n>           Frames per second (default: 20)
      --first <n>         First frame of the trajectory (default: 1)
      --last <n>          Last frame (default: the last one)
      --stride <n>        Draw every n-th frame (default: 1)
      --no-align          Do not superpose the frames on the first
      --no-whole          Leave the molecules the periodic box has cut
                          in pieces. They are put together where the
                          trajectory has a box
      --smooth-frames <n> Average each drawn frame with its neighbours,
                          n frames in all (an odd number), to calm a
                          jittery simulation (default: 1, none)
      --frames <n>        Frames of a full turn (default: 72)
      --spin-fine <deg>   With --format spin, draw a frame for every
                          degree this far to either side of the first
                          view (default: 45; 180 for all the turn)

  --format spin --out-dir <dir> writes a turntable for a web page: the
  frames as WebP with a transparent background (made by ffmpeg),
  zdepict-spin.js, which plays them as a <zdepict-spin> element that
  rocks, turns toward the pointer and turns when dragged, and a page
  that shows it. --format spin-svg writes the shapes of an SVG in place
  of the frames, for the element to paint: a far smaller file, sharp at
  any size and without steps, that looks as --svg plain does. It has no
  looks, surfaces or labels, and needs no ffmpeg. --format spin-3d writes
  the solid geometry, which the element draws with WebGL as the HTML
  viewer draws its moving view: shaded, in every look but those of
  pixels alone and ascii, surfaces and glass included.

PNG, and an SVG that is shaded:
      --look <name>       auto, toon, flat, soft, sketch, comic, hatch,
                          blueprint, chalk, neon, cyber, sticker,
                          silhouette, cutout, line, contour, papercut,
                          stained, engraving, origami, wagara, pixel,
                          metal, glaze, lantern, velvet, gingerbread,
                          knit or ascii (default: auto; toon for
                          cartoons, flat otherwise).
                          sticker adds a white border around the whole
                          shape; silhouette is flat shapes; cutout is cut
                          paper, a clear gap where one part passes in
                          front of another. line is outlines alone, in
                          an SVG strokes; contour is a map with a line
                          along each level of depth; papercut is sheets
                          of paper laid by depth; stained is stained
                          glass; engraving is lines that bend over the
                          form, as on a banknote; origami is folded
                          paper in flat faces; wagara gives each chain a
                          pattern of Japanese textiles, told apart
                          without colour too. metal is cast in --metal;
                          glaze is soft under a clear coat; lantern is
                          lit from within, on a dark background; velvet
                          is a smooth surface in a deep colour with its
                          cartoon laid on it; gingerbread is a biscuit
                          in the shape of the structure, iced in the
                          colours of its chains, with the cartoon piped
                          on it in white; knit is stocking stitch in a
                          few colours: these are of pixels alone, not
                          in an SVG. ascii is characters: a
                          ramp of them for tone and - _ / | \ for
                          edges, set in Noto Sans Mono in a PNG and as
                          rows of text in an SVG, on dark paper.
      --metal <name>      What the metal look is cast in: gold, silver,
                          copper or bronze (default: gold)
      --rime              A white frost along the edges of the velvet
                          look, for a dark background
      --ascii-columns <n> Columns of characters of the ascii look
                          (default: one for every 8 pixels of the
                          width; the rows follow from the height)
      --outline <0-8>     Ink width in pixels, and of cutout the width of
                          the gaps; 0 for none (default: the look's own,
                          1.4 for most). --scale-lines widens it with
                          the picture
      --outline-color <hex>
                          Colour of the outline in every look, untinted
                          (default: the look's own ink, tinted as
                          --ink-tint says)
      --detail <0.1-10>   How readily a step in depth is inked: 2 draws
                          lines at half the step, 0.5 at twice it
                          (default: 1)
      --ink-tint <0-1>    How much an outline, and a line of hatch,
                          takes the colour of what it lies on; 0 is
                          plain dark ink (default: 0.45)
      --contrast <0-4>    Depth of the shading by light: 0 is flat
                          colour (and no lines of hatch), 1 the look's
                          own (default: 1)
      --gloss <0-5>       Strength of the highlight; 0 is matt
                          (default: 1)
      --light <from>      Where the light comes from: left or right,
                          top or bottom, front or back, joined as in
                          top-left or bottom-right-back, or x,y,z,
                          a direction: right, up and toward the
                          reader, such as -1,0.2,0.3 for a raking
                          light. The drop shadow falls away from it
      --light-color <hex> Colour of the light, on what it falls on, in
                          the toon, soft, sticker, sketch, flat,
                          pixel and wagara looks (default: white)
      --shade-color <hex> Colour of the shade in the same looks, such
                          as '#4d6bd1' for the blue of dusk
                          (default: none; it only darkens)
      --second-light <from>
                          A second light, from where --light says, that
                          fills what the first leaves in the shade
      --second-light-color <hex>
                          Its colour, where the light has one
                          (default: white)
      --second-light-strength <0-1>
                          How far it lights the shade (default: 0.6)
      --lighting <name>   Lights that go together: dusk is a warm light
                          and a blue shade; candle a warm light from
                          below and a little blue from above, on a
                          dark background; night a dim blue one, on a
                          dark background; usual the light as it is.
                          Any of the options above is over it. Best
                          in the soft and toon looks
      --snow <hex>        A colour settled on what faces up in the
                          picture, such as '#f1f7fd' for snow or
                          '#7a9a3a' for moss; in the looks that take
                          the colours of the light and in metal, but
                          not in an SVG
      --lamp <selection>=<hex>  Atoms that shine in a colour and light
                          what is around them, such as
                          ':HEM=#ff9a3c'; repeatable. With
                          --lighting night unless another is given;
                          --glow sets the halo. In PNG and movies,
                          and the looks that take the colours of
                          the light
      --lamp-reach <1-500>  How far the light of a lamp reaches, in
                          Angstroms (default: 25)
      --saturation <0-5>  Strength of the colours: 1 is the look's own.
                          sketch, hatch and chalk keep more of the
                          colour as it rises (default: 1)
      --scale-lines       Take --outline as the width in a picture 800
                          pixels wide, and widen it with the picture;
                          the dots of comic and the lines of hatch
                          and engraving grow with it
      --fill <0-8>        How heavily the chalk, neon and cyber looks
                          fill their shapes, as a multiple of their own
                          (default: 1); 2 is clearly brighter
      --dots <0.2-5>      Multiply the size of the dots of the comic
                          look, apart from --contrast (default: 1)
      --dots-color <hex>  Colour of the dots of the comic look
                          (default: a darker shade of what they lie
                          on); with it --contrast sets how far the
                          dots spread
      --dots-angle <deg>  Angle of the rows of the comic look's dots
                          (default: 45)
      --dots-pure         Draw the comic look in two tones: the colour
                          as given, and dots of solid ink (or
                          --dots-color, which then outlines too),
                          without shading, gloss or depth fade
      --hatch-lines <0.2-5>
                          Multiply the spacing of the lines of the
                          hatch and engraving looks, and the size of
                          the patterns of wagara; 0.5 is twice as fine
                          (default: 1)
      --hatch-color <hex> Colour of the lines of the hatch and engraving
                          looks, and of their outline unless
                          --outline-color is given (default: the ink's,
                          tinted as --ink-tint says; for engraving a
                          dark shade of what they lie on), or of the
                          figures of wagara (default: pale, or on a
                          pale chain dark)
      --hatch-paper <hex> The paper the shapes of the hatch and engraving
                          looks are printed on, which their colour tints
                          (default: the background)
      --hatch-invert      Lay the hatch look's lines in the light
                          instead of the shade: give a light
                          --hatch-color on a dark --background
      --hatch-angle <deg> Angle of the hatch look's first set of
                          lines; the second crosses it and the third
                          runs 45 degrees below it (default: 45).
                          Also by chain, as --chain-color names them,
                          such as 'A=30,B=120' ('*' every chain not
                          named)
      --pixel-columns <4-2000>
                          Of the pixel look: so many squares across the
                          picture (default: 110 along its shorter side, or
                          a little more); of knit, stitches (default: 96)
      --pixel-aspect <0.25-4>
                          Of the pixel look: how many times as wide as
                          high a square is, such as 1.3 for a knitted
                          stitch (default: 1; a stitch of knit is 1.25)
      --pixel-colors <hex,...>
                          Of the pixel look: only these colours, up to 64,
                          each square in the nearest; the background keeps
                          its own (default: 28 of the picture's); of knit,
                          the yarns (default: 16)
      --levels <2-40>     Levels of depth of the contour look (default:
                          16), or sheets of the papercut look (default:
                          7)
      --glow <0-8>        Reach of the glow of the neon, cyber and lantern
                          looks, as a multiple of their own; 0 is none
                          (default: 1)
      --no-shadow         No drop shadow
      --occlusion <0-3>   Contact shadows: darkens what lies behind its
                          surroundings; 0 for none (default: 1)
      --fog <0-1>         Depth fade: how far what lies at the back goes
                          into the background, or into white where
                          there is none (default: 0.3)
      --supersample <n>   Antialiasing factor, 1-4 (default: 3)
      --colors <n>        Palette size, 2-256, or 0 for full colour
                          (default: 256; a palette makes a smaller file)

      --where <selection> After drawing a PNG with --output, write a line
                          for each atom of the selection on standard
                          output: chain, residue name, residue number,
                          atom name and x and y in pixels of the
                          picture, apart by tabs, and of an assembly
                          the copy; hidden atoms and those outside
                          the picture are left out
      --where-centroid <selection>
                          The same, a line for each residue of the
                          selection at the centre of its atoms there,
                          without the atom name: one label a ligand
      --where-copies <selection>
                          A line for each chain of each copy of the
                          selection at the centre of its atoms there:
                          chain, x, y and the copy, one label a copy
      --where-b <selection>
                          As --where-centroid, for the polymer
                          residues, with the B-factor of each one's
                          CA (or P) after y (the pLDDT of a predicted
                          model), its colour as #rrggbb and its
                          secondary structure, H, E or -
      --where-depth       End each line of the --where options with
                          the B-factor and the depth toward the
                          reader in Angstrom from the middle of the
                          structure, of the atom or the mean of the
                          atoms the line places
      --depth             Also write how near each pixel is, beside the
                          PNG x.png as x.depth.png: 16-bit greys, 65535
                          the nearest and 1 the farthest thing drawn, 0
                          nothing. What these two are in Angstrom, by
                          the measure of --where-depth, goes to standard
                          error and into the file (Near, Far)
      --normals           Also write which way each pixel faces, as
                          x.normals.png: right, up and toward the reader
                          from -1 to 1 as red, green and blue
      --list              Write the entry's title, chains, ligands and
                          assemblies, with the ids the options take,
                          and no picture
  -v, --verbose           Report what was drawn on standard error
  -h, --help              Show this help
  -V, --version           Show the version

Exit status: 0 on success, 1 if any input cannot be read or drawn,
2 on a usage error.
```

</details>

## Input

zdepict reads PDBx/mmCIF, BinaryCIF, PDB and `.gro` structures, chemical
components, and SDF, MOL2 and XYZ small molecules, plain or compressed
with gzip or Zstandard. The format is told from the content. A small
molecule may also be written in place of a file, as SMILES:

```sh
zdepict -o aspirin.png 'smiles:CC(=O)Oc1ccccc1C(=O)O aspirin'
zdepict -o aspirin-flat.png 'smiles2d:CC(=O)Oc1ccccc1C(=O)O aspirin'
```

And DNA, as its sequence from 5' to 3':

```sh
zdepict -o dna.png dna:GATTACAGATTACAGATTACA
```

It is a model, an ideal B-DNA duplex that is straight and repeats exactly
every ten pairs, not a determined structure.

<details><summary>More on input formats</summary>

- In mmCIF a residue is of a polymer where it has a `label_seq_id`, and
  what has none is a ligand. Some programs write `.` there for a protein as
  well: its residues are then drawn as ligands, with a warning that counts
  them.
- The file name does not matter. `.gro` is GROMACS's format; SDF covers
  molfiles too.
- PQR is read as PDB, in PDB's columns or split by spaces.
- A file with `chem_comp_atom` and no `atom_site` is a [chemical
  component](#chemical-components). A molfile or SDF (V2000 or V3000, the first record), a MOL2 file
  (the first molecule) or an XYZ file (the first frame) is a small molecule,
  drawn as a chemical component is. Hydrogens are left out unless
  `--hydrogens` is given.
- In a PDB file a `HETATM` after a chain's `TER` is a ligand, and so is a
  residue of `HETATM` alone that no residue of its chain is next to, whatever
  its atoms are called. An `ATOM` after a `TER` takes the chain up again:
  stretches of one chain id split by `TER` are one polymer chain, joined in
  the file's order.
- A `.gro` file names neither chains nor polymers: a residue with a `CA`,
  `P` or `C4'` is traced, anything else is a hetero group, everything is
  chain `A`, and water and the bath's ions are left out by name. With a
  trajectory, a `.gro` input is read by ztraj, to the same picture.
- `smiles:` gives the molecule a 3D shape: one conformer by distance
  geometry with the torsions of ETKDGv3, optimized with MMFF94, or with UFF
  where MMFF94 has no types for it. It is a plausible shape with the stereo
  that is written, not the one the molecule has in a crystal or a pocket, and
  the same SMILES gives the same one each time. Stereo that is not written is
  chosen for you.
- `smiles2d:` lays it out flat, as on paper, and has no hydrogens to show.
- What follows the SMILES after a space is its name, and names its picture
  under `--out-dir`; without one the SMILES does, with `_` for what is not a
  letter, a digit or `-`. Quote the argument: the shell has uses of its own
  for brackets. `--inputs` takes such lines among its paths.
- A 3D shape is looked for up to 200 atoms, hydrogens not counted, which takes
  some seconds; a drug takes a tenth of one. For some molecules, most of them
  metal complexes, none is found, and that is an error: `smiles2d:` draws
  them. Of 991 components of the PDB's dictionary 980 were given a shape.
- `-t`, `--models` and `--component` go with a file, not with SMILES or
  `dna:`. A movie of it turning is made as of any input.
- `dna:` takes 2 to 10,000 letters, `A`, `C`, `G` and `T`, and a name after
  a space. Chain `A` is the strand given and `B` its complement, numbered on
  from it, as in 1BNA. Each pair is turned by 36 degrees and raised by 3.4 A
  from the one before it; the axis is z, with the middle at 0. The bases are
  those of the standard reference frame (Olson et al., 2001), and the
  backbone, C2'-endo, is a mean of crystal structures of B-DNA fitted to
  usual bond lengths and angles. Every nucleotide has its phosphate, so all
  are alike. A real duplex bends and varies with its sequence, and proteins,
  A-DNA and RNA are not made.
- `dna:` is a structure as from a file: every style and colour applies, and it
  goes with `--with` and `--move`. A shell repeats a sequence for you:
  `dna:$(printf 'GATTACA%.0s' {1..10})`.
- A molfile with 2D coordinates is seen the way it was drawn, never from
  behind.
- XYZ has no bonds: atoms closer than 1.9 A are bonded, 1.3 A when either
  is hydrogen, 2.45 A when either is heavier than fluorine; double and
  triple bonds are told from the lengths and angles. An aromatic bond in a
  molfile, SDF or MOL2 file is drawn single.

</details>

Of a residue with alternate positions, the first in the file is drawn
(`A` in nearly every entry). `--altloc B` draws `B` wherever a residue has
it, and `--altloc '/B:165-176=B,:2PG=A'` chooses the letter part by part.

<details><summary>More on --altloc</summary>

- Saquinavir in `3oxc` is bound both ways round, and `--altloc B` turns
  it over.
- One position is drawn for polymer residues, ligands and waters alike,
  and every picture and `--where` show the same atoms. There is no way to
  draw all positions at once.
- A ligand or water that exists at one letter alone is left out at the
  other letters. A polymer residue never is: one at `A` alone is drawn at
  `A` under `--altloc B` too, so that its chain does not break. A residue
  without the letter asked for keeps its first. `--list` says which
  ligands and how many waters are left out, and which letters the chains
  have.
- The view, its centre and the frame of `--keep-frame` are those of the
  entry at its first letter whatever `--altloc` says, so `--keep-frame`
  shots at `A` and at `B` lie exactly over one another.
- In `--altloc '<selection>=<letter>,...'` a selection names whole
  residues, found in the entry at its first letter; a later pair is over
  an earlier one, and a plain `--altloc B` given as well is the letter for
  the rest. Pairs are split at the comma after each letter, so a selection
  may hold commas (`/A:10,15=B`).

</details>

## What an entry holds

`--list` writes the entry's chains, ligands,
waters and assemblies, with the ids these options take, and draws nothing:

```text
entry	1HSG	CRYSTAL STRUCTURE AT 1.9 ANGSTROMS RESOLUTION OF HUMAN IMMUNODEFICIENCY VIRUS (HIV) II PROTEASE COMPLEXED WITH L-735,524, AN ORALLY BIOAVAILABLE INHIBITOR OF THE HIV PROTEASES
chain	A	auth A	protein	99 residues
chain	B	auth B	protein	99 residues
ligand	MK1	chain C	auth B	45 atoms	N-[2(R)-HYDROXY-1(S)-INDANYL]-5-[(2(S)-TERTIARY BUTYLAMINOCARBONYL)-4(3-PYRIDYLMETHYL)PIPERAZINO]-4(S)-HYDROXY-2(R)-PHENYLMETHYLPENTANAMIDE
waters	127
assembly	1	1 copy
```

<details><summary>More on --list</summary>

- A chain is `protein`, `nucleic` or `no trace`: one without a `CA`, `P`
  or `C4'` atom to draw a ribbon along, such as bases alone. Only the
  styles that draw atoms, and `surface`, draw it.
- Fields are separated by tabs. The `entry` line (`_entry.id`,
  `_struct.title`) and a ligand's name (`_chem_comp.name`) come from an
  mmCIF or BinaryCIF file only.
- `waters` counts the waters `--waters` would draw, with or without that
  option, and is left out where there are none.
- `assembly` gives the id `--assembly` takes and its number of copies: how
  many times an operator is applied to the deposited chains (60 for a
  whole icosahedral capsid). Rows of `pdbx_struct_assembly_gen` with the
  same expression count once; it is not a count of chains.
- A chain with residues at alternate locations ends with their letters,
  each with its mean occupancy, and the count of those residues; a ligand
  with alternates ends with its letters (after its name, then written
  even when empty). A ligand left out because it exists only at another
  letter than `--altloc` asks has a line of its own, and the `waters`
  line counts the waters left out so. The letters are those of the
  asymmetric unit, whatever `--assembly` makes of it.

```text
$ zdepict 3nir.cif.gz --list --altloc C
chain	A	auth A	protein	46 residues	altlocs A 0.65,B 0.32,C 0.28 in 17 residues
ligand	EOH	chain C	auth A	3 atoms	ETHANOL	altlocs A 0.50,B 0.50
ligand	SO4	chain F	auth A	5 atoms	SULFATE ION	only at altloc B 0.40
waters	89	9 more only at another altloc
```

(The `SO4` line is an example of its kind; 3nir has none.)

</details>

## A helix along a curve

A duplex, a single helix or a filament of subunits is laid along a curve
with `--bend`:

```sh
zdepict --bend ring -o minicircle.png "dna:$(printf 'GATTACA%.0s' {1..15})"
zdepict --bend 180 -o half.png "dna:$(printf 'GATTACA%.0s' {1..6})"
zdepict --bend '0,0 20,10 40,0 60,-10 80,0' -o wave.png "dna:$(printf 'GATTACA%.0s' {1..15})"
zdepict --assembly 1 --bend 90 -o filament.png 1pfi.cif.gz
```

**The bent coordinates are a drawing, not a determined structure**, and
every run says so on standard error. No energy, contact or measured
curvature is looked at; do not measure from such a picture.

<details><summary>More on --bend</summary>

- `ring` closes it into a circle, and an angle of up to 360 degrees makes an
  arc. A list of points, `x,y` or `x,y,z` parted by blanks or semicolons, is
  gone through smoothly, and closed where the last point is the first. Only
  the shape of the points counts: the curve is scaled to the length of the
  structure, which is neither stretched nor made longer. A file of points
  goes in as `--bend "$(cat points.txt)"`.
- A closed curve joins the last residue to the first, so the helix is wound
  a little tighter or looser, evenly, to make a whole number of turns: the
  message says by how much. The 105 pairs above make ten turns, wound by
  1.71 degrees less a pair. With a multiple of ten pairs of `dna:` nothing is
  wound in a plane.
- Every residue and every ligand is moved whole. Between residues the inside
  of the curve is closer than it was and the outside farther, the more so the
  sharper the curve; where the radius is less than the structure reaches from
  its axis, its inside runs through itself, with a warning.
- The axis is that of the helix the subunits lie on, the copies of an
  assembly or the chains of one entity (`-v` tells of it), or else that of the
  longest chain, where that is one helix from end to end. Anything else, such
  as a globular protein, is an error. A filament is as long as its entry or
  assembly has it: no subunits are added, and a ring of a few of them is too
  tight.
- The curve lies in the plane of the coordinates' x and y axes, about the
  middle of the structure, and the automatic view looks at it straight on. An
  arc has its ends down.
- Helices and strands are those of the straight structure. In a bent chain
  helices are ribbons even with `--helix cylinder`, as they have no straight
  axis.
- Of [several structures](#several-structures) `#2=` before the curve bends
  the first `--with`, and so on; bending comes before `--align`, `--turn` and
  `--move`.
- It does not go with a trajectory, `--models` or a small molecule.

</details>

## Several structures

```bash
zdepict -o two.png 4hhb.cif.gz --with 1hho.cif.gz --assembly 1 --align
```

`--with` draws another structure together with the input, and may be given
again for more. Each is in a colour of its own, where its file has it:
structures aligned beforehand are drawn as they are. `--align` lays each
over the input.

The input is `#1`, the first `--with` `#2`, and so on:

| | |
|---|---|
| `--paint '#2/A:87=#d04a4a'` | a [selection](selections.md#selections): residue 87 of chain A of the second |
| `--chain-color '*#2=#c8c8c8'` | every chain of the second in grey |
| `--chain-style 'A#2=surface,*#1=hidden'` | its chain A as a surface, and the first not drawn |
| `--color chain` | a colour for each chain instead of each structure |
| `--assembly '#2=1'` | the second as its biological assembly 1, the others as deposited |
| `--move '#2=40,0,0'` | the second moved by 40 A along x |
| `--turn '#2=0,0,90'` | the second turned by 90 degrees about z |

A file may be given more than once, so a scene can be put together from
its parts:

```bash
zdepict --style surface 4hhb.cif.gz --with 4hhb.cif.gz --with 1ubq.cif.gz \
  --move '#2=70,0,0' --turn '#2=0,90,0' --move '#3=35,50,0' -o scene.png
```

<details><summary>More on several structures</summary>

- `--align` works as ChimeraX's matchmaker does in its usual settings: of
  all pairs of a chain of the one and a chain of the other, the pair whose
  alignment by sequence (BLOSUM62) and secondary structure scores highest is
  superposed by its `CA` (or `P`) atoms, and pairs more than 2 A apart are
  left out step by step. The whole structure moves with that chain. On
  4hhb and 1hho, and on 1ema and 1gfl, it comes to the same chains, pairs
  and RMSD as ChimeraX 1.11.
- `-v` says how well each fits: `4hhb: 1hho.cif.gz laid over it, chain B on
  chain B: 145 of 146 residue pairs within 2 A superposed, RMSD 0.77 A
  (0.83 A over all of them), 100 % identical`. Two structures that have
  little in common are superposed all the same, with few of the pairs left,
  so look at these numbers. One with no chain of the same kind stays where
  it is, with a warning.
- `--turn` and `--move` are along and about the axes of the coordinates in
  the files, not of the picture. A structure is turned about its own
  middle (the mean of its atoms, waters aside), so it stays where it is;
  all its turns are made in the order given, then its moves add up. They
  come after `--align`. Structures are placed as they are, not scaled
  ([`--bend`](#a-helix-along-a-curve) bends one), and nothing keeps two from running into each other. The parts
  shade and hide one another as one structure does.
- The automatic view is chosen anew for the scene. To move a part without
  the view following, fix it with `--camera`.
- It is for a picture. To superpose on a chosen domain, by structure alone,
  or to measure from, align the files in a program for that and leave
  `--align` out.
- `--altloc` and the other options of reading apply to every structure, and
  so does `--assembly 1`. `--assembly '#2=1'` is for the second alone; give
  the option again for another, or write `'#2=1,#3=2'`. With both,
  `--assembly 1 --assembly '#3=2'`, those not named get the first. One that
  lacks its assembly is an error. The copies of an assembly are all of its
  structure: `A#2` is chain A in every copy of the second.
- `--list` names each structure, and its chains as `A#1` and `A#2`, as the
  options take them; alternate locations are not listed. With `--where` the
  last field is the number of the structure.
- Up to 64 structures, all in PDBx/mmCIF, BinaryCIF or PDB format. Small
  molecules, `.gro` files and trajectories are drawn alone; a movie of
  several structures turning works.
- With several inputs and `--out-dir`, each is drawn together with the
  structures of `--with`. `zdepict view a.cif b.cif` shows all its inputs
  together.

</details>

## Chemical components

```bash
zdepict --component ATP -o atp.png components.cif.gz
```

A Chemical Component Dictionary block is drawn as balls and sticks from its
ideal coordinates. `--component all --out-dir <dir>` draws every component
of the file.

<details><summary>More on chemical components</summary>

- Double and triple bonds are two and three sticks. `--style atoms` gives
  a space-filling picture, `--hydrogens` keeps the hydrogens, and every
  look applies.
- `--component-coords model` draws the component as it was seen in one
  entry (`model_Cartn_*`) instead of its ideal coordinates
  (`pdbx_model_Cartn_*_ideal`, the default). Where a block lacks the set
  asked for, in any atom, the other set is drawn with a warning; the two
  are never mixed. A block with neither cannot be drawn. SDF, MOL2 and XYZ
  have one set and ignore the option.

</details>

## Many files

```bash
zdepict --out-dir pictures --width 400 --height 300 entries/*.cif.gz
```

With `--out-dir` each input becomes `<name>.<format>` in that directory,
drawn on all processors (`--jobs` to change that). `--inputs <file>` reads
the list of inputs from a file.

An input that fails is reported and the rest go on; the exit status is 1
if any failed.

How long it takes: all 264,433 entries of the PDB archive at 256x256 took
6 min 15 s of wall time in one run, about 700 a second, with none failed:
about 3 hours of processor time, 4 GB of memory at most and 4.7 GB of PNG.
Apple M5 Ultra, 30 cores, macOS 27.2; ReleaseFast build of zdepict 0.6.0;
gzipped mmCIF on a local disk; other programs running; measured on
2026-12-24.

## In the terminal

`zdepict show` draws a structure in the terminal, as large as it is:

```bash
zdepict show 1crn.cif.gz
zdepict show 4hhb
zdepict show --style surface --terminal blocks 4hhb
zdepict show -i 4hhb
```

An input that is no file but a PDB ID, such as `4hhb`, is fetched from
RCSB (`https://files.rcsb.org/download/4HHB.cif.gz`). Without `--output`
or `--format`, a picture that would go to a terminal is shown the same
way: `zdepict 1crn.cif.gz` on its own shows the picture rather than
writing a PNG's bytes to the screen.

It is shown the best way the terminal has, told from its environment:

| `--terminal` | What is written | Where `auto` takes it |
|---|---|---|
| `kitty` | A PNG through the kitty graphics protocol. | kitty (`KITTY_WINDOW_ID`, `TERM=xterm-kitty`), Ghostty, Konsole. |
| `iterm` | A PNG as an inline image of iTerm2. | iTerm2 (`TERM_PROGRAM=iTerm.app`, `LC_TERMINAL=iTerm2`), WezTerm. |
| `sixel` | The pixels as sixel. | foot, mlterm, contour, a `TERM` that names sixel. |
| `braille` | Lines of Unicode Braille dots, eight to a character, in colour: the chains along their middle, ligands as sticks, nearer things brighter. | A terminal with 24-bit colour (`COLORTERM=truecolor`), and within tmux or screen, which an image would need passing through. |
| `blocks` | Unicode half blocks, two pixels to a character, in colour: the shaded picture, as for a surface. | Only when named. |
| `ascii` | The `ascii` look in ANSI colour. | Any other terminal, and `--look ascii`. |

The picture fills the width of the terminal and its height less two
lines, and is cut to what is drawn (`--trim`); the size is the terminal's
own (TIOCGWINSZ), else `COLUMNS` and `LINES`, else 80 by 24. The image
modes take the size of a character in pixels from the terminal where it
says, else 10 by 20. Every option that says how to draw applies.

`zdepict show -i` draws in Braille over the whole terminal and waits for
keys: the arrow keys (or `h` `j` `k` `l`, `w` `a` `s` `d`) turn the
structure 10 degrees, `,` and `.` roll it, `+` and `-` zoom, `r` goes
back to the start and `q` (or Escape, or Ctrl-C) quits, leaving the
terminal as it was. It runs on macOS and Linux.

<details><summary>More on the terminal</summary>

- What is shown is told from the environment alone (`TERM`,
  `TERM_PROGRAM`, `LC_TERMINAL`, `KITTY_WINDOW_ID`, `KONSOLE_VERSION`,
  `COLORTERM`, `TMUX`): the terminal is not asked, so nothing waits for
  an answer. Name the mode with `--terminal` where it guesses wrong.
- Written to a pipe or a file, `show` writes the `ascii` look without
  colour, unless `--terminal` names a mode, which is then written as it
  is: `zdepict show 1crn.cif.gz --terminal ascii | less -R`.
- The kitty image is sent in chunks of 4096 characters of base64 with
  `a=T,f=100,q=2` and its width in columns (`c=`); iTerm2's is one
  `ESC ] 1337 ; File=inline=1` with its width in columns. Sixel leaves
  the background where nothing is drawn, as half blocks and Braille do.
- Braille draws the scene of the SVG painter as lines one dot wide, with
  a depth buffer, so what is nearer is kept where lines cross; a
  character takes the colour of its nearest dot. Far things dim toward
  the background; where `COLORFGBG` names a light background (such as
  `0;15`) they fade toward white instead.
- With `-i`, the picture keeps the scale of its first drawing as it
  turns, so that it does not grow and shrink, until the terminal changes
  size.
- `NO_COLOR` turns the colour of `ascii` off, and `auto` then writes
  `ascii`.

</details>
