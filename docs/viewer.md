# Viewer

```bash
zdepict view 4hhb.cif.gz
```

opens the structure in the viewer, in the browser; without an input the
viewer waits for a file to be dropped on it. To keep the page or pass it
on, write it instead:

```bash
zdepict -o 4hhb.html 4hhb.cif.gz
```

An `.html` output is one self-contained file that needs no server and no
network. Drag turns the picture, right-drag moves it, the wheel zooms, and
a click names the residue under it.

<details><summary>More on the page and privacy</summary>

- The file holds the page, a WebAssembly build of the same renderer, and
  the structure.
- Shift-drag rolls the picture; Control-drag or two fingers also move it.
- Whoever gets the page gets the data: the bytes of the file it was
  written from, and the frames of a trajectory. For unpublished
  structures, send a picture instead.
- A file opened in the viewer is read in the browser and sent nowhere; the
  page uses the network only to fetch an entry by its ID (see
  [Fetching by ID](#fetching-by-id)), when an ID is typed or a
  [link](#links) names one.

</details>

The bar at the top is a menu:

| Entry | Does |
|---|---|
| Open | Opens a file, or fetches an entry by its ID. |
| Snapshot | Saves the picture as it is. |
| Pick | Names what the pointer is on. |
| Spin | Turns the view. |
| 2D | Holds the view still, to move the labels by hand (see [Labels and 2D](#labels-and-2d)). |
| Reset | Puts the view back (a double-click does too). |
| Clear | Undoes what was done by hand. |
| Save, Style, Look, Colour, View | Open a panel beside the picture. |
| Refresh | Has the moving view find its pace afresh. |

<details><summary>More on the menu</summary>

- What does not fit in one row goes under the dots at its end.
- Open: dropping a file on the page opens it too. An ID may be a PDB
  entry, a component or an AlphaFold model (`fetch 4hhb`, `fetch P69905`
  on the page's command line). An AlphaFold model opens coloured by plddt
  unless Colour by was set to something other than auto.
- Snapshot saves a PNG unless Settings says otherwise.
- Clear undoes painted colours, side chains, the picked residue, the
  chains' own colours and styles, and the residues' own styles.
- A panel goes away when its entry is chosen again. Drag the panel's edge
  to resize it (a double-click there puts it back); the browser remembers
  the width. On a narrow window, as on a phone, the panel is a sheet
  under the picture.
- Style, Look, Colour and View are also tabs at the top of the panel.
- Refresh is set apart at the end; it turns amber, and says how, when the
  view has slowed itself to keep up.

</details>

**Save** writes a picture (PNG, JPEG, WebP or SVG) or a movie (GIF or
MP4), and, at its foot, the `zdepict` command or a link for what is on
show.

<details><summary>More on Save</summary>

- At the top are the name, shape and background; then Picture and Movie,
  each with its own format, settings and Save button, and the size of the
  file's picture (and a movie's frames and seconds).
- **PNG**, **JPEG** and **WebP**: the picture as seen or the whole
  structure fitted to it; one, two or three pixels to each point on the
  page, or a width in pixels; smoothing; and whether to trim the empty
  margin. Copy puts it on the clipboard as a PNG. A JPEG has no clear
  background and takes the page's colour; WebP is on offer where the
  browser can write one.
- **SVG**: a vector drawing from the same direction, fitted to the whole
  structure, with the look, the light and the shadows of the picture as
  shapes ([PNG or SVG](formats.md#png-or-svg)). Groups gathers them by what
  they are, or by chain and ligand to recolour or move one alone.
- **GIF** and **MP4**: the trajectory (from a first to a last frame, by a
  step), a full turn, or a rock of 15 to 90 degrees to either side; a
  turn or rock takes one to eight seconds. The longer side is 480, 720 or
  1080 pixels, at 10 to 30 pictures a second. The MP4 is H.264, encoded by
  the browser (WebCodecs), where the browser can.
- **Shape**: the page's, a ratio (1:1, 4:3, 3:2, 16:9 and the upright
  ones), or a width and height in pixels. Another shape than the page's
  takes the middle of what is seen, shown by a frame over the picture; Fit
  puts the whole structure in it.
- **Name**: the file's name; by default, the name of what is open.
- **Background**: clear, as the page shows it, white, or any colour. A
  background chosen under Colour, or a look's own paper, stays, and an MP4
  has the page's colour where a clear one is asked.
- **Command**: what is on show as a `zdepict` command (the choices that
  are not the usual ones, the view as `--rotate`, `--zoom`, `--pan`, and
  what was done by hand), to make the picture again or of other files.
- **Link**, under Command: a link that opens the page on what is on show
  (see [Links](#links)); Copy link puts it on the clipboard, as the typed
  command `link` does.
- What was last chosen under Save (but not the name or the frames) is
  kept by the browser.

</details>

**Style**, **Look**, **Colour** and **View** hold the drawing controls,
most of them a command-line option of the same meaning. The four are tabs
at the top of the panel.

| Panel | Parts |
|---|---|
| Style | Structure (the styles, as pictures), See-through, Ligands, Waters. |
| Look | The looks, as pictures; Comic dots or Hatching for those looks; Outline; Shading. |
| Colour | Colour by and the palettes, each with its colours; Background; Chains; Spotlight; Rings and copies. |
| View | Orientation, Symmetry, and what is read From the file. |

A panel shows the controls that do something to the picture on show: the
hatch angle comes with the hatch look, Smoothness with a surface. The
arrow beside a part's name appears once something in it was changed, and
puts that part back to how the page opened. Defaults, under each panel,
does so for every setting and leaves the view.

<details><summary>More on Style, Look, Colour and View</summary>

- A control that was changed stays on show while it is, also where it has
  nothing to act on, so one set by a typed command can be found. The
  browser remembers which parts are folded.
- **Structure**: the style, and with a cartoon its helices and (of a
  nucleic acid) bases and Nucleic size `--nucleic-scale`; Tube size
  `--backbone-scale` with a backbone, Smoothness `--surface-smooth` with
  a surface.
- **See-through**, for what is drawn as a surface: the Surface slider
  (`--see-through`) is off at the right. Over is `--over`, and lies on an
  opaque surface too; Over style, Over colour and Over size are
  `--over-style`, `--over-color` and `--over-scale`. Once the slider is
  lower, or Over is given, Within, Ligands over, Glass and Solid chains
  are `--within`, `--ligands-over`, `--glass` and `--solid`. Glass shade,
  Glass rim, Glass ink and Rim colour are `--glass-shade`, `--glass-rim`,
  `--glass-ink` and `--glass-rim-color`. The moving view draws the glass too,
  but for the sticker look, which moves as a draft.
- **Ligands**: how they are drawn, Ligand size `--ligand-scale`, Pocket
  `--pocket`, Links `--links`, Hide `--hide`: a selection, such as
  `:SO4,PEG`, that the commands `hide` and `show` widen and narrow.
- **Waters** `--waters`, and once they are on, Water size `--water-scale`
  (empty for the ligands' size), Waters within `--waters-within`, Waters
  where `--waters-where`, Buried waters only `--waters-buried`.
- **Look**: the looks, each shown on crambin, and the sliders of Outline
  (Outline, Detail, Ink tint) and Shading (Light, Gloss, Shade, Fog, and
  Fill with the chalk, neon and cyber looks) with the drop shadow. Outline
  colour is `--outline-color`. Picking a look sets the sliders to its own
  values, as Preset does; a slider that does nothing in the look is
  greyed.
- **Comic dots**: Dots `--dots`, Dots colour `--dots-color`, Pure dots
  `--dots-pure`. **Hatching**: Hatch angle `--hatch-angle`, Hatch colour
  `--hatch-color`, Hatch paper `--hatch-paper`, Hatch by light
  `--hatch-invert`; the two colours serve the engraving look too, and Hatch
  colour the figures of wagara.
  **Metal** `--metal`, with the metal look, and **Rime** `--rime`, with velvet. Snow, under Shading, is `--snow`.
  **Levels** `--levels`, with the contour and papercut looks. Squares,
  Square width and Square colours, with the pixel and knit looks, are
  `--pixel-columns`, `--pixel-aspect` and `--pixel-colors`.
- **Colour**: the palette is greyed where the colouring does not use it.
  With `bfactor` and `rainbow`, Ramp and Ramp ends are `--ramp` and
  `--ramp-range`.
  Background takes any colour as `custom`, and a page written with
  `--background` opens on it. Ring colours and Copy colours are
  `--ring-colors` and `--copy-colors`, Strand colours `--strand-colors`.
  Light on, Reach and Dim of Spotlight are `--spotlight`,
  `--spotlight-reach` and `--spotlight-dim`.
- **Chains**: a colour and a style (or `hidden`) for each chain, and a
  colour for all. Ids switches the list, and the chain a click names,
  between the file's ids and the authors' (choices made by id are
  dropped).
- **View**: Upright `--upright` and Upright end `--upright-end`, Mirror
  `--mirror` (a drag still turns the way the mouse moves), Centre on
  `--center-on` (still or moving), Assembly `--assembly`, Along axis
  `--along`, Upright axis `--upright-axis`, Secondary `--ss`, Component
  `--component-coords` (of a component), Altloc `--altloc`. Where there is
  no axis of the order asked, the usual view is shown and the corner says
  so.
- The controls of View but Mirror and Centre on, and those of Waters but
  Water size, read the file again.

</details>

**Commands.** The line at the bottom takes typed commands, such as `look
sticker`, `paint /A:10-20 red` or `focus :HEM`; `help` lists them, and
`where fog` shows where a control is. Or press `?` and say what you are
after, such as `transparent` or `save movie`: choose one of what it finds,
and the viewer opens its panel and frames it. An AI
assistant can run them too: see [With an AI assistant](mcp.md).

<details><summary>More on typed commands</summary>

The up arrow recalls what was typed, and `/` goes to the line. A
control's name and a value set it (`look sticker`, `pocket 5`, `gloss
1.5`). Those marked (`off`) also take `off`:

| Command | Option |
|---|---|
| `paint <selection> <colour>` (any CSS colour), `paint off` | `--paint` |
| `sticks <selection>`, `sticks off` | `--sticks` |
| `spotlight <selection>`, `spotlight off`, `spotlightreach 4`, `spotlightdim 0.5` | `--spotlight`, `--spotlight-reach`, `--spotlight-dim` |
| `stylewhere b>=70 surface`, `stylewhere off` (a later one is over an earlier one) | `--style-where` |
| `ligandcolor HEM <colour>`, `ligandcolor HEM off`, `ligandcolor off` | `--ligand-color` |
| `ligandsize`, `watersize 0.5` (`off`), `tubesize 0.4`, `nucleicsize 1.6`, `oversize 2`, `dots 2`, `smoothness 2` | `--ligand-scale`, `--water-scale`, `--backbone-scale`, `--nucleic-scale`, `--over-scale`, `--dots`, `--surface-smooth` |
| `hide <selection>`, `show <selection>`, `show` (all back) | `--hide` |
| `over <selection>`, `overstyle cartoon`, `solid <chains>` | `--over`, `--over-style`, `--solid` |
| `glass white` (`off`), `glassshade 0`, `glassrim 1`, `glassink white` (`off`), `glassrimcolor white` (`off`), `overcolor #ff20c0` (`off`) | `--glass`, `--glass-shade`, `--glass-rim`, `--glass-ink`, `--glass-rim-color`, `--over-color` |
| `upright on`, `waters on` (`off`), `waterswithin 3.5`, `watersburied on` (`off`), `waterswhere within 5 of :HEM` (`off`) | `--upright`, `--waters`, `--waters-within`, `--waters-buried`, `--waters-where` |
| `centeron :HEM` (`off`), `uprightaxis 8` (`off`), `uprightend thick` (`thin`, `off`), `along 5` (`off`), `mirror on` (`off`) | `--center-on`, `--upright-axis`, `--upright-end`, `--along`, `--mirror` |
| `ss compute` (`file`, `auto`), `componentcoords model` (`ideal`), `altloc B` (`off`) | `--ss`, `--component-coords`, `--altloc` |
| `ramp #ffe98a,#d8280c` (`off`), `ramprange 10,60` (`off`) | `--ramp`, `--ramp-range` |
| `strandcolors 5:#d3142a,#ffffff` (`off`) | `--strand-colors` |
| `ringcolors #d04a4a,#c8c8c8` (`off`), `copycolors #d04a4a,#4a7cd0` (`off`) | `--ring-colors`, `--copy-colors` |
| `dotscolor #d0306f`, `dotspure on` (`off`), `hatchcolor navy` (`off`), `hatchpaper white` (`off`), `outlinecolor red` (`off`), `hatchinvert on` (`off`) | `--dots-color`, `--dots-pure`, `--hatch-color`, `--hatch-paper`, `--outline-color`, `--hatch-invert` |
| `hatchangle 30`, `hatchangle A=30,B=120`, `hatchangle chains off` | `--hatch-angle` |
| `levels 12` (`off`), `metal silver`, `rime on` (`off`), `snow #f1f7fd` (`off`) | `--levels`, `--metal`, `--rime`, `--snow` |
| `squares 48` (`off`), `squarewidth 1.3`, `squarecolors #d3142a,#ffffff` (`off`) | `--pixel-columns`, `--pixel-aspect`, `--pixel-colors` |
| `background black` (any CSS colour, or `background auto`) | `--background` |
| `chaincolor A orange` (`off`), `chainstyle B surface` (`hidden`, `off`), `ligandcarbon green` (`off`) | `--chain-color`, `--chain-style`, `--ligand-carbon` |
| `assembly 1` (`off`), `within cartoon` (`off`), `ligandsover on` (`off`), `shadow on` (`off`) | `--assembly`, `--within`, `--ligands-over`, `--no-shadow` |
| `rotate 30,-20,0`, `zoom 2`, `pan 0.1,0` | `--rotate`, `--zoom`, `--pan` |
| `label /A:87`, `label /A:87 = proximal His`, `label :HEM @2,-1.5`, `unlabel /A:87`, `unlabel` | `--label` |
| `labelsize 24` (`auto`), `labelcolor navy` (`off`) | `--label-size`, `--label-color` |
| `legend top-right` (a corner, `x,y`, or `off`), `scalebar auto` (a length, a corner, `x,y`, or `off`) | `--legend`, `--scale-bar`, `--scale-bar-at` |
| `clear`, `defaults`, `preset`, `link`, `help` | |

These move the view, or tell something:

| Command | Does |
|---|---|
| `focus <selection>` | Puts its middle at the middle and enlarges it to fill the page; `focus off` goes back to the whole. |
| `edit on` (`off`) | The 2D mode: see [Labels and 2D](#labels-and-2d). |
| `turn 0,90,0` | Turns the view further, by degrees about the line across, the upright and the line of sight. |
| `reset` | Puts the view back. |
| `spin on`, `play on` (`off`), `frame 10` | Spins the view, plays a trajectory, goes to one frame of it. |
| `where <control>` | Opens the panel a control is in and frames it, until it is used or Escape is pressed: `where fog`, `where look hatch`, `where save format`, `where chain A`. `where` lists every control, `where off` takes the frame away. |
| `help transparent` | Says which controls and commands there are for it. `help` lists the commands. |
| `list` | Names the chains, ligands and assemblies. |
| `residues within 4 of :HEM` | Names the residues of a selection. |

The `?` at the end of the line, or the key, opens a search over the controls
and the commands, with what the mouse and the keys do under it. The arrows
and Enter choose: a control is framed in its panel, and a command is put on
the line to be finished. The words are English.
The `i` beside it says what is open: the file, its chains, residues and
atoms, the residue picked and the trajectory. The corner of the picture
says what is going on: a file being read, a picture being made.

</details>

**Settings**, under the sliders beside them, hold the theme, light or dark
mode, what Snapshot saves, the mouse buttons, and which archive IDs are
fetched from. The browser remembers them.

<details><summary>More on Settings</summary>

- **Theme**: ZBioKit's paper, black and orange for the menus and panels,
  or `simple`, plain greys and a blue. What is behind the picture is the
  same in both.
- **Mode**: light or dark as the system has it, or one of the two always.
- **Snapshot**: a PNG, a JPEG or a WebP; at the screen's own density or at
  one, two or three pixels to a point; on a clear background, the page's
  colour or white.
- **Opens with**: the panel open when the page opens: Style where the
  window is wide enough, one of the four always, or none.
- **Spin**: how fast and which way Spin turns the view.
- **Mouse**: `zdepict` (drag turns, right-drag moves) or `3-button`, as in
  ChimeraX and PyMOL (drag turns, middle-drag moves, right-drag zooms).
- **Fetch from**: RCSB, PDBe or PDBj. RCSB gives BinaryCIF, a fifth of the
  size and read in half the time; the other two give mmCIF.
- **Menu bar**: which entries are on the bar, and in which order.
- **Moving view**: `auto` gives up smoothness or frames where the graphics
  processor cannot keep pace; `full` never does.
- Reset settings puts all of it back, the choices kept under Save too.
- The arrow at the start of the menu bar, or `H`, hides the menu, the
  panel and the line, and brings them back.

</details>

**Moving and playing.** While the view moves, the graphics processor draws
it; at rest the renderer's own picture replaces it. A trajectory or a file
with several models gets a player.

<details><summary>More on moving and playing</summary>

- The moving picture is drawn with WebGL 2, at full size and in the same
  look. The two agree but for the glow of `neon` and `cyber`, which is
  close, and the scraps beside the gaps of `cutout`, which are cleared
  away at rest. The `ascii` look picks each cell's character on the graphics
  processor as the renderer does, and sets it in the renderer's own
  glyphs. The pixel, metal, glaze, lantern, velvet, gingerbread and knit looks, snow, glass in the sticker and ascii looks, `chalk`
  and `neon` with Fill below full, and a browser without WebGL 2 get a
  small stretched draft instead. The Drop shadow box turns off the drop shadow and the contact
  shadows alike.
- A click on a residue or ligand names it (`LYS 139 · chain C`) and
  highlights it; a click on nothing clears that. What is seen at that
  point is picked, so what lies in front hides what is behind. Pick (or
  P) names and circles what the pointer is on before any click.
- With `--trajectory` the page carries the frames. The player is Play (or
  the space bar), a slider, and the arrow keys to step. Frames are
  superposed and reduced to the atoms drawn, to 0.01 A: 250 frames of a
  2,500-atom protein add 3 MB.
- A trajectory file (`.xtc`, `.trr`, `.dcd` or AMBER NetCDF `.nc`) dropped
  on the page, alone or with its structure, plays on the structure that is
  up, whose atoms must come from an mmCIF, BinaryCIF, PDB or `.gro` file. A
  `.prmtop` needs the command line. Molecules that the periodic box has cut
  are [made whole](formats.md#movies). A damaged file plays up to its last
  whole frame.
- A file with several models, such as an NMR ensemble, plays its models.
- A movie from Save is the trajectory that is up, or one full turn of a
  structure that stands still, unless Motion says otherwise.

</details>

`zdepict --format html -o viewer.html` without an input writes an empty
viewer; [viewer.html](viewer.html) is one.

## Labels and 2D

```bash
zdepict view 4hhb.cif.gz --label ':HEM' --legend top-right --scale-bar auto
```

The labels, the legend and the scale bar of the
[command line](view.md#labels) are drawn over the picture, and placed as a
PNG of the page's size places them. Typed commands add them: `label /A:87
= proximal His`, `legend top-right`, `scalebar auto`. As the view turns,
the labels follow what they name.

To finish a figure, choose the pose in 3D, then press **2D** (or `E`, or
type `edit on`). The view holds still, and a dashed box marks each label,
the legend and the scale bar:

- Drag a label to put it elsewhere. It keeps its place as its offset from
  what it names, in letter heights, which Command writes as
  `--label '/A:87@2,-1.5'`.
- Drag the legend or the scale bar anywhere. Its place is the top left of
  its box, in parts of the picture, written as `--legend 0.05,0.4` or
  `--scale-bar-at 0.7,0.9`. `legend top-right` and `scalebar bottom-left`
  put them back in a corner.
- Click a residue or a ligand to label it, and Delete to take off what is
  chosen. Escape lets go of it, and then leaves 2D.
- 2D again (or `E`, or `edit off`) gives the view back to the mouse. The
  labels stay where they were put, beside what they name.

Command writes all of it, so the same figure can be drawn again from the
command line, and a link carries it too.

<details><summary>More on labels in the viewer</summary>

- The page fits the picture to the sphere round the structure, so that its
  scale holds as it turns. Command writes `--steady`, which fits a PNG the
  same way, and the page's size as `--width` and `--height`: that command
  draws the labels where the page has them.
- Snapshot, Save (PNG, JPEG, WebP and SVG) and an assistant's picture have
  the labels painted in. A `--label-size` grows with a picture saved
  larger than the page, as the outline does. A GIF or MP4 has none, as a
  movie from the command line has none.
- On the page the letters are in the browser's Noto Sans, or a sans-serif
  like it; in a PNG they are zdepict's own Noto Sans.
- One label of several residues, as `label :HEM`, is placed for each; a
  drag moves all of them by the same offset.
- The legend and the scale bar may lie under the menu bar or the command
  line: `H` puts those away.

</details>

## Fetching by ID

Open's ID field, the field on the empty page, and the typed command
`fetch` (or `open`) take:

- a PDB ID: `4hhb`, `pdb_00004hhb` or `pdb:4hhb`;
- a chemical component: `ATP`, `HEM`, `A1BJI` or `ccd:ATP`;
- a UniProt accession, for its AlphaFold model: `P69905` or `afdb:P69905`;
- a molecule written as SMILES: `smiles:CCO`, or `smiles2d:CCO` to draw it
  flat, with a name after a space if you like (`smiles:CCO ethanol`);
- ideal B-DNA of a sequence: `dna:GATTACA`, which Add takes as well.

A molecule is made in the page and nothing is sent anywhere, as
[`zdepict` makes it](cli.md#input). Everything else the browser fetches
itself, from these hosts and no other:

| What | Host | File |
| --- | --- | --- |
| PDB entry, Fetch from RCSB (the usual) | `models.rcsb.org`, then `files.rcsb.org` if that fails | `https://models.rcsb.org/4hhb.bcif.gz` (BinaryCIF), else `https://files.rcsb.org/download/4hhb.cif.gz` |
| PDB entry, Fetch from PDBe | `www.ebi.ac.uk` | `https://www.ebi.ac.uk/pdbe/entry-files/download/4hhb.cif` |
| PDB entry, Fetch from PDBj | `data.pdbj.org` | `https://data.pdbj.org/pub/pdb/data/structures/divided/mmCIF/hh/4hhb.cif.gz` |
| Chemical component, whatever Fetch from says | `files.rcsb.org` | `https://files.rcsb.org/ligands/download/ATP.cif` |
| AlphaFold model | `alphafold.ebi.ac.uk` | `https://alphafold.ebi.ac.uk/api/prediction/P69905`, which says where the model of the database's current release is (`cifUrl`, now `.../files/AF-P69905-F1-model_v6.cif`), then that file |

<details><summary>More on fetching</summary>

- A component is drawn alone, as `zdepict` draws a component file. An
  AlphaFold model is also taken as `AF-P69905` or `AF-P69905-F1`.
- Without a prefix the length decides: four characters with a digit first
  (or `pdb_0000` and four) is a PDB entry; one to three, or five, letters
  or digits a component; six or ten a UniProt accession. Anything else,
  such as `HEMX`, is refused before any request.
- SMILES needs no prefix where it has a bracket, `=`, `#` or `@`, as
  `CC(=O)O` has. `CCO` without one is the component of that ID.
- A model whose address is not on `alphafold.ebi.ac.uk` is refused. Each
  host allows a page from any address to read its files
  (`Access-Control-Allow-Origin: *`, checked on 2026-12-10).
- A component is drawn from its ideal coordinates unless Component, under
  Structure, says `model`; where the definition lacks that set, the other
  is drawn and the corner says so.
- While the file comes, the corner says how much has: `fetching 4v9d…
  2.3 MB of 3.5`. Where nothing comes, it says why: `there is no entry
  0zzz in the PDB`, `there is no component ZZZZZ in the Chemical Component
  Dictionary`, `the AlphaFold database has no model of Q00000`, `cannot
  fetch 1crn: the browser is offline`, or `cannot fetch 1crn: no answer
  from files.rcsb.org (offline, or the request was blocked)`.

</details>

## Several structures

Open several files at once, or drop them, and they are drawn together. Add,
beside Fetch, draws an entry together with what is open, and Add files… does
the same with files. Under Structures together, in the same panel, each has
its colour, a tick that shows or hides it, and a × that takes it out. Lay
over the first moves each onto the first, and says how well it fits.

On the typed line:

```text
fetch 4hhb
add 1hho
align
turn #2 0,0,90
move #2 40,0,0
hide #2
show #2
chaincolor *#2 #c8c8c8
paint #2/A:87 red
remove 2
```

<details><summary>More on several structures</summary>

- The first is `#1`, and the numbers of the rest follow the list. Taking one
  out moves those after it up, and what was chosen for their chains with
  them.
- The laying over is that of [`--align`](cli.md#several-structures). Without
  it each structure is where its file has it.
- `turn` and `move` are [`--turn` and `--move`](cli.md#several-structures);
  each adds to what was asked before, and `move #2 off` takes them back.
- `bend ring`, `bend 180` and `bend 0,0 50,20 100,0` are
  [`--bend`](cli.md#a-helix-along-a-curve), for a duplex, a helix or a
  filament, one alone too: a drawing, not a determined structure. `bend #2
  ring` bends the second, and `bend off` makes it straight again.
- The settings of reading (waters, secondary structure) apply to all of
  them, and so does `assembly 1`. `assembly #2 1` is
  [`--assembly '#2=1'`](cli.md#several-structures), of the second alone, and
  `assembly #2 off` takes that back.
- Small molecules and trajectories are drawn alone. What cannot be added is
  left out again, and the corner says why.
- Command writes the others as `--with`, and a link has all the IDs:
  `#id=4hhb,1hho&args=--align`.

</details>

## Links

The part of the page's address after `#` can name a structure, by `id`
or `url`, and the options to show it with, by `args`, so that a link opens
the page on a given view:

```text
viewer.html#id=4hhb&args=--style%20surface%20--look%20hatch
viewer.html#url=%2Ffiles%2F4hhb.cif.gz&args=--look%20sketch
viewer.html#id=afdb%3AP69905&args=--rotate%2030%2C-20%2C0%20--zoom%201.4
viewer.html#id=ccd%3AATP&args=--component-coords%20model
viewer.html#args=--look%20sticker
```

Copy link (Save, then Link), or the typed command `link`, writes such a
link for what is on show.

<details><summary>More on links</summary>

- `id` is an ID as [Fetching by ID](#fetching-by-id) takes it, fetched
  from the archive the page's own Settings name, or several with commas
  between them, [drawn together](#several-structures).
- `url` is a file on the host the page itself is on, by its path
  (`/files/4hhb.cif.gz`, or relative to the page): how a server that
  serves the viewer beside its own files, such as
  [zmine](https://github.com/N283T/zmine), hands one over. The file is
  named as the host's `Content-Disposition` names it, else by the last
  part of the path. An address on another host is refused, as is a `url`
  in a page opened as a file: the page fetches from the archives Settings
  names and from nowhere else. A link has `id` or `url`, not both.
- `args` is options as on the command line, URL-encoded
  (`encodeURIComponent`: a space is `%20`, and `+` is also read as one).
  They are read by the command line's own parser, built into the page:
  the same names, values, quoting (`'...'`, `"..."`, `\`) and messages,
  and nothing in them is run.
- They are parted by `&`, in any order; a link has nothing else.
- The fragment stays in the browser and is not sent to the host. A link
  sets everything: what it does not name is as the page opens without
  one, and Defaults goes back to what the link said. Changing the
  fragment of an open page applies it at once.
- Options about files and output (`-o`, `--output`, `--out-dir`,
  `--inputs`, `--format`, `-t`, `--trajectory`, `--with`, `--component`, `-j`,
  `--list`, `--depth`, `--normals`, the `--where` options, `-h`, `-V`, `-v`) and input paths are
  left out and named under the command line: `Link: left out, as a link
  opens no file and writes none: -o --where-b foo.cif`. The rest of the
  link applies.
- Options the viewer does not have (`--width`, `--height`, `--scale`,
  `--trim`, `--supersample`, `--hydrogens`, `--element-color`, `--smooth`,
  `--lengthwise`, the movie options and a few others)
  are left out, and
  named as `not in the viewer`.
- A link that cannot be read is not followed at all, and the corner and
  the line say why: `Link not followed: its options: invalid value for
  --style: nonsense`, `... unknown option: --bogus`, `... a quote is not
  closed`, `it has foo, and a link takes id, url and args only`, an `id` that
  is not an ID, or one the archive does not have.
- A written link has the ID the structure was fetched by, or the path of
  one fetched by `url` where it is drawn alone, the options
  Command would write but `--width` and `--height`, and the view, to 0.01
  degree and 0.001 of zoom and pan, so it comes back exactly.
- A structure opened from a file cannot go in a link, and the panel says
  so: the link then opens an empty page (or the page's own structure,
  where it was written with one). The trajectory and the picked residue
  are not in a link either.

</details>

## What to expect

The time from opening a link with `#id=...` to the first still picture,
fetch included, on an Apple M2 Max with Chrome, a window of 1200 by 800:

| Entry | Atoms read | File (BinaryCIF, gzip) | First still picture (two runs) | Works |
| --- | ---: | ---: | ---: | --- |
| ATP, a component (`ccd:ATP`) | 31 | 11 KB (mmCIF) | 0.2 to 0.3 s | yes |
| HEM, a component | 43 | 21 KB (mmCIF) | 0.2 s | yes |
| 1crn, crambin | 327 | 16 KB | 0.6 to 0.8 s | yes |
| 4hhb, haemoglobin | 4,558 | 123 KB | 0.7 to 0.8 s | yes |
| 5ec5, assembly 1 | 20,525 | 560 KB | 0.7 to 1.0 s | yes |
| 1aon, GroEL-GroES | 58,870 | 756 KB | 0.9 to 1.1 s | yes |
| 4v9d, two ribosomes | 290,627 | 3.6 MB | 1.3 s | yes |
| 3j3q, HIV-1 capsid | 2,440,800 | 21.8 MB | 4.9 to 6.8 s | yes |
| 1m4x, assembly 1 | (too many) | 125 KB | 0.9 s to the message | no: "too large for the browser: draw it with the zdepict command" |

<details><summary>More on the timings</summary>

- The machine: Apple M2 Max (12 cores, 32 GB), Chrome 158 headless on
  macOS with WebGL 2 on the GPU, from RCSB's BinaryCIF (components:
  mmCIF), on 2026-12-10. The network's share varies.
- A browser gives the page's renderer four gigabytes at most; an assembly
  of many million atoms, such as 1m4x's assembly 1, needs more than that
  to read, and the page says so and stays usable.

</details>
