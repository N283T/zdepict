# ChimeraX and PyMOL

Two add-ons draw the view on show in ChimeraX or PyMOL in one of zdepict's
looks. Turn, colour and hide in the program you analyse with, then type
`zdepict look hatch` there for the same view as a figure.

![The same view of haemoglobin (4hhb) in ChimeraX, left, and drawn by zdepict in its hatch look, right](gallery/addon-chimerax-hatch.png)

Each add-on is one Python file in [`addons/`](https://github.com/N283T/zdepict/tree/main/addons). It needs the
`zdepict` program itself, on `PATH` or given once with `executable`.

## ChimeraX

```
open /path/to/zdepict/addons/chimerax/zdepict_chimerax.py
zdepict look hatch
```

Opening the file adds the command `zdepict` for the session; to have it in
every session, add the `open` line to ChimeraX's startup commands
(Preferences, Startup). The picture appears in the Log.

```
zdepict look comic width 1600 save ~/Desktop/haemoglobin.png
zdepict look sketch colors false options "--outline 3 --no-shadow"
zdepict executable ~/.local/bin/zdepict look toon
```

It was made with ChimeraX 1.11 and also tried with 1.13.

### The panel

```
zdepict panel
```

opens a window with the same choices, for those who would rather not type
them: the look, the style (`as shown` follows what is shown), the width
(`window` keeps the window's size), the colours, other options, and where
zdepict is (left empty, it is found as for the command). Draw runs the same
code as the command and shows the picture in the panel, scaled to fit;
Save… writes it to a PNG file and Copy puts it on the clipboard. The
zdepict command line is written to the log as for the command.

<img src="gallery/addon-chimerax-panel.png" alt="The zdepict panel in ChimeraX, with haemoglobin (4hhb) drawn in the hatch look" width="330">

## PyMOL

```
run /path/to/zdepict/addons/pymol/zdepict_pymol.py
zdepict look=hatch
```

`run` adds the command `zdepict` for the session; to have it always, put
the `run` line in `~/.pymolrc`, or install the file with the Plugin
Manager. The picture opens in the system's image viewer.

```
zdepict look=comic, width=1600, save=~/Desktop/haemoglobin.png
zdepict look=sketch, colors=0, options=--outline 3 --no-shadow
zdepict executable=~/.local/bin/zdepict, look=toon
```

It was tried with PyMOL 2.5 (Schrödinger's build) and open-source PyMOL
3.2, and also runs in PyMOL's Python with no window (`pymol -cq`).

## What the command takes

| ChimeraX | PyMOL | Effect |
|---|---|---|
| `look hatch` | `look=hatch` | zdepict's look (`--look`). |
| `style surface` | `style=surface` | zdepict's style (`--style`); left out, it follows what is shown. |
| `width 1600` | `width=1600` | Picture width; with only one of the two, the other keeps the window's shape (default: the window's size). |
| `height 1200` | `height=1200` | Picture height. |
| `save file.png` | `save=file.png` | Keep the picture in this file. |
| `colors false` | `colors=0` | Leave the colours to zdepict. |
| `options "…"` | `options=…` | Any other zdepict options. |
| `show false` | `show=0` | Do not show the picture. |
| `executable path` | `executable=path` | Where zdepict is, kept for the session. The `ZDEPICT` environment variable does the same. |

Each run writes the zdepict command line it ran to the log, so a picture
can be drawn again, or changed, from a shell.

## What carries over

- **The view.** The add-on gives zdepict the camera with
  [`--camera`](view.md#view): the same turn, the same point at the middle
  of the picture and the same scale. Both programs draw in perspective and
  zdepict does not, so the two pictures match exactly at the depth of the
  centre of rotation; what lies nearer the viewer is drawn a little larger
  in the program than in zdepict, and what lies farther a little smaller.
  With ChimeraX's `camera ortho` or PyMOL's `orthoscopic` setting the
  match is exact everywhere.
- **What is shown.** Only the structures shown are written, each as it is
  now (a model moved in ChimeraX, or an object moved in PyMOL, is written
  where it stands), and of each only the residues with a ribbon or an atom
  on show. Several structures are drawn together, the first as #1 and the
  rest with `--with`. Side chains shown on a ribbon become `--sticks`;
  waters on show turn on `--waters`. With nothing as a ribbon the style is
  `sticks`.
- **The colours.** A chain of one ribbon colour takes it with
  `--chain-color`; a chain of several, such as a rainbow, takes them with
  `--paint`, a run of residues at a time. The carbon atoms of ligands and
  side chains take theirs too; the other elements keep zdepict's colours.
  `colors false` (`colors=0`) leaves all of it to zdepict's `--color`.

## Limits

- Surfaces, labels, the background and the lighting are not carried over:
  give zdepict's own (`style surface`, `options "--label … --background
  white"`).
- Helices and strands are the program's own: ChimeraX writes them in the
  file, and the PyMOL add-on adds PyMOL's to the file it writes. A chain
  the program gives none to gets them from zdepict, found from the
  geometry.
- Residues are named by number, so two residues of one chain that differ
  only by an insertion code take one colour.
- The add-ons write a PNG. For SVG, run the logged command line with
  `--format svg`: the view is kept. With `--svg plain` and in the looks
  `silhouette` and `cutout` the turn is, the scale and the centre are not.
