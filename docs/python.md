# Python

```python
import zdepict

zdepict.render("1crn.cif", look="hatch")
```

The `zdepict` Python package draws with the same code as the command line
and takes the same options. What it draws is shown in Jupyter and in marimo
as it is: a PNG or an SVG as a picture, a GIF as a movie, and the
[viewer](viewer.md) in a frame that turns with the mouse.

## Install

There are no wheels on PyPI yet. The package builds the library it draws
with from the Zig sources, so it needs [Zig](https://ziglang.org) 0.17 on
`PATH`, and then:

```bash
uv pip install "zdepict @ git+https://github.com/N283T/zdepict#subdirectory=python"
```

or from a checkout of the repository:

```bash
cd python
uv build --wheel
uv pip install dist/zdepict-*.whl
```

The wheel holds the library for the platform it was built on. It needs no
other package: gemmi and biotite are used only when one of their
structures is given.

## Drawing

```python
picture = zdepict.render("4hhb.cif.gz", style="surface", look="soft")
picture.save("4hhb.png")
```

`render` takes the structure first, then options, and returns a `Picture`.
The options are those of the [command line](cli.md), written either way:

```python
zdepict.render("4hhb.cif", "--paint", "/A:10-20=#d04a4a", "--rotate", "0,90,0")
zdepict.render("4hhb.cif", paint="/A:10-20=#d04a4a", rotate=(0, 90, 0))
```

As keywords, an underscore is a hyphen (`chain_style="A=surface"` is
`--chain-style A=surface`) and a trailing underscore is dropped, for words
Python keeps (`with_="1a3n.cif"`). `True` gives an option that takes no
value (`upright=True`), and `False` or `None` leaves it out. Numbers in a
list or a tuple are joined with commas, as `--rotate` takes them; a list of
anything else gives the option once for each item:

```python
zdepict.render("4hhb.cif", paint=["/A=#d04a4a", "/B=#4a7fd0"])
```

`format` chooses what is made: `png` (the default), `svg`, `html` (the
viewer), `gif`, `apng` or `text` (the ascii look, in characters, which a
notebook shows as text). MP4 and WebM are written by the command line
only. `zdepict.viewer(structure, ...)` is `render` with `format="html"`;
without a structure it is an empty viewer to drop files on.

## What a structure may be

- A path, as a string or a `pathlib.Path`, to any file the command line
  reads, compressed or not; or a molecule written as `smiles:CCO`.
- The text of a PDBx/mmCIF, PDB or SDF file: a string with a line break in
  it.
- The bytes of a file, as read or downloaded: BinaryCIF and gzip too.
- A `gemmi.Structure`, or a biotite `AtomArray` or `AtomArrayStack`,
  written to mmCIF in memory.
- A list of these: the first is drawn, and the rest with it, as `--with`
  draws them; add `"--align"` to lay them over it.

Text, bytes and structures are written to a temporary file named
`structure`, which is what the viewer and messages call it. `name` gives
another name, and a file of a format known by its extension (`.gro`)
needs it: `render(text, name="frame.gro")`.

```python
import gemmi

structure = gemmi.read_structure("1crn.cif")
structure.remove_waters()
zdepict.render(structure, color="ss")
```

## A picture

| Attribute | What it is |
|---|---|
| `data` | The file's bytes. |
| `format` | `png`, `svg`, `gif`, `html` or `text`. An APNG is a `png`. |
| `width`, `height` | A PNG's size in pixels; `None` for the rest. |
| `messages` | The warnings given while drawing, such as a selection that selects nothing. |
| `save(path)` | Writes the file. |
| `iframe(width, height)` | The viewer in an `<iframe srcdoc>`, for a page of your own. |
| `data_url()` | The picture as a `data:` URL. |

Jupyter shows a picture through `_repr_png_`, `_repr_svg_` and
`_repr_html_`, and marimo through `_mime_`. The viewer's frame is 600
pixels high; there the mouse wheel zooms the structure, so scroll the page
with the wheel away from it.

## The viewer as a widget

`zdepict.viewer` shows the viewer in a frame that Python cannot reach
again. `zdepict.Viewer` is the same viewer as a notebook widget, which
Python can tell what to do and ask what it shows. It needs
[anywidget](https://anywidget.dev) (`pip install "zdepict[widget]"`), and
Jupyter, JupyterLab, VS Code, Colab and marimo show it.

```python
v = zdepict.Viewer("4hhb.cif", look="hatch", height=450)
v  # the viewer, turned with the mouse
```

```python
v.run("paint /A #d04a4a", "label :HEM", "turn 0,40,0")
```

```python
v.command  # the command line that draws the view on show
v.render(size="85mm", dpi=600).save("4hhb.png")  # that view, for print
```

| Member | What it is |
|---|---|
| `run(*commands)` | Types the [viewer's commands](viewer.md) into its command line. |
| `said` | What the last commands of `run` gave back: `command`, `said` and `bad` for each. |
| `state` | What the viewer shows now, as an assistant reads it: the view, what is picked, the labels, the command. |
| `command` | The command line that draws the view on show, as the viewer's Command writes it. |
| `options()` | That command's options, without the program, its output and the structures. |
| `render(*arguments, **options)` | Draws the view on show with the library: the viewer's options, and then these, which win. |
| `height` | The frame's height in pixels. |

The page does what `run` asks once it is shown, after the cell has ended,
so `said` and `state` are read in a later cell. A viewer shown after `run`,
or shown again, does the same commands. `said` and `state` follow the
mouse too: turn the structure, or pick a residue, and `command` and
`state` change.

In marimo, wrap the widget so that cells which read it run again as it
changes:

```python
w = mo.ui.anywidget(zdepict.Viewer("4hhb.cif"))
w  # in one cell
w.value["state"].get("command")  # in another, run again on each turn
```

## Other calls

- `zdepict.entry_list(structure)`: what the entry holds, as `--list`
  writes it.
- `zdepict.help()`: the command line's help, with every option.
- `zdepict.version()`: the version that draws.
- `zdepict.run(*arguments)`: runs the command line's arguments as they are,
  and returns the exit status, what would go to standard output and what
  to standard error.

A usage error or a file that cannot be drawn raises `zdepict.ZdepictError`,
with the command line's message and its exit status in `status`. A warning
is given as a Python warning as well as kept in `messages`. Options that
write files (`-o`, `--out-dir`) are refused: save the picture instead.

## How it works

`zig build lib` builds the program as a shared library with a C interface,
`libzdepict` (`src/capi.zig`). It runs the command line with the arguments
given, writing into memory what the program would write to standard output
and standard error. The package loads it with ctypes, so it has no compiled
extension of its own. `ZDEPICT_LIBRARY` names another library to load, such
as one built by `zig build lib` while working on zdepict.

The library draws one picture at a time: calls from several threads wait
for each other. It also runs in the calling process, so a structure that
makes zdepict crash takes the Python session with it.
