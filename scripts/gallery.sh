#!/bin/sh
# Regenerates docs/gallery from a local PDB mirror.
#
#   PDB_MIRROR=/path/to/pdb scripts/gallery.sh
#
# PDB_MIRROR is the directory that holds data/structures/divided/mmCIF and
# data/monomers/components.cif.gz.
set -eu

mirror="${PDB_MIRROR:?set PDB_MIRROR to a local PDB mirror}"
bin="${ZMOLSNAP_BIN:-./zig-out/bin/zmolsnap}"
out="docs/gallery"
mkdir -p "$out"

entry() {
    id="$1"
    mid=$(printf '%s' "$id" | cut -c2-3)
    printf '%s/data/structures/divided/mmCIF/%s/%s.cif.gz' "$mirror" "$mid" "$id"
}

snap() {
    name="$1"
    id="$2"
    shift 2
    "$bin" --width 640 --height 480 "$@" -o "$out/$name" "$(entry "$id")"
}

snap 4hhb-cartoon.png 4hhb
snap 4hhb-atoms.png 4hhb --style atoms
snap 4hhb-sketch.png 4hhb --look sketch
snap 4hhb-soft.png 4hhb --look soft --colors 0
snap 4hhb-flat-pastel.png 4hhb --look flat --palette pastel
snap 4hhb-residues.png 4hhb --style residues
snap 4hhb.svg 4hhb
snap 2rh1-rainbow.png 2rh1
snap 1gfl-ss.png 1gfl --color ss
snap 1ehz-trna.png 1ehz
snap 1bna-dna.png 1bna
snap 1igt-antibody.png 1igt --color entity --palette vivid
snap 6vxx-spike.png 6vxx
snap 1aon-groel.png 1aon --palette earth
snap 4v9d-ribosome.png 4v9d --palette pastel
snap 4rhv-capsid.png 4rhv --assembly 1 --color entity --palette pastel
snap 1stm-capsid.png 1stm --assembly 1
snap 3j3q-hiv-capsid.png 3j3q --palette earth

# Looks.
snap 4hhb-comic.png 4hhb --look comic
snap 4hhb-hatch.png 4hhb --look hatch
snap 4hhb-blueprint.png 4hhb --look blueprint
snap 4hhb-chalk.png 4hhb --look chalk
snap 4hhb-neon.png 4hhb --look neon --colors 0
snap 4hhb-pixel.png 4hhb --look pixel
snap 4hhb-sticker.png 4hhb --look sticker
snap 4hhb-silhouette.svg 4hhb --look silhouette --style surface
snap 1ehz-neon.png 1ehz --look neon --colors 0
snap 6vxx-blueprint.png 6vxx --look blueprint
snap 1igt-hatch.png 1igt --look hatch
snap 4hhb-atoms-ss.png 4hhb --style atoms --color ss
snap 4hhb-turned.png 4hhb --rotate 0,90,0

# Chemical components.
ccd="$mirror/data/monomers/components.cif.gz"
comp() {
    name="$1"
    id="$2"
    shift 2
    "$bin" --width 480 --height 360 --component "$id" "$@" -o "$out/$name" "$ccd"
}
comp ccd-atp.png ATP
comp ccd-hem.png HEM
comp ccd-nad-neon.png NAD --look neon --colors 0
comp ccd-caffeine-atoms.png CFF --style atoms
comp ccd-cholesterol-comic.png CLR --look comic
comp ccd-b12-hatch.png B12 --look hatch
comp ccd-atp-hydrogens.png ATP --hydrogens
comp ccd-taxol.svg TA1

# Bonds between residues: the glycans of the spike and their asparagines.
snap 6vxx-glycans.png 6vxx --zoom 2.4

# Movies. A turn needs nothing but the entry; the trajectory is ztraj's
# test data, drawn when ZTRAJ_DATA points at it.
snap 4hhb-turn.gif 4hhb --width 320 --height 240 --frames 48
if [ -n "${ZTRAJ_DATA:-}" ]; then
    "$bin" --width 320 --height 240 -o "$out/1l2y-trajectory.gif" \
        -t "$ZTRAJ_DATA/1l2y.xtc" "$ZTRAJ_DATA/1l2y.pdb"
fi

# An NMR ensemble, model by model.
snap 1l2y-models.gif 1l2y --width 320 --height 240 --models --fps 8

# The viewer, empty: open it and drop a file on it.
"$bin" --format html -o docs/viewer.html
