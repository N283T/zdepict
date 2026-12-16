"""Run inside ChimeraX: ChimeraX --nostatus --script "render_chimerax.py <cif> <out dir>"

Opens a structure as ChimeraX shows it by default, on white, with an
orthographic camera, and writes:

- chimerax.png: the picture, transparent background;
- chimerax-bychain.png: the same, coloured by chain;
- each of these drawn again at a smaller width, as chimerax@400.png;
- chimerax-id.png: each chain in a flat colour of its own (no lighting,
  no silhouettes), the map of what is where;
- camera.txt: zdepict's --camera for the same view, and the chain ids.
"""

import json
import sys
from pathlib import Path

from chimerax.core.commands import run

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
WIDTH, HEIGHT = 1600, 1200
SMALL = (400, 200)

cif, out = sys.argv[1], Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
session = session  # noqa: F821, PLW0127 (given by ChimeraX)
run(session, "windowsize 800 600")
run(session, f"open {cif}")
run(session, "set bgColor white")
run(session, "camera ortho")
run(session, "view")


def save(name):
    """The picture at full size, and drawn again at each smaller width."""
    for width in (WIDTH, *SMALL):
        tail = "" if width == WIDTH else f"@{width}"
        height = HEIGHT * width // WIDTH
        path = out / f"{name}{tail}.png"
        run(
            session,
            f"save {path} width {width} height {height} supersample 3 transparentBackground true",
        )


save("chimerax")
# Coloured by chain, as a figure of several chains usually is.
run(session, "color bychain")
save("chimerax-bychain")

# The camera, by the add-on's own function (the add-on is a script that
# needs `session`, so it is run here rather than imported).
addon = HERE.parents[1] / "addons" / "chimerax" / "zdepict_chimerax.py"
names = {"session": session, "__name__": "zdepict_chimerax"}
exec(compile(addon.read_text(), str(addon), "exec"), names)  # noqa: S102 (our own add-on)
camera = names["camera_numbers"](session.main_view, WIDTH)

structure = session.models.list()[0]
chains = sorted({str(c) for c in structure.residues.chain_ids})
(out / "camera.json").write_text(
    json.dumps({"camera": camera, "chains": chains, "width": WIDTH, "height": HEIGHT})
)

from palette import id_colors

run(session, "lighting flat")
run(session, "lighting ambientIntensity 1")
run(session, "graphics silhouettes false")
for chain, color in zip(chains, id_colors(len(chains))):
    run(session, f"color /{chain} {color}")
run(
    session,
    f"save {out / 'chimerax-id.png'} width {WIDTH} height {HEIGHT} supersample 1 transparentBackground true",
)
run(session, "exit")
