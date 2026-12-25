# Styles

What a structure is drawn as, chain by chain and residue by residue.

```bash
zdepict -o 4hhb.png --style surface 4hhb.cif.gz
```

| Style | What it draws |
|---|---|
| `auto` | `cartoon`, or `atoms` above 3500 residues (the default). Ligands without a polymer are balls and sticks, as beside a cartoon. |
| `cartoon` | Ribbons, arrows and tubes, a rod per base, ligands as ball and stick. |
| `backbone` | One smooth tube along each chain. |
| `putty` | That tube, thicker where the B-factor is higher. |
| `sticks` | Every heavy atom's bonds as thick sticks. |
| `balls` | The same bonds as thin sticks between balls. |
| `atoms` | One sphere per heavy atom. |
| `residues` | One sphere per residue. |
| `surface` | The molecular surface, with the ligands on it. |
| `hidden` | Only what `--style-where` and `--chain-style` name, and the ligands. |

| Option | Effect |
|---|---|
| `--helix cylinder` | Helices as straight cylinders. |
| `--nucleic slabs`, `rings` | A box over each base, or the sugar and base rings filled. |
| `--nucleic-scale 1.6` | Thicker (or thinner) nucleic acid in a cartoon, tubes and bases alike, 0.2 to 5. |
| `--backbone-scale 0.3` | Thinner (or thicker) `backbone` tubes, 0.2 to 5. |
| `--surface-smooth 3` | A smoother surface of fewer, rounder lobes, 0.5 to 6 (default 1). |

<details><summary>More on the styles</summary>

- `auto`: an SVG that is `--svg plain` uses one disc per residue above
  6000 residues.
- `cartoon`: helices are ribbons, strands arrows, coil and nucleic acid
  backbone tubes. With `--helix cylinder` the loops either side of a
  cylinder run to the middle of its ends. `--nucleic slabs` and `rings`
  need the base's atoms and fall back to the rod without them; `--svg
  plain` always draws the rod.
- A chain is drawn in one piece where neighbouring trace atoms are within
  4.5 A in a protein (`CA`) and 8.5 A in a nucleic acid, and is cut where
  they are farther apart. Where that cuts a stretched or coarse model at one
  step in ten or more, a warning says so; bring its atoms closer, or draw it
  with `--style residues`.
- `backbone` draws the tube whatever the secondary structure.
  `--backbone-scale` also applies to `--within backbone`, not to `putty`
  or a cartoon's coil. `--nucleic-scale` is the one for a cartoon's nucleic
  acid (and for that of `putty`): in a small picture, or one of a ribosome
  or a nucleosome, 1.5 to 2 keeps the strands and their colours readable.
- `putty`: the radius runs from 0.2 A at the entry's lowest B-factor to
  1.5 A at its highest (two standard deviations either side of the mean),
  and it is coloured by B-factor unless told otherwise.
- In `sticks` and `balls` the bonds inside a residue are those its
  component records, in the file or else in the Chemical Component
  Dictionary, or atoms closer than their covalent radii and 0.4 A;
  residues are joined `C` to `N` and `O3'` to `P`.
- `surface` is the surface of the polymer, the ligands as ball and stick
  on it. It is a Gaussian surface: the level set of a sum of Gaussians,
  one per atom, a sphere of the van der Waals radius plus 0.3 A around a
  lone atom. It is not the solvent-excluded surface, but like it, it
  closes holes a 1.4 A probe cannot pass.
- The surface is sampled on a grid of 0.8 A. One grid holds all that is
  drawn as a surface, the empty space between and what lies outside the
  picture included, and it has a limit to its size: a large structure, or
  parts far apart, get a coarser one, and rounder, larger lobes. The limit
  grows with the picture's pixels, `--supersample` included, up to five
  times, so a large picture of an assembly shows finer knobs than a small
  one. `-v` reports a grid coarser than 0.8 A, and a warning says so where
  its points are 10 pixels apart or more. For a finer one `--hide` the
  chains the picture does not need.
- Each patch takes the colour of the atom nearest it, so every colouring
  applies; `element` colours it by atom.
- With `--svg plain` the surface is its faces toward the reader in two tones, with
  ink along its outline and where two chains meet, on a grid of 1.2 A or
  more to keep the file near 1 to 2 MB.
- `--surface-smooth` swells the surface a little; 0.5 follows the atoms
  more closely. It never makes one bead of a protein: the large knobs stay
  (the small inhibitor 5pti is five or six lumps at 6). A lone atom stays
  a sphere of its radius at any setting. The picture and `--trim` are
  fitted to the surface as it swells, so none of it is cut.

</details>

## Secondary structure

Helices and strands come from the file's records,
and from geometry for chains it records none for. `--ss file` takes the
records alone; `--ss compute` (or `--reassign-ss`) geometry alone.

```text
$ zdepict 1crn.cif.gz --ss file --where-b /A -o 1crn.png | cut -f8 | tr -d '\n'
EEEE--HHHHHHHHHHHHH---HHHHHHHH-EEEE-----------
$ zdepict 1crn.cif.gz --ss compute --where-b /A -o 1crn.png | cut -f8 | tr -d '\n'
-------HHHHHHHHHHHH----HHHHHH-----------------
```

<details><summary>More on --ss</summary>

- The records are `struct_conf` and `struct_sheet_range` (mmCIF,
  BinaryCIF) or `HELIX` and `SHEET` (PDB). Geometry is used only for
  protein chains.
- With `auto` (the default), an entry that records helices but no strand
  (as AlphaFold DB models do) is assigned from geometry where that finds
  strands.
- With `--ss file` a chain the records leave out is coil.
- `-v` says which it was: "recorded", "assigned" (with the reason where
  the file records no strands) or "none (the file records none)".
- The assignment from geometry is TM-align's, on CA atoms alone
  (`src/secondary.zig`): cruder than DSSP.
- Everything that shows secondary structure follows `--ss`: the cartoon,
  `--helix cylinder`, `--color ss`, PNG, SVG, the viewer, movies and
  `--where-b`.

</details>

## Chains

`--chain-style A=surface,C=hidden` draws chains in a style of
their own, or leaves them out; the rest keep `--style`. `A=ligands-only`
hides a chain but not its ligands, and `*` is every chain not named. `S*`
is every chain whose id starts with S.

<details><summary>More on --chain-style</summary>

- `--chain-style '*=ligands-only'` draws the ligands alone.
- Several chains share a value as `E,H=surface` or `E+H=surface`: an id
  with no `=` takes the value of the next pair. `--chain-color`,
  `--ligand-color` and `--element-color` read lists the same way.
- A ligand goes with the chain it was deposited with (the same
  `auth_asym_id`, as the haem of a haemoglobin chain): a hidden chain
  hides it unless the chain is `ligands-only`, and a drawn chain draws it
  in the style of `--ligands`, whatever the chain's style. So
  `'*=hidden,A=cartoon'` keeps chain A's ligands. Naming a ligand's own
  `label_asym_id` (`C=hidden`) speaks for it alone; `*` and patterns such
  as `S*` reach only ligands deposited with no chain.
- `--ligands` chooses how ligands are drawn, not which: `--ligands sticks`
  does not bring back those of a hidden chain. With an assembly,
  `--chain-style '*=hidden,A#2=surface'` draws the ligands of the second
  copy of A alone.

</details>

## Residues

`--style-where '<selection>=<style>'` draws the residues a
[selection](selections.md) names in a style of their own. It may be given
several times, a later one over an earlier one.

```sh
# an AlphaFold model: the confident core as a surface, the tails as thread
--style backbone --backbone-scale 0.35 --style-where 'b>=70=surface'
# one stretch atom by atom; one stretch cut out of a surface
--style cartoon --style-where '/A:40-60=sticks'
# three residues as sticks, with the ligands, and nothing else
--style hidden --style-where ':94,96,119=sticks'
```

<details><summary>More on --style-where</summary>

- The style is after the last `=`, so `b>=70=surface` is the selection
  `b>=70`. It is over `--chain-style`.
- `--style hidden` is short for `--chain-style '*=ligands-only'`, so a
  chain `--chain-style` names keeps its style (`--style hidden
  --chain-style A=cartoon` is chain A alone), and `--ligands none` leaves
  the named residues alone. The picture is fitted to what is drawn.
- A selection names whole residues: a residue with any atom selected
  takes the style. Only polymer residues do; ligands go with `--style`
  and `--chain-style`, and `--hide` leaves them out.
- Each run of residues of one style is drawn as a chain of its own, in the
  whole chain's colours (`--color chain`, the rainbow, `--chain-color`,
  `--paint`, B-factors) and its secondary structure. Runs along the trace
  (cartoon, backbone, putty) are carried on to the next residue's trace
  atom, so they meet what follows with no gap. A chain's runs drawn as a
  surface are one surface.
- Under `--see-through` the residues drawn as a surface are the glass.

</details>

## Hiding

`--hide '<selection>'` leaves out what a selection names,
polymer residues and ligands alike, and `--show '<selection>'` brings back
what an earlier `--hide` left out. Both may be given several times, a
later one over an earlier one.

```sh
# a stretch cut out of a surface; the ligands of crystallisation left out
--style surface --hide ':100-140'
--hide ':SO4,PEG,GOL'
# one chain and the haem, and nothing else
--hide all --show '/A | :HEM'
# only what lies near the haem
--style sticks --hide '~(within 5 of :HEM)'
```

<details><summary>More on --hide</summary>

- A selection names whole residues, as in `--style-where`.
- `--show` brings back only what `--hide` left out: a chain hidden by
  `--chain-style A=hidden` stays hidden.
- `--hide /A` hides chain A with the ligands and waters deposited with
  it, as `--chain-style A=hidden` does (see [Selections](selections.md)).
- What is hidden is not drawn, not fitted to (`--upright`, `--lengthwise`
  and the frame go by what is drawn, not with `--keep-frame`) and not
  written by `--where`. A link to it is not drawn either, nor the side
  chain it would bring, and a hidden ligand brings no `--pocket` side
  chains.
- With `--waters`, a water is `:HOH`.

</details>

## Ligands

`--ligands` draws ligands as `auto` (ball and stick),
`sticks`, `spheres` or `none`.

| Option | Effect |
|---|---|
| `--ligand-scale 2.5` | Ligands' sticks and spheres this many times as thick, 0.2 to 5. |
| `--hide ':OLA,PEG,SO4'` | Leaves out every ligand with these component ids (see [Hiding](#hiding)). |
| `--pocket 4` | Adds the side chains within 4 A of a ligand, as sticks. |

<details><summary>More on ligands</summary>

- `--ligand-scale` applies in every style and in SVG. With `--ligands
  sticks` each atom is a joint as thick as a single bond's stick, so
  `--ligands sticks --ligand-scale 2.2` is a thick stick rather than a
  chain of large balls. A lone ion is a sphere either way.
- A double bond keeps its spacing, so its two sticks merge when thick. The
  side chains drawn with the ligands (`--pocket`, `--sticks`, links) keep
  their own size.
- The picture is fitted to what is drawn: larger ligands, and what is left
  after `--hide` (not with `--keep-frame`).
- A link to a ligand that is not drawn (hidden, or in a hidden chain) is
  not drawn either, nor the side chain it would bring, and a hidden ligand
  brings no `--pocket` side chains.
- `--pocket` adds the side chains to a cartoon, tube or putty. A residue
  counts when any atom is within the distance of a hetero atom (ions and
  additives included, waters not). The sticks end on the ribbon: carbon in
  the colour of its residue, the rest by element. An amino acid is drawn
  from `CB` on (a glycine shows nothing), a nucleotide whole. It needs
  `--ligands` other than `spheres` and `none`, as links do; the side chains
  that `--sticks` names are drawn with any `--ligands`. Side chains a link shows (a
  disulfide's cysteines, a glycosylated asparagine) are coloured the same
  way.

</details>

## Waters

`--waters` draws the water of a crystal structure as a small
ball on each oxygen. These options keep only some waters, and each
implies `--waters`:

| Option | Keeps |
|---|---|
| `--waters-within 3.5` | Waters 3.5 A or nearer to a polymer atom. |
| `--waters-where <selection>` | Waters the selection selects, such as `'within 6 of :HEM'`. |
| `--waters-buried` | Waters no solvent can reach. |

```sh
zdepict 3zoj.cif.gz --waters --style surface --see-through 0.3 --ligands-over -o pore.png
```

shows the line of waters in the pore of an aquaporin.

<details><summary>More on waters</summary>

- Waters are `HOH` and `DOD`, and are not read without `--waters`. The
  ball is 0.55 A (an ion's is 1.25 A), in oxygen's colour.
- Given together, the three options keep a water only where each keeps
  it. `--list` counts the waters kept on its `waters` line.
- `--waters-within` measures to polymer atoms of any chain, drawn or
  hidden: 3.5 keeps the buried waters and the first shell, 2.5 fewer, 5
  the second shell too. Other ligands do not count.
- `--waters-where` selects among all atoms, waters included, so
  `'/A:2001-2010'` names ten waters by number. A selection that selects no
  water is warned of only where it selects nothing at all.
- A water is a ligand of one atom: it follows `--ligands`,
  `--ligand-scale` (or `--water-scale`, 0.2 to 5, where given),
  `--hide :HOH` and `--ligands-over`, and `--element-color
  'O=#40c0ff'` recolours it in every style. In a selection it is `:HOH`,
  and one of the `ion`s.
- The view is chosen without the waters, so `--waters` does not turn the
  picture, but the picture is fitted to them. With `--keep-frame` it is
  not: every atom stays at the same pixel with or without waters, and a
  water far out may fall past the edge.
- A water's link to something left out is left out with it.
- `--waters-buried` keeps waters with no solvent-accessible surface,
  following Shrake and Rupley: 10,000 points on a golden-angle spiral
  round the oxygen, at its radius plus a 1.4 A probe; a point inside
  another atom's sphere (also grown by the probe) is covered, and the
  water is buried when every point is. Bondi's radii: carbon 1.70,
  nitrogen 1.55, oxygen 1.52, every other element 1.80 A. Hydrogens are
  not read. A water whose open surface is smaller than one point's share
  (about 0.01 A²) counts as buried.
- The atoms that cover a water are every atom that is not water, as read:
  the first model, the alternate location drawn, every copy of an
  `--assembly`, and chains and ligands hidden from the picture. Other
  waters do not count, and neither does the crystal lattice unless
  `--assembly` builds it.
- In a selection `ligand` is a hetero group of several atoms and `ion` one
  of one atom, waters included. So `--where-centroid ligand` leaves out
  ions and waters, `'ion | ligand'` gives them all, and `'ligand | (ion &
  ~:HOH)'` all but the waters.

</details>

## See-through

`--see-through 0.35` draws the surface chains as glass of
that opacity over the rest, so a ligand it buries shows through. PNG only.

```sh
zdepict 1flv.cif --style surface --see-through 0.25 --glass '#dfeaf4' \
  --glass-shade 0 --glass-rim 1 --glass-ink '#ffffff' --within cartoon \
  --ligands-over --background '#06080e' -o drop.png
```

| Option | Effect |
|---|---|
| `--within cartoon` | Also draws the glass chains in this style under it. |
| `--solid A,B` | Keeps those chains' surface opaque, under the glass. |
| `--glass '#ffffff'` | One colour for the glass. |
| `--glass-shade 0` | No shading on the glass: an even veil. |
| `--glass-rim 1` | Clear face-on, opaque edge-on, like a drop of water. |
| `--glass-rim-color '#ffffff'` | The colour the glass turns to at its edge. |
| `--glass-ink '#ffffff'` | The glass's outline colour. |
| `--ligands-over` | Draws the ligands again over the glass. |
| `--over ':CRO'` | Draws these residues over the glass too, as sticks. |
| `--over-style cartoon` | Draws them in this style instead. |
| `--over-color '#e0309a'` | Those residues in one colour. |
| `--over-scale 2` | Multiplies their radius, 0.2 to 5. |

The fold can lie on the surface instead of in it: `--see-through 1` keeps
the surface opaque, and `--over polymer --over-style cartoon` draws the
cartoon on top.

```sh
zdepict 4hhb.cif.gz --style surface --see-through 1 --surface-smooth 3 \
  --glass '#f2f0ea' --over polymer --over-style cartoon --ligands-over \
  --look soft -o fold-on-surface.png
```

<details><summary>More on --see-through</summary>

- The example is a clear drop with a white rim on a dark ground. On a
  light ground the same settings with `--glass '#9cc4e4'` and the default
  ink give frosted glass.
- It applies to the chains whose style is `surface`. The glass takes the
  colours of its chains and dims what is under it; what stands in front
  of it is behind the glass too.
- `--solid` makes a solid inner shell inside an outer one of glass; a
  chain it names that is not drawn as a surface is drawn as usual. In the
  `sticker` look the white border follows the glass alone, and is opaque
  white where nothing is under it, over a `--background` too.
- With `--glass` the chains under the glass keep their colours, and the
  glass is one body, with no ink where its chains meet (in `silhouette`,
  one shape).
- `--glass-shade` runs from 0 (the glass's colour alone, with its outline)
  to 1 (the default: shaded by light, contact shadows and fog, which makes
  it murky on a dark background).
- `--glass-rim` 0 (the default) is `--see-through` everywhere, 0.5 in
  between. The rim's opacity follows the cube of 1 - n.v. A full rim
  clears the face to 0.15 of `--see-through` up to 0.25, and by less
  above, so denser glass stays denser: face-on, 0.25 becomes 0.04, 0.5
  becomes 0.22 and 0.8 becomes 0.62.
- `--glass-rim-color` (default: the glass's own) rises closer to the
  silhouette than the opacity does (with the square), so turning faces
  keep the glass's colour; it lies on the glass, not on its outline.
  Coloured glass on black is not darkened by the rim: it is its full
  colour edge-on.
- `--glass-ink` is untinted.
- The glass is mixed with the background by `--see-through` where nothing
  is under it. Coloured glass on a coloured background therefore reads
  faint (blue at 0.25 on yellow is a faint olive). Raise `--see-through`,
  keep `--glass-rim` at 0.5 or less, or leave out `--glass-rim-color`.
- `--ligands-over` draws the ligands in their own colours undimmed, with
  the fog of the picture as a whole. The pale looks stay pale there:
  `sketch` and `hatch` keep a fifth of the colour (`--saturation 3` keeps
  more), and `neon` draws a glowing rim on a dark face.
- `--over` draws its residues as sticks by element, carbon in the
  residue's colour, whether or not they are drawn under the glass, and a
  ligand it names in the ligands' style. With `--ligands-over` both are
  one layer, sorted by depth together. `--paint` is over `--over-color`,
  and `--ligand-scale` does not apply to what `--over` lifts.
- `--over-style` takes any style but `surface`. A cartoon over the surface
  has the colours of its chains, as the surface has: tell them apart with
  `--glass` (one colour for the surface) or `--over-color` (one for the
  cartoon), or with a smooth surface (`--surface-smooth 3`). All of it is
  drawn, that of the chains behind too, sorted by depth. `--over-scale`
  multiplies the tubes of `backbone` there, and does nothing to a cartoon.

</details>

## Copies of an assembly

With `--assembly` the copies of a chain share
its id: `A` names every copy, and `A#2` the second copy alone.

```sh
zdepict 5bps.cif.gz --assembly 1 --along 10 \
  --chain-color '*=#c8c8c8,A#1,C#1,E#1,B#2,D#2=#d04a4a' -o ring.png
```

<details><summary>More on copies</summary>

- The example stripes a ring of ten.
- `A#2` works in `--chain-color`, `--chain-style` and `--solid`; `A#2` is
  over `A`, which is over a pattern (`S*#2`, then `S*`), then `*#2`, then
  `*`.
- Copies are counted from 1 in the order the assembly's operators make
  them (the seventh field of `--where`). `--list --assembly 1` names each:

```text
chain	A#1	auth A#1	protein	74 residues
...
chain	A#2	auth A#2	protein	74 residues
ligand	EFO	chain K#2	auth B#2	56 atoms	Oligomycin A
```

- Without `--assembly`, or of an assembly of one copy, `A#1` is chain A.

</details>
