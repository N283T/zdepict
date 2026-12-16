"""The viewer as a notebook widget: turned with the mouse in the notebook,
and told what to do, and asked what it shows, from Python.

Needs anywidget (`pip install "zdepict[widget]"`). Jupyter, JupyterLab,
VS Code, Colab and marimo show it.

    v = zdepict.Viewer("1crn.cif", look="hatch")
    v                              # the viewer, in the notebook
    v.run("paint /A #d04a4a", "label :HEM", "turn 0,40,0")
    v.command                      # what draws the view on show
    v.render(dpi=600, size="85mm") # a PNG of it, drawn by the library
"""

from __future__ import annotations

import shlex
from typing import Any

import anywidget
import traitlets

from ._render import render
from .picture import Picture

# The widget puts the page in a frame and passes jobs to it, as an
# assistant's server would (see "A notebook's widget" in viewer.html).
_ESM = """
function render({ model, el }) {
  const frame = document.createElement("iframe");
  const size = () => {
    frame.style.cssText = `width: 100%; height: ${model.get("height")}px; border: 0`;
  };
  size();
  frame.setAttribute("allow", "clipboard-write");
  frame.srcdoc = model.get("page");
  el.appendChild(frame);
  let ready = false, next = 1;
  const pending = new Map(), queue = [];
  const post = m => frame.contentWindow && frame.contentWindow.postMessage(m, "*");
  const job = (one, then) => {
    const id = next++;
    pending.set(id, then);
    const m = { zdepict: "job", id, job: one };
    if (ready) post(m); else queue.push(m);
  };
  const keep = (name, value) => { model.set(name, value); model.save_changes(); };
  const ask = () => job({ kind: "state" }, body => keep("state", body));
  const heard = event => {
    if (event.source !== frame.contentWindow) return;
    const m = event.data;
    if (!m || typeof m !== "object") return;
    if (m.zdepict === "hello" && !ready) {
      ready = true;
      for (const one of queue.splice(0)) post(one);
    } else if (m.zdepict === "changed") {
      ask();
    } else if (m.zdepict === "done") {
      const then = pending.get(m.id);
      pending.delete(m.id);
      if (then) then(m.body || {});
    }
  };
  window.addEventListener("message", heard);
  // The page may not be listening yet: say hello until it answers.
  const hello = setInterval(() => {
    if (ready) clearInterval(hello); else post({ zdepict: "hello" });
  }, 150);
  // Every view does every command run() gave, in order, once its page
  // listens: one shown after run(), or shown again, gets them too.
  let ran = 0;
  const catchUp = () => {
    for (const one of model.get("_runs")) {
      if (one.serial <= ran) continue;
      ran = one.serial;
      job({ kind: "run", commands: one.commands }, body => {
        const failed = { command: one.commands.join("; "), said: body.error || "", bad: true };
        keep("said", body.said || [failed]);
        ask();
      });
    }
  };
  catchUp();
  model.on("change:_runs", catchUp);
  model.on("change:height", size);
  return () => { clearInterval(hello); window.removeEventListener("message", heard); };
}
export default { render };
"""


class Viewer(anywidget.AnyWidget):
    """The viewer of `structure` as a widget.

    `structure`, `arguments` and `options` are those of `render`. The
    widget keeps up with the page: `state` is what the viewer shows now,
    as an assistant reads it (the view, what is picked, the labels), and
    `command` the command line that draws it. `run` types commands into
    the viewer, and `render` draws what it shows with the library.
    """

    _esm = _ESM
    page = traitlets.Unicode("").tag(sync=True)
    height = traitlets.Int(600).tag(sync=True)
    #: What the viewer shows, as the page last said: empty until it is shown.
    state = traitlets.Dict().tag(sync=True)
    #: What the commands `run` sent last gave back: command, said and bad.
    said = traitlets.List().tag(sync=True)
    # Every run(), in order, for each view to do: {serial, commands}.
    _runs = traitlets.List().tag(sync=True)

    def __init__(
        self, structure: object = None, *arguments: str, height: int = 600, **options: Any
    ) -> None:
        page = render(structure, *arguments, format="html", **options)
        super().__init__(page=page.text, height=height)
        self._structure = structure

    def run(self, *commands: str) -> None:
        """Runs viewer commands, as if typed in its command line
        (`paint /A #d04a4a`, `turn 0,90,0`, `label :HEM`; see the
        viewer's documentation).

        The page does them once it is shown, and after this cell: what
        they said is in `said`, and `state` follows. A viewer shown
        later, or shown again, does them too.
        """
        given = {"serial": len(self._runs) + 1, "commands": [str(one) for one in commands]}
        self._runs = [*self._runs, given]

    @property
    def command(self) -> str:
        """The command line that draws the view on show, as the viewer's
        Command writes it; empty until the viewer has been shown."""
        return str(self.state.get("command", ""))

    def options(self) -> list[str]:
        """The options of `command`, without the program, its output and
        the structures: what `render` is given to draw the same view."""
        if not self.command:
            raise RuntimeError("the viewer has not been shown yet: show it, then ask again")
        words = shlex.split(self.command.replace("\\\n", " "))
        words = words[1:-1]  # zdepict ... <input>
        out: list[str] = []
        skip = False
        for index, word in enumerate(words):
            if skip:
                skip = False
            elif word in ("-o", "--with") and index + 1 < len(words):
                skip = True
            else:
                out.append(word)
        return out

    def render(self, *arguments: str, **options: Any) -> Picture:
        """Draws the view on show with the library: the structure, the
        viewer's options and then these, which win (`dpi=600`,
        `format="svg"`)."""
        return render(self._structure, *self.options(), *arguments, **options)
