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

for f in a.png b.png; do
    if [ "$(head -c 4 "$out/$f" | od -An -c | tr -d ' \n')" != '211PNG' ]; then
        echo "$f is not a PNG" >&2
        exit 1
    fi
done
grep -q '<svg' "$out/a.svg" || { echo "a.svg has no <svg" >&2; exit 1; }
grep -qi '<html' "$out/a.html" || { echo "a.html has no <html" >&2; exit 1; }
"$bin" "$in" --list | grep -q 'chain' || { echo "--list names no chain" >&2; exit 1; }
echo "smoke test passed"
