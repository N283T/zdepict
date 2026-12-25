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

``zdepict panel`` opens a window with the same choices: pick a look, press
Draw, and the picture shows in the panel, to save or copy.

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
from chimerax.core.tools import ToolInstance, get_singleton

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


def render(
    session,
    out_path,
    look=None,
    style=None,
    width=None,
    height=None,
    options=None,
    colors=True,
    executable=None,
):
    """Draw the structures shown into the PNG `out_path` with zdepict.

    The command and the panel both draw through this. Returns the width
    and height of the picture.
    """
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
    try:
        paths = []
        for i, shown in enumerate(shown_all):
            path = os.path.join(folder, f"model{i + 1}.cif")
            _write_structure(session, shown.structure, shown, path)
            paths.append(path)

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
    finally:
        shutil.rmtree(folder, ignore_errors=True)
    if done.stderr.strip():
        session.logger.warning(done.stderr.strip())
    if done.returncode != 0:
        raise UserError(f"zdepict failed (exit {done.returncode})")
    return width, height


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
    if save:
        out_path = os.path.expanduser(save)
    else:
        handle, out_path = tempfile.mkstemp(prefix="zdepict-", suffix=".png")
        os.close(handle)
    try:
        width, _ = render(
            session,
            out_path,
            look=look,
            style=style,
            width=width,
            height=height,
            options=options,
            colors=colors,
            executable=executable,
        )
        if show:
            with open(out_path, "rb") as f:
                data = base64.b64encode(f.read()).decode("ascii")
            shown_width = min(width, 600)
            session.logger.info(
                f'<img src="data:image/png;base64,{data}" width="{shown_width}">',
                is_html=True,
            )
    finally:
        if not save and os.path.exists(out_path):
            os.remove(out_path)
    if save:
        session.logger.info(f"zdepict picture saved to {out_path}")
    return out_path


LOOKS = (
    "auto",
    "toon",
    "flat",
    "soft",
    "sketch",
    "comic",
    "hatch",
    "blueprint",
    "chalk",
    "neon",
    "cyber",
    "sticker",
    "silhouette",
    "cutout",
    "line",
    "contour",
    "papercut",
    "stained",
    "engraving",
    "origami",
    "wagara",
    "metal",
    "glaze",
    "lantern",
    "velvet",
    "gingerbread",
    "knit",
    "pixel",
    "ascii",
)

STYLES = (
    "cartoon",
    "backbone",
    "putty",
    "sticks",
    "balls",
    "atoms",
    "residues",
    "surface",
)

_AS_SHOWN = "as shown"


class ZdepictPanel(ToolInstance):
    """A window to pick a look, draw the view and keep the picture."""

    SESSION_ENDURING = True
    SESSION_SAVE = False

    def __init__(self, session, tool_name="zdepict"):
        super().__init__(session, tool_name)
        from chimerax.ui import MainToolWindow
        from Qt.QtCore import Qt
        from Qt.QtWidgets import (
            QCheckBox,
            QComboBox,
            QFormLayout,
            QHBoxLayout,
            QLabel,
            QLineEdit,
            QPushButton,
            QSizePolicy,
            QSpinBox,
            QVBoxLayout,
        )

        self.picture = None  # PNG bytes of the last picture
        self.tool_window = MainToolWindow(self)
        area = self.tool_window.ui_area
        layout = QVBoxLayout(area)
        layout.setContentsMargins(6, 6, 6, 6)

        form = QFormLayout()
        form.setFieldGrowthPolicy(QFormLayout.FieldGrowthPolicy.AllNonFixedFieldsGrow)
        self.look = QComboBox()
        self.look.addItems(LOOKS)
        self.look.setCurrentText("hatch")
        form.addRow("Look", self.look)
        self.style = QComboBox()
        self.style.addItems((_AS_SHOWN, *STYLES))
        form.addRow("Style", self.style)
        self.width = QSpinBox()
        self.width.setRange(0, 10000)
        self.width.setSingleStep(100)
        self.width.setSpecialValueText("window")
        self.width.setSuffix(" px")
        form.addRow("Width", self.width)
        self.colors = QCheckBox("Carry over ChimeraX's colours")
        self.colors.setChecked(True)
        form.addRow("", self.colors)
        self.options = QLineEdit()
        self.options.setPlaceholderText("other zdepict options, e.g. --outline 3")
        self.options.returnPressed.connect(self.draw)
        form.addRow("Options", self.options)
        self.executable = QLineEdit()
        self.executable.setPlaceholderText("found on PATH")
        form.addRow("zdepict", self.executable)
        layout.addLayout(form)

        buttons = QHBoxLayout()
        draw = QPushButton("Draw")
        draw.setDefault(True)
        draw.clicked.connect(self.draw)
        buttons.addWidget(draw)
        self.save_button = QPushButton("Save\N{HORIZONTAL ELLIPSIS}")
        self.save_button.clicked.connect(self.save)
        buttons.addWidget(self.save_button)
        self.copy_button = QPushButton("Copy")
        self.copy_button.clicked.connect(self.copy)
        buttons.addWidget(self.copy_button)
        layout.addLayout(buttons)

        self.preview = _preview_class()()
        self.preview.setAlignment(Qt.AlignmentFlag.AlignCenter)
        self.preview.setSizePolicy(
            QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Ignored
        )
        self.preview.setMinimumSize(200, 150)
        self.preview.setText("Press Draw to draw the view.")
        layout.addWidget(self.preview, stretch=1)
        self.status = QLabel()
        self.status.setWordWrap(True)
        layout.addWidget(self.status)
        self._enable()

        self.tool_window.manage(placement=None)

    def _enable(self):
        has = self.picture is not None
        self.save_button.setEnabled(has)
        self.copy_button.setEnabled(has)

    def draw(self):
        from Qt.QtCore import Qt
        from Qt.QtGui import QPixmap
        from Qt.QtWidgets import QApplication

        style = self.style.currentText()
        handle, path = tempfile.mkstemp(prefix="zdepict-", suffix=".png")
        os.close(handle)
        QApplication.setOverrideCursor(Qt.CursorShape.WaitCursor)
        self.status.setText("Drawing\N{HORIZONTAL ELLIPSIS}")
        QApplication.processEvents()
        try:
            width, height = render(
                self.session,
                path,
                look=self.look.currentText(),
                style=None if style == _AS_SHOWN else style,
                width=self.width.value() or None,
                options=self.options.text().strip() or None,
                colors=self.colors.isChecked(),
                executable=self.executable.text().strip() or None,
            )
            with open(path, "rb") as f:
                data = f.read()
        except UserError as e:
            self.status.setText(str(e))
            self.session.logger.error(str(e))
            return
        finally:
            QApplication.restoreOverrideCursor()
            os.remove(path)
        pixmap = QPixmap()
        if not pixmap.loadFromData(data, "PNG"):
            self.status.setText("zdepict wrote no PNG picture")
            return
        self.picture = data
        self.preview.set_pixmap(pixmap)
        self.status.setText(
            f"{width} \N{MULTIPLICATION SIGN} {height} px, {self.look.currentText()}"
        )
        self._enable()

    def save(self):
        from Qt.QtWidgets import QFileDialog

        if self.picture is None:
            return
        path, _ = QFileDialog.getSaveFileName(
            self.tool_window.ui_area,
            "Save zdepict picture",
            os.path.expanduser(f"~/zdepict-{self.look.currentText()}.png"),
            "PNG image (*.png)",
        )
        if not path:
            return
        with open(path, "wb") as f:
            f.write(self.picture)
        self.status.setText(f"Saved to {path}")
        self.session.logger.info(f"zdepict picture saved to {path}")

    def copy(self):
        from Qt.QtGui import QImage
        from Qt.QtWidgets import QApplication

        if self.picture is None:
            return
        QApplication.clipboard().setImage(QImage.fromData(self.picture, "PNG"))
        self.status.setText("Copied to the clipboard")


def _preview_class():
    from Qt.QtCore import Qt
    from Qt.QtWidgets import QLabel

    class Preview(QLabel):
        """A label that shows a picture scaled to fit, as it is resized."""

        def __init__(self):
            super().__init__()
            self._pixmap = None

        def set_pixmap(self, pixmap):
            self._pixmap = pixmap
            self._fit()

        def resizeEvent(self, event):
            super().resizeEvent(event)
            self._fit()

        def _fit(self):
            if self._pixmap is None:
                return
            ratio = self.devicePixelRatioF()
            scaled = self._pixmap.scaled(
                self.size() * ratio,
                Qt.AspectRatioMode.KeepAspectRatio,
                Qt.TransformationMode.SmoothTransformation,
            )
            scaled.setDevicePixelRatio(ratio)
            self.setPixmap(scaled)

    return Preview


def zdepict_panel(session):
    if not session.ui.is_gui:
        raise UserError("the zdepict panel needs ChimeraX's window")
    get_singleton(session, ZdepictPanel, "zdepict", display=True)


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
register(
    "zdepict panel",
    CmdDesc(synopsis="open the zdepict panel"),
    zdepict_panel,
    logger=session.logger,  # noqa: F821
)
