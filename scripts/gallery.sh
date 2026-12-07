#!/bin/sh
# Regenerates docs/gallery from a local PDB mirror.
#
#   PDB_MIRROR=/path/to/pdb scripts/gallery.sh
#
# PDB_MIRROR is the directory that holds data/structures/divided/mmCIF.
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
