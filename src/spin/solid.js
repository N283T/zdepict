
// The solid spins of zdepict-spin.js: reads a mesh file, laid out as
// src/meshfile.zig of zdepict says, and has the painter above draw it.
globalThis.zdepictSolid = (() => {
  // The numbers of a file, already gunzipped, as the painter takes them.
  const read = (bytes) => {
    const end = bytes.indexOf(10);
    const file = JSON.parse(new TextDecoder().decode(bytes.subarray(0, end)));
    if (file.zdepict !== 1 || file.solid !== 1) throw new Error("not a mesh of this zdepict-spin-3d.js");
    let at = end + 1;
    const planes = (count) => {
      const out = new Uint32Array(count);
      for (let k = 0; k < 4; k++, at += count) for (let i = 0; i < count; i++) out[i] |= bytes[at + i] << (8 * k);
      return out;
    };
    const stream = (count, ring) => {
      const folded = planes(count), out = new Int32Array(count);
      for (let i = 0; i < count; i++) {
        const foretold = i === 0 ? 0 : ring === 0 || i <= ring ? out[i - 1] : out[i - 1] + out[i - ring] - out[i - ring - 1];
        out[i] = foretold + ((folded[i] >>> 1) ^ -(folded[i] & 1));
      }
      return out;
    };
    const kinds = [stream(file.kinds, 0), stream(file.kinds, 0)];
    // Elements of 24 bytes, as src/mesh.zig lays them out.
    const elements = (count) => {
      const buffer = new ArrayBuffer(24 * count);
      return { buffer, floats: new Float32Array(buffer), ints: new Int32Array(buffer), small: new Int8Array(buffer) };
    };
    const vertices = elements(file.vertices), spheres = elements(file.spheres);
    for (let k = 0; k < 7; k++) {
      const values = stream(file.vertices, k < 6 ? file.ring : 0);
      for (let i = 0; i < values.length; i++) {
        if (k < 3) vertices.floats[6 * i + k] = values[i] / file.units;
        else if (k < 6) vertices.small[24 * i + 9 + k] = values[i];
        else { vertices.ints[6 * i + 4] = kinds[0][values[i]]; vertices.ints[6 * i + 5] = kinds[1][values[i]]; }
      }
    }
    const indices = planes(file.corners);
    for (let i = 0, next = 0; i < indices.length; i++) {
      const back = indices[i];
      indices[i] = next - back;
      if (back === 0) next++;
    }
    for (let k = 0; k < 5; k++) {
      const values = stream(file.spheres, 0);
      for (let i = 0; i < values.length; i++) {
        if (k < 4) spheres.floats[6 * i + k] = values[i] / file.units;
        else { spheres.ints[6 * i + 4] = kinds[0][values[i]]; spheres.ints[6 * i + 5] = kinds[1][values[i]]; }
      }
    }
    return { file, mesh: { vertices: vertices.buffer, spheres: spheres.buffer, indices, vertexCount: file.corners, sphereCount: file.spheres } };
  };

  // A browser keeps only so many WebGL contexts and takes the oldest away:
  // before there are more than these, one that is out of sight is let go.
  const MOST = 6;
  const live = [];
  // How long, in milliseconds, one keeps up before it is drawn finer again.
  const SOON = 5000;

  // Draws the file `bytes` on a canvas in `el`: `show(degrees)`, `rest()`
  // when it goes out of sight, and `gone()` when it is not to draw again.
  // `cover(canvas)` hides what else is in `el`, `cover()` brings it back.
  const open = (el, bytes, cover) => {
    const { file, mesh } = read(bytes), paint = file.paint, [width, height] = file.size;
    let canvas = null, g = null, starts = 0, seen = false;
    // The last picture asked for that is not drawn yet.
    let wanted = null, waiting = false;
    // How the graphics processor keeps up: whether it is done with the last
    // picture, and how many of the last ones took it too long. Then it is
    // given less to do: fewer samples, then fewer pixels.
    let fence = null, drawnAt = 0, late = false, drawn = 0, slow = 0, level = 0;
    // Once it has kept up for `patience` milliseconds since `changed` it is
    // given more again, a level at a time: what held it up may be over. Where
    // that soon proves too much, the next try waits twice as long.
    let changed = 0, raised = 0, patience = SOON;

    const release = () => {
      const lose = g && g.gl.getExtension("WEBGL_lose_context");
      if (canvas) canvas.remove();
      cover();
      if (live.includes(me)) live.splice(live.indexOf(me), 1);
      g = canvas = fence = null;
      if (lose) lose.loseContext();
    };
    const start = () => {
      if (starts > 4) return false;
      if (live.length >= MOST) { const other = live.find((one) => !one.seen()); if (other) other.release(); }
      const made = document.createElement("canvas");
      Object.assign(made.style, { position: "absolute", inset: "0", width: "100%", height: "100%", pointerEvents: "none" });
      const painter = zdepictGl.start(made, true);
      if (!painter) { starts = Infinity; console.error("zdepict-spin: this browser has no WebGL 2"); return false; }
      // Taken away by the browser: a few times it is set up again.
      made.addEventListener("webglcontextlost", () => {
        if (canvas !== made) return;
        starts++;
        const last = wanted;
        release();
        if (seen && last !== null) setTimeout(() => show(last), 500);
      });
      zdepictGl.upload(painter, mesh);
      canvas = made;
      g = painter;
      el.append(canvas);
      live.push(me);
      return true;
    };
    // After each 30 pictures, `slow` of them late.
    const pace = (now) => {
      // Drawn finer for a while and still in time: that was right.
      const soon = now - raised < 2 * SOON;
      if (!soon && raised > 0) { patience = SOON; raised = 0; }
      if (slow > 10) {
        if (level < 3) level++;
        if (soon && raised > 0) { patience = Math.min(2 * patience, 60 * SOON); raised = 0; }
        changed = now;
      } else if (slow > 2) {
        changed = now;
      } else if (level > 0 && now - changed >= patience) {
        level--;
        raised = changed = now;
      }
    };
    const finished = () => {
      if (!fence) return true;
      const gl = g.gl;
      if (gl.clientWaitSync(fence, 0, 0) === gl.TIMEOUT_EXPIRED) { late = true; return false; }
      gl.deleteSync(fence);
      fence = null;
      drawn++;
      if (late && performance.now() - drawnAt > 25) slow++;
      late = false;
      if (drawn >= 30) {
        pace(performance.now());
        drawn = slow = 0;
      }
      return true;
    };
    const again = () => { waiting = false; if (seen && wanted !== null) show(wanted); };
    const show = (deg) => {
      wanted = deg;
      seen = true;
      if (waiting) return;
      if (!g && !start()) return;
      if (!finished()) { waiting = true; requestAnimationFrame(again); return; }
      const dense = window.devicePixelRatio || 1;
      const most = Math.min(dense, 2) * [1, 1, 0.7, 0.5][level];
      const w = Math.round(el.clientWidth * most), h = Math.round(el.clientHeight * most);
      if (!w || !h) return;
      // The picture as it was asked for, as large as the element holds it.
      const fit = Math.min(w / width, h / height);
      const turn = (deg * Math.PI) / 180, c = Math.cos(turn), s = Math.sin(turn);
      zdepictGl.draw(g, {
        ...paint, width: w, height: h, samples: dense >= 2 || level > 0 ? 1 : 2,
        turn: new Float32Array([c, 0, s, 0, 1, 0, -s, 0, c]),
        scale: file.scale * fit, radius: file.radius, center: file.center,
        shift: [((2 * file.at[0] - width) * fit) / w, ((height - 2 * file.at[1]) * fit) / h],
        outline: paint.outline * fit, layers: file.layers,
      });
      cover(canvas);
      const gl = g.gl;
      fence = gl.fenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE, 0);
      gl.flush();
      drawnAt = performance.now();
    };
    const me = { seen: () => seen, release };
    const gone = () => {
      seen = false;
      wanted = null;
      starts = Infinity;
      release();
    };
    return { size: file.size, show, rest: () => { seen = false; }, gone };
  };

  return { open, read };
})();
