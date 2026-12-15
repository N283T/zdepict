"""Writes the outlines of the letters zdepict draws text with in a PNG, from
Noto Sans and Noto Sans Mono (SIL Open Font License 1.1).

    uv run --with fonttools scripts/font.py NotoSans-VariableFont_wdth,wght.ttf \
        NotoSansMono-VariableFont_wdth,wght.ttf

The fonts are from https://github.com/notofonts/latin-greek-cyrillic (Noto
Sans version 2.013, Noto Sans Mono version 2.014), set at weight 500 and
full width. src/font_data.zig has Noto Sans, for labels: only the letters a
label is likely to need are kept, printable ASCII, the Greek letters and a
few signs. src/font_mono_data.zig has Noto Sans Mono, for the characters of
the ascii look: printable ASCII alone. The second font may be left out, and
then only the first file is written.
"""

import subprocess
import sys
from pathlib import Path

from fontTools.pens.basePen import BasePen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

SANS_TEXT = (
    "".join(chr(c) for c in range(0x20, 0x7F))
    + "Å°±×–—′″·…"
    + "".join(chr(c) for c in range(0x391, 0x3AA) if c != 0x3A2)
    + "".join(chr(c) for c in range(0x3B1, 0x3CA))
)
MONO_TEXT = "".join(chr(c) for c in range(0x20, 0x7F))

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


def write(font_path: str, text: str, out_name: str, header: list[str]) -> None:
    font = instancer.instantiateVariableFont(
        TTFont(font_path), {"wght": 500, "wdth": 100}
    )
    cmap = font.getBestCmap()
    glyph_set = font.getGlyphSet()
    metrics = font["hmtx"].metrics
    glyphs = []
    ops = []
    for code in sorted({ord(c) for c in text}):
        name = cmap.get(code)
        if name is None:
            raise SystemExit(f"the font has no U+{code:04X}")
        pen = Recorder(glyph_set)
        glyph_set[name].draw(pen)
        glyphs.append((code, metrics[name][0], len(ops), len(pen.ops)))
        ops += pen.ops
    head = font["head"]
    os2 = font["OS/2"]
    out = header + [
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
    path = Path(__file__).resolve().parent.parent.joinpath("src", out_name)
    path.write_text("\n".join(out))
    # zig fmt lines the numbers up in columns.
    subprocess.run(["zig", "fmt", str(path)], check=True)


def main() -> None:
    write(
        sys.argv[1],
        SANS_TEXT,
        "font_data.zig",
        [
            "//! The letters of Noto Sans Medium that text is drawn with in a PNG.",
            "//! Written by scripts/font.py; do not edit. Noto Sans is Copyright 2022",
            "//! The Noto Project Authors (https://github.com/notofonts/latin-greek-cyrillic),",
            "//! under the SIL Open Font License 1.1 (see THIRD_PARTY_NOTICES.md).",
        ],
    )
    if len(sys.argv) > 2:
        write(
            sys.argv[2],
            MONO_TEXT,
            "font_mono_data.zig",
            [
                "//! The letters of Noto Sans Mono Medium that the ascii look is drawn",
                "//! with in a PNG. Written by scripts/font.py; do not edit. Noto Sans Mono",
                "//! is Copyright 2022 The Noto Project Authors",
                "//! (https://github.com/notofonts/latin-greek-cyrillic), under the SIL Open",
                "//! Font License 1.1 (see THIRD_PARTY_NOTICES.md).",
            ],
        )


if __name__ == "__main__":
    main()
