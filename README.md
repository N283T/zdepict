<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/art/hero-dark.png">
    <img src="docs/art/hero-light.png" alt="zdepict: molecular depiction. Caffeine, a transfer RNA, a nucleosome, an antibody, haemoglobin and a virus capsid, each drawn in a different look." width="900">
  </picture>
</p>

# zdepict

Pictures of biomolecular structures and small molecules. zdepict reads
a structure (PDBx/mmCIF, BinaryCIF, PDB format or GROMACS `.gro`) or a small
molecule (a Chemical Component Dictionary block, SDF or molfile, MOL2, XYZ
or SMILES) and writes a 2D picture of it as PNG or SVG, a movie of it
turning or of a trajectory playing (GIF, APNG, MP4, WebM), or a
self-contained HTML viewer that turns it with the mouse. Several structures
can be drawn together, one laid over the other, and labels, a legend and a
scale bar drawn on the picture. Pictures can be made at a print size in mm
and laid out as the lettered panels of a figure. The pictures are for
looking at, not for measuring: shapes are simplified where that makes them
read better.

zdepict is part of ZBioKit and is written in Zig. It uses
[zbiokit-commons](https://github.com/N283T/zbiokit-commons) for BinaryCIF and
trajectory I/O and [zchem](https://github.com/N283T/zchem) to give SMILES a shape.

| | | |
|---|---|---|
| ![cartoon](docs/gallery/style-cartoon.png) | ![surface, hatch](docs/gallery/mix-surface-hatch.png) | ![neon](docs/gallery/look-neon.png) |
| `4hhb` | `1igt --style surface --look hatch` | `4hhb --look neon` |
| ![capsid](docs/gallery/assembly-4rhv.png) | ![caffeine](docs/gallery/small-caffeine-atoms.png) | ![turn](docs/gallery/movie-turn.gif) |
| `4rhv --assembly 1 --color entity --palette pastel` | `CFF.cif --style atoms` | `-o 4hhb.gif` |

The [gallery](docs/gallery.md) shows every style, look and colouring, option
by option, [docs/art.md](docs/art.md) a few posters made from zdepict
pictures, and the [artwork page](https://n283t.github.io/zdepict/docs/artwork/)
about 370 more pieces: films, slide covers, stickers, blueprints, molecular
glues, small molecules.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/N283T/zdepict/main/install.sh | sh
```

or, for Python, `pip install zdepict`.

## Build

Requires Zig 0.17.1.

```bash
zig build -Doptimize=ReleaseFast
```

```bash
zig build test
```

## Use

Pictures from the command line:

```bash
zdepict -o 4hhb.png 4hhb.cif.gz
```

```bash
zdepict -o 4hhb.png --style surface --look sketch 4hhb.cif.gz
```

```bash
zdepict -o 4hhb.gif 4hhb.cif.gz
```

```bash
zdepict --out-dir pictures *.cif.gz
```

The format follows the output file's extension: PNG, SVG, a movie (GIF,
APNG, MP4, WebM) or an HTML viewer. The same input and options always give
the same bytes.

Or look first, and decide there:

```bash
zdepict view 4hhb.cif.gz
```

opens the structure in the viewer, in the browser: turn it, choose how it is
drawn, save pictures and movies. Its Save panel also writes the command
for the picture on show, to make it again or of other files in the same
way. The viewer is one HTML file that needs no server;
[docs/viewer.html](docs/viewer.html) is an empty one to drop files on.

On a web page of your own, a structure can turn as sharp as on screen:

```bash
zdepict 4hhb.cif.gz --format spin-3d --out-dir hero
```

```html
<script src="hero/zdepict-spin.js" defer></script>
<zdepict-spin src="hero/4hhb.mesh" alt="Haemoglobin"></zdepict-spin>
```

[Examples](https://n283t.github.io/zdepict/examples/) shows pages that do,
and [docs/formats.md](docs/formats.md#on-a-web-page) has the other formats.

An AI assistant can use the viewer with you, in the same page:

```bash
claude mcp add zdepict -- zdepict mcp
```

adds it to Claude Code; [docs/mcp.md](docs/mcp.md) has the rest.

## Documentation

The website, <https://n283t.github.io/zdepict/>, has these pages and the
viewer.

- [Command line](docs/cli.md): input files, many files at once, the terminal,
  and the full `--help`.
- [Styles](docs/styles.md), [selections and colours](docs/selections.md),
  [looks](docs/looks.md), [view and labels](docs/view.md),
  [formats and movies](docs/formats.md): the options for the picture.
- [Viewer](docs/viewer.md): the menu, the panels, the commands and
  Settings.
- [With an AI assistant](docs/mcp.md): the viewer shared with one, over the
  Model Context Protocol.
- [ChimeraX and PyMOL](docs/addons.md): add-ons that draw their view in
  zdepict's looks.
- [Python](docs/python.md): pictures and the viewer in Jupyter and marimo.
- [Notes](docs/notes.md): speed, how it draws, and the limits.

## License

zdepict is licensed under the [MIT License](LICENSE). The code it includes
from other projects, and their licences, are listed in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md); a viewer page carries the
same notices in a comment at its top, so a page can be passed on as it is.

The [artwork](https://github.com/N283T/zdepict-artwork) and the pictures of
[docs/art.md](docs/art.md) are licensed separately, under
[CC BY 4.0](https://github.com/N283T/zdepict-artwork/blob/main/LICENSE.md).

## Citing

[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.25039286.svg)](https://doi.org/10.5281/zenodo.25039286)

See [CITATION.cff](CITATION.cff), or "Cite this repository" on GitHub. The
DOI above stands for every release and resolves to the latest.

zdepict puts no conditions of its own on the pictures and movies it makes.
What you draw keeps its own: the rights in a structure and any agreement it
came under stay as they were. A viewer page written from a structure holds
that structure's file, and the trajectory frames if one was given, so
passing the page on passes the data on, which a picture does not.
