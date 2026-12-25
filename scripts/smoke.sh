#!/bin/sh
# smoke.sh [zdepict]: draw the test structure in each output format and check
# that what comes out is that format.
set -eu
bin="${1:-zig-out/bin/zdepict}"
cd "$(dirname "$0")/.."
out="$(mktemp -d)"
trap 'rm -r "$out"' EXIT
in=test_data/1crn.cif.gz

"$bin" --version
"$bin" "$in" -o "$out/a.png"
"$bin" "$in" --style surface --look hatch -o "$out/b.png"
"$bin" "$in" -o "$out/a.svg"
"$bin" "$in" -o "$out/a.html"
"$bin" "$in" --views six -o "$out/views.png"
"$bin" "$in" --views front,y30x-20 --format svg --out-dir "$out/views"
"$bin" "$in" --with "$in" --align -v -o "$out/two.png" 2> "$out/two.txt"
grep -q '46 of 46 residue pairs' "$out/two.txt" || { echo "a structure does not lie over itself" >&2; exit 1; }
"$bin" "$in" --label ':10' --legend top-left --scale-bar auto -o "$out/labels.png"
"$bin" "$in" --label ':10=Ile10' --scale-bar 5 -o "$out/labels.svg"
grep -q '>Ile10</text>' "$out/labels.svg" && grep -q '>5 Å</text>' "$out/labels.svg" || { echo "labels.svg has no labels" >&2; exit 1; }
# The ascii look as pixels, as copyable SVG text and as text; shown in a
# terminal as characters, as Braille and as an image of the kitty protocol.
"$bin" "$in" --look ascii -o "$out/ascii.png"
"$bin" "$in" --look ascii -o "$out/ascii.svg"
"$bin" "$in" --ascii-columns 60 -o "$out/ascii.txt"
grep -q '<text x=' "$out/ascii.svg" || { echo "ascii.svg has no rows of text" >&2; exit 1; }
grep -q '[|/\\_]' "$out/ascii.txt" || { echo "ascii.txt has no edges" >&2; exit 1; }
if grep -q "$(printf '\033')" "$out/ascii.txt"; then echo "ascii.txt has colour written to a file" >&2; exit 1; fi
[ "$(awk '{ if (length($0) > n) n = length($0) } END { print n }' "$out/ascii.txt")" -le 60 ] || { echo "ascii.txt is wider than 60 columns" >&2; exit 1; }
COLUMNS=80 LINES=24 "$bin" show "$in" --terminal ascii > "$out/show.txt"
grep -q "$(printf '\033')\[38;" "$out/show.txt" || { echo "show --terminal ascii wrote no colour" >&2; exit 1; }
COLUMNS=80 LINES=24 "$bin" show "$in" --terminal kitty > "$out/kitty.txt"
head -c 12 "$out/kitty.txt" | grep -q "_Ga=T,f=100" || { echo "show --terminal kitty wrote no kitty image" >&2; exit 1; }
COLUMNS=80 LINES=24 COLORTERM=truecolor "$bin" show "$in" --terminal braille > "$out/braille.txt"
LC_ALL=C grep -q "$(printf '\342')[$(printf '\240-\243')]" "$out/braille.txt" || { echo "show --terminal braille wrote no Braille" >&2; exit 1; }
"$bin" figure "$in" --panel "$in --look comic --rotate 0,90,0" --same-scale --size 85mm --dpi 300 -o "$out/figure.png"
"$bin" figure "$in" --panel "$in --style surface" --letters '(a)' --size 85mm -o "$out/figure.svg"
grep -q 'width="85.01mm"' "$out/figure.svg" && grep -q '<g id="panel-b">' "$out/figure.svg" && grep -q '>(b)</text>' "$out/figure.svg" || { echo "figure.svg has no panels" >&2; exit 1; }
grep -q 'pHYs' "$out/figure.png" || { echo "figure.png records no resolution" >&2; exit 1; }
if "$bin" figure "$in" --panel "$in -o x.png" -o "$out/bad.png" 2> "$out/bad.txt"; then echo "a panel took --output" >&2; exit 1; fi
grep -q 'panel B: -o is of the whole figure' "$out/bad.txt" || { echo "a panel's --output is refused without the reason" >&2; exit 1; }
"$bin" 'smiles:CC(=O)Oc1ccccc1C(=O)O aspirin' -o "$out/smiles.png"
"$bin" 'smiles2d:CC(=O)Oc1ccccc1C(=O)O' -o "$out/smiles2d.png"
if "$bin" smiles:C1CC -o "$out/bad.png" 2> "$out/bad.txt"; then echo "an open ring was drawn" >&2; exit 1; fi
grep -q 'unclosed ring' "$out/bad.txt" || { echo "a bad SMILES is refused without the reason" >&2; exit 1; }

for f in a.png b.png views.png two.png labels.png figure.png smiles.png smiles2d.png ascii.png; do
    if [ "$(head -c 4 "$out/$f" | od -An -c | tr -d ' \n')" != '211PNG' ]; then
        echo "$f is not a PNG" >&2
        exit 1
    fi
done
[ -s "$out/views/1crn-front.svg" ] && [ -s "$out/views/1crn-y30x-20.svg" ] || { echo "--views wrote no files" >&2; exit 1; }
grep -q '<svg' "$out/a.svg" || { echo "a.svg has no <svg" >&2; exit 1; }
# As a PNG by default, in layers; and of flat shapes when asked.
grep -q '<g id="fill">' "$out/a.svg" && grep -q '<g id="ink">' "$out/a.svg" || { echo "a.svg has no layers" >&2; exit 1; }
"$bin" "$in" -o "$out/again.svg"
cmp "$out/a.svg" "$out/again.svg" || { echo "a shaded SVG is not deterministic" >&2; exit 1; }
"$bin" "$in" --svg plain -o "$out/plain.svg"
grep -q '<g id="edges"' "$out/plain.svg" && ! grep -q '<g id="fill">' "$out/plain.svg" || { echo "--svg plain is not plain" >&2; exit 1; }
# The same, taken apart by chain and ligand.
"$bin" "$in" --svg chains -o "$out/chains.svg"
grep -q '<g id="chain-A">' "$out/chains.svg" && grep -q '<g id="chain-A-ink">' "$out/chains.svg" || { echo "--svg chains has no chain" >&2; exit 1; }
# Secondary structure, insertion codes and wildcards are read in a selection.
for text in helix strand coil :10A-20 '/*:10-20'; do "$bin" "$in" --paint "$text=#ff0000" -o "$out/chosen.svg" 2> /dev/null || { echo "--paint did not take $text" >&2; exit 1; }; done

# A spotlight changes the picture, and is refused out of its range.
"$bin" "$in" --spotlight :10-20 -o "$out/lit.svg"
! cmp -s "$out/a.svg" "$out/lit.svg" || { echo "--spotlight changed nothing" >&2; exit 1; }
if "$bin" "$in" --spotlight :10 --spotlight-reach 21 -o "$out/lit.svg" 2> /dev/null; then echo "--spotlight-reach took 21" >&2; exit 1; fi
# Every look, and glass, in shapes of its own.
for case in comic:dots hatch:lines neon:glow cyber:scan chalk:grain sticker:border blueprint:paper pixel:pixels line:outline contour:contour papercut:sheet-1 stained:panes engraving:lines origami:faces wagara:figures; do
    "$bin" "$in" --look "${case%:*}" --width 200 --height 150 -o "$out/look.svg"
    grep -q "<g id=\"${case#*:}\"" "$out/look.svg" || { echo "an SVG in ${case%:*} has no ${case#*:}" >&2; exit 1; }
done
"$bin" "$in" --style surface --see-through 0.4 --within cartoon --width 200 --height 150 -o "$out/glass.svg"
grep -q '<g id="under-fill">' "$out/glass.svg" && grep -q '<g id="glass" opacity="0.400">' "$out/glass.svg" || { echo "an SVG has no glass" >&2; exit 1; }
grep -qi '<html' "$out/a.html" || { echo "a.html has no <html" >&2; exit 1; }
"$bin" "$in" --list | grep -q 'chain' || { echo "--list names no chain" >&2; exit 1; }
# A spin for a web page: a folder, never one file.
if "$bin" "$in" --format spin -o "$out/spin.webp" 2> /dev/null; then echo "--format spin wrote one file" >&2; exit 1; fi
if "$bin" "$in" --format spin --frames 7 --out-dir "$out/spin7" 2> /dev/null; then echo "--format spin took frames that do not divide 360" >&2; exit 1; fi
if command -v ffmpeg > /dev/null && ffmpeg -hide_banner -encoders 2> /dev/null | grep -q libwebp; then
    "$bin" "$in" --format spin --frames 12 --spin-fine 2 --width 120 --height 120 --out-dir "$out/spin"
    [ -s "$out/spin/1crn-000.webp" ] && [ -s "$out/spin/1crn-002.webp" ] && [ -s "$out/spin/1crn-330.webp" ] && [ -s "$out/spin/1crn-358.webp" ] \
        && [ ! -e "$out/spin/1crn-003.webp" ] && [ "$(ls "$out/spin" | grep -c '\.webp$')" = 16 ] || { echo "--format spin wrote the wrong frames" >&2; exit 1; }
    grep -q 'customElements.define("zdepict-spin"' "$out/spin/zdepict-spin.js" || { echo "spin has no player" >&2; exit 1; }
    grep -q 'src="1crn-###.webp" step="30" fine="2"' "$out/spin/1crn.html" || { echo "spin page plays no frames" >&2; exit 1; }
fi
# The same from the shapes of an SVG, which needs no ffmpeg.
"$bin" "$in" --format spin-svg --width 120 --height 120 --out-dir "$out/vector"
grep -q '^{"zdepict":1,"size":\[120,120\]' "$out/vector/1crn.json" || { echo "--format spin-svg wrote no shapes" >&2; exit 1; }
grep -q '<script type="application/json">' "$out/vector/1crn.html" && [ -s "$out/vector/zdepict-spin.js" ] || { echo "spin-svg has no page" >&2; exit 1; }
"$bin" "$in" --format spin-svg --width 120 --height 120 --out-dir "$out/vector2"
cmp "$out/vector/1crn.html" "$out/vector2/1crn.html" || { echo "--format spin-svg is not deterministic" >&2; exit 1; }
if "$bin" "$in" --format spin-svg --style surface --out-dir "$out/vector3" 2> /dev/null; then echo "--format spin-svg took a surface" >&2; exit 1; fi
if "$bin" "$in" --format spin-svg --look sticker --out-dir "$out/vector3" 2> /dev/null; then echo "--format spin-svg took a look" >&2; exit 1; fi
# And from the solid geometry, drawn with WebGL.
"$bin" "$in" --format spin-3d --width 120 --height 120 --out-dir "$out/solid"
gzip -dc "$out/solid/1crn.mesh" | head -n 1 | grep -q '^{"zdepict":1,"solid":1,"size":\[120,120\]' || { echo "--format spin-3d wrote no mesh" >&2; exit 1; }
grep -q '<script type="application/octet-stream">' "$out/solid/1crn.html" && grep -q 'zdepictSolid = ' "$out/solid/zdepict-spin-3d.js" && [ -s "$out/solid/zdepict-spin.js" ] || { echo "spin-3d has no page" >&2; exit 1; }
"$bin" "$in" --format spin-3d --width 120 --height 120 --out-dir "$out/solid2"
cmp "$out/solid/1crn.html" "$out/solid2/1crn.html" || { echo "--format spin-3d is not deterministic" >&2; exit 1; }
"$bin" "$in" --format spin-3d --style surface --see-through 0.5 --within cartoon --out-dir "$out/solid2"
if "$bin" "$in" --format spin-3d --look pixel --out-dir "$out/solid3" 2> /dev/null; then echo "--format spin-3d took the pixel look" >&2; exit 1; fi
if "$bin" "$in" --format spin-3d --fill 2 --out-dir "$out/solid3" 2> /dev/null; then echo "--format spin-3d took --fill" >&2; exit 1; fi
# The assistant's server, as far as it goes without a browser.
printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{}}}' \
    '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' | "$bin" mcp > "$out/mcp.txt"
grep -q '"name":"get_picture"' "$out/mcp.txt" || { echo "mcp lists no tools" >&2; exit 1; }
echo "smoke test passed"
