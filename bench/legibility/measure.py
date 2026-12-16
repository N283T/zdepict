# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy>=1.26", "pillow>=10"]
# ///
"""How legible a picture is in greyscale, at the size it is shown.

    uv run measure.py <out dir> ...

Each directory holds pictures (`<name>.png`, transparent background) and,
for each tool, a map of what is where (`<tool>-id.png`: each chain in a flat
colour of `palette.id_colors`, in the order of `camera.json`'s chains). A
picture is laid on white, made grey (CIE L*) and shrunk to each width in
WIDTHS, as a page or a slide shrinks it. Then:

- edge: how much an edge stands out where the map changes, between the
  structure and the background (`ground`) or between two chains (`chains`).
  At each pixel of such an edge it is the range of L* in the 3 x 3 pixels
  round it, less the median range inside a chain (so that a texture, such
  as hatching, does not count as an edge). Given as the median over the
  edge's pixels, and as the share of them standing out by at least
  VISIBLE (L*), which is the share of the edge one can see.
- apart: how far apart in L* two chains that touch are, as the median
  over such pairs of the difference of their median L*: whether a grey
  print still tells them apart without any edge.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from numpy.lib.stride_tricks import sliding_window_view
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from palette import id_colors

WIDTHS = (1600, 400, 200)
VISIBLE = 10.0


def lightness(rgb: np.ndarray) -> np.ndarray:
    """CIE L* of sRGB values in 0..1."""
    linear = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    y = linear @ np.array([0.2126, 0.7152, 0.0722])
    return np.where(y > 216 / 24389, 116 * np.cbrt(y) - 16, y * 24389 / 27)


def on_white(path: Path) -> Image.Image:
    image = Image.open(path).convert("RGBA")
    page = Image.new("RGBA", image.size, "white")
    page.alpha_composite(image)
    return page.convert("RGB")


def labels_of(path: Path, count: int) -> np.ndarray:
    """-1 for the background, the chain's index, or -2 where the colour is
    none of the chains' (ligands drawn by element, outlines)."""
    image = np.asarray(Image.open(path).convert("RGBA"), dtype=np.float64) / 255
    rgb, alpha = image[..., :3], image[..., 3]
    palette = np.array(
        [[int(h[i : i + 2], 16) / 255 for i in (1, 3, 5)] for h in id_colors(count)]
    )
    # Hue, not shade: each colour scaled to its brightest channel.
    top = np.maximum(rgb.max(axis=-1, keepdims=True), 1e-6)
    hue = rgb / top
    hues = palette / palette.max(axis=-1, keepdims=True)
    distance = np.linalg.norm(hue[..., None, :] - hues[None, None], axis=-1)
    nearest = distance.argmin(axis=-1)
    saturated = (rgb.max(axis=-1) - rgb.min(axis=-1)) > 0.25
    out = np.where(saturated & (distance.min(axis=-1) < 0.35), nearest, -2)
    return np.where(alpha < 0.5, -1, out)


def shrink_labels(labels: np.ndarray, width: int) -> np.ndarray:
    height = round(labels.shape[0] * width / labels.shape[1])
    image = Image.fromarray((labels + 2).astype(np.uint8))
    return np.asarray(image.resize((width, height), Image.NEAREST)).astype(int) - 2


def edges(labels: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Pixels on an edge with the background, on an edge between chains,
    and inside a chain (all 3 x 3 the same chain)."""
    padded = np.pad(labels, 1, mode="edge")
    window = sliding_window_view(padded, (3, 3)).reshape(*labels.shape, 9)
    known = labels >= 0
    ground = known & (window == -1).any(axis=-1)
    other = (window >= 0) & (window != labels[..., None])
    chains = known & other.any(axis=-1)
    inside = known & (window == labels[..., None]).all(axis=-1)
    return ground, chains, inside


def edge_row(page: Image.Image, labels: np.ndarray, width: int) -> dict:
    """How the edges stand out in `page` shown `width` pixels wide."""
    if page.width != width:
        page = page.resize((width, round(page.height * width / page.width)), Image.BOX)
    grey = lightness(np.asarray(page, dtype=np.float64) / 255)
    shrunk = shrink_labels(labels, width)
    ground, chains, inside = edges(shrunk)
    window = sliding_window_view(np.pad(grey, 1, mode="edge"), (3, 3))
    spread = window.max(axis=(-1, -2)) - window.min(axis=(-1, -2))
    texture = float(np.median(spread[inside])) if inside.any() else 0.0
    row = {"texture": round(texture, 1)}
    for name, mask in (("ground", ground), ("chains", chains)):
        if not mask.any():
            continue
        stand = np.clip(spread[mask] - texture, 0, None)
        row[name] = round(float(np.median(stand)), 1)
        row[name + "_seen"] = round(float((stand >= VISIBLE).mean()), 3)
    return row


def apart(page: Image.Image, labels: np.ndarray, count: int) -> float | None:
    """The median over chains that touch of the difference of their median
    L*, at full size."""
    grey = lightness(np.asarray(page, dtype=np.float64) / 255)
    medians = {
        k: float(np.median(grey[labels == k]))
        for k in range(count)
        if (labels == k).sum() > 200
    }
    touching = set()
    right = labels[:, 1:] != labels[:, :-1]
    down = labels[1:, :] != labels[:-1, :]
    for a, b in (
        (labels[:, 1:][right], labels[:, :-1][right]),
        (labels[1:, :][down], labels[:-1, :][down]),
    ):
        for x, y in zip(a.tolist(), b.tolist()):
            if x >= 0 and y >= 0:
                touching.add((min(x, y), max(x, y)))
    pairs = [
        abs(medians[x] - medians[y])
        for x, y in touching
        if x in medians and y in medians
    ]
    return round(float(np.median(pairs)), 1) if pairs else None


def measure(folder: Path) -> dict:
    """Every picture of `folder`: `shrunk`, the full picture shrunk to each
    width; `drawn`, the picture the tool drew at that width (name@width.png);
    and `apart`."""
    view = json.loads(next(folder.glob("*camera.json")).read_text())
    count = len(view["chains"])
    maps = {
        p.name.removesuffix("-id.png"): labels_of(p, count)
        for p in folder.glob("*-id.png")
    }
    tools = sorted(maps, key=len, reverse=True)
    entry: dict = {}
    for picture in sorted(folder.glob("*.png")):
        if picture.name.endswith("-id.png"):
            continue
        name, _, drawn_at = picture.stem.partition("@")
        tool = next((t for t in tools if name.startswith(t)), None)
        if tool is None:
            continue
        page = on_white(picture)
        row = entry.setdefault(name, {"shrunk": {}, "drawn": {}})
        if drawn_at:
            row["drawn"][int(drawn_at)] = edge_row(page, maps[tool], int(drawn_at))
            continue
        for width in WIDTHS:
            row["shrunk"][width] = edge_row(page, maps[tool], width)
        row["drawn"][page.width] = row["shrunk"][page.width]
        row["apart"] = apart(page, maps[tool], count)
    return entry


def main() -> None:
    results = {folder.name: measure(folder) for folder in map(Path, sys.argv[1:])}
    json.dump(results, sys.stdout, indent=1)


if __name__ == "__main__":
    main()
