from __future__ import annotations

import gzip
import importlib.util
import threading
from pathlib import Path

import pytest

import zdepict
from zdepict._render import option_arguments

CRAMBIN = Path(__file__).resolve().parents[2] / "test_data" / "1crn.cif.gz"


def test_version() -> None:
    assert zdepict.version().count(".") == 2


def test_png_from_a_path() -> None:
    picture = zdepict.render(CRAMBIN)
    assert picture.format == "png"
    assert (picture.width, picture.height) == (800, 600)
    assert picture._repr_png_() == picture.data
    assert picture._repr_svg_() is None
    assert picture._repr_html_() is None
    assert picture._mime_()[0] == "image/png"


def test_options_as_keywords_and_as_arguments() -> None:
    small = zdepict.render(CRAMBIN, width=300, height=200, look="hatch")
    assert (small.width, small.height) == (300, 200)
    same = zdepict.render(CRAMBIN, "--width", "300", "--height=200", "--look", "hatch")
    assert same.data == small.data


def test_svg() -> None:
    picture = zdepict.render(str(CRAMBIN), format="svg")
    assert picture.format == "svg"
    svg = picture._repr_svg_()
    assert svg is not None and svg.startswith("<svg")
    assert picture._repr_png_() is None


def test_text_and_bytes() -> None:
    text = gzip.decompress(CRAMBIN.read_bytes()).decode()
    from_text = zdepict.render(text, width=200, height=150)
    from_bytes = zdepict.render(CRAMBIN.read_bytes(), width=200, height=150)
    from_path = zdepict.render(CRAMBIN, width=200, height=150)
    assert from_text.data == from_path.data == from_bytes.data


def test_text() -> None:
    picture = zdepict.render(CRAMBIN, format="text", ascii_columns=40)
    assert picture.format == "text"
    assert repr(picture) == picture.data.decode()
    assert picture._repr_png_() is None


def test_viewer_page_in_an_iframe() -> None:
    page = zdepict.viewer(CRAMBIN, look="hatch")
    assert page.format == "html"
    frame = page._repr_html_()
    assert frame is not None and frame.startswith("<iframe srcdoc=")
    assert "<!DOCTYPE" not in frame  # escaped into the attribute


def test_entry_list() -> None:
    listed = zdepict.entry_list(CRAMBIN)
    assert listed.startswith("entry\t1CRN")


def test_help() -> None:
    assert "--look" in zdepict.help()


def test_save(tmp_path: Path) -> None:
    path = zdepict.render(CRAMBIN, width=100, height=100).save(tmp_path / "x.png")
    assert path.read_bytes().startswith(b"\x89PNG")


def test_usage_error() -> None:
    with pytest.raises(zdepict.ZdepictError) as caught:
        zdepict.render(CRAMBIN, style="nonsense")
    assert caught.value.status == 2
    assert "invalid value for --style: nonsense" in str(caught.value)


def test_missing_file() -> None:
    with pytest.raises(zdepict.ZdepictError, match="cannot read"):
        zdepict.render("no-such-file.cif")


def test_output_options_are_refused() -> None:
    with pytest.raises(ValueError, match="save"):
        zdepict.render(CRAMBIN, "-o", "x.png")


def test_warnings_are_given() -> None:
    with pytest.warns(UserWarning, match="selects nothing"):
        picture = zdepict.render(CRAMBIN, paint="/Z=#d04a4a", width=100, height=100)
    assert "selects nothing" in picture.messages


def test_several_threads() -> None:
    results: list[bytes] = []

    def draw() -> None:
        results.append(zdepict.render(CRAMBIN, width=120, height=90).data)

    threads = [threading.Thread(target=draw) for _ in range(4)]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    assert len(results) == 4 and len(set(results)) == 1


def test_option_arguments() -> None:
    assert option_arguments(
        {
            "look": "hatch",
            "rotate": (10, -20.5, 0),
            "paint": ["/A=#d04a4a", "/B=#4a7fd0"],
            "upright": True,
            "trim": False,
            "zoom": None,
            "with_": "b.cif",
            "chain_style": "A=surface",
        }
    ) == [
        "--look",
        "hatch",
        "--rotate",
        "10,-20.5,0",
        "--paint",
        "/A=#d04a4a",
        "--paint",
        "/B=#4a7fd0",
        "--upright",
        "--with",
        "b.cif",
        "--chain-style",
        "A=surface",
    ]


@pytest.mark.skipif(importlib.util.find_spec("gemmi") is None, reason="gemmi is not installed")
def test_gemmi_structure() -> None:
    import gemmi

    structure = gemmi.read_structure(str(CRAMBIN))
    picture = zdepict.render(structure, width=200, height=150)
    assert picture.format == "png"


@pytest.mark.skipif(importlib.util.find_spec("biotite") is None, reason="biotite is not installed")
def test_biotite_atom_array() -> None:
    from biotite.structure.io import pdbx

    with gzip.open(CRAMBIN, "rt") as file:
        cif = pdbx.CIFFile.read(file)
    atoms = pdbx.get_structure(cif, model=1)
    picture = zdepict.render(atoms, width=200, height=150)
    assert picture.format == "png"


needs_anywidget = pytest.mark.skipif(
    importlib.util.find_spec("anywidget") is None, reason="anywidget is not installed"
)


@needs_anywidget
def test_viewer_widget_holds_the_page() -> None:
    viewer = zdepict.Viewer(CRAMBIN, look="hatch", height=400)
    assert viewer.page.lstrip().lower().startswith("<!doctype html")
    assert viewer.height == 400
    assert viewer.command == ""
    with pytest.raises(RuntimeError):
        viewer.options()


@needs_anywidget
def test_viewer_widget_draws_what_the_page_shows() -> None:
    viewer = zdepict.Viewer(CRAMBIN)
    viewer.state = {
        "command": "zdepict -o 1crn.png \\\n  --width 300 \\\n  --height 200 \\\n  --steady"
        " \\\n  --look hatch \\\n  --label '/A:10 = a loop' \\\n  --with 1crn.cif.gz \\\n"
        "  1crn.cif.gz"
    }
    assert viewer.options() == [
        "--width", "300", "--height", "200", "--steady", "--look", "hatch",
        "--label", "/A:10 = a loop",
    ]  # fmt: skip
    picture = viewer.render(width=120)
    assert (picture.width, picture.height) == (120, 200)


@needs_anywidget
def test_viewer_widget_sends_commands() -> None:
    viewer = zdepict.Viewer(CRAMBIN)
    viewer.run("paint /A red", "turn 0,90,0")
    viewer.run("label :HEM")
    assert viewer._runs == [
        {"serial": 1, "commands": ["paint /A red", "turn 0,90,0"]},
        {"serial": 2, "commands": ["label :HEM"]},
    ]
