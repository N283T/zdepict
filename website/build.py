# /// script
# requires-python = ">=3.12"
# dependencies = ["markdown-it-py>=3.0", "pygments>=2.17"]
# ///
"""Static site builder for the zdepict website.

Renders the hand-written landing page and the Markdown docs into ``website/dist``.

    uv run website/build.py

The docs are the repository's own ``docs/*.md``, written for GitHub, plus the
pages in ``website/docs/``. Their links and pictures are relative to ``docs/``;
``resolve`` turns each into a link on the site, copies the pictures it names,
and sends a link to anything else in the repository to GitHub.
"""

from __future__ import annotations

import glob
import html
import json
import posixpath
import re
import shutil
import sys
from dataclasses import dataclass, field
from pathlib import Path
from urllib.parse import quote

from markdown_it import MarkdownIt
from markdown_it.token import Token
from pygments import highlight
from pygments.formatters import HtmlFormatter
from pygments.lexers import TextLexer, get_lexer_by_name
from pygments.util import ClassNotFound

WEB = Path(__file__).resolve().parent
REPO = WEB.parent
REPO_DOCS = REPO / "docs"
WEB_DOCS = WEB / "docs"
STATIC = WEB / "static"
SRC = WEB / "src"
TEMPLATES = WEB / "templates"
DIST = WEB / "dist"
# The artwork lives in a repository of its own, zdepict-artwork: checked out at
# website/artwork by the Docs workflow, or beside this repository. Without it
# the artwork page is docs/artwork.md, which says where the pieces are.
ARTWORK_PLACES = (WEB / "artwork", REPO.parent / "zdepict-artwork")
# Optional: the artwork pictures and films made from the originals by that
# repository's scripts/web_pictures.py (fetched by the Docs workflow).
ARTWORK_WEB = WEB / "artwork-web"
# Optional: the gallery's pictures drawn larger by scripts/gallery.sh with
# GALLERY_LARGE (not in git; the Docs workflow fetches them).
GALLERY_WEB = WEB / "gallery-web"
# Gallery pictures that have no larger one on purpose: drawn large already,
# or showing the lines at their small size.
GALLERY_SMALL_ONLY = {
    "addon-chimerax-hatch.png",
    "addon-chimerax-panel.png",
    "figure-same-scale.png",
    "view-scale-lines.png",
}
GALLERY_IMG = re.compile(r'(<img\b[^>]*\bsrc="[^"]*docs/gallery/([^"/]+\.png)")')
# Files of the pieces that name their release in pieces.json, and of the older
# ones, which are in two releases of this repository.
ARTWORK_RELEASES = "https://github.com/N283T/zdepict-artwork/releases/download"
ARTWORK_ORIGINALS = (
    "https://github.com/N283T/zdepict/releases/download/artwork-originals"
)
ARTWORK_SOURCES = "https://github.com/N283T/zdepict/releases/download/artwork-2026-12"

SITE_URL = "https://n283t.github.io/zdepict/"
BASE_PATH = "/zdepict/"  # prefix the deployed site lives under (the 404 page uses it)
GITHUB = "https://github.com/N283T/zdepict"

# The viewer page, checked in by the program (`zdepict --format html`), is
# served at viewer/.
VIEWER = REPO_DOCS / "viewer.html"

# Sidebar: (group label, [doc id, ...]). A doc id names docs/<id>.md, or
# website/docs/<id>.md; "index" is the docs landing page.
NAV: list[tuple[str, list[str]]] = [
    ("Start", ["index"]),
    ("Command line", ["cli", "styles", "selections", "looks", "view", "formats"]),
    ("Reference", ["viewer", "mcp", "addons", "python", "notes"]),
    ("Pictures", ["gallery", "art", "artwork"]),
]
LABELS = {
    "index": "Getting started",
    "cli": "Input and running",
    "art": "Posters",
    "mcp": "AI assistant",
    "addons": "ChimeraX and PyMOL",
    "python": "Python",
}

# Sections that left docs/cli.md for a page of their own: old anchor -> (page,
# anchor). A link to docs/cli/#<old anchor> is sent on by a script on that page.
MOVED_FROM_CLI = {
    "styles": ("styles", ""),
    "selections": ("selections", "selections"),
    "colours": ("selections", "colours"),
    "labels": ("view", "labels"),
    "print-size": ("view", "print-size"),
    "figures": ("view", "figures"),
    "looks-png": ("looks", ""),
    "view": ("view", "view"),
    "where-atoms-are": ("view", "where-atoms-are"),
    "movies": ("formats", "movies"),
    "on-a-web-page": ("formats", "on-a-web-page"),
    "as-sharp-as-an-svg": ("formats", "as-sharp-as-an-svg"),
    "as-solid-as-the-viewer": ("formats", "as-solid-as-the-viewer"),
    "png-or-svg": ("formats", "png-or-svg"),
    "the-viewer-page": ("formats", "the-viewer-page"),
}

FRONTMATTER = re.compile(r"\A---\n(.*?)\n---\n", re.DOTALL)
# Inline code words up to this length never break inside; see code_inline.
INLINE_CODE_NOWRAP_MAX = 32
HEADING_ID = re.compile(r"\s*\{#([\w-]+)\}\s*$")
CODE_INCLUDE = re.compile(r"<!--code:([\w-]+)-->\n(.*?)<!--/code-->", re.DOTALL)
PLACEHOLDER = re.compile(r"\{\{([\w:/.#-]+)\}\}")
# {{view ID|options}}: a link to the hosted viewer that fetches ID and applies
# the options, in the viewer's link format (docs/viewer.md, Links).
VIEW = re.compile(r"\{\{view ([^|}]+)\|([^}]*)\}\}")
URL_ATTR = re.compile(r'\b(src|href)="([^"]*)"')
IMG_TAG = re.compile(r"<img\b(?![^>]*\bloading=)")
# {{icon NAME}} in a page of website/docs: a ZBioKit line icon from the sprite
# that the shell sync copies to static/img/zbiokit/icons.svg.
ICON = re.compile(r"\{\{icon ([\w-]+)\}\}")


@dataclass
class Page:
    doc_id: str
    source: Path
    group: str
    label: str = ""
    title: str = ""
    description: str = ""
    body: str = ""
    toc: list[tuple[str, str, str]] = field(default_factory=list)
    anchors: set[str] = field(default_factory=set)
    # (target doc id, fragment, original href) for every link to a heading.
    refs: list[tuple[str, str, str]] = field(default_factory=list)

    @property
    def path(self) -> str:
        """Site-relative URL path."""
        return "docs/" if self.doc_id == "index" else f"docs/{self.doc_id}/"

    @property
    def root(self) -> str:
        return "../" * self.path.count("/")

    @property
    def repo_path(self) -> str:
        return self.source.relative_to(REPO).as_posix()


def flat_nav() -> list[tuple[str, str]]:
    """(doc id, group label) in reading order."""
    return [(doc_id, group) for group, items in NAV for doc_id in items]


def find_source(doc_id: str) -> Path:
    for base in (WEB_DOCS, REPO_DOCS):
        path = base / f"{doc_id}.md"
        if path.exists():
            return path
    raise SystemExit(f"NAV lists '{doc_id}' but neither docs/ nor website/docs has it")


def slugify(text: str) -> str:
    """GitHub's heading slug, so the docs' own #links work on the site too."""
    return re.sub(r"[^\w\- ]", "", text.strip().lower()).replace(" ", "-")


def viewer_link(root: str, entry_id: str, args: str) -> str:
    """A link to the hosted viewer, as docs/viewer.md describes them.

    Both values are encoded as encodeURIComponent does; the & between them is
    written for an HTML attribute.
    """
    safe = "-_.!~*'()"
    link = f"{root}viewer/#id={quote(entry_id.strip(), safe=safe)}"
    if args.strip():
        link += f"&amp;args={quote(args.strip(), safe=safe)}"
    return link


def keep_words(highlighted: str) -> str:
    """Keep each word of highlighted code whole where the line wraps.

    The home page wraps long commands instead of scrolling them, and a browser
    would otherwise break `--height` after its hyphens.
    """
    parts = re.split(r"(<[^>]+>)", highlighted)
    return "".join(
        part
        if part.startswith("<")
        else re.sub(r"\S+", r'<span class="nw">\g<0></span>', part)
        for part in parts
    )


def render_code(code: str, lang: str, wrap: bool = False) -> str:
    try:
        lexer = get_lexer_by_name(lang)
    except ClassNotFound:
        lexer = TextLexer()
    body = highlight(code, lexer, HtmlFormatter(nowrap=True)).rstrip("\n")
    if wrap:
        body = keep_words(body)
    return (
        '<div class="code">'
        f'<div class="code__lang"><span>{html.escape(lang)}</span>'
        '<button class="copy" type="button" data-copy>Copy</button></div>'
        f"<pre><code>{body}</code></pre></div>\n"
    )


def make_markdown() -> MarkdownIt:
    md = MarkdownIt("commonmark", {"html": True}).enable(["table", "strikethrough"])

    def fence(self, tokens, idx, options, env):
        token = tokens[idx]
        return render_code(token.content, (token.info.strip().split() or ["text"])[0])

    def code_inline(self, tokens, idx, options, env):
        # Keep each option name whole (`--see-through` must not break at its
        # hyphens) and break only at spaces; a word too long for a line still
        # wraps.
        def word(match: re.Match[str]) -> str:
            text = html.escape(match.group())
            if len(match.group()) > INLINE_CODE_NOWRAP_MAX:
                return text
            return f'<span class="nw">{text}</span>'

        return f"<code>{re.sub(r'\S+', word, tokens[idx].content)}</code>"

    md.add_render_rule("fence", fence)
    md.add_render_rule("code_inline", code_inline)
    md.add_render_rule("table_open", lambda *_: '<div class="table"><table>\n')
    md.add_render_rule("table_close", lambda *_: "</table></div>\n")
    return md


def inline_text(inline: Token) -> str:
    return "".join(
        c.content for c in inline.children or [] if c.type in ("text", "code_inline")
    ).strip()


class Site:
    def __init__(self) -> None:
        self.md = make_markdown()
        self.pages: dict[str, Page] = {}
        for doc_id, group in flat_nav():
            self.pages[doc_id] = Page(doc_id, find_source(doc_id), group)
        # Each page by the path a doc links to it with: docs/<name>.md, for the
        # pages of website/docs too.
        self.by_link = {f"docs/{p.source.name}": p for p in self.pages.values()}
        listed = {p.source for p in self.pages.values()}
        for path in sorted([*REPO_DOCS.glob("*.md"), *WEB_DOCS.glob("*.md")]):
            if path not in listed:
                print(
                    f"warning: {path.relative_to(REPO)} is not in NAV and will not be built",
                    file=sys.stderr,
                )
        version = re.search(
            r'\.version = "([^"]+)"', (REPO / "build.zig.zon").read_text()
        )
        if version is None:
            raise SystemExit("build.zig.zon has no .version")
        self.version = version.group(1)
        self.errors: list[str] = []
        # Files of docs/ that pages show or link to, by repository path.
        self.media: set[str] = set()
        # The checkout of zdepict-artwork, and the files the artwork page
        # shows, by the path the site serves them at (artwork/...).
        self.artwork = next(
            (p for p in ARTWORK_PLACES if (p / "pieces.json").is_file()), None
        )
        self.artwork_files: dict[str, Path] = {}
        self.artwork_small: list[str] = []
        self.gallery_web: set[str] = set()
        self.gallery_missing: set[str] = set()

    # ----- links -----

    def resolve(self, href: str, page: Page) -> str:
        """Rewrite a link or picture URL of a doc to one relative to its page.

        Relative URLs are read from docs/, where the repository's docs are
        (website/docs pages are written as if they were there too).
        """
        href = html.unescape(href)
        if re.match(r"^[a-z][a-z0-9+.-]*:|^//", href):
            return html.escape(href)
        target, _, frag = href.partition("#")
        anchor = f"#{frag}" if frag else ""
        if not target:
            page.refs.append((page.doc_id, frag, href))
            return html.escape(href)
        if target.startswith("/"):
            self.errors.append(f"{page.doc_id}: site-absolute link {href}")
            return html.escape(href)
        path = posixpath.normpath(posixpath.join("docs", target))
        if other := self.by_link.get(path):
            if frag:
                page.refs.append((other.doc_id, frag, href))
            return page.root + other.path + anchor
        if path == VIEWER.relative_to(REPO).as_posix():
            return page.root + "viewer/" + anchor
        file = REPO / path
        if path.startswith("docs/") and file.is_file():
            self.media.add(path)
            return page.root + quote(path) + anchor
        if file.exists() and not path.startswith(".."):
            kind = "tree" if file.is_dir() else "blob"
            return f"{GITHUB}/{kind}/main/{quote(path)}{anchor}"
        self.errors.append(f"{page.doc_id}: broken link {href}")
        return html.escape(href)

    def rewrite_urls(self, body: str, page: Page) -> str:
        def sub(m: re.Match) -> str:
            attr, url = m.groups()
            return f'{attr}="{self.resolve(url, page)}"'

        body = URL_ATTR.sub(sub, body)

        # A gallery picture that has a larger one says where it is, for the
        # page to show when the picture is opened.
        def larger(m: re.Match) -> str:
            name = m.group(2)
            if not (GALLERY_WEB / name).is_file():
                if GALLERY_WEB.is_dir() and name not in GALLERY_SMALL_ONLY:
                    self.gallery_missing.add(name)
                return m.group(1)
            self.gallery_web.add(name)
            return f'{m.group(1)} data-large="{page.root}gallery-large/{quote(name)}"'

        body = GALLERY_IMG.sub(larger, body)
        # Pictures below the fold load as they come into view.
        return IMG_TAG.sub('<img loading="lazy" decoding="async"', body)

    # ----- docs -----

    def parse(self, page: Page) -> None:
        text = page.source.read_text()
        meta = m.group(1) if (m := FRONTMATTER.match(text)) else ""
        tokens = self.md.parse(FRONTMATTER.sub("", text), {})

        for i, token in enumerate(tokens):
            if token.type == "heading_open":
                inline = tokens[i + 1]
                custom = None
                if inline.children and inline.children[-1].type == "text":
                    last = inline.children[-1]
                    if m := HEADING_ID.search(last.content):
                        custom, last.content = m.group(1), last.content[: m.start()]
                text_ = inline_text(inline)
                if token.tag == "h1":
                    page.title = page.title or text_
                    continue
                slug = base = custom or slugify(text_)
                n = 0
                while slug in page.anchors:
                    n += 1
                    slug = f"{base}-{n}"
                page.anchors.add(slug)
                token.attrSet("id", slug)
                if token.tag in ("h2", "h3"):
                    page.toc.append((token.tag, slug, text_))
                link = Token("html_inline", "", 0)
                link.content = (
                    f'<a class="header-anchor" href="#{slug}" '
                    'aria-label="Link to this section">#</a>'
                )
                inline.children = [*(inline.children or []), link]
            elif token.type == "paragraph_open" and page.title and not page.description:
                page.description = inline_text(tokens[i + 1])[:200]

        body = self.md.renderer.render(tokens, self.md.options, {})
        page.body = self.rewrite_urls(body, page)
        page.body = ICON.sub(
            lambda m: (
                '<svg class="zb-icon" aria-hidden="true"><use href="'
                f'{page.root}img/zbiokit/icons.svg#zb-{m.group(1)}"/></svg>'
            ),
            page.body,
        )
        page.anchors |= set(re.findall(r'\bid="([^"]+)"', page.body))

        if m := re.search(r"^title:\s*[\"']?(.+?)[\"']?\s*$", meta, re.MULTILINE):
            page.title = m.group(1)
        page.label = LABELS.get(page.doc_id) or page.title

    def sidebar(self, current: Page | None, root: str | None = None) -> str:
        """The list of documentation pages; `root` is for a page that is not one."""
        if root is None:
            root = current.root
        out = []
        for group, items in NAV:
            out.append(
                f'<div class="side__group"><span class="label">{group}</span><ul>'
            )
            for doc_id in items:
                page = self.pages[doc_id]
                cur = ' aria-current="page"' if page is current else ""
                out.append(
                    f'<li><a href="{root}{page.path}"{cur}>{html.escape(page.label)}</a></li>'
                )
            out.append("</ul></div>")
        return "\n".join(out)

    def menu_panel(self, root: str, current: Page | None = None) -> str:
        """The phone menu of a page that has no documentation sidebar."""
        return (
            '<aside class="side side--menu" aria-label="Documentation">\n'
            f"{self.sidebar(current, root)}\n</aside>"
        )

    def fill(self, template: str, values: dict[str, str], root: str) -> str:
        def sub(m: re.Match) -> str:
            key = m.group(1)
            if key.startswith("doc:"):
                doc_id, _, anchor = key[4:].partition("#")
                return root + self.pages[doc_id].path + (f"#{anchor}" if anchor else "")
            return values[key]

        template = VIEW.sub(
            lambda m: viewer_link(root, m.group(1), m.group(2)), template
        )
        return PLACEHOLDER.sub(sub, template)

    def chrome(self, values: dict[str, str], root: str) -> dict[str, str]:
        """Shared head / nav / footer partials, filled for one page."""
        return {
            name: self.fill((TEMPLATES / f"{name}.html").read_text(), values, root)
            for name in ("head", "nav", "footer")
        }

    def nav_values(self, current: str) -> dict[str, str]:
        """aria-current for the top navigation: docs, examples, gallery, artwork."""
        return {
            f"{key}_current": ' aria-current="page"' if key == current else ""
            for key in ("docs", "examples", "gallery", "artwork")
        }

    def moved_script(self, page: Page) -> str:
        """Send a link to a section that left this page on to its new place."""
        moved = {}
        for old, (doc_id, anchor) in MOVED_FROM_CLI.items():
            other = self.pages[doc_id]
            if old in page.anchors or (anchor and anchor not in other.anchors):
                self.errors.append(f"MOVED_FROM_CLI: '{old}' is wrong")
            moved[old] = page.root + other.path + (f"#{anchor}" if anchor else "")
        return (
            f"<script>{{const to = {json.dumps(moved)}[location.hash.slice(1)];"
            "if (to) location.replace(to);}</script>\n"
        )

    def write_doc(self, page: Page) -> None:
        order = [doc_id for doc_id, _ in flat_nav()]
        index = order.index(page.doc_id)
        pager = []
        for cls, word, j in (
            ("prev", "Previous", index - 1),
            ("next", "Next", index + 1),
        ):
            if 0 <= j < len(order):
                other = self.pages[order[j]]
                pager.append(
                    f'<a class="{cls}" href="{page.root}{other.path}"><span class="label">{word}</span>'
                    f"<b>{html.escape(other.label)}</b></a>"
                )

        current = page.doc_id if page.doc_id in ("gallery", "artwork") else "docs"
        values = {
            "root": page.root,
            "version": self.version,
            "title": f"{page.label} · zdepict",
            "desc": html.escape(
                page.description or f"{page.title}: zdepict documentation."
            ),
            "menu_panel": "",
        } | self.nav_values(current)
        values |= self.chrome(values, page.root)
        values |= {
            "crumbs": f"<span>{page.group}</span><span>{html.escape(page.label)}</span>",
            "sidebar": self.sidebar(page),
            "content": (self.moved_script(page) if page.doc_id == "cli" else "")
            + page.body,
            "toc": "\n".join(
                f'<li><a class="d{tag[1]}" href="#{anchor}">{html.escape(text)}</a></li>'
                for tag, anchor, text in page.toc
            ),
            "pager": "".join(pager),
            "edit": f"{GITHUB}/blob/main/{page.repo_path}",
        }
        out_dir = DIST / page.path
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / "index.html").write_text(
            self.fill((TEMPLATES / "doc.html").read_text(), values, page.root)
        )

    # ----- the artwork page -----

    def artwork_file(self, repo: Path, name: str, kind: str, page: Page) -> str:
        """The URL of a piece's picture or film ("thumb", "full" or "film").

        website/artwork-web/ has them made from the original. Without it a
        picture is the small JPEG of the repository, and a film has no file.
        """
        web = f"{kind}/{name}.{'mp4' if kind == 'film' else 'webp'}"
        file = ARTWORK_WEB / web
        if not file.is_file():
            if kind == "film":
                return ""
            if kind == "thumb":
                self.artwork_small.append(name)
            file = next((repo / "artwork").glob(f"{glob.escape(name)}.*"))
            web = f"small/{file.name}"
        self.artwork_files[f"artwork/{web}"] = file
        return f"{page.root}artwork/{quote(web)}"

    def write_artwork(self, page: Page, repo: Path) -> None:
        """The artwork as walls of pictures, each opening a panel of details.

        artwork.md of zdepict-artwork is tables of pictures with captions under
        headings, which is what reads on GitHub. Here each heading is a section
        and the cells become tiles; the caption, the download and the source go
        into the panel a tile opens.
        """
        text = (repo / "artwork.md").read_text()
        info = json.loads((repo / "pieces.json").read_text())
        cell = re.compile(
            r'<td[^>]*><a href="[^"]+"><img src="artwork/([^"/]+)\.(?:jpg|png)" alt="[^"]*"></a>'
            r"<br><b>(.*?)</b><br>(.*?)</td>",
            re.DOTALL,
        )
        intro, *parts = re.split(r"(?m)^## ", text)
        pieces, contents, sections = [], [], []
        for part in parts:
            heading, body = part.split("\n", 1)
            cells = cell.findall(body)
            if len(cells) != body.count("<img "):
                self.errors.append(
                    f"artwork: a table cell under '{heading}' was not understood"
                )
            tiles = []
            for name, title, rest in cells:
                if name not in info:
                    self.errors.append(f"artwork: {name} is not in pieces.json")
                    continue
                piece = self.artwork_piece(repo, name, title, rest, info[name], page)
                pieces.append(piece)
                play = '<span class="tile__play">Film</span>' if "film" in piece else ""
                tiles.append(
                    f'      <li id="{name}"><a class="tile" href="{html.escape(piece["full"])}" data-piece="{name}">'
                    f'<img loading="lazy" decoding="async" src="{html.escape(piece["thumb"])}" width="{piece["width"]}" '
                    f'height="{piece["height"]}" alt="{title}">{play}<span class="tile__name">{title}</span></a></li>'
                )
            slug = "in-" + slugify(heading)
            label = html.escape(heading)
            contents.append(
                f'    <li><a href="#{slug}">{label} <span>{len(tiles)}</span></a></li>'
            )
            grid = (
                "wall__grid wall__grid--films"
                if all("film" in p for p in pieces[-len(tiles) :])
                else "wall__grid"
            )
            sections.append(
                f'  <section class="wall__part" aria-labelledby="{slug}">\n'
                f'    <h2 id="{slug}">{label}</h2>\n'
                f'    <ul class="{grid}">\n'
                + "\n".join(tiles)
                + "\n    </ul>\n  </section>"
            )

        # The note on who made the pieces is shown above the walls instead.
        intro = re.sub(r"(?m)^> .*\n?", "", intro.split("\n", 1)[1])
        values = {
            "root": page.root,
            "version": self.version,
            "title": "Artwork · zdepict",
            "desc": f"{len(pieces)} films, posters, covers, stickers and other pieces made with zdepict.",
            "menu_panel": self.menu_panel(page.root, page),
        } | self.nav_values("artwork")
        values |= self.chrome(values, page.root)
        values |= {
            "count": str(len(pieces)),
            "contents": "\n".join(contents),
            "sections": "\n".join(sections),
            "about": self.md.render(intro),
            # "</" must not end the script element early.
            "data": json.dumps(pieces, ensure_ascii=False).replace("</", "<\\/"),
        }
        out_dir = DIST / page.path
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / "index.html").write_text(
            self.fill((TEMPLATES / "artwork.html").read_text(), values, page.root)
        )

    def artwork_piece(
        self, repo: Path, name: str, title: str, rest: str, info: dict, page: Page
    ) -> dict:
        """What the panel of the artwork page shows of one piece."""
        kind, *lines = rest.split("<br>")
        structures = options = ""
        for line in lines:
            inner = re.sub(r"</?sub>", "", line).strip()
            if inner.startswith("<code>"):
                options = re.sub(r"</?code>", "", inner)
            else:
                structures = inner
        piece = {
            "id": name,
            "title": html.unescape(title),
            "kind": html.unescape(re.sub(r"<[^>]+>", "", kind).strip()),
            "structures": html.unescape(structures),
            "options": html.unescape(options),
            "thumb": self.artwork_file(repo, name, "thumb", page),
            "full": self.artwork_file(repo, name, "full", page),
            "width": info["width"],
            "height": info["height"],
        }
        # The original is too large for the site: it is a release asset.
        if release := info.get("release"):
            piece["original"] = f"{ARTWORK_RELEASES}/{release}/{info['original']}"
            piece["zipname"] = f"{release}-sources.zip"
            piece["zip"] = f"{ARTWORK_RELEASES}/{release}/{piece['zipname']}"
            piece["html"] = info.get("source", "")
        else:
            piece["original"] = f"{ARTWORK_ORIGINALS}/{name}.png"
            if rnd := info.get("round"):
                piece["zipname"] = f"zdepict-artwork-sources-{rnd}.zip"
                piece["zip"] = f"{ARTWORK_SOURCES}/{piece['zipname']}"
                piece["html"] = info.get("html", "")
        if info.get("film"):
            piece["film"] = (
                self.artwork_file(repo, name, "film", page) or piece["original"]
            )
            piece["seconds"] = info["seconds"]
            if info.get("loop"):
                piece["loop"] = True
        return piece

    def write_page(
        self, source: str, path: str, title: str, desc: str, current: str = ""
    ) -> None:
        """A hand-written page of website/src, served at `path` ("" is the home page)."""
        root = "../" * path.count("/") or "./"
        values = {
            "root": root,
            "version": self.version,
            "title": title,
            "desc": desc,
            "menu_panel": self.menu_panel(root),
        } | self.nav_values(current)
        values |= self.chrome(values, root)
        page = (SRC / source).read_text()
        page = CODE_INCLUDE.sub(
            lambda m: render_code(m.group(2), m.group(1), wrap=True), page
        )
        page = self.fill(page, values, root)
        written = {"", "viewer/", "examples/", *(p.path for p in self.pages.values())}
        for url in re.findall(
            r'\b(?:src|href|poster)="(?!https?:|#|mailto:)([^"#]*)', page
        ):
            local = posixpath.normpath(posixpath.join(path, url)) if url else "."
            local = "" if local == "." else local
            if f"{local}/" not in written and not (DIST / local).exists():
                self.errors.append(f"{source}: missing {url}")
        out_dir = DIST / path
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / "index.html").write_text(page)

    def write_pages(self) -> None:
        self.write_page(
            "index.html",
            "",
            "zdepict: pictures of molecular structures from the command line",
            "zdepict draws biomolecular structures and small molecules as PNG, "
            "SVG, movies and a self-contained HTML viewer. Written in Zig.",
        )
        self.write_page(
            "examples.html",
            "examples/",
            "Examples · zdepict",
            "Pages and tools that show structures with zdepict.",
            "examples",
        )

    def write_extras(self) -> None:
        """404 page (absolute paths: it is served from any depth) and sitemap."""
        values = {
            "root": BASE_PATH,
            "version": self.version,
            "title": "Page not found · zdepict",
            "desc": "Page not found.",
            "menu_panel": self.menu_panel(BASE_PATH),
        } | self.nav_values("")
        values |= self.chrome(values, BASE_PATH)
        page = self.fill((SRC / "404.html").read_text(), values, BASE_PATH)
        (DIST / "404.html").write_text(page)

        urls = [SITE_URL, SITE_URL + "examples/", SITE_URL + "viewer/"] + [
            SITE_URL + page.path for page in self.pages.values()
        ]
        entries = "".join(f"<url><loc>{html.escape(url)}</loc></url>" for url in urls)
        (DIST / "sitemap.xml").write_text(
            '<?xml version="1.0" encoding="UTF-8"?>'
            f'<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">{entries}</urlset>\n'
        )

    def build(self) -> None:
        if DIST.exists():
            shutil.rmtree(DIST)
        shutil.copytree(STATIC, DIST)
        shutil.copytree(SRC / "assets", DIST / "assets", dirs_exist_ok=True)
        (DIST / "viewer").mkdir()
        shutil.copyfile(VIEWER, DIST / "viewer" / "index.html")

        for page in self.pages.values():
            self.parse(page)
        for page in self.pages.values():
            for target, frag, href in page.refs:
                if frag not in self.pages[target].anchors:
                    self.errors.append(
                        f"{page.doc_id}: no heading '#{frag}' for link {href}"
                    )
        if self.errors:
            raise SystemExit("broken links:\n  " + "\n  ".join(self.errors))

        for path in sorted(self.media):
            dest = DIST / path
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(REPO / path, dest)
        for name in sorted(self.gallery_web):
            dest = DIST / "gallery-large" / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(GALLERY_WEB / name, dest)
        for page in self.pages.values():
            if page.doc_id == "artwork" and self.artwork:
                self.write_artwork(page, self.artwork)
            else:
                self.write_doc(page)
        for path, file in sorted(self.artwork_files.items()):
            dest = DIST / path
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(file, dest)
        self.write_pages()
        if self.errors:
            raise SystemExit("pages:\n  " + "\n  ".join(self.errors))
        self.write_extras()
        print(
            f"built {2 + len(self.pages)} pages and the viewer, "
            f"{len(self.media)} pictures from docs/ -> {DIST.relative_to(REPO)}"
        )
        if self.gallery_web:
            print(
                f"{len(self.gallery_web)} larger gallery pictures from website/gallery-web/"
            )
        if self.gallery_missing:
            # The larger pictures are a release asset, redrawn by hand: say
            # when the gallery has moved on without them (website/README.md).
            print(
                "::warning::no larger gallery picture for "
                + ", ".join(sorted(self.gallery_missing))
                + "; redraw zdepict-gallery-web.zip"
            )
        if self.artwork is None:
            print("::warning::no zdepict-artwork: the artwork page only links to it")
        elif self.artwork_small:
            print(
                f"::warning::{len(self.artwork_small)} pieces shown from the small "
                "pictures of zdepict-artwork; not in website/artwork-web/: "
                + ", ".join(self.artwork_small[:5])
            )


if __name__ == "__main__":
    Site().build()
