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

An `.html` output is one self-contained file: the page, a WebAssembly build
of the same renderer, and the structure. It needs no server and no network.
Drag turns the picture, shift-drag rolls it, right-drag (or Control-drag, or
two fingers) moves it, the wheel zooms, and a click names the residue under
it.

Because the structure is inside, whoever gets the page gets the data: the
bytes of the file it was written from, and the frames of a trajectory. For
unpublished structures, send a picture when the coordinates must stay with
you. A file opened in the viewer is read in the browser and sent nowhere; only
fetching an entry by its PDB ID goes to the network, to the archive chosen,
or, for a UniProt accession, to the AlphaFold Protein Structure Database
(see [Fetching by ID](#fetching-by-id) for the hosts). The page asks the
network for nothing until an ID is typed or a [link](#links) that names
one is opened.

The bar at the top is a menu, each entry a picture over its name. It keeps
to one row: what does not fit goes under the dots at its end. Open
opens another file (dropping one on the page does too) or fetches an entry
of the PDB by its ID, from RCSB, PDBe or PDBj as Settings has it, which is
the one thing the page uses the network for (`fetch 4hhb` on the command line of the page does
the same), or the AlphaFold model of a protein by its UniProt accession
(`fetch P69905`; it opens coloured by plddt, its confidence, unless Colour by
was set to something other than auto), Snapshot saves
the picture as it is (a PNG unless Settings says otherwise), Pick names what the pointer is on, Spin turns the
view, Reset puts it back (as a double-click on the picture does), and Clear
undoes what was done by hand: painted colours, side chains, the picked
residue, the chains' own colours and styles, and the residues' own styles. The small picture set apart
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
- **Link**, at the foot of the panel under Command: a link that opens the
  page on what is on show (see [Links](#links)); Copy link puts it on the
  clipboard, as the typed command `link` does.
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
  Ligand size, Tube size, Smoothness and Hide ligands are `--ligand-scale`,
  `--backbone-scale`, `--surface-smooth` and `--hide-ligands` (component
  ids, such as `SO4,PEG`). Upright and Waters are `--upright` and
  `--waters`, Waters within (Angstroms, empty for all) is
  `--waters-within`, Buried waters only is `--waters-buried`, Waters where
  (a selection, empty for all) is `--waters-where`, Upright axis and
  Upright end are `--upright-axis` and `--upright-end`, Secondary is
  `--ss` (auto, file or compute: where helices and strands come from),
  Component is `--component-coords` (ideal or model: which coordinates of a
  chemical component's definition are drawn), and Along axis (an order such as 5, empty for the
  usual view) is `--along`, and Altloc (an id such as B, empty for the
  first) is `--altloc`; they read the file again, as a new assembly
  does. A structure without an axis of that order is shown in the usual
  view, and the corner says so. Water size (empty for the ligands' size)
  is `--water-scale`. Centre on (a selection) is `--center-on`: its centre
  at the middle of the picture, still or moving. Mirror is `--mirror`: the picture flipped left for
  right, a mirror image of the wrong handedness; a drag still turns it
  the way the mouse moves.
- **See-through**: the Surface slider draws the chains whose style is
  surface as glass over the rest, as `--see-through` does; at the right it
  is off. Within, Ligands over, Glass, Over and Solid chains are
  `--within`, `--ligands-over`, `--glass`, `--over` and `--solid`, and are
  greyed while it is off. Glass shade, Glass rim, Glass ink, Rim colour,
  Over colour and Over size are `--glass-shade`, `--glass-rim`,
  `--glass-ink`, `--glass-rim-color`, `--over-color` and `--over-scale`. The
  moving view draws the glass too: what is under it, the glass and what is
  over it, each painted on its own and laid together as the renderer does,
  so that the glass drags as smoothly as an opaque surface. Glass in the
  sticker look is the exception and moves as a draft.
- **Look**: the looks as small pictures, each of the same small protein
  (crambin) in that look, and the sliders (Outline, Detail, Ink tint, Light,
  Gloss, Fill, Shade, Fog, and Dots, `--dots`) with the drop shadow. Dots
  colour, Pure dots, Hatch colour, Hatch paper, Outline colour, Hatch
  angle and Hatch by light are `--dots-color`, `--dots-pure`,
  `--hatch-color`, `--hatch-paper`, `--outline-color`, `--hatch-angle` and
  `--hatch-invert`; the moving view draws them too. Picking a look sets the sliders
  to its own values, as Preset does again. A slider that does nothing in
  the look is greyed.

and Colour two more:

- **Colour**: colouring, palette, background (any colour as `custom`),
  the colour of the ligands' carbon atoms, Ring colours
  (`--ring-colors`, such as `#d04a4a,#c8c8c8`) and Copy colours
  (`--copy-colors`). A page written with `--background` opens on it.
- **Chains**: a colour and a style to pick for each chain (or `hidden`) and
  a colour for all at once. Ids switches the list, and the chain a click
  names, between the file's ids and the authors' (choices made by id are
  dropped, since the other ids name other chains).

Defaults, under either, puts every setting back to how the page opened and
leaves the view.

The line at the bottom takes commands: `paint <selection> <colour>` (any CSS
colour), `sticks <selection>`, `stylewhere <selection> <style>`
(`--style-where`: `stylewhere b>=70 surface`, `stylewhere :1-20 hidden`;
a later one is over an earlier one), `paint off`, `sticks off`,
`stylewhere off`, `clear`, a
control's name and a value (`look sticker`, `pocket 5`, `gloss 1.5`),
`ligandcolor <id> <colour>` (`--ligand-color`; `ligandcolor HEM off`,
`ligandcolor off`), `ligandsize`, `hide <ids>`, `over <selection>`,
`solid <chains>`, `glass white` (`glass off`), `glassshade 0`,
`glassrim 1`, `glassink white` (`glassink off`), `glassrimcolor white`
(`glassrimcolor off`), `overcolor #ff20c0` (`overcolor off`), `oversize 2`,
`tubesize 0.4`, `dots 2`, `smoothness 2`, `upright on`, `waters on`
(`off`), `waterswithin 3.5`, `watersburied on` (`off`), `waterswhere within 5 of :HEM` (`off`),
`centeron :HEM` (`off`), `uprightaxis 8` (`off`), `uprightend thick`
(`thin`, `off`), `ss compute` (`file`, `auto`), `componentcoords model` (`ideal`), `link`, `along 5` (`off`), `dotscolor #d0306f`,
`hatchcolor navy` (`off`), `hatchpaper white` (`off`), `outlinecolor
red` (`off`), `watersize 0.5`
(`off`), `altloc B` (`off`), `ringcolors #d04a4a,#c8c8c8` (`off`),
`copycolors #d04a4a,#4a7cd0` (`off`), `dotspure on` (`off`),
`hatchinvert on` (`off`), `mirror on` (`off`), `hatchangle 30`, `hatchangle A=30,B=120`
(`--hatch-angle` by chain; `hatchangle chains off`), `background black`
(any CSS colour, or `background auto`), `preset` and `help`; the up arrow recalls what was typed and `/` goes to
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
- **Fetch from**: the archive a PDB ID is fetched from: RCSB, PDBe or PDBj.
  RCSB gives BinaryCIF, which is a fifth of the size and reads in half the
  time; the other two give mmCIF.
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
  pixel look, glass in the sticker look, the chalk and neon looks with Fill
  below full, and a browser without WebGL 2, get a small stretched draft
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
viewer; [viewer.html](viewer.html) is one.

## Fetching by ID

Open's ID field, the field on the empty page, and the typed command
`fetch` (or `open`) take:

- a PDB ID, `4hhb`, also as `pdb_00004hhb` or `pdb:4hhb`;
- a chemical component of the PDB's Chemical Component Dictionary, drawn
  alone as `zdepict` draws a component file: `ATP`, `HEM`, `A1BJI`, also
  as `ccd:ATP`;
- a UniProt accession, for its AlphaFold model: `P69905`, also as
  `AF-P69905`, `AF-P69905-F1` or `afdb:P69905`.

Without a prefix the length says which, and the ID field's hint says the
same: four characters, the first a digit, or `pdb_0000` and four, is a PDB
entry; one to three, or five, letters or digits is a component; six or ten
is a UniProt accession (AlphaFold DB's own names, `AF-...`, are taken too).
No ID is two of these. Anything else, such as `HEMX`, is refused with that
rule, before any request; `pdb:`, `ccd:` and `afdb:` say which outright.

The browser fetches the file itself, from these hosts, and from no other:

| What | Host | File |
| --- | --- | --- |
| PDB entry, Fetch from RCSB (the usual) | `models.rcsb.org`, then `files.rcsb.org` if that fails | `https://models.rcsb.org/4hhb.bcif.gz` (BinaryCIF), else `https://files.rcsb.org/download/4hhb.cif.gz` |
| PDB entry, Fetch from PDBe | `www.ebi.ac.uk` | `https://www.ebi.ac.uk/pdbe/entry-files/download/4hhb.cif` |
| PDB entry, Fetch from PDBj | `data.pdbj.org` | `https://data.pdbj.org/pub/pdb/data/structures/divided/mmCIF/hh/4hhb.cif.gz` |
| Chemical component, whatever Fetch from says | `files.rcsb.org` | `https://files.rcsb.org/ligands/download/ATP.cif` |
| AlphaFold model | `alphafold.ebi.ac.uk` | `https://alphafold.ebi.ac.uk/api/prediction/P69905`, which says where the model of the database's current release is (`cifUrl`, now `.../files/AF-P69905-F1-model_v6.cif`), then that file |

The page asks the database for the model's address rather than writing a
version into it, so a new release of the database needs no new page; a
model whose address is not on `alphafold.ebi.ac.uk` is refused. Each of
these hosts allows a page from any address to read its files
(`Access-Control-Allow-Origin: *`, checked on 2026-12-10 from a page on
`http://localhost`). A request goes out only when an ID is typed or a link
names one; a file opened from the computer or dropped on the page is read
in the browser and sent nowhere, and the page works without a network.

A component is drawn from its ideal coordinates unless Component, under
Structure, says `model` (`--component-coords`); where the definition lacks
the set asked for, the other is drawn and the corner says so.

While the file comes, the corner says how much has: `fetching 4v9d… 2.3 MB
of 3.5`. Where nothing comes, it says why: `there is no entry 0zzz in the
PDB`, `there is no component ZZZZZ in the Chemical Component Dictionary`,
`the AlphaFold database has no model of Q00000`, `cannot fetch 1crn:
the browser is offline`, or, where the request got no answer at all,
`cannot fetch 1crn: no answer from files.rcsb.org (offline, or the request
was blocked)`; a browser does not tell a page which of the two it was.

## Links

The part of the page's address after `#` can name a structure and the
options to show it with, so that a link opens the page on a given view:

```text
viewer.html#id=4hhb&args=--style%20surface%20--look%20hatch
viewer.html#id=afdb%3AP69905&args=--rotate%2030%2C-20%2C0%20--zoom%201.4
viewer.html#id=ccd%3AATP&args=--component-coords%20model
viewer.html#args=--look%20sticker
```

- `id` is an ID as [Fetching by ID](#fetching-by-id) takes it, and the
  page fetches it as Open would, from the archive its own Settings name.
- `args` is options written as on the command line, encoded as a URL
  encodes text (`encodeURIComponent`: a space is `%20`, `+` is also read
  as a space). They are read by the command line's own parser, built into
  the page's renderer: the same names, values, quoting (`'...'`,
  `"..."`, `\`) and messages as `zdepict` itself, and nothing in them is
  run. The view is `--rotate`, `--zoom` and `--pan`, as the page's Command
  writes them.
- The two are parted by `&`, in either order; a link has nothing else.

The fragment is not sent to the host the page is on: the address after
`#` stays in the browser. A link sets everything: what it does not name is
as the page opens without one, and Defaults goes back to what the link
said. Changing the fragment of an open page (`location.hash`, or a link to
the same page) applies the new one at once.

What a link cannot do it says, under the command line:

- Options about files and output (`-o`, `--output`, `--out-dir`,
  `--inputs`, `--format`, `-t`, `--trajectory`, `--component`, `-j`,
  `--list`, the `--where` options, `-h`, `-V`, `-v`) and input paths are
  left out, and named: `Link: left out, as a link opens no file and
  writes none: -o --where-b foo.cif`. The rest of the link applies.
- Options the viewer does not have (`--width`, `--height`, `--scale`,
  `--trim`, `--supersample`, `--hydrogens`, `--element-color`, `--smooth`,
  `--lengthwise`, the movie options and a few others) are left out, and
  named as `not in the viewer`.
- A link that cannot be read is not followed at all, and the corner and
  the line say why: `Link not followed: its options: invalid value for
  --style: nonsense`, `... unknown option: --bogus`, `... a quote is not
  closed`, `it has foo, and a link takes id and args only`, an `id` that
  is not an ID, or one the archive does not have.

Copy link (Save, then Link), or the typed command `link`, writes such a
link for what is on show: the ID it was fetched by, the options Command
would write but `--width` and `--height` (the size is the window's), and
the view. A structure opened from a file on the computer cannot go in a
link, and the panel says so: the link then has the options and the view
only, and opens an empty page (or this page's own structure, where the
page was written with one, as `zdepict -o 4hhb.html 4hhb.cif.gz` writes
it). The trajectory and the picked residue are not in a link either.

The view comes back as exact as Command writes it: the turn as angles
about x, y and z to 0.01 degree, and zoom and pan to 0.001, which is
closer than a pixel. Reading a link with the turn the page wrote, the page
gives the same `--rotate` back.

## What to expect

The time from opening a link with `#id=...` to the first still picture,
fetch included, on one machine: Apple M2 Max (12 cores, 32 GB), Chrome
158 headless (`--headless=new`) on macOS, with WebGL 2 on the graphics
processor (ANGLE on Metal, not a software renderer), from RCSB's
BinaryCIF (components: mmCIF) over this machine's network, a window of 1200 by 800, on 2026-12-10.
The network's share varies.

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

A browser gives the page's renderer four gigabytes at most; an assembly of
many million atoms, such as the capsid of 1m4x's assembly 1, needs more than
that to read, and the page says so and stays usable.
