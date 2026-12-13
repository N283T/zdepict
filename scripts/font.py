"""Writes src/font_data.zig, the outlines of the letters zdepict draws text
with in a PNG, from Noto Sans (SIL Open Font License 1.1).

    uv run --with fonttools scripts/font.py NotoSans-VariableFont_wdth,wght.ttf

The font is https://github.com/notofonts/latin-greek-cyrillic (version
2.013), set at weight 500 and full width. Only the letters a label is likely
to need are kept: printable ASCII, the Greek letters, and a few signs.
"""

import subprocess
import sys
from pathlib import Path

from fontTools.pens.basePen import BasePen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

TEXT = (
    "".join(chr(c) for c in range(0x20, 0x7F))
    + "Å°±×–—′″·…"
    + "".join(chr(c) for c in range(0x391, 0x3AA) if c != 0x3A2)
    + "".join(chr(c) for c in range(0x3B1, 0x3CA))
)

MOVE, LINE, QUAD, CLOSE = 0, 1, 2, 3


class Recorder(BasePen):
    """Collects an outline as moves, lines and single quadratic curves."""

    def __init__(self, glyph_set):
        super().__init__(glyph_set)
        self.ops = []

    def _moveTo(self, p):
        self.ops += [MOVE, round(p[0]), round(p[1])]

    def _lineTo(self, p):
        self.ops += [LINE, round(p[0]), round(p[1])]

    def _qCurveToOne(self, p1, p2):
        self.ops += [QUAD, round(p1[0]), round(p1[1]), round(p2[0]), round(p2[1])]

    def _curveToOne(self, p1, p2, p3):
        raise ValueError("the font has cubic curves")

    def _closePath(self):
        self.ops.append(CLOSE)


def main() -> None:
    font = instancer.instantiateVariableFont(
        TTFont(sys.argv[1]), {"wght": 500, "wdth": 100}
    )
    cmap = font.getBestCmap()
    glyph_set = font.getGlyphSet()
    metrics = font["hmtx"].metrics
    glyphs = []
    ops = []
    for code in sorted({ord(c) for c in TEXT}):
        name = cmap.get(code)
        if name is None:
            raise SystemExit(f"the font has no U+{code:04X}")
        pen = Recorder(glyph_set)
        glyph_set[name].draw(pen)
        glyphs.append((code, metrics[name][0], len(ops), len(pen.ops)))
        ops += pen.ops
    head = font["head"]
    os2 = font["OS/2"]
    out = [
        "//! The letters of Noto Sans Medium that text is drawn with in a PNG.",
        "//! Written by scripts/font.py; do not edit. Noto Sans is Copyright 2022",
        "//! The Noto Project Authors (https://github.com/notofonts/latin-greek-cyrillic),",
        "//! under the SIL Open Font License 1.1 (see THIRD_PARTY_NOTICES.md).",
        "",
        f"pub const units_per_em = {head.unitsPerEm};",
        f"pub const ascent = {os2.sTypoAscender};",
        f"pub const descent = {-os2.sTypoDescender};",
        f"pub const cap_height = {os2.sCapHeight};",
        "",
        "/// One letter: its code point, its advance, and its outline in `ops`.",
        "pub const Glyph = struct { code: u21, advance: u16, start: u32, len: u32 };",
        "",
        "/// By code point.",
        "pub const glyphs = [_]Glyph{",
    ]
    for code, advance, start, length in glyphs:
        out.append(
            f"    .{{ .code = 0x{code:04x}, .advance = {advance}, .start = {start}, .len = {length} }},"
        )
    out += [
        "};",
        "",
        "/// Outlines in font units, y up: 0 x y moves, 1 x y draws a line,",
        "/// 2 cx cy x y a quadratic curve, 3 closes the contour.",
        "pub const ops = [_]i16{",
    ]
    for i in range(0, len(ops), 20):
        out.append("    " + ", ".join(str(v) for v in ops[i : i + 20]) + ",")
    out += ["};", ""]
    path = Path(__file__).resolve().parent.parent.joinpath("src/font_data.zig")
    path.write_text("\n".join(out))
    # zig fmt lines the numbers up in columns.
    subprocess.run(["zig", "fmt", str(path)], check=True)


if __name__ == "__main__":
    main()
