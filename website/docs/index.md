# Getting started

zdepict draws a structure or a small molecule from a file and writes a
picture, a movie or a viewer page. It is one program; MP4 and WebM movies
also need `ffmpeg` on the `PATH`.

## Install

The install script downloads the release binary for your machine (Linux
x86_64 or aarch64, macOS x86_64 or aarch64), checks its SHA-256 against the
release's `SHA256SUMS`, and puts it in `~/.local/bin`. Where Zig 0.17.1 is
on the `PATH`, it builds the release from source instead:

```bash
curl -fsSL https://raw.githubusercontent.com/N283T/zdepict/main/install.sh | sh
```

`VERSION` pins a release and `INSTALL_DIR` chooses another directory. A
Windows binary (x86_64) is on the
[releases page](https://github.com/N283T/zdepict/releases).

To build from source, with Zig 0.17.1:

```bash
git clone https://github.com/N283T/zdepict
cd zdepict
zig build -Doptimize=ReleaseFast
```

The program is `zig-out/bin/zdepict`. `zig build test` runs the tests.

## A first picture

Any entry of the PDB will do; haemoglobin, 4HHB, is the one the docs use:

```bash
curl -fsSLO https://files.rcsb.org/download/4hhb.cif.gz
zdepict -o 4hhb.png 4hhb.cif.gz
```

The format follows the output file's extension: `.png`, `.svg`, a movie
(`.gif`, `.apng`, `.mp4`, `.webm`) or `.html` for the viewer. The same
input and options always give the same bytes.

```bash
zdepict -o 4hhb.svg 4hhb.cif.gz
zdepict -o 4hhb.gif 4hhb.cif.gz
zdepict -o 4hhb.png --style surface --look sketch 4hhb.cif.gz
```

`--list` says what an entry holds, with the ids the options take:

```bash
zdepict --list 4hhb.cif.gz
```

## Many files

```bash
zdepict --out-dir pictures --width 400 --height 300 *.cif.gz
```

draws one picture per input into `pictures/`, on all processors.
`--inputs` reads the list of inputs from a file instead.

## The viewer

```bash
zdepict view 4hhb.cif.gz
```

opens the structure in the viewer, in the browser, to turn it and try
styles and looks; its Save panel writes the `zdepict` command for what is
on show. The [hosted viewer](viewer.html) is the same page, empty: drop a
file on it or type a PDB ID.

## Where next

- {{icon terminal}} [Command line](cli.md): what goes in and how to run it, with the pages on
  [styles](styles.md), [selections and colours](selections.md), [looks](looks.md),
  [view and labels](view.md) and [formats and movies](formats.md).
- {{icon assistant}} [With an AI assistant](mcp.md): the viewer shared with one, over MCP.
- {{icon package}} [Python](python.md): pictures and the viewer in Jupyter and marimo.
- {{icon window}} [Viewer](viewer.md): the panels, the typed commands, and links that open
  a view.
- {{icon picture}} [Gallery](gallery.md): what each option does, in pictures.
- {{icon info}} [Notes](notes.md): speed, how it draws, and the limits.
