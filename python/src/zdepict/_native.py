"""The shared library, loaded with ctypes (see src/capi.zig)."""

from __future__ import annotations

import ctypes
import os
import sys
import threading
from pathlib import Path

_NAMES = {"win32": "zdepict.dll", "darwin": "libzdepict.dylib"}
_Bytes = ctypes.POINTER(ctypes.c_uint8)

_library: ctypes.CDLL | None = None
_lock = threading.Lock()


def library_path() -> Path:
    """Where the library is: ZDEPICT_LIBRARY, or next to this file."""
    given = os.environ.get("ZDEPICT_LIBRARY")
    if given:
        return Path(given)
    return Path(__file__).with_name(_NAMES.get(sys.platform, "libzdepict.so"))


def _load() -> ctypes.CDLL:
    global _library
    with _lock:
        if _library is not None:
            return _library
        path = library_path()
        if not path.exists():
            raise ImportError(
                f"zdepict's shared library is not at {path}: build it with `zig build lib` "
                "and set ZDEPICT_LIBRARY to it, or install a wheel"
            )
        library = ctypes.CDLL(str(path))
        library.zdepict_run.argtypes = [
            ctypes.c_size_t,
            ctypes.POINTER(ctypes.c_char_p),
            ctypes.POINTER(_Bytes),
            ctypes.POINTER(ctypes.c_size_t),
            ctypes.POINTER(_Bytes),
            ctypes.POINTER(ctypes.c_size_t),
        ]
        library.zdepict_run.restype = ctypes.c_int
        library.zdepict_free.argtypes = [_Bytes, ctypes.c_size_t]
        library.zdepict_free.restype = None
        library.zdepict_version.argtypes = []
        library.zdepict_version.restype = ctypes.c_char_p
        _library = library
        return library


def version() -> str:
    """The version of the library."""
    return _load().zdepict_version().decode()


def run(arguments: list[str]) -> tuple[int, bytes, str]:
    """Runs zdepict with `arguments`, as on the command line.

    Returns the exit status (0, 1 for a failure, 2 for a usage error), what
    it would write to standard output, and what it would write to standard
    error.
    """
    library = _load()
    encoded = [os.fsencode(argument) for argument in arguments]
    argv = (ctypes.c_char_p * len(encoded))(*encoded)
    out, out_len = _Bytes(), ctypes.c_size_t()
    err, err_len = _Bytes(), ctypes.c_size_t()
    status = library.zdepict_run(
        len(encoded),
        argv,
        ctypes.byref(out),
        ctypes.byref(out_len),
        ctypes.byref(err),
        ctypes.byref(err_len),
    )
    try:
        data = ctypes.string_at(out, out_len.value) if out else b""
        messages = ctypes.string_at(err, err_len.value) if err else b""
    finally:
        library.zdepict_free(out, out_len)
        library.zdepict_free(err, err_len)
    return status, data, messages.decode("utf-8", "replace")
