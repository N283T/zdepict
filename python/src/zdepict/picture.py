"""What `render` returns: a picture, a movie or a viewer page, with the
methods Jupyter and marimo show it by."""

from __future__ import annotations

import base64
import html
import os
import struct
from pathlib import Path

_PNG = b"\x89PNG\r\n\x1a\n"


def kind_of(data: bytes) -> str:
    """What `data` is, by its first bytes: png, gif, svg, html or text."""
    if data.startswith(_PNG):
        return "png"
    if data.startswith((b"GIF87a", b"GIF89a")):
        return "gif"
    head = data[:256].lstrip().lower()
    if head.startswith(b"<svg") or (head.startswith(b"<?xml") and b"<svg" in data[:1024]):
        return "svg"
    if head.startswith((b"<!doctype html", b"<html")):
        return "html"
    return "text"


class Picture:
    """A picture zdepict drew: `data` holds the file's bytes.

    `format` is what they are: png (an APNG movie too), svg, gif, html
    (the viewer) or text (the ascii look). `messages` are the warnings zdepict gave while drawing.
    """

    def __init__(self, data: bytes, messages: str = "") -> None:
        self.data = data
        self.messages = messages
        self.format = kind_of(data)

    def __repr__(self) -> str:
        if self.format == "text":
            return self.data.decode("utf-8", "replace")  # the ascii look
        size = f" {self.width} x {self.height}" if self.format == "png" else ""
        return f"<zdepict.Picture {self.format}{size}, {len(self.data)} bytes>"

    @property
    def width(self) -> int | None:
        """The width of a PNG in pixels; None for another format."""
        return self._size()[0]

    @property
    def height(self) -> int | None:
        """The height of a PNG in pixels; None for another format."""
        return self._size()[1]

    def _size(self) -> tuple[int, int] | tuple[None, None]:
        if self.format != "png" or len(self.data) < 24:
            return None, None
        width, height = struct.unpack(">II", self.data[16:24])
        return width, height

    @property
    def text(self) -> str:
        """The bytes as text: of an SVG or a viewer page."""
        return self.data.decode("utf-8")

    def save(self, path: str | os.PathLike[str]) -> Path:
        """Writes the file to `path` and returns it."""
        target = Path(path)
        target.write_bytes(self.data)
        return target

    def iframe(self, width: str = "100%", height: int = 600) -> str:
        """The viewer page in an iframe, for a notebook's output."""
        if self.format != "html":
            raise ValueError(f"a {self.format} picture is not a viewer page")
        page = html.escape(self.text, quote=True)
        return (
            f'<iframe srcdoc="{page}" style="width: {width}; height: {height}px; border: 0" '
            'allow="clipboard-write" loading="lazy"></iframe>'
        )

    def data_url(self) -> str:
        """The picture as a `data:` URL."""
        mime = {"png": "image/png", "gif": "image/gif", "svg": "image/svg+xml"}.get(
            self.format, "text/html"
        )
        return f"data:{mime};base64,{base64.b64encode(self.data).decode()}"

    # Jupyter (IPython) shows the first of these that gives something.

    def _repr_png_(self) -> bytes | None:
        return self.data if self.format == "png" else None

    def _repr_svg_(self) -> str | None:
        return self.text if self.format == "svg" else None

    def _repr_html_(self) -> str | None:
        if self.format == "html":
            return self.iframe()
        if self.format == "gif":
            return f'<img src="{self.data_url()}">'
        return None

    # marimo asks this first.

    def _mime_(self) -> tuple[str, str]:
        if self.format == "png":
            return "image/png", self.data_url()
        if self.format == "svg":
            return "image/svg+xml", self.text
        if self.format in ("html", "gif"):
            return "text/html", self._repr_html_() or ""
        return "text/plain", self.data.decode("utf-8", "replace")
