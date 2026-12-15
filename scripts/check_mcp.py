#!/usr/bin/env python3
"""check_mcp.py [zdepict]: drive `zdepict mcp` as an assistant does, with the
viewer in a headless Chrome, and check what comes back. Needs Chrome or
Chromium (CHROME names it, where it is not found) and nothing else."""

import base64
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHROMES = [
    os.environ.get("CHROME", ""),
    "google-chrome",
    "chromium",
    "chromium-browser",
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
]


def main() -> None:
    binary = str(Path(sys.argv[1] if len(sys.argv) > 1 else ROOT / "zig-out/bin/zdepict").resolve())
    chrome = next((found for name in CHROMES if name and (found := shutil.which(name))), None)
    if not chrome:
        sys.exit("no Chrome: set CHROME to one")
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        # What `zdepict mcp` starts in place of the system's browser.
        opener = Path(tmp, "browser")
        opener.write_text(
            f'#!/bin/sh\nexec "{chrome}" --headless=new --no-first-run --window-size=1000,700 '
            f'--user-data-dir="{tmp}/profile" "$1"\n'
        )
        opener.chmod(0o755)
        server = subprocess.Popen(
            [binary, "mcp"],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            env={**os.environ, "ZDEPICT_BROWSER": str(opener)},
            cwd=ROOT,
            text=True,
            encoding="utf-8",
        )
        try:
            check(server, f"{tmp}/profile", Path(os.environ["SAVE"]) if "SAVE" in os.environ else None)
        finally:
            server.stdin.close()
            code = server.wait(10)
            subprocess.run(["pkill", "-f", f"{tmp}/profile"], check=False)
    assert code == 0, f"the server ended with {code}"
    print("mcp check passed")


def check(server: subprocess.Popen, profile: str, save: Path | None) -> None:
    count = 0

    def ask(method: str, params: dict) -> dict:
        nonlocal count
        count += 1
        server.stdin.write(json.dumps({"jsonrpc": "2.0", "id": count, "method": method, "params": params}) + "\n")
        server.stdin.flush()
        reply = json.loads(server.stdout.readline())
        assert reply["id"] == count, reply
        return reply["result"]

    def call(name: str, fails: bool = False, **arguments) -> tuple[str, bytes]:
        result = ask("tools/call", {"name": name, "arguments": arguments})
        text = "".join(part["text"] for part in result["content"] if part["type"] == "text")
        picture = b"".join(base64.b64decode(part["data"]) for part in result["content"] if part["type"] == "image")
        assert result["isError"] == fails, text
        if picture:
            assert picture.startswith(b"\x89PNG"), picture[:8]
            if save:
                (save / f"{count}.png").write_bytes(picture)
        return text, picture

    def run(*commands: str, fails: bool = False) -> str:
        return call("run_commands", fails, commands=list(commands))[0]

    ask("initialize", {"protocolVersion": "2025-11-25", "capabilities": {}, "clientInfo": {"name": "check", "version": "0"}})
    tools = {tool["name"] for tool in ask("tools/list", {})["tools"]}
    assert tools == {"open_structure", "run_commands", "get_state", "get_picture"}, tools

    # Nothing is open yet, and the page says so.
    assert not json.loads(call("get_state")[0])["open"]
    call("get_picture", fails=True)
    call("open_structure", fails=True, path=str(ROOT / "README.md"))

    text, before = call("open_structure", path="test_data/1crn.cif.gz", picture=True)
    state = json.loads(text)
    assert state["atoms"] == 327 and state["file"] == "1crn.cif.gz", state
    assert any(line.startswith("chain\tA") for line in state["holds"]), state
    assert before

    said = run("style surface", "look hatch", "paint :1-10 orange", "turn 0,90,0", "residues :3-4,16", "chaincolor A teal")
    assert "ERROR" not in said and "CYS 3/A" in said and "3 residues" in said, said
    text, after = call("get_picture", size=600)
    assert after and after != before
    assert max(int.from_bytes(after[16:20]), int.from_bytes(after[20:24])) == 600

    state = json.loads(call("get_state")[0])
    assert state["view"]["rotate"] == [0, 90, 0], state["view"]
    for part in ("--style surface", "--look hatch", "--paint", "--chain-color 'A=#008080'", "--rotate 0,90,0"):
        assert part in state["command"], state["command"]
    assert state["link"].startswith("https://n283t.github.io/zdepict/viewer/#"), state["link"]

    # Labels, a legend and a scale bar are on the picture, in the state and
    # in the command.
    said = run("label /A:16 = a cysteine @2,-2", "label :1-3", "legend top-right", "scalebar auto", "label /A:(", fails=True)
    assert said.count("ERROR") == 1 and "Not a selection" in said, said
    text, labelled = call("get_picture", size=600)
    assert labelled != after
    state = json.loads(call("get_state")[0])
    assert state["labels"] == ["/A:16=a cysteine@2,-2", ":1-3"] and state["legend"] == "top-right", state
    assert {one["what"] for one in state["laid_out"]} >= {"label /A:16", "legend", "scale bar"}, state["laid_out"]
    for part in ("--steady", "--label '/A:16=a cysteine@2,-2'", "--legend top-right", "--scale-bar auto"):
        assert part in state["command"], state["command"]
    assert "--label" in state["link"] and "--steady" not in state["link"], state["link"]
    run("unlabel", "legend off", "scalebar off")
    assert "labels" not in json.loads(call("get_state")[0])

    # rotate is --rotate, whatever the view was; focus enlarges.
    run("rotate 30,-20,10")
    assert json.loads(call("get_state")[0])["view"]["rotate"] == [30, -20, 10]
    run("focus :16")
    assert json.loads(call("get_state")[0])["view"]["zoom"] > 1.5
    run("focus off", "reset", "defaults")
    state = json.loads(call("get_state")[0])
    assert state["view"]["zoom"] == 1 and "--style" not in state["command"], state

    # A control is pointed at by its name, with a choice of it or without.
    assert "Look › Shading › Fog" in run("where fog")
    assert "Look: hatch" in run("where look hatch")
    assert "the hatch look" in run("where hatch angle")
    assert "Chain A" in run("where chain A") and "Look › Outline: Outline" in run("where")
    assert "Nothing here is called" in run("where nonsense", fails=True)
    assert "Background: black" in run("where make the background black")
    run("where off")
    said = run("help transparent")
    assert "See-through › Surface" in said and "paint <selection>" in run("help color residues"), said
    assert "Nothing here is about" in run("help nonsense", fails=True)

    # Each wrong command says why, and the others are done.
    said = run("look nonsense", "zoom 2", "residues :HEM", "focus ((", "chaincolor Z red", "bogus", fails=True)
    assert said.count("ERROR") == 5 and "look is one of" in said and "Nothing matches :HEM" in said, said
    assert "focus <selection>" in run("help")
    call("open_structure", fails=True, path="no/such/file.cif")

    # A browser that is killed is opened again.
    subprocess.run(["pkill", "-9", "-f", profile], check=False)
    assert json.loads(call("open_structure", path="test_data/1crn.cif.gz")[0])["atoms"] == 327


if __name__ == "__main__":
    main()
