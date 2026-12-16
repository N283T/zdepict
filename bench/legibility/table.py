"""The results of measure.py as Markdown tables, one for each tool whose
view zdepict drew: each picture's mean over the entries.

    python table.py results.json
"""

import json
import sys
from statistics import mean

COLUMNS = [
    ("drawn", 1600),
    ("shrunk", 400),
    ("drawn", 400),
    ("shrunk", 200),
    ("drawn", 200),
]


def cell(rows: list[dict], how: str, width: int, key: str) -> str:
    values = [
        r[how][str(width)][key] for r in rows if key in r[how].get(str(width), {})
    ]
    return f"{100 * mean(values):.0f}" if values else "–"


def main() -> None:
    with open(sys.argv[1]) as file:
        results = json.load(file)
    tables: dict[str, dict[str, list[dict]]] = {}
    for folder, pictures in results.items():
        pair = "PyMOL" if folder.endswith("-pymol") else "ChimeraX"
        for name, row in pictures.items():
            tables.setdefault(pair, {}).setdefault(
                name.removeprefix("pymol-"), []
            ).append(row)
    head = " | ".join(f"{how} {width}" for how, width in COLUMNS)
    for pair, pictures in tables.items():
        count = max(len(rows) for rows in pictures.values())
        print(f"\n### With {pair}'s view ({count} entries)\n")
        for key, what in (
            ("ground_seen", "Edge with the background seen, %"),
            ("chains_seen", "Edges between chains seen, %"),
        ):
            print(f"{what}:\n\n| Picture | {head} |\n|---|" + "---:|" * len(COLUMNS))
            for name, rows in pictures.items():
                cells = " | ".join(
                    cell(rows, how, width, key) for how, width in COLUMNS
                )
                print(f"| {name} | {cells} |")
            print()
        print(
            "Chains apart in grey (median difference of L*):\n\n| Picture | L* |\n|---|---:|"
        )
        for name, rows in pictures.items():
            values = [r["apart"] for r in rows if r.get("apart") is not None]
            print(f"| {name} | {mean(values):.1f} |" if values else f"| {name} | – |")


if __name__ == "__main__":
    main()
