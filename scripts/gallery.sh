#!/bin/sh
# Draws every picture of docs/gallery and writes docs/gallery.md around
# them.
#
#   scripts/gallery.sh
#
# The entries are fetched once from RCSB (BinaryCIF; one is an AlphaFold
# model that RCSB carries) and the chemical components from its ligand
# files, into GALLERY_CACHE (default: .cache/gallery). The
# trajectory example is ztraj's test data and is drawn only when ZTRAJ_DATA
# points at it.
#
# With GALLERY_LARGE set to a folder, each still picture is also drawn there
# three times as wide and high, for the website to show when a picture is
# opened: the same options with --scale-lines, so that the lines keep their
# weight, and a --scale made three times as large. The website README says
# where those go.
set -eu

bin="${ZDEPICT_BIN:-./zig-out/bin/zdepict}"
cache="${GALLERY_CACHE:-.cache/gallery}"
out="docs/gallery"
page="docs/gallery.md"
mkdir -p "$cache" "$out"

fetch() {
    [ -s "$2" ] || curl -sSf --max-time 300 -o "$2" "$1"
}
entry() {
    fetch "https://models.rcsb.org/$1.bcif.gz" "$cache/$1.bcif.gz"
    printf '%s' "$cache/$1.bcif.gz"
}
component() {
    fetch "https://files.rcsb.org/ligands/download/$1.cif" "$cache/$1.cif"
    printf '%s' "$cache/$1.cif"
}

# The page is written section by section: a heading, a sentence, and a
# table of pictures with what was added to the command under each.
columns=4
cells=""
count=0

flush() {
    [ "$count" -gt 0 ] || return 0
    {
        printf '<table>\n'
        printf '%s' "$cells" | awk -v n="$columns" -F '\t' '
            { img[NR] = $1; cap[NR] = $2 }
            END {
                for (i = 1; i <= NR; i += n) {
                    printf "<tr>"
                    for (j = i; j < i + n; j++) printf "<td width=\"%d%%\">%s</td>", 100 / n, (j <= NR ? img[j] : "")
                    printf "</tr>\n<tr>"
                    for (j = i; j < i + n; j++) printf "<td>%s</td>", (j <= NR ? cap[j] : "")
                    printf "</tr>\n"
                }
            }'
        printf '</table>\n\n'
    } >> "$page"
    cells=""
    count=0
}

section() {
    flush
    columns="${3:-4}"
    printf '## %s\n\n%s\n\n' "$1" "$2" >> "$page"
}

# cell <file> <caption>: a picture that is already there.
cell() {
    cells="$cells<img src=\"gallery/$1\" alt=\"$2\">	<code>$2</code>
"
    count=$((count + 1))
}

# shot <file> <what it is of> [options...]: draws an entry and adds it.
# The caption is the entry and the options.
shot() {
    file="$1"
    id="$2"
    shift 2
    "$bin" --width 480 --height 360 "$@" -o "$out/$file" "$(entry "$id")"
    large "$file" "$(entry "$id")" "$@"
    cell "$file" "$id${*:+ $*}"
}

# together <file> <entry> <other entry> [options...]: two entries in one.
together() {
    file="$1"
    id="$2"
    other="$3"
    shift 3
    "$bin" --width 480 --height 360 "$@" --with "$(entry "$other")" -o "$out/$file" "$(entry "$id")"
    large "$file" "$(entry "$id")" "$@" --with "$(entry "$other")"
    cell "$file" "$id --with $other${*:+ $*}"
}

# small <file> <component> [options...]: a chemical component.
small() {
    file="$1"
    id="$2"
    shift 2
    "$bin" --width 480 --height 360 "$@" -o "$out/$file" "$(component "$id")"
    large "$file" "$(component "$id")" "$@"
    cell "$file" "$id.cif${*:+ $*}"
}

# molecule <file> <smiles> [options...]: a molecule written as SMILES.
molecule() {
    file="$1"
    smiles="$2"
    shift 2
    "$bin" --width 480 --height 360 "$@" -o "$out/$file" "$smiles"
    large "$file" "$smiles" "$@"
    cell "$file" "'$smiles'${*:+ $*}"
}

# large <file> <input> [options...]: the picture again at three times the
# size, when GALLERY_LARGE asks for it. An SVG is sharp at any size already,
# and the picture that shows --scale-lines off would no longer show it.
large() {
    large_at 1440 1080 "$@"
}

# large_at <width> <height> <file> <input> [options...]: as large, for a
# picture drawn at a size of its own; give three times that size.
large_at() {
    [ -n "${GALLERY_LARGE:-}" ] || return 0
    width="$1"
    height="$2"
    file="$3"
    input="$4"
    shift 4
    case "$file" in *.svg | view-scale-lines.png) return 0 ;; esac
    # Rebuild the options with any --scale tripled.
    n=$#
    triple=0
    while [ "$n" -gt 0 ]; do
        arg="$1"
        shift
        if [ "$triple" = 1 ]; then
            arg=$(awk -v s="$arg" 'BEGIN { print s * 3 }')
            triple=0
        elif [ "$arg" = "--scale" ]; then
            triple=1
        fi
        set -- "$@" "$arg"
        n=$((n - 1))
    done
    mkdir -p "$GALLERY_LARGE"
    "$bin" --width "$width" --height "$height" --scale-lines "$@" -o "$GALLERY_LARGE/$file" "$input"
}

# The pictures of the add-ons (docs/addons.md) are not drawn here and stay.
find "$out" -maxdepth 1 -type f \( -name '*.png' -o -name '*.svg' -o -name '*.gif' \) ! -name 'addon-*' -exec rm -f {} +

cat > "$page" <<'EOF'
# Gallery

What zdepict draws, option by option. Under each picture is what the
command was given: the entry and the options, as in

```bash
zdepict -o 4hhb.png 4hhb.cif.gz --style surface
```

On a small screen the pictures stand alone: tap one for its options.

Entries are named by their PDB ID. Every picture here is drawn by
[scripts/gallery.sh](../scripts/gallery.sh), which also writes this page.

EOF

section "Styles" "What the structure is drawn as. Without \`--style\` a protein or nucleic acid is a cartoon, and a very large structure something coarser."
shot style-cartoon.png 4hhb
shot style-backbone.png 4hhb --style backbone
shot style-putty.png 4hhb --style putty
shot style-residues.png 4hhb --style residues
shot style-sticks.png 4hhb --style sticks
shot style-balls.png 4hhb --style balls
shot style-atoms.png 4hhb --style atoms
shot style-surface.png 4hhb --style surface

section "Looks" "How it is drawn: line, light and paper. \`toon\` is the default for cartoons, \`flat\` for the rest."
shot look-toon.png 4hhb --look toon
shot look-flat.png 4hhb --look flat
shot look-soft.png 4hhb --look soft
shot look-sketch.png 4hhb --look sketch
shot look-comic.png 4hhb --look comic
shot look-hatch.png 4hhb --look hatch
shot look-blueprint.png 4hhb --look blueprint
shot look-chalk.png 4hhb --look chalk
shot look-neon.png 4hhb --look neon
shot look-cyber.png 4hhb --look cyber
shot look-sticker.png 4hhb --look sticker
shot look-silhouette.png 4hhb --look silhouette
shot look-cutout.png 4hhb --look cutout
shot look-line.png 4hhb --look line
shot look-contour.png 4hhb --look contour
shot look-papercut.png 4hhb --look papercut
shot look-stained.png 4hhb --look stained
shot look-engraving.png 4hhb --look engraving
shot look-origami.png 4hhb --look origami
shot look-wagara.png 4hhb --look wagara
shot look-pixel.png 4hhb --look pixel
shot look-metal.png 4hhb --look metal --style surface
shot look-metal-silver.png 1kx5 --look metal --metal silver --style surface
shot look-glaze.png 4hhb --look glaze --style surface
shot look-lantern.png 4hhb --look lantern --style surface
shot look-velvet.png 4hhb --look velvet
shot look-velvet-rime.png 4hhb --look velvet --rime --background '#0b1712'
shot look-gingerbread.png 4hhb --look gingerbread
shot look-gingerbread-red.png 1ubq --look gingerbread --chain-color '*=#c8102e'
shot look-knit.png 4hhb --look knit --style surface
shot look-knit-red.png 1kx5 --look knit --style surface --pixel-columns 64 --background '#7a1420'
shot look-ascii.png 4hhb --look ascii

section "Looks on other styles" "A look goes with any style."
shot mix-atoms-comic.png 1crn --style atoms --look comic
shot mix-surface-hatch.png 1igt --style surface --look hatch
shot mix-sticks-neon.png 1bna --style sticks --look neon
shot mix-surface-blueprint.png 6vxx --style surface --look blueprint
shot mix-residues-sticker.png 1ubq --style residues --look sticker
shot mix-backbone-chalk.png 1aon --style backbone --look chalk
shot mix-surface-soft.png 1gfl --style surface --look soft
shot mix-putty-sketch.png 1mbn --style putty --look sketch
shot mix-sticks-cyber.png 1hsg --style sticks --look cyber
shot mix-surface-ascii.png 1ubq --style surface --look ascii
shot mix-surface-engraving.png 4hhb --style surface --look engraving
shot mix-surface-origami.png 1igt --style surface --look origami
shot mix-surface-wagara.png 4hhb --style surface --look wagara
shot mix-surface-papercut.png 4hhb --style surface --look papercut
shot mix-surface-stained.png 1gfl --style surface --look stained
shot mix-surface-contour.png 1ubq --style surface --look contour --levels 24
shot mix-cartoon-cutout.png 1gfl --look cutout --chain-color '*=#fcf8ee' --background '#4383cb'

section "Colour" "What the colours stand for. Without \`--color\` several chains are coloured by chain and one chain as a rainbow."
shot color-chain.png 4hhb --color chain
shot color-entity.png 4hhb --color entity
shot color-ss.png 1gfl --color ss
shot color-rainbow.png 2rh1 --color rainbow
shot color-bfactor.png 1ubq --color bfactor
shot color-residue.png 1ubq --style residues --color residue
shot color-hydrophobicity.png 1fqy --style surface --color hydrophobicity
shot color-element.png 1crn --style balls --color element
shot color-plddt.png AF_AFP04637F1 --color plddt
shot color-ramp.png 1w27 --color bfactor --ramp '#2b1a4a,#c8402a,#ffe9a8' --ramp-range 10,60

section "Palettes" "The colours that chains and entities are given." 5
shot palette-default.png 1aon
shot palette-pastel.png 1aon --palette pastel
shot palette-vivid.png 1aon --palette vivid
shot palette-earth.png 1aon --palette earth
shot palette-colorblind.png 1aon --palette colorblind

section "Colours of your own" "A chain, or any selection of residues, in a colour you name."
shot own-chain-color.png 4hhb --chain-color A=#d04a4a,C=#d04a4a,B=#e8e2d4,D=#e8e2d4
shot own-paint.png 1ubq --color chain --paint :1-17=#f7a41d --paint :23-34=#3b6fb6
shot own-ligand-carbon.png 1atp --ligand-carbon '#f7a41d' --zoom 1.6
shot own-wagara-grey.png 4hhb --style surface --look wagara --chain-color '*=#5f7d8c'
shot own-spotlight-chain.png 4hhb --style surface --spotlight /A
shot own-spotlight-site.png 4hhb --spotlight ':HEM & /A' --center-on ':HEM & /A' --zoom 2.2
shot own-strands.png 2c0x --assembly 1 --style surface --strand-colors '#c8102e,#c8102e,#ffffff,#c8102e,#ffffff' --background '#dfe7ec'
shot own-background.png 1ehz --background '#1b2a41'
shot own-paint-ss.png 1tim --paint helix=#e0705a --paint strand=#3b6fb6 --paint coil=#d9d2c3
shot own-chain-families.png 4ug0 --chain-ids auth --chain-color 'L*=#3b6fb6,L5=#a9c4e4,S*=#e08a3c,S2=#f3cf9f' --ligands none

section "Helices and bases" "How a cartoon draws helices, and a nucleic acid its bases. \`dna:\` and a sequence is an ideal duplex, and \`--bend\` lays one along a curve: a drawing, not a determined structure."
shot cartoon-ribbon.png 1mbn
shot cartoon-cylinder.png 1mbn --helix cylinder
shot nucleic-rods.png 1ehz
shot nucleic-slabs.png 1ehz --nucleic slabs
shot nucleic-rings.png 1bna --nucleic rings
shot nucleic-scale.png 1kx5 --nucleic-scale 1.8
molecule nucleic-dna.png 'dna:GATTACAGATTACAGATTACA'
molecule nucleic-ring.png 'dna:GATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACA' --bend ring
molecule nucleic-wave.png 'dna:GATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACA' --bend '0,0 20,12 40,0 60,-12 80,0' --style surface --look soft
shot nucleic-protein.png 1tgh
shot nucleosome.png 1aoi
shot smooth.png 1mbn --smooth 6

section "Ligands and side chains" "Ligands are drawn with the structure. Side chains come with \`--pocket\` or \`--sticks\`, a chain may have a style of its own, and so may any selection of residues: here the confident core of the AlphaFold model of p53 as a surface and its disordered tails as thread."
shot ligand-auto.png 1atp
shot ligand-spheres.png 1atp --ligands spheres
shot ligand-none.png 1atp --ligands none
shot pocket.png 1atp --pocket 4 --zoom 2.2
shot sticks-selection.png 1mbn --sticks "within 5 of :HEM" --zoom 1.3
shot chain-style.png 2btf --chain-style A=surface
shot chain-hidden.png 4hhb --chain-style B=hidden,D=hidden
shot style-where.png AF_AFP04637F1 --style backbone --backbone-scale 0.35 --style-where "b>=70=surface"
shot glycans.png 6vxx --color entity --palette pastel

section "Seeing inside" "\`--see-through\` draws the surface as glass over the rest, \`--within\` the chains under it. \`ligands-only\` and \`--keep-frame\` give the parts of one picture in one frame."
shot inside-surface.png 1hsg --style surface
shot inside-glass.png 1hsg --style surface --see-through 0.35 --ligands spheres
shot inside-within.png 1hsg --style surface --see-through 0.4 --within cartoon
shot inside-ligands.png 1hsg --chain-style "*=ligands-only" --keep-frame
shot inside-sticker.png 1hsg --style surface --see-through 0.4 --within cartoon --look sticker
shot inside-blueprint.png 1hsg --chain-style A=surface --see-through 0.3 --look blueprint
shot inside-chalk.png 1hsg --look chalk --fill 2
shot inside-neon.png 1hsg --style surface --look neon --fill 2

# --where-centroid writes where the ligand is in the picture; its line goes
# into the section's text.
where=$("$bin" --width 480 --height 360 --where-centroid ':MK1' -o "$out/finer-where.png" "$(entry 1hsg)")
large finer-where.png "$(entry 1hsg)"
section "Finer control" "One option at a time. \`--glass\` gives the glass one colour and \`--ligands-over\` draws the ligands over it; \`--glass-rim 1\` clears the glass face-on and leaves it dense where it turns away, as glass does, with a light outline (\`--glass-ink\`) and a light edge (\`--glass-rim-color\`) over a dark background. \`--solid\` keeps a chain opaque under the glass of the others, and \`--over\` lifts any selection over the glass, here the chromophore of GFP in one colour (\`--over-color\`). \`--along 5\` looks down a five-fold axis, of a virus capsid or of a ring of five chains, and \`--ring-colors\` colours the chains of a ring in turn round it, of every copy of an assembly. \`--hide\` leaves out what crystallisation added, by any selection, \`--ligand-color\` and \`--ligand-scale\` pick out one ligand, and \`--chain-color '*=...'\` colours every chain but those named. \`--backbone-scale 0.4\` thins the tube of the backbone style to filaments and \`--dots 2\` enlarges the comic look's dots, on atoms or on a surface. \`--waters-within 3.5\` keeps the waters that touch the protein and leaves out the rest of the solvent, \`--hatch-color\` engraves in a colour of its own, here with lines closer than the look's own (\`--hatch-lines 0.75\`), \`--hatch-invert\` lays light lines by the light on dark paper, as scraperboard does, \`--dots-pure\` prints the comic look in two tones, flat colour and solid ink, and \`--surface-smooth 4\` melts the atoms into rounder lobes. \`--over-style cartoon\` lays the fold on an opaque surface, and \`--pixel-columns\`, \`--pixel-aspect\` and \`--pixel-colors\` set the squares of the pixel look. The AlphaFold model of calmodulin, coloured by its confidence, is from the [AlphaFold Protein Structure Database](https://alphafold.ebi.ac.uk) (CC BY 4.0), as RCSB carries it. \`--where-centroid ':MK1'\` writes where the inhibitor of the last picture is, in pixels from its top left corner:

\`\`\`text
$where
\`\`\`"
shot finer-glass-over.png 1hsg --style surface --see-through 0.4 --glass '#ffffff' --ligands-over
shot finer-glass-rim-dark.png 1hsg --style surface --see-through 0.25 --glass-rim 1 --glass-ink '#ffffff' --glass-rim-color '#ffffff' --within cartoon --background '#0a0a14'
shot finer-glass-rim.png 1ema --style surface --see-through 0.25 --glass '#9cc8ff' --glass-rim 1 --within cartoon
shot finer-solid.png 4hhb --style surface --see-through 0.3 --solid A
shot finer-over.png 1ema --style surface --see-through 0.4 --glass '#ffffff' --over ':CRO' --over-color '#e0309a'
shot finer-along-capsid.png 1stm --assembly 1 --along 5
shot finer-along-ring.png 5a12 --along 5
shot finer-ring-colors.png 5bps --assembly 1 --along 10 --ring-colors '#d04a4a,#e6e6e6'
shot finer-hide.png 2rh1 --hide ':SO4,BU1,ACM,12P,GLC'
shot finer-ligand-color.png 1mbn --ligand-color 'HEM=#e03030' --ligand-scale 1.6
shot finer-chain-color-all.png 4hhb --chain-color '*=#d8d8d8,A=#d04a4a'
shot finer-plddt.png AF_AFP0DP23F1 --color plddt
shot finer-backbone-scale.png 1aon --style backbone --backbone-scale 0.4
shot finer-dots.png 1crn --style atoms --look comic --dots 2
shot finer-dots-surface.png 4hhb --style surface --look comic --dots 2
shot finer-waters-within.png 1hsg --waters-within 3.5
shot finer-hatch-color.png 1mbn --look hatch --hatch-color '#2f4f8f' --hatch-lines 0.75
shot finer-hatch-invert.png 1mbn --look hatch --hatch-invert --background '#1d1b1a' --hatch-color '#f2ead8'
shot finer-dots-pure.png 4hhb --style surface --look comic --dots-pure --dots 2
shot finer-surface-smooth.png 1ubq --style surface --surface-smooth 4
shot finer-over-style.png 4hhb --style surface --see-through 1 --surface-smooth 3 --glass '#f2f0ea' --over polymer --over-style cartoon --ligands-over --look soft
shot finer-pixel-columns.png 4hhb --style surface --look pixel --pixel-columns 48
shot finer-pixel-colors.png 4hhb --style surface --look pixel --pixel-columns 60 --pixel-aspect 1.3 --pixel-colors '#c8102e,#1d6d3b,#f4efe4' --chain-color A=#c8102e,B=#c8102e,C=#1d6d3b,D=#1d6d3b --outline 0 --background '#f4efe4'
cell finer-where.png "1hsg --where-centroid :MK1"

section "Assemblies and large structures" "\`--assembly\` builds a biological assembly from the entry's operations. A very large structure is drawn coarser by itself."
shot assembly-1stm.png 1stm --assembly 1
shot assembly-4rhv.png 4rhv --assembly 1 --color entity --palette pastel
shot assembly-5ire.png 5ire --assembly 1 --palette earth
shot assembly-1bl8.png 1bl8 --assembly 1
shot large-1aon.png 1aon --palette earth
shot large-6n2y.png 6n2y
shot large-4v9d.png 4v9d --palette pastel
shot large-3j3q.png 3j3q --palette earth

section "Labels" "Names, a legend and a scale bar on the picture, placed where they cover least. In an SVG they are text."
shot label-haem.png 4hhb --label ':HEM' --label '/A:87,58' --legend top-right --scale-bar auto
shot label-plddt.png AF_AFP04637F1 --color plddt --legend bottom-left --label '/A:100-290=DNA-binding domain' --label '/A:325-356=tetramerisation'
shot label-gfp.png 1ema --color ss --legend bottom-right --label ':CRO=chromophore' --label ':222,203,148' --look soft --zoom 0.95
shot label-blueprint.png 1hsg --look blueprint --label ':MK1=indinavir' --label ':25' --scale-bar auto

section "Several structures" "Drawn together with \`--with\`, and with \`--align\` laid over the first. \`--move\` and \`--turn\` place each of them."
together together-haemoglobins.png 4hhb 1hho --assembly 1 --align
together together-globins.png 1mbn 4hhb --align --chain-style '*#2=hidden,A#2=cartoon' --sticks '#1:93,64'
together together-gfp.png 1ema 1gfl --align --style backbone --palette vivid
together together-placed.png 4hhb 1hho --style surface --look soft --turn '#2=0,90,0' --move '#2=62,-30,20'
together together-surface.png 4hhb 1mbn --align --style cartoon --chain-style '*#1=surface' --see-through 0.35

section "Small molecules" "A chemical component, an SDF or molfile, MOL2, XYZ or SMILES. Hydrogens are left out unless asked for."
small small-atp.png ATP
small small-hem.png HEM
small small-caffeine-atoms.png CFF --style atoms
small small-cholesterol-comic.png CLR --look comic
small small-b12-hatch.png B12 --look hatch
small small-nad-neon.png NAD --look neon
small small-atp-hydrogens.png ATP --hydrogens
small small-taxol.svg TA1
molecule small-smiles.png 'smiles:CC(=O)Oc1ccccc1C(=O)O'
molecule small-smiles-flat.png 'smiles2d:CC(=O)Oc1ccccc1C(=O)O' --look blueprint
molecule small-smiles-hydrogens.png 'smiles:CN1C=NC2=C1C(=O)N(C)C(=O)N2C' --hydrogens --look soft
molecule small-smiles-atoms.png 'smiles:CC(C)Cc1ccc(cc1)[C@@H](C)C(=O)O' --style atoms --look hatch

section "Line and light" "The sliders of the viewer, as options. Each look starts from values of its own. \`--light\` moves the light, \`--second-light\` adds one, \`--lighting\` has the colours of dusk, a candle and night, and \`--lamp\` makes chosen atoms shine. \`--snow\` lets a colour settle on what faces up."
shot line-outline-0.png 1ubq --outline 0
shot line-outline-4.png 1ubq --outline 4
shot line-ink-tint-0.png 1ubq --ink-tint 0
shot line-detail-4.png 1ubq --detail 4
shot light-contrast-0.png 1ubq --contrast 0
shot light-contrast-2.png 1ubq --contrast 2
shot light-gloss-4.png 1ubq --gloss 4
shot light-occlusion-3.png 1ubq --occlusion 3
shot light-fog-0.png 1aon --fog 0
shot light-fog-1.png 1aon --fog 1
shot light-no-shadow.png 1ubq --no-shadow
shot light-background-none.png 1ubq --look hatch --background none
shot color-saturation-0.png 4hhb --saturation 0
shot color-saturation-sketch.png 4hhb --look sketch --saturation 3
shot color-saturation-hatch.png 4hhb --look hatch --saturation 3
shot light-glow-0.png 1ubq --look neon --glow 0
shot light-glow-4.png 1ubq --look neon --glow 4
shot light-neon-none.png 1ubq --look neon --background none
shot light-bottom-right.png 1ubq --style surface --look soft --light bottom-right
shot light-second.png 4hhb --look soft --light-color '#ffd9a0' --second-light bottom-right --second-light-color '#5a8cff'
shot light-dusk.png 1ubq --style surface --look soft --chain-color '*=#f4f4f8' --lighting dusk
shot light-candle.png 4hhb --style surface --look soft --lighting candle
shot light-night.png 4hhb --look toon --lighting night
shot light-snow.png 4hhb --style surface --look soft --snow '#f1f7fd' --background '#5b7a9c'
shot light-moss.png 1ubq --style surface --snow '#7a9a3a'
shot light-patina.png 4hhb --style surface --look metal --metal bronze --snow '#4aa08a'
shot light-lamps.png 4hhb --look soft --lamp ':HEM=#ff9a3c'
shot light-lamps-two.png 4hhb --style surface --look soft --see-through 0.4 --lamp '/A:HEM=#ff4030' --lamp '/B:HEM=#40a0ff'
shot light-lamp-ions.png 1ehz --style surface --look soft --lamp ':MG=#50ffb0'

section "View" "The view is chosen so that the structure shows its broad side; turn, enlarge and move it from there. \`--upright\` stands its longest extent up the picture instead. \`--depth\` and \`--normals\` write what is under each pixel into files of their own."
shot view-auto.png 1gfl
shot view-upright.png 1ema --upright
shot view-rotate.png 1gfl --rotate 90,0,0
shot view-zoom.png 1gfl --zoom 1.8
shot view-pan.png 1gfl --zoom 1.8 --pan 0.25,0.2
shot view-scale-1ubq.png 1ubq --scale 5
shot view-scale-4hhb.png 4hhb --scale 5
shot view-scale-trim.png 1ubq --scale 5 --trim
shot view-scale-lines.png 1gfl --outline 3 --scale-lines
# Beside the picture, how far each pixel is and which way it faces.
shot view-relief.png 4hhb --style surface --depth --normals
cell view-relief.depth.png "4hhb --style surface --depth"
cell view-relief.normals.png "4hhb --style surface --normals"

section "Several views" "\`--views\` draws a structure from several sides at once, at one scale, on one sheet or as a file each." 1
"$bin" --width 320 --height 260 --views six -o "$out/views-six.png" "$(entry 4hhb)"
large_at 960 780 views-six.png "$(entry 4hhb)" --views six
cell views-six.png "4hhb --views six"
"$bin" --width 240 --height 220 --views 8 --style surface --look hatch -o "$out/views-round.png" "$(entry 1ubq)"
large_at 720 660 views-round.png "$(entry 1ubq)" --views 8 --style surface --look hatch
cell views-round.png "1ubq --views 8 --style surface --look hatch"

section "Figures" "\`zdepict figure\` lays several pictures out as lettered panels of one PNG or SVG, here all at one scale." 1
"$bin" figure --width 1280 --same-scale "$(entry 1mbn)" "$(entry 4hhb)" --panel "$(entry 1gfl) --look comic" --panel "$(entry 1ubq) --label /A:48 --scale-bar auto" -o "$out/figure-same-scale.png"
cell figure-same-scale.png "figure 1mbn 4hhb --panel '1gfl --look comic' --panel '1ubq --label /A:48 --scale-bar auto' --same-scale"
"$bin" --width 320 --height 260 --views front,right,top --letters '(a)' --look soft -o "$out/figure-views.png" "$(entry 1gfl)"
large_at 960 780 figure-views.png "$(entry 1gfl)" --views front,right,top --letters '(a)' --look soft
cell figure-views.png "1gfl --views front,right,top --letters '(a)' --look soft"

section "SVG" "The same picture as a PNG, in every look and with see-through glass, in shapes that stay sharp at any size, or flat ones with \`--svg plain\`. The characters of \`ascii\` are text that can be copied."
shot svg-cartoon.svg 4hhb
shot svg-plain.svg 4hhb --svg plain
shot svg-sticker.svg 1ehz --look sticker
shot svg-comic.svg 1crn --look comic
shot svg-hatch.svg 1crn --look hatch
shot svg-neon.svg 1crn --look neon
shot svg-soft.svg 1crn --look soft
shot svg-glass.svg 1crn --style surface --see-through 0.4 --within cartoon
shot svg-silhouette.svg 4hhb --look silhouette --style surface
shot svg-cutout.svg 1ubq --look cutout
shot svg-line.svg 1crn --look line
shot svg-contour.svg 1ubq --style surface --look contour
shot svg-papercut.svg 1ubq --style surface --look papercut
shot svg-stained.svg 1ubq --style surface --look stained
shot svg-engraving.svg 1crn --look engraving
shot svg-origami.svg 1ubq --style surface --look origami
shot svg-ascii.svg 1crn --look ascii

section "Movies" "A turn of the structure, the models of an entry, or a trajectory, as GIF, APNG, MP4 or WebM." 3
"$bin" --width 320 --height 240 --frames 48 -o "$out/movie-turn.gif" "$(entry 4hhb)"
cell movie-turn.gif "-o 4hhb.gif 4hhb"
"$bin" --width 320 --height 240 --models --fps 8 -o "$out/movie-models.gif" "$(entry 1l2y)"
cell movie-models.gif "-o 1l2y.gif 1l2y --models"
if [ -n "${ZTRAJ_DATA:-}" ]; then
    "$bin" --width 320 --height 240 -o "$out/movie-trajectory.gif" -t "$ZTRAJ_DATA/1l2y.xtc" "$ZTRAJ_DATA/1l2y.pdb"
    cell movie-trajectory.gif "-o 1l2y.gif -t 1l2y.xtc 1l2y.pdb"
fi
flush

# The viewer, empty: open it and drop a file on it.
"$bin" --format html -o docs/viewer.html
