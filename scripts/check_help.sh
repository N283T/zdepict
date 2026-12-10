#!/bin/sh
# check_help.sh [zdepict]: fail unless the help block in docs/cli.md is exactly
# what `zdepict --help` prints.
set -eu
bin="${1:-zig-out/bin/zdepict}"
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -r "$tmp"' EXIT
"$bin" --help > "$tmp/help.txt"
awk '/^```text$/ {if (!done) {on = 1; next}} /^```$/ {if (on) {on = 0; done = 1}} on' docs/cli.md > "$tmp/doc.txt"
if ! diff -u "$tmp/doc.txt" "$tmp/help.txt"; then
    echo "docs/cli.md does not match zdepict --help" >&2
    exit 1
fi
echo "docs/cli.md matches zdepict --help"
