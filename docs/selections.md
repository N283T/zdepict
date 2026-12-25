# Selections and colours

How to name a part of a structure, and how to colour it.

## Selections

A selection is written much as in ChimeraX:

| | |
|---|---|
| `#2`, `#1,3` | of [several structures](cli.md#several-structures), those with these numbers; of an assembly, the copies |
| `/A`, `/A,B` | chains, by the ids `--chain-ids` chooses |
| `:10`, `:10-20`, `:10,15,20-30` | residues by the authors' number |
| `:52A`, `:100-100C` | the same with insertion codes; `:52` is 52, 52A and the rest |
| `:HEM`, `:ALA,GLY`, `:759` | residues by component id; one of digits alone where no residue has that number |
| `@CA`, `@N,CA,C` | atoms by name |
| `@O*`, `:?A?`, `/S*` | names with wildcards: `*` any letters, `?` one |
| `element O`, `elem FE,ZN` | atoms by element |
| `#2/A:10-20@CA` | any of these together, in this order, each narrowing the one before |
| `all`, `protein`, `nucleic`, `polymer` | |
| `ligand`, `ion`, `hetero` | a hetero group of several atoms, of one atom, either |
| `helix`, `strand`, `coil` | protein residues by secondary structure, a coil being neither |
| `within 4 of <selection>` | every residue with an atom 4 A or nearer to it |
| `b>=70`, `b<50` | atoms by B-factor (pLDDT in an AlphaFold model) |
| `~x`, `x & y`, `x \| y`, `( )` | not, and, or (also as words), binding in that order |

`--sticks <selection>` draws the side chains of the residues it names.
`--paint <selection>=<hex>` colours them over any colouring, a later one
over an earlier one.

```sh
zdepict 4hhb.cif --chain-ids auth \
  --sticks 'within 4.5 of /A:HEM & protein' \
  --paint '/A:58,87=#e0a020' --paint '/A:HEM=#30a060'
```

`--spotlight <selection>` keeps the colours of what it names and lets the
rest fade to pale grey. The light falls off with distance: what touches the
selection keeps a part of its colour, so that a chain is seen with its
interfaces and a ligand with its site.

| ![a chain](gallery/own-spotlight-chain.png) | ![a site](gallery/own-spotlight-site.png) |
|---|---|
| `--style surface --spotlight /A` | `--spotlight ':HEM & /A' --center-on ':HEM & /A' --zoom 2.2` |

`helix`, `strand` and `coil` colour a cartoon by its secondary structure in
colours of your own, and wildcards name a family of chains at once: the
chains of the human ribosome's large subunit are L and something, those of
the small one S and something.

| ![helices, strands and coil](gallery/own-paint-ss.png) | ![two families of chains](gallery/own-chain-families.png) |
|---|---|
| `--paint 'helix=#e0705a' --paint 'strand=#3b6fb6' --paint 'coil=#d9d2c3'` | `--chain-ids auth --chain-color 'L*=#3b6fb6,L5=#a9c4e4,S*=#e08a3c,S2=#f3cf9f'` |

<details><summary>More on selections</summary>

- Chains are the file's own `label_asym_id` unless `--chain-ids auth`.
  Residue numbers are the author's `auth_seq_id`, the one papers use, or
  `label_seq_id` where there is no other, whichever ids name the chains.
  So `/A:30-280` is, by default, the chain whose `label_asym_id` is A,
  residues 30 to 280 as the authors number them.
- An antibody's or a tRNA's residues of one number are told apart by their
  insertion codes, in either case: `:100A`. `:100` is all of them, `:100 &
  ~:100A-100Z` the one without a code. In a range the residue without a code
  comes first, then A, B and so on, and an end without a code takes in
  all of its number: `:100A-101`.
- Some component ids look the same, such as 52A. `:52A` is that component
  where the entry has it, else the residue; `:52A-52A` is always the
  residue.
- Others are digits alone, such as 759. There the number comes first: `:759`
  is residue 759 where any chain has one, else the component. With a
  wildcard it is always the component: `:759*`.
- In mmCIF a ligand has a `label_asym_id` of its own. A polymer chain
  brings the ligands and waters deposited with it, those that share its
  `auth_asym_id`, so `/A:HEM` is chain A's haem by either ids, and `/A &
  protein` is the chain alone. A ligand's own `label_asym_id` (`/E`) names
  it alone.
- Wildcards work in atom, residue and chain names alike, and `*` matches none
  too. Names match whole and ignore letter case, but for chain ids,
  where `A` and `a` are two chains: `@O*` is `O`, `OG`,
  `OD1`, `O1A`; `:H?M` any three-letter name from H to M. `element O` (or
  `elem O`) names atoms by element, which a ligand with oxygens named
  `O1`, `O2A` and `OXT` needs: `:HEM & element FE` is the iron of each
  haem.
- `helix`, `strand` and `coil` go by the secondary structure the cartoon
  draws, which `--ss` chooses, whatever the style. They name protein
  residues whole, so `--paint 'helix=#ff7a66' --paint 'strand=#4a7cd0'`
  colours a cartoon and `--style-where 'helix=surface'` wraps its helices.
- `within` includes the residues of the selection itself.
- `b` compares each atom's `B_iso_or_equiv`, also as `b>`, `b<=`, `b=`. In
  a predicted model it is the pLDDT, 0 to 100, so `b<50` is very low
  confidence and `b>=90` very high; in a crystal structure higher is more
  mobile.
- Hydrogen is never selected, and water only when `--waters` keeps it
  (as `:HOH`). What is drawn is always whole residues.
- A word and an address are joined with `&`: `protein & @CA`, not
  `protein@CA`, which is refused with a message that gives the one meant.
- A selection that selects nothing is no error, but each of `--paint`,
  `--style-where`, `--over`, `--sticks`, `--spotlight` and the `--where` options that
  matches no atom gets a warning on standard error, such as `zdepict:
  4hhb: warning: --paint '/Q' selects nothing`. The picture is drawn and
  the exit status is unchanged. So does a chain or a ligand that
  `--chain-color`, `--chain-style`, `--hatch-angle`, `--solid` or
  `--ligand-color` names and that is not there: `--chain-color 'Q' names
  no polymer chain`. `--hide ':HOH'` gets none where the entry has waters
  and `--waters` is not given: they are hidden already.
- `--sticks` draws side chains as `--pocket` does around ligands.

</details>

<details><summary>More on --spotlight</summary>

- Residues are lit whole. Up to 3.5 A away a residue keeps 60 % of its
  colour, and none at `--spotlight-reach` (8 A unless given);
  `--spotlight-reach 0` lights the selection alone.
- What fades keeps a trace of its hue and of its lightness, so that chains
  are still told apart; `--spotlight-dim 0.5` fades it half as far.
- It fades towards `--background`, or the look's own paper, so that on a
  dark one it turns dark. It works in every style, look and format.
- It is over `--paint` and every other colour. A selection that selects
  nothing leaves every colour as it is.

</details>

<details><summary>More on --paint</summary>

- Where atoms are drawn one by one (sticks, balls, `atoms`, the ligands,
  the side chains of `--sticks` and `--pocket`), and on a surface, it
  colours only the atoms it names. A ribbon, tube, putty and `residues`
  have one colour a residue, so there it colours the whole residue of any
  atom named: `/A:30-40@CA` colours the ribbon of residues 30 to 40.
- On a surface a paint ends in a line, as two chains do, where the colours
  of a gradient such as `--color rainbow` run into each other.
- A selection with an atom or element term (`@NE2`, `@O*`, `element N`)
  paints exactly those atoms, whatever their element: `--paint
  ':HEM@N*=#ff00ff'` colours the four nitrogens of each haem.
- A selection of whole residues alone (`:HEM`, `/A:87`, `ligand`) paints
  their carbon atoms; the other atoms keep their elements' colours, unless
  `--element-color` names their element (or `*`), which the paint is
  over: `--element-color '*=#1d1d1d' --paint ':RWF=#d12a1f'` draws warfarin
  all red among black ligands. An ion, a sulfate or a water has no
  carbon, so `:CA`, `:SO4` and `:HOH` paint all of it.
- A paint of whole residues after one of atoms gives those atoms back
  their elements' colours.

</details>

## Chain ids

Options and selections name a chain by its
`label_asym_id`, the id the file keeps. `--chain-ids auth` makes them take
`auth_asym_id`, the authors' id that papers use.

<details><summary>More on --chain-ids</summary>

- The authors' ids are such as `H` and `L` of an antibody. In mmCIF the
  two often differ, and one author id covers every label chain that
  carries it. A PDB file has one id.

</details>

## Colours

| `--color` | Colours by |
|---|---|
| `chain`, `entity` | one palette colour per chain, or per entity |
| `ss` | helix, strand and coil |
| `rainbow` | blue at the start of each chain to red at its end |
| `plddt` | AlphaFold's confidence bands, from the B-factor column |
| `element` | element, carbon in the colour of its chain |
| `bfactor` | B-factor, blue (low) through white to red (high) |
| `hydrophobicity` | Kyte and Doolittle's hydropathy, blue through white to orange |
| `residue` | a colour for each kind of amino acid and nucleotide |
| `model` | one palette colour per structure drawn together, or per copy of an assembly |

| Option | Effect |
|---|---|
| `--palette colorblind` | Okabe and Ito's set. |
| `--ramp '#ffe98a,#ff8a12,#d8280c'` | Colours of your own for the scale of `bfactor` and `rainbow`. |
| `--ramp-range 10,60` | What the ends of that scale stand for. |
| `--chain-color '*=#c8c8c8,A=#d04a4a'` | Chain A in red among grey ones. |
| `--ligand-carbon '#hex'` | The ligands' carbon atoms. |
| `--ligand-color 'HEM=#ff3030'` | Every ligand with this component id in one colour. |
| `--element-color 'C=#f4c9a8,O=#ff7a90'` | The colours of elements. |

A colour is written `#rgb` or `#rrggbb`; anything else, such as `red`, is
a usage error (exit status 2).

<details><summary>More on colours</summary>

- `element` is what `sticks` and `balls` use by default, where every atom
  but carbon keeps its element's colour under any colouring; a cartoon has
  no atoms to colour and draws `chain`.
- `bfactor` colours by residue, over two standard deviations either side
  of the entry's mean. `hydrophobicity` runs from hydrophilic (blue) to
  hydrophobic (orange).
- `--ramp` takes 2 to 32 colours, evenly spaced from the low end of the
  scale to the high one, and `--ramp-range` the values at its ends: for
  `bfactor` in the B-factor column, which may hold anything, such as
  conservation or RMSF; for `rainbow` the residue's number, as a selection
  names it, so that chains of which different parts were seen have the same
  colours in the same places. What lies beyond an end has its colour. Give
  two pictures the same range to compare them. In `putty` the colours
  follow both, and the thickness still the entry's own values. The legend
  shows the scale with its ends.
- The colour error's message names the value, such as `#1bc50000`.
- `--chain-color` is over any colouring; `*` is every chain not named.
- Chain ids take wildcards there too: `'S*=#f0a21a,S*B=#ffd45e'` colours
  the chains S1A, S1B, S2A and so on in two colours. A chain's own id is
  over a pattern that fits it, a pattern over `*`, and of two patterns that
  fit the later counts. Letter case matters. `--chain-style`, `--solid`
  and `--hatch-angle` read chain ids the same way.
- `--ligand-color` colours all of a ligand's atoms, over `--ligand-carbon`
  and the element colours (letter case does not matter); `--paint` is over
  it. It applies to every style and to SVG.
- `--element-color` applies wherever atoms are coloured by element:
  ligands, sticks and balls, and small molecules. `*` is every element
  not listed, so `'*=#ff5fa2'` draws a small molecule in one colour. The
  carbon of a protein or nucleic acid takes its chain's colour, and leaves
  it only for a `C=` of its own, not for `*`: under `--color element`, the
  default of sticks and balls, and on chains without a `--chain-color`.
- On a small molecule `--ligand-carbon` sets the carbon colour, and
  `--style sticks` draws the bonds without balls. `--ligand-color`,
  `--paint` and `--ligand-scale` treat it as a ligand of its id (`UNL` for
  a SMILES string); it has no chain for `--chain-color` to name.

</details>

## Ring and copy colours

`--ring-colors '#d04a4a,#c8c8c8'` colours the
chains in turn, clockwise round the picture. `--copy-colors
'#d04a4a,#4a7cd0'` colours each copy of an assembly in one colour.
`--strand-colors '5:#d3142a,#ffffff'` colours a filament by its strands.

<details><summary>More on --ring-colors, --copy-colors and --strand-colors</summary>

- `--ring-colors` takes the polymer chains of every copy, by the centre of
  their trace round the middle of the finished picture, the list over
  again past its end.
- With `--along` or `--upright-axis` the chains are ranked by the angle of
  their trace's centre about that axis, in three dimensions, seen down the
  axis clockwise from twelve o'clock. Down `--along`, twelve o'clock is up
  the picture. Along `--upright-axis` the ring is seen from its upper end
  and twelve o'clock is toward the reader: the first colour goes to the
  chain nearest the reader, and the rest follow, in the picture, first to
  the left. With both options, `--along`'s axis is used.
- Where `--rotate` turns the axis nearly along the direction twelve
  o'clock would take, the other direction stands in.
- A ring whose subunit is two chains alternates within the subunit too;
  name those chains with `--chain-color` instead.
- `--copy-colors` gives the first colour to copy 1 (the numbers `--list`
  gives), the list over again past its end.
- `--strand-colors` finds the axis of the helix that the copies of an
  assembly lie on (`--assembly 1`), and the turn and rise from one to the
  next, and counts them up the axis from copy 1: of `n` strands, every
  `n`-th is in one. A copy the file leaves out leaves a gap, and the
  strands past it stay in step. The number of strands is a matter of how
  the helix is seen: actin is 2 (or 1), bacterial flagella are often shown
  as 11, 5 or 6. A list shorter than that goes over again, and without
  `n:` there are as many strands as colours. `--verbose` says what the
  turn and the rise are.
- Where the helix has several subunits at each height, as many amyloids
  have two, the number is a multiple of those.
- Where there is one copy, and the file gives the subunits as chains, the
  chains of the entity with the most of them are ordered, and each chain of
  another entity by its place from the first of its own. A PDB file names
  no entities, so there it takes an mmCIF file. Three subunits at
  least make a helix; without one a warning says so.
- A chain named in `--chain-color` keeps its colour over all three.
  `--ring-colors` is over `--strand-colors`, that over `--copy-colors`, and
  the `*` of `--chain-color` is under them all.

</details>
