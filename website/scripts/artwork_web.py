# /// script
# requires-python = ">=3.11"
# ///
"""Make the artwork pictures the site serves, from the full-size originals.

    uv run website/scripts/artwork_web.py <finals> <out>

<finals> is the unpacked zdepict-artwork-finals.zip of the artwork release:
finals/<set>/<name>.png. For each picture docs/artwork.md shows
(docs/artwork/<set>-<name>.jpg or .png) this writes

    <out>/full/<set>-<name>.webp    the original size, WebP at quality 90
    <out>/thumb/<set>-<name>.webp   800 pixels wide, for the page's grid

The repository keeps small JPEGs so the page also reads on GitHub; the site
shows these instead when website/artwork-web/ holds them (see build.py).
Zip <out> as zdepict-artwork-web.zip, full/ and thumb/ at its top, and attach
it to the artwork release: the Docs workflow fetches it from there.
cwebp must be on the PATH.
"""

import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    finals, out = Path(sys.argv[1]), Path(sys.argv[2])
    originals = {f"{png.parent.name}-{png.stem}": png for png in finals.glob("*/*.png")}
    shown = sorted(
        p.stem
        for p in (REPO / "docs" / "artwork").iterdir()
        if p.suffix in (".jpg", ".png")
    )
    missing = [name for name in shown if name not in originals]
    if missing:
        raise SystemExit("no original for: " + ", ".join(missing))
    for kind in ("full", "thumb"):
        (out / kind).mkdir(parents=True, exist_ok=True)

    def convert(name: str) -> None:
        src = str(originals[name])
        base = ["cwebp", "-quiet", "-m", "6", "-alpha_q", "100"]
        subprocess.run(
            [*base, "-q", "90", src, "-o", str(out / "full" / f"{name}.webp")],
            check=True,
        )
        subprocess.run(
            [
                *base,
                "-q",
                "84",
                "-resize",
                "800",
                "0",
                src,
                "-o",
                str(out / "thumb" / f"{name}.webp"),
            ],
            check=True,
        )

    with ThreadPoolExecutor() as pool:
        list(pool.map(convert, shown))
    size = sum(f.stat().st_size for f in out.rglob("*.webp")) / 1e6
    print(f"{len(shown)} pictures, {size:.0f} MB -> {out}")


if __name__ == "__main__":
    main()
