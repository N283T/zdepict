# Command line

```bash
zdepict -o 4hhb.png 4hhb.cif.gz
```

The format follows the output file's extension, and the same input and
options always give the same bytes.

An option's value is the next argument or all that follows the first
`=`: `--rotate 10,20,30` is `--rotate=10,20,30`.

Each option is explained in the sections below; `zdepict --help` prints
them all.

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
SMILES after a space: 'smiles:CCO ethanol'.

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
                          deposited coordinates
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
      --color <name>      auto, chain, entity, ss, rainbow, plddt,
                          element, bfactor, hydrophobicity, residue
                          or model
                          (default: auto; chain for several chains,
                          rainbow for one, element for sticks and
                          balls, bfactor for putty, model with
                          --with)
      --palette <name>    default, pastel, vivid, earth or colorblind
      --chain-color <id>=<hex>
                          Give a chain a colour of its own, such as
                          'A=#d04a4a'. Several may be given, also as
                          'A=#d04a4a,B=#4a7cd0' or 'A,B=#d04a4a' (also
                          'A+B=#d04a4a'), and the id '*' is every
                          chain not named. Of an assembly, 'A#2' is
                          the second copy of A alone (--list names
                          them), in --chain-style and --solid too.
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
      --over-color <hex>  With --over: those sticks in this one colour
                          (--paint is over it)
      --over-scale <0.2-5>
                          With --over: multiply the radius of those
                          sticks; --ligand-scale does not apply to
                          them (default: 1)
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
                          A selection is /chain, :number, :from-to or
                          :NAME, @atom, joined as in '/A:10-20@CA';
                          all, protein, nucleic, polymer, ligand, ion
                          or hetero; 'element O'; 'within <A> of
                          <selection>'; and ~ (not), & (and), | (or)
                          with parentheses, as in 'protein & @CA'.
                          Names take wildcards, * and ?, as '@O*'. /A
                          is the label chain id (unless --chain-ids
                          auth), :30-280 the author's residue numbers.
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
  viewer draws its moving view: shaded, in every look but pixel and
  ascii, surfaces and glass included.

PNG, and an SVG that is shaded:
      --look <name>       auto, toon, flat, soft, sketch, comic, hatch,
                          blueprint, chalk, neon, cyber, sticker,
                          silhouette, cutout, line, contour, papercut,
                          stained, engraving, origami, wagara, pixel or
                          ascii (default: auto; toon for cartoons, flat
                          otherwise).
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
                          without colour too. ascii is characters: a
                          ramp of them for tone and - _ / | \ for
                          edges, set in Noto Sans Mono in a PNG and as
                          rows of text in an SVG, on dark paper.
      --ascii-columns <n> Columns of characters of the ascii look
                          (default: one for every 8 pixels of the
                          width; the rows follow from the height)
      --outline <px>      Ink width, and of cutout the width of the gaps;
                          0 for none (default: the look's own, 1.4 for
                          most)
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
      --levels <2-40>     Levels of depth of the contour look (default:
                          16), or sheets of the papercut look (default:
                          7)
      --glow <0-8>        Reach of the glow of the neon and cyber looks,
                          as a multiple of their own; 0 is none
                          (default: 1)
      --no-shadow         No drop shadow
      --occlusion <0-3>   Contact shadows: darkens what lies behind its
                          surroundings; 0 for none (default: 1)
      --fog <0-1>         Depth fade (default: 0.3)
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

<details><summary>More on input formats</summary>

- The file name does not matter. `.gro` is GROMACS's format; SDF covers
  molfiles too.
- PQR is read as PDB, in PDB's columns or split by spaces.
- A file with `chem_comp_atom` and no `atom_site` is a chemical component
  (below). A molfile or SDF (V2000 or V3000, the first record), a MOL2 file
  (the first molecule) or an XYZ file (the first frame) is a small molecule,
  drawn as a chemical component is. Hydrogens are left out unless
  `--hydrogens` is given.
- In a PDB file a `HETATM` after a chain's `TER` is a ligand. An `ATOM`
  after it takes the chain up again: stretches of one chain id split by
  `TER` are one polymer chain, joined in the file's order.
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
- `-t`, `--models` and `--component` go with a file, not with SMILES. A movie
  of it turning is made as of any input.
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
| `--paint '#2/A:87=#d04a4a'` | a [selection](#selections): residue 87 of chain A of the second |
| `--chain-color '*#2=#c8c8c8'` | every chain of the second in grey |
| `--chain-style 'A#2=surface,*#1=hidden'` | its chain A as a surface, and the first not drawn |
| `--color chain` | a colour for each chain instead of each structure |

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
- It is for a picture. To superpose on a chosen domain, by structure alone,
  or to measure from, align the files in a program for that and leave
  `--align` out.
- `--assembly`, `--altloc` and the other options of reading apply to every
  structure. One that lacks the assembly is an error.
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

## Styles

| Style | What it draws |
|---|---|
| `auto` | `cartoon`, or `atoms` above 3500 residues (the default). |
| `cartoon` | Ribbons, arrows and tubes, a rod per base, ligands as ball and stick. |
| `backbone` | One smooth tube along each chain. |
| `putty` | That tube, thicker where the B-factor is higher. |
| `sticks` | Every heavy atom's bonds as thick sticks. |
| `balls` | The same bonds as thin sticks between balls. |
| `atoms` | One sphere per heavy atom. |
| `residues` | One sphere per residue. |
| `surface` | The molecular surface, with the ligands on it. |
| `hidden` | Only what `--style-where` and `--chain-style` name, and the ligands. |

| Option | Effect |
|---|---|
| `--helix cylinder` | Helices as straight cylinders. |
| `--nucleic slabs`, `rings` | A box over each base, or the sugar and base rings filled. |
| `--backbone-scale 0.3` | Thinner (or thicker) `backbone` tubes, 0.2 to 5. |
| `--surface-smooth 3` | A smoother surface of fewer, rounder lobes, 0.5 to 6 (default 1). |

<details><summary>More on the styles</summary>

- `auto`: an SVG that is `--svg plain` uses one disc per residue above
  6000 residues.
- `cartoon`: helices are ribbons, strands arrows, coil and nucleic acid
  backbone tubes. With `--helix cylinder` the loops either side of a
  cylinder run to the middle of its ends. `--nucleic slabs` and `rings`
  need the base's atoms and fall back to the rod without them; `--svg
  plain` always draws the rod.
- `backbone` draws the tube whatever the secondary structure.
  `--backbone-scale` also applies to `--within backbone`, not to `putty`
  or a cartoon's coil.
- `putty`: the radius runs from 0.2 A at the entry's lowest B-factor to
  1.5 A at its highest (two standard deviations either side of the mean),
  and it is coloured by B-factor unless told otherwise.
- In `sticks` and `balls` the bonds inside a residue are those its
  component records, in the file or else in the Chemical Component
  Dictionary, or atoms closer than their covalent radii and 0.4 A;
  residues are joined `C` to `N` and `O3'` to `P`.
- `surface` is the surface of the polymer, the ligands as ball and stick
  on it. It is a Gaussian surface: the level set of a sum of Gaussians,
  one per atom, a sphere of the van der Waals radius plus 0.3 A around a
  lone atom. It is not the solvent-excluded surface, but like it, it
  closes holes a 1.4 A probe cannot pass.
- The surface grid is 0.8 A, coarser for very large structures. Each patch
  takes the colour of the atom nearest it, so every colouring applies;
  `element` colours it by atom.
- With `--svg plain` the surface is its faces toward the reader in two tones, with
  ink along its outline and where two chains meet, on a grid of 1.2 A or
  more to keep the file near 1 to 2 MB.
- `--surface-smooth` swells the surface a little; 0.5 follows the atoms
  more closely. It never makes one bead of a protein: the large knobs stay
  (the small inhibitor 5pti is five or six lumps at 6). A lone atom stays
  a sphere of its radius at any setting. The picture and `--trim` are
  fitted to the surface as it swells, so none of it is cut.

</details>

**Secondary structure.** Helices and strands come from the file's records,
and from geometry for chains it records none for. `--ss file` takes the
records alone; `--ss compute` (or `--reassign-ss`) geometry alone.

```text
$ zdepict 1crn.cif.gz --ss file --where-b /A -o 1crn.png | cut -f8 | tr -d '\n'
EEEE--HHHHHHHHHHHHH---HHHHHHHH-EEEE-----------
$ zdepict 1crn.cif.gz --ss compute --where-b /A -o 1crn.png | cut -f8 | tr -d '\n'
-------HHHHHHHHHHHH----HHHHHH-----------------
```

<details><summary>More on --ss</summary>

- The records are `struct_conf` and `struct_sheet_range` (mmCIF,
  BinaryCIF) or `HELIX` and `SHEET` (PDB). Geometry is used only for
  protein chains.
- With `auto` (the default), an entry that records helices but no strand
  (as AlphaFold DB models do) is assigned from geometry where that finds
  strands.
- With `--ss file` a chain the records leave out is coil.
- `-v` says which it was: "recorded", "assigned" (with the reason where
  the file records no strands) or "none (the file records none)".
- The assignment from geometry is TM-align's, on CA atoms alone
  (`src/secondary.zig`): cruder than DSSP.
- Everything that shows secondary structure follows `--ss`: the cartoon,
  `--helix cylinder`, `--color ss`, PNG, SVG, the viewer, movies and
  `--where-b`.

</details>

**Chains.** `--chain-style A=surface,C=hidden` draws chains in a style of
their own, or leaves them out; the rest keep `--style`. `A=ligands-only`
hides a chain but not its ligands, and `*` is every chain not named.

<details><summary>More on --chain-style</summary>

- `--chain-style '*=ligands-only'` draws the ligands alone.
- Several chains share a value as `E,H=surface` or `E+H=surface`: an id
  with no `=` takes the value of the next pair. `--chain-color`,
  `--ligand-color` and `--element-color` read lists the same way.
- A ligand goes with the chain it was deposited with (the same
  `auth_asym_id`, as the haem of a haemoglobin chain): a hidden chain
  hides it unless the chain is `ligands-only`, and a drawn chain draws it
  in the style of `--ligands`, whatever the chain's style. So
  `'*=hidden,A=cartoon'` keeps chain A's ligands. Naming a ligand's own
  `label_asym_id` (`C=hidden`) speaks for it alone, and `*` reaches only
  ligands deposited with no chain.
- `--ligands` chooses how ligands are drawn, not which: `--ligands sticks`
  does not bring back those of a hidden chain. With an assembly,
  `--chain-style '*=hidden,A#2=surface'` draws the ligands of the second
  copy of A alone.

</details>

**Residues.** `--style-where '<selection>=<style>'` draws the residues a
selection names (see Selections) in a style of their own. It may be given
several times, a later one over an earlier one.

```sh
# an AlphaFold model: the confident core as a surface, the tails as thread
--style backbone --backbone-scale 0.35 --style-where 'b>=70=surface'
# one stretch atom by atom; one stretch cut out of a surface
--style cartoon --style-where '/A:40-60=sticks'
# three residues as sticks, with the ligands, and nothing else
--style hidden --style-where ':94,96,119=sticks'
```

<details><summary>More on --style-where</summary>

- The style is after the last `=`, so `b>=70=surface` is the selection
  `b>=70`. It is over `--chain-style`.
- `--style hidden` is short for `--chain-style '*=ligands-only'`, so a
  chain `--chain-style` names keeps its style (`--style hidden
  --chain-style A=cartoon` is chain A alone), and `--ligands none` leaves
  the named residues alone. The picture is fitted to what is drawn.
- A selection names whole residues: a residue with any atom selected
  takes the style. Only polymer residues do; ligands go with `--style`
  and `--chain-style`, and `--hide` leaves them out.
- Each run of residues of one style is drawn as a chain of its own, in the
  whole chain's colours (`--color chain`, the rainbow, `--chain-color`,
  `--paint`, B-factors) and its secondary structure. Runs along the trace
  (cartoon, backbone, putty) are carried on to the next residue's trace
  atom, so they meet what follows with no gap. A chain's runs drawn as a
  surface are one surface.
- Under `--see-through` the residues drawn as a surface are the glass.

</details>

**Hiding.** `--hide '<selection>'` leaves out what a selection names,
polymer residues and ligands alike, and `--show '<selection>'` brings back
what an earlier `--hide` left out. Both may be given several times, a
later one over an earlier one.

```sh
# a stretch cut out of a surface; the ligands of crystallisation left out
--style surface --hide ':100-140'
--hide ':SO4,PEG,GOL'
# one chain and the haem, and nothing else
--hide all --show '/A | :HEM'
# only what lies near the haem
--style sticks --hide '~(within 5 of :HEM)'
```

<details><summary>More on --hide</summary>

- A selection names whole residues, as in `--style-where`.
- `--show` brings back only what `--hide` left out: a chain hidden by
  `--chain-style A=hidden` stays hidden.
- `--hide /A` hides chain A with the ligands and waters deposited with
  it, as `--chain-style A=hidden` does (see Selections).
- What is hidden is not drawn, not fitted to (`--upright`, `--lengthwise`
  and the frame go by what is drawn, not with `--keep-frame`) and not
  written by `--where`. A link to it is not drawn either, nor the side
  chain it would bring, and a hidden ligand brings no `--pocket` side
  chains.
- With `--waters`, a water is `:HOH`.

</details>

**Ligands.** `--ligands` draws ligands as `auto` (ball and stick),
`sticks`, `spheres` or `none`.

| Option | Effect |
|---|---|
| `--ligand-scale 2.5` | Ligands' sticks and spheres this many times as thick, 0.2 to 5. |
| `--hide ':OLA,PEG,SO4'` | Leaves out every ligand with these component ids (see Hiding). |
| `--pocket 4` | Adds the side chains within 4 A of a ligand, as sticks. |

<details><summary>More on ligands</summary>

- `--ligand-scale` applies in every style and in SVG. With `--ligands
  sticks` each atom is a joint as thick as a single bond's stick, so
  `--ligands sticks --ligand-scale 2.2` is a thick stick rather than a
  chain of large balls. A lone ion is a sphere either way.
- A double bond keeps its spacing, so its two sticks merge when thick. The
  side chains drawn with the ligands (`--pocket`, `--sticks`, links) keep
  their own size.
- The picture is fitted to what is drawn: larger ligands, and what is left
  after `--hide` (not with `--keep-frame`).
- A link to a ligand that is not drawn (hidden, or in a hidden chain) is
  not drawn either, nor the side chain it would bring, and a hidden ligand
  brings no `--pocket` side chains.
- `--pocket` adds the side chains to a cartoon, tube or putty. A residue
  counts when any atom is within the distance of a hetero atom (ions and
  additives included, waters not). The sticks end on the ribbon: carbon in
  the colour of its residue, the rest by element. An amino acid is drawn
  from `CB` on (a glycine shows nothing), a nucleotide whole. It needs
  `--ligands` other than `spheres` and `none`. Side chains a link shows (a
  disulfide's cysteines, a glycosylated asparagine) are coloured the same
  way.

</details>

**Waters.** `--waters` draws the water of a crystal structure as a small
ball on each oxygen. These options keep only some waters, and each
implies `--waters`:

| Option | Keeps |
|---|---|
| `--waters-within 3.5` | Waters 3.5 A or nearer to a polymer atom. |
| `--waters-where <selection>` | Waters the selection selects, such as `'within 6 of :HEM'`. |
| `--waters-buried` | Waters no solvent can reach. |

```sh
zdepict 3zoj.cif.gz --waters --style surface --see-through 0.3 --ligands-over -o pore.png
```

shows the line of waters in the pore of an aquaporin.

<details><summary>More on waters</summary>

- Waters are `HOH` and `DOD`, and are not read without `--waters`. The
  ball is 0.55 A (an ion's is 1.25 A), in oxygen's colour.
- Given together, the three options keep a water only where each keeps
  it. `--list` counts the waters kept on its `waters` line.
- `--waters-within` measures to polymer atoms of any chain, drawn or
  hidden: 3.5 keeps the buried waters and the first shell, 2.5 fewer, 5
  the second shell too. Other ligands do not count.
- `--waters-where` selects among all atoms, waters included, so
  `'/A:2001-2010'` names ten waters by number. A selection that selects no
  water is warned of only where it selects nothing at all.
- A water is a ligand of one atom: it follows `--ligands`,
  `--ligand-scale` (or `--water-scale`, 0.2 to 5, where given),
  `--hide :HOH` and `--ligands-over`, and `--element-color
  'O=#40c0ff'` recolours it in every style. In a selection it is `:HOH`,
  and one of the `ion`s.
- The view is chosen without the waters, so `--waters` does not turn the
  picture, but the picture is fitted to them. With `--keep-frame` it is
  not: every atom stays at the same pixel with or without waters, and a
  water far out may fall past the edge.
- A water's link to something left out is left out with it.
- `--waters-buried` keeps waters with no solvent-accessible surface,
  following Shrake and Rupley: 10,000 points on a golden-angle spiral
  round the oxygen, at its radius plus a 1.4 A probe; a point inside
  another atom's sphere (also grown by the probe) is covered, and the
  water is buried when every point is. Bondi's radii: carbon 1.70,
  nitrogen 1.55, oxygen 1.52, every other element 1.80 A. Hydrogens are
  not read. A water whose open surface is smaller than one point's share
  (about 0.01 A²) counts as buried.
- The atoms that cover a water are every atom that is not water, as read:
  the first model, the alternate location drawn, every copy of an
  `--assembly`, and chains and ligands hidden from the picture. Other
  waters do not count, and neither does the crystal lattice unless
  `--assembly` builds it.
- In a selection `ligand` is a hetero group of several atoms and `ion` one
  of one atom, waters included. So `--where-centroid ligand` leaves out
  ions and waters, `'ion | ligand'` gives them all, and `'ligand | (ion &
  ~:HOH)'` all but the waters.

</details>

**See-through.** `--see-through 0.35` draws the surface chains as glass of
that opacity over the rest, so a ligand it buries shows through. PNG only.

```sh
zdepict 1flv.cif --style surface --see-through 0.25 --glass '#dfeaf4' \
  --glass-shade 0 --glass-rim 1 --glass-ink '#ffffff' --within cartoon \
  --ligands-over --background '#06080e' -o drop.png
```

| Option | Effect |
|---|---|
| `--within cartoon` | Also draws the glass chains in this style under it. |
| `--solid A,B` | Keeps those chains' surface opaque, under the glass. |
| `--glass '#ffffff'` | One colour for the glass. |
| `--glass-shade 0` | No shading on the glass: an even veil. |
| `--glass-rim 1` | Clear face-on, opaque edge-on, like a drop of water. |
| `--glass-rim-color '#ffffff'` | The colour the glass turns to at its edge. |
| `--glass-ink '#ffffff'` | The glass's outline colour. |
| `--ligands-over` | Draws the ligands again over the glass. |
| `--over ':CRO'` | Draws these residues over the glass too, as sticks. |
| `--over-color '#e0309a'` | Those sticks in one colour. |
| `--over-scale 2` | Multiplies their radius, 0.2 to 5. |

<details><summary>More on --see-through</summary>

- The example is a clear drop with a white rim on a dark ground. On a
  light ground the same settings with `--glass '#9cc4e4'` and the default
  ink give frosted glass.
- It applies to the chains whose style is `surface`. The glass takes the
  colours of its chains and dims what is under it; what stands in front
  of it is behind the glass too.
- `--solid` makes a solid inner shell inside an outer one of glass; a
  chain it names that is not drawn as a surface is drawn as usual. In the
  `sticker` look the white border follows the glass alone, and is opaque
  white where nothing is under it, over a `--background` too.
- With `--glass` the chains under the glass keep their colours, and the
  glass is one body, with no ink where its chains meet (in `silhouette`,
  one shape).
- `--glass-shade` runs from 0 (the glass's colour alone, with its outline)
  to 1 (the default: shaded by light, contact shadows and fog, which makes
  it murky on a dark background).
- `--glass-rim` 0 (the default) is `--see-through` everywhere, 0.5 in
  between. The rim's opacity follows the cube of 1 - n.v. A full rim
  clears the face to 0.15 of `--see-through` up to 0.25, and by less
  above, so denser glass stays denser: face-on, 0.25 becomes 0.04, 0.5
  becomes 0.22 and 0.8 becomes 0.62.
- `--glass-rim-color` (default: the glass's own) rises closer to the
  silhouette than the opacity does (with the square), so turning faces
  keep the glass's colour; it lies on the glass, not on its outline.
  Coloured glass on black is not darkened by the rim: it is its full
  colour edge-on.
- `--glass-ink` is untinted.
- The glass is mixed with the background by `--see-through` where nothing
  is under it. Coloured glass on a coloured background therefore reads
  faint (blue at 0.25 on yellow is a faint olive). Raise `--see-through`,
  keep `--glass-rim` at 0.5 or less, or leave out `--glass-rim-color`.
- `--ligands-over` draws the ligands in their own colours undimmed, with
  the fog of the picture as a whole. The pale looks stay pale there:
  `sketch` and `hatch` keep a fifth of the colour (`--saturation 3` keeps
  more), and `neon` draws a glowing rim on a dark face.
- `--over` draws its residues as sticks by element, carbon in the
  residue's colour, whether or not they are drawn under the glass, and a
  ligand it names in the ligands' style. With `--ligands-over` both are
  one layer, sorted by depth together. `--paint` is over `--over-color`,
  and `--ligand-scale` does not apply to what `--over` lifts.

</details>

**What an entry holds.** `--list` writes the entry's chains, ligands,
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

**Copies of an assembly.** With `--assembly` the copies of a chain share
its id: `A` names every copy, and `A#2` the second copy alone.

```sh
zdepict 5bps.cif.gz --assembly 1 --along 10 \
  --chain-color '*=#c8c8c8,A#1,C#1,E#1,B#2,D#2=#d04a4a' -o ring.png
```

<details><summary>More on copies</summary>

- The example stripes a ring of ten.
- `A#2` works in `--chain-color`, `--chain-style` and `--solid`; `A#2` is
  over `A`, which is over `*`.
- Copies are counted from 1 in the order the assembly's operators make
  them (the seventh field of `--where`). `--list --assembly 1` names each:

```text
chain	A#1	auth A#1	protein	74 residues
...
chain	A#2	auth A#2	protein	74 residues
ligand	EFO	chain K#2	auth B#2	56 atoms	Oligomycin A
```

- Without `--assembly`, or of an assembly of one copy, `A#1` is chain A.

</details>

**Ring and copy colours.** `--ring-colors '#d04a4a,#c8c8c8'` colours the
chains in turn, clockwise round the picture. `--copy-colors
'#d04a4a,#4a7cd0'` colours each copy of an assembly in one colour.

<details><summary>More on --ring-colors and --copy-colors</summary>

- `--ring-colors` takes the polymer chains of every copy, by the centre of
  their trace round the middle of the finished picture, the list over
  again past its end.
- With `--along` or `--upright-axis` the chains are ranked by the angle of
  their trace's centre about that axis, in three dimensions, seen down the
  axis clockwise from twelve o'clock. Down `--along`, twelve o'clock is up
  the picture. Along `--upright-axis` the ring is seen from its upper end
  and twelve o'clock is toward the reader: the first colour goes to the
  chain nearest the reader, and the rest follow, in the picture, first to
  the left. With both options, `--along`'s axis is used.
- Where `--rotate` turns the axis nearly along the direction twelve
  o'clock would take, the other direction stands in.
- A ring whose subunit is two chains alternates within the subunit too;
  name those chains with `--chain-color` instead.
- `--copy-colors` gives the first colour to copy 1 (the numbers `--list`
  gives), the list over again past its end.
- A chain named in `--chain-color` keeps its colour over both, and
  `--ring-colors` is over `--copy-colors`; the `*` of `--chain-color` is
  under both.

</details>

**Frame.** A picture is fitted to what it draws, so hiding a chain moves
the rest. `--keep-frame` fits it to the whole entry, so shots of its parts
can be laid over one another.

<details><summary>More on --keep-frame</summary>

- Without it, hiding a chain also enlarges the rest.
- With the same view options and size, every atom is at the same pixel in
  any style and look.
- It leaves the room the widest look needs (3.6% of the width a side), so
  a shot of the whole entry is a few per cent smaller than without it.

</details>

**Chain ids.** Options and selections name a chain by its
`label_asym_id`, the id the file keeps. `--chain-ids auth` makes them take
`auth_asym_id`, the authors' id that papers use.

<details><summary>More on --chain-ids</summary>

- The authors' ids are such as `H` and `L` of an antibody. In mmCIF the
  two often differ, and one author id covers every label chain that
  carries it. A PDB file has one id.

</details>

## Selections

A selection is written much as in ChimeraX:

| | |
|---|---|
| `#2`, `#1,3` | of [several structures](#several-structures), those with these numbers; of an assembly, the copies |
| `/A`, `/A,B` | chains, by the ids `--chain-ids` chooses |
| `:10`, `:10-20`, `:10,15,20-30` | residues by the authors' number |
| `:HEM`, `:ALA,GLY` | residues by component id |
| `@CA`, `@N,CA,C` | atoms by name |
| `@O*`, `:?A?` | names with wildcards: `*` any letters, `?` one |
| `element O`, `elem FE,ZN` | atoms by element |
| `#2/A:10-20@CA` | any of these together, in this order, each narrowing the one before |
| `all`, `protein`, `nucleic`, `polymer` | |
| `ligand`, `ion`, `hetero` | a hetero group of several atoms, of one atom, either |
| `within 4 of <selection>` | every residue with an atom 4 A or nearer to it |
| `b>=70`, `b<50` | atoms by B-factor (pLDDT in an AlphaFold model) |
| `~x`, `x & y`, `x \| y`, `( )` | not, and, or (also as words), binding in that order |

`--sticks <selection>` draws the side chains of the residues it names.
`--paint <selection>=<hex>` colours them over any colouring, a later one
over an earlier one.

```sh
zdepict 4hhb.cif --chain-ids auth \
  --sticks 'within 4.5 of /A:HEM & protein' \
  --paint '/A:58,87=#e0a020' --paint '/A:HEM=#30a060'
```

`--spotlight <selection>` keeps the colours of what it names and lets the
rest fade to pale grey. The light falls off with distance: what touches the
selection keeps a part of its colour, so that a chain is seen with its
interfaces and a ligand with its site.

| ![a chain](gallery/own-spotlight-chain.png) | ![a site](gallery/own-spotlight-site.png) |
|---|---|
| `--style surface --spotlight /A` | `--spotlight ':HEM & /A' --center-on ':HEM & /A' --zoom 2.2` |

<details><summary>More on selections</summary>

- Chains are the file's own `label_asym_id` unless `--chain-ids auth`.
  Residue numbers are the author's `auth_seq_id`, the one papers use, or
  `label_seq_id` where there is no other, whichever ids name the chains.
  So `/A:30-280` is, by default, the chain whose `label_asym_id` is A,
  residues 30 to 280 as the authors number them.
- In mmCIF a ligand has a `label_asym_id` of its own. A polymer chain
  brings the ligands and waters deposited with it, those that share its
  `auth_asym_id`, so `/A:HEM` is chain A's haem by either ids, and `/A &
  protein` is the chain alone. A ligand's own `label_asym_id` (`/E`) names
  it alone.
- Wildcards work in atom and residue names alike, and `*` matches none
  too. Names match whole and ignore letter case: `@O*` is `O`, `OG`,
  `OD1`, `O1A`; `:H?M` any three-letter name from H to M. `element O` (or
  `elem O`) names atoms by element, which a ligand with oxygens named
  `O1`, `O2A` and `OXT` needs: `:HEM & element FE` is the iron of each
  haem.
- `within` includes the residues of the selection itself.
- `b` compares each atom's `B_iso_or_equiv`, also as `b>`, `b<=`, `b=`. In
  a predicted model it is the pLDDT, 0 to 100, so `b<50` is very low
  confidence and `b>=90` very high; in a crystal structure higher is more
  mobile.
- Hydrogen is never selected, and water only when `--waters` keeps it
  (as `:HOH`). What is drawn is always whole residues.
- A word and an address are joined with `&`: `protein & @CA`, not
  `protein@CA`, which is refused with a message that gives the one meant.
- A selection that selects nothing is no error, but each of `--paint`,
  `--style-where`, `--over`, `--sticks`, `--spotlight` and the `--where` options that
  matches no atom gets a warning on standard error, such as `zdepict:
  4hhb: warning: --paint '/Q' selects nothing`. The picture is drawn and
  the exit status is unchanged.
- `--sticks` draws side chains as `--pocket` does around ligands.

</details>

<details><summary>More on --spotlight</summary>

- Residues are lit whole. Up to 3.5 A away a residue keeps 60 % of its
  colour, and none at `--spotlight-reach` (8 A unless given);
  `--spotlight-reach 0` lights the selection alone.
- What fades keeps a trace of its hue and of its lightness, so that chains
  are still told apart; `--spotlight-dim 0.5` fades it half as far.
- It fades towards `--background`, or the look's own paper, so that on a
  dark one it turns dark. It works in every style, look and format.
- It is over `--paint` and every other colour. A selection that selects
  nothing leaves every colour as it is.

</details>

<details><summary>More on --paint</summary>

- Where atoms are drawn one by one (sticks, balls, `atoms`, the ligands,
  the side chains of `--sticks` and `--pocket`), and on a surface, it
  colours only the atoms it names. A ribbon, tube, putty and `residues`
  have one colour a residue, so there it colours the whole residue of any
  atom named: `/A:30-40@CA` colours the ribbon of residues 30 to 40.
- A selection with an atom or element term (`@NE2`, `@O*`, `element N`)
  paints exactly those atoms, whatever their element: `--paint
  ':HEM@N*=#ff00ff'` colours the four nitrogens of each haem.
- A selection of whole residues alone (`:HEM`, `/A:87`, `ligand`) paints
  their carbon atoms; the other atoms keep their elements' colours, unless
  `--element-color` names their element (or `*`), which the paint is
  over: `--element-color '*=#1d1d1d' --paint ':RWF=#d12a1f'` draws warfarin
  all red among black ligands. A water is its oxygen alone, so `:HOH`
  paints all of it.
- A paint of whole residues after one of atoms gives those atoms back
  their elements' colours.

</details>

## Colours

| `--color` | Colours by |
|---|---|
| `chain`, `entity` | one palette colour per chain, or per entity |
| `ss` | helix, strand and coil |
| `rainbow` | blue at the start of each chain to red at its end |
| `plddt` | AlphaFold's confidence bands, from the B-factor column |
| `element` | element, carbon in the colour of its chain |
| `bfactor` | B-factor, blue (low) through white to red (high) |
| `hydrophobicity` | Kyte and Doolittle's hydropathy, blue through white to orange |
| `residue` | a colour for each kind of amino acid and nucleotide |
| `model` | one palette colour per structure drawn together, or per copy of an assembly |

| Option | Effect |
|---|---|
| `--palette colorblind` | Okabe and Ito's set. |
| `--chain-color '*=#c8c8c8,A=#d04a4a'` | Chain A in red among grey ones. |
| `--ligand-carbon '#hex'` | The ligands' carbon atoms. |
| `--ligand-color 'HEM=#ff3030'` | Every ligand with this component id in one colour. |
| `--element-color 'C=#f4c9a8,O=#ff7a90'` | The colours of elements. |

A colour is written `#rgb` or `#rrggbb`; anything else, such as `red`, is
a usage error (exit status 2).

<details><summary>More on colours</summary>

- `element` is what `sticks` and `balls` use by default, where every atom
  but carbon keeps its element's colour under any colouring; a cartoon has
  no atoms to colour and draws `chain`.
- `bfactor` colours by residue, over two standard deviations either side
  of the entry's mean. `hydrophobicity` runs from hydrophilic (blue) to
  hydrophobic (orange).
- The colour error's message names the value, such as `#1bc50000`.
- `--chain-color` is over any colouring; `*` is every chain not named.
- `--ligand-color` colours all of a ligand's atoms, over `--ligand-carbon`
  and the element colours (letter case does not matter); `--paint` is over
  it. It applies to every style and to SVG.
- `--element-color` applies wherever atoms are coloured by element:
  ligands, sticks and balls, and small molecules. `*` is every element
  not listed, so `'*=#ff5fa2'` draws a small molecule in one colour.
- On a small molecule `--ligand-carbon` sets the carbon colour, and
  `--style sticks` draws the bonds without balls.

</details>

## Labels

```bash
zdepict -o 4hhb.png 4hhb.cif.gz --label ':HEM' --label '/A:87,58' \
  --legend top-right --scale-bar auto
```

| Option | Draws |
|---|---|
| `--label '/A:87'` | each residue a selection names, with a leader line: `His87`, `HEM` |
| `--label '/B,D'` | each chain where the selection names chains alone, on the chain: `B` |
| `--label '#2'` | each structure where it names [structures](#several-structures) alone: `1HHO` |
| `--label '/A:87=proximal His'` | the text after `=` in place of the name |
| `--label '/A:87@2,-1.5'` | the label's middle 2 letter heights right of the residue and 1.5 up |
| `--legend top-right` | what the colours stand for, in that corner; `--legend 0.05,0.4` with its top left at those parts of the width and height |
| `--scale-bar auto` | a bar of a round length at the bottom left; `--scale-bar 20` one 20 A long |
| `--scale-bar-at top-left` | the scale bar in another corner, or at `x,y` as for `--legend` |

Labels go where they cover as little of the structure and of each other as
they can, and their leader lines cross no other label where that can be
helped. In an SVG they are text, in groups named `labels`, `legend` and
`scale-bar`, to be moved or restyled in a drawing program.

<details><summary>More on labels</summary>

- `--label` may be given again, up to 256 times; each names what its
  selection names. A residue is named by its three-letter name and number
  (`His87`), a ligand by its id (`HEM`), a nucleotide by its name and
  number (`DG12`). Where one label names residues in several chains, each
  is followed by its chain (`His87/A`), and of an assembly or several
  structures by its copy (`His87/A#2`).
- The text is what follows the last `=` whose left side is a selection, so
  `--label 'b>=90=confident'` labels the residues of `b>=90` "confident".
  `@x,y` at the end places the label; without it, the label is placed
  automatically. A label's place may be written that way to keep it where
  it is in every picture.
- A label names the middle of the atoms its selection names in a residue,
  so `--label '/A:87@NE2'` points at one atom. Atoms hidden, or outside the
  picture, are not labelled.
- The letters are Noto Sans Medium, `--label-size` high to the em (by
  default, what fits the picture: 18 pixels in one 800 by 600, or 7 pt at
  a [print size](#print-size)), with a rim
  of the background's colour round them so that they read over the
  structure. In an SVG they are text in the font that the program showing
  it has, Noto Sans where there is one.
- `--label-color` colours the labels, their lines, the legend's words and
  the scale bar. By default they are near black, or near white on a dark
  `--background`.
- The legend lists the chains, entities or structures with their colours,
  the secondary structure, AlphaFold's confidence bands, the elements of
  `--color element`, or a scale from one end to the other of `bfactor`
  (with its range), `rainbow` and `hydrophobicity`. `--color residue` has
  none, and a warning says so. Of more than twelve chains, the first
  twelve are listed.
- The scale bar is along the bottom, at the left unless the legend is in
  the bottom left corner, or where `--scale-bar-at` puts it (which implies
  `--scale-bar auto`). Its length is in Angstroms in the plane of the
  picture: a picture has no perspective, so it holds for anything at any
  depth.
- A place `x,y` is where the top left of the legend's or the scale bar's
  box goes, as parts of the picture's width and height, each 0 to 1; the
  box stays inside the picture. In a corner they keep a margin from the
  sides.
- Labels, legends and scale bars go on PNG and SVG pictures, `--views`
  included, and into the [viewer](viewer.md#labels-and-2d), which places
  them as a PNG does; a movie refuses them for now.

</details>

## Print size

```sh
zdepict 4hhb.cif.gz --size 85mm --dpi 600 -o 4hhb.png
zdepict 4hhb.cif.gz --size 85x60mm -o 4hhb.svg
```

`--size` gives the width and height at once: `85mm`, `85x60mm`, the same
in `cm` or `in`, or in `px`, the unit taken where none is written. Without
a height the picture is three quarters as high as it is wide. A size on
paper is made pixels at `--dpi`, 300 where it is not given: 85 mm at 600
dpi is 2008 pixels.

With a resolution, the picture is ready to print at its size:

- A PNG records it (its `pHYs` chunk), so that a layout or word processor
  places it 85 mm wide. An SVG is given its width and height in mm, with
  its drawing still in pixels.
- Labels, the legend and the scale bar are 7 pt (`--label-size 8pt`, or
  `3mm`, gives another size), whatever the resolution and the width:
  letters are read at their own size.
- The lines widen with the picture, as `--scale-lines` widens them: the
  outline is as wide, on paper, as that of an 800-pixel picture set at the
  same width, and the dots of comic and the lines of hatch with it. A
  picture drawn at 300 dpi and at 600 dpi looks the same in print, one
  sharper than the other.

<details><summary>More on print size</summary>

- `--dpi` alone, with `--width` and `--height` in pixels, records the
  resolution and makes the labels 7 pt and the lines wide as above: 1200
  pixels at `--dpi 300` print 4 inches wide.
- `--size` is written once with a unit, after the last number: `85x60mm`,
  not `85mmx60mm`. It sets `--width` and `--height`, in place of what
  they give. A picture is at most 8192 pixels each way: about 345 mm at
  600 dpi.
- A label size in pixels, `--label-size 20`, stays that many pixels at any
  resolution.
- The scale bar's length is in Angstroms, so it holds at any print size.
  `--scale` (pixels per Angstrom) with `--dpi` sets a scale on paper:
  `--scale 23.6 --dpi 600` is 1 mm to the Angstrom, 1:10,000,000.

</details>

## Figures

```sh
zdepict figure 1mbn.cif 4hhb.cif \
  --panel '1gfl.cif --look comic' --panel '1ubq.cif --label /A:48' \
  --same-scale --size 180mm --dpi 600 -o figure.png
```

![A figure of four panels at one scale](gallery/figure-same-scale.png)

`zdepict figure` draws several pictures as the panels of one PNG or SVG,
each with its letter. An input given alone is a panel drawn with the
options given outside the panels; `--panel '<input> [options]'` is an input
with options of its own as well, in one argument, quoted as a shell quotes.
The panels are in the order given, filling rows from the left.

| Option | Lays out |
|---|---|
| `--columns 3` | the panels in three columns (default: what leaves the fewest places empty) |
| `--size 180mm`, `--width 2000` | the whole figure; the panels share it |
| `--gap 2mm` | space between the panels (default: none, the panels' margins aside) |
| `--letters '(a)'` | the letters as `(a)`, `(b)`...; `a`, `A.` or `none` likewise (default: `A`) |
| `--letter-size 12pt` | the letters' size (default: 10 pt at a print size, else what fits a panel) |
| `--letter-place top-right` | the letters in that corner of each panel (default: `top-left`) |
| `--letter-style plain` | the letters in the font's own weight (default: `bold`) |
| `--same-scale` | every panel at one scale, so that the panels can be compared |

<details><summary>More on figures</summary>

- `--output`, `--format`, `--size`, `--width`, `--height`, `--dpi`,
  `--columns`, `--jobs`, `--verbose` and the options above are of the
  figure as a whole, and a panel refuses them. Every other option given
  outside the panels is given to each panel, before the panel's own: a
  panel's `--look` replaces the shared one, a panel's `--label` adds to
  the shared ones.
- Without a size each panel is 800 by 600 pixels, and the figure as large
  as they make it. With a width alone, the panels share it and are three
  quarters as high as wide; with a height too, they share both.
- `--same-scale` finds, for each panel, the scale at which it fits its
  place, and draws every panel at the least of them: one Angstrom is as
  many pixels throughout, so one `--scale-bar` holds for all. `-v` says
  the scale of each panel. A panel's `--zoom` enlarges it past that scale;
  `--scale` gives one of your own instead.
- A panel keeps what it draws clear of its letter, by a margin a little
  wider than the letter is high. The letters are dark, or light on a dark panel, or
  `--label-color`.
- A panel with `--trim` is cut to what it draws and set in the middle of
  its place.
- Where every panel has the same paper (`--background`, or a look's own),
  the whole figure is on it; else what is between the panels is
  transparent.
- In an SVG each panel is a group, `panel-a`, `panel-b` and so on, holding
  the panel's own SVG and its letter as text, to be moved in a drawing
  program. The ids and styles of a panel are its own: those of the
  labels' group are `panel-a-labels` and so on.
- `--with` and `--align` go in a panel, which then draws its structures
  together. A panel is one picture: not `--views`, a movie or a viewer.
- The sheet of `--views` is laid out the same way and takes the letters,
  `--gap` and `--dpi` too.
- A figure has 26 panels at most.

</details>

## Looks (PNG)

| Look | |
|---|---|
| `toon` | Two-tone shading with ink outlines. |
| `flat` | Unshaded colour, outlines and contact shadows, after David Goodsell. |
| `soft` | Smooth shading without hard ink; use `--colors 0`. |
| `sketch` | Pale colour under a pencil-like outline. |
| `comic` | Saturated colour, heavy ink, shade as a screen of dots. |
| `hatch` | Pen and ink on cream paper, tone from crossed lines. |
| `blueprint` | White line on drafting blue, over a grid. |
| `chalk` | Coloured chalk on a blackboard. |
| `neon` | Glowing outlines on black; use `--colors 0`. |
| `cyber` | A hologram on a display: glowing outlines, lit rims, scan lines and colour fringes over a grid. |
| `pixel` | Pixel art, large square pixels and 28 colours. |
| `sticker` | A die-cut sticker inside a white border, for slides and icons. |
| `silhouette` | Flat shapes, each its plain colour with ink around it. |
| `cutout` | Cut paper: flat colour without a line, and a clear gap where one part passes in front of another. |
| `line` | Outlines alone, with nothing between them; in an SVG they are strokes. |
| `contour` | A map: flat colour by level of depth, a line along each level and a bold one along every fifth. |
| `papercut` | Sheets of coloured paper laid by depth, each with its shadow on the one below. |
| `stained` | Stained glass: panes of bright colour, lit one by one, in dark lead. |
| `engraving` | Fine lines that bend over the form and swell in the shade, as on a banknote. |
| `origami` | Folded paper: flat faces lit one by one, a light line where they fold towards you and a dark one where they fold away. |
| `wagara` | Printed cloth: each chain in a pattern of Japanese textiles, so that chains are told apart without colour too. |
| `ascii` | Characters, as text art: a ramp of them for tone, `- _ / \| \` for edges, on dark paper. |

| ![sticker](gallery/look-sticker.png) | ![silhouette](gallery/svg-silhouette.svg) | ![cutout](gallery/mix-cartoon-cutout.png) |
|---|---|---|
| `--look sticker` | `--look silhouette --style surface -o 4hhb.svg` | `--look cutout --chain-color '*=#fcf8ee' --background '#4383cb'` |

| ![contour](gallery/svg-contour.svg) | ![papercut](gallery/svg-papercut.svg) | ![engraving](gallery/svg-engraving.svg) |
|---|---|---|
| `--look contour --style surface -o 1ubq.svg` | `--look papercut --style surface -o 1ubq.svg` | `--look engraving -o 1crn.svg` |

| ![origami](gallery/svg-origami.svg) | ![wagara](gallery/mix-surface-wagara.png) | ![wagara in one colour](gallery/own-wagara-grey.png) |
|---|---|---|
| `--look origami --style surface -o 1ubq.svg` | `--look wagara --style surface` | `--look wagara --style surface --chain-color '*=#5f7d8c'` |

A look is a preset, and these options adjust it:

| Option | Adjusts |
|---|---|
| `--outline` | Ink width in pixels. |
| `--outline-color` | One outline colour in every look. |
| `--detail` | How small a step in depth is inked. |
| `--ink-tint` | How much the ink takes the colour of what it outlines. |
| `--contrast` | Depth of the shading by light. |
| `--gloss` | The highlight. |
| `--saturation` | Strength of colour; 0 is grey. |
| `--fill` | How heavily `chalk`, `neon` and `cyber` fill their shapes. |
| `--levels` | The levels of depth of `contour`, the sheets of `papercut`. |
| `--fog`, `--occlusion`, `--no-shadow` | The same in every look. |

So `--look toon --contrast 0 --gloss 0 --detail 2` is flat colour with
many lines, and `--look soft --gloss 2` is shiny.

<details><summary>More on the looks</summary>

- `soft`: a palette bands the gradients, hence `--colors 0`. `neon`:
  `--colors 0` gives a smooth glow.
- `sticker` has bright cel shading and bold ink. Its border follows the
  whole shape and fills its gaps; a hole wider than about three times the
  border, such as the middle of a ring, is cut out. Without `--background`
  everything outside the border is transparent.
- `silhouette`: every body (a chain of a surface, a stretch of chain in a
  cartoon, a ligand) is one shape, and `--color auto` is one colour a
  chain. It suits `--style surface` and `atoms` best.
- `cutout` has no ink, shade or shadow. Where one part passes in front of
  another, the one behind is cut away along the edge, and what is under the
  picture shows through, so front and back are told apart even in a single
  colour: `--chain-color '*=#fcf8ee'` on a coloured `--background`, or on a
  page of its own colour. `--outline` is the width of the gaps and
  `--detail` how small a step in depth is cut; scraps the gaps leave are
  cleared away. `--color auto` is one colour a chain, and
  `--outline-color`, `--ink-tint`, `--contrast`, `--gloss`, `--fog` and
  `--occlusion` have nothing to act on.
- An SVG has every look as a PNG does (see [PNG or SVG](#png-or-svg)), and
  `silhouette`, `cutout` and `ascii` in ways of its own. With `--svg plain`
  there are those three, `sticker`, whose white border is one path behind the
  plain drawing, with a darker copy for a shadow (`--no-shadow` leaves it
  out), and one drawing for all the rest. An SVG silhouette is one
  smooth path per body in the mean of its colours (a surface of
  haemoglobin is six paths, under 50 kB); `--outline` sets the line's
  width. An SVG cutout is the same without the line and the gaps.
- `line`, `contour`, `papercut`, `stained` and `engraving` are made of
  lines and flat shapes, and so suit an SVG best. The lines of the first,
  and those of `contour` and `stained`, are paths with a `stroke` in an SVG:
  one can set their width, colour or dashes afterwards. In a PNG they are the
  same lines.
- `line` fills nothing: with `--background none` what is under the picture
  shows through it, and a dark background needs a light `--outline-color`. `--outline` sets the
  width of the outer lines; those within a body are thinner. `--detail 2`
  finds more of them.
- `contour` has 16 levels of depth and `papercut` 7 sheets; `--levels` sets
  either. The nearest is the plain colour and `--fog` is how far the others
  pale. In an SVG each sheet of `papercut` is a group, `sheet-1` the
  farthest. `--no-shadow` leaves out the shadows of the sheets too, and
  `--outline 0` the lines of `contour`.
- `stained`: `--outline` is the width of the lead, and `--contrast` how far
  the panes differ in light.
- `engraving` follows the form where `hatch` lies flat on the picture. It
  takes `--hatch-color`, `--hatch-paper` and `--hatch-lines`, but no
  `--hatch-angle` or `--hatch-invert`.
- `origami`: the faces are as wide as the bodies are, within bounds: a
  surface has large ones and a ribbon small ones. In an SVG each face is a
  shape and the folds are strokes in `ridge` and `valley`; `--contrast` is
  how far the faces differ in light and `--outline 0` leaves out every line.
- `wagara` has eight patterns, which the chains take in their order and then
  again: seigaiha (waves), ichimatsu (checks), asanoha (hemp leaves), kanoko
  (a fawn's spots), yagasuri (arrow feathers), shippo (circles that overlap),
  uroko (scales) and kikko (tortoise shell). Chains that `--color entity`
  or `model` gives one colour have one pattern. They bend over the form as
  cloth does, and suit `--style surface` best. They are laid on the picture,
  not on the molecule: in a movie they slide over a body that turns. `--hatch-lines` makes them
  larger or smaller and `--hatch-color` gives them one colour. Ligands have none.
- `hatch`, `engraving`, `line`, `blueprint`, `chalk`, `neon` and `cyber`
  bring their own background. `--background` replaces it and `--background none` leaves
  it out; the glow of `neon` and `cyber` is then translucent light, made
  for a dark backdrop.
- `cyber` draws the structure as a hologram: a dim fill whose rims are
  lit where the surface turns away, outlines that glow as in `neon`,
  scan lines across the picture, red and blue pulled a little apart, and
  a grid with corner marks on dark blue (the grid and marks are part of
  its background). `--fill` and `--glow` act as in `neon`; `--gloss`
  sets the rims' light. `--colors 0` gives a smooth glow.
- `--outline` is 1.4 for most looks, 2.1 for `comic`.
- `--outline-color` is untinted and takes the place of the look's ink and
  `--ink-tint`. In `hatch` the lines take it too unless `--hatch-color` is
  given; `--glass-ink` is over it for glass.
- `--contrast` acts in `toon`, `flat`, `soft`, `sketch`, `comic`, `neon`, `cyber`,
  `pixel` and `sticker`. In `toon`, `sticker` and `pixel` the darkest tone
  is black from about 3.
- `--saturation`: `sketch`, `hatch` and `chalk` are pale by design and
  keep more colour as it rises (`--look hatch --saturation 3`).
- `--fill 2` is twice as heavy and bright, 0.5 thinner.

</details>

**Line and dot size.** `--scale-lines` grows `--outline` with the
picture's width. Hatch lines and comic dots grow with it anyway;
`--hatch-lines 0.5` makes them twice as fine and `--dots 2.5` larger.

<details><summary>More on line and dot sizes</summary>

- `--scale-lines` takes `--outline` as the width in a picture 800 pixels
  wide, so a large picture shown small has the lines of a small one.
- `--dots 2.5` makes the dots two and a half times as large.
- The comic dots are 8.8 pixels a cell and the hatch lines 4.96 pixels
  apart at 800 wide, and both follow the picture's width either way, so a
  large engraving looks coarse at full size. `--hatch-lines` and `--dots`
  each run from 0.2 to 5; `--width 3200 --hatch-lines 0.25` keeps the
  5-pixel lines of an 800-pixel picture.
- The spacing belongs to the picture, not the molecule: `--zoom` and
  `--scale` leave it alone; to tie it to the molecule, divide
  `--hatch-lines` by the zoom.
- Without `--scale-lines` the dots follow the width of the picture as
  written (never finer than 4 pixels) and the hatch lines are never closer
  than 3.5 pixels. The two ways differ only where the picture's width is
  not the `--width` asked for, as with `--trim`, and below 364 pixels.

</details>

**Hatch.** The lines lay the shade as an engraver does, one direction,
then two, then three crossing as the shade deepens.

| Option | Effect |
|---|---|
| `--hatch-color '#2f4f8f'` | The lines' colour, and the outlines'. |
| `--hatch-paper '#ffffff'` | The paper the shapes are printed on. |
| `--hatch-angle 30` | Turns the three sets of lines together (default 45). |
| `--hatch-angle 'A=30,B=120'` | An angle per chain, so touching chains tell apart. |
| `--hatch-invert` | Lines in the light instead of the shade, for light lines on dark paper. |

<details><summary>More on hatch</summary>

- There are no lines in the light. The first direction appears thin and
  swells, a second crosses it, and a third, between the first two, comes
  in the deepest shade, which closes to solid ink past a shade of 0.9.
  `--contrast 0.5` keeps the lines thin without the third direction, and
  `--contrast 0` draws none.
- `--hatch-color` defaults to the ink, tinted as `--ink-tint` says;
  `--outline-color` still sets the outlines apart.
- `--hatch-paper` is tinted a fifth of the way by the shapes' colour, and
  can differ from a background such as `'#e8dcc0'` or `none`.
- `--hatch-angle 30`: the first set at 30 degrees anticlockwise from
  level, the second crossing at 120, the third 45 degrees below the first.
  The default, 45, has the third level.
- By chain, chains are named as in `--chain-color`; a chain not named
  keeps the plain angle, which may be given too. At most 127 chains. A
  surface is hatched by the chain under each point (at the plain angle for
  glass of one `--glass` colour), a ligand by the chain it is filed under,
  and a chemical component at the plain angle.
- On a ribbon narrower than a few lines the crossing directions still meet
  as a lattice of diamonds; a coarser `--hatch-lines` or a lower
  `--contrast` thins it there.
- `--hatch-invert` works as on scraperboard, such as `--hatch-invert
  --background '#1d1b1a' --hatch-color '#f2ead8'`. The light lines never
  close up, however high `--contrast` is: they stop at their width at a
  shade of 0.9. The outline keeps the light ink; a crease within a broad
  shape (a cartoon, tube, surface, or the spheres of `atoms` and
  `--ligands spheres`) is cut in the paper's colour, as a dark groove.
  Balls and sticks keep light ink in their creases.

</details>

**Comic.** The shade is a halftone screen of round dots that grow with the
tone. `--contrast` sets how dark they are: 0.4 is near flat colour, about
2.5 black.

| Option | Effect |
|---|---|
| `--dots-color '#d0306f'` | Dots in one colour over the flat colours. |
| `--dots-angle 15` | Turns the rows of dots (default 45 degrees). |
| `--dots-pure` | Two tones: flat colour and solid dots, nothing else. |

<details><summary>More on comic</summary>

- Above a `--contrast` of 2 the dots spread as well (4 lays twice the tone
  of 2).
- With `--dots-color` the dots are no longer a darker shade of each
  colour, and `--contrast` sets how far they spread: 0.3 leaves small dots
  in the deepest shade, 3 covers most of the picture.
- `--dots-pure` draws each shape exactly its colour as given (no
  saturation boost) and dots of solid ink (`#121216`, `--outline-color` or
  `--dots-color`), with no second tone, gloss, depth fade or contact
  shadow on the colour. With `--dots-color` the outlines take it too;
  `--outline-color` sets them apart.
- The screen is amplitude-modulated: fixed cells, each dot a disc whose
  share of its cell is the tone at the cell's centre. Dots touch at a tone
  of about 0.79 and stay round as they grow, so they run together into
  scalloped edges and the paper between four of them is a pointed hole
  that closes at full tone.
- The tone is clear where light falls face-on, rises as the surface turns
  away, and is solid where the light grazes; creases and contact shadows
  add to it. It is blurred over about a cell, so a bump smaller than a
  cell makes no spot of its own.
- Under the dots, faces turned from the light are a flat shade darker, and
  contact shadows darken the colour half as much as in `toon`.

</details>

**Ascii.** The picture is a grid of characters, each cell twice as high
as it is wide, as in a terminal. A ramp of characters, `.:;=+*#%@`, gives
the tone; where the silhouette runs through a cell, or a long step in
depth crosses it, one of `- _ / | \` follows the edge's direction, so a
thin tube becomes a line of strokes along its course. Each character has
the colour of what it covers. A PNG sets the characters in Noto Sans Mono,
an SVG writes each row as a line of text that can be copied, and
`--format text` (or `-o` ending in `.txt`) writes the characters alone.

```bash
zdepict --look ascii -o 1crn.png 1crn.cif.gz
zdepict --look ascii --style surface -o 1ubq.svg 1ubq.cif.gz
zdepict --ascii-columns 64 --trim -o 1crn.txt 1crn.cif.gz
```

```text
                /-\
              /// \\\
             //     \\\
            //       \\\\             /-__
           ///         \\|           /##*+=_-----\\
           ||           |\           \\___=\\     \\\\
           ||           ||\              \\+|        \\\/@\
          /=     /-\    |||\       /--____-=|  /\      #%%/
         //;\\-//-:\\  /=||;\     /####***=/*\//%\\\___=//
        ///   -/   \---/:||;;\    \______=/  |/+*##*+=;//
        //            |;:| \=+\      \\\:\   |++\\\---/
       ||            |/::/ \=\+\       //%\\\\\%%%|
       \\\    _       \;+\_//-\=\\/--=/\\###*\\\##|
         \-----\\\\\  ||  \/    /*\=;:\++\\\_;;///
                  \\-:||      //%@@\\-\\%%\|
                      ||      |=\#%##\\\%%/|
                       \\     |**\\\_=;///
                        \%%\\\ |%%%|
                        +\#*++\\**//
                          \\-___//
```

| Option | Effect |
|---|---|
| `--ascii-columns 120` | Columns of characters (default: one for every 8 pixels of the width); the rows follow from the height. |
| `--outline 0` | Tone alone, without edges. |
| `--detail 2` | Edges at smaller steps in depth (`0.5` at larger ones). |
| `--contrast`, `--gloss`, `--occlusion`, `--fog`, `--saturation` | The tone and the colour, as in other looks. |
| `--outline-color '#ffffff'` | One colour for the edges. |

<details><summary>More on ascii</summary>

- The tone is read from the picture painted in grey in the `soft` look,
  contact shadows and all, so it follows the light and not the colour. On
  dark paper more light is a denser character; on light paper
  (`--background '#ffffff'`) the ramp runs the other way and the colours
  are darker.
- An edge is found as the ink of the other looks is: a neighbour that is
  background or nearer by a step (3 Angstroms, divided by `--detail`).
  Its direction is that of the structure tensor of the edges' normals in
  the cell; `_` is a level edge in the lower part of its cell.
- The characters are colourless in a text file. Written to a terminal they
  are in colour, 24-bit where `COLORTERM` says the terminal has it and
  xterm's 256 colours otherwise; `NO_COLOR` turns colour off.
- `--scale-lines` widens a character with the picture as it does the
  outline. The look has no drop shadow, no see-through surface, and no
  labels in text.
- The viewer page has the look too, its characters 8 pixels of the page
  wide; an SVG saved from it is copyable text.

</details>

## View

The view is chosen from the structure's shape: its longest extent across
the picture and its thinnest toward the reader. The viewer's Save panel
writes `--rotate`, `--zoom` and `--pan` for the view on show.

| Option | Effect |
|---|---|
| `--rotate x,y,z` | Turns the view by degrees about the picture's axes. |
| `--zoom 2` | Enlarges about the centre. |
| `--pan 0.1,0` | Moves the picture by parts of its width and height. |
| `--center-on ':VIA'` | Puts a selection's centre at the middle of the picture. |
| `--mirror` | Flips the view left for right: a mirror image. |
| `--views six` | Draws several views in one go. |
| `--camera …` | Gives the whole view outright, as another program's window has it. |

<details><summary>More on the view</summary>

- The view never depends on `--width` and `--height`, which set only the
  scale, so one `--rotate` means the same turn at every size and in every
  format. To fill a tall picture, use `--upright` (or `--rotate 0,0,90`).
- `--rotate` turns about the picture's x, y and z axes, in that order.
- `--camera` takes 13 numbers: the three rows of a rotation, then the
  point drawn at the middle of the picture, then the pixels per Angstrom.
  The rows are the picture's x (right), y (up) and z (toward the reader)
  axes, written in the structure's coordinates. The view no longer depends
  on the structure's shape, so the same numbers give the same picture of
  any file in the same coordinates. `--rotate`, `--mirror`, `--zoom` and
  `--pan` apply after it; `--scale` and `--center-on` are over its scale
  and its centre. zdepict draws without perspective, so a view from a
  program with a perspective camera matches at the depth of the point in
  the middle, and parts nearer or farther are a little smaller or larger
  there than here. The [add-ons for ChimeraX and PyMOL](addons.md) write
  it. It applies to PNG and to an SVG that is shaded; one that is plain
  takes its turn alone.
- `--pan` applies after the zoom: `0.1,0` is a tenth of the picture's
  width at any zoom.
- `--center-on` holds at any `--zoom`, so `--zoom 3 --center-on ':VIA'` is
  a close-up; `--pan` moves from there. A selection of nothing is warned
  of and changes nothing. It applies to PNG (and `--where`), a shaded SVG,
  movies, whose every frame has the selection in the middle, and spins, not
  to an SVG that is plain, nor do `--zoom` and `--pan`.
- `--mirror` has the wrong handedness (left-handed helices, D amino
  acids): it is for pictures that face each other. It applies after
  `--rotate`, `--upright`, `--along` and the rest of the view, and before
  `--zoom` and `--pan`, so `--pan 0.1,0` still moves right. A movie spins
  the other way.
- Light, shadow, hatch lines and comic dots are not mirrored (the light
  stays at the upper left), so the picture is not the plain one's pixels
  reversed. `--where` and `-v` give places in the mirrored picture, and
  `-v` says it is a mirror image. `--mirror` applies to PNG, SVG and
  movies.

</details>

**Several views.** `--views` draws one structure from several sides at
once, all at one scale: on one sheet with `--output`, or as a file each
with `--out-dir`.

```sh
zdepict 4hhb.cif.gz --views six --width 480 --height 400 -o sides.png
zdepict 4hhb.cif.gz --views front,right,top --out-dir views
```

![Six views of 4hhb on one sheet](gallery/views-six.png)

<details><summary>More on --views</summary>

| In the list | Views |
|---|---|
| `front`, `right`, `back`, `left`, `top`, `bottom` | That side of the structure, turned to the reader. `front` is the view as it is without `--views`. |
| `corner` | From the front, the right and above at once. |
| `six` | The six sides, in the order above. |
| `8` | That many round the upright axis, evenly, as a movie turns: `y000`, `y045` and so on. |
| `y30x-20` | Turned by these degrees about the picture's axes, in the order written. |

- They are joined with commas, such as `corner,4`, up to 72 in all, each
  once.
- Every view starts from the one that `--rotate`, `--upright`, `--along` and
  the rest give.
- The sheet is a PNG. `--width` and `--height` are the size of each view on
  it, rows are filled from the left, and `-v` lists which view is where.
  `--columns` sets the columns. With `--trim`, each view is cut to the size
  that the largest needs.
- With `--out-dir` the files are named after the input and the view, such
  as `4hhb-front.png`, and may be SVG. Several inputs may be given: each has
  a scale of its own, unless `--scale` gives them one.
- `--letters a` letters the views on the sheet as the panels of a
  [figure](#figures) are lettered, with `--letter-size`, `--letter-place`,
  `--letter-style` and `--gap`. Without it the sheet has no names on it.

</details>

**Upright.** `--upright` stands the longest extent up the picture, its
thinner end up; `--lengthwise` lays it across, the thinner end to the
right. `--upright-end thick` puts the bulk there instead.

```sh
zdepict 4hhb.cif.gz --upright --width 600 --height 900 -o upright.png
```

<details><summary>More on --upright</summary>

- A tall picture suits `--upright` and a wide one `--lengthwise`.
  `--upright-end thick` suits a molecule whose bulk is in its arms, such as
  an antibody. `--lengthwise` and `--upright-end` imply `--upright`.
- The view still looks along the same line; the picture is turned about
  it so that the smallest box around the backbone and ligands, as drawn,
  stands on its shorter side (or lies on it, for `--lengthwise`). The
  smallest box keeps a long straight part upright, such as a coiled coil,
  and lays an L along its longer arm.
- The thinner end is found by the sign of the third moment of the
  backbone and ligands along that axis.
- Both go by what is drawn: a hidden chain or ligand is no part of the box.
- `--rotate` applies after them. With `--along` the view still looks down
  the axis and the picture is turned about it the same way.

</details>

**Symmetry axes.** `--along 5` looks straight down a five-fold axis, as
of a virus capsid with `--assembly 1`. `--upright-axis 7` stands a
seven-fold axis up the picture instead, a pore seen from the side.

```text
zdepict: 2dga.cif.gz: no 6-fold axis; found: 3-fold, 2-fold. A ring of 6 made as 2 rings of 3 has no 6-fold axis; if this is one, --along 3 looks down its axis
```

<details><summary>More on --along and --upright-axis</summary>

- Examples: `--assembly 1 --along 3` and `--along 2` look down a capsid's
  other axes; `3o44 --assembly 1 --upright-axis 7` stands a heptamer up;
  `1uun --assembly 1 --upright-axis 8 --upright-end thin` stands the MspA
  goblet on its cup. `--upright-end thin` or `thick` chooses the end of
  the axis that goes up, by the third moment of the atoms along it.
- A structure with no such axis is an error (exit status 1) whose message
  lists the axes it has, as above.
- The axis comes from the `--assembly` operators: two copies of the same
  chains that differ by a turn of 360/n degrees, the first such pair in
  the file's order. Failing that, and without `--assembly`, the first
  chain of each entity is superposed on the others of that entity (trace
  atoms of residues numbered alike); a turn of 360/n degrees, within
  three, with little slide along the axis gives it. So `5a12 --along 5`
  works with or without `--assembly`. Of an entry with two rings, such as
  `3anz` without `--assembly`, the axis is that of the first ring.
- `--along` takes the end of the axis nearer the automatic view;
  `--rotate`, `--zoom` and `--pan` apply after it, so `--rotate 0,0,36`
  turns the picture about the axis.
- `--upright-axis` turns as little as it can from the automatic view
  (after `--upright`, if given): the end nearer the top goes up. `--rotate
  0,0,180` stands the picture on its other end and `--rotate 0,90,0` turns
  it about the axis.
- With `--along`, `--upright-axis` stands another axis square to the first
  up the picture, turning the picture about its centre only. Both of one
  order (`--along 7 --upright-axis 7`) is a usage error (exit status 2).
- With `--upright-axis`, `--upright-end` does not imply `--upright`;
  given with `--upright` too, it is the end `--upright` stands up, and the
  axis keeps the end nearer the top.
- They apply to PNG, SVG and turning movies; a movie and `--format html`
  stop with the same message when there is no axis. The viewer does not
  stop: it shows the usual view and says why in its corner.

</details>

**Scale and size.** `--scale 6` draws at six pixels per Angstrom instead
of fitting the picture. `--trim` makes a PNG only as large as what is
drawn, with `--width` and `--height` as the most it may be.

```sh
zdepict 4hhb.cif.gz --scale 6 --trim --width 4000 --height 4000 -o 4hhb.png
```

<details><summary>More on --scale and --trim</summary>

- `--scale` lets pictures of different structures be laid side by side at
  one scale; what does not fit in `--width` and `--height` is cut off.
- Where `--width` or `--height` is too small for a `--scale` or `--zoom`
  picture, it is cut and a warning gives the size that would hold it all,
  such as `--width 1225 --height 758`. A fitted picture never warns.
- `--scale` fixes the scale, not the position: each picture is centred on
  what it draws. To register shots of one entry, use `--keep-frame`.
- `--trim` leaves a margin of `--trim-margin` pixels (default 20).
  `--trim-margin 0` ends the picture about 2 A past the atoms, with room
  for the ink and the drop shadow. With `--trim` the scale is fitted with
  `--trim-margin` in place of the usual 20 pixels.

</details>

**Measurements.** `-v` reports the size and scale of the PNG it wrote,
and lines that measure what is drawn, for captions, scale bars and
dimension lines.

<details><summary>More on what -v measures</summary>

Positions are in the coordinates of `--where` (the top left corner is
0,0) in the picture as written, `--trim` included.

| Line | Gives |
|---|---|
| `1eve: 102.7 x 77.0 Angstrom across the picture` | The picture's width and height in Angstroms. |
| `1qsu: what is drawn spans 8.0 x 86.0 Angstrom: its shapes, outline and shadow aside` | The size of the shapes, good to a pixel: the size to print beside a picture. It says so where the edge cuts them. |
| `1qsu: its longest extent is 88.5 Angstrom, between the centres of the atoms farthest apart` | The true length in three dimensions, of what is drawn. |
| `4hhb: those atoms are D LYS 120 NZ and B LYS 120 NZ` | The two atoms at its ends, named as `--where` names them (of an assembly, with the copy after `#`). |
| `1a4y: those centres lie at 731.7,145.1 and 51.0,416.4 pixels from the top left corner, 732.8 pixels apart in the picture` | Those ends in the picture, foreshortened where the extent runs toward the reader. They are atom centres, so may lie a little outside the shapes. |
| `1hsg: the frame it is fitted to spans 57.4 x 35.7 Angstrom, 725 x 451 pixels` | The box the picture is fitted to (and `--trim` cuts to), about 2 A past the atoms; with `--zoom` or `--scale` it may be larger than the picture. |
| `1ema: that frame lies 40 pixels from the left and 20 from the top` | Where that box is (negative past the edge). |
| `1ema: its shapes cover 660 x 482 pixels, 63 from the left and 61 from the top (outline and shadow aside)` | The box of the shapes in pixels. |
| `1ema: they stand on the point 393.0,543 (the middle of their bottom edge, from the top left corner)` | The base point, to stand the picture on a ground line or hang a label under. |
| `1qsu: B-factors coloured from 4.00 (blue) to 19.44 (red); the residues' values run from 4.00 to 25.96` | With `--color bfactor` or `putty`: the ends of the scale and the range, for a legend; with `--color plddt`, the bands and the range. |

</details>

## Where atoms are

`--where <selection>` writes, after the PNG, one line per atom with its
place in the picture, so labels can be placed on it. The fields are
separated by tabs.

```text
$ zdepict 6a2w.cif.gz --where ':CA' -o 6a2w.png
B	CA	201	CA	494.5	503.1
C	CA	202	CA	574.3	508.5
```

| Option | One line for each | Fields |
|---|---|---|
| `--where` | atom | chain, residue name, number, atom name, x, y |
| `--where-centroid` | residue, at the centre of its selected atoms | chain, residue name, number, x, y |
| `--where-copies` | chain of each copy, at the centre of its selected atoms | chain, x, y |
| `--where-b` | polymer residue, as `--where-centroid` | chain, residue name, number, x, y, B-factor, colour, secondary structure |
| `--where-depth` | (adds to all four) | B-factor and depth |

<details><summary>More on --where</summary>

- The picture must be written with `--output`. Lines go to standard
  output.
- The chain is by the id `--chain-ids` chooses, the residue number has
  its insertion code where it has one (`56A`), and x and y are pixels from
  the top left corner of the picture as written, after `--trim` (the
  middle of the first pixel is 0.5,0.5).
- With `--assembly` every line ends with the copy, counted from 1 in the
  order the assembly's operators make them:

```text
$ zdepict 1a8r.cif.gz --assembly 1 --where ':GTP@PG' -o 1a8r.png
P	GTP	401	PG	414.0	145.1	1
P	GTP	401	PG	414.0	454.9	2
```

- Only atoms the picture shows are written: not those of hidden chains,
  residues or ligands, nor those outside the picture. Unlike other
  selections, `--where` names atoms one by one, so `/A:10@CA,CB` is two
  lines.
- Of several, `--where` lines come first, then `--where-centroid`, then
  `--where-b`. They need one PNG: with an SVG, a movie, the viewer or
  `--out-dir` they are a usage error.
- `--where-centroid ':HEM'` gives one place for each haem, to label each
  ligand once.
- `--where-copies` uses the file's `label_asym_id` chains whichever ids
  `--chain-ids` writes, so in mmCIF `--where-copies ligand` gives a line
  per ligand and `'/A,B'` none for the ligands of A and B. Lines come in
  the order of the chains' first atoms. `3o44 --assembly 1 --where-copies
  protein` gives the centre of each of seven subunits.
- `--where-b` gives the B-factor of the residue's trace atom (`CA` or
  `P`), to two decimals, whatever atoms the selection names; the
  residue's colour as `#rrggbb` before light and ink (the pLDDT band's
  colour with `--color plddt`, the paint with `--paint`); and `H`
  (helix), `E` (strand) or `-`. In a predicted model the B-factor is the
  pLDDT, so a chart can match the picture's bands exactly. Ligands, ions
  and untraced residues have no line.
- `--where-depth` adds the B-factor and the depth in Angstroms toward the
  reader from the middle of the structure (positive in front), of the
  atom or the mean of the atoms the line places, so a script can dim
  labels at the back. Of a chemical component it adds nothing.

```text
$ zdepict AF-A0A024R1R8-F1-model_v6.cif.gz --where-b 'protein & @CA' -o af.png
A	MET	1	49.8	245.5	57.69	#3f5fd8	-
A	SER	2	73.2	247.1	55.72	#3e65d8	-
$ zdepict 1udt.cif.gz --where-centroid ':VIA,817' --where-depth -o 1udt.png
A	GLN	817	548.4	282.2	24.73	-4.3
D	VIA	1000	528.1	269.2	36.47	1.0
```

- A chemical component (a CCD file such as `4DY.cif`, or a small
  molecule) is one residue: chain `-`, number `1`, the component's id as
  residue name (of a small molecule, its name, or `UNL`), and each atom's
  name from the file or else its element and place, such as `C3`. `all`,
  `ligand`, `:4DY` and `@C1,C2` select in it; `--where-b` writes nothing.

```text
$ zdepict 4DY.cif --where-centroid all -o 4dy.png
-	4DY	1	349.5	288.7
```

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

## Movies

```bash
zdepict -o 4hhb.gif 4hhb.cif.gz
zdepict -o md.mp4 -t md.xtc md.pdb
```

An output named `.gif`, `.apng`, `.mp4` or `.webm` is a movie: one full
turn of the structure, or with `--trajectory` the frames of a simulation.
MP4 and WebM need `ffmpeg` on the `PATH`.

| Option | Effect |
|---|---|
| `--frames 72` | Frames of a full turn. |
| `--first`, `--last`, `--stride` | Which frames of a trajectory. |
| `--fps 20` | Frames per second. |
| `--no-align` | Frames not superposed. |
| `--no-whole` | Molecules left as the periodic box cuts them. |
| `--smooth-frames 9` | Each frame the average of nine. |
| `--models` | Plays the input's models, such as an NMR ensemble. |

<details><summary>More on movies</summary>

- The trajectory (`.xtc`, `.trr`, `.dcd`, AMBER NetCDF `.nc`) gives the
  positions of the input's atoms, so both must hold the same atoms in the
  same order. The input may then also be GROMACS `.gro` or AMBER
  `.prmtop`. A chemical component turns too.
- Frames are superposed on the first one over the CA (or P) atoms, so the
  molecule holds still while it moves internally. With `--no-align
  --no-whole` they are drawn as stored.
- Molecules that the periodic box has cut are made whole, so a trajectory
  needs no `gmx trjconv -pbc` or `cpptraj autoimage` first. Chains that
  touch are laid side by side, and ligands, ions and lipids next to them.
  What is bonded is told from the distances in the first frame drawn, and
  which chains belong together from which are closest there, across the
  box's faces; where that is not what you mean, prepare the trajectory
  yourself. One that is whole already is drawn as it is. A still `.gro` is
  not made whole.
- The view, the scale and the secondary structure are those of the first
  frame drawn. Water and bath ions (`SOL`, `WAT`, `TIP3`, `NA`, `CL`, ...)
  are left out. Every drawing option applies, looks included.
- `--smooth-frames` averages each frame with those around it (fewer at the
  ends), after the superposition, to take out thermal jitter; a group that
  spins within the window is drawn shrunk. An even number counts as the
  next odd one, and with `--stride` the neighbours are the frames drawn.
- `zdepict --models -o 1l2y.gif 1l2y.cif.gz` is the NMR ensemble, model by
  model. A model whose atoms are not those of the first is left out.
- GIF and APNG are written by zdepict. APNG keeps the transparent
  background and full colour and is the largest; the others are laid on
  `--background` (white by default). A GIF frame has 256 colours of its
  own.
- `--out-dir frames -t md.xtc md.pdb` writes numbered PNG (or SVG) frames
  instead, for your own encoder.
- `-o md.html -t md.xtc md.pdb` writes a viewer that plays the trajectory
  (below).

</details>

## On a web page

```bash
zdepict 4hhb.cif.gz --format spin --out-dir hero --width 720 --height 720
```

`--format spin` writes a turntable for a web page into the folder: the
frames of one turn as WebP with a transparent background, each named
after its angle in degrees (`4hhb-000.webp` ... `4hhb-355.webp`),
`zdepict-spin.js`, and `4hhb.html`, a page that shows them. The frames are encoded by `ffmpeg`, which has to be
on the `PATH` with libwebp. On a page of your own:

```html
<script src="hero/zdepict-spin.js" defer></script>
<zdepict-spin src="hero/4hhb-###.webp" step="5" fine="45" alt="Haemoglobin"></zdepict-spin>
```

The structure turns in 3D but is drawn as zdepict draws it: the element
plays the frames. By itself it rocks to either side; with a mouse over it,
it turns toward the pointer; a drag turns it and lets it coast. Its size is
the element's: give it a CSS `width`.

| Attribute | Effect |
|---|---|
| `src` | The frames; the run of `#` is the angle, padded with zeros to that many digits. Without a `#`, the file of shapes or the mesh (below). |
| `step="5"` | Degrees between frames: 360 / `--frames`. |
| `fine="0"` | Degrees to either side of the first view with a frame for every degree (`--spin-fine`). |
| `idle="rock"` | What it does by itself: `rock`, `turn` or `still`. |
| `swing="30"` | Degrees to either side that it rocks; keep it within `fine`. |
| `period="9"` | Seconds of one rock (of one turn: 40). |
| `follow="40"` | Degrees it turns toward the pointer; `0` for none. |
| `drag="off"` | A drag does not turn it. |
| `alt` | What it shows, for a screen reader. |

A picture inside the element is seen until the structure is drawn, and
stays where it cannot be: without JavaScript, without WebGL 2 for a
`spin-3d`, or when the file is missing.

```html
<zdepict-spin src="hero/4hhb-###.webp" step="5" fine="45" alt="Haemoglobin">
  <img src="hero/4hhb-000.webp" alt="Haemoglobin" style="display: block; width: 100%">
</zdepict-spin>
```

### As sharp as an SVG

```bash
zdepict 4hhb.cif.gz --format spin-svg --out-dir hero --width 720 --height 720
```

`--format spin-svg` writes no frames but the shapes an SVG is painted from,
in 3D, as `4hhb.json`; the same element paints them at whatever angle it is
at:

```html
<script src="hero/zdepict-spin.js" defer></script>
<zdepict-spin src="hero/4hhb.json" alt="Haemoglobin"></zdepict-spin>
```

It is sharp at any size and on any screen, turns without steps, and is
small: for 4HHB about 80 kB as a web server sends it (gzip), where the
frames are 13 MB. `ffmpeg` is not needed. It looks as an SVG with `--svg plain` does:
flat ribbons, no shading or shadows. For those, a look, a surface or
see-through glass use `--format spin-3d`. `step` and `fine` do nothing
here, nor do `--frames` and `--spin-fine`.

### As solid as the viewer

```bash
zdepict 4hhb.cif.gz --format spin-3d --out-dir hero --width 720 --height 720
```

`--format spin-3d` writes the geometry itself, as `4hhb.mesh`, and the same
element draws it with WebGL, with the painter the [HTML viewer](viewer.md)
moves with, but without the viewer, its controls or its WebAssembly:

```html
<script src="hero/zdepict-spin.js" defer></script>
<zdepict-spin src="hero/4hhb.mesh" alt="Haemoglobin"></zdepict-spin>
```

It has the thickness, shading, shadows and outlines of a PNG, in the look
asked for, turns without steps and is sharp at any size. Surfaces and
`--see-through` work too. `zdepict-spin.js` loads `zdepict-spin-3d.js` from
beside itself when there is a mesh to draw: keep the two together.

| | `spin` | `spin-svg` | `spin-3d` |
|---|---|---|---|
| Looks like | the PNG, exactly | the SVG with `--svg plain` | the PNG, nearly |
| 4HHB, as sent | 13 MB | 80 kB | 320 kB |
| 1CRN, as sent | | 6 kB | 35 kB |
| Script, as sent | 7 kB | 7 kB | 29 kB |
| Needs | `ffmpeg`, to write it | | WebGL 2 in the browser |

<details><summary>More on spins</summary>

- Frame 1 is the view the other options give (`--rotate`, `--upright`, ...);
  the frames turn about the picture's vertical axis, all at the scale
  that holds the whole turn. Every drawing option applies, looks
  included; the background stays transparent unless `--background` is
  given.
- A slow turn shows steps of 5 degrees, even with the frames faded into
  each other, so the element rocks and follows the pointer within
  `--spin-fine` (45 degrees), where there is a frame for every degree.
  The rest of the turn, seen only while it is dragged round, has a frame
  every 5 degrees (`--frames 72`); `--spin-fine 180` makes it all fine.
  `--frames` has to divide 360, since frames are named after whole
  degrees.
- Frame 1 is fetched first and the rest once the element is in sight,
  nearest to frame 1 first. It stops while out of sight, and rests on
  frame 1 for those who ask for reduced motion.
- For 4HHB at 640x640 the 144 frames (`--spin-fine 45`) are about 13 MB,
  and at 480x480 about 8 MB. The 91 frames within 45 degrees come
  first.
- A spin turns a still structure: not with `--trajectory` or `--models`.
- The page written with a `spin-svg` holds a copy of the shapes, so that it
  shows them when opened as a file: a browser loads no JSON there. On a
  page of your own they can be inside the element too, in a
  `<script type="application/json">`, in place of `src`.
- The shapes of a `spin-svg` are painted anew for every picture. The more
  there are the more work that is: atoms as `--style atoms`, `sticks` or
  `balls` are thousands even for a small protein.
- A `spin-3d` has no `pixel` and `ascii` looks, no glass in the `sticker`
  look, and not `--fill`, `--glow`, `--saturation`, `--dots-angle` and
  `--hatch-lines`: zdepict says so and writes nothing.
- The mesh is gzipped already, so a web server need not be. A surface is
  larger than a cartoon: that of 4HHB is 660 kB, and as glass over a
  cartoon 1 MB. Its page holds a copy, as that of a `spin-svg` does: on a
  page of your own, base64 in a `<script type="application/octet-stream">`.
- Where the graphics processor cannot keep up, a `spin-3d` takes fewer
  samples and then fewer pixels. Six of them at most keep their WebGL
  context; past that, those out of sight give theirs up and are set up
  again when they come back.
- The picture to put inside a `spin-3d` is a PNG, and inside a `spin-svg`
  an SVG with `--svg plain`, drawn at the same `--width` and `--height` with the `--scale` of
  the spin: the number after `"scale"` at the start of its file
  (`gzip -dc 4hhb.mesh | head -c 100`, `head -c 100 4hhb.json`). By itself
  a picture is drawn larger, since it need not hold the whole turn. It may
  be some pixels off to a side, which `--pan` corrects.
- A `spin-svg` draws the heavier outline around the whole, where a plain SVG
  draws it around each chain.

</details>

## PNG or SVG

PNG is the default because it is smaller and looks the same everywhere.
SVG scales without loss and can be edited in a drawing program.

```bash
zdepict 4hhb.cif.gz -o 4hhb.svg               # as the PNG, in shapes
zdepict 4hhb.cif.gz --svg chains -o 4hhb.svg  # a group for each chain and ligand
zdepict 4hhb.cif.gz --svg plain -o 4hhb.svg   # flat shapes, a smaller file
```

An SVG is the picture a PNG is, in every look and with `--see-through`: its
light, contact shadows, drop shadow, highlights, lines and depth fade are
shapes, sharp at any size, and so are the dots of `comic`, the lines of
`hatch`, the glow of `neon` and the squares of `pixel`. `--svg plain` draws
flat ribbons and tubes with an outline instead, without shading or shadows.
`silhouette`, `cutout` and `ascii` have a drawing of their own, without glass.
Text (`--format text`, or `-o` ending in `.txt`) is the characters of the
`ascii` look.

With `--svg chains` the picture is the same and comes apart. All that is seen
of chain A, its colours, shade and lines, is in the group `chain-A`, and its
haem, which the file calls chain E, in `HEM-E`, so that a drawing program or a web page can recolour,
hide or move one alone:

```css
#chain-B { opacity: .2 }
#chain-A:hover { filter: brightness(1.2) }
```

<details><summary>More on PNG and SVG</summary>

- `--svg chains`: the groups go from the farthest to the nearest, each with
  the layers of its look in it (`chain-A-fill`, `chain-A-shade`,
  `chain-A-ink`) and a `<title>`, which a browser shows at the pointer. The
  ids are those of `--chain-ids` (with `auth` the haem is `HEM-A`), with a `_`
  before a ligand's that begins with a digit; the copies of an assembly end in `-2` and
  on, and the waters are one group, `water`. A group holds what is seen, so
  behind a chain moved away there is a gap. The shadow, the glow of `neon`
  and `cyber` and the grain of `chalk` lie on the whole picture and stay in
  layers of their own, with the glowing lines in `chain-A-ink` after them.
  In `papercut` each sheet has the groups (`sheet-1-chain-A`), and with
  `--see-through` they are `glass-chain-A` and `under-chain-A`. `pixel` with
  glass has none, nor has a small molecule.
- For `4hhb` at 640x480 the PNG is about 70 kB, the shaded SVG 870 kB and
  the plain one 640 kB; as a web server sends them (gzip) 70, 320 and
  130 kB.
- How large a shaded SVG is depends on the look and on how much there is to
  see: at 800x600 `1crn` is 30 kB in `pixel`, 150 to 300 kB in most looks,
  400 kB in `neon` and `soft` and 700 kB in `cyber`; `4hhb` in `cyber` is 3
  MB, and with a cartoon under glass 1.5 to 2.5 MB.
- A shaded SVG is in layers, each a group: `shadow`, `fill`, `shade`,
  `gloss`, `ink` and `fog`, from the back to the front. A look adds its own:
  `border` (`sticker`), `dots` (`comic`), `lines` (`hatch`), `paper` (the
  grids of `blueprint` and `cyber`), `scan` (`cyber`), `glow` (`neon` and
  `cyber`) and `grain` (`chalk`); `pixel` has `pixels` alone. `fill` has one path
  for each colour, flat and as it was given, and the light on it is black
  and white of some opacity in the layers above. So a chain is recoloured by
  changing the fill of one path, and a layer such as the shadow or the fog
  goes when its group is deleted. It uses no filters, gradients or masks,
  which some programs do not draw; the grain of `chalk` is a pattern, and
  without an outline, as in `soft`, a clip path trims the layers.
- With `--see-through` there are such layers for what is under the glass
  (`under-fill` and so on), for the glass (`glass-fill`), in a group `glass`
  whose `opacity` is that of the glass, and for what is drawn over it
  (`over-fill`).
- `--colors` does not apply to an SVG, but for the 28 colours of `pixel`.
- A shaded SVG takes the options a PNG does, `--zoom`, `--pan`,
  `--center-on` and `--camera` among them, but `--trim`. What a PNG fades is
  in steps: 16 for the shadow, 6 to 7 for the contact shadows and the fog,
  20 for the light of `soft` and 12 for a glow.
  Of more than 128 colours, such as those of a B-factor scale on a surface,
  the nearest are drawn alike.
- It is traced from `--supersample` samples to a pixel, so `--width` and
  `--height` set how fine its shapes are, and a larger picture has more
  detail and is a larger file.
- In a plain SVG each stretch of ribbon and tube is a path of its own, far
  to near. Its lines have two weights: the edge of each chain or hetero
  group, where it meets another or the background, is heavier than the
  lines within it. The heavy lines are drawn last, one path per chain or
  group, in a group of their own (`<g id="edges">`) that an editor can
  select, recolour or delete.
- `--scale` gives an SVG its scale as it gives a PNG one, and `--dpi` its
  size in mm (see [Print size](#print-size)).

</details>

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

## The viewer page

`--format html` (or `-o` ending in `.html`) writes the [viewer](viewer.md)
with the structure in it, opening with the options given. A link can open
it on a structure fetched by its ID: see [Links](viewer.md#links).

<details><summary>More on the viewer page</summary>

- The page opens with the style, look, colours, the view (`--rotate`,
  `--zoom`, `--pan`) and `--background`, which its Background control then
  shows. `--no-shadow` unticks its Drop shadow.
- `--background none` gives the page no background of its own, but a look
  with its own paper keeps it there.
- `--label`, `--label-size`, `--label-color`, `--legend`, `--scale-bar`
  and `--scale-bar-at` are drawn over the page's picture.
- The page fits the picture to the sphere round the structure, so that it
  keeps its scale as it turns. `--steady` fits a PNG the same way, and
  the page's Command writes it, so that the command draws what the page
  shows.

</details>
