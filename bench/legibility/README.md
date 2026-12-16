# Legibility in 2D media

This benchmark asks how legible a picture of a structure stays where papers
and slides put it: small, and often printed in grey. zdepict's pictures are
set beside ChimeraX's and PyMOL's, each pair drawn from the same view.

```sh
PYMOL_PYTHON=/path/to/python-with-pymol \
PDB_MIRROR=/path/to/mmCIF/divided \
bench/legibility/run.sh /tmp/legibility 4hhb 1bl8 2btf 1igt 1aon
```

`run.sh` writes the pictures, `results.json` and the tables of
[results.md](results.md). It needs ChimeraX, open-source PyMOL, `uv` and a
build of zdepict.

## Method

1. **ChimeraX** opens the entry as it shows it by default, with an
   orthographic camera, and draws it on white. It draws it once as it
   colours it and once with `color bychain`. The script
   ([render_chimerax.py](render_chimerax.py)) also writes the view as
   zdepict's `--camera`, using the ChimeraX add-on's own function.
2. **PyMOL** does the same ([render_pymol.py](render_pymol.py)): it draws
   the entry as loaded, then with `util.cbc`, oriented by `orient` and
   orthoscopic.
3. **zdepict** draws each of those views in six looks: auto, flat, soft,
   comic, hatch and sketch ([render_zdepict.py](render_zdepict.py)).
4. **Sizes.** Every picture is drawn 1600 pixels wide, and drawn again at
   400 and 200 pixels.
5. **The map.** Each tool also draws a map of what is where: each chain in
   a flat colour of its own, with no lighting and no outlines.

[measure.py](measure.py) lays each picture on white and makes it grey
(CIE L\*). It measures each picture two ways: **shrunk** from 1600 pixels to
400 and 200 (as a page shrinks a screenshot), and **drawn** at that width.
Along each edge in the map it then measures:

- **Edge seen.** Each edge pixel gets a score: the range of L\* in its
  3 × 3 neighbourhood, less the median range inside a chain. The
  subtraction keeps hatching or shading from counting as an edge. An edge
  pixel counts as seen when its score is 10 L\* or more. The figure is the
  share of edge pixels seen, given separately for the edge with the
  background and for edges between chains.
- **Chains apart.** For chains that touch, the difference between their
  median L\*, as the median over such pairs. It says whether a grey print
  still tells two chains apart without any edge between them.

## Results (5 entries, December 2026)

From [results.md](results.md), with ChimeraX's view: the share of edges
between chains seen in grey, in percent, and chains apart in L\*.

| Picture | drawn 1600 | drawn 400 | drawn 200 | shrunk 200 | apart |
|---|---:|---:|---:|---:|---:|
| ChimeraX, by chain | 78 | 71 | 62 | 55 | 12.3 |
| zdepict auto (toon) | 89 | 66 | 35 | 39 | 6.3 |
| zdepict flat | 91 | 76 | 39 | 58 | 6.2 |
| zdepict soft | 54 | 53 | 51 | 50 | 6.3 |

![Four pictures of each of 4hhb, 1igt and 1aon, drawn 200 pixels wide and made grey: ChimeraX by chain, zdepict auto, flat and soft](grey-200.png)

*Each row is one entry: 4hhb, 1igt, 1aon. From left to right: ChimeraX by
chain, then zdepict auto, flat and soft, each drawn 200 pixels wide and made
grey.*

What it says:

- **Full size.** zdepict's outlines make it the most legible picture: about
  90% of the edges between chains are seen, against 78% for ChimeraX.
  The edge with the background is seen all round.
- **Draw at the final size.** A zdepict picture shrunk from a large one
  loses its outlines, while one drawn at 400 pixels keeps them. At 400
  pixels the edge with the background is seen 85% of the time when drawn
  and 66% when shrunk (auto). Hence `--size` and `--dpi`.
- **Grey print.** zdepict's chain colours are close in lightness, so in
  grey its chains merge: 6 L\* apart, against 12 for ChimeraX by chain.
  1aon shows it most (bottom row): ChimeraX's chains read in grey, and
  zdepict's do not.
- **Smallest size.** At 200 pixels, the outlines inside a chain are as
  heavy as those between chains. The edges between chains then stand out
  less than ChimeraX's (35–39% against 62%).

The last two are things to change in zdepict: chain colours that differ in
lightness, and outlines between chains heavier than those within one.

## Caveats

- **Defaults.** Each tool is shown as it opens the entry, but on white and
  orthographic. PyMOL also shows waters and lines by default, and zdepict
  hides waters.
- **The maps.** A pixel of a ligand drawn by element belongs to no chain,
  and is left out. A shrunk map takes each pixel's nearest neighbour.
- **What is measured.** The measures are of contrast, not of how people
  read the pictures.
