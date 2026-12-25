# View and labels

Where the structure is seen from, how large it is drawn, and what is written on it.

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
| `--cameras file` | Draws a [picture for each camera](#many-cameras) of a list. |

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
  takes its turn alone. `-v` says which `--camera` a picture was drawn
  with, whatever chose its view, to draw another file from there.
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

## Several views

`--views` draws one structure from several sides at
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

## Many cameras

`--cameras` reads a list of views and draws them in one run, for a
fly-through, a zoom, or layers seen by one path:

```bash
zdepict 4hhb.cif.gz --cameras path.txt --out-dir frames
zdepict 4hhb.cif.gz --cameras path.txt --fps 30 --width 1280 --height 720 -o path.mp4
```

Each line is one camera, as `--camera` takes it, its numbers parted by
commas or blanks; blank lines and those that start with `#` are passed
over:

```text
# rotation              the middle    pixels per Angstrom
1 0 0  0 1 0  0 0 1     14.5 1.7 13   8
0.98 0 0.2  0 1 0  -0.2 0 0.98  14.5 1.7 13  8.4
```

<details><summary>More on --cameras</summary>

- The pictures are numbered in the order of the list: `4hhb-00001.png` and
  on. Each is the same, byte for byte, as one drawn alone with that
  `--camera`, except that the chains of a ring take their colours in the
  order the first camera sees them in, so that none changes on the way.
- With `--out-dir` a line may end with two more numbers, the width and the
  height of that picture. The frames of a movie are all of one size.
- The input is read once, and its surface, which does not depend on the
  view, is made once. Pictures of a surface so take about half the time
  that single runs do (4v9d, 640 by 480: 0.34 s each for 0.71 s); in the
  other styles nearly all the work is the drawing itself, and little is
  gained but for `-j`, which draws several at a time.
- `--rotate`, `--zoom`, `--pan` and the rest apply to every camera. With
  `--depth` and `--normals`, each numbered picture has its own.
- Not for `--trajectory`, `--models`, `--views`, a spin, an SVG or the
  viewer; one input at a time, with any number of `--with`.

</details>

## Upright

`--upright` stands the longest extent up the picture, its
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

## Symmetry axes

`--along 5` looks straight down a five-fold axis, as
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

## Scale and size

`--scale 6` draws at six pixels per Angstrom instead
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
- A fitted picture has a margin of 20 pixels, and room for the ink and the
  drop shadow. Where its shorter side is under 400 pixels the margin is a
  twentieth of that side: 4 pixels at 80.
- `--trim` leaves a margin of `--trim-margin` pixels (default 20).
  `--trim-margin 0` ends the picture where the balls, sticks and spheres
  of its atoms end, and about 2 A past a ribbon, a tube or a surface, with
  room for the ink and the drop shadow; with `--keep-frame` about 2 A past
  the atoms too. With `--camera`, `--center-on` or `--pan` it is the picture
  they give, cut to the box round all that is drawn: what the picture cuts
  off stays cut. With `--trim` the scale is fitted with `--trim-margin` in
  place of the usual 20 pixels.

</details>

## Frame

A picture is fitted to what it draws, so hiding a chain moves
the rest. `--keep-frame` fits it to the whole entry, so shots of its parts
can be laid over one another.

<details><summary>More on --keep-frame</summary>

- Without it, hiding a chain also enlarges the rest.
- With the same view options and size, every atom is at the same pixel in
  any style and look.
- It leaves the room the widest look needs (3.6% of the width a side), so
  a shot of the whole entry is a few per cent smaller than without it.

</details>

## Measurements

`-v` reports the size and scale of the PNG it wrote,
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
| `1hsg: the frame it is fitted to spans 57.4 x 35.7 Angstrom, 725 x 451 pixels` | The box the picture is fitted to (and `--trim` cuts to), about 2 A past the atoms, or with `--trim` where their balls and sticks end; with `--zoom` or `--scale` it may be larger than the picture. |
| `1ema: that frame lies 40 pixels from the left and 20 from the top` | Where that box is (negative past the edge). |
| `1ema: its shapes cover 660 x 482 pixels, 63 from the left and 61 from the top (outline and shadow aside)` | The box of the shapes in pixels. |
| `1ema: they stand on the point 393.0,543 (the middle of their bottom edge, from the top left corner)` | The base point, to stand the picture on a ground line or hang a label under. |
| `3j06: its 49 copies lie on a right-handed helix, 1.41 Angstrom and 22.04 degrees from one to the next` | Where the copies of an assembly, or the chains of one entity, make a helix: what `--strand-colors` counts by. |
| `1qsu: B-factors coloured from 4.00 (blue) to 19.44 (red); the residues' values run from 4.00 to 25.96` | With `--color bfactor` or `putty`: the ends of the scale and the range, for a legend (with `--ramp`, the colours at its ends as `#rrggbb`); with `--color plddt`, the bands and the range. |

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

## Depth and normals

```bash
zdepict -o 4hhb.png 4hhb.cif.gz --style surface --depth --normals
```

This also writes `4hhb.depth.png` and `4hhb.normals.png`, the same size as
the picture and lying on it pixel for pixel, for compositing, relighting,
fog or depth of field in another program.

| File | Holds |
|---|---|
| `4hhb.depth.png` | 16-bit greys: 65535 the nearest thing drawn, 1 the farthest, evenly between; 0 nothing |
| `4hhb.normals.png` | which way each pixel faces: right, up and toward the reader, from -1 to 1, as red, green and blue from 0 to 255; clear where there is nothing |

What the greys stand for goes to standard error, and into the file as the
texts `Near` and `Far`:

```text
zdepict: 4hhb.depth.png: 65535 is 29.279 A toward the reader from the middle and 1 is -14.736 A, evenly between; 0 is nothing
```

A grey `g` is at `Far + (g - 1) / 65534 * (Near - Far)`.

<details><summary>More on depth and normals</summary>

- Depth is in Angstroms toward the reader from the middle of the structure,
  or from the point given to `--camera`: the measure of `--where-depth`.
  Pictures made with one `--camera` can so be laid together by depth, each
  read with its own `Near` and `Far`.
- Where a pixel holds an edge, its depth is that of the nearer side; its
  normal is the mean over the pixel.
- Under a see-through surface it is the nearest thing that counts, so the
  glass itself. Outlines, shadows, a sticker's border, labels, the legend
  and the scale bar have no depth.
- They go with a PNG, one input or many (`--out-dir`), and with `--views`
  and `--out-dir`. An SVG, a movie, a figure and the viewer have none.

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
| `--label '#2'` | each structure where it names [structures](cli.md#several-structures) alone: `1HHO` |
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
