# zdepict website

The site at <https://n283t.github.io/zdepict/> is built from this directory by a small Python script, as the zsasa site is. There is no Node toolchain.

| Path | Contents |
| --- | --- |
| `../docs/*.md` | The documentation pages: the repository's own docs, rendered as they are |
| `docs/` | Pages only the site has (Getting started, `docs/index.md`) |
| `src/index.html`, `src/examples.html`, `src/404.html` | Hand-written home, Examples and error pages |
| `src/assets/` | Stylesheet and script (`site.css`, `site.js`) |
| `templates/` | Shared page chrome and the docs page template |
| `static/` | Files copied to the site root as they are; `static/img/home/` holds the home page's pictures, `static/img/in-use/` the screenshots of the Examples page and `static/spin/` the structures that turn |
| `scripts/pictures.sh` | The commands that draw the home page's pictures and write its meshes |
| `scripts/archive.py` | Draws the whole PDB, times it and makes the wall of the home page |
| `scripts/screenshots.py` | Takes the screenshots of the viewer, n283t.dev and zmine |
| `scripts/check_site.py` | Checks the built site for broken links and missing pictures |
| `build.py` | The builder |

The builder also copies, unchanged, the logo files it uses from `../logos/`, the pictures the docs show from `../docs/`, and the viewer page `../docs/viewer.html` to `viewer/`.

## Build and preview

```bash
uv run website/build.py
uv run website/scripts/check_site.py
```

The site lives under `/zdepict/` on GitHub Pages, and every link in it is relative, so it can be previewed from any directory; to preview it under the same path:

```bash
mkdir -p .cache/serve && ln -sfn ../../website/dist .cache/serve/zdepict
python3 -m http.server 4321 --directory .cache/serve
# http://localhost:4321/zdepict/
```

The build fails on broken links, missing pictures and missing heading anchors in the docs. The sidebar order is the `NAV` list at the top of `build.py`; a new page must be added there.

## Docs pages

The docs are written for GitHub and read the same on the site. Their relative links are resolved from `docs/`: a link to another `.md` page becomes the site's page, a picture under `docs/` is copied to the site, `viewer.html` becomes the hosted viewer, and a link to anything else in the repository (`../scripts/gallery.sh`, `../logos`) goes to GitHub.

A page in `website/docs/` (only the site shows it) may write `{{icon NAME}}` for a ZBioKit line icon from `static/img/zbiokit/icons.svg`, which `brand/site/sync.py` in zbiokit-projects copies in; a list whose items start with one shows the icons in place of the bullets.

## Home page

`{{view ID|options}}` in `src/index.html` writes a link that opens the hosted viewer on an entry with options, in the viewer's link format (`docs/viewer.md`, Links), so every picture on the page opens on the same view.

The pictures are drawn by `scripts/pictures.sh` from local copies of the PDB archive, the Chemical Component Dictionary and AlphaFold DB models, then converted to WebP (`cwebp`) and, for the movie, re-encoded (`ffmpeg`). Every command the home page shows is in the script, and the time quoted for the thumbnails is the one it prints. To draw them again, from the repository root:

```bash
zig build -Doptimize=ReleaseFast
MMCIF_DIR=/path/to/mmCIF CCD_FILE=/path/to/components.cif.gz AFDB_DIR=/path/to/afdb \
  sh website/scripts/pictures.sh
```

The structures that turn are `--format spin-3d` meshes in `static/spin/`, with the two scripts that play them; `pictures.sh` writes both. A mesh and the scripts are of one version of zdepict: write them again together. `n283t-*.mesh` and their stills are those of the [n283t.dev](https://n283t.dev/en/formal/) repository (`scripts/render-formal.sh` there).

## Deploying

`.github/workflows/docs.yml` builds and checks the site on pull requests that touch it, and on pushes to `main` also deploys it to GitHub Pages. Pages must be enabled with GitHub Actions as its source (Settings, Pages, Build and deployment, Source: GitHub Actions).

## Artwork

The artwork page is built from another repository,
[zdepict-artwork](https://github.com/N283T/zdepict-artwork): its `artwork.md`
has the captions, and each `##` heading there is a section of the page. The
build looks for a checkout in `website/artwork/` (the Docs workflow makes one;
it is not in git) and then beside this repository. With neither, the page is
`docs/artwork.md`, which only says where the pieces are.

That repository holds small JPEGs. The site shows better pictures, and the
films, when `website/artwork-web/` has them (not in git either): `thumb/` for
the grid, `full/` behind it and `film/`. The workflow fetches them from
`zdepict-artwork-web.zip` of the `artwork-2026-12` release here (the first
pieces) and from `<tag>-web.zip` of each release of zdepict-artwork. How to
make them and add a set is in that repository's README. A change there does not
start the workflow here: run it by hand.

    gh workflow run docs.yml

## Larger gallery pictures

`docs/gallery/` holds pictures 480 pixels wide. When `website/gallery-web/`
exists (not in git), a gallery picture opened on the site shows the one drawn
there, three times as wide. Redraw them whenever the gallery is redrawn, for
a new picture or for a change in how zdepict draws; a picture with none falls
back to the small one, and the build warns of it:

    GALLERY_LARGE=website/gallery-web scripts/gallery.sh
    (cd website/gallery-web && zip -r -0 ../../zdepict-gallery-web.zip .)
    gh release upload artwork-2026-12 zdepict-gallery-web.zip --clobber
