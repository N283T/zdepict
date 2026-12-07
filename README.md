# zmolsnap

Still images of biomolecular structures. zmolsnap reads a PDBx/mmCIF entry and
writes a 2D picture of it as PNG or SVG. It is not an interactive viewer, and
the pictures are for looking at, not for measuring: shapes are simplified where
that makes them read better.

zmolsnap is part of ZBioKit and is written in Zig with no dependencies.

| | | |
|---|---|---|
| ![4hhb](docs/gallery/4hhb-cartoon.png) | ![4hhb sketch](docs/gallery/4hhb-sketch.png) | ![4hhb residues](docs/gallery/4hhb-residues.png) |
| `4hhb` | `--look sketch` | `--style residues` |
| ![2rh1](docs/gallery/2rh1-rainbow.png) | ![1gfl](docs/gallery/1gfl-ss.png) | ![1ehz](docs/gallery/1ehz-trna.png) |
| `2rh1` | `1gfl --color ss` | `1ehz` |
| ![1aon](docs/gallery/1aon-groel.png) | ![1stm](docs/gallery/1stm-capsid.png) | ![3j3q](docs/gallery/3j3q-hiv-capsid.png) |
| `1aon --palette earth` | `1stm --assembly 1` | `3j3q --palette earth` (2.4 million atoms) |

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

```bash
zmolsnap -o 4hhb.png 4hhb.cif.gz
```

The format follows the output file's extension. The same input and options
always give the same bytes.

```text
Usage: zmolsnap [options] <input.cif[.gz]>

Output:
  -o, --output <file>     Write the image here (default: standard output)
      --format <name>     png or svg (default: from the output file's
                          extension, else png)
      --width <px>        Image width (default: 800)
      --height <px>       Image height (default: 600)
      --background <hex>  Background colour such as '#ffffff'
                          (default: transparent)

Drawing:
      --style <name>      auto, cartoon, atoms or residues (default: auto;
                          auto draws very large structures coarser)
      --color <name>      auto, chain, entity, ss, rainbow or plddt
                          (default: auto; chain for several chains,
                          rainbow for one)
      --palette <name>    default, pastel, vivid or earth
      --ligands <name>    auto, sticks, spheres or none
      --smooth <n>        Loop smoothing passes, 0-8 (default: 1)
      --reassign-ss       Assign helices and strands from geometry even
                          when the entry records them
      --assembly <id>     Draw this biological assembly instead of the
                          deposited coordinates

PNG only:
      --look <name>       auto, toon, flat, soft or sketch (default: auto;
                          toon for cartoons, flat otherwise)
      --outline <px>      Ink width; 0 for none (default: 1.4)
      --no-shadow         No drop shadow
      --fog <0-1>         Depth fade (default: 0.3)
      --supersample <n>   Antialiasing factor, 1-4 (default: 3)
      --colors <n>        Palette size, 2-256, or 0 for full colour
                          (default: 256; a palette makes a smaller file)

  -v, --verbose           Report what was drawn on standard error
```

Exit status is 0 on success, 1 if the input cannot be read or drawn, and 2 on
a usage error.

### Styles

- `cartoon`: helices as ribbons, strands as arrows, coil and nucleic acid
  backbone as tubes with a rod per base, ligands as ball and stick.
- `atoms`: one sphere per heavy atom, coloured by chain.
- `residues`: one sphere per residue.
- `auto`: cartoon, or atoms above 3500 residues, where a cartoon stops being
  readable. The SVG writer uses one disc per residue above 6000 residues.

### Looks (PNG)

- `toon`: two-tone shading with ink outlines.
- `flat`: unshaded colour, outlines and contact shadows, in the manner of
  David Goodsell's illustrations.
- `soft`: smooth shading without hard ink. Use `--colors 0` with it; a
  palette bands the gradients.
- `sketch`: pale colour under a pencil-like outline.

### PNG or SVG

PNG is the default because it is smaller and looks the same everywhere. For
`4hhb` at 640x480 the PNG is 70 kB and the SVG 437 kB. SVG scales without
loss and can be edited, but its ribbons are flat and it has no shading,
shadows or looks.

## How it draws

1. `src/structure.zig` reads only what a drawing needs from `atom_site`,
   `struct_conf`, `struct_sheet_range` and the assembly categories, with a
   tokenizer of its own (`src/cif.zig`). The definitions and edge cases are
   at the top of that file.
2. `src/secondary.zig` assigns helices and strands from CA positions when the
   entry records none, as predicted models often do not.
3. `src/orient.zig` picks the view: it looks down the axis along which the
   structure is thinnest.
4. `src/ribbon.zig` turns each chain into a smooth path with a width
   direction; both painters use it.
5. For PNG, `src/solid.zig` draws solid geometry into a depth buffer
   (`src/raster.zig`) that keeps the depth, normal, colour and object of each
   pixel, and `src/paint.zig` derives shading, ink, shadows and fog from
   those buffers. `src/quantize.zig` reduces the result to a palette and
   `src/png.zig` writes it.
6. For SVG, `src/scene.zig` makes flat primitives and `src/svg.zig` paints
   them far to near, merging primitives that continue each other.

## Limits

- Input is mmCIF text, optionally gzipped. BinaryCIF and PDB format are not
  read.
- The first model is drawn, with the first alternate location of each
  residue. Water and hydrogen are left out.
- The view is chosen from the shape alone and cannot be set.
- Secondary structure assigned from geometry uses CA distances only. It is
  good enough to draw and should not be quoted.
- Ligand bonds are inferred from distances.
- `atoms` colours by chain or entity only; `ss`, `rainbow` and `plddt` do
  not apply to it.
- A 256-colour palette can band the soft drop shadow slightly; `--colors 0`
  avoids it at several times the size.
- In SVG, painting is by depth order, so two ribbons that pass through each
  other's depth range can be layered wrongly where they cross.
