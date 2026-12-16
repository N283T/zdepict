"""zdepict's pictures for a view another tool wrote (camera.json): one per
look, transparent, at full size and drawn again at each smaller width
(as zdepict-auto@400.png), and the map of what is where.

    python render_zdepict.py <zdepict> <cif> <out dir> <prefix> [look ...]
"""

import json
import subprocess
import sys
from pathlib import Path

from palette import id_colors

LOOKS = ["auto", "flat", "soft", "comic", "hatch", "sketch"]
SMALL = (400, 200)


def at(cif: str, view: dict, width: int) -> list[str]:
    """The options that draw the view at `width`: the same camera, its
    scale shrunk with the picture."""
    numbers = view["camera"].split(",")
    numbers[-1] = repr(float(numbers[-1]) * width / view["width"])
    height = view["height"] * width // view["width"]
    return [cif, "--camera", ",".join(numbers), "--width", str(width), "--height", str(height),
            "--background", "none", "--chain-ids", "auth"]  # fmt: skip


def main() -> None:
    exe, cif, out, prefix, *looks = sys.argv[1:]
    out = Path(out)
    view = json.loads((out / f"{prefix}camera.json").read_text())
    common = at(cif, view, view["width"])
    for look in looks or LOOKS:
        for width in (view["width"], *SMALL):
            tail = "" if width == view["width"] else f"@{width}"
            path = out / f"{prefix}zdepict-{look}{tail}.png"
            subprocess.run(
                [exe, *at(cif, view, width), "--look", look, "-o", str(path)],
                check=True,
            )
    colors = id_colors(len(view["chains"]))
    flat = ",".join(f"{c}={h}" for c, h in zip(view["chains"], colors))
    subprocess.run(
        [exe, *common, "--look", "flat", "--outline", "0", "--occlusion", "0", "--no-shadow",
         "--fog", "0", "--color", "chain", "--chain-color", flat,
         "-o", str(out / f"{prefix}zdepict-id.png")],
        check=True,
    )  # fmt: skip


if __name__ == "__main__":
    main()
