"""ChimeraX add-on: draw the current view in one of zdepict's looks.

Open this file in ChimeraX (``open /path/to/zdepict_chimerax.py``) and it
registers the command ``zdepict``:

    zdepict look hatch
    zdepict look comic width 1600 save ~/Desktop/hb.png
    zdepict look sketch colors false options "--outline 3"

The command writes the structures shown, as they are now (moved models,
hidden residues left out), to a temporary mmCIF file, gives zdepict the
camera of the main window, carries over the colours where it can, runs
zdepict and shows the picture in the log. ``save`` also keeps it in a file.

zdepict is found on PATH, or set with ``executable /path/to/zdepict`` (kept
for the session) or the ZDEPICT environment variable.
"""

import base64
import math
import os
import shlex
import shutil
import subprocess
import tempfile

import numpy as np
from chimerax.atomic import AtomicStructure, Residue
from chimerax.core.commands import (
    BoolArg,
    CmdDesc,
    IntArg,
    SaveFileNameArg,
    StringArg,
    register,
)
from chimerax.core.errors import UserError

_executable = None


def _find_executable(given):
    global _executable
    if given:
        path = shutil.which(os.path.expanduser(given))
        if path is None:
            raise UserError(f"zdepict is not at {given}")
        _executable = path
        return path
    for candidate in (_executable, os.environ.get("ZDEPICT"), "zdepict"):
        if candidate:
            path = shutil.which(os.path.expanduser(candidate))
            if path:
                return path
    for folder in ("~/.local/bin", "/usr/local/bin", "/opt/homebrew/bin"):
        path = shutil.which(os.path.join(os.path.expanduser(folder), "zdepict"))
        if path:
            return path
    raise UserError(
        "zdepict was not found on PATH: install it, or give its place with "
        "'zdepict executable /path/to/zdepict'"
    )


def camera_numbers(view, width):
    """The 13 numbers of zdepict's --camera for the main window's view.

    Rows of the rotation are the camera's x, y and z axes in scene
    coordinates. The centre is the point on the line of sight at the depth
    of the centre of rotation, and the scale is the one at that depth: a
    perspective camera has no single scale, and zdepict draws without
    perspective.
    """
    camera = view.camera
    place = camera.position
    axes = place.axes()
    origin = place.origin()
    look = -axes[2]
    depth = float(np.dot(view.center_of_rotation - origin, look))
    if camera.name == "orthographic":
        across = camera.field_width
    else:
        if depth <= 0:
            raise UserError("the centre of rotation is behind the camera")
        # ChimeraX's field of view is across the width of the window.
        across = 2 * depth * math.tan(math.radians(camera.field_of_view) / 2)
    center = origin + depth * look
    scale = width / across
    numbers = [*axes[0], *axes[1], *axes[2], *center, scale]
    return ",".join(f"{float(n):.6g}" for n in numbers)


def _hex(rgba):
    r, g, b = (int(c) for c in rgba[:3])
    return f"#{r:02x}{g:02x}{b:02x}"


def _runs(residues, colors):
    """Runs of consecutive residues of one colour: (first, last, hex)."""
    runs = []
    for residue, color in zip(residues, colors):
        hex_ = _hex(color)
        number = residue.number
        if runs and runs[-1][2] == hex_ and runs[-1][1] == number - 1:
            runs[-1][1] = number
        else:
            runs.append([number, number, hex_])
    return runs


def _number_list(numbers):
    """'5,7-9' for [5, 7, 8, 9]."""
    parts = []
    numbers = sorted(set(numbers))
    i = 0
    while i < len(numbers):
        j = i
        while j + 1 < len(numbers) and numbers[j + 1] == numbers[j] + 1:
            j += 1
        parts.append(str(numbers[i]) if i == j else f"{numbers[i]}-{numbers[j]}")
        i = j + 1
    return ",".join(parts)


class _Shown:
    """What one structure shows: the residues to write, and how."""

    def __init__(self, structure):
        residues = structure.residues
        # The cartoon command sets ribbon_display on every residue it is
        # given, water and ligands too, though only polymer residues draw
        # a ribbon: count it only for those.
        ribbon = residues.ribbon_displays & (residues.polymer_types != Residue.PT_NONE)
        atoms = residues.atoms
        visible = atoms.visibles
        # Whether each residue has an atom on show.
        has_atom = np.zeros(len(residues), bool)
        index = residues.indices(atoms.residues)
        np.logical_or.at(has_atom, index, visible)
        keep = ribbon | has_atom
        self.structure = structure
        self.residues = residues[keep]
        self.ribbon = ribbon[keep]
        self.atoms_shown = has_atom[keep]


def _color_options(shown, model, several, sticks):
    """--chain-color and --paint for one structure, #model, and the
    residues whose side chains are on show added to `sticks`."""
    suffix = f"#{model}" if several else ""
    prefix = f"#{model}" if several else ""
    out = []
    residues = shown.residues
    chain_ids = residues.chain_ids
    for chain in dict.fromkeys(chain_ids):
        in_chain = chain_ids == chain
        polymer = in_chain & shown.ribbon
        if polymer.any():
            runs = _runs(residues[polymer], residues[polymer].ribbon_colors)
            if len({r[2] for r in runs}) == 1:
                out += ["--chain-color", f"{chain}{suffix}={runs[0][2]}"]
            else:
                by_color = {}
                for first, last, hex_ in runs:
                    span = str(first) if first == last else f"{first}-{last}"
                    by_color.setdefault(hex_, []).append(span)
                for hex_, spans in by_color.items():
                    out += ["--paint", f"{prefix}/{chain}:{','.join(spans)}={hex_}"]
        # Side chains shown on a ribbon, and residues shown as atoms alone:
        # their carbon atoms take the colour ChimeraX gives them.
        on_show = in_chain & shown.atoms_shown
        carbon_colors = {}
        side_chains = []
        for residue, on_ribbon in zip(residues[on_show], shown.ribbon[on_show]):
            visible = [a for a in residue.atoms if a.visible]
            if on_ribbon:
                if not any(a.name not in ("N", "CA", "C", "O") for a in visible):
                    continue
                side_chains.append(residue.number)
            carbons = [a for a in visible if a.element.name == "C"]
            if carbons:
                hex_ = _hex(carbons[0].color)
                if all(_hex(a.color) == hex_ for a in carbons):
                    carbon_colors.setdefault(hex_, []).append(residue.number)
        if side_chains:
            sticks.append(f"{prefix}/{chain}:{_number_list(side_chains)}")
        for hex_, numbers in carbon_colors.items():
            out += [
                "--paint",
                f"{prefix}/{chain}:{_number_list(numbers)} & element C={hex_}",
            ]
    return out


def _style_options(shown_all):
    any_ribbon = any(s.ribbon.any() for s in shown_all)
    if not any_ribbon:
        return ["--style", "sticks"]
    return []


def _write_structure(session, structure, shown, path):
    from chimerax.mmcif.mmcif_write import write_mmcif

    atoms = structure.atoms
    was = atoms.selected.copy()
    try:
        atoms.selected = False
        shown.residues.atoms.selected = True
        write_mmcif(session, path, models=[structure], selected_only=True)
    finally:
        atoms.selected = was


def zdepict(
    session,
    look=None,
    style=None,
    width=None,
    height=None,
    save=None,
    options=None,
    colors=True,
    show=True,
    executable=None,
):
    exe = _find_executable(executable)
    structures = [m for m in session.models.list(type=AtomicStructure) if m.visible]
    if not structures:
        raise UserError("no structure is shown")
    shown_all = [_Shown(s) for s in structures]
    shown_all = [s for s in shown_all if len(s.residues) > 0]
    if not shown_all:
        raise UserError("nothing of the structures is shown")

    view = session.main_view
    window_w, window_h = view.window_size
    if width is None and height is None:
        width, height = window_w, window_h
    elif height is None:
        height = max(1, round(width * window_h / window_w))
    elif width is None:
        width = max(1, round(height * window_w / window_h))
    else:
        # The window's width is what the camera's field spans; a picture
        # of another shape keeps the scale and cuts or widens the height.
        pass

    folder = tempfile.mkdtemp(prefix="zdepict-chimerax-")
    paths = []
    for i, shown in enumerate(shown_all):
        path = os.path.join(folder, f"model{i + 1}.cif")
        _write_structure(session, shown.structure, shown, path)
        paths.append(path)
    out_path = os.path.expanduser(save) if save else os.path.join(folder, "picture.png")

    args = [exe, paths[0]]
    for path in paths[1:]:
        args += ["--with", path]
    args += ["-o", out_path, "--format", "png"]
    args += ["--width", str(width), "--height", str(height)]
    args += ["--camera", camera_numbers(view, width)]
    args += ["--chain-ids", "auth"]
    if any((s.residues.names == "HOH").any() for s in shown_all):
        args += ["--waters"]
    if style:
        args += ["--style", style]
    else:
        args += _style_options(shown_all)
    sticks = []
    for model, shown in enumerate(shown_all, start=1):
        painted = _color_options(shown, model, len(shown_all) > 1, sticks)
        if colors:
            args += painted
    if sticks:
        args += ["--sticks", " | ".join(sticks)]
    if look:
        args += ["--look", look]
    if options:
        args += shlex.split(options)

    session.logger.info("zdepict " + " ".join(shlex.quote(a) for a in args[1:]))
    done = subprocess.run(args, check=False, capture_output=True, text=True)
    if done.stderr.strip():
        session.logger.warning(done.stderr.strip())
    if done.returncode != 0:
        raise UserError(f"zdepict failed (exit {done.returncode})")
    if show:
        with open(out_path, "rb") as f:
            data = base64.b64encode(f.read()).decode("ascii")
        shown_width = min(width, 600)
        session.logger.info(
            f'<img src="data:image/png;base64,{data}" width="{shown_width}">',
            is_html=True,
        )
    shutil.rmtree(folder, ignore_errors=True)
    if save:
        session.logger.info(f"zdepict picture saved to {out_path}")
    return out_path


zdepict_desc = CmdDesc(
    keyword=[
        ("look", StringArg),
        ("style", StringArg),
        ("width", IntArg),
        ("height", IntArg),
        ("save", SaveFileNameArg),
        ("options", StringArg),
        ("colors", BoolArg),
        ("show", BoolArg),
        ("executable", StringArg),
    ],
    synopsis="draw the current view in one of zdepict's looks",
)

register("zdepict", zdepict_desc, zdepict, logger=session.logger)  # noqa: F821
