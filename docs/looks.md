# Looks

How the picture is inked, shaded and coloured.

```bash
zdepict -o 4hhb.png --look comic 4hhb.cif.gz
```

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
| `metal` | Cast in gold, silver, copper or bronze (`--metal`), polished; the colours of the structure do not show. |
| `glaze` | As `soft`, under a clear coat of sugar or enamel: broad highlights that follow the form. |
| `lantern` | Lit from within: bright, without ink, with a halo on a dark background. |
| `velvet` | A smooth surface in deep colours with its cartoon laid on it in relief; `--rime` frosts the edges. |
| `gingerbread` | A biscuit in the shape of the structure, iced in the colours of its chains, with the cartoon piped on it in white. |
| `knit` | Stocking stitch: a few flat colours, one to a stitch, on a knitted ground. |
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

| ![metal](gallery/look-metal.png) | ![glaze](gallery/look-glaze.png) | ![lantern](gallery/look-lantern.png) |
|---|---|---|
| `--look metal --style surface` | `--look glaze --style surface` | `--look lantern --style surface` |

| ![velvet](gallery/look-velvet.png) | ![velvet with rime](gallery/look-velvet-rime.png) | ![gingerbread](gallery/look-gingerbread.png) |
|---|---|---|
| `--look velvet` | `--look velvet --rime --background '#0b1712'` | `--look gingerbread` |

| ![knit](gallery/look-knit.png) | ![knit on red](gallery/look-knit-red.png) |
|---|---|
| `--look knit --style surface` | `--look knit --style surface --pixel-columns 64 --background '#7a1420'` |

A look is a preset, and these options adjust it:

| Option | Adjusts |
|---|---|
| `--outline` | Ink width in pixels. |
| `--outline-color` | One outline colour in every look. |
| `--detail` | How small a step in depth is inked. |
| `--ink-tint` | How much the ink takes the colour of what it outlines. |
| `--contrast` | Depth of the shading by light. |
| `--gloss` | The highlight. |
| `--light`, `--light-color`, `--shade-color`, `--second-light` | Where the light comes from, and its colours; see [Light](#light). |
| `--saturation` | Strength of colour; 0 is grey. |
| `--fill` | How heavily `chalk`, `neon` and `cyber` fill their shapes. |
| `--rime` | A white frost along the edges of `velvet`. |
| `--metal` | What `metal` is cast in. |
| `--levels` | The levels of depth of `contour`, the sheets of `papercut`. |
| `--pixel-columns`, `--pixel-aspect`, `--pixel-colors` | The squares of `pixel` and the stitches of `knit`: how many across, their shape, their colours. |
| `--fog` | How far what lies at the back fades into the background. |
| `--occlusion`, `--no-shadow` | The same in every look. |

So `--look toon --contrast 0 --gloss 0 --detail 2` is flat colour with
many lines, and `--look soft --gloss 2` is shiny.

<details><summary>More on the looks</summary>

- The fog fades into `--background`, so that on a dark one what lies at the
  back sinks into the dark, and on none into white. `blueprint`, `chalk`,
  `neon` and `cyber` fade into their own paper without one.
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
- An SVG has every look as a PNG does (see [PNG or SVG](formats.md#png-or-svg)), and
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
  fade into the background. In an SVG each sheet of `papercut` is a group, `sheet-1` the
  farthest. `--no-shadow` leaves out the shadows of the sheets too, and
  `--outline 0` the lines of `contour`.
- `stained`: `--outline` is the width of the lead, and `--contrast` how far
  the panes differ in light.
- `engraving` follows the form where `hatch` lies flat on the picture. It
  takes `--hatch-color`, `--hatch-paper` and `--hatch-lines`, but no
  `--hatch-angle` or `--hatch-invert`.
- `origami`: a face over the border of two colours takes the one that covers
  more of it. The faces are as wide as the bodies are, within bounds: a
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
- `metal`, `glaze`, `lantern`, `velvet`, `gingerbread` and
  `knit` are drawn in pixels: in a PNG, a movie, the
  viewer and `--format spin`. An SVG and the pages of `spin-svg` and
  `spin-3d` have nothing to trace them by, and zdepict says so. The viewer
  moves them as small drafts. Use `--colors 0` for the smoothest tones.
- `metal` takes its tones from the light and the hollows: `--contrast`,
  `--gloss` and `--occlusion` set them. It suits cages, rings and pores.
  To tell chains apart, use another look.
- `velvet` draws a surface if no `--style` is given, at `--surface-smooth 3.5`
  if no other is, and over each chain the cartoon that is inside it. Chains
  shade what lies behind them, so that a complex reads as bodies. A chain in
  another style has no fold on it, and `--see-through` is not for this look.
  `--rime` is a white frost about 2 Å wide along the edge of each chain, its
  grain fixed to the molecule; it needs a dark background to show.
- `gingerbread` draws a surface too, at `--surface-smooth 3`, colours it by
  chain and leaves the ligands out, unless `--style`, `--color` or `--ligands`
  says otherwise. One colour of icing is `--chain-color '*=#c8102e'`; on icing
  that is nearly white the piping is red. The biscuit and its icing are as
  thick for a picture of any size, so the piping of a very large structure is
  fine: a protein of a few chains suits it best. A small molecule is a biscuit
  in its own shape with an icing for each element. The background is a cream
  cloth, or what `--background` gives, with the shadow of the biscuit on it.
  `--light` turns the light; there is no second one.
- `knit` has 96 stitches across and 16 colours at most, without lines or
  highlights. `--pixel-columns`, `--pixel-aspect` (1 is the look's own shape,
  1.25 times as wide as high) and `--pixel-colors` change them; from 60 to 200
  stitches read as knitting, and need a picture of 7 pixels or more for each.
  `--background` is the yarn of the ground, and `none` leaves the stitches of
  the structure alone. A surface or a large cartoon suits it. In a movie the
  stitches stay where they are and change colour. It has no `--see-through`.
- `lantern` has `--glow` for the reach of its halo and `--fill` for how white
  it burns; with `--background none` the halo is translucent light.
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

## Light

The light comes from the upper left. `--light` moves it, `--light-color` and
`--shade-color` give it and the shade a colour, and `--second-light` adds
another that fills the shade:

```bash
zdepict -o lit.png --look soft --style surface --light bottom-left 4hhb.cif.gz
# a raking light, for the relief of a surface
zdepict -o raking.png --look soft --style surface --light=-1,0.2,0.3 4hhb.cif.gz
# a warm light and a blue one from the other side
zdepict -o two.png --look soft --light-color '#ffd9a0' \
        --second-light bottom-right --second-light-color '#5a8cff' 4hhb.cif.gz
# the blue shade of dusk
zdepict -o dusk.png --look soft --lighting dusk 4hhb.cif.gz
zdepict -o candle.png --look soft --style surface --lighting candle 4hhb.cif.gz
# the haems as lamps in the dark
zdepict -o lamps.png --look soft --lamp ':HEM=#ff9a3c' 4hhb.cif.gz
```

`--lighting dusk` is a warm light with a blue shade: `--light-color '#ffebcc'
--shade-color '#4d6bd1'`. `--lighting candle` is a warm light from below and in
front, with a little blue from the upper left, on a dark background, and `night` is a
dim blue one. Any of the options given besides is over them.

`--lamp '<selection>=<hex>'` makes chosen atoms shine and light what is around
them, as far as `--lamp-reach` says: 25 Angstroms unless given. It can be
repeated, for lamps of several colours. The picture is then lit by
`--lighting night` unless another is named; `--lighting usual` keeps the light
of day. An example with a lamp of its own for each haem:

```bash
zdepict -o two-lamps.png --look soft --style surface --see-through 0.4 \
        --lamp '/A:HEM=#ff4030' --lamp '/B:HEM=#40a0ff' 4hhb.cif.gz
```

`--snow '<hex>'` lays a second colour on what faces up in the picture, less in
the hollows, with drifts that turn with the molecule:

```bash
zdepict -o snow.png --look soft --style surface --snow '#f1f7fd' --background '#5b7a9c' 4hhb.cif.gz
# moss, and a green patina on bronze
zdepict -o moss.png --style surface --snow '#7a9a3a' 1ubq.cif.gz
zdepict -o patina.png --look metal --metal bronze --style surface --snow '#4aa08a' 4hhb.cif.gz
```

| ![snow](gallery/light-snow.png) | ![moss](gallery/light-moss.png) | ![patina](gallery/light-patina.png) |
|---|---|---|
| snow | moss | patina |

A direction is `left` or `right`, `top` or `bottom` and `front` or `back`,
joined with `-`, or three numbers `x,y,z`: right, up and toward the reader. It
belongs to the picture, and stays when the structure is turned. A light from
the `back` reaches only edges, and as a second one draws a lit rim.

<details><summary>More on the light</summary>

- `--light` acts in every look that is shaded by light: not in `flat`,
  `silhouette`, `cutout`, `line` and `contour`, and in `papercut` on the
  shadows alone. The drop shadow falls away from it.
- `toon`, `soft`, `glaze`, `velvet`, `sticker`, `sketch`, `flat`, `pixel`,
  `knit` and `wagara` take the colours. The other looks are lines, dots or panes, or bring a light of their
  own: there a second light only lessens the shade.
- The light multiplies the colours it falls on, so an orange light leaves
  little of a blue chain. Pale colours show it best.
- A shade with `--shade-color` is lit by that colour and is not darkened as
  far, and the contact shadows go the same way: creases turn blue rather
  than black.
- `--second-light-strength` is how far the second light lights the shade, 0.6
  unless given. It adds nothing where the first is full, so nothing burns
  out.
- Each chosen ligand, ion or water is a lamp, and so is every run of eight
  residues of a polymer. A lamp lights what faces it, through whatever is
  between; it casts no shadow. A lamp that is hidden behind something still
  lights what is around it, and has no halo.
- `--glow` sets how far the halo of a lamp reaches; 0 is none. `--colors 0`
  gives a smooth one.
- Lamps are drawn in a PNG and in movies, and in the looks that take the
  colours. An SVG, the viewer and the pages of `spin-svg` and `spin-3d` have
  none and say so.
- Snow is laid by direction, so it says nothing of the structure and changes as
  the view turns: it is for covers and posters. It lies in the looks that take
  the colours and in `metal`, in a PNG, a movie and the viewer. An SVG and the
  pages of `spin-svg` and `spin-3d` have none, and zdepict says so.
- `--contrast 0` has no shade, and so none of this. `--gloss` sets both
  highlights, each in the colour of its light.
- An SVG, the viewer and the turning pages have all of it but the lamps; an SVG with
  `--svg plain`, and `--format spin-svg`, only the direction.

</details>

## Line and dot size

`--scale-lines` grows `--outline` with the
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

## Hatch

The lines lay the shade as an engraver does, one direction,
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

## Comic

The shade is a halftone screen of round dots that grow with the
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

## Pixel

`pixel` draws the picture in large squares, some 110 along its shorter
side and more on the longer. Their number, shape and colours can be
chosen, for icons, bead and cross-stitch patterns or a knitting chart.

```bash
zdepict --look pixel --pixel-columns 48 --style surface -o 4hhb.png 4hhb.cif.gz
zdepict --look pixel --pixel-columns 60 --pixel-aspect 1.3 \
  --pixel-colors '#c8102e,#1d6d3b,#f4efe4' --background '#f4efe4' \
  --outline 0 --style surface -o chart.png 4hhb.cif.gz
```

| Option | Effect |
|---|---|
| `--pixel-columns 48` | Squares across the picture; the rows follow from the height. |
| `--pixel-aspect 1.3` | A square 1.3 times as wide as high, as a knitted stitch is. |
| `--pixel-colors '#c8102e,#1d6d3b'` | Only these colours. |
| `--outline 0` | No dark squares along the edges. |

<details><summary>More on pixel</summary>

- The squares share the picture evenly: with `--width` a multiple of their
  number all are the same size, else some are a pixel wider than others.
- A picture as wide as its squares (`--width 48 --pixel-columns 48`) has
  one pixel for each, for a program that reads the pattern. To enlarge a
  small picture keep the pixels sharp: `magick small.png -filter point
  -resize 1000% large.png`, or `image-rendering: pixelated` in a page.
- Each square takes the colour of the list that looks nearest, hue before
  lightness, so a shade stays in its own colour. A background keeps the
  colour given with `--background`. Leave shades in the list to keep the
  form, or give `--contrast 0 --occlusion 0` for flat areas.
- An SVG has the same squares as rectangles.

</details>

## Ascii

The picture is a grid of characters, each cell twice as high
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
