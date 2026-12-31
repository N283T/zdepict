# Notes

## Speed

On an Apple M2 Max (12 cores), ReleaseFast, 800x600 PNG:

| Input | Time |
|---|---|
| `4hhb` (4558 atoms) | 0.20 s |
| `3j3q` (2.4 million atoms) | 1.9 s |
| 40 entries at 400x300, `--out-dir` | 0.30 s (2.3 s with `--jobs 1`) |
| all 49,549 drawable components at 256x256 | 185 s |
| `4hhb` turning, 72 frames at 480x360, GIF | 1.1 s |
| 250 frames of a 5,000-atom trajectory at 640x480, MP4 | 2.6 s |

## How it draws

1. `src/structure.zig` holds what a drawing needs from an entry and reads it
   from mmCIF with a tokenizer of its own (`src/cif.zig`); `src/bcif.zig` and
   `src/pdb.zig` feed the same builder from the other formats, and
   `src/compound.zig` reads chemical components. The definitions and edge
   cases are at the top of each file.
2. `src/secondary.zig` assigns helices and strands from CA positions when the
   entry records none, as predicted models often do not, and for single
   chains it records none for: some entries record only the first copy of a
   chain (1cpc records chains A and B of four).
3. `src/orient.zig` picks the view.
4. `src/ribbon.zig` turns each chain into a smooth path with a width
   direction; both painters use it.
5. For PNG, `src/solid.zig` draws solid geometry into a depth buffer
   (`src/raster.zig`) that keeps the depth, normal, colour and object of each
   pixel, and `src/paint.zig` derives shading, ink, shadows and fog from
   those buffers. `src/quantize.zig` reduces the result to a palette and
   `src/png.zig` writes it.
6. For SVG, `src/shaded.zig` traces those same buffers: the colours, the
   tones, the ink, the patterns of a look and steps of the shadows and fog
   each become paths (`src/trace.zig` finds the outlines and fits curves to
   them). What a look is made of (`Tones`, `Paints`, `Screen`, `Engraving`)
   is in `src/paint.zig`, for both painters. For `--svg plain`, `src/scene.zig` makes flat primitives
   and `src/svg.zig` paints them far to near, merging primitives that
   continue each other. With
   `--svg chains` the target also keeps which chain or ligand each sample is of
   (`raster.Parts`), and each is traced by itself on its own piece of the picture.
7. The viewer is `src/wasm.zig` (the renderer's WebAssembly exports) and
   `src/viewer/viewer.html`, put together by `src/html.zig`. The page runs
   the renderer in a worker. While the view moves it draws the geometry the
   renderer recorded (`src/mesh.zig`) with WebGL 2, in shaders that follow
   `src/paint.zig` (`src/viewer/gl.js`), and falls back to a small draft
   from the renderer.
8. Movies are `src/movie.zig`, part of the program and not of the library:
   it reads frames with ztraj, superposes them (`src/fit.zig`), draws them on
   all processors and passes them to `src/gif.zig`, the APNG writer in
   `src/png.zig`, or `ffmpeg`. The viewer has no files to open, so it hands
   ztraj's XTC, TRR, DCD and NetCDF readers the bytes it was given (`src/wasm.zig`).
9. The turntables that a web page draws are played by
   `src/spin/zdepict-spin.js`. `spin-svg` gives it the primitives of
   `src/scene.zig` (`src/shapes.zig`), which it paints as `src/svg.zig`
   does; `spin-3d` the geometry of `src/mesh.zig` (`src/meshfile.zig`),
   which `src/spin/solid.js` reads and the viewer's `gl.js` draws.

## Limits

- The viewer runs in the browser's four gigabytes. `36za` (11 million atoms,
  1.2 GB of mmCIF) reads in about 2 GB and ten seconds; what does not fit
  says so. Of an entry whose text is over 256 MB the viewer keeps the atoms
  and not the text, so it plays no further models and takes no trajectory.
  As BinaryCIF (67 MB) the same entry reads in 1.8 GB and five seconds.
- The first model is drawn, with the first alternate location of each
  residue unless `--altloc` says otherwise. Water is left out unless
  `--waters` is given, and hydrogen unless `--hydrogens` keeps that of a
  chemical component or small molecule.
- Secondary structure assigned from geometry uses CA distances only. It is
  good enough to draw and should not be quoted.
- Ligands inside an entry are bonded from the entry's `chem_comp_bond`,
  with bond orders, where it has that category (current wwPDB mmCIF and
  BinaryCIF do). Otherwise, and always for PDB format and `.gro`, they come
  from the Chemical Component Dictionary (CC0, wwPDB), which zdepict
  carries, where the residue's name and its atoms are those of a component.
  A bond of the dictionary is drawn even where the model has it too long, up
  to about 4 A; beyond that a molecule is cut by its periodic box.
- Any other ligand, such as a docked `LIG`, and an XYZ file are bonded by
  distance, and double bonds are told from the lengths and angles. Of 3,726 ligands of the PDB not
  used to tune it, 86 % came out as the dictionary has them. A poor model or
  one frame of a simulation does worse, and charges and tautomers cannot be
  told. For exact bonds give the ligand as an SDF or MOL2 file.
- The viewer page carries the 275 most common components, and one written
  by `zdepict` for a file those of that file too. Others in a PDB file
  dropped on the page are bonded from the coordinates.
- Bonds between residues (glycan linkages, covalent ligands, disulfides,
  metal coordination) come from `struct_conn`, with the side chain of a
  polymer residue they end on; `--links` chooses which. The peptide bond
  that closes a cyclic peptide is a part of the chain and not one of these:
  it is drawn whatever `--links` says, and a cartoon or tube of the whole
  chain goes round without an end. In PDB format they
  come from `LINK` and `SSBOND`, where a `LINK` counts as coordination when
  one of its atoms is a metal. `struct_conn` is not read when it comes
  after `atom_site`.
- Molecules that a trajectory's periodic box has cut are made whole; those
  of a still `.gro` are not, nor is a molecule bonded to its own image.
- The viewer reads the trajectory files the command line does (DCD without
  fixed atoms), but not a `.prmtop`: give it the structure as mmCIF, PDB or
  `.gro`.
- BinaryCIF is read for entries, not for chemical components.
- In a plain SVG, painting is by depth order, so two ribbons that pass through each
  other's depth range can be layered wrongly where they cross.
