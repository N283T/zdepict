#!/usr/bin/env python3
"""Make the tables of bond orders from the Chemical Component Dictionary.

    scripts/ccd.py components.cif.gz

writes src/dictionary.bin, every component, and rewrites the rows of
src/dictionary_common.txt for the components that file names. The dictionary
is https://files.wwpdb.org/pub/pdb/data/monomers/components.cif.gz (CC0).
How the tables are read is in src/dictionary.zig.
"""

import gzip
import shlex
import struct
import sys
import zlib
from pathlib import Path

SRC = Path(__file__).resolve().parent.parent / "src"
BLOCK = 1 << 16
# Of a component without a double bond: how many single ones tell it.
WITNESSES = 4


def fields(line):
    return shlex.split(line) if '"' in line else line.split()


def components(path):
    """Yields id, {atom: element} and [(atom, atom, order)] of each component."""
    name, atoms, bonds, mode, columns, single = None, {}, [], None, [], {}

    def add(row):
        if mode == "_chem_comp_atom":
            atoms[row["atom_id"]] = row["type_symbol"].upper()
        else:
            bonds.append((row["atom_id_1"], row["atom_id_2"], row["value_order"]))

    with gzip.open(path, "rt", encoding="utf-8", errors="replace") as lines:
        for line in lines:
            if line.startswith("data_"):
                if name:
                    yield name, atoms, bonds
                name, atoms, bonds, mode = line[5:].strip(), {}, [], None
            elif line.startswith(("_chem_comp_atom.", "_chem_comp_bond.")):
                row = fields(line)
                category, column = row[0].split(".")
                if category != mode:
                    mode, columns, single = category, [], {}
                columns.append(column)
                # A category of one row is written as pairs.
                if len(row) > 1:
                    single[column] = row[1]
            elif line[0] in "#_l":
                if mode and single:
                    add(single)
                mode, single = None, {}
            elif mode:
                add(dict(zip(columns, fields(line))))
    if name:
        yield name, atoms, bonds


def row(name, atoms, bonds):
    heavy = {atom for atom, element in atoms.items() if element not in ("H", "D")}
    if len(heavy) < 2:
        return None
    kept = [
        (a, b, {"DOUB": 2, "TRIP": 3}.get(order, 1))
        for a, b, order in bonds
        if a in heavy and b in heavy
    ]
    told = [bond for bond in kept if bond[2] > 1] or kept[:WITNESSES]
    if not told:
        return None
    return " ".join(
        [name, str(len(heavy))] + [f"{order}{a} {b}" for a, b, order in told]
    )


def main():
    rows = {}
    for name, atoms, bonds in components(sys.argv[1]):
        text = row(name, atoms, bonds)
        if text:
            rows[name] = text

    blocks, now, size = [], [], 0
    for name in sorted(rows, key=str.encode):
        if size + len(rows[name]) >= BLOCK:
            blocks.append(now)
            now, size = [], 0
        now.append(rows[name])
        size += len(rows[name]) + 1
    blocks.append(now)
    index, data = b"", b""
    for block in blocks:
        packer = zlib.compressobj(9, zlib.DEFLATED, -15)
        packed = packer.compress(("\n".join(block) + "\n").encode()) + packer.flush()
        index += struct.pack(
            "<8sII", block[0].split()[0].encode(), len(data), len(packed)
        )
        data += packed
    (SRC / "dictionary.bin").write_bytes(struct.pack("<I", len(blocks)) + index + data)

    common = SRC / "dictionary_common.txt"
    names = [line.split()[0] for line in common.read_text().splitlines()]
    common.write_text("".join(rows[name] + "\n" for name in names if name in rows))
    print(f"{len(rows)} components, {len(data)} bytes; {len(names)} common ones")


if __name__ == "__main__":
    main()
