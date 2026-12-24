# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow>=10"]
# ///
"""Draw every entry of the PDB, time it, and lay some of them out as a wall.

    MMCIF_DIR=/path/to/pdb/data/structures/divided/mmCIF \
        uv run website/scripts/archive.py <directory for the pictures>

Run it after `zig build -Doptimize=ReleaseFast`. The pictures take 5 GB. The
time printed is the one that the home page and docs/cli.md quote.

Writes website/static/img/home/archive.webp, COLUMNS x ROWS entries taken at
even steps through the archive, and archive.json, their IDs in reading order.
With pictures in the directory already, only the wall is made.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import time
from pathlib import Path

from PIL import Image

COLUMNS, ROWS, CELL = 40, 16, 64
OUT = Path(__file__).resolve().parents[1] / "static" / "img" / "home"


def draw(pictures: Path) -> None:
    entries = sorted(Path(os.environ["MMCIF_DIR"]).glob("*/*.cif.gz"))
    listed = pictures.with_suffix(".txt")
    listed.write_text("".join(f"{entry}\n" for entry in entries))
    program = os.environ.get("ZDEPICT", "zig-out/bin/zdepict")
    options = ["--width", "256", "--height", "256"]
    start = time.perf_counter()
    subprocess.run(
        [program, "--inputs", listed, "--out-dir", pictures, *options], check=False
    )
    print(f"{len(entries)} entries, {time.perf_counter() - start:.1f} s")


def lay_out(pictures: Path) -> None:
    drawn = sorted(pictures.glob("*.png"), key=lambda p: (p.stem[1:3], p.stem))
    count = COLUMNS * ROWS
    chosen = [drawn[i * len(drawn) // count] for i in range(count)]
    wall = Image.new("RGBA", (COLUMNS * CELL, ROWS * CELL))
    for i, path in enumerate(chosen):
        picture = Image.open(path).convert("RGBA")
        picture = picture.resize((CELL, CELL), Image.Resampling.LANCZOS)
        wall.paste(picture, (i % COLUMNS * CELL, i // COLUMNS * CELL))
    wall.save(OUT / "archive.webp", quality=55, alpha_quality=50, method=6)
    ids = [path.stem for path in chosen]
    (OUT / "archive.json").write_text(json.dumps(ids, separators=(",", ":")) + "\n")
    print(f"{count} of {len(drawn)} pictures on the wall")


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    pictures = Path(sys.argv[1])
    if not pictures.is_dir():
        draw(pictures)
    lay_out(pictures)


if __name__ == "__main__":
    main()
