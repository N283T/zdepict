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
