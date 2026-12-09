# zdepict

Pictures of biomolecular structures and small molecules. zdepict reads
a structure (PDBx/mmCIF, BinaryCIF, PDB format or GROMACS `.gro`) or a small
molecule (a Chemical Component Dictionary block, SDF or molfile, MOL2 or
XYZ) and writes a 2D picture of it as PNG or SVG, a movie of it
turning or of a trajectory playing (GIF, APNG, MP4, WebM), or a
self-contained HTML viewer that turns it with the mouse. The pictures are for
looking at, not for measuring: shapes are simplified where that makes them
read better.

zdepict is part of ZBioKit and is written in Zig. The library has no
dependencies; the command-line program uses
[ztraj](https://github.com/N283T/ztraj) to read trajectories.

| | | |
|---|---|---|
| ![4hhb](docs/gallery/4hhb-cartoon.png) | ![4hhb sketch](docs/gallery/4hhb-sketch.png) | ![4hhb residues](docs/gallery/4hhb-residues.png) |
| `4hhb` | `--look sketch` | `--style residues` |
| ![2rh1](docs/gallery/2rh1-rainbow.png) | ![1gfl](docs/gallery/1gfl-ss.png) | ![1ehz](docs/gallery/1ehz-trna.png) |
| `2rh1` | `1gfl --color ss` | `1ehz` |
| ![1aon](docs/gallery/1aon-groel.png) | ![1stm](docs/gallery/1stm-capsid.png) | ![3j3q](docs/gallery/3j3q-hiv-capsid.png) |
| `1aon --palette earth` | `1stm --assembly 1` | `3j3q --palette earth` (2.4 million atoms) |
| ![comic](docs/gallery/4hhb-comic.png) | ![hatch](docs/gallery/1igt-hatch.png) | ![blueprint](docs/gallery/6vxx-blueprint.png) |
| `--look comic` | `1igt --look hatch` | `6vxx --look blueprint` |
| ![chalk](docs/gallery/4hhb-chalk.png) | ![neon](docs/gallery/1ehz-neon.png) | ![pixel](docs/gallery/4hhb-pixel.png) |
| `--look chalk` | `1ehz --look neon` | `--look pixel` |
| ![ATP](docs/gallery/ccd-atp.png) | ![HEM](docs/gallery/ccd-hem.png) | ![caffeine](docs/gallery/ccd-caffeine-atoms.png) |
| `--component ATP` | `--component HEM` | `--component CFF --style atoms` |
| ![glycans](docs/gallery/6vxx-glycans.png) | ![turn](docs/gallery/4hhb-turn.gif) | ![trajectory](docs/gallery/1l2y-trajectory.gif) |
| `6vxx --zoom 2.4`: glycans and disulfides | `-o 4hhb.gif` | `-o 1l2y.gif -t 1l2y.xtc 1l2y.pdb` |
| ![models](docs/gallery/1l2y-models.gif) | | |
| `1l2y --models`: an NMR ensemble | | |

Every picture in [docs/gallery](docs/gallery) is made by
[scripts/gallery.sh](scripts/gallery.sh).

## Build

Requires Zig 0.17.1.

```bash
zig build -Doptimize=ReleaseFast
```

```bash
zig build test
```

## Use

```bash
zdepict -o 4hhb.png 4hhb.cif.gz
```

The format follows the output file's extension. The same input and options
always give the same bytes.

```text
Usage: zdepict [options] <input>...

Draws biomolecular structures and small molecules as 2D images.
Input is PDBx/mmCIF, BinaryCIF, PDB format or GROMACS .gro for a
structure, and a Chemical Component Dictionary file, SDF or molfile,
MOL2 or XYZ for a small molecule; any of them may be compressed with
gzip or Zstandard. The format is told from the content.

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
      --background <hex>  Background colour such as '#ffffff'
                          (default: transparent, or the look's own)

What to draw:
      --assembly <id>     Draw this biological assembly instead of the
                          deposited coordinates
      --component <id>    Draw this chemical component of a dictionary
                          file, or 'all' for every one (default: the
                          first)
      --hydrogens         Keep the hydrogens of a small molecule

Drawing:
      --style <name>      auto, cartoon, backbone, putty, sticks, balls,
                          atoms, residues or surface (default: auto;
                          auto draws very large structures coarser).
                          backbone is one tube per chain, putty the
                          same tube made thicker where B-factors are
                          higher, sticks and balls draw every atom's
                          bonds, surface the molecular surface.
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
                          'A=#d04a4a,B=#4a7cd0'.
      --chain-style <id>=<name>
                          Draw a chain in a style of its own, or not at
                          all with 'hidden', such as 'A=surface' or
                          'A=sticks,C=hidden'
      --chain-ids <name>  label or auth: which id those two and a
                          selection name a chain by, the file's own
                          (label_asym_id, the default) or the authors'
                          (auth_asym_id, the one papers use). A PDB
                          file has one id.
      --sticks <selection>
                          Draw the side chains of these residues, such
                          as '/A:57,102,195' or 'within 5 of :HEM'
      --paint <selection>=<hex>
                          Colour these residues, over any colouring,
                          such as '/A:10-20=#d04a4a'. May be given
                          several times; a later one is over an
                          earlier one.
                          A selection is /chain, :number, :from-to or
                          :NAME, @atom, joined as in '/A:10-20@CA';
                          all, protein, nucleic, polymer, ligand, ion
                          or hetero; 'within <A> of <selection>'; and
                          ~ (not), & (and), | (or) with parentheses.
      --ligand-carbon <hex>
                          Colour of the ligands' carbon atoms
                          (default: grey)
      --ligands <name>    auto, sticks, spheres or none
      --links <name>      Bonds between residues, from struct_conn: all,
                          covalent (no metal coordination) or none
                          (default: all)
      --pocket <A>        Draw the side chains of the residues this many
                          A or nearer to a ligand, such as 4 (default:
                          0, none)
      --smooth <n>        Loop smoothing passes, 0-8 (default: 1)
      --reassign-ss       Assign helices and strands from geometry even
                          when the entry records them
      --rotate <x,y,z>    Turn the automatic view by these degrees about
                          the picture's x, y and z axes, in that order
      --zoom <factor>     Enlarge about the centre (default: 1)
      --pan <x,y>         Move the picture right and down by these parts
                          of its width and height, such as 0.1,-0.05
                          (default: 0,0)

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
      --detail <0.1-10>   How readily a step in depth is inked: 2 draws
                          lines at half the step, 0.5 at twice it
                          (default: 1)
      --ink-tint <0-1>    How much an outline takes the colour of what
                          it outlines; 0 is plain dark ink (default:
                          0.45)
      --contrast <0-4>    Depth of the shading by light: 0 is flat
                          colour, 1 the look's own (default: 1)
      --gloss <0-5>       Strength of the highlight; 0 is matt
                          (default: 1)
      --no-shadow         No drop shadow
      --occlusion <0-3>   Contact shadows: darkens what lies behind its
                          surroundings; 0 for none (default: 1)
      --fog <0-1>         Depth fade (default: 0.3)
      --supersample <n>   Antialiasing factor, 1-4 (default: 3)
      --colors <n>        Palette size, 2-256, or 0 for full colour
                          (default: 256; a palette makes a smaller file)

  -v, --verbose           Report what was drawn on standard error
  -h, --help              Show this help
  -V, --version           Show the version

Exit status: 0 on success, 1 if any input cannot be read or drawn,
2 on a usage error.
```

### Input

- PDBx/mmCIF text, BinaryCIF and the legacy PDB format are told apart by
  their content, not by the file name. Any of them may be compressed with
  gzip or Zstandard.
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

### Styles

- `cartoon`: helices as ribbons, strands as arrows, coil and nucleic acid
  backbone as tubes with a rod per base, ligands as ball and stick.
  `--helix cylinder` draws each helix as a straight cylinder along its
  axis instead, and the loops either side run to the middle of its ends. `--nucleic slabs` draws a flat box over each base, and
  `--nucleic rings` fills the sugar and the rings of each base; both need
  the atoms of the base and fall back to the rod without them. An SVG
  always draws the rod.
- `backbone`: one smooth tube along each chain, whatever its secondary
  structure.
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
  It is not the solvent-excluded surface. The grid it is sampled on is
  0.8 A, coarser for very large structures. Each patch has the colour of
  the atom nearest it, so every colouring applies; `element` colours it by
  atom. In an SVG the surface is its faces toward the reader in two
  tones, with ink along its outline and where two chains meet, on a
  coarser grid (1.2 A, more for large structures) to keep the file near
  1 to 2 MB.

`--chain-style A=surface,C=hidden` draws single chains in a style of their
own, or leaves them out; the rest keep `--style`. Ligands are drawn as
before, also those beside a hidden chain.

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

### Selections

`--sticks <selection>` draws the side chains of the residues it names, as
`--pocket` does for those around the ligands, and `--paint
<selection>=<hex>` colours residues over any colouring (in a cartoon the
ribbon, on a surface the patch, of sticks the carbon atoms). `--paint` may
be given several times; a later one is over an earlier one.

```sh
zdepict 4hhb.cif --chain-ids auth \
  --sticks 'within 4.5 of /A:HEM & protein' \
  --paint '/A:58,87=#e0a020' --paint '/A:HEM=#30a060'
```

A selection is written much as in ChimeraX:

| | |
|---|---|
| `/A`, `/A,B` | chains, by the ids `--chain-ids` chooses |
| `:10`, `:10-20`, `:10,15,20-30` | residues by number: `auth_seq_id`, the one papers use, or `label_seq_id` where there is no other |
| `:HEM`, `:ALA,GLY` | residues by component id |
| `@CA`, `@N,CA,C` | atoms by name |
| `/A:10-20@CA` | the three together, each narrowing the one before |
| `all`, `protein`, `nucleic`, `polymer` | |
| `ligand`, `ion`, `hetero` | a hetero group of several atoms, of one atom, either |
| `within 4 of <selection>` | every residue with an atom 4 A or nearer to it, its own residues included |
| `~x`, `x & y`, `x \| y`, `( )` | not, and, or (also as words), binding in that order |

Water and hydrogen are not read and are never selected. In an mmCIF file a
ligand has a `label_asym_id` of its own, so `/A:HEM` finds the haem of
chain A only with `--chain-ids auth`. What is drawn or coloured is always
whole residues, whatever atoms the selection names.

### Colours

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

`--palette colorblind` is Okabe and Ito's set. `--chain-color A=#d04a4a`
gives one chain a colour of its own, over any colouring, and
`--ligand-carbon` colours the carbon atoms of the ligands.

### Looks (PNG)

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
  fills the gaps inside it. Without `--background` everything outside the
  border is transparent, so the picture drops onto any slide; a small
  `--width` and `--height` make an icon.
- `silhouette`: flat shapes. Every body (a chain of a surface, a stretch
  of chain in a cartoon, a ligand) is its plain colour with ink only
  around it, and `--color auto` is one colour a chain. It suits
  `--style surface` and `atoms` best.

  | ![sticker](docs/gallery/4hhb-sticker.png) | ![silhouette](docs/gallery/4hhb-silhouette.svg) |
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

`sticker` and `silhouette` are the two looks an SVG has as well:

- `--look sticker` puts the same white border, as one path, behind the
  usual SVG drawing, with a plain darker copy of it for a shadow
  (`--no-shadow` leaves that out).
- `--look silhouette` writes the shapes themselves: one smooth path per
  body, traced from the picture, in the mean of the body's colours. A
  surface of haemoglobin is six paths and under 50 kB; `--outline` sets the
  line's width.

`hatch`, `blueprint`, `chalk` and `neon` bring their own background;
`--background` replaces it.

### View

The view is chosen from the shape: the structure is laid with its longest
extent across the picture and its thinnest toward the reader. `--rotate
x,y,z` turns that view by degrees about the picture's axes and `--zoom`
enlarges it about the centre.

### Chemical components

```bash
zdepict --component ATP -o atp.png components.cif.gz
```

A Chemical Component Dictionary block is drawn as balls and sticks from its
ideal coordinates, with double and triple bonds as two and three sticks.
`--style atoms` gives a space-filling picture, `--hydrogens` keeps the
hydrogens, and every look applies. `--component all --out-dir <dir>` draws
every component of the file.

### Many files

```bash
zdepict --out-dir pictures --width 400 --height 300 entries/*.cif.gz
```

With `--out-dir` each input becomes `<name>.<format>` in that directory,
drawn on all processors (`--jobs` to change that). `--inputs <file>` reads
the list of inputs from a file. An input that fails is reported and the rest
go on; the exit status is 1 if any failed.

### Viewer

```bash
zdepict -o 4hhb.html 4hhb.cif.gz
```

An `.html` output is one self-contained file: the page, a WebAssembly build
of the same renderer, and the structure. It needs no server and no network.
Drag turns the picture, shift-drag rolls it, right-drag (or Control-drag, or
two fingers) moves it, the wheel zooms, and a click names the residue under
it.

The bar at the top is a menu, each entry a picture over its name. It keeps
to one row: what does not fit goes under the dots at its end. Open
opens another file (dropping one on the page does too), Snapshot saves
the picture as it is (a PNG unless Settings says otherwise), Pick names what the pointer is on, Spin turns the
view, Reset puts it back (as a double-click on the picture does), and Clear
undoes what was done by hand: painted colours, side chains, the picked
residue, and the chains' own colours and styles. The small picture set apart
at the end is Refresh: it has the moving view find its pace afresh, and
when the view has slowed itself to keep up it turns amber and says how.

Save, Style and Colour each bring a panel up beside the picture, and put it
away when chosen again; the picture has the page to itself otherwise.
Dragging the panel's edge makes it wider or narrower (a double-click there
puts it back), and the browser remembers the width.

Save has what a picture and a movie share at the top (the name, the shape
and the background), then Picture and Movie below it, each with its own
format, settings and Save button. Each says how large the file's picture
will be and, for a movie, how many frames and seconds:

- **PNG**, **JPEG** and **WebP**: the picture as seen or the whole structure fitted to it; one,
  two or three pixels to each point of the picture on the page, or a width
  in pixels; how much it is smoothed; and whether the empty margin is
  trimmed. Copy puts it on the clipboard, as a PNG, instead of in a file. Command,
  at the foot of the panel, writes what is on show as a `zdepict` command:
  the choices that are not the usual ones, the view (`--rotate`, `--zoom`,
  `--pan`) and what was done by hand, to make the picture again or of
  other files in the same way.
  A JPEG has no clear background and takes the page's colour; WebP is on
  offer where the browser can write one.
- **SVG**: a vector drawing from the same direction, fitted to the whole
  structure.
- **GIF** and **MP4**: the trajectory played (from a first to a last frame,
  by a step), a full turn, or a rock to either side by 15 to 90 degrees; a
  turn or a rock takes one to eight seconds. The longer side is 480, 720 or
  1080 pixels and the rate 10 to 30 pictures a second. The MP4 is H.264,
  encoded by the browser (WebCodecs), and is on offer where the browser can
  do that.
- **Shape**: the page's, a ratio (1:1, 4:3, 3:2, 16:9 and the upright
  ones), or a width and a height in pixels. A picture of another shape than
  the page's takes the middle of what is seen; a frame over the picture
  shows which part, with the rest dimmed, and Fit puts the whole
  structure in it.
- **Name**: what the file is called; the name of what is open otherwise.
- **Background**: clear, as the page shows it, white, or any colour. A
  background chosen under Colour, or a look's own paper, stays, and an MP4
  has the page's colour where a clear one is asked.

Style has two parts:

- **Structure**: style, helices, bases, ligands, links, pocket, assembly.
- **Look**: the looks as small pictures of what is open, from where it is
  seen (names alone where the structure is too large to draw thirteen
  times), and the sliders (Outline, Detail, Ink tint, Light,
  Gloss, Shade, Fog) with the drop shadow. Picking a look sets the sliders
  to its own values, as Preset does again. A slider that does nothing in
  the look is greyed.

and Colour two more:

- **Colour**: colouring, palette, background (any colour as `custom`) and
  the colour of the ligands' carbon atoms.
- **Chains**: a colour and a style to pick for each chain (or `hidden`) and
  a colour for all at once. Ids switches the list, and the chain a click
  names, between the file's ids and the authors' (choices made by id are
  dropped, since the other ids name other chains).

Defaults, under either, puts every setting back to how the page opened and
leaves the view.

The line at the bottom takes commands: `paint <selection> <colour>` (any CSS
colour), `sticks <selection>`, `paint off`, `sticks off`, `clear`, a
control's name and a value (`look sticker`, `pocket 5`, `gloss 1.5`),
`preset` and `help`; the up arrow recalls what was typed and `/` goes to
the line. The `?` at its end lists what the mouse and the keys do, and the
`i` beside it says what is open: the file, its chains, residues and atoms,
the residue picked and the trajectory. The corner of the picture says
only what is going on: a file being read, a picture being made.

The gear beside them opens Settings, which the browser remembers:

- **Theme**: ZBioKit's paper, black and orange for the menus and panels,
  or `simple`, plain greys and a blue. What is behind the picture is the
  same in both.
- **Mode**: light or dark as the system has it, or one of the two always.
- **Snapshot**: what the Snapshot button saves: a PNG, a JPEG or a WebP; at
  the screen's own density or at one, two or three pixels to a point; on a
  clear background, the page's colour or white.
- **Opens with**: the panel that is open when the page opens: Style where
  the window is wide enough, Style always, or none.
- **Spin**: how fast and which way Spin turns the view.
- **Mouse**: `zdepict` (drag turns, right-drag moves) or `3-button`, as in
  ChimeraX and PyMOL (drag turns, middle-drag moves, right-drag zooms).
- **Menu bar**: which entries are on the bar, and in which order: untick one
  to take it off, drag one by its dots to move it.
- **Moving view**: `auto` gives up smoothness or frames where the graphics
  processor cannot keep pace; `full` never does.

What was last chosen under Save (the formats, the shape, the sizes, the
background and so on, but not the name or the frames) is kept as well.
Reset settings puts all of it back.

The arrow at the start of the menu bar, or `H`, puts the menu, the panel
and the line away so that the picture has the page, and brings them back.

- While the view moves (dragging, zooming, spinning, playing) the picture
  is drawn by the graphics processor with WebGL 2, at full size and in the
  same look; when it comes to rest the renderer's own picture replaces it.
  The two agree but for the glow of the neon look, which is close. The
  Drop shadow box turns off the drop shadow and the contact shadows alike. The
  pixel look, and a browser without WebGL 2, get a small stretched draft
  from the renderer instead.
- A click on a residue or a ligand names it (`LYS 139 · chain C`) and
  highlights it; a click on nothing clears that. It is what is seen at
  that point that is picked: what lies in front hides what is behind, and
  a gap shows what is behind it. Pick (or the P key) names and circles
  what the pointer is on before any click.
- With `--trajectory` the viewer carries the frames too and gets a player:
  Play (or the space bar), a slider, and the arrow keys to step. The frames
  are superposed and reduced to the atoms that are drawn, positions to
  0.01 A: 250 frames of a 2,500-atom protein add 3 MB to the page.
- A trajectory file (`.xtc`, `.trr` or `.dcd`) dropped on the page, alone or
  together with its structure, plays on the structure that is up. The page
  reads it itself, with ztraj's readers, and the atoms must be those of an
  mmCIF, BinaryCIF, PDB or `.gro` file; AMBER NetCDF and `.prmtop` need the
  command line. A file that is cut off or damaged plays up to its last
  whole frame.
- A file with several models, such as an NMR ensemble, plays its models.
- A movie from Save is the trajectory that is up, or one full turn of a
  structure that stands still, unless Motion says otherwise.

`zdepict --format html -o viewer.html` without an input writes an empty
viewer; [docs/viewer.html](docs/viewer.html) is one.

### Movies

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

### PNG or SVG

PNG is the default because it is smaller and looks the same everywhere. For
`4hhb` at 640x480 the PNG is about 70 kB and the SVG 437 kB. SVG scales
without loss and can be edited, but its ribbons are flat and it has no
shading, shadows or looks.

## Speed

On an Apple M2 Max (12 cores), ReleaseFast, 800x600 PNG:

| Input | Time |
|---|---|
| `4hhb` (4558 atoms) | 0.20 s |
| `3j3q` (2.4 million atoms) | 1.9 s |
| 40 entries at 400x300, `--out-dir` | 0.30 s (2.3 s with `--jobs 1`) |
| all 49,549 drawable components at 256x256 | 185 s |
| `4hhb` turning, 72 frames at 480x360, GIF | 1.1 s |
| 250 frames of a 5,000-atom trajectory at 640x480, MP4 | 2.6 s |

## How it draws

1. `src/structure.zig` holds what a drawing needs from an entry and reads it
   from mmCIF with a tokenizer of its own (`src/cif.zig`); `src/bcif.zig` and
   `src/pdb.zig` feed the same builder from the other formats, and
   `src/compound.zig` reads chemical components. The definitions and edge
   cases are at the top of each file.
2. `src/secondary.zig` assigns helices and strands from CA positions when the
   entry records none, as predicted models often do not.
3. `src/orient.zig` picks the view.
4. `src/ribbon.zig` turns each chain into a smooth path with a width
   direction; both painters use it.
5. For PNG, `src/solid.zig` draws solid geometry into a depth buffer
   (`src/raster.zig`) that keeps the depth, normal, colour and object of each
   pixel, and `src/paint.zig` derives shading, ink, shadows and fog from
   those buffers. `src/quantize.zig` reduces the result to a palette and
   `src/png.zig` writes it.
6. For SVG, `src/scene.zig` makes flat primitives and `src/svg.zig` paints
   them far to near, merging primitives that continue each other.
7. The viewer is `src/wasm.zig` (the renderer's WebAssembly exports) and
   `src/viewer/viewer.html`, put together by `src/html.zig`. The page runs
   the renderer in a worker. While the view moves it draws the geometry the
   renderer recorded (`src/mesh.zig`) with WebGL 2, in shaders that follow
   `src/paint.zig`, and falls back to a small draft from the renderer.
8. Movies are `src/movie.zig`, part of the program and not of the library:
   it reads frames with ztraj, superposes them (`src/fit.zig`), draws them on
   all processors and passes them to `src/gif.zig`, the APNG writer in
   `src/png.zig`, or `ffmpeg`. The viewer has no files to open, so it hands
   ztraj's XTC, TRR and DCD readers the bytes it was given (`src/wasm.zig`).

## Limits

- The first model is drawn, with the first alternate location of each
  residue. Water is left out, and so is hydrogen except in chemical
  components.
- Secondary structure assigned from geometry uses CA distances only. It is
  good enough to draw and should not be quoted.
- Ligands inside an entry are bonded from the entry's `chem_comp_bond`,
  with bond orders, where it has that category (current wwPDB mmCIF and
  BinaryCIF do). Otherwise, and always for PDB format, bonds are inferred
  from distances and drawn single.
- Bonds between residues (glycan linkages, covalent ligands, disulfides,
  metal coordination) come from `struct_conn`, with the side chain of a
  polymer residue they end on; `--links` chooses which. In PDB format they
  come from `LINK` and `SSBOND`, where a `LINK` counts as coordination when
  one of its atoms is a metal. `struct_conn` is not read when it comes
  after `atom_site`.
- Molecules a trajectory breaks across periodic boundaries are not made
  whole.
- Of trajectory files the viewer reads XTC, TRR and DCD (without fixed
  atoms) itself; the other formats need the command line.
- BinaryCIF is read for entries, not for chemical components.
- In SVG, painting is by depth order, so two ribbons that pass through each
  other's depth range can be layered wrongly where they cross.

## License

zdepict is licensed under the [MIT License](LICENSE). The code it includes
from other projects, and their licences, are listed in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md); a viewer page carries the
same notices in a comment at its top, so a page can be passed on as it is.
Pictures and movies made with zdepict are yours.
