# Command line

```bash
zdepict -o 4hhb.png 4hhb.cif.gz
```

The format follows the output file's extension. The same input and options
always give the same bytes. An option's value is the next argument or
follows the option after `=`: `--rotate 10,20,30` and `--rotate=10,20,30`
are the same, as are `--paint '/A:10=#d04a4a'` and
`--paint='/A:10=#d04a4a'` (the value is all that follows the first `=`).

```text
Usage: zdepict [options] <input>...
       zdepict view [options] [<input>]

Draws biomolecular structures and small molecules as 2D images.
Input is PDBx/mmCIF, BinaryCIF, PDB format or GROMACS .gro for a
structure, and a Chemical Component Dictionary file, SDF or molfile,
MOL2 or XYZ for a small molecule; any of them may be compressed with
gzip or Zstandard. The format is told from the content.

zdepict view opens the input in the viewer, in the browser: turn it,
choose how it is drawn, and save pictures or the command that makes
them. Without an input the viewer waits for a file to be dropped on
it. The options that say how to draw are where it starts from.

An option's value follows it as the next argument or after '=':
--rotate 10,20,30 and --rotate=10,20,30 are the same.

Output:
  -o, --output <file>     Write the image here (default: standard output)
      --out-dir <dir>     Write one image per input into this directory,
                          named after the input. Required with several
                          inputs or several components.
      --inputs <file>     Read more input paths from this file, one per
                          line
  -j, --jobs <n>          Draw this many images at once (default: one per
                          processor)
      --format <name>     png, svg, html, gif, apng, mp4 or webm
                          (default: from the output file's extension,
                          else png). html is a self-contained viewer:
                          drag to turn, change style and look, save
                          PNG. Without an input it is an empty viewer
                          to drop files on. gif, apng, mp4 and webm
                          are movies (below).
      --width <px>        Image width (default: 800)
      --height <px>       Image height (default: 600)
      --background <hex>  Background colour such as '#ffffff', or
                          'none' for a transparent one in every look
                          (default: transparent, or the look's own
                          paper for blueprint, chalk, neon and hatch)

What to draw:
      --assembly <id>     Draw this biological assembly instead of the
                          deposited coordinates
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
                          element, bfactor, hydrophobicity or residue
                          (default: auto; chain for several chains,
                          rainbow for one, element for sticks and
                          balls, bfactor for putty)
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
                          style of their own, or not at all with
                          'hidden', over their chain's, such as
                          'b>=70=surface' or '/A:40-60=sticks'. A
                          chain's runs of one style meet where they
                          join. May be given several times; a later
                          one is over an earlier one.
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
      --hide-ligands <ids>
                          Do not draw the ligands with these chemical
                          component ids, such as 'OLA,PEG,SO4'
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
      --trim              Make a PNG only as large as what is drawn and
                          its margin; --width and --height are then
                          the most it may be
      --trim-margin <px>  The margin --trim leaves around what is drawn,
                          its ink and its shadow; 0 for none (default:
                          20)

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
      --smooth-frames <n> Average each drawn frame with its neighbours,
                          n frames in all (an odd number), to calm a
                          jittery simulation (default: 1, none)
      --frames <n>        Frames of a full turn (default: 72)

PNG only:
      --look <name>       auto, toon, flat, soft, sketch, comic, hatch,
                          blueprint, chalk, neon, sticker, silhouette
                          or pixel (default: auto; toon for cartoons,
                          flat otherwise). sticker adds a white
                          border around the whole shape; silhouette
                          is flat shapes. These two apply to SVG too.
      --outline <px>      Ink width; 0 for none (default: the look's own,
                          1.4 for most)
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
                          grow with it
      --fill <0-8>        How heavily the chalk and neon looks fill
                          their shapes, as a multiple of their own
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
                          hatch look; 0.5 is twice as fine (default: 1)
      --hatch-color <hex> Colour of the lines of the hatch look, and of
                          its outline unless --outline-color is given
                          (default: the ink's, tinted as --ink-tint
                          says)
      --hatch-paper <hex> The paper the hatch look's shapes are printed
                          on, which their colour tints (default: the
                          background)
      --hatch-invert      Lay the hatch look's lines in the light
                          instead of the shade: give a light
                          --hatch-color on a dark --background
      --hatch-angle <deg> Angle of the hatch look's first set of
                          lines; the second crosses it and the third
                          runs 45 degrees below it (default: 45).
                          Also by chain, as --chain-color names them,
                          such as 'A=30,B=120' ('*' every chain not
                          named)
      --glow <0-8>        Reach of the glow of the neon look, as a
                          multiple of its own; 0 is none (default: 1)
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

## Input

- PDBx/mmCIF text, BinaryCIF and the legacy PDB format are told apart by
  their content, not by the file name. Any of them may be compressed with
  gzip or Zstandard.
- Of a residue or ligand with alternate positions (`label_alt_id`, column
  17 of a PDB file), one is drawn, the same for polymer residues, ligands
  and waters: the first in the file, which is `A` in nearly every entry
  and as a rule the one of highest occupancy. `--altloc B` draws `B`
  instead wherever a residue has it, and the first elsewhere: saquinavir
  in `3oxc` is bound both ways round, `A` at 0.51 and `B` at 0.49, and
  `--altloc B` turns it over. Every picture and `--where` show the same
  atoms. There is no way to draw all of them at once: the bonds and the
  trace would join one position to the other.
- A ligand or a water that exists at one alternate location alone, such
  as a water placed only in conformation A, belongs to that conformation
  and is left out of the others: `1m1q --waters` has 251 waters without a
  letter, 21 at `A` alone and 23 at `B` alone, and draws 272 by default
  and with `--altloc A`, 274 with `--altloc B`. A polymer residue is never
  left out so: one at `A` alone is drawn at `A` with `--altloc B` too, so
  that its chain does not break into two where the other conformation was
  not modelled. A residue whose alternates are all at other letters than
  the one asked for (`C` and `D` where `B` is asked for) keeps its first,
  as before. `--list` says which ligands and how many waters are left out
  so, and which letters the chains have (see `--list`).
- The view, its centre and the frame of `--keep-frame` are those of the
  entry at its first alternate location whatever `--altloc` says, so that
  `--keep-frame` shots at `A` and at `B` lie exactly over one another:
  every atom without alternates is at the same pixel in both.
- `--altloc '<selection>=<letter>,...'` chooses the letter part by part:
  `1o5x --altloc '/B:165-176=B,:2PG=A'` draws the loop 165 to 176 of
  chain B at `B` and the 2-phosphoglycerate at `A`, and everything else at
  the first letter. A selection names whole residues (each residue any of
  whose atoms it names), found in the entry at its first letter; a later
  pair is over an earlier one, and a plain `--altloc B` given as well is
  the letter for the rest. The pairs are split at the comma after each
  letter, so a selection may hold commas of its own (`/A:10,15=B`). A
  residue that does not have the letter its selection asks for keeps its
  first, as above, and the view and frame are the same as ever.
- In a PDB file a chain's `TER` ends its polymer: a `HETATM` after it is a
  ligand. An `ATOM` after it takes the chain up again, so that a chain
  written in stretches with `TER` between them (as when the chain ids of a
  model are rewritten to draw its parts apart, `A`, `B`, `A`, `B`) is one
  chain of polymer in each id, its stretches joined in the file's order,
  and every stretch is drawn and coloured as polymer: `--color plddt`
  colours the second stretch of `A` by its own pLDDT.
- PQR files are read as PDB format, whether their atom records are in
  PDB's columns or set apart by spaces (with a chain id or without).
- A file with `chem_comp_atom` and no `atom_site` is a chemical component
  (below).
- GROMACS `.gro` is told by its content too (a count on the second line,
  then atoms in fixed columns), also in the viewer. It names neither chains
  nor polymers: a residue with a `CA`, `P` or `C4'` is traced, anything
  else is a hetero group, everything is one chain `A`, and water and the
  bath's ions are left out by name. With a trajectory on the command line
  a file named `.gro` is read by ztraj instead, to the same picture.
- A small molecule is drawn as a chemical component is (below): an MDL
  molfile or SDF (V2000 or V3000, the first record), a Tripos MOL2 file
  (the first molecule) or an XYZ file (the first frame). XYZ has no bonds,
  so atoms closer than 1.9 A are bonded, 1.3 A with hydrogen, 2.45 A with
  anything heavier than fluorine; an aromatic bond of the other two is
  drawn single. Hydrogens are left out unless `--hydrogens` is given.

## Styles

- `cartoon`: helices as ribbons, strands as arrows, coil and nucleic acid
  backbone as tubes with a rod per base, ligands as ball and stick.
  `--helix cylinder` draws each helix as a straight cylinder along its
  axis instead, and the loops either side run to the middle of its ends. `--nucleic slabs` draws a flat box over each base, and
  `--nucleic rings` fills the sugar and the rings of each base; both need
  the atoms of the base and fall back to the rod without them. An SVG
  always draws the rod. Helices and strands are those the entry records
  (`struct_conf`, `struct_sheet_range`, `HELIX`, `SHEET`); a chain it
  records none for is assigned them from the geometry of its trace atoms,
  and so is everything with `--ss compute`. An entry that records
  helices but no strand at all, as AlphaFold DB models do, is assigned
  from geometry as `--ss compute` would where that finds strands, and
  `-v` says so ("assigned (the file records no strands)"); where it
  finds none, as in an all-helical entry, the record is kept. `--ss`
  chooses, as described below.
- `backbone`: one smooth tube along each chain, whatever its secondary
  structure. `--backbone-scale 0.3` makes the tube that much as thick,
  from 0.2 to 5, for fine filaments; it applies to `--within backbone`
  too, and not to `putty` or the coil of a cartoon.
- `putty`: that tube with a radius that follows the B-factor, from 0.2 A at
  the entry's lowest to 1.5 A at its highest (over two standard deviations
  either side of the mean), coloured by B-factor unless told otherwise.
- `sticks`: every heavy atom's bonds as thick sticks. The bonds inside a
  residue are those its component records, or else atoms closer than
  1.95 A (2.2 A with sulfur or heavier); residues are joined `C` to `N` and
  `O3'` to `P`.
- `balls`: the same bonds as thin sticks between balls.
- `atoms`: one sphere per heavy atom.
- `residues`: one sphere per residue.
- `surface`: the molecular surface of the polymer, with the ligands as
  ball and stick on it. It is a Gaussian surface: the level set of a sum of
  Gaussians, one per atom, which is a sphere of the van der Waals radius
  plus 0.3 A around a lone atom and fills crevices narrower than an atom.
  It is not the solvent-excluded surface, but like that it closes what a
  water molecule (a probe of 1.4 A) cannot pass: a hole an Angstrom or two
  wide through a loop of chain, which a sum of Gaussians leaves open and
  which glass (`--see-through`) would show as a hole in it. The grid it is sampled on is
  0.8 A, coarser for very large structures. Each patch has the colour of
  the atom nearest it, so every colouring applies; `element` colours it by
  atom. In an SVG the surface is its faces toward the reader in two
  tones, with ink along its outline and where two chains meet, on a
  coarser grid (1.2 A, more for large structures) to keep the file near
  1 to 2 MB. `--surface-smooth 3` divides the Gaussians' sharpness by 3, so
  that each atom reaches farther and they melt into fewer, rounder lobes,
  a glass drop with `--see-through` and `--glass-rim`, and the surface
  swells a little (the picture is fitted to it). It does not make one bead
  of a protein: the density grows with the number of atoms near, so the
  large knobs stay, and the small inhibitor 5pti is about eight lumps at
  3 and five or six at 6, the most it takes. `--surface-smooth 0.5`
  follows the atoms more closely; from 0.5 to 6, and 1 (the default) is
  the surface above. At 6 the surface of pepsin (4pep, 326 residues) takes
  no longer or more memory than at 1 (0.3 s, 230 MB at 800 by 600).
  A lone atom stays a sphere of its radius at any setting.
  The picture and `--trim` are fitted to the surface as it swells, so that
  none of it is cut at any smoothness, glass (`--see-through`) included:
  a wide face of packed atoms swells farther than the atoms at its edge,
  as their Gaussians add up, and the coarser grid of a large assembly
  (each atom's Gaussian then as wide as one and a half of its spacings)
  farther still. The room left is how far a half-space of atoms at a
  protein's packing (one heavy atom to 17 cubic Angstroms) reaches at that
  smoothness and spacing, and never less than before (2.6 A, and half an
  Angstrom more for each step past 1): the capsid `1sva --assembly 1` at
  6 swells about 18 A past its atoms and is given 20, while a small
  protein, which is round rather than flat, has a little more margin at 6
  than it needs.

`--chain-style A=surface,C=hidden` draws single chains in a style of their
own, or leaves them out; the rest keep `--style`. Several chains share one
style as `E,H=surface` or `E+H=surface`: an id with no `=` after it takes
the style of the next pair, so `E,H=surface,A=hidden` is E and H as a
surface and A hidden. `--chain-color`, `--ligand-color` and
`--element-color` read their lists the same way (`A,B=#d04a4a`,
`HEM+BCL=#ff3030`). Ligands are drawn as
before. A hidden chain takes the ligands deposited with it along: those
that share its `auth_asym_id`, such as the haem of a haemoglobin chain.
A ligand goes by the chain it was deposited with, so `'*=hidden,A=cartoon'`
keeps the ligands of chain A although each has a `label_asym_id` of its
own; naming that id (`C=hidden`) speaks for the ligand alone, and `*`
only for ligands deposited with no chain.
`A=ligands-only` hides the chain and leaves those ligands, and the id `*`
stands for every chain that is not named: `--chain-style '*=ligands-only'`
draws the ligands alone.

So a chain's own ligands go with it, by one rule whatever `--ligands`
says: a hidden chain hides them (unless it is `ligands-only`), and a chain
that is drawn draws them, in the style `--ligands` gives (ball and stick
by default) whatever the chain's own style, so that a ligand inside a
chain drawn as a surface pokes through it where it reaches the surface.
`--ligands` chooses how the ligands are drawn, not which: `--ligands
sticks` does not bring back those of a hidden chain. Of `--assembly 1
--chain-style '*=hidden,A#2=surface'` the ligands of the second copy of A
are drawn and those of every other copy are not; `--ligands none`, or
`--hide-ligands ANP`, leaves out the second copy's too, and `--chain-style
'*=ligands-only,A#2=surface'` keeps every copy's.

`--style-where '<selection>=<style>'` draws the residues a selection names
(see Selections) in a style of their own, or not at all with `hidden`,
whatever their chain is drawn in. The style is after the last `=`, so
`b>=70=surface` is the selection `b>=70`. It may be given several times, a
later one over an earlier one, and it is over `--chain-style`. With the
AlphaFold model of a protein,
`--style backbone --backbone-scale 0.35 --style-where 'b>=70=surface'` draws
the confident core as a surface and the disordered tails as thread;
`--style cartoon --style-where '/A:40-60=sticks'` draws one stretch atom by
atom, and `--style surface --style-where ':100-140=hidden'` cuts one out of
the surface. `--style hidden` draws no chain at all but what the other
two name, and the ligands: `--style hidden --style-where
':94,96,119=sticks'` is those three residues as sticks with the ligands
beside them, and the picture is fitted to them. It is short for
`--chain-style '*=ligands-only'`, so a chain that `--chain-style` names
keeps its style (`--style hidden --chain-style A=cartoon` is chain A
alone), and `--ligands none` leaves the residues alone. A selection names whole residues: a residue with any atom
selected is drawn in the style, and only polymer residues take it (ligands
go with `--style`, `--hide-ligands` and `--chain-style` as before). A chain
is drawn as runs of residues of one style, each in that style as a chain of
its own, but in the chain's colours: `--color chain`, a rainbow along the
whole chain, `--chain-color`, `--paint` and the B-factor colours are the
chain's, and so is its secondary structure, which is found for the whole
chain. A run along the trace (cartoon, backbone, putty) is carried on to the
trace atom of the next residue where the chain goes on in another style, and
to that of the one before where that is not drawn along the trace, so that
a thread meets the surface, the sticks or the cartoon it runs into with no
gap; where two runs along the trace meet, the first is carried on and the
second goes on from its end without an end of its own. The runs of a
chain's residues drawn as a surface are one surface. A hidden residue is
not drawn, not fitted to (`--upright`, `--lengthwise` and the frame are
those of what is drawn) and not written by `--where`. Under
`--see-through` the residues drawn as a surface are the glass, and drawn
under it as `--within` asks, as a chain's are.

`--ligand-scale 2.5` draws the ligands' sticks and spheres two and a half
times as thick, and `--ligand-scale 0.4` thinner, from 0.2 to 5: a lone
ion becomes a bold dot or a small star. Every style draws it, SVG too, and
a picture is fitted to the larger spheres (`--keep-frame` aside, which
keeps the frame of the usual ones). A double bond keeps its spacing, so its
two sticks merge when they are made thick, and the side chains drawn with
the ligands (`--pocket`, `--sticks`, links) keep their own sticks.
`--ligands auto` draws ball and stick, `--ligands sticks` sticks alone:
each atom is a joint as thick as a single bond's stick, not a ball, so
that `--ligands sticks --ligand-scale 2.2` is a thick stick rather than a
chain of large balls. A lone ion is a sphere either way.

`--hide-ligands OLA,PEG,SO4` leaves out every ligand with one of these
chemical component ids, whatever chain it is in: the lipids and additives
of a membrane protein in one option. Letter case does not matter, and the
picture is fitted to what is left (`--keep-frame` aside). It applies to
every style, to `--see-through` and to SVG. A link to a ligand that is
not drawn, whether `--hide-ligands` or a hidden chain leaves it out, is
not drawn either, nor the side chain it would bring: `4v4m --style cartoon
--hide-ligands CA` has no stubs where the calcium ions were bound. Nor
does a hidden ligand bring the side chains around it with `--pocket`, and
nor does a water (`--waters`), which is no ligand to line a pocket. The
viewer does not have the option.

`--waters` keeps the water of a crystal structure (`HOH`, `DOD`), which is
otherwise not read, and draws each oxygen as a small ball (0.55 A, an ion
is 1.25) in the colour of oxygen, in every style, so that `--element-color
'O=#40c0ff'` recolours the waters of a space-filling picture as well as of
a cartoon (in `atoms` the other ligands are a colour of their own, but for
an element `--element-color` names). A water is a ligand of one atom: it
follows `--ligands` and `--ligand-scale` (or `--water-scale`, from 0.2
to 5, where it is given: `--ligand-scale 2 --water-scale 0.5` draws bold
ions among fine beads of water, as `--style atoms --water-scale 0.5`
shrinks the waters' spheres alone), `--hide-ligands HOH` leaves it
out again, `--ligands-over` lifts it over a see-through surface with the
other ligands, and a selection names it as `:HOH` (or `ion`), so that
`--over ':HOH & within 4 of /A'` lifts only the waters near chain A. The
view is chosen without it, so that `--waters` does not turn the picture,
but the picture is fitted to it. With `--keep-frame` it is not: the kept
frame is that of the entry without its waters, so that `--waters`,
`--waters-within` at any distance and no waters at all put every atom at
the same pixel (a water of the bulk far from the protein may then lie
past the picture's edge). `3zoj --waters --style surface
--see-through 0.3 --ligands-over` shows the line of waters in the pore of
an aquaporin. Off by default.

`--waters-within 3.5` keeps only the waters 3.5 A or nearer to an atom of
the polymer (of any chain, drawn or hidden), and implies `--waters`: those
buried in the protein and its first shell, without the bulk of the
crystal's solvent, which hides the surface it lies on. 3.5 A is about a
hydrogen bond's reach; 2.5 keeps fewer, 5 the second shell too. The other
ligands do not count, so a water bound only to a haem is left out. A
water's link to what is left out is left out with it.

`--waters-where <selection>` keeps only the waters a selection selects,
in the language of Selections, and implies `--waters`:
`--waters-where 'within 6 of :HEM'` keeps the waters around the haems,
which `--waters-within` cannot, and `--waters-where '/A:2001-2010'` ten
waters by number. The selection is made among all the atoms, the waters
included, so `within` reaches from the waters as from anything else; it
leaves the other atoms as they are. With `--waters-within` too, a water
is kept only where both keep it. A selection that selects no water is
warned of where it selects nothing at all. It applies to the PNG and SVG
pictures and to the viewer, where it is Waters where under Structure (or
the typed command `waterswhere 'within 5 of :HEM'`), read with the file.

`--waters-buried` keeps only the buried waters, and implies `--waters`.
A water is buried when no solvent molecule can touch its oxygen past the
other atoms: its solvent-accessible surface is zero. That is found as
Shrake and Rupley found it. 10,000 points are laid on a sphere round the
oxygen, on a golden-angle spiral that is the same every time. The
sphere's radius is the oxygen's (1.52 A) plus a 1.4 A probe. Each other
atom's sphere is grown by the probe too, and a point inside one is
covered; the water is buried when every point is covered. The radii are
Bondi's: carbon 1.70, nitrogen 1.55, oxygen 1.52 and every other element
1.80 A, metals and sulphur included. Hydrogens are not read, so they do
not count.

The atoms that cover a water are all the atoms that are not water, as
the entry is read: polymer and ligand alike, in the first model and at
the alternate location drawn, and with `--assembly` every copy, so that
a water between two copies is buried by both. Chains and ligands left
out of the picture by `--chain-style` or `--hide-ligands` still count,
since being drawn does not move them. The other waters do not count: a
water in a cavity full of water is buried when the cavity is closed,
and a cage of waters alone buries nothing. Neither does the crystal's
lattice, so a water between symmetry mates is not buried unless
`--assembly` builds them.

Near zero the count depends on the number of points. A water whose
open surface is smaller than one point's share (about 0.01 A² at 10,000)
counts as buried, and a few waters are open by a few hundredths of an A²
only. With 400 points, 1gqv, 1g6x, 6jgi, 3m5q and 4awt have 1, 2, 13,
23 and 30 buried waters. With 10,000 they have 0, 1, 10, 22 and 29,
which are also the counts at more points still. A point found open ends
the search for that water, so the cost falls on the buried waters and is
small: a few milliseconds for those entries.

With `--waters-within` and `--waters-where`, a water is kept only when
each of them keeps it, and `--list` gives the number kept on its
`waters` line, as it does for those two. In the viewer it is Buried
waters only under Structure, or the typed command `watersburied on`.

In a selection the waters are `:HOH`, and ions are their own word:
`ligand` names the hetero groups of several atoms, `ion` those of one, and
a water is one of those. So `--where-centroid ligand` leaves out the ions
and the waters; `--where-centroid 'ion | ligand'` gives them all, and
`--where-centroid 'ligand | (ion & ~:HOH)'` all but the waters.

`--see-through 0.35` draws the surface that opaque over the rest of the
picture, so that a ligand it buries shows through it. It applies to the
chains whose style is `surface`, the picture's or a chain's own, and
`--within cartoon` draws those chains in another style under their
surface as well. The surface is laid over the rest as a sheet of glass:
what stands in front of it is behind the glass too. PNG only.

`--solid A,B` keeps the surface of those chains opaque: they are drawn
with the rest, under the glass of the other surface chains, so that an
inner shell sits solid inside an outer one of glass. The ids are of the
kind `--chain-style` takes, and a chain that is not drawn as a surface is
drawn as it would be anyway. In the `sticker` look the white border
follows the glass alone, not the solid chains, and it is opaque white
where nothing is under it, over a `--background` as well as without one.

The glass takes the colours of its chains and dims what is under it.
`--glass '#ffffff'` gives it one colour of its own, so that the chains
under it (`--within`) keep theirs; the glass is then one body, with no ink
where two of its chains meet (in `silhouette`, one shape), and `--ligands-over` draws the ligands
once more over the glass, in their own colours undimmed. They are drawn
as the look draws any ligand that nothing covers, with the depth fade
(`--fog`) of the picture as a whole, so that one at the back is no paler
over the glass than beside it. The pale looks stay pale there too:
`sketch` and `hatch` keep a fifth of the colour (`--saturation 3` keeps
more), and `neon` draws every body as a glowing rim on a dark face.

The glass is shaded as a solid surface would be, by light, contact
shadows and the depth fade, which over a dark `--background` makes it
murky. `--glass-shade 0` leaves all of that out: the glass is its colour
alone, an even veil with its outline, so that white glass over
`--background '#0a0a14'` is one clean grey at `--see-through 0.5`;
`--glass-shade 0.5` keeps half the shading, and 1 (the default) all of
it.

Glass on a dark ground reads as glass where it is clear face-on and bright
where it turns away from the viewer, as a drop of water or a bubble is.
`--glass-rim 1` does that: the glass's opacity at each pixel runs from
`--see-through` face-on (lowered as the rim grows, so that the middle
clears) up to opaque where the surface is edge-on, at its silhouette and
in its creases, following the cube of 1 - n.v. 0 (the default) is
`--see-through` everywhere, and 0.5 keeps more of the veil. The two
compose: `--see-through` sets the veil, the rim adds the edge. A full rim
clears the face to 0.15 of `--see-through` up to 0.25, and by less above,
down to nothing for opaque glass: face-on, 0.25 is 0.04 at rim 1, 0.5 is
0.22 and 0.8 is 0.62, so denser glass stays denser.
`--glass-ink '#ffffff'` draws the glass's outline in that colour, untinted,
so that the rim's line is light on a dark ground. On `#06080e`,

```sh
zdepict 1flv.cif --style surface --see-through 0.25 --glass '#dfeaf4' \
  --glass-shade 0 --glass-rim 1 --glass-ink '#ffffff' --within cartoon \
  --ligands-over --background '#06080e' -o drop.png
```

is a clear drop with a white rim; amber glass (`--glass '#f0a030'
--glass-ink '#ffe0a0'`) glows at its edges. On a light ground the same
settings with `--glass '#9cc4e4'` and the default ink give frosted glass.
With `--glass-shade 1` the rim keeps the light's shading as well.

The glass is laid over the background as over anything else, in every
look: where nothing is under it, its colour is mixed with the
background's by `--see-through`. Blue glass (`--glass '#3aa0e0'`) at
`--see-through 0.25` on a strong yellow `--background '#ffd84a'` is then
three parts yellow and reads as a faint olive, and with `--glass-rim 1
--glass-rim-color '#ffffff'` the face clears to a twenty-fifth of the
blue and the edge turns white, so that no blue is left to see. For
coloured glass on a coloured ground, raise `--see-through` (at 0.6 blue
on yellow is a clear olive green), keep `--glass-rim` at 0.5 or less, or leave out
`--glass-rim-color` so that the edge keeps the glass's colour.

`--glass-rim-color '#ffffff'` is the colour the glass turns to at its
edge, in place of its own: coloured glass with a white or lit rim, such as
`--glass '#e01830' --glass-rim 1 --glass-shade 0 --glass-rim-color
'#ffffff'` on black, red glass with a white edge. The colour rises closer
to the silhouette than the rim's opacity does (with the square of how far
the glass turns away), so the turning faces keep the glass's colour; it
lies on the glass itself, not on its outline, which `--glass-ink` sets.
Coloured glass on black is not darkened by the rim: where it turns
edge-on it is its full colour, and face-on it is as clear as the rim
makes it, so that red glass at `--see-through 0.25 --glass-rim 1` is a
dark red face with a bright red edge; a higher `--see-through` keeps more
of the red face-on.

`--over <selection>` lifts residues over the glass in the same way, in the
selection language of `--sticks` and `--paint`: `--over ':CRO'` draws the
chromophore of a fluorescent protein, which is part of its chain, as
sticks on top of the glass and of whatever else is drawn, by element with
carbon in the colour of its residue. The residues are drawn as sticks
whether or not they are drawn under the glass (as a side chain of
`--sticks`, or not at all), and a ligand they name in the style of the
ligands. With `--ligands-over` both are lifted, as one layer: the lifted
residues and the ligands are sorted by depth together, so that a side
chain behind a ligand stays behind it. `--over-color '#e0309a'`
draws all of what `--over` lifts in that one colour, every element alike,
but where `--paint` names it, which wins. `--over-scale 2` makes those
sticks twice as thick, from 0.2 to 5; `--ligand-scale` does not apply to
them, even to a ligand that `--over` names, so the ligands and the lifted
residues are sized apart.

`--list` writes what the entry holds, one line for each chain and each
ligand, with the ids these options take, and draws nothing:

```text
entry	1HSG	CRYSTAL STRUCTURE AT 1.9 ANGSTROMS RESOLUTION OF HUMAN IMMUNODEFICIENCY VIRUS (HIV) II PROTEASE COMPLEXED WITH L-735,524, AN ORALLY BIOAVAILABLE INHIBITOR OF THE HIV PROTEASES
chain	A	auth A	protein	99 residues
chain	B	auth B	protein	99 residues
ligand	MK1	chain C	auth B	45 atoms	N-[2(R)-HYDROXY-1(S)-INDANYL]-5-[(2(S)-TERTIARY BUTYLAMINOCARBONYL)-4(3-PYRIDYLMETHYL)PIPERAZINO]-4(S)-HYDROXY-2(R)-PHENYLMETHYLPENTANAMIDE
waters	127
assembly	1	1 copy
```

The fields are separated by tabs. The `entry` line is the first, with
`_entry.id` and `_struct.title`, and the last field of a `ligand` line is
the component's name (`_chem_comp.name`); both are there only where the
file gives them, which an mmCIF or BinaryCIF entry does and a PDB file is
not read for. The `waters` line counts the waters (`HOH`, `DOD`) that
`--waters` would draw, with or without that option, and is left out where
there are none. An `assembly` line names a biological assembly by the id
`--assembly` takes and counts its copies: how many times an operator is
applied to the deposited chains to make it, so 60 for a whole icosahedral
capsid and 1 for the deposited coordinates or a part of them. (The
operators of every `pdbx_struct_assembly_gen` row of the assembly are
counted, rows with the same expression once; it is not a count of chains.)

Alternate locations are listed too. A `chain` line of a chain with
residues at alternate locations ends with their letters, each with the
mean occupancy of its atoms where the file gives occupancies, and the
count of those residues; a `ligand` line, of a ligand with alternates,
ends with its letters so (after its name, which is then written even
where it is empty). A ligand at one letter alone that is not drawn at the
letter `--altloc` asks for has a line of its own, at the end of the
ligands, one for each residue, saying so, and the `waters` line counts
the waters left out so:

```text
$ zdepict 3nir.cif.gz --list --altloc C
chain	A	auth A	protein	46 residues	altlocs A 0.65,B 0.32,C 0.28 in 17 residues
ligand	EOH	chain C	auth A	3 atoms	ETHANOL	altlocs A 0.50,B 0.50
ligand	SO4	chain F	auth A	5 atoms	SULFATE ION	only at altloc B 0.40
waters	89	9 more only at another altloc
```

(The `SO4` line is an example of its kind; 3nir has none.) The letters
are those of the file in the asymmetric unit, as it was read, whatever
`--assembly` makes of it.

With `--assembly` the copies of a chain share its id, and `A` names every
copy of A. `A#2` names the second copy alone, counted from 1 in the order
the assembly's operators make the copies (the seventh field of `--where`),
in `--chain-color`, `--chain-style` and `--solid`; a chain id holds no
`#`, so the two cannot be confused, and `A#2` is over `A`, which is over
`*`. `--list --assembly 1` names each copy so, chains and ligands:

```text
chain	A#1	auth A#1	protein	74 residues
...
chain	A#2	auth A#2	protein	74 residues
ligand	EFO	chain K#2	auth B#2	56 atoms	Oligomycin A
```

So `5bps --assembly 1 --along 10 --chain-color
'*=#c8c8c8,A#1,C#1,E#1,B#2,D#2=#d04a4a'` stripes the ring of ten whose
deposited half is five chains. Without `--assembly`, or of an assembly of
one copy, `A#1` is chain A.

`--ring-colors '#d04a4a,#c8c8c8'` does that without naming the chains: the
polymer chains, of every copy, take the colours of the list in turn by the
centre of their trace round the middle of the picture, the list over
again past its end. The order is that of the finished picture, after
`--rotate`: the first colour goes to the chain nearest twelve o'clock,
whether just left or just right of it, and the rest follow clockwise.
With `--along` or `--upright-axis` the chains are ranked round that axis
in three dimensions instead, by the angle about it of the centre of their
trace, which a side view cannot show: seen down the axis, clockwise from
twelve o'clock. Down `--along` (the axis toward the reader) twelve o'clock
is up the finished picture, as above. Along `--upright-axis` the ring is
seen from its upper end, and twelve o'clock is toward the reader: the
first colour goes to the chain nearest the reader, and the rest follow
clockwise as seen from above, which in the picture is first to the left.
Where `--rotate` turns the axis to lie nearly along the direction twelve
o'clock would take, the other stands in. With both options the axis of
`--along` is the one. A chain named in
`--chain-color` keeps its own colour; its `*` is under the ring's. A ring whose subunit is two chains alternates within
the subunit too; name those chains with `--chain-color` instead.

`--copy-colors '#d04a4a,#4a7cd0,#c8c8c8'` colours the chains of an
assembly by the copy they belong to, the first colour for copy 1, the
second for copy 2 (the numbers `--list` gives, `A#2`), the list over
again past its end: each copy of the asymmetric unit in one colour. A
chain named in `--chain-color`, or ranked by `--ring-colors`, keeps that
colour; the `*` of `--chain-color` is under it.

A picture is fitted to what it draws, so hiding a chain moves and enlarges
the rest. `--keep-frame` fits it to the whole entry whatever is hidden:
pictures of different parts then lie exactly over one another, which is
what laying one over another in an image editor needs. The frame is that
of the entry's surface, and leaves the same room in every look, with a
shadow or without, so that two shots with the same view options put every
atom at the same pixel whatever their styles and looks. That room is the
widest any look takes (the sticker's border on top of the shadow's, 3.6%
of the width a side, with the outline left to the margin), so a shot of
the whole entry with `--keep-frame` is a few per cent smaller than the
same shot without it, which leaves the room of its own look alone (2% a
side and the outline's width): of `1d2n --assembly 1 --along 6 --style
surface --width 1200`, 8.33 pixels per Angstrom in place of 8.61, as `-v`
says. That is the price of the frame being the same in every look, not a
change of what it is fitted to.

Both options name a chain by its `label_asym_id`, the id the file keeps for
itself. `--chain-ids auth` makes them take `auth_asym_id`, the id the
authors gave and papers use (`H` and `L` of an antibody). In an mmCIF file
the two often differ, and one author id covers every label chain that
carries it. A PDB file has one id, which is both.
- `auto`: cartoon, or atoms above 3500 residues, where a cartoon stops being
  readable. The SVG writer uses one disc per residue above 6000 residues.

`--pocket 4` adds the side chains of the residues within 4 A of a ligand
to a cartoon (or a tube or putty), as sticks that end on the ribbon: carbon
in the colour of its residue, the other atoms by element. A residue counts
when any of its atoms is that near any hetero atom, ions and additives such
as sulfate included; an amino acid is drawn from `CB` on, so a glycine
shows nothing, and a nucleotide whole. It needs `--ligands` other than
`spheres` and `none`. The side chains a link shows (a disulfide's
cysteines, a glycosylated asparagine) are coloured the same way.

`--ss` says where helices and strands come from. `auto`, the default, is
what the cartoon bullet above describes: the file's records
(`struct_conf`, `struct_sheet_range` of mmCIF and BinaryCIF, `HELIX` and
`SHEET` of a PDB file), and the geometry of the trace atoms for the
protein chains they leave out, or for the whole entry where it records
helices and no strand and geometry finds strands. `file` takes the records
and nothing else: a chain they leave out, and every chain of a file that
records none (a `.gro` file, a model written without them), is coil.
`compute` ignores the records and assigns every protein chain from
geometry, as `--reassign-ss` always did (that option stays, as another
name for it). The assignment from geometry is that of TM-align on CA
atoms alone (`src/secondary.zig`): cruder than DSSP, as it sees no
hydrogen bonds. Whatever shows secondary structure follows it: the
cartoon, `--helix cylinder`, `--color ss`, the PNG, the SVG and the
viewer's two pictures, a movie, and the H, E or - that `--where-b` writes.
`-v` says which it was: "recorded", "assigned", or "none (the file records
none)". In crambin (1crn) the file has two short strands that `compute`
does not find, and in haemoglobin (4hhb) `compute` breaks the recorded
helices in more places:

```text
$ zdepict 1crn.cif.gz --ss file --where-b /A -o 1crn.png | cut -f8 | tr -d '\n'
EEEE--HHHHHHHHHHHHH---HHHHHHHH-EEEE-----------
$ zdepict 1crn.cif.gz --ss compute --where-b /A -o 1crn.png | cut -f8 | tr -d '\n'
-------HHHHHHHHHHHH----HHHHHH-----------------
```

The viewer has it as Secondary under Structure (or the typed command
`ss compute`), read with the file.

## Selections

`--sticks <selection>` draws the side chains of the residues it names, as
`--pocket` does for those around the ligands, and `--paint
<selection>=<hex>` colours what it names over any colouring (in a cartoon the
ribbon, on a surface the patch, of sticks the carbon atoms). `--paint` may
be given several times; a later one is over an earlier one. Where a style
draws atoms one by one (sticks, balls, the spheres of `atoms`, the ball
and stick of the ligands, the side chains of `--sticks` and `--pocket`)
the paint is on the atoms the selection names alone: `4hil --paint
'@CBB|@CBC|@CAB|@CAC=#ff00ff'` colours the vinyl carbons of each haem and
leaves the rest of it grey. A surface takes it the same way, patch by
patch nearest those atoms. A ribbon, a tube, putty and the spheres of
`residues` have one colour a residue, so there the paint colours the whole
residue of any atom it names, as `/A:30-40@CA` colours the ribbon of
residues 30 to 40.

A selection with an atom or element term (`@NE2`, `@O*`, `element N`)
paints exactly those atoms, whatever their element: `--paint
':HEM@N*=#ff00ff'` colours the four nitrogens of each haem, and
`--paint '/A:87@NE2=#00ff00'` the one nitrogen of a histidine. A
selection of whole residues alone (`:HEM`, `/A:87`, `ligand`) paints
their carbon atoms, and the other
atoms of painted sticks keep the colours of their elements, but where
`--element-color` names their element (or `*`) the paint is over it:
`--element-color '*=#1d1d1d' --paint ':RWF=#d12a1f'` draws warfarin all
red among black ligands. A water is its oxygen alone, so `--paint
':HOH=#00ff00'` colours the whole of it, over the colour of oxygen and
over `--element-color 'O=...'`, in every style. Of two paints the later
is over the earlier here too: a paint of whole residues after one of
atoms gives those atoms back the colours of their elements.

```sh
zdepict 4hhb.cif --chain-ids auth \
  --sticks 'within 4.5 of /A:HEM & protein' \
  --paint '/A:58,87=#e0a020' --paint '/A:HEM=#30a060'
```

A selection is written much as in ChimeraX:

| | |
|---|---|
| `/A`, `/A,B` | chains, by the ids `--chain-ids` chooses: the file's own `label_asym_id` unless `--chain-ids auth` |
| `:10`, `:10-20`, `:10,15,20-30` | residues by number: the author's `auth_seq_id`, the one papers use, or `label_seq_id` where there is no other, whichever ids name the chains |
| `:HEM`, `:ALA,GLY` | residues by component id |
| `@CA`, `@N,CA,C` | atoms by name |
| `@O*`, `:?A?` | names with wildcards: `*` any letters, none included, `?` any one letter, in atom and residue names alike |
| `element O`, `elem FE,ZN` | atoms by element |
| `/A:10-20@CA` | the three together, each narrowing the one before |
| `all`, `protein`, `nucleic`, `polymer` | |
| `ligand`, `ion`, `hetero` | a hetero group of several atoms, of one atom, either |
| `within 4 of <selection>` | every residue with an atom 4 A or nearer to it, its own residues included |
| `b>=70`, `b<50` | atoms by B-factor (`B_iso_or_equiv`), also `b>`, `b<=`, `b=`; in an AlphaFold model it is the pLDDT |
| `~x`, `x & y`, `x \| y`, `( )` | not, and, or (also as words), binding in that order |

Water and hydrogen are not read and are never selected, but for the water
that `--waters` keeps, which is `:HOH`. In an mmCIF file a
ligand has a `label_asym_id` of its own, so `/A:HEM` finds the haem of
chain A only with `--chain-ids auth`. So `/A:30-280` is, by default, the
chain whose `label_asym_id` is A, residues 30 to 280 as the authors number
them: the chain id is the file's, the number the authors'. What is drawn
is always whole residues, whatever atoms the selection names; `--paint`
colours atoms where they are drawn one by one (above).

`b` compares each atom's own B-factor, the `B_iso_or_equiv` column. In a
predicted model, such as one from AlphaFold DB, that column holds the
pLDDT, 0 to 100, the same for every atom of a residue, so `b<50` is the
residues predicted with very low confidence and `b>=90` those with very
high: `--paint 'b<50=#ff00ff'` marks the first, and `--color plddt` draws
the four bands. In a crystal structure it is the atomic displacement,
where higher is more mobile. `--style-where 'b>=70=surface'` draws such a
selection in a style of its own.

A name with `*` or `?` in it is a pattern: `@O*` is every atom whose name
starts with O (`O`, `OG`, `OD1`, `O1A`), `@C?` the carbons of two-letter
names, `:H?M` every residue of a three-letter name starting with H and
ending with M. Letter case does not matter, and the name the file gives
is matched whole. `element O` (or `elem O`) names atoms by element rather
than by name, which a ligand whose oxygens are `O1`, `O2A` and `OXT`
needs: `:HEM & element FE` is the iron of each haem.

A selection that selects nothing is no error, but a picture that paints,
lifts or locates nothing is seldom what was meant: for each of `--paint`,
`--style-where`, `--over`, `--sticks` and the `--where` options whose
selection matches no atom of the entry, a line on standard error names it,
as `zdepict: 4hhb: warning: --paint '/Q' selects nothing`. The picture is
drawn all the same and the exit status is unchanged.

A word and an address are two selections and are joined with `&`:
`protein & @CA`, not `protein@CA`. A selection that runs them together is
refused, and the message gives the one meant:

```text
zdepict: invalid value for --where: protein@CA; a word and an address are joined with &, as 'protein & @CA'
```

## Colours

- `chain`, `entity`: one palette colour per chain, or per entity.
- `ss`: helix, strand and coil.
- `rainbow`: blue at the start of each chain to red at its end.
- `plddt`: AlphaFold's confidence bands, from the B-factor column.
- `element`: by element, carbon in the colour of its chain. It is what
  `sticks` and `balls` use by default, where every atom but carbon keeps
  its element's colour under any colouring; a cartoon has no atoms to
  colour and draws `chain`.
- `bfactor`: blue for low B-factors through white to red for high, by
  residue, over two standard deviations either side of the entry's mean.
- `hydrophobicity`: Kyte and Doolittle's hydropathy of each amino acid, blue
  (hydrophilic) through white to orange (hydrophobic).
- `residue`: a colour for each kind of amino acid and nucleotide.

A colour is written `#rgb` or `#rrggbb` (`#d04a4a`, `#fff`), in every
option that takes one; anything else, such as `#1bc50000` or `red`, is a
usage error (exit status 2) whose message names it:

```text
zdepict: invalid value for --chain-color: B=#1bc50000; '#1bc50000' is not a colour: give one as #rgb or #rrggbb, such as #d04a4a
```

`--palette colorblind` is Okabe and Ito's set. `--chain-color A=#d04a4a`
gives one chain a colour of its own, over any colouring, and the id `*`
stands for every chain not named, as in `--chain-style`: `--chain-color
'*=#c8c8c8,A=#d04a4a'` is chain A in red among grey ones.
`--ligand-carbon` colours the carbon atoms of the ligands.

`--ligand-color 'HEM=#ff3030,BCL=#30ff80'` draws every ligand with one of
these chemical component ids in that one colour, all its atoms, over
`--ligand-carbon` and the colours of elements (letter case does not
matter); `--paint` is over it still. It applies to every style and to SVG.

`--element-color` replaces the colours of elements wherever atoms are
coloured by element: ligands, sticks and balls, and small molecules.
`--element-color 'C=#f4c9a8,O=#ff7a90'` names two elements, and `*` names
every element that is not listed, so `--element-color '*=#ff5fa2'` draws a
small molecule in one colour. On a small molecule `--ligand-carbon` sets the
carbon colour, and `--style sticks` draws the bonds alone, without balls.

## Looks (PNG)

- `toon`: two-tone shading with ink outlines.
- `flat`: unshaded colour, outlines and contact shadows, in the manner of
  David Goodsell's illustrations.
- `soft`: smooth shading without hard ink. Use `--colors 0` with it; a
  palette bands the gradients.
- `sketch`: pale colour under a pencil-like outline.
- `comic`: saturated colour, heavy black ink, shade as a screen of dots.
- `hatch`: an engraving on cream paper, tone built from crossed lines.
- `blueprint`: white line on drafting blue, over a grid.
- `chalk`: coloured chalk on a blackboard.
- `neon`: glowing outlines on black. Use `--colors 0` for a smooth glow.
- `pixel`: pixel art, large square pixels and 28 colours.
- `sticker`: a die-cut sticker for slides and icons. Bright cel shading
  and bold ink inside a white border that follows the whole shape and
  fills the gaps inside it. A hole wider than about three times the
  border, such as the middle of a ring, is cut out instead, with the
  border along its rim. Without `--background` everything outside the
  border is transparent, so the picture drops onto any slide; a small
  `--width` and `--height` make an icon.
- `silhouette`: flat shapes. Every body (a chain of a surface, a stretch
  of chain in a cartoon, a ligand) is its plain colour with ink only
  around it, and `--color auto` is one colour a chain. It suits
  `--style surface` and `atoms` best.

  | ![sticker](gallery/look-sticker.png) | ![silhouette](gallery/svg-silhouette.svg) |
  |---|---|
  | `--look sticker` | `--look silhouette --style surface -o 4hhb.svg` |

A look is a preset, and five options adjust what it starts from:
`--outline` (the ink's width in pixels; each look has its own, 1.4 for
most, 2.1 for `comic`), `--detail` (how small a step in depth is inked),
`--ink-tint` (how much the ink takes the colour of what it outlines),
`--contrast` (how deep the shading by light is, for the looks that shade
that way: `toon`, `flat`, `soft`, `sketch`, `comic`, `neon`, `pixel`,
`sticker`) and `--gloss` (the highlight). `--fog`, `--occlusion` and
`--no-shadow` are the same for every look. So `--look toon --contrast 0
--gloss 0 --detail 2` is flat colour with many lines, and `--look soft
--gloss 2` is shiny.

`--outline-color '#2040ff'` gives the outline one colour of its own in
every look, untinted, in place of the look's own ink (dark for most,
light for `blueprint`, a lighter shade of each shape for `chalk` and
`neon`) and of `--ink-tint`. In `hatch` the lines take it as well unless
`--hatch-color` is given; under `--see-through`, `--glass-ink` is over it
for the glass. It applies to PNG.

`sticker` and `silhouette` are the two looks an SVG has as well:

- `--look sticker` puts the same white border, as one path, behind the
  usual SVG drawing, with a plain darker copy of it for a shadow
  (`--no-shadow` leaves that out).
- `--look silhouette` writes the shapes themselves: one smooth path per
  body, traced from the picture, in the mean of the body's colours. A
  surface of haemoglobin is six paths and under 50 kB; `--outline` sets the
  line's width.

`hatch`, `blueprint`, `chalk` and `neon` bring their own background;
`--saturation` sets how strong the colours are. `sketch`, `hatch` and
`chalk` are pale by design and keep more of the colour as it rises
(`--look hatch --saturation 3`); in the other looks it is the colours'
saturation, with 0 for grey. `--outline` is a width in pixels; with
`--scale-lines` it is the width in a picture 800 pixels wide and grows with
the picture, so that a large picture shown small has the lines of a small
one. The dots of `comic` go with the lines: their screen is 8.8 pixels a
cell in a picture 800 pixels wide and grows by the same factor. Without
`--scale-lines` the screen follows the width of the picture as it is
written (and is never finer than 4 pixels), so the two differ only where
that is not the `--width` asked for: with `--trim`, where the lines grow
with `--width` and the dots would otherwise stay those of the smaller
picture, and below 364 pixels. The lines of `hatch` go with them the same
way: 4.96 pixels apart in a picture 800 pixels wide, never closer than 3.5
without `--scale-lines`. Either way they follow the width, so that a large
engraving has as many lines across as a small one and looks coarse at
full size: `--hatch-lines 0.5` sets them half as far apart (twice as fine),
`--hatch-lines 2` twice as far, from 0.2 to 5, as `--dots` sizes the
dots of `comic`. `--width 3200 --hatch-lines 0.25` keeps the 5-pixel lines
of an 800-pixel picture. The spacing belongs to the picture, not to the
molecule: `--scale` (or `--zoom`) brings the molecule nearer and leaves the
lines as they are, as an engraver's tool does not change with the subject,
so a close view of a few residues is shaded as finely as a whole
assembly. To tie the lines to the molecule, divide `--hatch-lines` by the
zoom.

The lines of `hatch` lay the shade as an engraver does: in the light there
are none, and as the surface turns away from the light lines in one
direction appear, thin, and swell; deeper in, a second direction crosses
them, and in the deepest shade a third. The third set runs between the
first two, at 45 degrees to each (level, with the first two at the
usual angles): crossing their diamonds corner to corner it cuts each
into two triangles, the engraver's third pass, which darkens the deepest
shade by another step without turning the lattice into a square grid.
Past a shade of 0.9 all three swell on until they close up, and the
lines, which lay 85% of the ink elsewhere, lay all of it there: the
deepest shade (a contact shadow, or a raised `--contrast`) is solid ink.
Because the lines swell rather
than switch on, tone changes smoothly at any spacing, fine
(`--hatch-lines 0.4`) or coarse. `--contrast` scales that shade: `--contrast
0.5` keeps the lines thin and leaves out the third direction, and
`--contrast 0` draws none. Their colour is that of the ink, which takes the
colour of what it lies on as `--ink-tint` says (`--ink-tint 0` for plain
dark ink); `--hatch-color` gives them one of their own, such as
`--hatch-color '#2f4f8f'` for blue ink, and the outlines take it too, as
one pen draws both (`--outline-color` still gives the outlines a colour
of their own). The shapes are printed on the paper, the background, which their
own colour tints a fifth of the way; `--hatch-paper '#ffffff'` prints
them on white over a background of another colour, such as
`--background '#e8dcc0'` or `none`. On a ribbon narrower than a few
lines the crossing directions still meet as a lattice of diamonds; a
coarser `--hatch-lines` or a lower `--contrast` thins it there.

`--hatch-angle 30` turns the three sets together: the first runs at 30
degrees, anticlockwise from level, the second crosses it at 120 and the
third runs at -15 (45 degrees below the first); the default, 45, gives
the first rising to the right, the second falling, and the third level.
Given by chain, `--hatch-angle 'A=30,B=120'` hatches each chain at its
own angle, so that chains of one colour still tell apart where they
touch; the chains are named as `--chain-color` names them (`A,B=30` or
`A+B=30` for several, `A#2=120` for one copy of an assembly, `*=0` for
every chain not named), and a chain not named keeps the plain angle,
which can be given too, as another `--hatch-angle 60`. A surface is
hatched by the chain under each point of it (all at the plain angle with
`--one-surface`), a ligand by the chain it is filed under, and the
`--compound` drawings at the plain angle. At most 127 chains can be
named.
`--hatch-invert` lays the lines by the light instead of the shade, as
scraperboard does: none where the surface faces from the light, and
more, crossing, where it faces into it, and fewer into the distance,
which fades into the paper as before. It is made for light lines on dark
paper, such as `--hatch-invert --background '#1d1b1a' --hatch-color
'#f2ead8'`; with the usual dark ink on cream it reads as a negative.
`--contrast` scales it the same way, but the light lines never close up:
however high it is, they stop at the width they have at a shade of 0.9,
three crossing sets with the paper showing between them, so that the most
brightly lit faces are a fine lattice and not solid blobs of light. The
outline around the shapes keeps the light ink; a crease within a broad
shape, a cartoon, a tube or a surface (and the spheres of `--style atoms`
or `--ligands spheres`), where one fold lies over another, is cut in the
paper's colour instead, as a groove in the board, so that it shows as a
dark line across the light lines rather than a thin light crack. Balls
and sticks are too thin for grooves: cut between every ball and its
sticks they would leave a ligand or a side chain a dark smudge, so their
creases keep the light ink, and so does the outline of a ball or stick
where it lies in front of a broad shape.

`chalk` and `neon` leave much of their dark ground showing through the
shapes. `--fill 2` lays the chalk on twice as heavily and makes the neon's
faces twice as bright; `--fill 0.5` thins them. In `comic`, the dark of the
dots is what `--contrast` sets: `--contrast 0.4` keeps the colours close
to flat, and the dots are black from about 2.5. Above 2 they spread as
well, the tone multiplied by half the contrast, so that 3 and 4 lay more
of the screen than 2 (4 twice the tone of 2) and the whole range from 0
to 4 tells. In the looks shaded in tones (`toon`, `sticker`, `pixel`)
the darkest tone is black from about 3, and higher values darken the
middle tones further. Their size is `--dots`: `--dots 2.5` makes the screen's cell, and
each dot in it, two and a half times as large, from 0.2 to 5, whatever the
contrast; 1 (the default) is the screen described above.

The screen is an amplitude-modulated halftone, as a printed one is: the
cells are fixed and the share of each cell that is inked follows the
tone. The tone is clear where the light falls face-on and rises evenly as
the surface turns from it, to solid where the light grazes past the far
side; a crease or contact shadow (`--occlusion`) adds to it rather than
being inked apart. Each dot is a disc about its cell's centre, as large as
the tone at that centre says (the disc's share of its cell is the tone).
It starts small, touches the dots beside it at a tone of about 0.79, and
stays round as it grows past its cell, so that where dots run together
their edge is scalloped, a row of arcs, and the paper left between four
of them is a small pointed hole that closes at full tone. A larger dot
reaches into the cells beside it over a smaller one, as on a printed
sheet. The tone is taken from the shade blurred over
about a cell (a Gaussian of half a cell's standard deviation, within what
is drawn), so that the dots grade smoothly across a face and a bump or a
thin tube smaller than a cell makes no spot of its own. Under the dots,
the faces turned from the light are a shade darker, a flat second tone
that keeps the form of what is smaller than a cell, and contact shadows
darken the colour half as much as in `toon`. `--dots-color '#d0306f'`
prints the dots in a colour of their own over the flat colours instead of
a darker shade of each, and `--contrast` then sets how far they spread:
the tone is multiplied by it, so `--contrast 0.3` leaves small dots in the
deepest shade and `--contrast 3` covers most of the picture.
`--dots-angle 15` turns the screen's rows from the usual 45 degrees, as
printers turned each colour's screen.

`--dots-pure` prints `comic` in two tones, as a line block does: each
shape is its flat colour, exactly the colour given (`--chain-color
'*=#ff3fa4'` fills `#ff3fa4`: the boost of saturation the look gives its
colours otherwise is left out), and every dot is solid ink, exactly the
ink's colour (`#121216`, or `--outline-color`, or `--dots-color`), with
no second tone under the dots, no gloss, no depth fade and no contact
shadow on the colour; the contact shade is in the dots alone. With
`--dots-color` the outlines take that colour too, so that a red stamp is
red throughout; `--outline-color` gives them another. `--contrast` then sets
how far the dots spread, as with `--dots-color`. Only the antialiased
edges of dots and shapes mix the two.

`--background` replaces it, and `--background none` leaves it out, for
laying the picture on a backdrop of your own. The glow of `neon` is then
translucent light, made for a dark one.

## View

The view is chosen from the shape: the structure is laid with its longest
extent across the picture and its thinnest toward the reader. `--rotate
x,y,z` turns that view by degrees about the picture's axes `--zoom`
enlarges it about the centre and `--pan x,y` moves it by parts of the
picture's width and height. The viewer's Save panel writes all three for
the view that is on show. `--pan` is in parts of the picture as it is
written, after the zoom: `--pan 0.1,0` moves what is drawn a tenth of the
picture's width at any zoom, which at `--zoom 4` is a fortieth of the
unzoomed molecule.

`--center-on ':VIA'` puts the centre of the atoms a selection names, the
mean of their positions, at the middle of the picture, at whatever
`--zoom`, in place of the middle of the structure: a close-up of a ligand
is `--zoom 3 --center-on ':VIA'` without working out a pan. `--pan` then
moves it from there. A selection that selects nothing is warned of and
leaves the picture as it was. It applies to PNG (and `--where`), not to
SVG. The viewer has it as Centre on under Structure (or the typed command
`centeron :VIA`), in the still picture and the moving one, which turns
about that centre.

`--mirror` flips the finished view left for right, as a looking glass
would. The picture it makes is not the molecule: a mirror image has the
wrong handedness, so its helices turn left-handed and its amino acids
are D, and no turn of the real molecule looks like it. It is for a pair
of pictures that face each other, or a page laid out the other way
round, not for showing the structure as it is. It applies after
`--rotate`, `--upright`, `--along` and the rest of the view, and before
`--zoom` and `--pan`, so `--pan 0.1,0` still moves the picture to the
right; a movie is the mirror image of the same movie unflipped, so a
spin turns the other way. The light, the shadow, the hatch's lines and
the comic look's dots stay as they are in any picture (lit from the
upper left), so the picture is not the plain picture's pixels reversed.
Text is not reversed: `--where` and its kin give the places of atoms in
the mirrored picture, `-v` says it is a mirror image and gives the
places of what it reports there too. `--mirror` applies to PNG, SVG and
the movies; the viewer has it as Mirror under Structure, and there a
drag turns the picture the way the mouse moves.

The view is chosen from the structure alone, never from the picture's
size: `--width` and `--height` set only the scale it is fitted at. So
4ake at `--width 900 --height 700` and at `--width 700 --height 900` is
turned alike, its longest spread across both pictures (the tall one has
room to spare above and below), and one `--rotate` means the same turn at
every size and in every format. `--upright` and `--along` do not look at
the size either. To fill a tall picture, ask for it with `--upright` (or
`--rotate 0,0,90`).

`--upright` stands the structure up, for a tower, an icicle, a pendant
or a filament hung on a page. The view still looks along the same line;
the picture is turned about it so that the smallest box around the
backbone and ligands, as the picture shows them, stands on its shorter
side: what is drawn is then at least as tall as it is wide, whatever the
automatic view laid across the picture (which goes by the spread of the
atoms, and can lay a nearly round molecule with its longer side up). The
smallest box, rather than the spread, also keeps a long straight part
upright where the rest of the molecule is narrow: a coiled coil stands
straight, though a molecule with a wide foot, such as `1grj`, still leans
a little. Of the two ends the thinner goes up and the bulk down, as a
tower stands on its base (the sign of the third moment of the backbone
and ligands along that axis). No one rule suits every shape: a Y such as
an antibody has its bulk in its arms and stands on them, and
`--upright-end thick` stands it on its stem, the bulk up (as
`--rotate 0,0,180` would; `--upright-end` implies `--upright`).
`--lengthwise` lays the same extent across the picture instead, for a
wide page or a filament run along a line, with the end `--upright-end`
names (the thinner by default) to the right; it implies `--upright`
too, and suits a wide picture. It is the same rule as `--upright`
turned a quarter: the box stands on its shorter side for one and lies
on it for the other. Both go by what is drawn: a chain hidden with
`--chain-style` (or a ligand left out) is no part of the box, so that
`1o6v --chain-style B=hidden --lengthwise` lays the arc of chain A
across the picture, 102 A wide of its longest extent of 109, where
with chain B counted it was left on a slant, 81 A wide. The box is the
smallest, not the widest: an L is laid along its longer arm, not along
the diagonal between its ends, which would leave both arms on a
slant. `--rotate` applies after both in any
case. With `--along` the view still looks down the axis and the
picture is turned about it in the same way. A tall picture suits it:
`--width 600 --height 900`.

`--along 5` looks straight down a five-fold symmetry axis, in place of
the automatic view: `--assembly 1 --along 5` puts the pentamer of a
virus capsid at the centre of the picture, `--along 3` and `--along 2`
its three-fold and two-fold axes. With `--assembly` the axis is first
looked for among the assembly's operators: two copies of the same chains
that differ by a turn of 360/n degrees give it, whether the operators
are listed in one `pdbx_struct_assembly_gen` row or one to a row, and
the first such pair in the file's order is taken where there are several
(a capsid has six five-fold axes, all alike). Failing that, and without
`--assembly`, it is looked for among the chains themselves: the first
chain of each entity is superposed on the others of that entity, by the
trace atoms of the residues numbered alike, and a superposition that
turns by 360/n degrees (within three) with little slide along its axis
gives it. So a ring whose copies were all deposited (`5a12 --along 5`)
is looked at down its axis with or without `--assembly`. Of the two ends
of the axis the view takes the one nearer the automatic view, and
`--rotate`, `--zoom` and `--pan` apply after it; so `--rotate 0,0,36`
turns the picture about the axis. A structure with no such axis is an
error (exit status 1), and the message lists the orders of the axes it
has, looked for in the same two ways. A ring of six built as two rings
of three, such as `2dga --assembly 1`, `4r2x` or `1dm5`, has a three-fold
axis and two-fold ones across it but no six-fold one:

```text
zdepict: 2dga.cif.gz: no 6-fold axis; found: 3-fold, 2-fold. A ring of 6 made as 2 rings of 3 has no 6-fold axis; if this is one, --along 3 looks down its axis
```

It applies to PNG, SVG and movies that turn the structure; the viewer
does not take it. A movie and `--format html` stop with the same message
when there is no such axis.

`--upright-axis 7` stands a seven-fold axis up the picture instead of
looking down it: a pore or a barrel seen from the side, its axis
vertical, as `3o44 --assembly 1 --upright-axis 7` or `3anz --assembly 1
--upright-axis 7` stands the heptamer. The axis is found as for
`--along`, with the same message where there is none. The view turns as
little as it can from the automatic one (after `--upright`, if given):
of the axis's two ends the one nearer the top goes up, so `--rotate
0,0,180` stands the picture on its other end and `--rotate 0,90,0` turns
it about the axis. With `--along`, which looks down one axis, it stands
another axis square to that one up the picture, turning the picture
about its centre only. Both of one order, such as `--along 7
--upright-axis 7`, ask one axis to point at the reader and to stand up
the picture at once: that is a usage error (exit status 2) naming both.
Of an entry that holds two rings, such as `3anz`
without `--assembly`, the axis is that of the first ring.

`--upright-end thin` or `thick` chooses the end of the axis that goes up,
as it does the end of the longest extent with `--upright`: the end where
the structure trails off, by the third moment of its atoms along the
axis, or its bulk. `1uun --assembly 1 --upright-axis 8 --upright-end
thin` stands the goblet of MspA on its cup with the stem up, and `thick`
the cup up, whichever way the automatic view had it. With
`--upright-axis`, `--upright-end` no longer implies `--upright`; given
with `--upright` too, it is the end `--upright` stands up, as before, and
the axis keeps the end nearer the top.

The viewer has both under Structure, as Upright axis and Upright end (or
the typed commands `uprightaxis 8` and `uprightend thick`), and they read
the file again as Along axis does. Where there is no axis of that order,
or it is the one Along axis looks down, the viewer does not stop as the
command line does: it stands no axis up and says why in its corner.

`--scale` sets the picture's scale in pixels per Angstrom instead of
fitting it, so that pictures of different structures can be laid side by
side at one scale; what does not fit in `--width` and `--height` is cut
off. `--trim` makes a PNG only as large as what is drawn and its margin,
with `--width` and `--height` as the most it may be: `--scale 6 --trim
--width 4000 --height 4000` is a picture of whatever size the structure
needs at six pixels per Angstrom. Where `--width` or `--height` is too
small for that, the picture is cut to them and a warning on standard error
gives the size that would hold all of it, such as `--width 1225 --height
758`; a picture whose scale was fitted to `--width` and `--height` (no
`--scale` or `--zoom`) always fits in them and never warns.

`--scale` fixes the scale but not where the molecule sits: each picture
is still centred on what it draws, so two shots of one entry with
different chains hidden, or at different alternate locations, are at
one scale but shifted. To register shots of one entry, so that every atom
falls on the same pixel in each and they can be laid over one another,
use `--keep-frame` (with the same view options and size), with or
without `--scale`.
`--trim-margin 0` leaves no margin of
its own (20 pixels without it): the picture ends where the frame of what
is drawn ends, about 2 A past the atoms, with room for the ink and, unless
`--no-shadow`, the drop shadow. With `--trim` the picture keeps the
scale the untrimmed one has, `--zoom` included, but for `--trim-margin`:
the scale is fitted with that margin in place of the usual 20 pixels, so
`--trim-margin 40` gives a slightly smaller scale than no `--trim`.
`-v` reports the size and the scale of the PNG it wrote, and on a line
of its own what the picture spans in Angstroms at that scale (its width
and height divided by the pixels per Angstrom), such as `1eve: 102.7 x
77.0 Angstrom across the picture`, so that a scale bar needs no
arithmetic. The lines after it measure what is drawn:

- `1qsu: what is drawn spans 8.0 x 86.0 Angstrom: its shapes, outline and
  shadow aside` is the size of the shapes themselves, the atoms, ribbons,
  tubes and surface as they are drawn, without the ink around them, the
  drop shadow and the margin: the pixels they cover divided by the scale,
  so good to a pixel. This is the size to print beside a picture. Where
  the picture's edge cuts the shapes, the line says so, and the size is
  that of what is left.
- `1qsu: its longest extent is 88.5 Angstrom, between the centres of the
  atoms farthest apart` is the true length of what is drawn, in three
  dimensions: what a picture turned any way could show at most, apart
  from the atoms' own radii. Hidden chains and ligands do not count.
- `4hhb: those atoms are D LYS 120 NZ and B LYS 120 NZ` names the two
  atoms at its ends as `--where` names an atom (chain, residue name,
  number, atom name; of an assembly, the copy after `#`, as in `D GOL 371
  O2 #6`), so that a caption can say what the length is measured
  between.
- `1a4y: those centres lie at 731.7,145.1 and 51.0,416.4 pixels from the
  top left corner, 732.8 pixels apart in the picture` gives the two ends
  of that extent in the picture, in the coordinates of `--where` (the
  top left corner is 0,0, the middle of the first pixel 0.5,0.5), for
  drawing a dimension line between them. The distance between them is
  the extent as the picture shows it, foreshortened where it runs toward
  or away from the reader; it equals the longest extent times the scale
  only where the extent lies flat in the picture. The ends are atom
  centres, often the tips of side chains that a cartoon does not draw, so
  they may lie a little outside the shapes.
- `1hsg: the frame it is fitted to spans 57.4 x 35.7 Angstrom, 725 x 451
  pixels` is the box the picture is fitted to (and `--trim` cuts to), in
  Angstroms and in pixels at that scale: the shapes with room for the
  widest atom, about 2 A past the atoms' centres on every side, so a
  little larger than the shapes. With `--zoom` or `--scale` the pixels may
  be more than the picture holds.
- `1ema: that frame lies 40 pixels from the left and 20 from the top` is
  where that box is, its left and top edges in pixels from the picture's
  (negative where it reaches past the edge).
- `1ema: its shapes cover 660 x 482 pixels, 63 from the left and 61 from
  the top (outline and shadow aside)` is the box of the shapes in pixels.
- `1ema: they stand on the point 393.0,543 (the middle of their bottom
  edge, from the top left corner)` is the base point of that box, in the
  coordinates of `--where` (the picture's top left corner is 0,0): the
  point to stand the picture on a ground line, or to hang a label under.
- With `--color bfactor` (or `putty`, which takes it by default) a last
  line gives the B-factors drawn blue and red, the ends of the scale, and
  the lowest and highest of the residues' own, such as `1qsu: B-factors
  coloured from 4.00 (blue) to 19.44 (red); the residues' values run from
  4.00 to 25.96`; with `--color plddt` the bands and the range of the
  pLDDT, for a legend.

With these a caption, a ground line or a dimension line can be placed on
the PNG, with `--trim` as well: the offsets are in the picture as written.
Before this, the line `what is drawn spans` gave the frame's size,
which is about 3 to 4 A more each way than the shapes'.

## Where atoms are

`--where <selection>` writes, once the PNG is written with `--output`, one
line on standard output for each atom of the selection: its chain (by the
id `--chain-ids` chooses), residue name, residue number (with the
insertion code after it where there is one, as `56A`), atom name, and x
and y in pixels of the picture as written, after `--trim`, from its top
left corner, so that the middle of the first pixel is at 0.5. The fields
are apart by tabs, and labels can be placed from them without a second
picture to find the atoms in:

```text
$ zdepict 6a2w.cif.gz --where ':CA' -o 6a2w.png
B	CA	201	CA	494.5	503.1
C	CA	202	CA	574.3	508.5
```

Unlike the other selections it names atoms one by one, so `/A:10@CA,CB`
is two lines. Only atoms the picture shows are written: one of a hidden
chain (`--chain-style B=hidden`) or residue
(`--style-where ':1-20=hidden'`), a ligand left out (`--hide-ligands`,
`--ligands none`) or one outside the picture is not. With `--assembly` a
seventh field gives the copy the atom is in, counted from 1 in the order
the assembly's operators make the copies, since the copies of a chain
share its id:

```text
$ zdepict 1a8r.cif.gz --assembly 1 --where ':GTP@PG' -o 1a8r.png
P	GTP	401	PG	414.0	145.1	1
P	GTP	401	PG	414.0	454.9	2
```

`--where-centroid <selection>` writes one line for each residue of the
selection instead, at the centre of its atoms that the selection names,
with no atom name: chain, residue name, residue number, x and y, and the
copy with `--assembly`. `--where-centroid ':HEM'` gives one place for
each haem, to put one label on each ligand.

`--where-copies <selection>` writes one line for each chain of the
selection, of each copy with `--assembly`, at the centre of its atoms
that the selection names: chain, x, y, and the copy with `--assembly`.
`3o44 --assembly 1 --where-copies protein` gives the centre of each of
the seven subunits, one label a copy. The chains are those of the
file's `label_asym_id`, whichever ids `--chain-ids` writes: in an mmCIF
file a ligand has a chain of its own, so `--where-copies 'ligand'` gives
a line for each ligand, and `--where-copies '/A,B'` none for the ligands
of A and B. The lines come in the order of the chains' first atoms.

`--where-b <selection>` writes the lines of `--where-centroid` for the
polymer residues of the selection, each with three more fields after y
and before the copy. Its fields are, in order:

1. chain;
2. residue name;
3. residue number, with its insertion code where it has one: `4mkn` has
   an `ASP 56` and an `ARG 56A`;
4. x and 5. y, in pixels as above;
6. the B-factor of the residue's trace atom, `CA` of an amino acid or `P`
   of a nucleotide, to two decimals;
7. the residue's colour in the picture as `#rrggbb`, the one it is given
   before light, shade and the look's ink (with `--color plddt`, the
   pLDDT band's own colour; with `--paint`, the paint);
8. its secondary structure: `H` for a helix, `E` for a strand, `-` for
   the rest (loops, and nucleotides);
9. with `--assembly`, the copy.

In a predicted model (AlphaFold DB and others) the B-factor column holds
the pLDDT, the same for every atom of a residue, so this is one line per
residue with its pLDDT, for pieces drawn from the confidence, and the
colour lets a chart match the picture's bands exactly:

```text
$ zdepict AF-A0A024R1R8-F1-model_v6.cif.gz --where-b 'protein & @CA' -o af.png
A	MET	1	49.8	245.5	57.69	#3f5fd8	-
A	SER	2	73.2	247.1	55.72	#3e65d8	-
```

Ligands, ions and residues that could not be traced have no line. The
value is the trace atom's, whichever atoms the selection names; the
selection says which residues are written and where their centre is.

`--where-depth` ends every line of each of the four with two more
fields, after the copy where there is one: the B-factor, and the depth in
Angstroms toward the reader from the middle of the structure, positive
in front of it and negative behind, both of the atom the line places or
the mean of the atoms of its residue or chain copy. So a script can tell
a label on the near face of a molecule from one whose atoms are behind
it, and leave out or dim the latter, and get a ligand's or a chain's
B-factor as well as its place. Of a chemical component it adds nothing.
The viewer writes no `--where` lines (it has none of the four options),
so it has no `--where-depth` either.

```text
$ zdepict 1udt.cif.gz --where-centroid ':VIA,817' --where-depth -o 1udt.png
A	GLN	817	548.4	282.2	24.73	-4.3
D	VIA	1000	528.1	269.2	36.47	1.0
```

A chemical component (a CCD file such as `4DY.cif`, or a small molecule)
is one residue of one hetero group: its chain is written `-` and its
number `1`, its residue name is the component's id (of a small molecule
file, the molecule's name; `UNL` where there is none), and an atom's name
is the file's (`chem_comp_atom.atom_id`) or else, in a small molecule
file, its element and its place among the atoms drawn, such as `C3` for
the third. `all`, `ligand`, `:4DY` and
`@C1,C2` select in it as in an entry; `--where-b` writes nothing, there
being no polymer.

```text
$ zdepict 4DY.cif --where-centroid all -o 4dy.png
-	4DY	1	349.5	288.7
```

All three may be given; the lines of `--where` come first, then those of
`--where-centroid`, then those of `--where-b`. They take one PNG; with an SVG, a movie, the
viewer or `--out-dir` they are a usage error.

## Chemical components

```bash
zdepict --component ATP -o atp.png components.cif.gz
```

A Chemical Component Dictionary block is drawn as balls and sticks from its
ideal coordinates, with double and triple bonds as two and three sticks.
`--style atoms` gives a space-filling picture, `--hydrogens` keeps the
hydrogens, and every look applies. `--component all --out-dir <dir>` draws
every component of the file.

`--component-coords` chooses which of a block's two sets of coordinates is
drawn: `ideal` (`pdbx_model_Cartn_*_ideal`, the default and what was always
drawn) or `model` (`model_Cartn_*`, the component as it was seen in one
entry). Where the block lacks the set asked for, the other is drawn and a
warning says so (`ATP: warning: the component has no ideal coordinates for
every atom: drawn from its model ones`); where it lacks both, it cannot be
drawn. A set that some atoms have and some lack (`?`) counts as missing as
a whole: the two sets are never mixed, and no atom is left out. It applies
to the PNG and SVG pictures and to the viewer, where it is Component under
Structure (or the typed command `componentcoords model`). A component
written as SDF, MOL2 or XYZ has one set and ignores it.

## Many files

```bash
zdepict --out-dir pictures --width 400 --height 300 entries/*.cif.gz
```

With `--out-dir` each input becomes `<name>.<format>` in that directory,
drawn on all processors (`--jobs` to change that). `--inputs <file>` reads
the list of inputs from a file. An input that fails is reported and the rest
go on; the exit status is 1 if any failed.

## Movies

```bash
zdepict -o 4hhb.gif 4hhb.cif.gz
```

```bash
zdepict -o md.mp4 -t md.xtc md.pdb
```

An output named `.gif`, `.apng`, `.mp4` or `.webm` is a movie. Without a
trajectory the structure (or chemical component) turns once around; `--frames`
sets how many frames the turn takes. With `--trajectory`, the input gives the
atoms and the trajectory (`.xtc`, `.trr`, `.dcd`, AMBER NetCDF `.nc`) their
positions, so both must hold the same atoms in the same order. The input may
then also be GROMACS `.gro` or AMBER `.prmtop`.

- Frames are superposed on the first one over the CA (or P) atoms, so the
  molecule holds still while it moves internally; `--no-align` shows them as
  stored. Molecules broken across periodic boundaries are not made whole: do
  that first (`gmx trjconv -pbc mol`, `cpptraj autoimage`).
- The view, the scale and the secondary structure are those of the first
  frame drawn. Water and bath ions (`SOL`, `WAT`, `TIP3`, `NA`, `CL`, ...) are
  left out.
- `--first`, `--last` and `--stride` choose frames, `--fps` the speed. Every
  drawing option applies, looks included.
- `--smooth-frames 9` draws each frame as the average of nine, itself in the
  middle (fewer at the two ends), after the superposition; an even number
  counts as the next odd one, and with `--stride` the neighbours are the
  frames drawn. It takes out the
  thermal jitter; a group that spins within the window is drawn shrunk.
- `--models` plays the models of the input itself instead of a trajectory:
  `zdepict --models -o 1l2y.gif 1l2y.cif.gz` is the NMR ensemble, model by
  model. A model whose atoms are not those of the first is left out.
- GIF and APNG are written by zdepict; MP4 and WebM need `ffmpeg` on the
  PATH. APNG keeps the transparent background and full colour and is the
  largest; the others are laid on `--background` (white by default). A GIF
  frame has 256 colours of its own.
- `--out-dir frames -t md.xtc md.pdb` writes numbered PNG (or SVG) frames
  instead, for your own encoder.
- `-o md.html -t md.xtc md.pdb` writes a viewer that plays the trajectory
  (below).

## PNG or SVG

PNG is the default because it is smaller and looks the same everywhere. For
`4hhb` at 640x480 the PNG is about 70 kB and the SVG 437 kB. SVG scales
without loss and can be edited, but its ribbons are flat and it has no
shading, shadows or looks.

## The viewer page

`--format html` (or an `-o` ending in `.html`) writes the viewer with the
structure in it, opening with the options given: the style, the look, the
colours, the view, and `--background`, which the page's Background control
then shows (one of its list, or a colour of its own). `--background none`
gives the page no background of its own; the viewer has no transparent
background in every look, so a look with its own paper keeps it there.
The view is `--rotate`, `--zoom` and `--pan`, which the page opens in, and
`--no-shadow` unticks its Drop shadow. The page also reads options from
its address, so that a link can open it on a structure fetched by its ID
and a view: see [Links](viewer.md#links). They are read by the parser
this program uses, built into the page.
