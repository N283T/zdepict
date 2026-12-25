#!/bin/sh
# Draw the pictures of the home page (website/static/img/home/) and write the
# structures that turn in it (website/static/spin/).
# The wall of the whole archive is made by archive.py.
#
#   MMCIF_DIR=/path/to/pdb/data/structures/divided/mmCIF \
#   CCD_FILE=/path/to/components.cif.gz \
#   AFDB_DIR=/path/to/alphafold/models \
#   sh website/scripts/pictures.sh
#
# Run it from the repository root, after `zig build -Doptimize=ReleaseFast`.
#
# MMCIF_DIR   a copy of the PDB archive's divided mmCIF tree: the entry 1abc is
#             $MMCIF_DIR/ab/1abc.cif.gz (as on files.wwpdb.org, pub/pdb/data/
#             structures/divided/mmCIF).
# CCD_FILE    the Chemical Component Dictionary, components.cif.gz (from
#             files.wwpdb.org, pub/pdb/data/monomers).
# AFDB_DIR    a directory holding AlphaFold DB models named as the database
#             names them, AF-<accession>-F1-model_v6.cif.gz.
# ZDEPICT     the program (default: zig-out/bin/zdepict).
# WORK        scratch directory for the PNG and MP4 output
#             (default: .cache/pictures).
#
# Each picture is one zdepict command, written out below as the home page shows
# it; the page shows the input as <id>.cif.gz. zdepict writes PNG; the page
# serves the same pictures as WebP (cwebp), and the movie re-encoded with
# ffmpeg at a lower bit rate. Both tools must be on the PATH.

set -eu

: "${MMCIF_DIR:?set MMCIF_DIR to the divided mmCIF directory}"
: "${CCD_FILE:?set CCD_FILE to components.cif.gz}"
: "${AFDB_DIR:?set AFDB_DIR to a directory of AlphaFold DB models}"
ZDEPICT=${ZDEPICT:-zig-out/bin/zdepict}
WORK=${WORK:-.cache/pictures}
OUT=website/static/img/home
SPIN=website/static/spin

for tool in "$ZDEPICT" cwebp ffmpeg; do
  command -v "$tool" > /dev/null 2>&1 || { echo "pictures.sh: $tool not found" >&2; exit 1; }
done

mkdir -p "$WORK" "$OUT/art" "$SPIN"

# The file of a PDB entry in the mirror.
entry() {
  mid=$(printf '%s' "$1" | cut -c2-3)
  printf '%s/%s/%s.cif.gz' "$MMCIF_DIR" "$mid" "$1"
}

# webp <png> <out.webp> [cwebp options]: lossy WebP with alpha.
webp() {
  src=$1 dst=$2
  shift 2
  cwebp -quiet -q 82 -alpha_q 90 -m 6 "$@" "$src" -o "$dst"
}

z() {
  # Echo the command as the page shows it: inputs by file name, outputs in WORK
  # by file name.
  echo "zdepict $*" | sed "s|$MMCIF_DIR/[^/ ]*/||g; s|$CCD_FILE|components.cif.gz|; s|$AFDB_DIR/||; s|$WORK/||g"
  "$ZDEPICT" "$@"
}

# spin <name> <id> [options]: a mesh that <zdepict-spin> turns, and the scripts
# that play it, which have to be of the same version.
spin() {
  name=$1 id=$2
  shift 2
  z "$(entry "$id")" --format spin-3d --out-dir "$WORK/spin-$name" --background none "$@"
  cp "$WORK/spin-$name/$id.mesh" "$SPIN/$name.mesh"
  cp "$WORK/spin-$name/zdepict-spin.js" "$WORK/spin-$name/zdepict-spin-3d.js" "$SPIN/"
}

# ----- Hero: ten structures; the page shows one, picked at random -----
#
# The picture is seen until the mesh of the same view is drawn over it.

# still <name> <id> <scale> <pan> <size> [options]: the picture under a mesh. A
# spin is drawn at the scale that holds its whole turn and about its middle, so
# the picture is given that scale (it is in the mesh's header) and the part of
# its width that it lies off by.
still() {
  name=$1 id=$2 scale=$3 pan=$4 size=$5
  shift 5
  z -o "$WORK/$name.png" --width "$size" --height "$size" --background none \
    --scale "$scale" --pan="$pan,0" "$@" "$(entry "$id")"
}

hero() {
  id=$1 scale=$2 pan=$3
  shift 3
  spin "$id" "$id" --width 1200 --height 1200 "$@"
  still "$id" "$id" "$scale" "$pan" 1200 "$@"
  webp "$WORK/$id.png" "$OUT/$id.webp"
  webp "$WORK/$id.png" "$OUT/$id-600.webp" -resize 600 600
}

hero 2ms2 3.7998 0 --assembly 1 --along 5 # a virus capsid down its five-fold axis
hero 1aon 5.4430 -0.0117 --upright # the chaperonin GroEL with GroES
hero 1jb0 5.2919 -0.0071 --assembly 1 --along 3 # photosystem I, a trimer
hero 1uun 9.2712 0 --assembly 1 --along 8 # the porin MspA down its pore
hero 5ec5 9.0474 -0.0029 --assembly 1 --upright-axis 9 # the lysenin pore, stood on its axis
hero 6n2y 4.9743 0 --upright # an ATP synthase
hero 6vxx 6.9415 -0.0138 --upright-axis 3 # the SARS-CoV-2 spike
hero 7k00 4.0170 -0.0063 # a bacterial ribosome
hero 1aoi 6.0999 -0.0279 --along 2 # a nucleosome
hero 1bl8 15.3581 0 --assembly 1 --along 4 # the potassium channel KcsA

# ----- Looks: green fluorescent protein (1ema) in each look -----

for look in toon flat soft sketch comic hatch blueprint chalk neon sticker silhouette pixel; do
  z -o "$WORK/1ema-$look.png" --width 400 --height 400 --look "$look" "$(entry 1ema)"
  if [ "$look" = pixel ]; then
    cwebp -quiet -lossless -z 9 "$WORK/1ema-$look.png" -o "$OUT/1ema-$look.webp"
  else
    webp "$WORK/1ema-$look.png" "$OUT/1ema-$look.webp"
  fi
done

# ----- Uses -----

# A drug in its pocket: imatinib (STI) in the Abl kinase domain.
z -o "$WORK/1iep.png" --width 600 --height 600 --assembly 1 --style surface \
  --see-through 0.4 --within cartoon --ligands-over --ligand-carbon '#f7a41d' \
  --center-on :STI --zoom 1.6 "$(entry 1iep)"
webp "$WORK/1iep.png" "$OUT/1iep.webp"

# A membrane pore stood on its seven-fold axis: alpha-hemolysin.
z -o "$WORK/7ahl.png" --width 600 --height 600 --upright-axis 7 "$(entry 7ahl)"
webp "$WORK/7ahl.png" "$OUT/7ahl.webp"

# A predicted model coloured by its confidence: AlphaFold DB, human p53.
z -o "$WORK/AF-P04637.png" --width 600 --height 600 --color plddt \
  "$AFDB_DIR/AF-P04637-F1-model_v6.cif.gz"
webp "$WORK/AF-P04637.png" "$OUT/AF-P04637.webp"

# A small molecule from the Chemical Component Dictionary: haem.
z -o "$WORK/HEM.png" --width 600 --height 600 --component HEM "$CCD_FILE"
webp "$WORK/HEM.png" "$OUT/HEM.webp"

# SVG: a transfer RNA. Written as zdepict writes it.
z -o "$OUT/1ehz.svg" --width 600 --height 600 "$(entry 1ehz)"

# A movie: the 116 models of an NMR ensemble of ubiquitin, played.
z -o "$WORK/2k39.mp4" --models --width 480 --height 480 --background '#f5f5f2' "$(entry 2k39)"
ffmpeg -v error -y -i "$WORK/2k39.mp4" -c:v libx264 -crf 30 -preset veryslow \
  -pix_fmt yuv420p -movflags +faststart -an "$OUT/2k39.mp4"
ffmpeg -v error -y -i "$OUT/2k39.mp4" -frames:v 1 "$WORK/2k39-poster.png"
webp "$WORK/2k39-poster.png" "$OUT/2k39-poster.webp"

# ----- On your page: three structures that turn -----

web() {
  name=$1 id=$2 scale=$3 pan=$4
  shift 4
  spin "$name" "$id" --width 720 --height 720 "$@"
  still "$name" "$id" "$scale" "$pan" 720 "$@"
  webp "$WORK/$name.png" "$SPIN/$name.webp"
}

web web-4hhb 4hhb 9.5456 0
web web-1ema 1ema 11.9185 0.0139 --look comic
web web-1igt 1igt 3.5242 -0.0361 --style surface --look hatch

# ----- Pieces of zdepict-artwork (a checkout beside this one), smaller -----

for piece in pop-comic-cover enzyme-phycocyanin-ring studio-cover-rotary odd-designed-bestiary \
  nucleic-polii-poster glue-stuck-on-you-badge afield-f-kite-day turn-e-scratchboard; do
  for src in "${ARTWORK:-../zdepict-artwork}"/artwork/"$piece".*; do
    cwebp -quiet -q 78 -alpha_q 80 -m 6 -resize 0 640 "$src" -o "$OUT/art/$piece.webp"
  done
done

du -ch "$OUT"/*.webp "$OUT"/*.svg "$OUT"/*.mp4 "$OUT"/art/*.webp "$SPIN"/* | tail -1
