(() => {
  const root = document.documentElement;

  // Theme toggle. The initial theme is applied by an inline script in <head>.
  document.querySelector("[data-theme-toggle]")?.addEventListener("click", () => {
    const current = root.dataset.theme || "dark";
    const next = current === "dark" ? "light" : "dark";
    root.dataset.theme = next;
    try {
      localStorage.setItem("zdepict-theme", next);
    } catch {}
  });

  // Tabs.
  for (const el of document.querySelectorAll("[data-tabs]")) {
    const tabs = [...el.querySelectorAll(":scope > .tabs__list > [role=tab]")];
    const panels = [...el.querySelectorAll(":scope > .tabs__panel")];
    const select = (i, focus) => {
      tabs.forEach((t, k) => {
        t.setAttribute("aria-selected", String(k === i));
        t.tabIndex = k === i ? 0 : -1;
      });
      panels.forEach((p, k) => (p.hidden = k !== i));
      if (focus) tabs[i].focus();
    };
    tabs.forEach((t, i) => {
      t.addEventListener("click", () => select(i));
      t.addEventListener("keydown", (e) => {
        if (e.key === "ArrowRight") select((i + 1) % tabs.length, true);
        if (e.key === "ArrowLeft") select((i - 1 + tabs.length) % tabs.length, true);
      });
    });
  }

  // Copy buttons.
  for (const btn of document.querySelectorAll("[data-copy]")) {
    btn.addEventListener("click", async () => {
      const pre = btn.closest(".code")?.querySelector("pre");
      if (!pre) return;
      try {
        await navigator.clipboard.writeText(pre.innerText.replace(/\n$/, ""));
        btn.textContent = "Copied";
      } catch {
        btn.textContent = "Failed";
      }
      setTimeout(() => (btn.textContent = "Copy"), 1400);
    });
  }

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

  // Artwork: a tile opens a panel with what the piece shows and its files.
  const panel = document.getElementById("piece");
  const store = document.getElementById("art-data");
  if (panel && store && panel.showModal) {
    const pieces = JSON.parse(store.textContent);
    const at = new Map(pieces.map((p, i) => [p.id, i]));
    const $ = (name) => panel.querySelector(`[data-piece-${name}]`);
    let shown = -1;
    const show = (i) => {
      shown = (i + pieces.length) % pieces.length;
      const p = pieces[shown];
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
      $("size").textContent = `${p.width} × ${p.height} px`;
      $("png").href = p.png;
      const webp = $("webp");
      webp.href = p.full;
      webp.setAttribute("download", `${p.id}.webp`);
      const src = $("source");
      const note = $("note");
      src.hidden = !p.zip;
      note.textContent = "";
      if (p.zip) {
        src.href = p.zip;
        note.append("Source: the HTML page, its pictures and the commands that drew them, in ");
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
    document.querySelector(".wall__grid")?.addEventListener("click", (e) => {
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
      if (e.key === "ArrowLeft") show(shown - 1);
      if (e.key === "ArrowRight") show(shown + 1);
    });
    panel.addEventListener("close", () => {
      history.replaceState(null, "", location.pathname + location.search);
    });
    const first = at.get(decodeURIComponent(location.hash.slice(1)));
    if (first !== undefined) show(first);
  }

  // Docs: a picture opens larger over the page instead of leaving it.
  const zoom = document.getElementById("zoom");
  if (zoom && zoom.showModal) {
    const isPicture = (url) => /\.(png|jpe?g|webp|svg|gif)$/i.test(url.split(/[?#]/)[0]);
    // A picture inside a link to something else (a page, the viewer) keeps its link.
    const shots = [...document.querySelectorAll(".prose img")].filter((img) => {
      const a = img.closest("a");
      return !a || isPicture(a.getAttribute("href") || "");
    });
    const big = zoom.querySelector("[data-zoom-img]");
    const cap = zoom.querySelector("[data-zoom-cap]");
    const sizeNote = zoom.querySelector("[data-zoom-size]");
    const view = zoom.querySelector("[data-zoom-view]");
    let at = 0;
    const open = (i) => {
      at = (i + shots.length) % shots.length;
      const img = shots[at];
      const a = img.closest("a");
      const small = a ? a.href : img.currentSrc || img.src;
      const large = img.dataset.large;
      // The page's own picture at once, the larger one when it has loaded.
      big.src = small;
      if (large) {
        const next = new Image();
        next.onload = () => {
          if (shots[at] === img) big.src = large;
        };
        next.src = large;
      }
      sizeNote.hidden = !large;
      big.classList.toggle("zoom--large", Boolean(large));
      big.alt = img.alt;
      cap.textContent = img.alt;
      // A caption that is an entry and its options opens in the viewer.
      const m = /^(?:([0-9][a-z0-9]{3})|([A-Za-z0-9]{1,3}|[A-Za-z0-9]{5})\.cif)(?: (.+))?$/.exec(img.alt);
      const home = document.querySelector(".nav__viewer");
      view.hidden = !(m && home) || /(^| )-[ot] /.test(` ${m[3] || ""}`);
      if (!view.hidden) {
        const id = m[1] || `ccd:${m[2]}`;
        view.href = `${home.href}#id=${id}${m[3] ? `&args=${encodeURIComponent(m[3])}` : ""}`;
      }
      if (!zoom.open) zoom.showModal();
    };
    shots.forEach((img, i) => {
      img.classList.add("zoomable");
      (img.closest("a") || img).addEventListener("click", (e) => {
        if (e.metaKey || e.ctrlKey || e.shiftKey) return;
        e.preventDefault();
        open(i);
      });
    });
    zoom.addEventListener("click", (e) => {
      if (e.target !== big && !e.target.closest("figcaption")) zoom.close();
    });
    zoom.addEventListener("keydown", (e) => {
      if (e.key === "ArrowLeft") open(at - 1);
      if (e.key === "ArrowRight") open(at + 1);
    });
  }

  // Docs: mobile sidebar.
  const menu = document.querySelector("[data-menu]");
  menu?.addEventListener("click", () => {
    const open = document.body.classList.toggle("menu-open");
    menu.setAttribute("aria-expanded", String(open));
  });

  // Docs: table-of-contents scroll spy.
  const links = [...document.querySelectorAll(".toc a")];
  if (links.length) {
    const heads = links.map((a) => document.getElementById(decodeURIComponent(a.hash.slice(1))));
    const spy = () => {
      let on = 0;
      heads.forEach((h, i) => {
        if (h && h.getBoundingClientRect().top < 120) on = i;
      });
      links.forEach((a, i) => a.classList.toggle("on", i === on));
    };
    document.addEventListener("scroll", spy, { passive: true });
    spy();
  }
})();
