#!/bin/sh
# Draws each entry with ChimeraX, PyMOL and zdepict, the same view for
# each pair, and measures how legible each picture is (measure.py).
#
#   bench/legibility/run.sh <work dir> [pdb id ...]
#
# CHIMERAX is ChimeraX's program, PYMOL_PYTHON a Python that imports pymol
# (open-source PyMOL), ZDEPICT zdepict (default zig-out/bin/zdepict), and
# PDB_MIRROR a local copy of the archive's mmCIF files (divided layout);
# else each entry is fetched from RCSB.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$1; shift
ids=${*:-4hhb 1bl8 2btf 1igt 1aon}
zdepict=${ZDEPICT:-$here/../../zig-out/bin/zdepict}
chimerax=${CHIMERAX:-/Applications/ChimeraX-1.11.1.app/Contents/bin/ChimeraX}
pymol=${PYMOL_PYTHON:-python3}
mkdir -p "$work/in" "$work/out"
for id in $ids; do
  cif=$work/in/$id.cif
  if [ ! -s "$cif" ]; then
    mid=$(echo "$id" | cut -c2-3)
    if [ -n "${PDB_MIRROR:-}" ] && [ -f "$PDB_MIRROR/$mid/$id.cif.gz" ]; then
      gunzip -c "$PDB_MIRROR/$mid/$id.cif.gz" > "$cif"
    else
      curl -sf "https://files.rcsb.org/download/$id.cif" -o "$cif"
    fi
  fi
  "$chimerax" --nostatus --script "$here/render_chimerax.py $cif $work/out/$id" > /dev/null 2>&1
  python3 "$here/render_zdepict.py" "$zdepict" "$cif" "$work/out/$id" ""
  "$pymol" "$here/render_pymol.py" "$cif" "$work/out/$id-pymol" > /dev/null 2>&1
  python3 "$here/render_zdepict.py" "$zdepict" "$cif" "$work/out/$id-pymol" pymol-
done
uv run -q "$here/measure.py" "$work"/out/* > "$work/results.json"
python3 "$here/table.py" "$work/results.json"
