"""Builds zdepict's shared library and puts it in the wheel.

The library is built from the Zig sources one directory up with
`zig build lib -Doptimize=ReleaseFast`, so a wheel is for one platform: the
one it is built on, unless these say otherwise.

- ZDEPICT_ZIG_TARGET: the Zig target to build for, such as
  `x86_64-linux-musl`; give ZDEPICT_WHEEL_PLATFORM with it.
- ZDEPICT_WHEEL_PLATFORM: the wheel's platform tag, such as
  `manylinux_2_17_x86_64.manylinux2014_x86_64`.
- ZDEPICT_SKIP_ZIG: set to 1 to take the library already in src/zdepict.
"""

from __future__ import annotations

import os
import platform
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

from hatchling.builders.hooks.plugin.interface import BuildHookInterface

LIBRARY_NAMES = {"win32": "zdepict.dll", "darwin": "libzdepict.dylib"}


def library_name() -> str:
    return LIBRARY_NAMES.get(sys.platform, "libzdepict.so")


def machine() -> str:
    name = platform.machine().lower()
    return {"amd64": "x86_64", "arm64": "aarch64"}.get(name, name)


def native() -> tuple[str | None, str]:
    """The Zig target and the wheel's platform tag for this machine.

    The library links no C library on Linux, so it runs on any glibc and
    is tagged for the oldest manylinux; on macOS it is built for 11.0.
    """
    arch = machine()
    if sys.platform == "darwin":
        tag_arch = "arm64" if arch == "aarch64" else arch
        return f"{arch}-macos.11.0", f"macosx_11_0_{tag_arch}"
    if sys.platform == "win32":
        return None, "win_arm64" if arch == "aarch64" else "win_amd64"
    return None, f"manylinux_2_17_{arch}.manylinux2014_{arch}"


class CustomBuildHook(BuildHookInterface):
    def initialize(self, version: str, build_data: dict[str, Any]) -> None:
        package = Path(self.root) / "src" / "zdepict"
        library = package / library_name()
        target, tag = native()
        target = os.environ.get("ZDEPICT_ZIG_TARGET", target)
        tag = os.environ.get("ZDEPICT_WHEEL_PLATFORM", tag)
        if os.environ.get("ZDEPICT_SKIP_ZIG") != "1":
            self.build_library(target, library)
        elif not library.exists():
            raise RuntimeError(f"ZDEPICT_SKIP_ZIG is set, but there is no {library}")
        build_data["pure_python"] = False
        build_data["tag"] = f"py3-none-{tag}"
        if version != "editable":
            build_data["force_include"][str(library)] = f"zdepict/{library.name}"
            repo = Path(self.root).parent
            for filename in ("LICENSE", "THIRD_PARTY_NOTICES.md"):
                notice = repo / filename
                if notice.exists():
                    build_data["force_include"][str(notice)] = f"zdepict/{filename}"

    def build_library(self, target: str | None, library: Path) -> None:
        repository = Path(self.root).parent
        if not (repository / "build.zig").exists():
            raise RuntimeError(
                f"the wheel is built from zdepict's repository: build.zig is not in {repository}"
            )
        zig = shutil.which("zig")
        if zig is None:
            raise RuntimeError("building the wheel needs Zig 0.17 on PATH (https://ziglang.org)")
        with tempfile.TemporaryDirectory(prefix="zdepict-zig-") as prefix:
            command = [zig, "build", "lib", "-Doptimize=ReleaseFast", "--prefix", prefix]
            if target:
                command.append(f"-Dtarget={target}")
            if cpu := os.environ.get("ZDEPICT_ZIG_CPU"):
                command.append(f"-Dcpu={cpu}")
            subprocess.run(command, cwd=repository, check=True)
            # Windows puts a DLL with the programs, elsewhere with the libraries.
            folder = "bin" if library.suffix == ".dll" else "lib"
            shutil.copyfile(Path(prefix) / folder / library.name, library)
