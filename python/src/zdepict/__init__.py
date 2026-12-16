"""zdepict: pictures of biomolecular structures and small molecules.

`render` draws a structure with the command line's options and returns a
`Picture`, which Jupyter and marimo show as it is: a PNG, an SVG, a movie,
or the viewer that turns with the mouse.

    import zdepict
    zdepict.render("1crn.cif", look="hatch", style="surface")
    zdepict.render("1crn.cif", "--paint", "/A:10-20=#d04a4a").save("1crn.png")
    zdepict.viewer("1crn.cif")
    zdepict.Viewer("1crn.cif")  # the viewer as a widget (needs anywidget)
"""

from __future__ import annotations

from typing import Any

from ._native import library_path
from ._native import version as _version
from ._render import ZdepictError, entry_list, help, render, run, viewer
from .picture import Picture

__all__ = [
    "Picture",
    "Viewer",
    "ZdepictError",
    "entry_list",
    "help",
    "library_path",
    "render",
    "run",
    "version",
    "viewer",
]


def version() -> str:
    """The version of zdepict that draws."""
    return _version()


def __getattr__(name: str) -> Any:
    # The widget needs anywidget, which nothing else does.
    if name == "Viewer":
        try:
            from .widget import Viewer
        except ImportError as error:
            raise ImportError(
                'zdepict.Viewer needs anywidget: pip install "zdepict[widget]"'
            ) from error
        return Viewer
    raise AttributeError(f"module 'zdepict' has no attribute {name!r}")
