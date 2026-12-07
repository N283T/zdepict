# zmolsnap

Still images of biomolecular structures. zmolsnap reads a PDBx/mmCIF entry and
writes a 2D SVG picture of it: a cartoon for ordinary structures, one sphere
per residue for very large ones. It is not an interactive viewer.

zmolsnap is part of ZBioKit and is written in Zig with no dependencies.

Status: early. The first slice works end to end; see [Limits](#limits).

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
zmolsnap -o 4hhb.svg 4hhb.cif.gz
```

```text
Usage: zmolsnap [options] <input.cif[.gz]>

  -o, --output <file>     Write the SVG here (default: standard output)
      --width <px>        Image width (default: 800)
      --height <px>       Image height (default: 600)
      --style <name>      auto, cartoon or spheres (default: auto;
                          auto draws spheres for very large structures)
      --color <name>      chain or ss (default: chain)
      --background <hex>  Background colour such as '#ffffff'
                          (default: transparent)
  -v, --verbose           Report what was drawn on standard error
```

Exit status is 0 on success, 1 if the input cannot be read or drawn, and 2 on
a usage error. The same input and options always give the same bytes.

## How it draws

1. `src/structure.zig` reads only what a drawing needs: one trace atom and one
   guide atom per polymer residue, the heavy atoms of ligands, and the helix
   and strand ranges the entry records. The definitions and edge cases are at
   the top of that file.
2. `src/orient.zig` picks the view: it looks down the axis along which the
   structure is thinnest.
3. `src/scene.zig` turns the structure into flat primitives (ribbon faces,
   tube segments, ink lines, discs) with their final colours.
4. `src/svg.zig` paints them far to near and merges primitives that continue
   each other into single paths.

## Limits

- Input is mmCIF text, optionally gzipped. BinaryCIF and PDB format are not
  read.
- The deposited coordinates of the first model are drawn. Biological
  assemblies are not generated.
- Secondary structure is taken from `struct_conf` and `struct_sheet_range`.
  An entry without them is drawn as coil.
- Nucleic acid is a tube through the P atoms, without bases. Ligands are
  discs per atom, without bonds.
- Ribbons are flat, so a ribbon seen edge-on thins to a line.
- Painting is by depth order, so two ribbons that pass through each other's
  depth range can be layered wrongly where they cross.
