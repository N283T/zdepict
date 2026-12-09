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

## Documentation

- [Command line](docs/cli.md): every option, the styles, selections,
  colours and looks, many files at once, and movies.
- [Viewer](docs/viewer.md): the menu, the panels, the commands and
  Settings.
- [Notes](docs/notes.md): speed, how it draws, and the limits.

## License

zdepict is licensed under the [MIT License](LICENSE). The code it includes
from other projects, and their licences, are listed in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md); a viewer page carries the
same notices in a comment at its top, so a page can be passed on as it is.
Pictures and movies made with zdepict are yours.
