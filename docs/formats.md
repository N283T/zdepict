# Formats and movies

What zdepict writes: pictures, movies, turntables for a web page and the viewer.

## PNG or SVG

PNG is the default because it is smaller and looks the same everywhere.
SVG scales without loss and can be edited in a drawing program.

```bash
zdepict 4hhb.cif.gz -o 4hhb.svg               # as the PNG, in shapes
zdepict 4hhb.cif.gz --svg chains -o 4hhb.svg  # a group for each chain and ligand
zdepict 4hhb.cif.gz --svg plain -o 4hhb.svg   # flat shapes, a smaller file
```

An SVG is the picture a PNG is, in nearly every look and with `--see-through`: its
light, contact shadows, drop shadow, highlights, lines and depth fade are
shapes, sharp at any size, and so are the dots of `comic`, the lines of
`hatch`, the glow of `neon` and the squares of `pixel`. `--svg plain` draws
flat ribbons and tubes with an outline instead, without shading or shadows.
`metal`, `glaze`, `lantern`, `velvet`, `gingerbread` and `knit` are of pixels alone and have no SVG.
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
  size in mm (see [Print size](view.md#print-size)).

</details>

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
| `--cameras path.txt` | A frame for each [camera of a list](view.md#many-cameras), in place of a turn. |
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
- `-o md.html -t md.xtc md.pdb` writes a [viewer](#the-viewer-page) that
  plays the trajectory.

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
- A `spin-3d` has no `pixel`, `metal`, `glaze`, `lantern`,
  `velvet`, `gingerbread`, `knit` and `ascii` looks, no glass in the `sticker`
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
