"""Flat colours that tell chains apart in a map of what is where."""

import colorsys


def id_colors(count: int) -> list[str]:
    """`count` saturated colours, spread round the hue circle and over two
    lightnesses, as #rrggbb."""
    out = []
    for index in range(count):
        hue = (index * 0.618034) % 1.0
        light = 0.5 if index % 2 == 0 else 0.35
        r, g, b = colorsys.hls_to_rgb(hue, light, 1.0)
        out.append(f"#{round(r * 255):02x}{round(g * 255):02x}{round(b * 255):02x}")
    return out
