# Gallery

What zdepict draws, option by option. Under each picture is what the
command was given: the entry and the options, as in

```bash
zdepict -o 4hhb.png 4hhb.cif.gz --style surface
```

On a small screen the pictures stand alone: tap one for its options.

Entries are named by their PDB ID. Every picture here is drawn by
[scripts/gallery.sh](../scripts/gallery.sh), which also writes this page.

## Styles

What the structure is drawn as. Without `--style` a protein or nucleic acid is a cartoon, and a very large structure something coarser.

<table>
<tr><td width="25%"><img src="gallery/style-cartoon.png" alt="4hhb"></td><td width="25%"><img src="gallery/style-backbone.png" alt="4hhb --style backbone"></td><td width="25%"><img src="gallery/style-putty.png" alt="4hhb --style putty"></td><td width="25%"><img src="gallery/style-residues.png" alt="4hhb --style residues"></td></tr>
<tr><td><code>4hhb</code></td><td><code>4hhb --style backbone</code></td><td><code>4hhb --style putty</code></td><td><code>4hhb --style residues</code></td></tr>
<tr><td width="25%"><img src="gallery/style-sticks.png" alt="4hhb --style sticks"></td><td width="25%"><img src="gallery/style-balls.png" alt="4hhb --style balls"></td><td width="25%"><img src="gallery/style-atoms.png" alt="4hhb --style atoms"></td><td width="25%"><img src="gallery/style-surface.png" alt="4hhb --style surface"></td></tr>
<tr><td><code>4hhb --style sticks</code></td><td><code>4hhb --style balls</code></td><td><code>4hhb --style atoms</code></td><td><code>4hhb --style surface</code></td></tr>
</table>

## Looks

How it is drawn: line, light and paper. `toon` is the default for cartoons, `flat` for the rest.

<table>
<tr><td width="25%"><img src="gallery/look-toon.png" alt="4hhb --look toon"></td><td width="25%"><img src="gallery/look-flat.png" alt="4hhb --look flat"></td><td width="25%"><img src="gallery/look-soft.png" alt="4hhb --look soft"></td><td width="25%"><img src="gallery/look-sketch.png" alt="4hhb --look sketch"></td></tr>
<tr><td><code>4hhb --look toon</code></td><td><code>4hhb --look flat</code></td><td><code>4hhb --look soft</code></td><td><code>4hhb --look sketch</code></td></tr>
<tr><td width="25%"><img src="gallery/look-comic.png" alt="4hhb --look comic"></td><td width="25%"><img src="gallery/look-hatch.png" alt="4hhb --look hatch"></td><td width="25%"><img src="gallery/look-blueprint.png" alt="4hhb --look blueprint"></td><td width="25%"><img src="gallery/look-chalk.png" alt="4hhb --look chalk"></td></tr>
<tr><td><code>4hhb --look comic</code></td><td><code>4hhb --look hatch</code></td><td><code>4hhb --look blueprint</code></td><td><code>4hhb --look chalk</code></td></tr>
<tr><td width="25%"><img src="gallery/look-neon.png" alt="4hhb --look neon"></td><td width="25%"><img src="gallery/look-cyber.png" alt="4hhb --look cyber"></td><td width="25%"><img src="gallery/look-sticker.png" alt="4hhb --look sticker"></td><td width="25%"><img src="gallery/look-silhouette.png" alt="4hhb --look silhouette"></td></tr>
<tr><td><code>4hhb --look neon</code></td><td><code>4hhb --look cyber</code></td><td><code>4hhb --look sticker</code></td><td><code>4hhb --look silhouette</code></td></tr>
<tr><td width="25%"><img src="gallery/look-cutout.png" alt="4hhb --look cutout"></td><td width="25%"><img src="gallery/look-line.png" alt="4hhb --look line"></td><td width="25%"><img src="gallery/look-contour.png" alt="4hhb --look contour"></td><td width="25%"><img src="gallery/look-papercut.png" alt="4hhb --look papercut"></td></tr>
<tr><td><code>4hhb --look cutout</code></td><td><code>4hhb --look line</code></td><td><code>4hhb --look contour</code></td><td><code>4hhb --look papercut</code></td></tr>
<tr><td width="25%"><img src="gallery/look-stained.png" alt="4hhb --look stained"></td><td width="25%"><img src="gallery/look-engraving.png" alt="4hhb --look engraving"></td><td width="25%"><img src="gallery/look-origami.png" alt="4hhb --look origami"></td><td width="25%"><img src="gallery/look-wagara.png" alt="4hhb --look wagara"></td></tr>
<tr><td><code>4hhb --look stained</code></td><td><code>4hhb --look engraving</code></td><td><code>4hhb --look origami</code></td><td><code>4hhb --look wagara</code></td></tr>
<tr><td width="25%"><img src="gallery/look-pixel.png" alt="4hhb --look pixel"></td><td width="25%"><img src="gallery/look-metal.png" alt="4hhb --look metal --style surface"></td><td width="25%"><img src="gallery/look-metal-silver.png" alt="1kx5 --look metal --metal silver --style surface"></td><td width="25%"><img src="gallery/look-glaze.png" alt="4hhb --look glaze --style surface"></td></tr>
<tr><td><code>4hhb --look pixel</code></td><td><code>4hhb --look metal --style surface</code></td><td><code>1kx5 --look metal --metal silver --style surface</code></td><td><code>4hhb --look glaze --style surface</code></td></tr>
<tr><td width="25%"><img src="gallery/look-lantern.png" alt="4hhb --look lantern --style surface"></td><td width="25%"><img src="gallery/look-velvet.png" alt="4hhb --look velvet"></td><td width="25%"><img src="gallery/look-velvet-rime.png" alt="4hhb --look velvet --rime --background #0b1712"></td><td width="25%"><img src="gallery/look-gingerbread.png" alt="4hhb --look gingerbread"></td></tr>
<tr><td><code>4hhb --look lantern --style surface</code></td><td><code>4hhb --look velvet</code></td><td><code>4hhb --look velvet --rime --background #0b1712</code></td><td><code>4hhb --look gingerbread</code></td></tr>
<tr><td width="25%"><img src="gallery/look-gingerbread-red.png" alt="1ubq --look gingerbread --chain-color *=#c8102e"></td><td width="25%"><img src="gallery/look-knit.png" alt="4hhb --look knit --style surface"></td><td width="25%"><img src="gallery/look-knit-red.png" alt="1kx5 --look knit --style surface --pixel-columns 64 --background #7a1420"></td><td width="25%"><img src="gallery/look-ascii.png" alt="4hhb --look ascii"></td></tr>
<tr><td><code>1ubq --look gingerbread --chain-color *=#c8102e</code></td><td><code>4hhb --look knit --style surface</code></td><td><code>1kx5 --look knit --style surface --pixel-columns 64 --background #7a1420</code></td><td><code>4hhb --look ascii</code></td></tr>
</table>

## Looks on other styles

A look goes with any style.

<table>
<tr><td width="25%"><img src="gallery/mix-atoms-comic.png" alt="1crn --style atoms --look comic"></td><td width="25%"><img src="gallery/mix-surface-hatch.png" alt="1igt --style surface --look hatch"></td><td width="25%"><img src="gallery/mix-sticks-neon.png" alt="1bna --style sticks --look neon"></td><td width="25%"><img src="gallery/mix-surface-blueprint.png" alt="6vxx --style surface --look blueprint"></td></tr>
<tr><td><code>1crn --style atoms --look comic</code></td><td><code>1igt --style surface --look hatch</code></td><td><code>1bna --style sticks --look neon</code></td><td><code>6vxx --style surface --look blueprint</code></td></tr>
<tr><td width="25%"><img src="gallery/mix-residues-sticker.png" alt="1ubq --style residues --look sticker"></td><td width="25%"><img src="gallery/mix-backbone-chalk.png" alt="1aon --style backbone --look chalk"></td><td width="25%"><img src="gallery/mix-surface-soft.png" alt="1gfl --style surface --look soft"></td><td width="25%"><img src="gallery/mix-putty-sketch.png" alt="1mbn --style putty --look sketch"></td></tr>
<tr><td><code>1ubq --style residues --look sticker</code></td><td><code>1aon --style backbone --look chalk</code></td><td><code>1gfl --style surface --look soft</code></td><td><code>1mbn --style putty --look sketch</code></td></tr>
<tr><td width="25%"><img src="gallery/mix-sticks-cyber.png" alt="1hsg --style sticks --look cyber"></td><td width="25%"><img src="gallery/mix-surface-ascii.png" alt="1ubq --style surface --look ascii"></td><td width="25%"><img src="gallery/mix-surface-engraving.png" alt="4hhb --style surface --look engraving"></td><td width="25%"><img src="gallery/mix-surface-origami.png" alt="1igt --style surface --look origami"></td></tr>
<tr><td><code>1hsg --style sticks --look cyber</code></td><td><code>1ubq --style surface --look ascii</code></td><td><code>4hhb --style surface --look engraving</code></td><td><code>1igt --style surface --look origami</code></td></tr>
<tr><td width="25%"><img src="gallery/mix-surface-wagara.png" alt="4hhb --style surface --look wagara"></td><td width="25%"><img src="gallery/mix-surface-papercut.png" alt="4hhb --style surface --look papercut"></td><td width="25%"><img src="gallery/mix-surface-stained.png" alt="1gfl --style surface --look stained"></td><td width="25%"><img src="gallery/mix-surface-contour.png" alt="1ubq --style surface --look contour --levels 24"></td></tr>
<tr><td><code>4hhb --style surface --look wagara</code></td><td><code>4hhb --style surface --look papercut</code></td><td><code>1gfl --style surface --look stained</code></td><td><code>1ubq --style surface --look contour --levels 24</code></td></tr>
<tr><td width="25%"><img src="gallery/mix-cartoon-cutout.png" alt="1gfl --look cutout --chain-color *=#fcf8ee --background #4383cb"></td><td width="25%"></td><td width="25%"></td><td width="25%"></td></tr>
<tr><td><code>1gfl --look cutout --chain-color *=#fcf8ee --background #4383cb</code></td><td></td><td></td><td></td></tr>
</table>

## Colour

What the colours stand for. Without `--color` several chains are coloured by chain and one chain as a rainbow.

<table>
<tr><td width="25%"><img src="gallery/color-chain.png" alt="4hhb --color chain"></td><td width="25%"><img src="gallery/color-entity.png" alt="4hhb --color entity"></td><td width="25%"><img src="gallery/color-ss.png" alt="1gfl --color ss"></td><td width="25%"><img src="gallery/color-rainbow.png" alt="2rh1 --color rainbow"></td></tr>
<tr><td><code>4hhb --color chain</code></td><td><code>4hhb --color entity</code></td><td><code>1gfl --color ss</code></td><td><code>2rh1 --color rainbow</code></td></tr>
<tr><td width="25%"><img src="gallery/color-bfactor.png" alt="1ubq --color bfactor"></td><td width="25%"><img src="gallery/color-residue.png" alt="1ubq --style residues --color residue"></td><td width="25%"><img src="gallery/color-hydrophobicity.png" alt="1fqy --style surface --color hydrophobicity"></td><td width="25%"><img src="gallery/color-element.png" alt="1crn --style balls --color element"></td></tr>
<tr><td><code>1ubq --color bfactor</code></td><td><code>1ubq --style residues --color residue</code></td><td><code>1fqy --style surface --color hydrophobicity</code></td><td><code>1crn --style balls --color element</code></td></tr>
<tr><td width="25%"><img src="gallery/color-plddt.png" alt="AF_AFP04637F1 --color plddt"></td><td width="25%"><img src="gallery/color-ramp.png" alt="1w27 --color bfactor --ramp #2b1a4a,#c8402a,#ffe9a8 --ramp-range 10,60"></td><td width="25%"></td><td width="25%"></td></tr>
<tr><td><code>AF_AFP04637F1 --color plddt</code></td><td><code>1w27 --color bfactor --ramp #2b1a4a,#c8402a,#ffe9a8 --ramp-range 10,60</code></td><td></td><td></td></tr>
</table>

## Palettes

The colours that chains and entities are given.

<table>
<tr><td width="20%"><img src="gallery/palette-default.png" alt="1aon"></td><td width="20%"><img src="gallery/palette-pastel.png" alt="1aon --palette pastel"></td><td width="20%"><img src="gallery/palette-vivid.png" alt="1aon --palette vivid"></td><td width="20%"><img src="gallery/palette-earth.png" alt="1aon --palette earth"></td><td width="20%"><img src="gallery/palette-colorblind.png" alt="1aon --palette colorblind"></td></tr>
<tr><td><code>1aon</code></td><td><code>1aon --palette pastel</code></td><td><code>1aon --palette vivid</code></td><td><code>1aon --palette earth</code></td><td><code>1aon --palette colorblind</code></td></tr>
</table>

## Colours of your own

A chain, or any selection of residues, in a colour you name.

<table>
<tr><td width="25%"><img src="gallery/own-chain-color.png" alt="4hhb --chain-color A=#d04a4a,C=#d04a4a,B=#e8e2d4,D=#e8e2d4"></td><td width="25%"><img src="gallery/own-paint.png" alt="1ubq --color chain --paint :1-17=#f7a41d --paint :23-34=#3b6fb6"></td><td width="25%"><img src="gallery/own-ligand-carbon.png" alt="1atp --ligand-carbon #f7a41d --zoom 1.6"></td><td width="25%"><img src="gallery/own-wagara-grey.png" alt="4hhb --style surface --look wagara --chain-color *=#5f7d8c"></td></tr>
<tr><td><code>4hhb --chain-color A=#d04a4a,C=#d04a4a,B=#e8e2d4,D=#e8e2d4</code></td><td><code>1ubq --color chain --paint :1-17=#f7a41d --paint :23-34=#3b6fb6</code></td><td><code>1atp --ligand-carbon #f7a41d --zoom 1.6</code></td><td><code>4hhb --style surface --look wagara --chain-color *=#5f7d8c</code></td></tr>
<tr><td width="25%"><img src="gallery/own-spotlight-chain.png" alt="4hhb --style surface --spotlight /A"></td><td width="25%"><img src="gallery/own-spotlight-site.png" alt="4hhb --spotlight :HEM & /A --center-on :HEM & /A --zoom 2.2"></td><td width="25%"><img src="gallery/own-strands.png" alt="2c0x --assembly 1 --style surface --strand-colors #c8102e,#c8102e,#ffffff,#c8102e,#ffffff --background #dfe7ec"></td><td width="25%"><img src="gallery/own-background.png" alt="1ehz --background #1b2a41"></td></tr>
<tr><td><code>4hhb --style surface --spotlight /A</code></td><td><code>4hhb --spotlight :HEM & /A --center-on :HEM & /A --zoom 2.2</code></td><td><code>2c0x --assembly 1 --style surface --strand-colors #c8102e,#c8102e,#ffffff,#c8102e,#ffffff --background #dfe7ec</code></td><td><code>1ehz --background #1b2a41</code></td></tr>
<tr><td width="25%"><img src="gallery/own-paint-ss.png" alt="1tim --paint helix=#e0705a --paint strand=#3b6fb6 --paint coil=#d9d2c3"></td><td width="25%"><img src="gallery/own-chain-families.png" alt="4ug0 --chain-ids auth --chain-color L*=#3b6fb6,L5=#a9c4e4,S*=#e08a3c,S2=#f3cf9f --ligands none"></td><td width="25%"></td><td width="25%"></td></tr>
<tr><td><code>1tim --paint helix=#e0705a --paint strand=#3b6fb6 --paint coil=#d9d2c3</code></td><td><code>4ug0 --chain-ids auth --chain-color L*=#3b6fb6,L5=#a9c4e4,S*=#e08a3c,S2=#f3cf9f --ligands none</code></td><td></td><td></td></tr>
</table>

## Helices and bases

How a cartoon draws helices, and a nucleic acid its bases. `dna:` and a sequence is an ideal duplex, and `--bend` lays one along a curve: a drawing, not a determined structure.

<table>
<tr><td width="25%"><img src="gallery/cartoon-ribbon.png" alt="1mbn"></td><td width="25%"><img src="gallery/cartoon-cylinder.png" alt="1mbn --helix cylinder"></td><td width="25%"><img src="gallery/nucleic-rods.png" alt="1ehz"></td><td width="25%"><img src="gallery/nucleic-slabs.png" alt="1ehz --nucleic slabs"></td></tr>
<tr><td><code>1mbn</code></td><td><code>1mbn --helix cylinder</code></td><td><code>1ehz</code></td><td><code>1ehz --nucleic slabs</code></td></tr>
<tr><td width="25%"><img src="gallery/nucleic-rings.png" alt="1bna --nucleic rings"></td><td width="25%"><img src="gallery/nucleic-scale.png" alt="1kx5 --nucleic-scale 1.8"></td><td width="25%"><img src="gallery/nucleic-dna.png" alt="'dna:GATTACAGATTACAGATTACA'"></td><td width="25%"><img src="gallery/nucleic-ring.png" alt="'dna:GATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACA' --bend ring"></td></tr>
<tr><td><code>1bna --nucleic rings</code></td><td><code>1kx5 --nucleic-scale 1.8</code></td><td><code>'dna:GATTACAGATTACAGATTACA'</code></td><td><code>'dna:GATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACA' --bend ring</code></td></tr>
<tr><td width="25%"><img src="gallery/nucleic-wave.png" alt="'dna:GATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACA' --bend 0,0 20,12 40,0 60,-12 80,0 --style surface --look soft"></td><td width="25%"><img src="gallery/nucleic-protein.png" alt="1tgh"></td><td width="25%"><img src="gallery/nucleosome.png" alt="1aoi"></td><td width="25%"><img src="gallery/smooth.png" alt="1mbn --smooth 6"></td></tr>
<tr><td><code>'dna:GATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACA' --bend 0,0 20,12 40,0 60,-12 80,0 --style surface --look soft</code></td><td><code>1tgh</code></td><td><code>1aoi</code></td><td><code>1mbn --smooth 6</code></td></tr>
</table>

## Ligands and side chains

Ligands are drawn with the structure. Side chains come with `--pocket` or `--sticks`, a chain may have a style of its own, and so may any selection of residues: here the confident core of the AlphaFold model of p53 as a surface and its disordered tails as thread.

<table>
<tr><td width="25%"><img src="gallery/ligand-auto.png" alt="1atp"></td><td width="25%"><img src="gallery/ligand-spheres.png" alt="1atp --ligands spheres"></td><td width="25%"><img src="gallery/ligand-none.png" alt="1atp --ligands none"></td><td width="25%"><img src="gallery/pocket.png" alt="1atp --pocket 4 --zoom 2.2"></td></tr>
<tr><td><code>1atp</code></td><td><code>1atp --ligands spheres</code></td><td><code>1atp --ligands none</code></td><td><code>1atp --pocket 4 --zoom 2.2</code></td></tr>
<tr><td width="25%"><img src="gallery/sticks-selection.png" alt="1mbn --sticks within 5 of :HEM --zoom 1.3"></td><td width="25%"><img src="gallery/chain-style.png" alt="2btf --chain-style A=surface"></td><td width="25%"><img src="gallery/chain-hidden.png" alt="4hhb --chain-style B=hidden,D=hidden"></td><td width="25%"><img src="gallery/style-where.png" alt="AF_AFP04637F1 --style backbone --backbone-scale 0.35 --style-where b>=70=surface"></td></tr>
<tr><td><code>1mbn --sticks within 5 of :HEM --zoom 1.3</code></td><td><code>2btf --chain-style A=surface</code></td><td><code>4hhb --chain-style B=hidden,D=hidden</code></td><td><code>AF_AFP04637F1 --style backbone --backbone-scale 0.35 --style-where b>=70=surface</code></td></tr>
<tr><td width="25%"><img src="gallery/glycans.png" alt="6vxx --color entity --palette pastel"></td><td width="25%"></td><td width="25%"></td><td width="25%"></td></tr>
<tr><td><code>6vxx --color entity --palette pastel</code></td><td></td><td></td><td></td></tr>
</table>

## Seeing inside

`--see-through` draws the surface as glass over the rest, `--within` the chains under it. `ligands-only` and `--keep-frame` give the parts of one picture in one frame.

<table>
<tr><td width="25%"><img src="gallery/inside-surface.png" alt="1hsg --style surface"></td><td width="25%"><img src="gallery/inside-glass.png" alt="1hsg --style surface --see-through 0.35 --ligands spheres"></td><td width="25%"><img src="gallery/inside-within.png" alt="1hsg --style surface --see-through 0.4 --within cartoon"></td><td width="25%"><img src="gallery/inside-ligands.png" alt="1hsg --chain-style *=ligands-only --keep-frame"></td></tr>
<tr><td><code>1hsg --style surface</code></td><td><code>1hsg --style surface --see-through 0.35 --ligands spheres</code></td><td><code>1hsg --style surface --see-through 0.4 --within cartoon</code></td><td><code>1hsg --chain-style *=ligands-only --keep-frame</code></td></tr>
<tr><td width="25%"><img src="gallery/inside-sticker.png" alt="1hsg --style surface --see-through 0.4 --within cartoon --look sticker"></td><td width="25%"><img src="gallery/inside-blueprint.png" alt="1hsg --chain-style A=surface --see-through 0.3 --look blueprint"></td><td width="25%"><img src="gallery/inside-chalk.png" alt="1hsg --look chalk --fill 2"></td><td width="25%"><img src="gallery/inside-neon.png" alt="1hsg --style surface --look neon --fill 2"></td></tr>
<tr><td><code>1hsg --style surface --see-through 0.4 --within cartoon --look sticker</code></td><td><code>1hsg --chain-style A=surface --see-through 0.3 --look blueprint</code></td><td><code>1hsg --look chalk --fill 2</code></td><td><code>1hsg --style surface --look neon --fill 2</code></td></tr>
</table>

## Finer control

One option at a time. `--glass` gives the glass one colour and `--ligands-over` draws the ligands over it; `--glass-rim 1` clears the glass face-on and leaves it dense where it turns away, as glass does, with a light outline (`--glass-ink`) and a light edge (`--glass-rim-color`) over a dark background. `--solid` keeps a chain opaque under the glass of the others, and `--over` lifts any selection over the glass, here the chromophore of GFP in one colour (`--over-color`). `--along 5` looks down a five-fold axis, of a virus capsid or of a ring of five chains, and `--ring-colors` colours the chains of a ring in turn round it, of every copy of an assembly. `--hide` leaves out what crystallisation added, by any selection, `--ligand-color` and `--ligand-scale` pick out one ligand, and `--chain-color '*=...'` colours every chain but those named. `--backbone-scale 0.4` thins the tube of the backbone style to filaments and `--dots 2` enlarges the comic look's dots, on atoms or on a surface. `--waters-within 3.5` keeps the waters that touch the protein and leaves out the rest of the solvent, `--hatch-color` engraves in a colour of its own, here with lines closer than the look's own (`--hatch-lines 0.75`), `--hatch-invert` lays light lines by the light on dark paper, as scraperboard does, `--dots-pure` prints the comic look in two tones, flat colour and solid ink, and `--surface-smooth 4` melts the atoms into rounder lobes. `--over-style cartoon` lays the fold on an opaque surface, and `--pixel-columns`, `--pixel-aspect` and `--pixel-colors` set the squares of the pixel look. The AlphaFold model of calmodulin, coloured by its confidence, is from the [AlphaFold Protein Structure Database](https://alphafold.ebi.ac.uk) (CC BY 4.0), as RCSB carries it. `--where-centroid ':MK1'` writes where the inhibitor of the last picture is, in pixels from its top left corner:

```text
C	MK1	902	241.1	224.4
```

<table>
<tr><td width="25%"><img src="gallery/finer-glass-over.png" alt="1hsg --style surface --see-through 0.4 --glass #ffffff --ligands-over"></td><td width="25%"><img src="gallery/finer-glass-rim-dark.png" alt="1hsg --style surface --see-through 0.25 --glass-rim 1 --glass-ink #ffffff --glass-rim-color #ffffff --within cartoon --background #0a0a14"></td><td width="25%"><img src="gallery/finer-glass-rim.png" alt="1ema --style surface --see-through 0.25 --glass #9cc8ff --glass-rim 1 --within cartoon"></td><td width="25%"><img src="gallery/finer-solid.png" alt="4hhb --style surface --see-through 0.3 --solid A"></td></tr>
<tr><td><code>1hsg --style surface --see-through 0.4 --glass #ffffff --ligands-over</code></td><td><code>1hsg --style surface --see-through 0.25 --glass-rim 1 --glass-ink #ffffff --glass-rim-color #ffffff --within cartoon --background #0a0a14</code></td><td><code>1ema --style surface --see-through 0.25 --glass #9cc8ff --glass-rim 1 --within cartoon</code></td><td><code>4hhb --style surface --see-through 0.3 --solid A</code></td></tr>
<tr><td width="25%"><img src="gallery/finer-over.png" alt="1ema --style surface --see-through 0.4 --glass #ffffff --over :CRO --over-color #e0309a"></td><td width="25%"><img src="gallery/finer-along-capsid.png" alt="1stm --assembly 1 --along 5"></td><td width="25%"><img src="gallery/finer-along-ring.png" alt="5a12 --along 5"></td><td width="25%"><img src="gallery/finer-ring-colors.png" alt="5bps --assembly 1 --along 10 --ring-colors #d04a4a,#e6e6e6"></td></tr>
<tr><td><code>1ema --style surface --see-through 0.4 --glass #ffffff --over :CRO --over-color #e0309a</code></td><td><code>1stm --assembly 1 --along 5</code></td><td><code>5a12 --along 5</code></td><td><code>5bps --assembly 1 --along 10 --ring-colors #d04a4a,#e6e6e6</code></td></tr>
<tr><td width="25%"><img src="gallery/finer-hide.png" alt="2rh1 --hide :SO4,BU1,ACM,12P,GLC"></td><td width="25%"><img src="gallery/finer-ligand-color.png" alt="1mbn --ligand-color HEM=#e03030 --ligand-scale 1.6"></td><td width="25%"><img src="gallery/finer-chain-color-all.png" alt="4hhb --chain-color *=#d8d8d8,A=#d04a4a"></td><td width="25%"><img src="gallery/finer-plddt.png" alt="AF_AFP0DP23F1 --color plddt"></td></tr>
<tr><td><code>2rh1 --hide :SO4,BU1,ACM,12P,GLC</code></td><td><code>1mbn --ligand-color HEM=#e03030 --ligand-scale 1.6</code></td><td><code>4hhb --chain-color *=#d8d8d8,A=#d04a4a</code></td><td><code>AF_AFP0DP23F1 --color plddt</code></td></tr>
<tr><td width="25%"><img src="gallery/finer-backbone-scale.png" alt="1aon --style backbone --backbone-scale 0.4"></td><td width="25%"><img src="gallery/finer-dots.png" alt="1crn --style atoms --look comic --dots 2"></td><td width="25%"><img src="gallery/finer-dots-surface.png" alt="4hhb --style surface --look comic --dots 2"></td><td width="25%"><img src="gallery/finer-waters-within.png" alt="1hsg --waters-within 3.5"></td></tr>
<tr><td><code>1aon --style backbone --backbone-scale 0.4</code></td><td><code>1crn --style atoms --look comic --dots 2</code></td><td><code>4hhb --style surface --look comic --dots 2</code></td><td><code>1hsg --waters-within 3.5</code></td></tr>
<tr><td width="25%"><img src="gallery/finer-hatch-color.png" alt="1mbn --look hatch --hatch-color #2f4f8f --hatch-lines 0.75"></td><td width="25%"><img src="gallery/finer-hatch-invert.png" alt="1mbn --look hatch --hatch-invert --background #1d1b1a --hatch-color #f2ead8"></td><td width="25%"><img src="gallery/finer-dots-pure.png" alt="4hhb --style surface --look comic --dots-pure --dots 2"></td><td width="25%"><img src="gallery/finer-surface-smooth.png" alt="1ubq --style surface --surface-smooth 4"></td></tr>
<tr><td><code>1mbn --look hatch --hatch-color #2f4f8f --hatch-lines 0.75</code></td><td><code>1mbn --look hatch --hatch-invert --background #1d1b1a --hatch-color #f2ead8</code></td><td><code>4hhb --style surface --look comic --dots-pure --dots 2</code></td><td><code>1ubq --style surface --surface-smooth 4</code></td></tr>
<tr><td width="25%"><img src="gallery/finer-over-style.png" alt="4hhb --style surface --see-through 1 --surface-smooth 3 --glass #f2f0ea --over polymer --over-style cartoon --ligands-over --look soft"></td><td width="25%"><img src="gallery/finer-pixel-columns.png" alt="4hhb --style surface --look pixel --pixel-columns 48"></td><td width="25%"><img src="gallery/finer-pixel-colors.png" alt="4hhb --style surface --look pixel --pixel-columns 60 --pixel-aspect 1.3 --pixel-colors #c8102e,#1d6d3b,#f4efe4 --chain-color A=#c8102e,B=#c8102e,C=#1d6d3b,D=#1d6d3b --outline 0 --background #f4efe4"></td><td width="25%"><img src="gallery/finer-where.png" alt="1hsg --where-centroid :MK1"></td></tr>
<tr><td><code>4hhb --style surface --see-through 1 --surface-smooth 3 --glass #f2f0ea --over polymer --over-style cartoon --ligands-over --look soft</code></td><td><code>4hhb --style surface --look pixel --pixel-columns 48</code></td><td><code>4hhb --style surface --look pixel --pixel-columns 60 --pixel-aspect 1.3 --pixel-colors #c8102e,#1d6d3b,#f4efe4 --chain-color A=#c8102e,B=#c8102e,C=#1d6d3b,D=#1d6d3b --outline 0 --background #f4efe4</code></td><td><code>1hsg --where-centroid :MK1</code></td></tr>
</table>

## Assemblies and large structures

`--assembly` builds a biological assembly from the entry's operations. A very large structure is drawn coarser by itself.

<table>
<tr><td width="25%"><img src="gallery/assembly-1stm.png" alt="1stm --assembly 1"></td><td width="25%"><img src="gallery/assembly-4rhv.png" alt="4rhv --assembly 1 --color entity --palette pastel"></td><td width="25%"><img src="gallery/assembly-5ire.png" alt="5ire --assembly 1 --palette earth"></td><td width="25%"><img src="gallery/assembly-1bl8.png" alt="1bl8 --assembly 1"></td></tr>
<tr><td><code>1stm --assembly 1</code></td><td><code>4rhv --assembly 1 --color entity --palette pastel</code></td><td><code>5ire --assembly 1 --palette earth</code></td><td><code>1bl8 --assembly 1</code></td></tr>
<tr><td width="25%"><img src="gallery/large-1aon.png" alt="1aon --palette earth"></td><td width="25%"><img src="gallery/large-6n2y.png" alt="6n2y"></td><td width="25%"><img src="gallery/large-4v9d.png" alt="4v9d --palette pastel"></td><td width="25%"><img src="gallery/large-3j3q.png" alt="3j3q --palette earth"></td></tr>
<tr><td><code>1aon --palette earth</code></td><td><code>6n2y</code></td><td><code>4v9d --palette pastel</code></td><td><code>3j3q --palette earth</code></td></tr>
</table>

## Labels

Names, a legend and a scale bar on the picture, placed where they cover least. In an SVG they are text.

<table>
<tr><td width="25%"><img src="gallery/label-haem.png" alt="4hhb --label :HEM --label /A:87,58 --legend top-right --scale-bar auto"></td><td width="25%"><img src="gallery/label-plddt.png" alt="AF_AFP04637F1 --color plddt --legend bottom-left --label /A:100-290=DNA-binding domain --label /A:325-356=tetramerisation"></td><td width="25%"><img src="gallery/label-gfp.png" alt="1ema --color ss --legend bottom-right --label :CRO=chromophore --label :222,203,148 --look soft --zoom 0.95"></td><td width="25%"><img src="gallery/label-blueprint.png" alt="1hsg --look blueprint --label :MK1=indinavir --label :25 --scale-bar auto"></td></tr>
<tr><td><code>4hhb --label :HEM --label /A:87,58 --legend top-right --scale-bar auto</code></td><td><code>AF_AFP04637F1 --color plddt --legend bottom-left --label /A:100-290=DNA-binding domain --label /A:325-356=tetramerisation</code></td><td><code>1ema --color ss --legend bottom-right --label :CRO=chromophore --label :222,203,148 --look soft --zoom 0.95</code></td><td><code>1hsg --look blueprint --label :MK1=indinavir --label :25 --scale-bar auto</code></td></tr>
</table>

## Several structures

Drawn together with `--with`, and with `--align` laid over the first. `--move` and `--turn` place each of them.

<table>
<tr><td width="25%"><img src="gallery/together-haemoglobins.png" alt="4hhb --with 1hho --assembly 1 --align"></td><td width="25%"><img src="gallery/together-globins.png" alt="1mbn --with 4hhb --align --chain-style *#2=hidden,A#2=cartoon --sticks #1:93,64"></td><td width="25%"><img src="gallery/together-gfp.png" alt="1ema --with 1gfl --align --style backbone --palette vivid"></td><td width="25%"><img src="gallery/together-placed.png" alt="4hhb --with 1hho --style surface --look soft --turn #2=0,90,0 --move #2=62,-30,20"></td></tr>
<tr><td><code>4hhb --with 1hho --assembly 1 --align</code></td><td><code>1mbn --with 4hhb --align --chain-style *#2=hidden,A#2=cartoon --sticks #1:93,64</code></td><td><code>1ema --with 1gfl --align --style backbone --palette vivid</code></td><td><code>4hhb --with 1hho --style surface --look soft --turn #2=0,90,0 --move #2=62,-30,20</code></td></tr>
<tr><td width="25%"><img src="gallery/together-surface.png" alt="4hhb --with 1mbn --align --style cartoon --chain-style *#1=surface --see-through 0.35"></td><td width="25%"></td><td width="25%"></td><td width="25%"></td></tr>
<tr><td><code>4hhb --with 1mbn --align --style cartoon --chain-style *#1=surface --see-through 0.35</code></td><td></td><td></td><td></td></tr>
</table>

## Small molecules

A chemical component, an SDF or molfile, MOL2, XYZ or SMILES. Hydrogens are left out unless asked for.

<table>
<tr><td width="25%"><img src="gallery/small-atp.png" alt="ATP.cif"></td><td width="25%"><img src="gallery/small-hem.png" alt="HEM.cif"></td><td width="25%"><img src="gallery/small-caffeine-atoms.png" alt="CFF.cif --style atoms"></td><td width="25%"><img src="gallery/small-cholesterol-comic.png" alt="CLR.cif --look comic"></td></tr>
<tr><td><code>ATP.cif</code></td><td><code>HEM.cif</code></td><td><code>CFF.cif --style atoms</code></td><td><code>CLR.cif --look comic</code></td></tr>
<tr><td width="25%"><img src="gallery/small-b12-hatch.png" alt="B12.cif --look hatch"></td><td width="25%"><img src="gallery/small-nad-neon.png" alt="NAD.cif --look neon"></td><td width="25%"><img src="gallery/small-atp-hydrogens.png" alt="ATP.cif --hydrogens"></td><td width="25%"><img src="gallery/small-taxol.svg" alt="TA1.cif"></td></tr>
<tr><td><code>B12.cif --look hatch</code></td><td><code>NAD.cif --look neon</code></td><td><code>ATP.cif --hydrogens</code></td><td><code>TA1.cif</code></td></tr>
<tr><td width="25%"><img src="gallery/small-smiles.png" alt="'smiles:CC(=O)Oc1ccccc1C(=O)O'"></td><td width="25%"><img src="gallery/small-smiles-flat.png" alt="'smiles2d:CC(=O)Oc1ccccc1C(=O)O' --look blueprint"></td><td width="25%"><img src="gallery/small-smiles-hydrogens.png" alt="'smiles:CN1C=NC2=C1C(=O)N(C)C(=O)N2C' --hydrogens --look soft"></td><td width="25%"><img src="gallery/small-smiles-atoms.png" alt="'smiles:CC(C)Cc1ccc(cc1)[C@@H](C)C(=O)O' --style atoms --look hatch"></td></tr>
<tr><td><code>'smiles:CC(=O)Oc1ccccc1C(=O)O'</code></td><td><code>'smiles2d:CC(=O)Oc1ccccc1C(=O)O' --look blueprint</code></td><td><code>'smiles:CN1C=NC2=C1C(=O)N(C)C(=O)N2C' --hydrogens --look soft</code></td><td><code>'smiles:CC(C)Cc1ccc(cc1)[C@@H](C)C(=O)O' --style atoms --look hatch</code></td></tr>
</table>

## Line and light

The sliders of the viewer, as options. Each look starts from values of its own. `--light` moves the light, `--second-light` adds one, `--lighting` has the colours of dusk, a candle and night, and `--lamp` makes chosen atoms shine. `--snow` lets a colour settle on what faces up.

<table>
<tr><td width="25%"><img src="gallery/line-outline-0.png" alt="1ubq --outline 0"></td><td width="25%"><img src="gallery/line-outline-4.png" alt="1ubq --outline 4"></td><td width="25%"><img src="gallery/line-ink-tint-0.png" alt="1ubq --ink-tint 0"></td><td width="25%"><img src="gallery/line-detail-4.png" alt="1ubq --detail 4"></td></tr>
<tr><td><code>1ubq --outline 0</code></td><td><code>1ubq --outline 4</code></td><td><code>1ubq --ink-tint 0</code></td><td><code>1ubq --detail 4</code></td></tr>
<tr><td width="25%"><img src="gallery/light-contrast-0.png" alt="1ubq --contrast 0"></td><td width="25%"><img src="gallery/light-contrast-2.png" alt="1ubq --contrast 2"></td><td width="25%"><img src="gallery/light-gloss-4.png" alt="1ubq --gloss 4"></td><td width="25%"><img src="gallery/light-occlusion-3.png" alt="1ubq --occlusion 3"></td></tr>
<tr><td><code>1ubq --contrast 0</code></td><td><code>1ubq --contrast 2</code></td><td><code>1ubq --gloss 4</code></td><td><code>1ubq --occlusion 3</code></td></tr>
<tr><td width="25%"><img src="gallery/light-fog-0.png" alt="1aon --fog 0"></td><td width="25%"><img src="gallery/light-fog-1.png" alt="1aon --fog 1"></td><td width="25%"><img src="gallery/light-no-shadow.png" alt="1ubq --no-shadow"></td><td width="25%"><img src="gallery/light-background-none.png" alt="1ubq --look hatch --background none"></td></tr>
<tr><td><code>1aon --fog 0</code></td><td><code>1aon --fog 1</code></td><td><code>1ubq --no-shadow</code></td><td><code>1ubq --look hatch --background none</code></td></tr>
<tr><td width="25%"><img src="gallery/color-saturation-0.png" alt="4hhb --saturation 0"></td><td width="25%"><img src="gallery/color-saturation-sketch.png" alt="4hhb --look sketch --saturation 3"></td><td width="25%"><img src="gallery/color-saturation-hatch.png" alt="4hhb --look hatch --saturation 3"></td><td width="25%"><img src="gallery/light-glow-0.png" alt="1ubq --look neon --glow 0"></td></tr>
<tr><td><code>4hhb --saturation 0</code></td><td><code>4hhb --look sketch --saturation 3</code></td><td><code>4hhb --look hatch --saturation 3</code></td><td><code>1ubq --look neon --glow 0</code></td></tr>
<tr><td width="25%"><img src="gallery/light-glow-4.png" alt="1ubq --look neon --glow 4"></td><td width="25%"><img src="gallery/light-neon-none.png" alt="1ubq --look neon --background none"></td><td width="25%"><img src="gallery/light-bottom-right.png" alt="1ubq --style surface --look soft --light bottom-right"></td><td width="25%"><img src="gallery/light-second.png" alt="4hhb --look soft --light-color #ffd9a0 --second-light bottom-right --second-light-color #5a8cff"></td></tr>
<tr><td><code>1ubq --look neon --glow 4</code></td><td><code>1ubq --look neon --background none</code></td><td><code>1ubq --style surface --look soft --light bottom-right</code></td><td><code>4hhb --look soft --light-color #ffd9a0 --second-light bottom-right --second-light-color #5a8cff</code></td></tr>
<tr><td width="25%"><img src="gallery/light-dusk.png" alt="1ubq --style surface --look soft --chain-color *=#f4f4f8 --lighting dusk"></td><td width="25%"><img src="gallery/light-candle.png" alt="4hhb --style surface --look soft --lighting candle"></td><td width="25%"><img src="gallery/light-night.png" alt="4hhb --look toon --lighting night"></td><td width="25%"><img src="gallery/light-snow.png" alt="4hhb --style surface --look soft --snow #f1f7fd --background #5b7a9c"></td></tr>
<tr><td><code>1ubq --style surface --look soft --chain-color *=#f4f4f8 --lighting dusk</code></td><td><code>4hhb --style surface --look soft --lighting candle</code></td><td><code>4hhb --look toon --lighting night</code></td><td><code>4hhb --style surface --look soft --snow #f1f7fd --background #5b7a9c</code></td></tr>
<tr><td width="25%"><img src="gallery/light-moss.png" alt="1ubq --style surface --snow #7a9a3a"></td><td width="25%"><img src="gallery/light-patina.png" alt="4hhb --style surface --look metal --metal bronze --snow #4aa08a"></td><td width="25%"><img src="gallery/light-lamps.png" alt="4hhb --look soft --lamp :HEM=#ff9a3c"></td><td width="25%"><img src="gallery/light-lamps-two.png" alt="4hhb --style surface --look soft --see-through 0.4 --lamp /A:HEM=#ff4030 --lamp /B:HEM=#40a0ff"></td></tr>
<tr><td><code>1ubq --style surface --snow #7a9a3a</code></td><td><code>4hhb --style surface --look metal --metal bronze --snow #4aa08a</code></td><td><code>4hhb --look soft --lamp :HEM=#ff9a3c</code></td><td><code>4hhb --style surface --look soft --see-through 0.4 --lamp /A:HEM=#ff4030 --lamp /B:HEM=#40a0ff</code></td></tr>
<tr><td width="25%"><img src="gallery/light-lamp-ions.png" alt="1ehz --style surface --look soft --lamp :MG=#50ffb0"></td><td width="25%"></td><td width="25%"></td><td width="25%"></td></tr>
<tr><td><code>1ehz --style surface --look soft --lamp :MG=#50ffb0</code></td><td></td><td></td><td></td></tr>
</table>

## View

The view is chosen so that the structure shows its broad side; turn, enlarge and move it from there. `--upright` stands its longest extent up the picture instead. `--depth` and `--normals` write what is under each pixel into files of their own.

<table>
<tr><td width="25%"><img src="gallery/view-auto.png" alt="1gfl"></td><td width="25%"><img src="gallery/view-upright.png" alt="1ema --upright"></td><td width="25%"><img src="gallery/view-rotate.png" alt="1gfl --rotate 90,0,0"></td><td width="25%"><img src="gallery/view-zoom.png" alt="1gfl --zoom 1.8"></td></tr>
<tr><td><code>1gfl</code></td><td><code>1ema --upright</code></td><td><code>1gfl --rotate 90,0,0</code></td><td><code>1gfl --zoom 1.8</code></td></tr>
<tr><td width="25%"><img src="gallery/view-pan.png" alt="1gfl --zoom 1.8 --pan 0.25,0.2"></td><td width="25%"><img src="gallery/view-scale-1ubq.png" alt="1ubq --scale 5"></td><td width="25%"><img src="gallery/view-scale-4hhb.png" alt="4hhb --scale 5"></td><td width="25%"><img src="gallery/view-scale-trim.png" alt="1ubq --scale 5 --trim"></td></tr>
<tr><td><code>1gfl --zoom 1.8 --pan 0.25,0.2</code></td><td><code>1ubq --scale 5</code></td><td><code>4hhb --scale 5</code></td><td><code>1ubq --scale 5 --trim</code></td></tr>
<tr><td width="25%"><img src="gallery/view-scale-lines.png" alt="1gfl --outline 3 --scale-lines"></td><td width="25%"><img src="gallery/view-relief.png" alt="4hhb --style surface --depth --normals"></td><td width="25%"><img src="gallery/view-relief.depth.png" alt="4hhb --style surface --depth"></td><td width="25%"><img src="gallery/view-relief.normals.png" alt="4hhb --style surface --normals"></td></tr>
<tr><td><code>1gfl --outline 3 --scale-lines</code></td><td><code>4hhb --style surface --depth --normals</code></td><td><code>4hhb --style surface --depth</code></td><td><code>4hhb --style surface --normals</code></td></tr>
</table>

## Several views

`--views` draws a structure from several sides at once, at one scale, on one sheet or as a file each.

<table>
<tr><td width="100%"><img src="gallery/views-six.png" alt="4hhb --views six"></td></tr>
<tr><td><code>4hhb --views six</code></td></tr>
<tr><td width="100%"><img src="gallery/views-round.png" alt="1ubq --views 8 --style surface --look hatch"></td></tr>
<tr><td><code>1ubq --views 8 --style surface --look hatch</code></td></tr>
</table>

## Figures

`zdepict figure` lays several pictures out as lettered panels of one PNG or SVG, here all at one scale.

<table>
<tr><td width="100%"><img src="gallery/figure-same-scale.png" alt="figure 1mbn 4hhb --panel '1gfl --look comic' --panel '1ubq --label /A:48 --scale-bar auto' --same-scale"></td></tr>
<tr><td><code>figure 1mbn 4hhb --panel '1gfl --look comic' --panel '1ubq --label /A:48 --scale-bar auto' --same-scale</code></td></tr>
<tr><td width="100%"><img src="gallery/figure-views.png" alt="1gfl --views front,right,top --letters '(a)' --look soft"></td></tr>
<tr><td><code>1gfl --views front,right,top --letters '(a)' --look soft</code></td></tr>
</table>

## SVG

The same picture as a PNG, in every look and with see-through glass, in shapes that stay sharp at any size, or flat ones with `--svg plain`. The characters of `ascii` are text that can be copied.

<table>
<tr><td width="25%"><img src="gallery/svg-cartoon.svg" alt="4hhb"></td><td width="25%"><img src="gallery/svg-plain.svg" alt="4hhb --svg plain"></td><td width="25%"><img src="gallery/svg-sticker.svg" alt="1ehz --look sticker"></td><td width="25%"><img src="gallery/svg-comic.svg" alt="1crn --look comic"></td></tr>
<tr><td><code>4hhb</code></td><td><code>4hhb --svg plain</code></td><td><code>1ehz --look sticker</code></td><td><code>1crn --look comic</code></td></tr>
<tr><td width="25%"><img src="gallery/svg-hatch.svg" alt="1crn --look hatch"></td><td width="25%"><img src="gallery/svg-neon.svg" alt="1crn --look neon"></td><td width="25%"><img src="gallery/svg-soft.svg" alt="1crn --look soft"></td><td width="25%"><img src="gallery/svg-glass.svg" alt="1crn --style surface --see-through 0.4 --within cartoon"></td></tr>
<tr><td><code>1crn --look hatch</code></td><td><code>1crn --look neon</code></td><td><code>1crn --look soft</code></td><td><code>1crn --style surface --see-through 0.4 --within cartoon</code></td></tr>
<tr><td width="25%"><img src="gallery/svg-silhouette.svg" alt="4hhb --look silhouette --style surface"></td><td width="25%"><img src="gallery/svg-cutout.svg" alt="1ubq --look cutout"></td><td width="25%"><img src="gallery/svg-line.svg" alt="1crn --look line"></td><td width="25%"><img src="gallery/svg-contour.svg" alt="1ubq --style surface --look contour"></td></tr>
<tr><td><code>4hhb --look silhouette --style surface</code></td><td><code>1ubq --look cutout</code></td><td><code>1crn --look line</code></td><td><code>1ubq --style surface --look contour</code></td></tr>
<tr><td width="25%"><img src="gallery/svg-papercut.svg" alt="1ubq --style surface --look papercut"></td><td width="25%"><img src="gallery/svg-stained.svg" alt="1ubq --style surface --look stained"></td><td width="25%"><img src="gallery/svg-engraving.svg" alt="1crn --look engraving"></td><td width="25%"><img src="gallery/svg-origami.svg" alt="1ubq --style surface --look origami"></td></tr>
<tr><td><code>1ubq --style surface --look papercut</code></td><td><code>1ubq --style surface --look stained</code></td><td><code>1crn --look engraving</code></td><td><code>1ubq --style surface --look origami</code></td></tr>
<tr><td width="25%"><img src="gallery/svg-ascii.svg" alt="1crn --look ascii"></td><td width="25%"></td><td width="25%"></td><td width="25%"></td></tr>
<tr><td><code>1crn --look ascii</code></td><td></td><td></td><td></td></tr>
</table>

## Movies

A turn of the structure, the models of an entry, or a trajectory, as GIF, APNG, MP4 or WebM.

<table>
<tr><td width="33%"><img src="gallery/movie-turn.gif" alt="-o 4hhb.gif 4hhb"></td><td width="33%"><img src="gallery/movie-models.gif" alt="-o 1l2y.gif 1l2y --models"></td><td width="33%"><img src="gallery/movie-trajectory.gif" alt="-o 1l2y.gif -t 1l2y.xtc 1l2y.pdb"></td></tr>
<tr><td><code>-o 4hhb.gif 4hhb</code></td><td><code>-o 1l2y.gif 1l2y --models</code></td><td><code>-o 1l2y.gif -t 1l2y.xtc 1l2y.pdb</code></td></tr>
</table>

