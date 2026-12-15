"""Drawing: structures and options turned into the command line's
arguments, run by the shared library."""

from __future__ import annotations

import os
import tempfile
import warnings
from collections.abc import Generator, Sequence
from contextlib import contextmanager
from pathlib import Path
from typing import Any

from . import _native
from .picture import Picture

#: Options that write files: `render` returns the picture instead.
_WRITE_FILES = {"-o", "--output", "--out-dir", "--inputs"}


class ZdepictError(RuntimeError):
    """zdepict could not draw: `messages` says why, as the command line
    would, and `status` is its exit status (2 for a usage error)."""

    def __init__(self, status: int, messages: str) -> None:
        super().__init__(messages.strip() or f"zdepict failed with status {status}")
        self.status = status
        self.messages = messages


def option_arguments(options: dict[str, Any]) -> list[str]:
    """Keyword arguments as the command line's options.

    `look="hatch"` is `--look hatch`; an underscore is a hyphen, and a
    trailing one is dropped (`with_` is `--with`). True is the option
    alone, and False and None leave it out. Numbers in a list or tuple are
    joined with commas (`rotate=(10, 20, 0)`); a list of anything else gives
    the option once for each (`paint=["/A=#d04a4a", "/B=#4a7fd0"]`).
    """
    arguments: list[str] = []
    for key, value in options.items():
        name = "--" + key.rstrip("_").replace("_", "-")
        if value is None or value is False:
            continue
        if value is True:
            arguments.append(name)
        elif isinstance(value, (list, tuple)):
            if all(isinstance(one, (int, float)) and not isinstance(one, bool) for one in value):
                arguments += [name, ",".join(_number(one) for one in value)]
            else:
                for one in value:
                    arguments += [name, _value(one)]
        else:
            arguments += [name, _value(value)]
    return arguments


def _number(value: float) -> str:
    return str(int(value)) if float(value).is_integer() else repr(float(value))


def _value(value: object) -> str:
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        return _number(value)
    if isinstance(value, os.PathLike):
        return os.fspath(value)
    return str(value)


def _as_text(structure: Any) -> str | None:
    """The mmCIF text of a gemmi or biotite structure, or None for anything
    else. Neither library is needed unless one of its structures is given."""
    if hasattr(structure, "make_mmcif_document"):  # gemmi.Structure
        return structure.make_mmcif_document().as_string()
    if type(structure).__module__.startswith("biotite.structure"):
        import io

        from biotite.structure.io import pdbx

        cif = pdbx.CIFFile()
        pdbx.set_structure(cif, structure)
        out = io.StringIO()
        cif.write(out)
        return out.getvalue()
    return None


@contextmanager
def _inputs(structures: Sequence[object], name: str | None) -> Generator[list[str]]:
    """Paths for `structures`: a path as it is, and anything else (bytes,
    text, a gemmi or biotite structure) written to a temporary file named
    `name` (default `structure`), as zdepict reads files."""
    with tempfile.TemporaryDirectory(prefix="zdepict-") as folder:
        paths: list[str] = []
        for index, structure in enumerate(structures):
            data: bytes | None = None
            if isinstance(structure, (bytes, bytearray, memoryview)):
                data = bytes(structure)
            elif isinstance(structure, str) and "\n" not in structure:
                paths.append(structure)  # a path, or smiles:...
                continue
            elif isinstance(structure, str):
                data = structure.encode()
            elif isinstance(structure, os.PathLike):
                paths.append(os.fspath(structure))
                continue
            else:
                text = _as_text(structure)
                if text is None:
                    raise TypeError(
                        "a structure is a path, mmCIF or PDB text, bytes of a file, "
                        f"or a gemmi or biotite structure, not {type(structure).__name__}"
                    )
                data = text.encode()
            stem = name or "structure"
            if index > 0:
                stem = f"{index + 1}-{stem}"
            path = Path(folder) / stem
            path.write_bytes(data)
            paths.append(str(path))
        yield paths


def run(*arguments: str) -> tuple[int, bytes, str]:
    """Runs zdepict with the command line's arguments, as they are.

    Returns the exit status, what it wrote in place of standard output and
    what it wrote in place of standard error. `render` is the friendlier
    way in; this one raises nothing of its own.
    """
    return _native.run([str(argument) for argument in arguments])


def render(
    structure: object = None,
    *arguments: str,
    format: str | None = None,
    name: str | None = None,
    **options: Any,
) -> Picture:
    """Draws `structure` and returns the picture.

    `structure` is a file's path (any format zdepict reads, compressed or
    not), `smiles:...`, the text of an mmCIF or PDB file, a file's bytes, a
    gemmi.Structure or a biotite AtomArray, or a list of these, the rest
    drawn together with the first (`--with`). `arguments` are the command
    line's own (`"--look", "hatch"`), and `options` the same as keywords
    (`look="hatch"`; see `option_arguments`). `format` is png (the
    default), svg, html (the viewer), gif, apng or text (the ascii
    look, in characters). `name` names a structure
    given as text or bytes, as zdepict would call its file.

    Warnings are given as Python warnings and kept in the picture's
    `messages`; a failure raises ZdepictError with zdepict's message.
    """
    structures: list[object]
    if structure is None:
        structures = []
    elif isinstance(structure, (list, tuple)):
        structures = list(structure)
    else:
        structures = [structure]
    given = list(arguments) + option_arguments(options)
    if format is not None:
        given += ["--format", format]
    for argument in given:
        if argument.split("=", 1)[0] in _WRITE_FILES:
            raise ValueError(
                f"render returns the picture: save it with .save(path), not {argument}"
            )
    with _inputs(structures, name) as paths:
        command = paths[:1] + given
        for other in paths[1:]:
            command += ["--with", other]
        status, data, messages = _native.run(command)
    if status != 0:
        raise ZdepictError(status, messages)
    for line in messages.splitlines():
        if line.strip():
            warnings.warn(line.removeprefix("zdepict: "), stacklevel=2)
    return Picture(data, messages)


def viewer(structure: object = None, *arguments: str, **options: Any) -> Picture:
    """The viewer that turns `structure` with the mouse: `render` with
    format html. Without a structure it is an empty viewer to drop files
    on."""
    return render(structure, *arguments, format="html", **options)


def entry_list(structure: object, *arguments: str, **options: Any) -> str:
    """What the entry holds, as `zdepict --list` writes it: its chains,
    entities, ligands and assemblies, one per line."""
    picture = render(structure, "--list", *arguments, **options)
    return picture.data.decode("utf-8")


def help() -> str:
    """The command line's help: every option `render` takes."""
    status, data, messages = _native.run(["--help"])
    if status != 0:
        raise ZdepictError(status, messages)
    return data.decode("utf-8")
