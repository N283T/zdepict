// <zdepict-spin>: a structure turning in 3D, from the frames that
// `zdepict --format spin` writes, the shapes that `--format spin-svg` does
// or the solid geometry of `--format spin-3d`. Written by zdepict; MIT
// licensed like it.
//
//   <script src="zdepict-spin.js" defer></script>
//   <zdepict-spin src="4hhb-###.webp" step="5" fine="45" alt="Haemoglobin"></zdepict-spin>
//   <zdepict-spin src="4hhb.json" alt="Haemoglobin"></zdepict-spin>
//   <zdepict-spin src="4hhb.mesh" alt="Haemoglobin"></zdepict-spin>
//
// Attributes:
//   src     where the frames are; the run of # is the frame's angle in
//           degrees, 0 to 359, padded with zeros to as many digits.
//           Without a # it is the file of shapes or the mesh, which may
//           instead be inside the element: shapes in a <script
//           type="application/json">, a mesh as base64 in a <script
//           type="application/octet-stream">
//   step    degrees between frames (default 5); for frames only
//   fine    degrees to either side of 0 that have a frame for every
//           degree (default 0): the rock and the pointer stay within
//           them; for frames only
//   idle    what it does by itself: rock (default), turn or still
//   swing   degrees to either side that it rocks (default 30)
//   period  seconds of one rock, or of one turn (default 9; 40 for turn)
//   follow  degrees it turns toward the pointer over it (default 40; 0
//           for none)
//   drag    "off" to stop a drag from turning it
//   alt     what it shows, for those who cannot see it
//
// What else is inside the element, such as an <img> of the structure, is seen
// until the structure is drawn, and stays where it cannot be.
//
// Angle 0 is the view zdepict drew; it turns about the vertical axis.
// Between two frames the nearer one fades into the other, so a slow turn
// does not step; shapes and meshes are drawn at the very angle. It rests on
// angle 0 for those who ask for reduced motion, and stops while it is out of
// sight. Taken out of the page it lets go of all it holds, and starts anew if
// it is put back. A mesh is drawn with WebGL 2 by zdepict-spin-3d.js, which is loaded
// from beside this script when there is one to draw.
(() => {
  if (customElements.get("zdepict-spin")) return;

  const here = (document.currentScript && document.currentScript.src) || document.baseURI;
  let solidLoaded = null;
  // What draws meshes, loaded once.
  const solids = () => {
    solidLoaded ||= globalThis.zdepictSolid ? Promise.resolve(globalThis.zdepictSolid) : new Promise((resolve, reject) => {
      const script = document.createElement("script");
      script.src = new URL("zdepict-spin-3d.js", here).href;
      script.onload = () => resolve(globalThis.zdepictSolid);
      script.onerror = () => reject(new Error(`cannot load ${script.src}`));
      document.head.append(script);
    });
    return solidLoaded;
  };

  const number = (el, name, fallback) => {
    const v = parseFloat(el.getAttribute(name));
    return Number.isFinite(v) ? v : fallback;
  };
  const wrap = (deg) => ((deg % 360) + 360) % 360;

  // What the page put in `el` to be seen until the structure is: with what
  // that is drawn on, hides all else in `el`; with nothing, brings it back.
  // It keeps its place, since it may be what gives `el` its height.
  const covering = (el) => {
    const were = new Map();
    return (...own) => {
      if (own.length === 0) {
        for (const [one, was] of were) one.style.setProperty("visibility", ...was);
        were.clear();
        return;
      }
      for (const one of el.children) {
        if (own.includes(one) || were.has(one)) continue;
        were.set(one, [one.style.getPropertyValue("visibility"), one.style.getPropertyPriority("visibility")]);
        one.style.setProperty("visibility", "hidden");
      }
    };
  };

  // The frames of `el`, two images laid over each other.
  const frames = (el, cover) => {
    const step = Math.min(360, Math.max(1, Math.round(number(el, "step", 5))));
    const fine = Math.min(180, Math.max(0, Math.round(number(el, "fine", 0))));
    const pattern = el.getAttribute("src") || "";
    const url = (deg) => pattern.replace(/#+/, (run) => String(deg).padStart(run.length, "0"));
    // The angles that have a frame.
    const angles = [];
    for (let d = 0; d < 360; d++) {
      if (d % step === 0 || Math.min(d, 360 - d) <= fine) angles.push(d);
    }

    const layer = (opacity) => {
      const img = document.createElement("img");
      img.alt = "";
      img.draggable = false;
      img.decoding = "async";
      Object.assign(img.style, { position: "absolute", inset: "0", width: "100%", height: "100%", objectFit: "contain", opacity, pointerEvents: "none" });
      el.append(img);
      return img;
    };
    const back = layer("1"), front = layer("0");
    let over = false;
    back.addEventListener("load", () => { if (!over) cover(back, front); });

    // Frames are fetched nearest to the first view first, once in sight.
    const images = new Map();
    const load = (deg) => {
      if (images.has(deg)) return null;
      const img = new Image();
      img.decoding = "async";
      images.set(deg, img);
      img.src = url(deg);
      return img;
    };
    const first = load(0);
    first.addEventListener("load", () => {
      if (!el.style.aspectRatio && first.naturalWidth) el.style.aspectRatio = `${first.naturalWidth} / ${first.naturalHeight}`;
      show(0);
    });
    const loadAll = () => {
      const order = [...angles].sort((a, b) => Math.min(a, 360 - a) - Math.min(b, 360 - b));
      let k = 0;
      const next = () => {
        if (over) return;
        for (let n = 0; n < 6 && k < order.length; n++) {
          const img = load(order[k++]);
          if (img) img.addEventListener("load", next, { once: true }), img.addEventListener("error", next, { once: true });
          else n--;
        }
      };
      next();
    };
    const loaded = (deg) => {
      const img = images.get(deg);
      return img && img.complete && img.naturalWidth > 0;
    };
    // The loaded frames on either side of `deg`, and how far it is from
    // the first to the second.
    const around = (deg) => {
      let below = -1, above = -1, gapBelow = 0, gapAbove = 0;
      for (let d = 0; d < 360; d++) {
        if (below < 0 && loaded(wrap(Math.floor(deg) - d))) { below = wrap(Math.floor(deg) - d); gapBelow = deg - (Math.floor(deg) - d); }
        if (above < 0 && loaded(wrap(Math.floor(deg) + 1 + d))) { above = wrap(Math.floor(deg) + 1 + d); gapAbove = Math.floor(deg) + 1 + d - deg; }
        if (below >= 0 && above >= 0) break;
      }
      return { below, above, t: gapBelow / (gapBelow + gapAbove) };
    };

    const show = (deg) => {
      const { below, above, t } = around(wrap(deg));
      if (below < 0) return;
      if (back.dataset.d !== String(below)) { back.src = images.get(below).src; back.dataset.d = below; }
      if (above !== below) {
        if (front.dataset.d !== String(above)) { front.src = images.get(above).src; front.dataset.d = above; }
        front.style.opacity = t.toFixed(3);
      } else front.style.opacity = "0";
    };
    const gone = () => {
      over = true;
      back.remove();
      front.remove();
      cover();
    };
    return { show, ready: loadAll, rest: () => {}, gone };
  };

  // The shapes or the mesh of `el`, drawn as they are read: from the script
  // `inside` it, or else from its `src`.
  const drawn = (el, inside, angleNow, cover) => {
    let made = null, seen = false, over = false;
    const show = (deg) => { if (made) made.show(deg); };
    // Also at its new size, though nothing turns it.
    const resized = new ResizeObserver(() => { if (seen) show(angleNow()); });
    const read = async () => {
      if (inside && inside.type === "application/json") return shapes(el, JSON.parse(inside.textContent), cover);
      let bytes;
      if (inside) {
        bytes = Uint8Array.from(atob(inside.textContent), (c) => c.charCodeAt(0));
      } else {
        const src = el.getAttribute("src") || "";
        // Both are needed: neither waits for the other.
        if (/\.mesh(\?|$)/.test(src)) solids().catch(() => {});
        const answer = await fetch(src);
        if (!answer.ok) throw new Error(`${answer.url}: ${answer.status}`);
        bytes = new Uint8Array(await answer.arrayBuffer());
      }
      // Some servers have the browser unzip it already.
      if (bytes[0] === 0x1f && bytes[1] === 0x8b) {
        const plain = new Blob([bytes]).stream().pipeThrough(new DecompressionStream("gzip"));
        bytes = new Uint8Array(await new Response(plain).arrayBuffer());
      }
      if (new TextDecoder().decode(bytes.subarray(0, 23)) === '{"zdepict":1,"solid":1,') return (await solids()).open(el, bytes, cover);
      return shapes(el, JSON.parse(new TextDecoder().decode(bytes)), cover);
    };
    read().then((one) => {
      // Taken out of the page while it was read.
      if (over) return one.gone();
      made = one;
      if (!el.style.aspectRatio) el.style.aspectRatio = `${one.size[0]} / ${one.size[1]}`;
      resized.observe(el);
      if (seen) show(angleNow());
    }).catch((error) => console.error("zdepict-spin:", error));
    return {
      show,
      ready: () => { seen = true; },
      rest: () => { seen = false; if (made && made.rest) made.rest(); },
      gone: () => {
        over = true;
        seen = false;
        resized.disconnect();
        if (made) made.gone();
        made = null;
      },
    };
  };

  // The shapes of `file`, painted on a canvas as src/svg.zig of zdepict
  // paints them in an SVG: far to near, each over what lies behind it, fading
  // to white with depth. src/shapes.zig says how they are written.
  const shapes = (el, file, cover) => {
    if (file.zdepict !== 1) throw new Error("not the shapes of this zdepict-spin.js");
    const canvas = document.createElement("canvas");
    Object.assign(canvas.style, { position: "absolute", inset: "0", width: "100%", height: "100%", pointerEvents: "none" });
    el.append(canvas);
    const paint = painter(canvas, canvas.getContext("2d"), file);
    return {
      size: file.size,
      show: (deg) => { paint(deg); cover(canvas); },
      gone: () => { canvas.remove(); cover(); },
    };
  };

  const RIBBON = 0, TUBE = 1, INK = 2, BALL = 3;
  // How far over its segment ink is painted, and a cap under it, in
  // hundredths of an Angstrom.
  const NUDGE = 1;

  const painter = (canvas, g, file) => {
    const [width, height] = file.size, scale = file.scale / 100, middle = file.middle * 100;
    const [inner, outer] = file.lines, [fogged, inkFogged] = file.fog, light = file.light;
    const rgb = (hex) => [0, 2, 4].map((at) => parseInt(hex.slice(at, at + 2), 16));
    const palette = [...file.colors.map(rgb), rgb(file.ink)], ink = palette.length - 1;
    // What distance fades into.
    const paper = file.background ? rgb(file.background) : [255, 255, 255];
    // Colours by number, shade and fade, in steps too fine to see.
    const made = new Map();
    const colour = (index, shade, fog) => {
      const s = Math.round(shade * 100), f = Math.round(fog * 128), key = (index * 128 + s) * 256 + f;
      let css = made.get(key);
      if (!css) {
        css = `rgb(${palette[index].map((v, k) => Math.round((v * s) / 100 + (paper[k] - (v * s) / 100) * (f / 128))).join()})`;
        made.set(key, css);
      }
      return css;
    };

    const list = file.shapes.map((row, order) => {
      const kind = row[0], corners = [4, 2, 2, 1][kind], from = [6, 5, 1, 3][kind];
      const at = row.slice(from, from + 3 * corners), rest = row.slice(from + 3 * corners);
      const shape = { kind, order, corners, at, color: kind === INK ? ink : row[1], z: 0, seen: new Float64Array(2 * corners) };
      if (kind === RIBBON) { shape.lined = row[2]; shape.normal = row.slice(3, 6).map((v) => v / 100); }
      if (kind === TUBE) { shape.size = Math.max(row[2] * scale, 1); shape.strip = row[3]; shape.index = row[4]; }
      if (kind === BALL) shape.size = Math.max(row[2] * scale, 0.8);
      // The point whose depth it is painted at.
      const mean = (k) => { let sum = 0; for (let i = 0; i < corners; i++) sum += at[3 * i + k]; return sum / corners; };
      [shape.x, shape.deep] = rest.length ? [rest[0], rest[2]] : [mean(0), mean(2)];
      shape.nudge = rest.length ? (kind === INK ? NUDGE : -NUDGE) : 0;
      return shape;
    });
    const tubes = new Map();
    for (const one of list) if (one.kind === TUBE) tubes.set(`${one.strip}:${one.index}`, one);
    for (const one of tubes.values()) {
      one.before = tubes.get(`${one.strip}:${one.index - 1}`);
      one.after = tubes.get(`${one.strip}:${one.index + 1}`);
    }
    // What the outer line goes round, by the width of the stroke that is laid
    // under it. It shows for a whole line's width outside the shape, since
    // the shape's own line, painted over it, fades with depth.
    const widths = new Map();
    for (const one of list) {
      const wide = 2 * outer + (one.kind === TUBE ? one.size + inner : one.kind === BALL ? 2 * one.size + inner : 0);
      if (!widths.has(wide)) widths.set(wide, []);
      widths.get(wide).push(one);
    }

    // To the point `far` pixels along a line, or its end if that is nearer:
    // where a tube goes on, its outline is cut past the bend.
    const toward = (x, y, tx, ty, far, start) => {
      const long = Math.hypot(tx - x, ty - y), part = long > far ? far / long : 1;
      g[start ? "moveTo" : "lineTo"](x + (tx - x) * part, y + (ty - y) * part);
    };

    return (deg) => {
      const dense = window.devicePixelRatio || 1;
      const w = Math.round(canvas.clientWidth * dense), h = Math.round(canvas.clientHeight * dense);
      if (!w || !h) return;
      if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; }
      const fit = Math.min(w / width, h / height);
      g.setTransform(1, 0, 0, 1, 0, 0);
      g.clearRect(0, 0, w, h);
      g.setTransform(fit, 0, 0, fit, (w - fit * width) / 2, (h - fit * height) / 2);
      if (file.background) { g.fillStyle = `#${file.background}`; g.fillRect(0, 0, width, height); }

      const turn = (deg * Math.PI) / 180, c = Math.cos(turn), s = Math.sin(turn);
      let near = -Infinity, far = Infinity;
      for (const one of list) {
        const { at, seen } = one;
        for (let i = 0; i < one.corners; i++) {
          seen[2 * i] = width / 2 + (c * at[3 * i] + s * at[3 * i + 2]) * scale;
          seen[2 * i + 1] = height / 2 - (at[3 * i + 1] - middle) * scale;
        }
        one.z = c * one.deep - s * one.x + one.nudge;
        near = Math.max(near, one.z);
        far = Math.min(far, one.z);
      }
      // Nearly in order from the last picture, which makes it quick.
      list.sort((a, b) => a.z - b.z || a.order - b.order);

      g.lineJoin = g.lineCap = "round";
      // The heavier line round the whole, under everything.
      g.strokeStyle = colour(ink, 1, 0);
      for (const [wide, those] of widths) {
        g.lineWidth = wide;
        g.beginPath();
        for (const { seen, corners } of those) {
          g.moveTo(seen[0], seen[1]);
          if (corners === 1) g.lineTo(seen[0], seen[1]);
          for (let i = 1; i < corners; i++) g.lineTo(seen[2 * i], seen[2 * i + 1]);
          if (corners === 4) g.closePath();
        }
        g.stroke();
      }
      for (const one of list) {
        const q = one.seen, fog = near > far ? fogged * (1 - (one.z - far) / (near - far)) : 0;
        const line = colour(ink, 1, fog * inkFogged);
        g.beginPath();
        if (one.kind === RIBBON) {
          const [x, y, z] = one.normal, facing = c * z - s * x;
          const lit = (c * x + s * z) * light[0] + y * light[1] + facing * light[2];
          let shade = file.grazed + (1 - file.grazed) * Math.min(1, Math.max(0, facing < 0 ? -lit : lit));
          if (one.lined && facing < 0) shade *= file.inside;
          g.moveTo(q[0], q[1]);
          g.lineTo(q[2], q[3]);
          g.lineTo(q[4], q[5]);
          g.lineTo(q[6], q[7]);
          g.closePath();
          g.fillStyle = g.strokeStyle = colour(one.color, shade, fog);
          g.fill();
          g.lineWidth = 0.6;
          g.stroke();
          g.beginPath();
          g.moveTo(q[0], q[1]);
          g.lineTo(q[6], q[7]);
          g.moveTo(q[2], q[3]);
          g.lineTo(q[4], q[5]);
          g.strokeStyle = line;
          g.lineWidth = inner;
          g.stroke();
        } else if (one.kind === TUBE) {
          const { before, after } = one;
          if (before) toward(q[0], q[1], before.seen[0], before.seen[1], 2.5 * inner, true);
          g[before ? "lineTo" : "moveTo"](q[0], q[1]);
          g.lineTo(q[2], q[3]);
          if (after) toward(q[2], q[3], after.seen[2], after.seen[3], 2.5 * inner, false);
          g.lineCap = "butt";
          g.strokeStyle = line;
          g.lineWidth = one.size + 2 * inner;
          g.stroke();
          g.lineCap = "round";
          g.strokeStyle = colour(one.color, 1, fog);
          g.lineWidth = one.size;
          g.stroke();
        } else {
          g.strokeStyle = line;
          g.lineWidth = inner;
          if (one.kind === BALL) {
            g.arc(q[0], q[1], one.size, 0, 2 * Math.PI);
            g.fillStyle = colour(one.color, 1, fog);
            g.fill();
          } else {
            g.moveTo(q[0], q[1]);
            g.lineTo(q[2], q[3]);
          }
          g.stroke();
        }
      }
    };
  };

  class ZdepictSpin extends HTMLElement {
    connectedCallback() {
      // Only moved within the page: it goes on as it was.
      if (this._leave) return;
      // Ends every listener below when it leaves the page.
      const leaving = new AbortController(), { signal } = leaving;
      this.setAttribute("role", "img");
      if (this.hasAttribute("alt")) this.setAttribute("aria-label", this.getAttribute("alt"));
      Object.assign(this.style, { position: "relative", display: this.style.display || "block", touchAction: "pan-y", userSelect: "none" });
      let angle = 0;
      // What draws: `show(degrees)`, `ready()` when it comes in sight,
      // `rest()` when it goes out of it and `gone()` when it is over.
      const inside = this.querySelector('script[type="application/json"], script[type="application/octet-stream"]');
      const cover = covering(this);
      const shaped = inside || !(this.getAttribute("src") || "").includes("#");
      const { show, ready, rest, gone } = shaped ? drawn(this, inside, () => angle, cover) : frames(this, cover);

      const still = matchMedia("(prefers-reduced-motion: reduce)");
      const idle = this.getAttribute("idle") || "rock";
      const swing = number(this, "swing", 30);
      const period = Math.max(0.5, number(this, "period", idle === "turn" ? 40 : 9));
      const follow = number(this, "follow", 40);
      const canDrag = this.getAttribute("drag") !== "off";

      let velocity = 0, pointer = null, drag = null, clock = 0, last = 0, frame = 0, seen = false;
      const wrapNear = (from, to) => from + ((((to - from) % 360) + 540) % 360 - 180);

      this.addEventListener("pointermove", (e) => {
        if (e.pointerType === "mouse") {
          const r = this.getBoundingClientRect();
          pointer = Math.max(-1, Math.min(1, ((e.clientX - r.left) / r.width - 0.5) * 2));
        }
        if (!drag) return;
        const dx = e.clientX - drag.x, dt = Math.max(1, e.timeStamp - drag.t);
        const turn = (dx / this.getBoundingClientRect().width) * 180;
        angle += turn;
        velocity = (turn / dt) * 16;
        drag.x = e.clientX;
        drag.t = e.timeStamp;
        wake();
      }, { signal });
      this.addEventListener("pointerleave", () => { pointer = null; }, { signal });
      if (canDrag) {
        this.style.cursor = "grab";
        this.addEventListener("pointerdown", (e) => {
          drag = { x: e.clientX, t: e.timeStamp };
          velocity = 0;
          this.style.cursor = "grabbing";
          this.setPointerCapture(e.pointerId);
        }, { signal });
        const release = () => { drag = null; this.style.cursor = "grab"; };
        this.addEventListener("pointerup", release, { signal });
        this.addEventListener("pointercancel", release, { signal });
      }

      const tick = (now) => {
        frame = 0;
        const dt = last ? Math.min(64, now - last) : 16;
        last = now;
        const moving = !still.matches;
        if (moving) clock += dt / 1000;
        if (!drag) {
          if (Math.abs(velocity) > 0.02) {
            angle += (velocity * dt) / 16;
            velocity *= Math.pow(0.94, dt / 16);
          } else {
            velocity = 0;
            let goal = 0;
            if (pointer !== null && follow) goal = pointer * follow;
            else if (moving && idle === "rock") goal = swing * Math.sin((clock * 2 * Math.PI) / period);
            if (moving && idle === "turn" && pointer === null) angle += (360 * dt) / 1000 / period;
            else angle += (wrapNear(angle, goal) - angle) * (1 - Math.pow(0.9, dt / 16));
          }
        }
        show(angle);
        if (seen && !document.hidden && (moving || drag || velocity || pointer !== null || Math.abs(wrapNear(angle, 0) - angle) > 0.05)) wake();
      };
      const wake = () => {
        if (!frame && seen) frame = requestAnimationFrame(tick);
      };
      this.addEventListener("pointerenter", wake, { signal });
      still.addEventListener?.("change", wake, { signal });
      document.addEventListener("visibilitychange", () => { last = 0; wake(); }, { signal });
      const sight = new IntersectionObserver((entries) => {
        seen = entries.some((e) => e.isIntersecting);
        if (seen) { ready(); last = 0; wake(); return; }
        // Not one picture more: it would count as in sight again.
        cancelAnimationFrame(frame);
        frame = 0;
        rest();
      });
      sight.observe(this);
      this._leave = () => {
        this._leave = null;
        seen = false;
        cancelAnimationFrame(frame);
        leaving.abort();
        sight.disconnect();
        gone();
      };
    }

    disconnectedCallback() {
      // An element that is moved is put back at once.
      queueMicrotask(() => { if (!this.isConnected && this._leave) this._leave(); });
    }
  }
  customElements.define("zdepict-spin", ZdepictSpin);
})();
