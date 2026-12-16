"""Run with PyMOL's Python: python render_pymol.py <cif> <out dir>

Opens a structure as PyMOL shows it by default, on white, orthoscopic,
oriented by `orient`, and writes, with the prefix pymol-:

- pymol.png: the picture, ray traced, transparent background;
- pymol-bychain.png: the same, coloured by chain (util.cbc);
- each of these drawn again at a smaller width, as pymol@400.png;
- pymol-id.png: each chain in a flat colour of its own, no lighting;
- pymol-camera.json: zdepict's --camera for the same view.
"""

import json
import sys
from pathlib import Path

from pymol import cmd

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from palette import id_colors

WIDTH, HEIGHT = 1600, 1200
SMALL = (400, 200)

cif, out = sys.argv[1], Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
cmd.load(cif, "m")
cmd.bg_color("white")
cmd.set("orthoscopic", 1)
cmd.set("ray_opaque_background", 0)
cmd.viewport(800, 600)
cmd.orient("m")


def save(name):
    """The picture at full size, and drawn again at each smaller width."""
    for width in (WIDTH, *SMALL):
        tail = "" if width == WIDTH else f"@{width}"
        path = out / f"{name}{tail}.png"
        cmd.png(str(path), width=width, height=HEIGHT * width // WIDTH, ray=1)


save("pymol")
cmd.util.cbc("m")
save("pymol-bychain")

addon = HERE.parents[1] / "addons" / "pymol" / "zdepict_pymol.py"
names = {"__name__": "zdepict_pymol"}
exec(compile(addon.read_text(), str(addon), "exec"), names)  # noqa: S102 (our own add-on)
camera = names["camera_numbers"](HEIGHT)
chains = sorted(set(cmd.get_chains("m")))
(out / "pymol-camera.json").write_text(
    json.dumps({"camera": camera, "chains": chains, "width": WIDTH, "height": HEIGHT})
)

for name, value in (
    ("ambient", 1),
    ("direct", 0),
    ("reflect", 0),
    ("specular", 0),
    ("ray_shadows", 0),
    ("antialias", 0),
    ("depth_cue", 0),
    ("ray_trace_fog", 0),
    ("light_count", 1),
    ("ray_trace_mode", 0),
):
    cmd.set(name, value)
for chain, color in zip(chains, id_colors(len(chains))):
    cmd.set_color(f"id_{chain}", [int(color[i : i + 2], 16) / 255 for i in (1, 3, 5)])
    cmd.color(f"id_{chain}", f"m and chain {chain}")
cmd.png(str(out / "pymol-id.png"), width=WIDTH, height=HEIGHT, ray=1)
