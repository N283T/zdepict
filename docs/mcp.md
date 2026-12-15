# With an AI assistant

```bash
claude mcp add zdepict -- zdepict mcp
```

`zdepict mcp` lets an AI assistant use the [viewer](viewer.md) with you. You
and it share one page in your browser: ask for "the haem of chain A with the
residues around it", and it opens, colours and turns the structure there;
turn it yourself, or click a residue and ask "what is this one?", and it
sees that too. Ask "where do I change the fog?", and it opens the panel and
highlights the control for you. Ask it to "label the proximal histidine and
put a legend in the corner", and it does; then move the labels yourself in
[2D](viewer.md#labels-and-2d) and take the command that draws the figure.

It is a server of the [Model Context
Protocol](https://modelcontextprotocol.io), which the assistant's program
starts by itself. The line above adds it to Claude Code. Most other
programs, Claude Desktop among them, take it in a settings file:

```json
{
  "mcpServers": {
    "zdepict": { "command": "/full/path/to/zdepict", "args": ["mcp"] }
  }
}
```

The page opens in the browser the first time the assistant needs it.

## What the assistant can do

| Tool | Does |
|---|---|
| `open_structure` | Opens a file of this computer, with a trajectory if there is one, or an entry by its ID or a molecule by its SMILES, as the viewer's `fetch` does. With `add`, it is drawn [together](viewer.md#several-structures) with what is open. |
| `run_commands` | Runs the [viewer's commands](viewer.md), as if typed on its line, and reads what each one says. |
| `get_state` | Reads what is on show: the file, its chains, ligands and assemblies, the residue you picked, the view, the labels, the legend and the scale bar and where each lies on the page, the `zdepict` command that draws the same picture, and a link to it. |
| `get_picture` | Looks at the picture as you see it. |

<details><summary>More on the page and the connection</summary>

- What the assistant runs shows under the command line of the page, and the
  `i` beside it says whether an assistant is connected.
- What the assistant points at is framed, with its name beside it, until
  you use it or press Escape. It is the viewer's command `where`, which you
  can type as well.
- The labels come with the viewer's commands `label`, `unlabel`, `legend`,
  `scalebar`, `labelsize` and `labelcolor`, and `edit on` holds the view
  still for you to move them. `get_state` lists them as `--label` values
  (`labels`), with `legend`, `scale_bar`, and `laid_out`: each one's box
  on the page, in its pixels. `edit_2d` is there while 2D is on.
- Everything in the page works as ever, the menus and the mouse included.
  The assistant reads the state afresh, so neither of you undoes the other's
  work unknowingly.
- One page counts: opened twice, the newer one is the assistant's. A page
  that is closed is opened again at the next request, and one that is loaded
  again starts empty.
- When the assistant's program ends, the page stays as it is and goes on by
  itself.
- `ZDEPICT_BROWSER` names a program to open the page with, in place of the
  system's browser. The page's address is also written to standard error.
- A browser may put a page to sleep that is long out of sight. Where no
  answer comes, bring it to the front.

</details>

<details><summary>More on privacy</summary>

- `zdepict mcp` listens on the loopback address (`127.0.0.1`) only, at a
  port of its own each time, and answers only requests whose path has a
  random token that it made when it started.
- The assistant gets what the tools return: names of chains, ligands and
  residues, counts, the file's title, and pictures, but not the coordinates.
  Where the assistant runs on someone's servers, these go there, so think
  before opening an unpublished structure with it.
- The tools can open any structure file that you can read. They write no
  file; a picture to keep is drawn with the command that `get_state` gives,
  or saved from the page.
- The page fetches from the network only what is asked for by its ID.

</details>
