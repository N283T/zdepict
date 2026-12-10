# Command line

```bash
zdepict -o 4hhb.png 4hhb.cif.gz
```

The format follows the output file's extension, and the same input and
options always give the same bytes. An option's value is the next
argument or follows `=`: `--rotate 10,20,30` is `--rotate=10,20,30` (the
value is all that follows the first `=`).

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

- PDBx/mmCIF, BinaryCIF, PDB format (PQR is read as PDB, in PDB's columns
  or split by spaces) and GROMACS `.gro` are told apart by their content,
  not by the file name. Any of them may be compressed with gzip or
  Zstandard.
- A file with `chem_comp_atom` and no `atom_site` is a chemical component
  (below). A molfile or SDF (V2000 or V3000, the first record), a MOL2 file
  (the first molecule) or an XYZ file (the first frame) is a small molecule,
  drawn as a chemical component is. Hydrogens are left out unless
  `--hydrogens` is given.
- Of a residue with alternate positions, the first in the file is drawn
  (`A` in nearly every entry). `--altloc B` draws `B` wherever a residue
  has it: saquinavir in `3oxc` is bound both ways round, and `--altloc B`
  turns it over. `--altloc '/B:165-176=B,:2PG=A'` chooses the letter part
  by part.

<details><summary>Details</summary>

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
- In a PDB file a `HETATM` after a chain's `TER` is a ligand. An `ATOM`
  after it takes the chain up again: stretches of one chain id split by
  `TER` are one polymer chain, joined in the file's order.
- A `.gro` file names neither chains nor polymers: a residue with a `CA`,
  `P` or `C4'` is traced, anything else is a hetero group, everything is
  chain `A`, and water and the bath's ions are left out by name. With a
  trajectory, a `.gro` input is read by ztraj, to the same picture.
- XYZ has no bonds: atoms closer than 1.9 A are bonded, 1.3 A when either
  is hydrogen, 2.45 A when either is heavier than fluorine. An aromatic
  bond in a molfile, SDF or MOL2 file is drawn single.

</details>

## Styles

| Style | What it draws |
|---|---|
| `auto` | `cartoon`, or `atoms` above 3500 residues (the default). An SVG uses one disc per residue above 6000 residues. |
| `cartoon` | Helices as ribbons, strands as arrows, coil and nucleic acid backbone as tubes with a rod per base, ligands as ball and stick. |
| `backbone` | One smooth tube along each chain, whatever its secondary structure. |
| `putty` | That tube, its radius following the B-factor from 0.2 A at the entry's lowest to 1.5 A at its highest (two standard deviations either side of the mean); coloured by B-factor unless told otherwise. |
| `sticks` | Every heavy atom's bonds as thick sticks. |
| `balls` | The same bonds as thin sticks between balls. |
| `atoms` | One sphere per heavy atom. |
| `residues` | One sphere per residue. |
| `surface` | The molecular surface of the polymer, with the ligands as ball and stick on it. |
| `hidden` | No chain, but what `--style-where` and `--chain-style` name, and the ligands. |

- `--helix cylinder` draws each helix as a straight cylinder along its
  axis; the loops either side run to the middle of its ends.
- `--nucleic slabs` draws a flat box over each base and `--nucleic rings`
  fills the sugar and the rings of each base. Both need the base's atoms
  and fall back to the rod without them; an SVG always draws the rod.
- `--backbone-scale 0.3` multiplies the tube of `backbone` (and of
  `--within backbone`), from 0.2 to 5; not `putty` or a cartoon's coil.
- In `sticks` and `balls` the bonds inside a residue are those its
  component records, or else atoms closer than 1.95 A (2.2 A with sulfur
  or heavier); residues are joined `C` to `N` and `O3'` to `P`.
- `--surface-smooth 3` melts the surface into fewer, rounder lobes and
  swells it a little; `0.5` follows the atoms more closely. From 0.5 to 6,
  default 1.

<details><summary>Details of the surface</summary>

- It is a Gaussian surface: the level set of a sum of Gaussians, one per
  atom, a sphere of the van der Waals radius plus 0.3 A around a lone atom.
  It is not the solvent-excluded surface, but like it, it closes holes a
  1.4 A probe cannot pass.
- The grid is 0.8 A, coarser for very large structures. Each patch takes
  the colour of the atom nearest it, so every colouring applies; `element`
  colours it by atom.
- In an SVG the surface is its faces toward the reader in two tones, with
  ink along its outline and where two chains meet, on a grid of 1.2 A or
  more to keep the file near 1 to 2 MB.
- `--surface-smooth` never makes one bead of a protein: the large knobs
  stay (the small inhibitor 5pti is five or six lumps at 6). A lone atom
  stays a sphere of its radius at any setting. The picture and `--trim`
  are fitted to the surface as it swells, so none of it is cut.

</details>

**Secondary structure.** Helices and strands are those the entry records
(`struct_conf`, `struct_sheet_range`, `HELIX`, `SHEET`); a protein chain
it records none for is assigned them from the geometry of its trace. An
entry that records helices but no strand (as AlphaFold DB models do) is
assigned from geometry where that finds strands. `--ss file` takes the
records alone (a chain they leave out is coil); `--ss compute` (or
`--reassign-ss`) assigns every protein chain from geometry. `-v` says
which: "recorded", "assigned" (with the reason where the file records no
strands) or "none (the file records none)".

```text
$ zdepict 1crn.cif.gz --ss file --where-b /A -o 1crn.png | cut -f8 | tr -d '\n'
EEEE--HHHHHHHHHHHHH---HHHHHHHH-EEEE-----------
$ zdepict 1crn.cif.gz --ss compute --where-b /A -o 1crn.png | cut -f8 | tr -d '\n'
-------HHHHHHHHHHHH----HHHHHH-----------------
```

The assignment from geometry is TM-align's, on CA atoms alone
(`src/secondary.zig`): cruder than DSSP. Everything that shows secondary
structure follows `--ss`: the cartoon, `--helix cylinder`, `--color ss`,
PNG, SVG, the viewer, movies and `--where-b`.

**Chains.** `--chain-style A=surface,C=hidden` draws chains in a style of
their own, or leaves them out; the rest keep `--style`.
`A=ligands-only` hides a chain but not its ligands, and `*` is every chain
not named, so `--chain-style '*=ligands-only'` draws the ligands alone.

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

**Residues.** `--style-where '<selection>=<style>'` draws the residues a
selection names (see Selections) in a style of their own, or not at all
with `hidden`. The style is after the last `=`, so `b>=70=surface` is the
selection `b>=70`. It may be given several times, a later one over an
earlier one, and it is over `--chain-style`.

```sh
# an AlphaFold model: the confident core as a surface, the tails as thread
--style backbone --backbone-scale 0.35 --style-where 'b>=70=surface'
# one stretch atom by atom; one stretch cut out of a surface
--style cartoon --style-where '/A:40-60=sticks'
--style surface --style-where ':100-140=hidden'
# three residues as sticks, with the ligands, and nothing else
--style hidden --style-where ':94,96,119=sticks'
```

<details><summary>Details</summary>

- `--style hidden` is short for `--chain-style '*=ligands-only'`, so a
  chain `--chain-style` names keeps its style (`--style hidden
  --chain-style A=cartoon` is chain A alone), and `--ligands none` leaves
  the named residues alone. The picture is fitted to what is drawn.
- A selection names whole residues: a residue with any atom selected
  takes the style. Only polymer residues do; ligands go with `--style`,
  `--hide-ligands` and `--chain-style`.
- Each run of residues of one style is drawn as a chain of its own, in the
  whole chain's colours (`--color chain`, the rainbow, `--chain-color`,
  `--paint`, B-factors) and its secondary structure. Runs along the trace
  (cartoon, backbone, putty) are carried on to the next residue's trace
  atom, so they meet what follows with no gap. A chain's runs drawn as a
  surface are one surface.
- A hidden residue is not drawn, not fitted to (`--upright`,
  `--lengthwise` and the frame go by what is drawn) and not written by
  `--where`.
- Under `--see-through` the residues drawn as a surface are the glass.

</details>

**Ligands.** `--ligands` is `auto` (ball and stick), `sticks`, `spheres`
or `none`. `--ligand-scale 2.5` draws the ligands' sticks and spheres two
and a half times as thick, from 0.2 to 5, in every style and in SVG.
`--hide-ligands OLA,PEG,SO4` leaves out every ligand with these component
ids, in any chain (letter case does not matter).

- With `--ligands sticks` each atom is a joint as thick as a single
  bond's stick, so `--ligands sticks --ligand-scale 2.2` is a thick stick
  rather than a chain of large balls. A lone ion is a sphere either way.
- A double bond keeps its spacing, so its two sticks merge when thick. The
  side chains drawn with the ligands (`--pocket`, `--sticks`, links) keep
  their own size.
- The picture is fitted to what is drawn: larger ligands, and what is left
  after `--hide-ligands` (not with `--keep-frame`).
- A link to a ligand that is not drawn (hidden, or in a hidden chain) is
  not drawn either, nor the side chain it would bring, and a hidden ligand
  brings no `--pocket` side chains.
- `--pocket 4` adds, to a cartoon, tube or putty, the side chains of the
  residues with any atom within 4 A of a hetero atom (ions and additives
  included, waters not), as sticks that end on the ribbon: carbon in the colour of its
  residue, the rest by element. An amino acid is drawn from `CB` on (a
  glycine shows nothing), a nucleotide whole. It needs `--ligands` other
  than `spheres` and `none`. Side chains a link shows (a disulfide's
  cysteines, a glycosylated asparagine) are coloured the same way.

**Waters.** `--waters` draws the water of a crystal structure (`HOH`,
`DOD`), otherwise not read, as a small ball (0.55 A; an ion is 1.25 A) on
each oxygen, in oxygen's colour. `3zoj --waters --style surface
--see-through 0.3 --ligands-over` shows the line of waters in the pore of
an aquaporin. Three options keep only some waters, and each implies
`--waters`:

| Option | Keeps |
|---|---|
| `--waters-within 3.5` | waters 3.5 A or nearer to a polymer atom of any chain, drawn or hidden: the buried ones and the first shell (2.5 keeps fewer, 5 the second shell too). Other ligands do not count. |
| `--waters-where <selection>` | waters the selection selects, such as `'within 6 of :HEM'` or `'/A:2001-2010'`. The selection is made among all atoms, waters included. |
| `--waters-buried` | waters with no solvent-accessible surface: no 1.4 A probe reaches the oxygen past the other atoms. |

Given together, a water must pass each. `--list` counts the waters kept on
its `waters` line.

<details><summary>Details</summary>

- A water is a ligand of one atom: it follows `--ligands`,
  `--ligand-scale` (or `--water-scale`, 0.2 to 5, where given),
  `--hide-ligands HOH` and `--ligands-over`, and `--element-color
  'O=#40c0ff'` recolours it in every style. In a selection it is `:HOH`,
  and one of the `ion`s.
- The view is chosen without the waters, so `--waters` does not turn the
  picture, but the picture is fitted to them. With `--keep-frame` it is
  not: every atom stays at the same pixel with or without waters, and a
  water far out may fall past the edge.
- A water's link to something left out is left out with it.
- A `--waters-where` selection that selects no water is warned of only
  where it selects nothing at all.
- `--waters-buried` follows Shrake and Rupley: 10,000 points on a
  golden-angle spiral round the oxygen, at its radius plus the 1.4 A
  probe; a point inside another atom's sphere (also grown by the probe) is
  covered, and the water is buried when every point is. Bondi's radii:
  carbon 1.70, nitrogen 1.55, oxygen 1.52, every other element 1.80 A.
  Hydrogens are not read. A water whose open surface is smaller than one
  point's share (about 0.01 A²) counts as buried.
- The atoms that cover a water are every atom that is not water, as read:
  the first model, the alternate location drawn, every copy of an
  `--assembly`, and chains and ligands hidden from the picture. Other
  waters do not count, and neither does the crystal lattice unless
  `--assembly` builds it.

</details>

In a selection `ligand` is a hetero group of several atoms and `ion` one
of one atom, waters included. So `--where-centroid ligand` leaves out ions
and waters, `'ion | ligand'` gives them all, and `'ligand | (ion &
~:HOH)'` all but the waters.

**See-through.** `--see-through 0.35` draws the chains whose style is
`surface` as glass of that opacity over the rest of the picture, so that a
ligand it buries shows through. PNG only. The glass takes the colours of
its chains and dims what is under it; what stands in front of it is behind
the glass too.

```sh
zdepict 1flv.cif --style surface --see-through 0.25 --glass '#dfeaf4' \
  --glass-shade 0 --glass-rim 1 --glass-ink '#ffffff' --within cartoon \
  --ligands-over --background '#06080e' -o drop.png
```

is a clear drop with a white rim on a dark ground. On a light ground the
same settings with `--glass '#9cc4e4'` and the default ink give frosted
glass.

| Option | Effect |
|---|---|
| `--within cartoon` | Also draws the glass chains in this style under it. |
| `--solid A,B` | Keeps those chains' surface opaque, under the glass of the others: a solid inner shell in an outer one of glass. |
| `--glass '#ffffff'` | One colour for the glass, so the chains under it keep theirs; the glass is then one body, with no ink where its chains meet (in `silhouette`, one shape). |
| `--glass-shade 0` | The glass is its colour alone, an even veil with its outline. The default, 1, shades it by light, contact shadows and fog, which makes it murky on a dark background. |
| `--glass-rim 1` | Clear face-on, opaque where the surface turns edge-on, like a drop of water. 0 (default) is `--see-through` everywhere, 0.5 in between. |
| `--glass-rim-color '#ffffff'` | The colour the glass turns to at its edge, such as a white or lit rim on coloured glass. |
| `--glass-ink '#ffffff'` | The glass's outline in this colour, untinted. |
| `--ligands-over` | Draws the ligands again over the glass, in their own colours undimmed. |
| `--over ':CRO'` | Draws these residues over the glass too, as sticks by element with carbon in the residue's colour. |
| `--over-color '#e0309a'` | Everything `--over` lifts in this one colour (`--paint` is over it). |
| `--over-scale 2` | Multiplies the radius of those sticks, 0.2 to 5. `--ligand-scale` does not apply to them. |

<details><summary>Details</summary>

- With `--solid`, a chain not drawn as a surface is drawn as usual. In the
  `sticker` look the white border follows the glass alone, and is opaque
  white where nothing is under it, over a `--background` too.
- `--ligands-over` draws the ligands with the fog of the picture as a
  whole. The pale looks stay pale there: `sketch` and `hatch` keep a fifth
  of the colour (`--saturation 3` keeps more), and `neon` draws a glowing
  rim on a dark face.
- `--over` draws its residues as sticks whether or not they are drawn
  under the glass, and a ligand it names in the ligands' style. With
  `--ligands-over` both are one layer, sorted by depth together.
- The rim's opacity follows the cube of 1 - n.v. A full rim clears the
  face to 0.15 of `--see-through` up to 0.25, and by less above, so denser
  glass stays denser: face-on, 0.25 becomes 0.04, 0.5 becomes 0.22 and
  0.8 becomes 0.62.
- `--glass-rim-color` rises closer to the silhouette than the opacity does
  (with the square), so turning faces keep the glass's colour; it lies on
  the glass, not on its outline. Coloured glass on black is not darkened
  by the rim: it is its full colour edge-on.
- The glass is mixed with the background by `--see-through` where nothing
  is under it. Coloured glass on a coloured background therefore reads
  faint (blue at 0.25 on yellow is a faint olive). Raise `--see-through`,
  keep `--glass-rim` at 0.5 or less, or leave out `--glass-rim-color`.

</details>

**What an entry holds.** `--list` writes one line for each chain, ligand
and assembly, with the ids these options take, and draws nothing:

```text
entry	1HSG	CRYSTAL STRUCTURE AT 1.9 ANGSTROMS RESOLUTION OF HUMAN IMMUNODEFICIENCY VIRUS (HIV) II PROTEASE COMPLEXED WITH L-735,524, AN ORALLY BIOAVAILABLE INHIBITOR OF THE HIV PROTEASES
chain	A	auth A	protein	99 residues
chain	B	auth B	protein	99 residues
ligand	MK1	chain C	auth B	45 atoms	N-[2(R)-HYDROXY-1(S)-INDANYL]-5-[(2(S)-TERTIARY BUTYLAMINOCARBONYL)-4(3-PYRIDYLMETHYL)PIPERAZINO]-4(S)-HYDROXY-2(R)-PHENYLMETHYLPENTANAMIDE
waters	127
assembly	1	1 copy
```

<details><summary>Details</summary>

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
its id, and `A` names every copy. `A#2` names the second copy alone, in
`--chain-color`, `--chain-style` and `--solid`; `A#2` is over `A`, which
is over `*`. Copies are counted from 1 in the order the assembly's
operators make them (the seventh field of `--where`), and `--list
--assembly 1` names each:

```text
chain	A#1	auth A#1	protein	74 residues
...
chain	A#2	auth A#2	protein	74 residues
ligand	EFO	chain K#2	auth B#2	56 atoms	Oligomycin A
```

So `5bps --assembly 1 --along 10 --chain-color
'*=#c8c8c8,A#1,C#1,E#1,B#2,D#2=#d04a4a'` stripes a ring of ten. Without
`--assembly`, or of an assembly of one copy, `A#1` is chain A.

`--ring-colors '#d04a4a,#c8c8c8'` does that without naming chains: the
polymer chains of every copy take the colours in turn, clockwise from
twelve o'clock round the middle of the finished picture, the list over
again past its end. `--copy-colors '#d04a4a,#4a7cd0'` colours each copy
of an assembly in one colour, the first for copy 1. A chain named in
`--chain-color` keeps its colour over both, and `--ring-colors` is over
`--copy-colors`; the `*` of `--chain-color` is under both.

<details><summary>Details of --ring-colors</summary>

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

</details>

**Frame.** A picture is fitted to what it draws, so hiding a chain moves
and enlarges the rest. `--keep-frame` fits it to the whole entry whatever
is hidden, so that shots of its parts, with the same view options and
size, put every atom at the same pixel in any style and look and can be
laid over one another. It leaves the room the widest look needs (3.6% of
the width a side), so a shot of the whole entry is a few per cent smaller
than without it.

**Chain ids.** These options and selections name a chain by its
`label_asym_id`, the id the file keeps. `--chain-ids auth` makes them take
`auth_asym_id`, the authors' id that papers use (`H` and `L` of an
antibody). In mmCIF the two often differ, and one author id covers every
label chain that carries it. A PDB file has one id.

## Selections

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

`--sticks <selection>` draws the side chains of the residues it names, as
`--pocket` does around ligands. `--paint <selection>=<hex>` colours what
it names over any colouring; it may be given several times, a later one
over an earlier one.

```sh
zdepict 4hhb.cif --chain-ids auth \
  --sticks 'within 4.5 of /A:HEM & protein' \
  --paint '/A:58,87=#e0a020' --paint '/A:HEM=#30a060'
```

- `/A:30-280` is, by default, the chain whose `label_asym_id` is A,
  residues 30 to 280 as the authors number them. In mmCIF a ligand has a
  `label_asym_id` of its own, so `/A:HEM` finds chain A's haem only with
  `--chain-ids auth`.
- Names match whole and ignore letter case: `@O*` is `O`, `OG`, `OD1`,
  `O1A`; `:H?M` any three-letter name from H to M. `element O` (or `elem
  O`) names atoms by element, which a ligand with oxygens named `O1`,
  `O2A` and `OXT` needs: `:HEM & element FE` is the iron of each haem.
- `b` compares each atom's `B_iso_or_equiv`. In a predicted model it is
  the pLDDT, 0 to 100, so `b<50` is very low confidence and `b>=90` very
  high; in a crystal structure higher is more mobile.
- Hydrogen is never selected, and water only when `--waters` keeps it
  (as `:HOH`). What is drawn is always whole residues.
- A word and an address are joined with `&`: `protein & @CA`, not
  `protein@CA`, which is refused with a message that gives the one meant.
- A selection that selects nothing is no error, but each of `--paint`,
  `--style-where`, `--over`, `--sticks` and the `--where` options that
  matches no atom gets a warning on standard error, such as `zdepict:
  4hhb: warning: --paint '/Q' selects nothing`. The picture is drawn and
  the exit status is unchanged.

How `--paint` colours:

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

A colour is written `#rgb` or `#rrggbb` in every option that takes one;
anything else, such as `#1bc50000` or `red`, is a usage error (exit
status 2) whose message names it.

- `--palette colorblind` is Okabe and Ito's set.
- `--chain-color A=#d04a4a` gives a chain its own colour over any
  colouring; `*` is every chain not named, so `'*=#c8c8c8,A=#d04a4a'` is
  chain A in red among grey ones.
- `--ligand-carbon` colours the ligands' carbon atoms.
- `--ligand-color 'HEM=#ff3030,BCL=#30ff80'` draws every ligand with
  these component ids all in one colour, over `--ligand-carbon` and the
  element colours (letter case does not matter); `--paint` is over it. It
  applies to every style and to SVG.
- `--element-color 'C=#f4c9a8,O=#ff7a90'` replaces element colours
  wherever atoms are coloured by element: ligands, sticks and balls, and
  small molecules. `*` is every element not listed, so `'*=#ff5fa2'` draws
  a small molecule in one colour. On a small molecule `--ligand-carbon`
  sets the carbon colour, and `--style sticks` draws the bonds without
  balls.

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
- `sticker`: a die-cut sticker for slides and icons: bright cel shading and
  bold ink inside a white border that follows the whole shape and fills
  its gaps (a hole wider than about three times the border, such as the
  middle of a ring, is cut out). Without `--background` everything outside
  the border is transparent.
- `silhouette`: flat shapes. Every body (a chain of a surface, a stretch
  of chain in a cartoon, a ligand) is its plain colour with ink only
  around it, and `--color auto` is one colour a chain. It suits
  `--style surface` and `atoms` best.

  | ![sticker](gallery/look-sticker.png) | ![silhouette](gallery/svg-silhouette.svg) |
  |---|---|
  | `--look sticker` | `--look silhouette --style surface -o 4hhb.svg` |

`sticker` and `silhouette` work in SVG too. An SVG sticker puts the white
border, as one path, behind the usual drawing, with a darker copy for a
shadow (`--no-shadow` leaves it out). An SVG silhouette is one smooth path
per body in the mean of its colours (a surface of haemoglobin is six paths,
under 50 kB); `--outline` sets the line's width.

A look is a preset, and these options adjust it:

| Option | Adjusts |
|---|---|
| `--outline` | Ink width in pixels (1.4 for most looks, 2.1 for `comic`). |
| `--outline-color` | One outline colour in every look, untinted, in place of the look's ink and `--ink-tint`. In `hatch` the lines take it too unless `--hatch-color` is given; `--glass-ink` is over it for glass. |
| `--detail` | How small a step in depth is inked. |
| `--ink-tint` | How much the ink takes the colour of what it outlines. |
| `--contrast` | Depth of the shading by light, in `toon`, `flat`, `soft`, `sketch`, `comic`, `neon`, `pixel` and `sticker`. In `toon`, `sticker` and `pixel` the darkest tone is black from about 3. |
| `--gloss` | The highlight. |
| `--saturation` | Strength of colour; 0 is grey. `sketch`, `hatch` and `chalk` are pale by design and keep more colour as it rises (`--look hatch --saturation 3`). |
| `--fill` | How heavily `chalk` and `neon` fill their shapes: 2 is twice as heavy and bright, 0.5 thinner. |
| `--fog`, `--occlusion`, `--no-shadow` | The same in every look. |

So `--look toon --contrast 0 --gloss 0 --detail 2` is flat colour with
many lines, and `--look soft --gloss 2` is shiny. `hatch`, `blueprint`,
`chalk` and `neon` bring their own background. `--background` replaces it
and `--background none` leaves it out; the glow of `neon` is then
translucent light, made for a dark backdrop.

**Line and dot size.** `--outline` is a width in pixels. With
`--scale-lines` it is the width in a picture 800 pixels wide and grows
with the picture, so a large picture shown small has the lines of a small
one. The comic dots (8.8 pixels a cell at 800 wide) and the hatch lines
(4.96 pixels apart at 800 wide) follow the picture's width either way, so a
large engraving looks coarse at full size: `--hatch-lines 0.5` sets the
lines twice as fine and `--dots 2.5` makes the dots two and a half times
as large (each 0.2 to 5). `--width 3200 --hatch-lines 0.25` keeps the
5-pixel lines of an 800-pixel picture. The spacing belongs to the picture,
not the molecule: `--zoom` and `--scale` leave it alone; to tie it to the
molecule, divide `--hatch-lines` by the zoom.

<details><summary>Details of the sizes</summary>

- Without `--scale-lines` the dots follow the width of the picture as
  written (never finer than 4 pixels) and the hatch lines are never closer
  than 3.5 pixels. The two ways differ only where the picture's width is
  not the `--width` asked for, as with `--trim`, and below 364 pixels.

</details>

**Hatch.** The lines lay the shade as an engraver does: none in the light,
then one direction that appears thin and swells, a second crossing it,
and a third, between the first two, in the deepest shade, which closes to
solid ink past a shade of 0.9. `--contrast 0.5` keeps the lines thin
without the third direction, and `--contrast 0` draws none.

| Option | Effect |
|---|---|
| `--hatch-color '#2f4f8f'` | The lines' colour, and the outlines' too (`--outline-color` still sets those apart). By default the ink, tinted as `--ink-tint` says. |
| `--hatch-paper '#ffffff'` | The paper the shapes are printed on (their colour tints it a fifth of the way), over a background of another colour such as `'#e8dcc0'` or `none`. |
| `--hatch-angle 30` | Turns the three sets together: the first at 30 degrees anticlockwise from level, the second crossing at 120, the third 45 degrees below the first. The default, 45, has the third level. |
| `--hatch-angle 'A=30,B=120'` | An angle per chain, so chains of one colour tell apart where they touch. Chains are named as in `--chain-color`; a chain not named keeps the plain angle, which may be given too. At most 127 chains. |
| `--hatch-invert` | Lines in the light instead of the shade, as on scraperboard: for light lines on dark paper, such as `--hatch-invert --background '#1d1b1a' --hatch-color '#f2ead8'`. |

<details><summary>Details</summary>

- A surface is hatched by the chain under each point (at the plain angle
  for glass of one `--glass` colour), a ligand by the chain it is filed
  under, and a chemical component at the plain angle.
- On a ribbon narrower than a few lines the crossing directions still meet
  as a lattice of diamonds; a coarser `--hatch-lines` or a lower
  `--contrast` thins it there.
- With `--hatch-invert` the light lines never close up, however high
  `--contrast` is: they stop at their width at a shade of 0.9. The outline
  keeps the light ink; a crease within a broad shape (a cartoon, tube,
  surface, or the spheres of `atoms` and `--ligands spheres`) is cut in
  the paper's colour, as a dark groove. Balls and sticks keep light ink in
  their creases.

</details>

**Comic.** The shade is a halftone screen of round dots that grow with the
tone and run together into scalloped edges. `--contrast` sets how dark
the dots are: 0.4 is near flat colour, about 2.5 makes them black, and
above 2 they spread as well (4 lays twice the tone of 2).

| Option | Effect |
|---|---|
| `--dots-color '#d0306f'` | Dots in one colour over the flat colours, instead of a darker shade of each; `--contrast` then sets how far they spread (0.3 small dots in the deepest shade, 3 most of the picture). |
| `--dots-angle 15` | Turns the rows of dots from 45 degrees. |
| `--dots-pure` | Two tones: each shape exactly its colour as given (no saturation boost) and dots of solid ink (`#121216`, `--outline-color` or `--dots-color`), with no second tone, gloss, depth fade or contact shadow on the colour. With `--dots-color` the outlines take it too; `--outline-color` sets them apart. |

<details><summary>Details</summary>

- The screen is amplitude-modulated: fixed cells, each dot a disc whose
  share of its cell is the tone at the cell's centre. Dots touch at a tone
  of about 0.79 and stay round as they grow, so the paper between four of
  them is a pointed hole that closes at full tone.
- The tone is clear where light falls face-on, rises as the surface turns
  away, and is solid where the light grazes; creases and contact shadows
  add to it. It is blurred over about a cell, so a bump smaller than a
  cell makes no spot of its own.
- Under the dots, faces turned from the light are a flat shade darker, and
  contact shadows darken the colour half as much as in `toon`.

</details>

## View

The view is chosen from the structure's shape alone: its longest extent
across the picture and its thinnest toward the reader. `--width` and
`--height` set only the scale, so one `--rotate` means the same turn at
every size and in every format; to fill a tall picture, use `--upright`
(or `--rotate 0,0,90`).

| Option | Effect |
|---|---|
| `--rotate x,y,z` | Turns that view by degrees about the picture's x, y and z axes. |
| `--zoom 2` | Enlarges about the centre. |
| `--pan 0.1,0` | Moves the picture by parts of its width and height, after the zoom: a tenth of the width at any zoom. |
| `--center-on ':VIA'` | Puts the centre of a selection's atoms at the middle of the picture at any zoom, so `--zoom 3 --center-on ':VIA'` is a close-up; `--pan` moves from there. A selection of nothing is warned of and changes nothing. PNG (and `--where`), not SVG. |
| `--mirror` | Flips the finished view left for right: a mirror image, of the wrong handedness (left-handed helices, D amino acids), for pictures that face each other. |

The viewer's Save panel writes `--rotate`, `--zoom` and `--pan` for the
view on show.

<details><summary>Details of --mirror</summary>

- It applies after `--rotate`, `--upright`, `--along` and the rest of the
  view, and before `--zoom` and `--pan`, so `--pan 0.1,0` still moves
  right. A movie spins the other way.
- Light, shadow, hatch lines and comic dots are not mirrored (the light
  stays at the upper left), so the picture is not the plain one's pixels
  reversed.
- `--where` and `-v` give places in the mirrored picture, and `-v` says it
  is a mirror image. PNG, SVG and movies.

</details>

**Upright.** `--upright` stands the longest extent up the picture, its
thinner end up, for a tower or a filament hung on a page; a tall picture
suits it (`--width 600 --height 900`). `--lengthwise` lays the same extent
across the picture, the thinner end to the right, for a wide one.
`--upright-end thick` puts the bulk up or right instead, as for an antibody,
whose bulk is in its arms. Both `--lengthwise` and `--upright-end` imply
`--upright`.

<details><summary>Details</summary>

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

**Symmetry axes.** `--along 5` looks straight down a five-fold axis:
`--assembly 1 --along 5` puts a virus capsid's pentamer at the centre,
`--along 3` and `--along 2` its other axes. `--upright-axis 7` stands a
seven-fold axis up the picture instead, as in `3o44 --assembly 1
--upright-axis 7`, a pore seen from the side, and `--upright-end thin` or
`thick` chooses its end that goes up (`1uun --assembly 1 --upright-axis 8
--upright-end thin` stands the MspA goblet on its cup). A structure with
no such axis is an error (exit status 1) whose message lists the axes it
has:

```text
zdepict: 2dga.cif.gz: no 6-fold axis; found: 3-fold, 2-fold. A ring of 6 made as 2 rings of 3 has no 6-fold axis; if this is one, --along 3 looks down its axis
```

<details><summary>Details</summary>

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
  it about the axis. The thin end is found by the third moment of the
  atoms along the axis.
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
of fitting the picture, so pictures of different structures can be laid
side by side; what does not fit in `--width` and `--height` is cut off.
`--trim` makes a PNG only as large as what is drawn and its margin
(`--trim-margin`, default 20 pixels), with `--width` and `--height` as the
most it may be: `--scale 6 --trim --width 4000 --height 4000` is a picture
of whatever size the structure needs.

- Where `--width` or `--height` is too small for a `--scale` or `--zoom`
  picture, it is cut and a warning gives the size that would hold it all,
  such as `--width 1225 --height 758`. A fitted picture never warns.
- `--scale` fixes the scale, not the position: each picture is centred on
  what it draws. To register shots of one entry, use `--keep-frame`.
- `--trim-margin 0` ends the picture about 2 A past the atoms, with room
  for the ink and the drop shadow. With `--trim` the scale is fitted with
  `--trim-margin` in place of the usual 20 pixels.

**Measurements.** `-v` reports the size and scale of the PNG it wrote,
then lines that measure what is drawn, for captions, scale bars and
dimension lines. Positions are in the coordinates of `--where` (the top
left corner is 0,0) in the picture as written, `--trim` included:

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

## Where atoms are

`--where <selection>` writes, after the PNG is written with `--output`,
one line on standard output for each atom of the selection, so labels can
be placed on the picture: chain (by the id `--chain-ids` chooses), residue
name, residue number (with an insertion code, as `56A`), atom name, and x
and y in pixels from the top left corner of the picture as written (the
middle of the first pixel is 0.5,0.5), separated by tabs. With
`--assembly` a seventh field gives the copy.

```text
$ zdepict 6a2w.cif.gz --where ':CA' -o 6a2w.png
B	CA	201	CA	494.5	503.1
C	CA	202	CA	574.3	508.5
$ zdepict 1a8r.cif.gz --assembly 1 --where ':GTP@PG' -o 1a8r.png
P	GTP	401	PG	414.0	145.1	1
P	GTP	401	PG	414.0	454.9	2
```

Only atoms the picture shows are written: not those of hidden chains,
residues or ligands, nor those outside the picture. Unlike other
selections, `--where` names atoms one by one, so `/A:10@CA,CB` is two
lines.

| Option | One line for each | Fields |
|---|---|---|
| `--where` | atom | chain, residue name, number, atom name, x, y |
| `--where-centroid` | residue, at the centre of its selected atoms | chain, residue name, number, x, y |
| `--where-copies` | chain of each copy, at the centre of its selected atoms | chain, x, y |
| `--where-b` | polymer residue, as `--where-centroid` | chain, residue name, number, x, y, B-factor, colour, secondary structure |
| `--where-depth` | (adds to all four) | B-factor and depth |

Every line ends with the copy where there is an `--assembly`. Of
several, `--where` lines come first, then `--where-centroid`, then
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

A chemical component (a CCD file such as `4DY.cif`, or a small molecule)
is one residue: chain `-`, number `1`, the component's id as residue name
(of a small molecule, its name, or `UNL`), and each atom's name from the
file or else its element and place, such as `C3`. `all`, `ligand`, `:4DY`
and `@C1,C2` select in it; `--where-b` writes nothing.

```text
$ zdepict 4DY.cif --where-centroid all -o 4dy.png
-	4DY	1	349.5	288.7
```

## Chemical components

```bash
zdepict --component ATP -o atp.png components.cif.gz
```

A Chemical Component Dictionary block is drawn as balls and sticks from its
ideal coordinates, with double and triple bonds as two and three sticks.
`--style atoms` gives a space-filling picture, `--hydrogens` keeps the
hydrogens, and every look applies. `--component all --out-dir <dir>` draws
every component of the file.

`--component-coords model` draws the component as it was seen in one
entry (`model_Cartn_*`) instead of its ideal coordinates
(`pdbx_model_Cartn_*_ideal`, the default). Where a block lacks the set
asked for, in any atom, the other set is drawn with a warning; the two
are never mixed. A block with neither cannot be drawn. SDF, MOL2 and XYZ
have one set and ignore the option.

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
- `--smooth-frames 9` draws each frame as the average of nine around it
  (fewer at the ends), after the superposition, to take out thermal
  jitter; a group that spins within the window is drawn shrunk. An even
  number counts as the next odd one, and with `--stride` the neighbours
  are the frames drawn.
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

`--format html` (or an `-o` ending in `.html`) writes the
[viewer](viewer.md) with the structure in it, opening with the options
given: style, look, colours, the view (`--rotate`, `--zoom`, `--pan`) and
`--background`, which its Background control then shows. `--no-shadow`
unticks its Drop shadow. `--background none` gives the page no background
of its own, but a look with its own paper keeps it there. The page also
reads options from its address, so a link can open it on a structure
fetched by its ID: see [Links](viewer.md#links).
