// zdepict site: the scripts that are zdepict's own. The shared ones are in zbiokit.js.
(() => {
  // Movies on the home page load and play only while they are on screen, and
  // not at all for readers who ask for reduced motion (the poster stays).
  const movies = document.querySelectorAll("video[data-autoplay]");
  if (movies.length && !matchMedia("(prefers-reduced-motion: reduce)").matches) {
    const io = new IntersectionObserver(
      (entries) => {
        for (const e of entries) {
          if (e.isIntersecting) e.target.play().catch(() => {});
          else e.target.pause();
        }
      },
      { threshold: 0.25 },
    );
    movies.forEach((v) => io.observe(v));
  }

  // The viewer on the home page: a click on the picture, or on one of the links
  // under it, opens it in place. Without scripts they open its own page.
  const live = document.querySelector("[data-live]");
  if (live) {
    const links = document.querySelectorAll("[data-live-open]");
    const open = (e) => {
      if (e.metaKey || e.ctrlKey || e.shiftKey) return;
      e.preventDefault();
      const link = e.currentTarget;
      const frame = document.createElement("iframe");
      frame.src = link.href;
      frame.title = "zdepict viewer";
      live.replaceChildren(frame);
      for (const l of links) l.toggleAttribute("aria-current", l.href === link.href);
      live.scrollIntoView({ block: "nearest" });
    };
    live.querySelector("a").addEventListener("click", open);
    links.forEach((l) => l.addEventListener("click", open));
  }

  // The wall of the archive: a click opens the entry under the pointer.
  const wall = document.querySelector("[data-archive]");
  if (wall) {
    const columns = 40, rows = 16;
    const picture = wall.querySelector("img");
    const mark = document.createElement("span");
    mark.className = "archive__at";
    mark.hidden = true;
    const name = mark.appendChild(document.createElement("b"));
    wall.append(mark);
    let ids = null;
    const at = (e) => {
      const box = picture.getBoundingClientRect();
      const x = Math.floor(((e.clientX - box.left) / box.width) * columns);
      const y = Math.floor(((e.clientY - box.top) / box.height) * rows);
      const id = x >= 0 && x < columns && y >= 0 && y < rows && ids?.[y * columns + x];
      mark.hidden = !id;
      if (!id) return null;
      const w = picture.offsetWidth / columns, h = picture.offsetHeight / rows;
      Object.assign(mark.style, { left: `${x * w}px`, top: `${y * h}px`, width: `${w}px`, height: `${h}px` });
      name.textContent = id;
      return id;
    };
    new IntersectionObserver((entries, sight) => {
      if (!entries.some((e) => e.isIntersecting)) return;
      sight.disconnect();
      fetch(wall.dataset.archive).then((r) => r.json()).then((list) => { ids = list; }).catch(() => {});
    }).observe(wall);
    wall.addEventListener("pointermove", at);
    wall.addEventListener("pointerleave", () => { mark.hidden = true; });
    wall.addEventListener("click", (e) => {
      // From the keyboard there is no place in it: the link is followed.
      const id = e.detail && at(e);
      if (id) wall.href = `${wall.dataset.viewer}#id=${id}`;
    });
  }

  // Artwork: a tile opens a panel with what the piece shows and its files.
  const panel = document.getElementById("piece");
  const store = document.getElementById("art-data");
  if (panel && store && panel.showModal) {
    const pieces = JSON.parse(store.textContent);
    const at = new Map(pieces.map((p, i) => [p.id, i]));
    const $ = (name) => panel.querySelector(`[data-piece-${name}]`);
    let shown = -1;
    const film = $("film");
    const show = (i) => {
      shown = (i + pieces.length) % pieces.length;
      const p = pieces[shown];
      film.pause();
      film.removeAttribute("src");
      film.load();
      if (p.film) {
        film.poster = p.full;
        film.loop = !!p.loop;
        film.src = p.film;
      }
      $("screen").hidden = !p.film;
      $("full").hidden = !!p.film;
      const img = $("img");
      // The small picture at once, the full one when it has loaded.
      img.src = p.thumb;
      img.alt = p.title;
      const full = new Image();
      full.onload = () => {
        if (pieces[shown] === p) img.src = p.full;
      };
      full.src = p.full;
      $("full").href = p.full;
      $("title").textContent = p.title;
      $("kind").textContent = p.kind;
      $("structures").innerHTML = p.structures;
      $("options").textContent = p.options;
      panel.querySelector('[data-piece-row="structures"]').hidden = !p.structures;
      panel.querySelector('[data-piece-row="options"]').hidden = !p.options;
      $("size").textContent = `${p.width} × ${p.height} px${p.film ? `, ${Math.round(p.seconds)} s` : ""}`;
      const original = $("original");
      original.href = p.original;
      const type = p.original.split(".").pop().toUpperCase();
      original.textContent = type === "JPG" ? "Original JPG" : type;
      $("jpg").hidden = !!p.film || type === "JPG";
      $("webp").hidden = !!p.film;
      const webp = $("webp");
      webp.href = p.full;
      webp.setAttribute("download", `${p.id}.webp`);
      const src = $("source");
      const note = $("note");
      src.hidden = !p.zip;
      note.textContent = "";
      if (p.zip) {
        src.href = p.zip;
        note.append("Source: the working files, with the pages, pictures and commands, in ");
        note.append(Object.assign(document.createElement("code"), { textContent: p.zipname }));
        if (p.html) {
          note.append(" at ");
          note.append(Object.assign(document.createElement("code"), { textContent: p.html }));
        }
        note.append(".");
      }
      if (!panel.open) panel.showModal();
      history.replaceState(null, "", `#${p.id}`);
    };
    document.querySelector(".wall")?.addEventListener("click", (e) => {
      const tile = e.target.closest("[data-piece]");
      if (!tile || e.metaKey || e.ctrlKey || e.shiftKey) return;
      e.preventDefault();
      show(at.get(tile.dataset.piece));
    });
    // JPG is made here from the full-size picture; JPEG has no transparency,
    // so a see-through background becomes white.
    $("jpg").addEventListener("click", async () => {
      const p = pieces[shown];
      const img = new Image();
      img.src = p.full;
      await img.decode();
      const canvas = document.createElement("canvas");
      canvas.width = img.naturalWidth;
      canvas.height = img.naturalHeight;
      const ctx = canvas.getContext("2d");
      ctx.fillStyle = "#fff";
      ctx.fillRect(0, 0, canvas.width, canvas.height);
      ctx.drawImage(img, 0, 0);
      canvas.toBlob(
        (blob) => {
          const a = document.createElement("a");
          a.href = URL.createObjectURL(blob);
          a.download = `${p.id}.jpg`;
          a.click();
          setTimeout(() => URL.revokeObjectURL(a.href), 10000);
        },
        "image/jpeg",
        0.92,
      );
    });
    // A random piece, never the one already shown.
    const random = () => {
      let i = Math.floor(Math.random() * (pieces.length - 1));
      if (i >= shown && shown >= 0) i += 1;
      show(i);
    };
    document.querySelectorAll("[data-piece-random]").forEach((b) => b.addEventListener("click", random));
    $("prev").addEventListener("click", () => show(shown - 1));
    $("next").addEventListener("click", () => show(shown + 1));
    $("close").addEventListener("click", () => panel.close());
    panel.addEventListener("click", (e) => {
      if (e.target === panel) panel.close();
    });
    panel.addEventListener("keydown", (e) => {
      // In a film the arrows move through the film.
      if (e.target === film) return;
      if (e.key === "ArrowLeft") show(shown - 1);
      if (e.key === "ArrowRight") show(shown + 1);
    });
    panel.addEventListener("close", () => {
      film.pause();
      history.replaceState(null, "", location.pathname + location.search);
    });
    const first = at.get(decodeURIComponent(location.hash.slice(1)));
    if (first !== undefined) show(first);
  }

  // Docs: a picture whose caption is an entry and its options opens in the viewer. The shell's
  // picture zoom (zbiokit.js) shows data-view as "Open in the viewer".
  const home = document.querySelector(".nav__viewer");
  if (home) {
    for (const img of document.querySelectorAll(".prose img")) {
      const m = /^(?:([0-9][a-z0-9]{3})|([A-Za-z0-9]{1,3}|[A-Za-z0-9]{5})\.cif)(?: (.+))?$/.exec(img.alt);
      if (!m || /(^| )-[ot] /.test(` ${m[3] || ""}`)) continue;
      const id = m[1] || `ccd:${m[2]}`;
      img.dataset.view = `${home.href}#id=${id}${m[3] ? `&args=${encodeURIComponent(m[3])}` : ""}`;
    }
  }
})();
