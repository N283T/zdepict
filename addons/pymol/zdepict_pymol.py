"""PyMOL add-on: draw the current view in one of zdepict's looks.

Load it with ``run /path/to/zdepict_pymol.py`` (or install it with the
Plugin Manager) and it adds the command ``zdepict``:

    zdepict look=hatch
    zdepict look=comic, width=1600, save=~/Desktop/hb.png
    zdepict look=sketch, colors=0, options=--outline 3

The command writes the objects shown, as they are now (moved objects,
hidden residues left out), to temporary mmCIF files, gives zdepict the
camera of the viewport, carries over the colours where it can, runs zdepict
and opens the picture. ``save`` keeps it in a file instead.

zdepict is found on PATH, or set with ``executable=/path/to/zdepict`` (kept
for the session) or the ZDEPICT environment variable.
"""

import math
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile

from pymol import cmd

_executable = None

# Representations that draw atoms or bonds; cartoon and ribbon draw the
# chain.
_ATOM_REPS = "rep sticks or rep lines or rep spheres or rep nb_spheres or rep nonbonded or rep dots"
_CHAIN_REPS = "((rep cartoon or rep ribbon) and polymer)"
_BACKBONE = ("N", "CA", "C", "O")


def _find_executable(given):
    global _executable
    if given:
        path = shutil.which(os.path.expanduser(given))
        if path is None:
            raise cmd.QuietException(f"zdepict is not at {given}")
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
    print(
        "zdepict was not found on PATH: install it, or give its place with "
        "'zdepict executable=/path/to/zdepict'"
    )
    raise cmd.QuietException


def camera_numbers(height):
    """The 13 numbers of zdepict's --camera for the viewport's view.

    get_view gives a rotation from model space to camera space (column
    major), the origin of rotation in camera space and in model space. The
    centre is the point on the line of sight at the depth of the origin of
    rotation, and the scale is the one at that depth: PyMOL's field of view
    is up the height of the viewport, and an orthoscopic view keeps the
    same size there.
    """
    view = cmd.get_view()
    rows = [(view[i], view[3 + i], view[6 + i]) for i in range(3)]
    camera = view[9:12]
    origin = view[12:15]
    depth = -camera[2]
    if depth <= 0:
        print("zdepict: the origin of rotation is behind the camera")
        raise cmd.QuietException
    # The point at the middle of the viewport, at the depth of the origin:
    # camera space (0, 0, camera z), back in model space.
    shift = (-camera[0], -camera[1], 0.0)
    center = [
        origin[k] + sum(rows[i][k] * shift[i] for i in range(3)) for k in range(3)
    ]
    fov = float(cmd.get("field_of_view"))
    up = 2 * depth * math.tan(math.radians(fov) / 2)
    scale = height / up
    numbers = [*rows[0], *rows[1], *rows[2], *center, scale]
    return ",".join(f"{float(n):.6g}" for n in numbers)


def _hex(index):
    r, g, b = (round(255 * c) for c in cmd.get_color_tuple(index))
    return f"#{r:02x}{g:02x}{b:02x}"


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
    """What one object shows: the residues to write, and how."""

    def __init__(self, name):
        self.name = name
        self.selection = f"byres (%{name} and ({_CHAIN_REPS} or {_ATOM_REPS}))"
        # (chain, number) -> colour of the chain there, for residues drawn
        # as cartoon.
        self.ribbon = {}
        # (chain, number) -> [(atom name, element, colour)] of the atoms on
        # show.
        self.atoms = {}
        self.waters = cmd.count_atoms(f"%{name} and resn HOH and ({_ATOM_REPS})") > 0
        cmd.iterate(
            f"%{name} and ({_CHAIN_REPS}) and (name CA or (polymer.nucleic and name P))",
            "ribbon[(chain, resv)] = color if s.cartoon_color in (None, -1) else s.cartoon_color",
            space={"ribbon": self.ribbon},
        )
        cmd.iterate(
            f"%{name} and ({_ATOM_REPS})",
            "atoms.setdefault((chain, resv), []).append((name, elem, color))",
            space={"atoms": self.atoms},
        )
        # Residues PyMOL does not count as polymer, such as ligands, by
        # (chain, number, name).
        self.others = set()
        cmd.iterate(
            f"%{name} and not polymer",
            "others.add((chain, resv, resn))",
            space={"others": self.others},
        )
        # (chain, number) -> PyMOL's secondary structure, H or S.
        self.ss = {}
        cmd.iterate(
            f"%{name} and polymer and name CA and ss H+S",
            "found[(chain, resv)] = ss",
            space={"found": self.ss},
        )

    def any(self):
        return bool(self.ribbon or self.atoms)


_TOKEN = re.compile(r"'[^']*'|\"[^\"]*\"|\S+")


def _fixed_cif(text, shown):
    """PyMOL's mmCIF made fit for zdepict.

    PyMOL writes a label_seq_id for every residue, ligands included, and
    zdepict takes a residue with one as part of a polymer chain: it then
    draws no ligand. Those of residues PyMOL does not count as polymer are
    written as '.', and an auth_seq_id keeps their number. PyMOL writes no
    helices and strands either, so its own
    are added (struct_conf and struct_sheet_range), and zdepict draws the
    ones PyMOL does.
    """
    lines = text.splitlines()
    out = []
    names = []
    in_atoms = False
    # (chain, number) -> label_asym_id of polymer residues.
    asyms = {}
    add_auth = None
    i = 0
    while i < len(lines):
        line = lines[i]
        if line.startswith("_atom_site."):
            names.append(line.split()[0][len("_atom_site.") :])
            in_atoms = True
            out.append(line)
            i += 1
            continue
        if (
            in_atoms
            and names
            and not line.startswith(("_", "#", "loop_"))
            and line.strip()
        ):
            tokens = _TOKEN.findall(line)
            if len(tokens) == len(names):
                row = dict(zip(names, tokens))
                chain = row.get("auth_asym_id", "")
                seq = row.get("label_seq_id", ".")
                if add_auth is None:
                    # The number a selection names a residue by, kept for
                    # the ligands too.
                    add_auth = "auth_seq_id" not in names
                    if add_auth:
                        out.append("_atom_site.auth_seq_id")
                if add_auth:
                    tokens.append(seq)
                if seq.lstrip("-").isdigit():
                    key = (chain, int(seq), row.get("label_comp_id", ""))
                    if key in shown.others:
                        tokens[names.index("label_seq_id")] = "."
                    else:
                        asyms[(chain, int(seq))] = row.get("label_asym_id", chain)
                line = " ".join(tokens)
            out.append(line)
            i += 1
            continue
        if in_atoms and (
            line.startswith(("#", "loop_", "data_"))
            or (line.startswith("_") and not line.startswith("_atom_site."))
        ):
            in_atoms = False
        out.append(line)
        i += 1

    helices, strands = [], []
    for (chain, number), kind in sorted(shown.ss.items()):
        asym = asyms.get((chain, number))
        if asym is None:
            continue
        runs = helices if kind == "H" else strands
        last = runs[-1] if runs else None
        if last and last[0] == asym and last[2] == number - 1 and last[3] == kind:
            last[2] = number
        else:
            runs.append([asym, number, number, kind])
    if helices:
        out += ["#", "loop_"]
        out += [
            f"_struct_conf.{n}"
            for n in (
                "conf_type_id",
                "id",
                "beg_label_asym_id",
                "beg_label_seq_id",
                "end_label_asym_id",
                "end_label_seq_id",
            )
        ]
        for k, (asym, first, last, _) in enumerate(helices, start=1):
            out.append(f"HELX_P HELX_P{k} {asym} {first} {asym} {last}")
    if strands:
        out += ["#", "loop_"]
        out += [
            f"_struct_sheet_range.{n}"
            for n in (
                "sheet_id",
                "id",
                "beg_label_asym_id",
                "beg_label_seq_id",
                "end_label_asym_id",
                "end_label_seq_id",
            )
        ]
        for k, (asym, first, last, _) in enumerate(strands, start=1):
            out.append(f"S{k} 1 {asym} {first} {asym} {last}")
    out.append("#")
    return "\n".join(out) + "\n"


def _color_options(shown, model, several, sticks):
    """--chain-color and --paint for one object, #model, and the residues
    whose side chains are on show added to `sticks`."""
    suffix = f"#{model}" if several else ""
    prefix = f"#{model}" if several else ""
    out = []
    chains = dict.fromkeys(c for c, _ in [*shown.ribbon, *shown.atoms])
    for chain in chains:
        ribbon = sorted(
            (n, _hex(c)) for (ch, n), c in shown.ribbon.items() if ch == chain
        )
        if ribbon:
            colors = {h for _, h in ribbon}
            if len(colors) == 1:
                out += ["--chain-color", f"{chain}{suffix}={ribbon[0][1]}"]
            else:
                runs = []
                for number, hex_ in ribbon:
                    if runs and runs[-1][2] == hex_ and runs[-1][1] == number - 1:
                        runs[-1][1] = number
                    else:
                        runs.append([number, number, hex_])
                by_color = {}
                for first, last, hex_ in runs:
                    span = str(first) if first == last else f"{first}-{last}"
                    by_color.setdefault(hex_, []).append(span)
                for hex_, spans in by_color.items():
                    out += ["--paint", f"{prefix}/{chain}:{','.join(spans)}={hex_}"]
        carbon_colors = {}
        side_chains = []
        for (ch, number), atoms in sorted(shown.atoms.items()):
            if ch != chain:
                continue
            if (chain, number) in shown.ribbon:
                if not any(name not in _BACKBONE for name, _, _ in atoms):
                    continue
                side_chains.append(number)
            carbons = {_hex(c) for _, elem, c in atoms if elem == "C"}
            if len(carbons) == 1:
                carbon_colors.setdefault(carbons.pop(), []).append(number)
        if side_chains:
            sticks.append(f"{prefix}/{chain}:{_number_list(side_chains)}")
        for hex_, numbers in carbon_colors.items():
            out += [
                "--paint",
                f"{prefix}/{chain}:{_number_list(numbers)} & element C={hex_}",
            ]
    return out


def _open_file(path):
    if sys.platform == "darwin":
        subprocess.Popen(["open", path])
    elif sys.platform.startswith("win"):
        os.startfile(path)  # type: ignore[attr-defined]
    else:
        subprocess.Popen(["xdg-open", path])


def zdepict(
    look="",
    style="",
    width=0,
    height=0,
    save="",
    options="",
    colors=1,
    show=1,
    executable="",
    quiet=0,
):
    """
    DESCRIPTION

        Draw the current view in one of zdepict's looks.

    USAGE

        zdepict [look [, style [, width [, height [, save [, options
                [, colors [, show [, executable ]]]]]]]]]

    ARGUMENTS

        look = string: zdepict's look, such as hatch, comic or sketch
        style = string: zdepict's style, such as cartoon or surface
        width, height = int: picture size (default: the viewport's)
        save = string: write the picture to this PNG file
        options = string: more zdepict options, such as "--outline 3"
        colors = 0/1: carry over PyMOL's colours (default: 1)
        show = 0/1: open the picture once drawn (default: 1, 0 with save)
        executable = string: path to zdepict, kept for the session

    EXAMPLES

        zdepict look=hatch
        zdepict look=comic, width=1600, save=~/Desktop/hb.png
    """
    width, height = int(width), int(height)
    colors, show, quiet = int(colors), int(show), int(quiet)
    exe = _find_executable(executable)

    names = [
        n
        for n in cmd.get_names("public_objects", enabled_only=1)
        if cmd.get_type(n) == "object:molecule"
    ]
    shown_all = [s for s in (_Shown(n) for n in names) if s.any()]
    if not shown_all:
        print("zdepict: no molecule is shown")
        raise cmd.QuietException

    view_w, view_h = cmd.get_viewport()
    if not width and not height:
        width, height = view_w, view_h
    elif not height:
        height = max(1, round(width * view_h / view_w))
    elif not width:
        width = max(1, round(height * view_w / view_h))

    folder = tempfile.mkdtemp(prefix="zdepict-pymol-")
    try:
        paths = []
        for i, shown in enumerate(shown_all):
            path = os.path.join(folder, f"model{i + 1}.cif")
            with open(path, "w") as f:
                f.write(
                    _fixed_cif(cmd.get_str("cif", shown.selection, state=-1), shown)
                )
            paths.append(path)
        out_path = (
            os.path.expanduser(save)
            if save
            else os.path.join(tempfile.gettempdir(), "zdepict-pymol.png")
        )

        args = [exe, paths[0]]
        for path in paths[1:]:
            args += ["--with", path]
        args += ["-o", out_path, "--format", "png"]
        args += ["--width", str(width), "--height", str(height)]
        # The scale is up the height when the picture keeps the viewport's
        # shape; otherwise it follows the width, as the viewport's does.
        args += ["--camera", camera_numbers(width * view_h / view_w)]
        args += ["--chain-ids", "auth"]
        if any(s.waters for s in shown_all):
            args += ["--waters"]
        if style:
            args += ["--style", style]
        elif not any(s.ribbon for s in shown_all):
            args += ["--style", "sticks"]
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

        if not quiet:
            print("zdepict " + " ".join(shlex.quote(a) for a in args[1:]))
        done = subprocess.run(args, check=False, capture_output=True, text=True)
        if done.stderr.strip():
            print(done.stderr.strip())
        if done.returncode != 0:
            print(f"zdepict failed (exit {done.returncode})")
            raise cmd.QuietException
    finally:
        shutil.rmtree(folder, ignore_errors=True)
    if save:
        print(f"zdepict picture saved to {out_path}")
    elif show:
        _open_file(out_path)
    return out_path


cmd.extend("zdepict", zdepict)
cmd.auto_arg[0]["zdepict"] = [
    lambda: cmd.Shortcut(
        [
            "look=auto",
            "look=toon",
            "look=flat",
            "look=soft",
            "look=sketch",
            "look=comic",
            "look=hatch",
            "look=blueprint",
            "look=chalk",
            "look=neon",
            "look=sticker",
            "look=silhouette",
            "look=cutout",
            "look=line",
            "look=contour",
            "look=papercut",
            "look=stained",
            "look=engraving",
            "look=origami",
            "look=wagara",
            "look=metal",
            "look=glaze",
            "look=lantern",
            "look=velvet",
            "look=gingerbread",
            "look=knit",
            "look=pixel",
            "look=cyber",
        ]
    ),
    "look",
    ", ",
]


def __init_plugin__(app=None):
    """Lets the Plugin Manager install this file; the command is added on
    import."""
