# /// script
# requires-python = ">=3.11"
# dependencies = ["playwright>=1.48", "pillow>=10"]
# ///
"""Take the screenshots of the home and Examples pages from the live sites.

    uv run website/scripts/screenshots.py

Writes img/home/viewer.webp and img/in-use/{n283t,zmine-3d,zmine-compound}.webp
under website/static. Needs Google Chrome. img/in-use/zmine-search.webp is
zmine's own (website/docs/img/gui-search.webp there).
"""

from __future__ import annotations

import io
from pathlib import Path

from PIL import Image
from playwright.sync_api import Page, sync_playwright

IMG = Path(__file__).resolve().parents[1] / "static" / "img"
ZMINE = "https://n283t.github.io/zmine/demo/"
# The demo says at the top that it is one; the bar is not part of zmine.
HIDE_BAR = """() => {
  for (const e of document.body.children)
    if (/^\\s*DEMO/.test(e.innerText || "")) e.style.display = "none";
}"""


def save(page: Page, name: str, width: int = 1800) -> None:
    shot = Image.open(io.BytesIO(page.screenshot())).convert("RGB")
    height = round(shot.height * width / shot.width)
    path = IMG / name
    path.parent.mkdir(parents=True, exist_ok=True)
    shot.resize((width, height), Image.Resampling.LANCZOS).save(
        path, quality=80, method=6
    )
    print(path.relative_to(IMG))


def main() -> None:
    with sync_playwright() as p:
        browser = p.chromium.launch(channel="chrome", args=["--enable-gpu"])
        page = browser.new_context(
            viewport={"width": 1440, "height": 900},
            device_scale_factor=1.5,
            color_scheme="dark",
        ).new_page()

        page.goto("https://n283t.github.io/zdepict/viewer/#id=4hhb")
        page.wait_for_timeout(7000)
        save(page, "home/viewer.webp")

        page.goto("https://n283t.dev/en/formal/")
        page.wait_for_timeout(5000)
        save(page, "in-use/n283t.webp")

        page.goto(ZMINE)
        page.wait_for_timeout(4000)
        page.evaluate("location.hash = '#/entry/4hhb'")
        page.get_by_text("Show in 3D").first.click(timeout=10000)
        page.wait_for_timeout(8000)
        page.evaluate(HIDE_BAR)
        page.evaluate(
            "scrollBy(0, document.querySelector('iframe').getBoundingClientRect().top - 140)"
        )
        page.wait_for_timeout(800)
        save(page, "in-use/zmine-3d.webp")

        page.evaluate("location.hash = '#/compound/HEM'")
        page.wait_for_timeout(4000)
        page.evaluate("scrollTo(0, 0)")
        save(page, "in-use/zmine-compound.webp", 1440)
        browser.close()


if __name__ == "__main__":
    main()
