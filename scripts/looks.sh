#!/bin/sh
# Regenerates the small pictures of the styles and the looks that the viewer
# shows in its Style and Look panels, and writes them into src/viewer/viewer.html.
#
#   scripts/looks.sh path/to/1crn.cif.gz
#
# The pictures are of crambin (1crn): small, with helices and a sheet.
set -eu

input="${1:?give the structure file to draw, such as 1crn.cif.gz}"
bin="${ZDEPICT_BIN:-./zig-out/bin/zdepict}"
page="src/viewer/viewer.html"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

styles="auto cartoon backbone putty sticks balls atoms residues surface"
{
    printf 'const STYLE_PICTURES = {\n'
    for style in $styles; do
        "$bin" --width 160 --height 120 --style "$style" --no-shadow --zoom 1.15 --colors 32 -o "$work/$style.png" "$input"
        printf '  %s: "%s",\n' "$style" "$(base64 < "$work/$style.png" | tr -d '\n')"
    done
    printf '};\n'
} > "$work/styles.js"

looks="auto toon flat soft sketch pixel comic hatch blueprint chalk neon cyber sticker silhouette cutout line contour papercut stained engraving origami wagara metal glaze lantern velvet gingerbread knit ascii"
{
    printf 'const LOOK_PICTURES = {\n'
    for look in $looks; do
        "$bin" --width 192 --height 144 --look "$look" --no-shadow --zoom 1.15 --colors 48 -o "$work/$look.png" "$input"
        printf '  %s: "%s",\n' "$look" "$(base64 < "$work/$look.png" | tr -d '\n')"
    done
    printf '};\n'
} > "$work/looks.js"

awk -v file="$work/looks.js" -v styles="$work/styles.js" '
    /^\/\/ STYLES: / { print; while ((getline line < styles) > 0) print line; skip = 1; next }
    /^\/\/ END STYLES/ { skip = 0 }
    /^\/\/ LOOKS: / { print; while ((getline line < file) > 0) print line; skip = 1; next }
    /^\/\/ END LOOKS/ { skip = 0 }
    !skip { print }
' "$page" > "$work/page.html"
cp "$work/page.html" "$page"
