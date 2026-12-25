// Draws the 3D spins of zdepict-spin.js, which loads it from beside itself.
// Written by zdepict; MIT licensed like it.
// The picture zdepict draws with the graphics processor: the geometry of
// `mesh.zig` lit, shaded and inked by shaders that follow `paint.zig` step
// for step. The viewer (`viewer.html`) draws its moving view with it, and
// the <zdepict-spin> element a solid spin (`spin/solid.js`). It knows
// nothing of the page it is on: `draw` is told everything it needs.
const zdepictGl = (() => {
const TUNING = {
  toon: { ao: [0.30, 0.40, 0.42], from: 0.7, full: 1.5, idInk: 0.9, strength: 1, width: 1 },
  flat: { ao: [0.45, 0.60, 0.55], from: 0.25, full: 2.6, idInk: 1, strength: 1, width: 1 },
  soft: { ao: [0.40, 0.55, 0.55], from: 0, full: 0, idInk: 0, strength: 0, width: 1 },
  sketch: { ao: [0.35, 0.50, 0.50], from: 0.6, full: 1.4, idInk: 1, strength: 1, width: 1 },
  comic: { ao: [0.25, 0.40, 0.40], from: 0.5, full: 1.2, idInk: 1, strength: 1, width: 1.5 },
  hatch: { ao: [0.40, 0.60, 0.55], from: 0.6, full: 1.4, idInk: 1, strength: 1, width: 1 },
  blueprint: { ao: [0.30, 0.45, 0.45], from: 0.6, full: 1.4, idInk: 1, strength: 1, width: 0.9 },
  chalk: { ao: [0.30, 0.45, 0.45], from: 0.6, full: 1.4, idInk: 1, strength: 1, width: 1.4 },
  neon: { ao: [0.30, 0.45, 0.45], from: 0.6, full: 1.4, idInk: 1, strength: 1, width: 1 },
  cyber: { ao: [0.30, 0.45, 0.45], from: 0.6, full: 1.4, idInk: 1, strength: 1, width: 0.9 },
  sticker: { ao: [0.25, 0.35, 0.36], from: 0.7, full: 1.5, idInk: 1, strength: 1, width: 1.3 },
  silhouette: { ao: [0, 0, 0], from: 1e6, full: 2e6, idInk: 1, strength: 1, width: 1.2 },
  cutout: { ao: [0, 0, 0], from: 0.7, full: 1.5, idInk: 1, strength: 1, width: 3 },
  line: { ao: [0, 0, 0], from: 0.5, full: 1.2, idInk: 1, strength: 1, width: 1 },
  contour: { ao: [0, 0, 0], from: 0.7, full: 1.5, idInk: 1, strength: 1, width: 1 },
  papercut: { ao: [0, 0, 0], from: 0, full: 0, idInk: 0, strength: 0, width: 1 },
  stained: { ao: [0, 0, 0], from: 0.7, full: 1.5, idInk: 1, strength: 1, width: 2 },
  engraving: { ao: [0.40, 0.60, 0.55], from: 0.6, full: 1.4, idInk: 1, strength: 1, width: 0.8 },
  origami: { ao: [0, 0, 0], from: 0.7, full: 1.5, idInk: 1, strength: 0.75, width: 0.8 },
  wagara: { ao: [0.30, 0.45, 0.35], from: 0.7, full: 1.8, idInk: 1, strength: 1, width: 1 },
  // Drawn by the renderer alone, moving too.
  metal: { ao: [0.62, 0.85, 0.80], from: 0, full: 0, idInk: 0, strength: 0, width: 1 },
  glaze: { ao: [0.40, 0.55, 0.55], from: 0, full: 0, idInk: 0, strength: 0, width: 1 },
  lantern: { ao: [0.45, 0.40, 0.50], from: 0, full: 0, idInk: 0, strength: 0, width: 1 },
  velvet: { ao: [0.40, 0.55, 0.55], from: 0, full: 0, idInk: 0, strength: 0, width: 1 },
  gingerbread: { ao: [0.40, 0.55, 0.55], from: 0, full: 0, idInk: 0, strength: 0, width: 1 },
  knit: { ao: [0.40, 0.55, 0.55], from: 0, full: 0, idInk: 0, strength: 0, width: 1 },
  // Reads its light from the soft look, as ascii.zig does.
  ascii: { ao: [0.40, 0.55, 0.55], from: 0, full: 0, idInk: 0, strength: 0, width: 1 },
};
const LOOKS = ["toon", "flat", "soft", "sketch", "comic", "hatch", "blueprint", "chalk", "neon", "sticker", "silhouette", "cyber", "cutout", "line", "contour", "papercut", "stained", "engraving", "origami", "wagara"];
// The lines of `line` would not show on a dark page.
const PAPER = { line: [255, 255, 255], lantern: [0x0b, 0x0e, 0x18], gingerbread: [0xf3, 0xee, 0xe4], knit: [0xee, 0xe6, 0xd4], blueprint: [0x1c, 0x4a, 0x86], chalk: [0x26, 0x34, 0x2d], neon: [0x06, 0x07, 0x0f], cyber: [0x05, 0x0a, 0x16], hatch: [0xf4, 0xef, 0xe3], engraving: [0xf7, 0xf5, 0xec], ascii: [0x12, 0x14, 0x18] };
const PLAIN_INK = { sketch: [0x3a, 0x36, 0x33], hatch: [0x3a, 0x36, 0x33], comic: [0x12, 0x12, 0x16], blueprint: [0xee, 0xf4, 0xff], stained: [0x17, 0x17, 0x1b] };

const GLSL = {
  triangleVertex: `#version 300 es
layout(location=0) in vec3 aPosition;
layout(location=1) in vec4 aNormal;
layout(location=2) in vec4 aColor;
layout(location=3) in vec4 aId;
uniform mat3 uTurn;
uniform vec3 uScale;
uniform vec2 uShift;
out vec3 vNormal;
out vec3 vColor;
flat out vec4 vId;
out float vZ;
void main() {
  vec3 p = uTurn * aPosition;
  vNormal = uTurn * aNormal.xyz;
  vColor = aColor.rgb;
  vId = aId;
  vZ = p.z;
  gl_Position = vec4(p.xy * uScale.xy + uShift, -p.z * uScale.z, 1.0);
}`,
  triangleFragment: `#version 300 es
precision highp float;
in vec3 vNormal;
in vec3 vColor;
flat in vec4 vId;
in float vZ;
layout(location=0) out vec4 oAlbedo;
layout(location=1) out vec4 oId;
layout(location=2) out vec4 oNormal;
layout(location=3) out vec4 oDepth;
void main() {
  // Both faces show; the normal kept always points at the viewer.
  vec3 n = dot(vNormal, vNormal) > 1e-12 ? normalize(vNormal) : vec3(0.0, 0.0, 1.0);
  if (n.z < 0.0) n = -n;
  oAlbedo = vec4(vColor, 1.0);
  oId = vId;
  oNormal = vec4(n, vZ);
  oDepth = vec4(vZ, 0.0, 0.0, 1.0);
}`,
  sphereVertex: `#version 300 es
layout(location=0) in vec4 aSphere;
layout(location=2) in vec4 aColor;
layout(location=3) in vec4 aId;
uniform mat3 uTurn;
uniform vec3 uScale;
uniform vec2 uShift;
out vec2 vLocal;
out vec3 vColor;
flat out vec4 vId;
flat out vec2 vDepth;
void main() {
  vec2 corner = vec2(float(gl_VertexID & 1), float(gl_VertexID >> 1)) * 2.0 - 1.0;
  vec3 c = uTurn * aSphere.xyz;
  vLocal = corner;
  vColor = aColor.rgb;
  vId = aId;
  vDepth = vec2(c.z, aSphere.w);
  gl_Position = vec4((c.xy + corner * aSphere.w) * uScale.xy + uShift, -c.z * uScale.z, 1.0);
}`,
  // A sphere is a square whose pixels work out their own depth and normal.
  sphereFragment: `#version 300 es
precision highp float;
in vec2 vLocal;
in vec3 vColor;
flat in vec4 vId;
flat in vec2 vDepth;
uniform vec3 uScale;
layout(location=0) out vec4 oAlbedo;
layout(location=1) out vec4 oId;
layout(location=2) out vec4 oNormal;
layout(location=3) out vec4 oDepth;
void main() {
  float d2 = dot(vLocal, vLocal);
  if (d2 > 1.0) discard;
  float dz = sqrt(1.0 - d2);
  float z = vDepth.x + dz * vDepth.y;
  gl_FragDepth = 0.5 - 0.5 * z * uScale.z;
  oAlbedo = vec4(vColor, 1.0);
  oId = vId;
  oNormal = vec4(vLocal, dz, z);
  oDepth = vec4(z, 0.0, 0.0, 1.0);
}`,
  screenVertex: `#version 300 es
void main() {
  gl_Position = vec4(float(gl_VertexID & 1) * 4.0 - 1.0, float(gl_VertexID >> 1) * 4.0 - 1.0, 0.0, 1.0);
}`,
  // Nearest and farthest depth that shows, eight by eight pixels at a time
  // until one pixel is left.
  rangeFragment: `#version 300 es
precision highp float;
uniform sampler2D uSource;
uniform sampler2D uAlbedo;
uniform int uFirst;
out vec4 oRange;
void main() {
  ivec2 base = ivec2(gl_FragCoord.xy) * 8;
  ivec2 size = textureSize(uSource, 0);
  float low = 1e30, high = -1e30;
  for (int y = 0; y < 8; y++) for (int x = 0; x < 8; x++) {
    ivec2 p = base + ivec2(x, y);
    if (p.x >= size.x || p.y >= size.y) continue;
    if (uFirst == 1) {
      if (texelFetch(uAlbedo, p, 0).a < 0.5) continue;
      float d = texelFetch(uSource, p, 0).r;
      low = min(low, d);
      high = max(high, d);
    } else {
      vec2 v = texelFetch(uSource, p, 0).rg;
      low = min(low, v.r);
      high = max(high, v.g);
    }
  }
  oRange = vec4(low, high, 0.0, 1.0);
}`,
  // The depth range of two pictures together: the pictures of glass fade
  // with depth as one picture would.
  unionFragment: `#version 300 es
precision highp float;
uniform sampler2D uA;
uniform sampler2D uB;
out vec4 oRange;
void main() {
  vec2 a = texelFetch(uA, ivec2(0), 0).rg, b = texelFetch(uB, ivec2(0), 0).rg;
  oRange = vec4(min(a.r, b.r), max(a.g, b.g), 0.0, 1.0);
}`,
  // One pass, across or down, of a Gaussian blur on a reduced copy of the
  // picture: of the depth with the background pushed to the far plane
  // (kept as its distance from that plane) and of what is covered, which
  // the first pass reads from the mipmaps of the geometry; or of a colour,
  // which it reads from the mipmaps of `uSource`.
  blurFragment: `#version 300 es
precision highp float;
uniform sampler2D uAlbedo;
uniform sampler2D uNormal;
uniform sampler2D uSource;
uniform sampler2D uRange;
uniform int uFirst;
uniform float uLevel;
uniform vec2 uInverse;
uniform vec2 uStep;
uniform float uSigma;
out vec4 oBlur;
void main() {
  vec2 uv = gl_FragCoord.xy * uInverse;
  vec2 range = texelFetch(uRange, ivec2(0), 0).rg;
  float zMin = range.r > range.g ? 0.0 : range.r;
  vec4 sum = vec4(0.0);
  float total = 0.0;
  for (int k = -9; k <= 9; k++) {
    float weight = exp(-0.5 * float(k * k) / (uSigma * uSigma));
    vec2 at = uv + float(k) * uStep;
    vec4 value;
    if (uFirst == 1) {
      float cover = textureLod(uAlbedo, at, uLevel).a;
      value = vec4(textureLod(uNormal, at, uLevel).a - cover * zMin, cover, 0.0, 1.0);
    } else if (uFirst == 2) {
      value = textureLod(uSource, at, uLevel);
    } else {
      value = texture(uSource, at);
    }
    sum += weight * value;
    total += weight;
  }
  oBlur = sum / total;
}`,
  // Edge pixels: those with a neighbour that is farther by a real step or
  // belongs to another object. Kept with their depth and object id.
  edgeFragment: `#version 300 es
precision highp float;
uniform sampler2D uAlbedo;
uniform sampler2D uId;
uniform sampler2D uDepth;
uniform float uFrom;
uniform float uGlow;
layout(location = 0) out vec4 oEdge;
layout(location = 1) out vec4 oGlow;
float idAt(ivec2 p) { return dot(floor(texelFetch(uId, p, 0).rgb * 255.0 + 0.5), vec3(1.0, 256.0, 65536.0)); }
void main() {
  ivec2 p = ivec2(gl_FragCoord.xy);
  ivec2 size = textureSize(uDepth, 0);
  float covered = texelFetch(uAlbedo, p, 0).a;
  float depth = texelFetch(uDepth, p, 0).r;
  float id = idAt(p);
  float edge = 0.0;
  if (covered > 0.5) {
    for (int k = 0; k < 4; k++) {
      ivec2 q = p + ivec2(k == 0 ? 1 : k == 1 ? -1 : 0, k == 2 ? 1 : k == 3 ? -1 : 0);
      if (q.x < 0 || q.y < 0 || q.x >= size.x || q.y >= size.y) continue;
      bool there = texelFetch(uAlbedo, q, 0).a > 0.5;
      float step_ = there ? depth - texelFetch(uDepth, q, 0).r : 1e30;
      if (step_ > 0.6 * uFrom || ((!there || idAt(q) != id) && step_ > 0.0)) edge = 1.0;
    }
  }
  oEdge = vec4(edge, depth, id, covered);
  // Neon (uGlow 1) and cyber (2): the light the ink gives off, in the
  // ink's colour, blurred later through the mips.
  vec3 source = texelFetch(uAlbedo, p, 0).rgb;
  vec3 lit = source + (1.0 - source) * (uGlow > 1.5 ? 0.40 : 0.30);
  if (uGlow > 1.5) lit += (vec3(0.180, 0.902, 1.0) - lit) * 0.25;
  oGlow = vec4(min(uGlow, 1.0) * edge * lit, 1.0);
}`,
  // Which blocks of four by four samples hold an edge at all: the ink
  // looks there first, and most blocks hold none.
  coarseFragment: `#version 300 es
precision highp float;
uniform sampler2D uEdge;
out vec4 oAny;
void main() {
  ivec2 base = ivec2(gl_FragCoord.xy) * 4;
  ivec2 size = textureSize(uEdge, 0);
  float any = 0.0;
  for (int dy = 0; dy < 4; dy++) for (int dx = 0; dx < 4; dx++) {
    ivec2 q = base + ivec2(dx, dy);
    if (q.x < size.x && q.y < size.y) any = max(any, texelFetch(uEdge, q, 0).r);
  }
  oAny = vec4(any, 0.0, 0.0, 1.0);
}`,
  // The colour fringes of cyber, as `fringe` in paint.zig: red from the
  // left, blue from the right, each pixel the average of its samples.
  fringeFragment: `#version 300 es
precision highp float;
uniform sampler2D uPicture;  // premultiplied, uSamples a pixel each way
uniform int uSamples;
uniform int uShift;          // in pixels
out vec4 oColor;
vec4 pixel(int x, int y) {
  ivec2 size = textureSize(uPicture, 0) / uSamples;
  x = clamp(x, 0, size.x - 1);
  vec4 sum = vec4(0.0);
  for (int j = 0; j < uSamples; j++) for (int i = 0; i < uSamples; i++) sum += texelFetch(uPicture, ivec2(x * uSamples + i, y * uSamples + j), 0);
  return sum / float(uSamples * uSamples);
}
void main() {
  ivec2 p = ivec2(gl_FragCoord.xy);
  vec4 left = pixel(p.x - uShift, p.y), mid = pixel(p.x, p.y), right = pixel(p.x + uShift, p.y);
  oColor = vec4(left.r, mid.g, right.b, max(left.a, max(mid.a, right.a)));
}`,
  // The ascii look, as `cells` in ascii.zig: for each cell of the grid,
  // its character (alpha, as an index into the atlas plus one; 0 for none)
  // and its colour.
  asciiCellFragment: `#version 300 es
precision highp float;
uniform sampler2D uEdge;     // edge, depth, id, covered
uniform sampler2D uNormal;
uniform sampler2D uAlbedo;
uniform sampler2D uSmall;
uniform sampler2D uLarge;
uniform sampler2D uRange;
uniform vec2 uSize;          // samples
uniform float uSamples;
uniform vec3 uGrid;          // cell width, cell height, top: in picture pixels
uniform int uRows;
uniform float uStep;         // a step in depth this large is an edge
uniform float uEdges;
uniform vec3 uOcclusion;     // of the soft look, which reads the light
uniform float uScale;
uniform float uGloss;
uniform float uContrast;
uniform float uFog;
uniform float uDark;
uniform vec3 uPaper;
uniform vec4 uInk;           // w is 1 for an ink given to the edges
out vec4 oCell;
uniform vec3 uLight;
uniform vec4 uSecond;        // w is its strength, 0 for none
const float RAMP = 9.0;
vec4 at(int x, int yTop) { return texelFetch(uEdge, ivec2(x, int(uSize.y) - 1 - yTop), 0); }
void main() {
  int column = int(gl_FragCoord.x), row = uRows - 1 - int(gl_FragCoord.y);
  int tw = int(uSize.x), th = int(uSize.y);
  float ss = uSamples;
  float y0f = (uGrid.z + float(row) * uGrid.y) * ss;
  int y0 = int(max(floor(y0f + 0.5), 0.0));
  int y1 = min(int(max(floor(y0f + uGrid.y * ss + 0.5), 0.0)), th);
  float x0f = float(column) * uGrid.x * ss;
  int x0 = int(floor(x0f + 0.5));
  int x1 = min(int(floor(x0f + uGrid.x * ss + 0.5)), tw);
  oCell = vec4(0.0);
  vec2 range = texelFetch(uRange, ivec2(0), 0).rg;
  if (x1 <= x0 || y1 <= y0 || range.r > range.g) return;
  float zMin = range.r, zMax = range.g, zRange = max(zMax - zMin, 1e-3);
  float smallReach = max(1.6 * uScale, 0.004 * uSize.x);
  float largeReach = max(6.0 * uScale, 0.022 * uSize.x);
  float covered = 0.0, depth = 0.0, lightSum = 0.0;
  vec3 color = vec3(0.0);
  float jxx = 0.0, jyy = 0.0, jxy = 0.0, edgeCount = 0.0, edgeY = 0.0;
  for (int y = y0; y < y1; y++) for (int x = x0; x < x1; x++) {
    vec4 here = at(x, y);
    if (here.a < 0.5) continue;
    ivec2 q = ivec2(x, th - 1 - y);
    covered += 1.0;
    color += texelFetch(uAlbedo, q, 0).rgb;
    float d = here.g;
    depth += d;
    // The light on grey, as the soft look paints it.
    vec3 normal = texelFetch(uNormal, q, 0).xyz;
    vec2 uv = (vec2(q) + 0.5) / uSize;
    float occlusion = min(
      uOcclusion.x * max(texture(uSmall, uv).r + zMin - d, 0.0) / (smallReach / uScale) +
      uOcclusion.y * max(texture(uLarge, uv).r + zMin - d, 0.0) / (largeReach / uScale), uOcclusion.z);
    float lit = 0.40 + 0.60 * max(max(dot(normal, uLight), uSecond.w > 0.0 ? uSecond.w * dot(normal, uSecond.xyz) : 0.0), 0.0);
    float highlight = min(0.45 * pow(max(dot(normal, normalize(uLight + vec3(0.0, 0.0, 1.00001))), 0.0), 48.0) * uGloss, 1.0);
    float c = 180.0 / 255.0 * lit * max(1.0 - occlusion, 0.0);
    c += (1.0 - c) * highlight;
    lightSum += c * 255.0 / 180.0;
    if (uEdges < 0.5) continue;
    // The normal of an edge points to its other side: the neighbours that
    // are background or nearer by a step.
    vec2 n = vec2(0.0);
    for (int k = 0; k < 8; k++) {
      ivec2 o = k == 0 ? ivec2(1, 0) : k == 1 ? ivec2(-1, 0) : k == 2 ? ivec2(0, 1) : k == 3 ? ivec2(0, -1)
        : k == 4 ? ivec2(1, 1) : k == 5 ? ivec2(-1, -1) : k == 6 ? ivec2(1, -1) : ivec2(-1, 1);
      int xx = x + o.x, yy = y + o.y;
      if (xx < 0 || yy < 0 || xx >= tw || yy >= th) continue;
      vec4 there = at(xx, yy);
      if (there.a < 0.5 || there.g - d > uStep) n += vec2(o);
    }
    float length_ = length(n);
    if (length_ < 1e-3) continue;
    n /= length_;
    jxx += n.x * n.x; jyy += n.y * n.y; jxy += n.x * n.y;
    edgeCount += 1.0;
    edgeY += (float(y) + 0.5 - y0f) / (uGrid.y * ss);
  }
  float share = covered / float((x1 - x0) * (y1 - y0));
  if (share < 0.12) return;
  color /= covered;
  depth /= covered;
  float tone = clamp((lightSum / covered - 0.25) / 0.75, 0.0, 1.0);
  tone = clamp(0.5 + (tone - 0.5) * uContrast, 0.0, 1.0);
  float far = (zMax - depth) / zRange * clamp(uFog, 0.0, 1.0);
  tone *= 1.0 - far;
  float sum = jxx + jyy;
  float oneWay = sum > 0.0 ? sqrt((jxx - jyy) * (jxx - jyy) + 4.0 * jxy * jxy) / sum : 0.0;
  bool partial = share < 0.8;
  bool enough = edgeCount >= (partial ? 0.25 : 0.6) * uGrid.x * ss;
  float index;
  bool edge = enough && oneWay > (partial ? 0.3 : 0.5);
  if (edge) {
    float normal = 0.5 * atan(2.0 * jxy, jxx - jyy);
    float angle = mod(degrees(-(normal + 1.5707963)), 180.0);
    // - _ / | \\ after the ramp
    index = angle < 25.0 || angle >= 155.0 ? (edgeY / edgeCount > 0.62 ? RAMP + 1.0 : RAMP) : angle < 72.0 ? RAMP + 2.0 : angle < 108.0 ? RAMP + 3.0 : RAMP + 4.0;
  } else {
    float amount = uDark > 0.5 ? tone : 1.0 - tone;
    index = min(floor(amount * min(share / 0.6, 1.0) * (RAMP - 1.0) + 0.5), RAMP - 1.0);
  }
  vec3 rgb;
  if (edge && uInk.w > 0.5) rgb = uInk.rgb;
  else {
    rgb = color * (uDark > 0.5 ? (edge ? 1.0 : 0.62 + 0.38 * tone) : (edge ? 0.45 : 0.55 + 0.25 * tone));
    rgb += (uPaper - rgb) * far * 0.6;
  }
  oCell = vec4(rgb, (index + 1.0) / 255.0);
}`,
  // The characters of the ascii look set on the paper, as `paintOver` lays
  // them: each over what is under it, row by row and column by column. A
  // character may reach past its cell, so the cells round this one are
  // looked at too.
  asciiGlyphFragment: `#version 300 es
precision highp float;
uniform sampler2D uCells;
uniform sampler2D uGlyphs;
uniform int uSlot;
uniform ivec2 uOrigin;
uniform float uBaseline;
uniform vec3 uGrid;          // cell width, cell height, top
uniform ivec2 uCount;        // columns, rows
uniform float uHeight;
uniform vec4 uPaper;         // w is 1 where there is paper
out vec4 oColor;
void main() {
  ivec2 p = ivec2(int(gl_FragCoord.x), int(uHeight) - 1 - int(gl_FragCoord.y));
  int column = int(floor(float(p.x) / uGrid.x)), row = int(floor((float(p.y) - uGrid.z) / uGrid.y));
  vec3 rgb = uPaper.rgb;
  float alpha = uPaper.w;
  for (int r = row - 1; r <= row + 1; r++) for (int c = column - 1; c <= column + 1; c++) {
    if (r < 0 || c < 0 || r >= uCount.y || c >= uCount.x) continue;
    vec4 cell = texelFetch(uCells, ivec2(c, uCount.y - 1 - r), 0);
    int code = int(floor(cell.a * 255.0 + 0.5));
    if (code == 0) continue;
    ivec2 at = ivec2(int(floor(float(c) * uGrid.x + 0.5)), int(floor(uGrid.z + (float(r) + 0.5) * uGrid.y + uBaseline + 0.5)));
    ivec2 local = p - at + uOrigin;
    if (local.x < 0 || local.y < 0 || local.x >= uSlot || local.y >= uSlot) continue;
    float a = texelFetch(uGlyphs, ivec2((code - 1) * uSlot + local.x, local.y), 0).r;
    if (a <= 0.0) continue;
    float out_ = a + alpha * (1.0 - a);
    rgb = (cell.rgb * a + rgb * alpha * (1.0 - a)) / out_;
    alpha = out_;
  }
  oColor = vec4(rgb * alpha, alpha);
}`,
  paintFragment: `#version 300 es
precision highp float;
uniform sampler2D uAlbedo;   // colour; alpha is 1 where something is drawn
uniform sampler2D uNormal;   // normal; alpha is the depth where drawn, else 0
uniform sampler2D uEdge;
uniform sampler2D uCoarse;   // whether a block of 4x4 samples holds an edge
uniform sampler2D uGlow;
uniform float uGlowGain;
uniform sampler2D uRange;
uniform sampler2D uSmall;    // blurred depth above the far plane, and cover
uniform sampler2D uLarge;
uniform sampler2D uDrop;
uniform vec2 uSize;
uniform float uScale;        // samples per Angstrom
uniform float uSamples;      // samples per picture pixel, each way
uniform int uLook;
uniform vec3 uOcclusion;     // small, large, limit
uniform vec4 uInk;           // width in samples, from, full, id ink
uniform float uInkStrength;
uniform float uInkTint;
uniform float uContrast;
uniform float uGloss;
uniform float uDots;         // the comic look's dots, times this
uniform vec4 uDotsInk;       // the comic look's dots' colour; w is 1 when there is one
uniform float uDotsPure;     // 1 for the comic look in two tones
uniform vec4 uHatchInk;      // the hatch look's lines' colour; w is 1 when there is one
uniform vec4 uHatchPaper;    // the paper the hatch look prints on; w is 1 when there is one
uniform float uHatchInvert;  // 1 to lay the hatch look's lines by the light
uniform float uLevels;       // the levels of depth of contour, the sheets of papercut
uniform float uHatchAngle;   // the angle of the hatch look's first lines, in degrees
uniform vec4 uHatchAngles[32]; // that angle by class, the tag's low seven bits; class 0 is uHatchAngle
uniform float uFog;
uniform float uShadow;
uniform float uHasPaper;
uniform vec3 uPaper;
uniform vec3 uPlainInk;
uniform float uOwnInk;       // 1 where uPlainInk is an ink given (--outline-color), for every outline
uniform sampler2D uId;       // object id; alpha is the tag: 128 for balls and sticks, plus the chain's class
uniform float uTransparent;  // 1 to leave the paper out, as for a picture laid over another
uniform vec3 uGlass;         // the glass: opacity face-on, rim, and 1 when this is the glass
uniform vec4 uRimColor;      // the colour the glass turns to at its rim; w is 1 when there is one
out vec4 oColor;

// The lights (light.zig): the first and its colour, the colour of the shade
// (w is 1 when there is one), and the second, whose w is its strength, 0 for
// none. uTinted is 1 where the look takes their colours.
uniform vec3 uLight;
uniform vec3 uLightColor;
uniform vec4 uShadeColor;
uniform vec4 uSecond;
uniform vec3 uSecondColor;
uniform float uTinted;
uniform vec4 uCast;          // the offsets of the drop shadow and of a sheet's, in widths, right and down
float bothLights(vec3 normal) { return uSecond.w > 0.0 ? max(dot(normal, uLight), uSecond.w * dot(normal, uSecond.xyz)) : dot(normal, uLight); }
const int TOON = 0, FLAT = 1, SOFT = 2, SKETCH = 3, COMIC = 4, HATCH = 5, BLUEPRINT = 6, CHALK = 7, NEON = 8, STICKER = 9, SILHOUETTE = 10, CYBER = 11, CUTOUT = 12, LINE = 13, CONTOUR = 14, PAPERCUT = 15, STAINED = 16, ENGRAVING = 17, ORIGAMI = 18, WAGARA = 19;
// Halfway between a light and the reader.
vec3 halfway(vec3 from) { return normalize(from + vec3(0.0, 0.0, 1.00001)); }
// The grid, the corner marks and the rim light of cyber.
const vec3 cyan = vec3(0.180, 0.902, 1.0);

float smooth_(float lo, float hi, float x) {
  if (hi <= lo) return x >= hi ? 1.0 : 0.0;
  float t = clamp((x - lo) / (hi - lo), 0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}
float grain(uint x, uint y) {
  uint h = x * 0x9E3779B1u + y * 0x85EBCA77u;
  h ^= h >> 15; h *= 0x2C1B3C6Du; h ^= h >> 12; h *= 0x297A2D39u; h ^= h >> 15;
  return float(h & 0xffffu) / 65535.0;
}
float phase(float x, float period) { return fract(x / period); }
// How much of a row of cyber its scan line leaves lit: the lower third of
// the period is dimmed.
float scanLine(float y, float period) {
  float at = phase(y, period);
  return 1.0 - 0.42 * smooth_(0.58, 0.68, at) * (1.0 - smooth_(0.92, 1.0, at));
}
// The corner marks of cyber's frame: an L at each corner, set in.
float cornerMark(float x, float y, float w, float h, float line) {
  float short_ = min(w, h);
  float inset = 0.035 * short_, arm = 0.07 * short_;
  float dx = min(x - inset, w - inset - x), dy = min(y - inset, h - inset - y);
  if (dx < 0.0 || dy < 0.0 || dx > arm || dy > arm) return 0.0;
  return dx < line || dy < line ? 1.0 : 0.0;
}
uint tagAt(ivec2 q) { return uint(floor(texelFetch(uId, q, 0).a * 255.0 + 0.5)); }
// The comic look's tone: clear where the light falls face-on, rising
// evenly to solid where it grazes past the far side, and with the contact
// shade.
float comicTone(float lambert, float occlusion) {
  return clamp((0.72 - lambert) / (0.72 + 0.35) + 1.4 * occlusion, 0.0, 1.0);
}
// The share of a cell, a unit square, that a disc of radius r at its
// centre covers.
float discInCell(float r) {
  float whole = 3.14159265 * r * r;
  if (r <= 0.5) return whole;
  if (r >= 0.70710678) return 1.0;
  return whole - 4.0 * (r * r * acos(0.5 / r) - 0.5 * sqrt(r * r - 0.25));
}
// The radius, in cells, of a round dot whose share of its cell is the
// tone: it stays round past the cell's sides, so dots that meet leave
// scalloped edges, and reaches the corners at 1.
float comicRadius(float tone) {
  float lo = 0.0, hi = 0.70710678;
  for (int k = 0; k < 14; k++) {
    float mid = 0.5 * (lo + hi);
    if (discInCell(mid) < tone) lo = mid; else hi = mid;
  }
  return hi;
}
// The share of its spacing a line of the hatch look takes, in the
// direction laid first (0) to last (2), where the surface is that dark.
// Past a shade of 0.9 all three swell on until they close up into solid ink.
float hatchWidth(float shade, int layer) {
  float from = layer == 0 ? 0.12 : layer == 1 ? 0.40 : 0.66;
  float full = layer == 0 ? 0.62 : layer == 1 ? 0.85 : 1.0;
  float widest = layer == 2 ? 0.40 : 0.42;
  float width = widest * clamp((shade - from) / (full - from), 0.0, 1.0);
  return width + (1.0 - width) * clamp((shade - 0.9) / 0.1, 0.0, 1.0);
}
// How much of the ink a line lays: most, and all in the deepest shade.
float hatchInk(float shade) { return 0.85 + 0.15 * clamp((shade - 0.66) / 0.34, 0.0, 1.0); }
bool hatchLine(float at, float gap, float width) { return width > 0.0 && abs(phase(at, gap) - 0.5) < 0.5 * width; }

// The looks of plot.zig. The renderer draws their lines as strokes along the
// middle of an edge and evens out the sheets and the panes; here each sample
// finds for itself what it is in.
vec3 vivid(vec3 base, float by) {
  float grey = dot(base, vec3(0.30, 0.59, 0.11));
  return clamp(grey + (base - grey) * by, 0.0, 1.0);
}
// The level of depth a sample lies at, from 0 for the farthest; -1 where
// nothing is drawn.
float levelAt(ivec2 q, ivec2 size, float zMin, float zRange) {
  vec4 there = texelFetch(uEdge, clamp(q, ivec2(0), size - 1), 0);
  if (there.a < 0.5) return -1.0;
  return clamp(floor((there.g - zMin) / zRange * uLevels), 0.0, uLevels - 1.0);
}
vec3 levelled(vec3 base, vec3 far, float level) { return base + (far - base) * clamp(1.7 * uFog * (1.0 - level / max(uLevels - 1.0, 1.0)), 0.0, 0.92); }
// The shadow of the next sheet of papercut on the one at this level.
float sheetShadow(ivec2 p, ivec2 size, float level, float zMin, float zRange) {
  vec2 from = vec2(p) + vec2(-uCast.z, uCast.w) * uSize.x;
  float sum = 0.0, all = 0.0;
  for (int j = -3; j <= 3; j++) for (int i = -3; i <= 3; i++) {
    float weight = exp(-0.25 * float(i * i + j * j));
    all += weight;
    if (levelAt(ivec2(from + vec2(float(i), float(j)) * 0.0036 * uSize.x), size, zMin, zRange) > level) sum += weight;
  }
  return 0.42 * sum / all;
}
// The middle of the pane of stained a point is in, and how far the point is
// from the next pane.
vec3 paneAt(vec2 at, float side) {
  vec2 home = floor(at / side);
  vec2 first = vec2(0.0), second = vec2(0.0);
  float near = 1e30, next = 1e30;
  for (int b = -1; b <= 1; b++) for (int a = -1; a <= 1; a++) {
    vec2 cell = home + vec2(float(a), float(b));
    uint u = uint(cell.x + 1.0), v = uint(cell.y + 1.0);
    vec2 c = (cell + 0.15 + 0.7 * vec2(grain(u, 3u * v + 1u), grain(u + 101u, 3u * v + 2u))) * side;
    float d = dot(at - c, at - c);
    if (d < near) { next = near; second = first; near = d; first = c; }
    else if (d < next) { next = d; second = c; }
  }
  return vec3(first, abs(dot(0.5 * (first + second) - at, normalize(second - first))));
}
// The corner of the paper of origami in a square of the grid.
vec2 cornerAt(vec2 cell, float side) {
  uint u = uint(cell.x + 2.0), v = uint(cell.y + 2.0);
  return (cell + 0.15 + 0.7 * vec2(grain(u, 3u * v + 1u), grain(u + 101u, 3u * v + 2u))) * side;
}
float beside(vec2 a, vec2 b, vec2 p) { vec2 d = b - a, e = p - a; return (d.x * e.y - d.y * e.x) / max(length(d), 1e-3); }
// The middle of the triangle a point is in, and how far it is from a fold.
vec3 faceAt(vec2 at, float side) {
  vec2 home = floor(at / side);
  for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
    vec2 cell = home + vec2(float(i), float(j));
    vec2 a = cornerAt(cell, side), b = cornerAt(cell + vec2(1.0, 0.0), side), c = cornerAt(cell + 1.0, side), d = cornerAt(cell + vec2(0.0, 1.0), side);
    vec2 three[4] = vec2[4](a, b, c, d);
    for (int k = 0; k < 2; k++) {
      vec2 q = three[k == 0 ? 1 : 2], r = three[k == 0 ? 2 : 3];
      float x = beside(a, q, at), y = beside(q, r, at), z = beside(r, a, at);
      if ((x >= 0.0 && y >= 0.0 && z >= 0.0) || (x <= 0.0 && y <= 0.0 && z <= 0.0)) return vec3((a + q + r) / 3.0, min(abs(x), min(abs(y), abs(z))));
    }
  }
  return vec3(at, side);
}
// Whether a point of the cloth of wagara is in the figure of its chain, as
// in motif.zig.
float tent(float x) { return 0.25 - abs(fract(x) - 0.5); }
bool figured(uint motif, float x, float y) {
  const float high = 0.8660254;
  if (motif == 1u) {
    float row = floor((y + 0.5) / 0.25);
    for (int k = 0; k < 5; k++) {
      float at = row - float(k), across = x - 0.5 * mod(at, 2.0);
      across -= floor(across + 0.5);
      float away = length(vec2(across, y - at * 0.25));
      if (away > 0.5 || y > at * 0.25) continue;
      return min(abs(away - 0.44), min(abs(away - 0.29), abs(away - 0.14))) < 0.042;
    }
    return false;
  }
  if (motif == 2u) return (tent(x) > 0.0) == (tent(y) > 0.0);
  if (motif == 3u) {
    float b = y / high, u = fract(x - 0.5 * b), v = fract(b);
    if (u + v > 1.0) { u = 1.0 - u; v = 1.0 - v; }
    float r = 1.0 - u - v, low = min(u, min(v, r)), top = max(u, max(v, r));
    return min(high * low, (1.0 - 2.0 * low - top) * 0.5) < 0.030;
  }
  if (motif == 4u) {
    float row = floor(y / 0.5 + 0.5), across = x - 0.5 * mod(row, 2.0);
    float away = length(vec2(across - floor(across + 0.5), y - 0.5 * row));
    return away < 0.24 && away > 0.085;
  }
  if (motif == 5u) {
    float u = x / 0.5, column = floor(u), across = abs(u - column - 0.5);
    return tent(y - 0.7 * across + 0.5 * mod(column, 2.0)) > 0.0 && across > 0.024 && across < 0.476;
  }
  if (motif == 6u) {
    int within = 0;
    for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++)
      if (length(vec2(x, y) - floor(vec2(x, y) + 0.5) - vec2(float(i), float(j))) < 0.68710678) within++;
    return within > 1;
  }
  if (motif == 7u) {
    float row = floor(y / 0.5), u = (x - 0.25 * mod(row, 2.0)) / 0.5;
    return y / 0.5 - row > 2.0 * abs(fract(u) - 0.5);
  }
  float first = 9.0, second = 9.0, line = floor(y / high + 0.5);
  for (int j = -1; j <= 1; j++) {
    float at = line + float(j), shift = 0.5 * mod(at, 2.0), column = floor(x - shift + 0.5);
    for (int i = -1; i <= 1; i++) {
      float away = length(vec2(x - shift - column - float(i), y - at * high));
      if (away < first) { second = first; first = away; } else second = min(second, away);
    }
  }
  float edge = (second * second - first * first) * 0.5;
  return edge < 0.036 || (edge > 0.142 && edge < 0.203);
}
// Whether a line of engraving covers the point: as Burin.inside in plot.zig.
bool engraved(vec3 normal, float xf, float yf, float depth, float shade) {
  float gap = max(3.2, 0.0062 * uSize.x / uSamples) * uSamples;
  float steep = max(normal.z, 0.12);
  for (int layer = 0; layer < 2; layer++) {
    float share = layer == 0 ? 0.62 * clamp((shade - 0.05) / 0.85, 0.0, 1.0) : 0.40 * clamp((shade - 0.60) / 0.40, 0.0, 1.0);
    if (share <= 0.03) continue;
    float across = radians(layer == 0 ? 108.0 : 48.0), into = layer == 0 ? 0.85 : -0.85;
    vec2 set = vec2(cos(across), sin(across));
    float at = (xf * set.x + yf * set.y + into * uScale * depth) / gap;
    float rate = clamp(length(vec2(set.x - into * normal.x / steep, set.y + into * normal.y / steep)), 0.25, 8.0);
    float octave = floor(log2(rate)), every = exp2(octave);
    float gone = smooth_(0.25, 0.9, log2(rate) - octave);
    float k = floor(at / every + 0.5);
    float width = mod(k, 2.0) > 0.5 ? share * (1.0 - gone) : share * (1.0 + gone);
    if (abs(at / every - k) < 0.5 * width) return true;
  }
  return false;
}

vec3 inkColour(vec3 source, bool tinted) {
  if (uLook == ENGRAVING) return 0.5 * vivid(source, 1.25);
  if (uLook == NEON) return source + (1.0 - source) * 0.30;
  if (uLook == CYBER) {
    vec3 lit = source + (1.0 - source) * 0.40;
    return lit + (cyan - lit) * 0.25;
  }
  if (uLook == CHALK) return source + (1.0 - source) * 0.62;
  vec3 c = uPlainInk;
  if (tinted && uInkTint > 0.0) c += (0.30 * source - c) * uInkTint;
  return c;
}

void main() {
  ivec2 p = ivec2(gl_FragCoord.xy);
  ivec2 size = ivec2(uSize);
  // The renderer counts rows from the top.
  float xf = float(p.x), yf = uSize.y - 1.0 - float(p.y);
  vec2 uv = gl_FragCoord.xy / uSize;
  vec4 here = texelFetch(uEdge, p, 0);
  bool covered = here.a > 0.5;
  float depth = here.g;
  vec2 range = texelFetch(uRange, ivec2(0), 0).rg;
  bool empty = range.r > range.g;
  float zMin = empty ? 0.0 : range.r;
  float zRange = empty ? 1.0 : max(range.g - range.r, 1e-3);
  bool glows = uLook == NEON || uLook == CYBER;
  bool dark = uLook == BLUEPRINT || uLook == CHALK || glows;
  // The period of cyber's scan lines, in picture pixels.
  float scanPeriod = max(3.0, floor(0.0045 * uSize.y / uSamples + 0.5));
  vec3 paper = uHasPaper > 0.5 ? uPaper : vec3(1.0);
  // What distance fades into: the background, or white without one.
  vec3 far = paper;

  // Ink spreads from edge pixels over a disc of the outline's width.
  float e = 0.0;
  ivec2 source = p;
  if (uInk.x > 0.0 && uInkStrength > 0.0 && !empty) {
    int reach = int(ceil(uInk.x));
    // Every sample within reach, but a block of sixteen at a time: one
    // look tells that a block holds no edge, and few hold one. Of equal
    // inks the one first in rows from the bottom is taken, as when the
    // samples were gone through in that order.
    ivec2 low = max(p - reach, ivec2(0)) / 4, high = min(p + reach, size - 1) / 4;
    for (int by = low.y; by <= high.y; by++) for (int bx = low.x; bx <= high.x; bx++) {
      if (texelFetch(uCoarse, ivec2(bx, by), 0).r < 0.5) continue;
      for (int j = 0; j < 4; j++) for (int i = 0; i < 4; i++) {
        ivec2 q = ivec2(bx * 4 + i, by * 4 + j);
        ivec2 d = q - p;
        if (d == ivec2(0) || abs(d.x) > reach || abs(d.y) > reach) continue;
        float weight = clamp(uInk.x + 0.5 - length(vec2(d)), 0.0, 1.0);
        if (weight <= 0.0) continue;
        if (q.x >= size.x || q.y >= size.y) continue;
        vec4 from = texelFetch(uEdge, q, 0);
        if (from.r < 0.5) continue;
        float strength = 1.0;
        if (covered) {
          float step_ = from.g - depth;
          strength = smooth_(uInk.y, uInk.z, step_);
          if (from.b != here.b && step_ > 0.0) strength = max(strength, uInk.w);
        }
        float amount = strength * weight * uInkStrength;
        bool earlier = q.y < source.y || (q.y == source.y && q.x < source.x);
        if (amount > e || (amount == e && e > 0.0 && earlier)) { e = amount; source = q; }
      }
    }
  }
  // What the ink covers by half or more is cut away in cutout, as empty as
  // the background. The scraps that the renderer takes away too stay here.
  if (uLook == CUTOUT) { covered = covered && e < 0.5; e = 0.0; }
  // There is nothing between the lines of line.
  if (uLook == LINE) covered = false;
  bool tinted = uOwnInk < 0.5 && (uLook == TOON || uLook == FLAT || uLook == SOFT || uLook == STICKER || uLook == SILHOUETTE || uLook == HATCH || uLook == WAGARA);
  // The outline of hatch is drawn with the pen of its lines, unless an ink
  // is given for every outline.
  vec3 inkHere = e > 0.0 && uOwnInk < 0.5 ? ((uLook == HATCH || uLook == ENGRAVING) && uHatchInk.w > 0.5 ? uHatchInk.rgb : inkColour(texelFetch(uAlbedo, source, 0).rgb, tinted)) : uPlainInk;
  uint gx = uint(xf * 2.0 / uSamples), gy = uint(yf * 2.0 / uSamples);
  if (uLook == CHALK) e *= 0.60 + 0.40 * grain(gx, gy);

  vec3 rgb = vec3(0.0);
  float alpha = 0.0;
  if (covered) {
    vec3 normal = texelFetch(uNormal, p, 0).xyz;
    vec3 base = texelFetch(uAlbedo, p, 0).rgb;
    float lambert = uTinted > 0.5 ? dot(normal, uLight) : bothLights(normal);
    float highlightCos = dot(normal, halfway(uLight));
    // Contact shadows: darker where the depth lies behind its surroundings.
    float smallReach = max(1.6 * uScale, 0.004 * uSize.x);
    float largeReach = max(6.0 * uScale, 0.022 * uSize.x);
    float smallDepth = texture(uSmall, uv).r + zMin;
    float largeDepth = texture(uLarge, uv).r + zMin;
    float occlusion = min(
      uOcclusion.x * max(smallDepth - depth, 0.0) / (smallReach / uScale) +
      uOcclusion.y * max(largeDepth - depth, 0.0) / (largeReach / uScale), uOcclusion.z);
    float fog = uFog * (1.0 - (depth - zMin) / zRange);
    float lit = 1.0, highlight = 0.0, lines = 0.0;
    if (uLook == TOON) {
      lit = 0.66 + 0.20 * smooth_(0.24, 0.30, lambert) + 0.14 * smooth_(0.66, 0.72, lambert);
      highlight = 0.22 * smooth_(0.972, 0.985, highlightCos);
    } else if (uLook == STICKER) {
      lit = 0.74 + 0.16 * smooth_(0.24, 0.30, lambert) + 0.10 * smooth_(0.66, 0.72, lambert);
      highlight = 0.30 * smooth_(0.972, 0.985, highlightCos);
      fog *= 0.35;
    } else if (uLook == SILHOUETTE || uLook == CUTOUT) {
      fog = 0.0;
    } else if (uLook == FLAT) {
      lit = 0.94 + 0.06 * normal.z;
    } else if (uLook == SOFT) {
      lit = 0.40 + 0.60 * max(lambert, 0.0);
      highlight = 0.45 * pow(max(highlightCos, 0.0), 48.0);
    } else if (uLook == SKETCH) {
      float grey = dot(base, vec3(0.30, 0.59, 0.11));
      base = 0.80 * (0.5 + 0.5 * grey) + 0.20 * base;
      lit = 0.78 + 0.14 * smooth_(0.20, 0.30, lambert) + 0.10 * smooth_(0.62, 0.72, lambert);
    } else if (uLook == COMIC) {
      // Two tones are the colour given itself.
      if (uDotsPure < 0.5) {
        float grey = dot(base, vec3(0.30, 0.59, 0.11));
        base = clamp(grey + (base - grey) * 1.30, 0.0, 1.0);
      }
      float cell = max(4.0, 0.011 * uSize.x / uSamples) * uDots * uSamples;
      float u = (xf + yf) * 0.70710678, v = (xf - yf) * 0.70710678;
      // From the centre of the cell, in cells.
      float du = phase(u, cell) - 0.5;
      float dv = phase(v, cell) - 0.5;
      // The tone is the shade blurred over about a cell, so that bumps
      // smaller than a cell make no spots: here nine samples half a cell
      // apart, weighted as a Gaussian, of what is drawn.
      float toneSum = 0.0, weightSum = 0.0;
      for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
        ivec2 q = p + ivec2(round(vec2(float(i), float(j)) * 0.5 * cell));
        if (q.x < 0 || q.y < 0 || q.x >= size.x || q.y >= size.y) continue;
        vec4 there = texelFetch(uEdge, q, 0);
        if (there.a < 0.5) continue;
        vec2 quv = (vec2(q) + 0.5) / uSize;
        float o = min(
          uOcclusion.x * max(texture(uSmall, quv).r + zMin - there.g, 0.0) / (smallReach / uScale) +
          uOcclusion.y * max(texture(uLarge, quv).r + zMin - there.g, 0.0) / (largeReach / uScale), uOcclusion.z);
        float weight = (i == 0 ? 2.0 : 1.0) * (j == 0 ? 2.0 : 1.0);
        toneSum += weight * comicTone(bothLights(texelFetch(uNormal, q, 0).xyz), o);
        weightSum += weight;
      }
      float tone = weightSum > 0.0 ? toneSum / weightSum : 0.0;
      // With a colour of their own the dots spread with the contrast;
      // without, they darken up to black and spread above 2 as well.
      if (uDotsInk.w > 0.5 || uDotsPure > 0.5) tone = clamp(tone * uContrast, 0.0, 1.0);
      else if (uContrast > 2.0) tone = clamp(tone * uContrast / 2.0, 0.0, 1.0);
      // A disc about the cell's centre. The renderer takes each of the nine
      // nearest dots at the tone of its own centre; here all take the tone
      // here, which the blur keeps close, and the nearest centre is the
      // cell's own.
      bool inked = tone > 0.02 && du * du + dv * dv < pow(comicRadius(tone), 2.0);
      if (uDotsPure > 0.5) {
        // Two tones: flat colour and ink.
        if (inked) base = uDotsInk.w > 0.5 ? uDotsInk.rgb : uPlainInk;
        fog = 0.0;
      } else {
        // Under the dots, faces turned from the light are a shade darker.
        lit = 0.88 + 0.12 * smooth_(0.24, 0.30, lambert);
        if (inked) { if (uDotsInk.w > 0.5) { base = uDotsInk.rgb; lit = 1.0; } else lit = 0.60; }
        highlight = 0.55 * smooth_(0.972, 0.978, highlightCos);
        fog *= 0.35;
      }
    } else if (uLook == HATCH) {
      float lighted = (0.25 + 0.75 * max(lambert, 0.0)) * (1.0 - occlusion);
      float tone = clamp(lighted + 0.5 * fog, 0.0, 1.0);
      vec3 under = uHatchPaper.w > 0.5 ? uHatchPaper.rgb : paper;
      base = under + (base - under) * 0.20;
      float gap = max(3.5, 0.0062 * uSize.x / uSamples) * uSamples;
      // Each direction of lines swells from nothing as the surface darkens.
      // Inverted, by the light, fewer into the distance.
      // Light lines never close up into solid light: past 0.9 they stay
      // apart, however high the contrast.
      float shadeOf = uHatchInvert > 0.5 ? clamp((lighted - 0.25 - 0.5 * fog) / 0.75 * uContrast, 0.0, 0.9)
        : clamp((1.0 - tone) * uContrast, 0.0, 1.0);
      // The lines run at the angle, a right angle from it and 45 degrees
      // below it; each is found across its normal, in rows from the top.
      uint hatchClass = tagAt(p) & 127u;
      float hatchAngle = hatchClass == 0u ? uHatchAngle : uHatchAngles[hatchClass >> 2][hatchClass & 3u];
      for (int layer = 0; layer < 3; layer++) {
        float across = radians(90.0 - (hatchAngle + (layer == 0 ? 0.0 : layer == 1 ? 90.0 : -45.0)));
        if (hatchLine(xf * cos(across) + yf * sin(across), gap, hatchWidth(shadeOf, layer))) { lines = hatchInk(shadeOf); break; }
      }
      fog = 0.0;
    } else if (uLook == ENGRAVING) {
      float lighted = (0.12 + 0.88 * smooth_(-0.25, 0.95, lambert)) * (1.0 - occlusion);
      float shadeOf = clamp((1.0 - lighted) * uContrast * (1.0 - 0.7 * fog), 0.0, 1.0);
      vec3 under = uHatchPaper.w > 0.5 ? uHatchPaper.rgb : paper;
      base = under + (base - under) * 0.13;
      if (engraved(normal, xf, yf, depth, shadeOf)) lines = 1.0;
      fog = 0.0;
    } else if (uLook == CONTOUR) {
      base = levelled(base, far, levelAt(p, size, zMin, zRange));
      // How far the nearest level is, along the slope.
      float at = (depth - zMin) / zRange * uLevels, k = floor(at + 0.5);
      if (k > 0.5 && k < uLevels - 0.5 && uInk.x > 0.0) {
        bool index = mod(k, 5.0) < 0.5;
        float slope = length(normal.xy) / max(normal.z, 0.05);
        float away = abs(at - k) * zRange / uLevels * uScale / max(slope, 1e-3);
        float cover = clamp(0.5 * uInk.x * (index ? 1.0 : 0.55) + 0.5 - away, 0.0, 1.0);
        base += (uPlainInk - base) * cover * (index ? 0.75 : 0.55);
      }
      fog = 0.0;
    } else if (uLook == PAPERCUT) {
      float level = levelAt(p, size, zMin, zRange);
      base = levelled(base, far, level);
      if (uShadow > 0.5) base *= 1.0 - sheetShadow(p, size, level, zMin, zRange);
      fog = 0.0;
    } else if (uLook == STAINED) {
      float side = 0.075 * uSize.x;
      vec3 pane = paneAt(vec2(xf, yf), side);
      // The light on a pane in the mean, from the reduced normals.
      int reduced = int(max(log2(side) - 1.0, 0.0));
      ivec2 middle = clamp(ivec2(pane.x, uSize.y - 1.0 - pane.y), ivec2(0), size - 1) >> reduced;
      ivec2 last = textureSize(uNormal, reduced) - 1;
      float some = texelFetch(uAlbedo, min(middle, last), reduced).a;
      float light_ = some > 0.3 ? max(bothLights(texelFetch(uNormal, min(middle, last), reduced).xyz / some), 0.0) : max(lambert, 0.0);
      float bright = 1.0 - (1.0 - (0.62 + 0.52 * light_)) * uContrast;
      base = vivid(base, 1.45) * clamp(bright, 0.0, 1.0);
      if (uInk.x > 0.0) base += (uPlainInk - base) * clamp(0.5 * uInk.x + 0.5 - pane.z, 0.0, 1.0);
      fog = 0.0;
    } else if (uLook == ORIGAMI) {
      float side = 0.034 * uSize.x;
      vec3 face = faceAt(vec2(xf, yf), side);
      int reduced = int(max(log2(side) - 1.5, 0.0));
      ivec2 middle = clamp(ivec2(face.x, uSize.y - 1.0 - face.y), ivec2(0), size - 1) >> reduced;
      ivec2 last = textureSize(uNormal, reduced) - 1;
      float some = texelFetch(uAlbedo, min(middle, last), reduced).a;
      float light_ = some > 0.3 ? max(bothLights(texelFetch(uNormal, min(middle, last), reduced).xyz / some), 0.0) : max(lambert, 0.0);
      float bright = 1.0 - (1.0 - (0.50 + 0.62 * light_)) * uContrast;
      base *= clamp(bright, 0.0, 1.0);
      base += (1.0 - base) * clamp(1.4 * (bright - 1.0), 0.0, 0.5);
      if (uInk.x > 0.0) base += (1.0 - base) * 0.4 * clamp(0.25 * uInk.x + 0.5 - face.z, 0.0, 1.0);
    } else if (uLook == WAGARA) {
      base *= 0.94;
      lit = 0.76 + 0.15 * smooth_(0.24, 0.30, lambert) + 0.09 * smooth_(0.66, 0.72, lambert);
      uint class_ = tagAt(p) & 127u;
      if (class_ > 0u && class_ <= 8u) {
        float period = 0.034 * uSize.x * (class_ == 1u ? 1.35 : class_ == 3u || class_ == 8u ? 1.15 : class_ == 4u ? 0.9 : 1.0);
        if (figured(class_, (xf + 0.30 * uScale * depth) / period, (yf + 0.45 * uScale * depth) / period))
          base = uHatchInk.w > 0.5 ? uHatchInk.rgb : dot(base, vec3(0.30, 0.59, 0.11)) < 0.745 ? base + (vec3(0.992, 0.973, 0.933) - base) * 0.80 : base * (0.80 - 0.28 * clamp((max(base.r, max(base.g, base.b)) - min(base.r, min(base.g, base.b))) * 5.3125, 0.0, 1.0));
      }
    } else if (uLook == BLUEPRINT) {
      float step_ = 0.05 + 0.07 * smooth_(0.24, 0.30, lambert) + 0.06 * smooth_(0.66, 0.72, lambert);
      base = paper + (1.0 - paper) * step_;
    } else if (uLook == CHALK) {
      float amount = (0.16 + 0.26 * smooth_(0.20, 0.34, lambert) + 0.20 * smooth_(0.62, 0.74, lambert)) *
        (0.50 + 0.50 * grain(gx + 7919u, gy));
      vec3 pastel = base + (1.0 - base) * 0.45;
      base = paper + (pastel - paper) * amount;
    } else if (uLook == CYBER) {
      // A hologram: a dim fill, lit where the surface turns away from the
      // eye (its rim), and crossed by the scan lines.
      float grey = dot(base, vec3(0.30, 0.59, 0.11));
      base = clamp(grey + (base - grey) * 1.35, 0.0, 1.0);
      float rim = pow(1.0 - clamp(normal.z, 0.0, 1.0), 2.5);
      lit = (0.11 + 0.06 * smooth_(0.24, 0.30, lambert) + 0.08 * smooth_(0.66, 0.72, lambert)) * scanLine(yf / uSamples, scanPeriod);
      highlight = 0.70 * rim;
      base += (cyan - base) * 0.15 * rim;
    } else {
      lit = 0.10 + 0.07 * smooth_(0.24, 0.30, lambert) + 0.08 * smooth_(0.66, 0.72, lambert);
    }
    bool plotted = uLook == CONTOUR || uLook == PAPERCUT || uLook == STAINED || uLook == ORIGAMI;
    lit = plotted ? 1.0 : max(1.0 - (1.0 - lit) * uContrast, 0.0);
    highlight = min(highlight * uGloss, 1.0);
    float shaded = max(uLook == HATCH || uLook == ENGRAVING || plotted || (uLook == COMIC && uDotsPure > 0.5) ? 1.0 : ((dark && !glows) || uLook == COMIC) ? 1.0 - 0.5 * occlusion : 1.0 - occlusion, 0.0);
    vec3 c = base * lit * shaded;
    float second = 0.0;
    if (uTinted > 0.5) {
      // As Lighting.on in light.zig, from the deepest tone of the look.
      vec4 tone = uLook == TOON ? vec4(0.66, 0.20, 0.14, 0.22) : uLook == STICKER ? vec4(0.74, 0.16, 0.10, 0.30) : uLook == SKETCH ? vec4(0.78, 0.14, 0.10, 0.0) : uLook == WAGARA ? vec4(0.76, 0.15, 0.09, 0.0) : vec4(0.0);
      float deepest = tone.x > 0.0 ? tone.x : uLook == SOFT ? 0.40 : 0.5;
      float low = 0.875 * max(1.0 - (1.0 - deepest) * uContrast, 0.0);
      float k = low > 0.999 ? 1.0 : clamp((lit * shaded - low) / (1.0 - low), 0.0, 1.0);
      c = base * mix(uShadeColor.w > 0.5 ? uShadeColor.rgb : vec3(1.0), uLightColor, k) * (uShadeColor.w > 0.5 ? 0.55 + 0.45 * k : lit * shaded);
      if (uSecond.w > 0.0) {
        float cosine = dot(normal, uSecond.xyz), mirrored = dot(normal, halfway(uSecond.xyz));
        float amount = clamp(cosine, 0.0, 1.0);
        if (tone.x > 0.0) {
          vec4 edge = uLook == SKETCH ? vec4(0.20, 0.30, 0.62, 0.72) : vec4(0.24, 0.30, 0.66, 0.72);
          amount = (tone.y * smooth_(edge.x, edge.y, cosine) + tone.z * smooth_(edge.z, edge.w, cosine)) / (tone.y + tone.z);
        }
        c += (base * uSecondColor - c) * uSecond.w * amount * shaded * (1.0 - k);
        second = min(uSecond.w * uGloss * (tone.x > 0.0 ? tone.w * smooth_(0.972, 0.985, mirrored) : uLook == SOFT ? 0.45 * pow(max(mirrored, 0.0), 48.0) : 0.0), 1.0);
      }
    }
    c += ((uLook == CYBER ? base + (1.0 - base) * 0.35 : uTinted > 0.5 ? uLightColor : vec3(1.0)) - c) * highlight;
    c += (uSecondColor - c) * second;
    c += (far - c) * fog;
    // The lines of hatch take the colour of what they lie on.
    if (lines > 0.0) c += ((uHatchInk.w > 0.5 ? uHatchInk.rgb : inkColour(texelFetch(uAlbedo, p, 0).rgb, tinted)) - c) * lines;
    // Inverted, a crease within a broad shape (a cartoon, a surface) is cut
    // in the paper's shade, as a scraperboard's lines are grooves: the light
    // ink outlines the shapes alone. Between the balls and sticks of atoms
    // the light ink stays.
    bool fine = e > 0.0 && ((tagAt(p) | tagAt(source)) & 128u) != 0u;
    vec3 crease = uLook == HATCH && uHatchInvert > 0.5 && uOwnInk < 0.5 && !fine ? (uHatchPaper.w > 0.5 ? uHatchPaper.rgb : paper) : inkHere;
    vec3 faded = crease + (far - crease) * fog * 0.8;
    rgb = c + (faded - c) * e;
    alpha = 1.0;
  } else {
    // Around the silhouette: ink over the drop shadow over the paper.
    float shade = 0.0;
    // The sticker's white border, as far as the blurred cover reaches. The
    // renderer also fills the gaps shut inside it; here they stay open.
    float border = uLook == STICKER ? smooth_(0.092, 0.108, texture(uDrop, uv).g) : 0.0;
    if (uShadow > 0.5 && !dark && uLook != HATCH && uLook != ENGRAVING && uLook != CUTOUT && uLook != LINE && uLook != PAPERCUT) {
      vec2 from = (gl_FragCoord.xy + vec2(-1.0, 1.0) * trunc(uCast.xy * uSize.x)) / uSize;
      float cover = texture(uDrop, from).g;
      shade = uLook == STICKER ? 0.30 * smooth_(0.0, 0.10, cover) : 0.26 * cover;
    }
    if (uShadow > 0.5 && uLook == PAPERCUT && !empty) shade = sheetShadow(p, size, -1.0, zMin, zRange);
    if (uHasPaper > 0.5 && uTransparent < 0.5) {
      float lift = 0.0, dim = 1.0;
      vec3 toward = vec3(1.0);
      float minor = max(8.0, floor(0.02 * uSize.x / uSamples + 0.5)) * uSamples;
      if (uLook == BLUEPRINT) {
        if (phase(xf, minor) * minor < uSamples || phase(yf, minor) * minor < uSamples) lift = 0.06;
        if (phase(xf, minor * 5.0) * minor * 5.0 < uSamples || phase(yf, minor * 5.0) * minor * 5.0 < uSamples) lift = 0.14;
      } else if (uLook == CYBER) {
        // A display's grid, a small cross in each cell, its corner marks
        // and its scan lines.
        toward = cyan;
        float cell = minor * 2.0;
        float gxf = phase(xf, cell) * cell, gyf = phase(yf, cell) * cell;
        if (gxf < uSamples || gyf < uSamples) lift = 0.07;
        float cx = abs(gxf - cell * 0.5), cy = abs(gyf - cell * 0.5);
        if ((cx < 0.5 * uSamples && cy < 2.5 * uSamples) || (cy < 0.5 * uSamples && cx < 2.5 * uSamples)) lift = 0.18;
        lift = max(lift, 0.8 * cornerMark(xf, yf, uSize.x, uSize.y, 1.5 * uSamples));
        dim = scanLine(yf / uSamples, scanPeriod);
      }
      vec3 c = paper * (1.0 - shade) * dim;
      c += (toward - c) * max(lift, border);
      rgb = c + (inkHere - c) * e;
      alpha = 1.0;
    } else {
      float under = shade * (1.0 - border) + border;
      alpha = e + under * (1.0 - e);
      rgb = alpha > 0.0 ? (inkHere * e + border * (1.0 - e)) / alpha : vec3(0.0);
    }
  }
  if (glows && uInk.x > 0.0) {
    vec3 shine = uGlowGain * texture(uGlow, uv).rgb;
    if (alpha < 1.0) {
      // Nothing behind to brighten: the shine itself is what shows, as
      // strongly as it is bright.
      float reach = clamp(max(shine.r, max(shine.g, shine.b)), 0.0, 1.0);
      float total = alpha + (1.0 - alpha) * reach;
      vec3 own = reach > 0.0 ? min(shine / reach, 1.0) : vec3(0.0);
      rgb = total > 0.0 ? (min(rgb + shine, 1.0) * alpha + own * reach * (1.0 - alpha)) / total : vec3(0.0);
      alpha = total;
    } else rgb = min(rgb + shine, 1.0);
  }
  if (uGlass.z > 0.5) {
    // As see-through as the glass is; with a rim, clearer face-on and
    // opaque where it turns away, by how squarely the samples of this
    // pixel face the viewer, as root.zig's Facing has it.
    float through = uGlass.x;
    if (uGlass.y > 0.0) {
      int n = int(uSamples);
      ivec2 block = (p / n) * n;
      float sum = 0.0, count = 0.0;
      for (int j = 0; j < 4; j++) for (int i = 0; i < 4; i++) {
        ivec2 q = block + ivec2(i, j);
        if (i >= n || j >= n || q.x >= size.x || q.y >= size.y || texelFetch(uEdge, q, 0).a < 0.5) continue;
        sum += abs(texelFetch(uNormal, q, 0).z);
        count += 1.0;
      }
      float away = clamp((1.0 - (count > 0.0 ? sum / count : 0.0)) / 0.85, 0.0, 1.0);
      float turned = away * away * away;
      through = uGlass.x + (1.0 - uGlass.x) * uGlass.y * turned;
      if (uRimColor.w > 0.5) rgb += (uRimColor.rgb - rgb) * uGlass.y * turned * turned * count / float(n * n);
    }
    alpha *= through;
  }
  oColor = vec4(rgb * alpha, alpha);
}`,
};

// Sets up a canvas to draw on, or returns null where WebGL 2 is missing.
// `software` takes a renderer without a graphics processor too.
function start(canvas, software) {
  const gl = canvas.getContext("webgl2", {
    alpha: true, antialias: false, depth: false, premultipliedAlpha: true,
    // The picture stays up between frames.
    preserveDrawingBuffer: true, failIfMajorPerformanceCaveat: !software,
  });
  if (!gl || !gl.getExtension("EXT_color_buffer_float")) return null;
  const compile = (vertex, fragment) => {
    const program = gl.createProgram();
    for (const [type, text] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, fragment]]) {
      const shader = gl.createShader(type);
      gl.shaderSource(shader, text);
      gl.compileShader(shader);
      gl.attachShader(program, shader);
    }
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program) || "shader");
    const uniforms = {};
    for (let i = 0; i < gl.getProgramParameter(program, gl.ACTIVE_UNIFORMS); i++) {
      const name = gl.getActiveUniform(program, i).name;
      uniforms[name] = gl.getUniformLocation(program, name);
    }
    return { program, uniforms };
  };
  const g = { gl, canvas, width: 0, height: 0, vertexCount: 0, sphereCount: 0, indexed: false };
  g.triangles = compile(GLSL.triangleVertex, GLSL.triangleFragment);
  g.spheres = compile(GLSL.sphereVertex, GLSL.sphereFragment);
  g.range = compile(GLSL.screenVertex, GLSL.rangeFragment);
  g.edge = compile(GLSL.screenVertex, GLSL.edgeFragment);
  g.coarse = compile(GLSL.screenVertex, GLSL.coarseFragment);
  g.paint = compile(GLSL.screenVertex, GLSL.paintFragment);
  g.blur = compile(GLSL.screenVertex, GLSL.blurFragment);
  g.union = compile(GLSL.screenVertex, GLSL.unionFragment);
  g.fringe = compile(GLSL.screenVertex, GLSL.fringeFragment);
  g.asciiCell = compile(GLSL.screenVertex, GLSL.asciiCellFragment);
  g.asciiGlyph = compile(GLSL.screenVertex, GLSL.asciiGlyphFragment);
  g.blurs = {};

  // Both kinds of element are 24 bytes: three or four floats, then bytes.
  const layout = (buffer, instanced) => {
    const array = gl.createVertexArray();
    gl.bindVertexArray(array);
    gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
    const attributes = instanced
      ? [[0, 4, gl.FLOAT, false, 0], [2, 4, gl.UNSIGNED_BYTE, true, 16], [3, 4, gl.UNSIGNED_BYTE, true, 20]]
      : [[0, 3, gl.FLOAT, false, 0], [1, 4, gl.BYTE, true, 12], [2, 4, gl.UNSIGNED_BYTE, true, 16], [3, 4, gl.UNSIGNED_BYTE, true, 20]];
    for (const [index, count, type, normalized, offset] of attributes) {
      gl.enableVertexAttribArray(index);
      gl.vertexAttribPointer(index, count, type, normalized, 24, offset);
      if (instanced) gl.vertexAttribDivisor(index, 1);
    }
    return array;
  };
  g.vertexBuffer = gl.createBuffer();
  g.sphereBuffer = gl.createBuffer();
  g.vertexArray = layout(g.vertexBuffer, false);
  // The corners of the triangles, where vertices are shared between them.
  g.indexBuffer = gl.createBuffer();
  gl.bindVertexArray(g.vertexArray);
  gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, g.indexBuffer);
  g.sphereArray = layout(g.sphereBuffer, true);
  g.screenArray = gl.createVertexArray();
  gl.bindVertexArray(null);
  return g;
}

// The buffers a picture of `width` by `height` samples is built in.
function resize(g, width, height, samples) {
  if (g.width === width && g.height === height) return;
  const gl = g.gl;
  for (const texture of g.textures || []) gl.deleteTexture(texture);
  for (const frame of g.frames || []) gl.deleteFramebuffer(frame);
  if (g.depth) gl.deleteRenderbuffer(g.depth);
  for (const held of Object.values(g.blurs)) blurFree(g, held);
  g.blurs = {};
  g.textures = []; g.frames = [];
  const texture = (format, w, h, mipmapped) => {
    const made = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, made);
    gl.texStorage2D(gl.TEXTURE_2D, mipmapped ? Math.floor(Math.log2(Math.max(w, h))) + 1 : 1, format, w, h);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, mipmapped ? gl.LINEAR_MIPMAP_LINEAR : gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, mipmapped ? gl.LINEAR : gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    g.textures.push(made);
    return made;
  };
  const frame = (...attachments) => {
    const made = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, made);
    attachments.forEach((t, i) => gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0 + i, gl.TEXTURE_2D, t, 0));
    gl.drawBuffers(attachments.map((_, i) => gl.COLOR_ATTACHMENT0 + i));
    g.frames.push(made);
    return made;
  };
  g.albedo = texture(gl.RGBA8, width, height, true);
  g.id = texture(gl.RGBA8, width, height, false);
  g.normal = texture(gl.RGBA16F, width, height, true);
  g.depthTexture = texture(gl.R32F, width, height, false);
  g.geometry = frame(g.albedo, g.id, g.normal, g.depthTexture);
  g.depth = gl.createRenderbuffer();
  gl.bindRenderbuffer(gl.RENDERBUFFER, g.depth);
  gl.renderbufferStorage(gl.RENDERBUFFER, gl.DEPTH_COMPONENT24, width, height);
  gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, g.depth);
  if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) throw new Error("framebuffer");
  g.edgeTexture = texture(gl.RGBA32F, width, height, false);
  g.edgeFrame = frame(g.edgeTexture);
  g.coarseTexture = texture(gl.R8, Math.ceil(width / 4), Math.ceil(height / 4), false);
  g.coarseFrame = frame(g.coarseTexture);
  g.glow = null;
  g.ranges = [];
  for (let w = width, h = height; w > 1 || h > 1;) {
    w = Math.ceil(w / 8); h = Math.ceil(h / 8);
    const made = texture(gl.RGBA32F, w, h, false);
    g.ranges.push({ texture: made, frame: frame(made), width: w, height: h });
  }
  // Depth ranges kept while another is found, for the pictures of glass.
  g.held = [0, 1].map(() => { const made = texture(gl.RGBA32F, 1, 1, false); return { texture: made, frame: frame(made) }; });
  // The picture before it is shown: to average the samples, and for the
  // fringes of cyber.
  g.outTexture = texture(gl.RGBA8, width, height, false);
  g.outFrame = frame(g.outTexture);
  g.texture = texture;
  gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  g.width = width; g.height = height;
}

function blurFree(g, held) {
  for (const texture of held.textures) g.gl.deleteTexture(texture);
  for (const frame of held.frames) g.gl.deleteFramebuffer(frame);
}

// The radius of the renderer's blur, as `blur` in paint.zig works it: three
// box blurs of `radius`, on a copy reduced two or four times when wide.
// Returns the standard deviation of what that amounts to, in samples.
function blurSigma(radius) {
  const r = Math.max(1, Math.floor(radius));
  const factor = r >= 12 ? 4 : r >= 5 ? 2 : 1;
  const reduced = Math.max(1, Math.floor(r / factor));
  return factor * Math.sqrt(reduced * (reduced + 1));
}

// Blurs the depth and the cover of the picture in `g`'s geometry buffers,
// whose depth `range` holds, or the colours of `colour` when given, by
// `sigma` samples, and returns
// the texture: on a copy small enough that the blur is a few of its pixels
// wide, which the mipmaps already hold.
function blur(g, name, sigma, width, height, bind, colour, range) {
  const gl = g.gl;
  const top = Math.floor(Math.log2(Math.max(width, height)));
  const level = Math.min(top, Math.max(0, Math.floor(Math.log2(sigma / 1.5))));
  const w = Math.max(1, width >> level), h = Math.max(1, height >> level);
  let held = g.blurs[name];
  if (!held || held.w !== w || held.h !== h) {
    if (held) blurFree(g, held);
    held = g.blurs[name] = { w, h, textures: [], frames: [] };
    for (let i = 0; i < 2; i++) {
      const texture = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, texture);
      gl.texStorage2D(gl.TEXTURE_2D, 1, gl.RGBA16F, w, h);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      const frame = gl.createFramebuffer();
      gl.bindFramebuffer(gl.FRAMEBUFFER, frame);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, texture, 0);
      gl.drawBuffers([gl.COLOR_ATTACHMENT0]);
      held.textures.push(texture);
      held.frames.push(frame);
    }
  }
  // In pixels of the reduced copy, less what the copy and its stretching
  // back blur by themselves. A pixel of the copy is not quite as many
  // samples wide as it is high: the mipmaps round their sizes down.
  const own = cell => Math.sqrt(Math.max(sigma * sigma - cell * cell / 4, 0.09)) / cell;
  const u = g.blur.uniforms;
  gl.useProgram(g.blur.program);
  gl.viewport(0, 0, w, h);
  bind(0, g.albedo, u.uAlbedo);
  bind(1, g.normal, u.uNormal);
  bind(3, range, u.uRange);
  gl.uniform1f(u.uLevel, level);
  gl.uniform2f(u.uInverse, 1 / w, 1 / h);
  gl.bindFramebuffer(gl.FRAMEBUFFER, held.frames[0]);
  bind(2, colour || held.textures[1], u.uSource);
  gl.uniform1i(u.uFirst, colour ? 2 : 1);
  gl.uniform1f(u.uSigma, own(width / w));
  gl.uniform2f(u.uStep, 1 / w, 0);
  gl.drawArrays(gl.TRIANGLES, 0, 3);
  gl.bindFramebuffer(gl.FRAMEBUFFER, held.frames[1]);
  bind(2, held.textures[0], u.uSource);
  gl.uniform1i(u.uFirst, 0);
  gl.uniform1f(u.uSigma, own(height / h));
  gl.uniform2f(u.uStep, 0, 1 / h);
  gl.drawArrays(gl.TRIANGLES, 0, 3);
  return held.textures[1];
}

// Takes a mesh (`mesh.zig`): `vertices` and `spheres` as it lays them out,
// and how many corners of triangles and spheres there are. The corners are
// the vertices in order, or with `indices` (32-bit) those it names.
function upload(g, m) {
  const gl = g.gl;
  gl.bindVertexArray(null);
  gl.bindBuffer(gl.ARRAY_BUFFER, g.vertexBuffer);
  gl.bufferData(gl.ARRAY_BUFFER, new Uint8Array(m.vertices), gl.DYNAMIC_DRAW);
  gl.bindBuffer(gl.ARRAY_BUFFER, g.sphereBuffer);
  gl.bufferData(gl.ARRAY_BUFFER, new Uint8Array(m.spheres), gl.DYNAMIC_DRAW);
  g.indexed = !!m.indices;
  if (g.indexed) {
    gl.bindVertexArray(g.vertexArray);
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, m.indices, gl.STATIC_DRAW);
    gl.bindVertexArray(null);
  }
  g.vertexCount = m.vertexCount; g.sphereCount = m.sphereCount;
}

// The looks that take the colours of the light (takesColor in paint.zig).
const TAKES_COLOR = ["toon", "pixel", "soft", "sticker", "sketch", "wagara", "flat"];
// What the shaders are told of a light: see light.zig.
function lightsOf(light) {
  const unit = v => { const long = Math.hypot(...v) || 1; return v.map(c => c / long); };
  const share = rgb => (rgb || [255, 255, 255]).map(c => c / 255);
  const { from = null, color = null, shade = null, second = null } = light || {};
  const at = unit(from || [-0.42, 0.56, 0.72]);
  const near = 0.0233 / Math.max(Math.hypot(at[0], at[1]), 0.7);
  const strength = second ? Math.min(1, Math.max(0, second.strength)) : 0;
  return {
    from: at, color: share(color), shade, colored: !!(color || shade || strength > 0),
    second: strength > 0 ? [...unit(second.from), strength] : [0, 0, 1, 0], secondColor: share(second && second.color),
    cast: from ? [-at[0] * near, at[1] * near, -at[0] * near / 3, at[1] * near / 3] : [0.012, 0.020, 0.0040, 0.0068],
  };
}

// Draws the uploaded geometry on the canvas. `s` says how:
//   width, height   of the canvas, in pixels; `samples`: 1 or 2 a pixel,
//                   each way
//   turn            the rotation from the mesh's space to the view's, rows
//                   first (nine numbers)
//   scale           pixels per Angstrom; `shift`: where the pivot is put,
//                   from the middle, in halves of the canvas, up; `center`:
//                   the pivot in the mesh's space, or null for its origin
//   radius          of a sphere about the origin that holds everything
//   look            a name in TUNING
//   outline         width of the ink in pixels
//   detail, tint, shade, contrast, gloss, fog, dots   as `paint.Options`
//                   has them (`shade`: the contact shadows)
//   light           null for the usual one, or from, color and shade, each
//                   null for the usual, and second: null, or from, color
//                   and strength; directions are right, up and toward the
//                   reader
//   shadow          the drop shadow
//   levels          of contour and papercut; 0 for the look's own
//   paper           the colour behind, or null; `transparent` leaves it out
//   ink, dotsColor, hatchColor, hatchPaper   colours, or null for the look's
//   dotsPure, hatchInvert, hatchAngle, and hatchAngles: the angle of each
//                   class from 1 up
//   layers          the elements of each layer of glass, {vertices, spheres},
//                   or null; then `glass`: opacity, rim and shade, and
//                   ink and rimColor, colours or null
//   glyphs          the characters of the ascii look, which needs them
// Colours are [r, g, b] of 0 to 255.
function draw(g, s) {
  const lights = lightsOf(s.light);
  const gl = g.gl, look = s.look, tune = TUNING[look], outWidth = s.width, outHeight = s.height;
  if (g.canvas.width !== outWidth || g.canvas.height !== outHeight) { g.canvas.width = outWidth; g.canvas.height = outHeight; }
  const samples = s.samples;
  const width = outWidth * samples, height = outHeight * samples;
  resize(g, width, height, samples);
  const glowing = look === "neon" || look === "cyber";
  if (glowing && !g.glow) {
    // Only the looks that glow pay for the buffer the glow is blurred in.
    g.glow = g.texture(gl.RGBA16F, width, height, true);
    gl.bindFramebuffer(gl.FRAMEBUFFER, g.edgeFrame);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT1, gl.TEXTURE_2D, g.glow, 0);
    gl.drawBuffers([gl.COLOR_ATTACHMENT0, gl.COLOR_ATTACHMENT1]);
  }

  const scale = s.scale * samples, relative = s.turn;
  const deep = s.radius * 1.25 + 8;
  // Where the pivot is now.
  const centre = [0, 1].map(i => s.center ? relative[i * 3] * s.center[0] + relative[i * 3 + 1] * s.center[1] + relative[i * 3 + 2] * s.center[2] : 0);

  const bind = (unit, texture, location) => {
    gl.activeTexture(gl.TEXTURE0 + unit);
    gl.bindTexture(gl.TEXTURE_2D, texture);
    gl.uniform1i(location, unit);
  };
  // The elements of one layer of the mesh (mesh.zig's Layer), or all of it.
  const span = (counts, layer) => {
    if (layer === null) return [0, counts.reduce((a, b) => a + b, 0)];
    let first = 0;
    for (let i = 0; i < layer; i++) first += counts[i];
    return [first, counts[layer]];
  };
  // Draws the geometry of a layer into the geometry buffers.
  const geometry = layer => {
    const [vFirst, vCount] = span(s.layers ? s.layers.vertices : [g.vertexCount], layer);
    const [sFirst, sCount] = span(s.layers ? s.layers.spheres : [g.sphereCount], layer);
    gl.bindFramebuffer(gl.FRAMEBUFFER, g.geometry);
    gl.viewport(0, 0, width, height);
    gl.disable(gl.BLEND);
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LESS);
    for (let i = 0; i < 4; i++) gl.clearBufferfv(gl.COLOR, i, [0, 0, 0, 0]);
    gl.clearBufferfv(gl.DEPTH, 0, [1]);
    for (const [program, array, draw] of [
      [g.triangles, g.vertexArray, () => {
        if (vCount === 0) return;
        if (g.indexed) gl.drawElements(gl.TRIANGLES, vCount, gl.UNSIGNED_INT, 4 * vFirst); else gl.drawArrays(gl.TRIANGLES, vFirst, vCount);
      }],
      [g.spheres, g.sphereArray, () => {
        if (sCount === 0) return;
        // An instanced draw starts at the first instance by where the
        // attributes start.
        gl.bindBuffer(gl.ARRAY_BUFFER, g.sphereBuffer);
        const layout = [[0, 4, gl.FLOAT, false, 0], [2, 4, gl.UNSIGNED_BYTE, true, 16], [3, 4, gl.UNSIGNED_BYTE, true, 20]];
        for (const [index, count, type, normalized, offset] of layout) gl.vertexAttribPointer(index, count, type, normalized, 24, offset + 24 * sFirst);
        gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 4, sCount);
      }],
    ]) {
      gl.useProgram(program.program);
      gl.uniformMatrix3fv(program.uniforms.uTurn, true, relative);
      gl.uniform3f(program.uniforms.uScale, 2 * scale / width, 2 * scale / height, 1 / deep);
      gl.uniform2f(program.uniforms.uShift, s.shift[0] - centre[0] * 2 * scale / width, s.shift[1] - centre[1] * 2 * scale / height);
      gl.bindVertexArray(array);
      draw();
    }
    gl.disable(gl.DEPTH_TEST);
    gl.bindVertexArray(g.screenArray);
    for (const texture of [g.albedo, g.normal]) { gl.bindTexture(gl.TEXTURE_2D, texture); gl.generateMipmap(gl.TEXTURE_2D); }
  };
  // The nearest and farthest depth of what the geometry buffers hold.
  const depthRange = () => {
    gl.useProgram(g.range.program);
    let source = g.depthTexture;
    g.ranges.forEach((level, index) => {
      gl.bindFramebuffer(gl.FRAMEBUFFER, level.frame);
      gl.viewport(0, 0, level.width, level.height);
      bind(0, source, g.range.uniforms.uSource);
      bind(1, g.albedo, g.range.uniforms.uAlbedo);
      gl.uniform1i(g.range.uniforms.uFirst, index === 0 ? 1 : 0);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
      source = level.texture;
    });
    return source;
  };
  // The range of two pictures together, into one of the two held for it.
  const union = (a, b, into) => {
    gl.bindFramebuffer(gl.FRAMEBUFFER, g.held[into].frame);
    gl.viewport(0, 0, 1, 1);
    gl.useProgram(g.union.program);
    bind(0, a, g.union.uniforms.uA);
    bind(1, b, g.union.uniforms.uB);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    return g.held[into].texture;
  };

  // An outline is never wider than 0.6 A of structure, and a depth step
  // only counts as an edge if it is large for the pixels it is seen through.
  const requested = s.outline * samples;
  const inkWidth = requested > 0 ? Math.min(requested, Math.max((look === "cutout" ? 0.4 : 0.6) * scale, 1), look === "cutout" ? 20 : 10) : 0;
  const footprint = 1.2 * samples / scale;
  const detail = s.detail;
  const inkFrom = Math.max(tune.from / detail, footprint);
  const inkFull = Math.max(tune.full / detail, inkFrom + 2 * footprint + 0.3);
  const paper = s.paper;
  // The ink of the outline: the one given for every look; else, of pure
  // dots, the dots' colour; else the look's own.
  const pureInk = look === "comic" && s.dotsPure && s.dotsColor;
  const plain = s.ink || (pureInk ? s.dotsColor : PLAIN_INK[look] || [0x22, 0x22, 0x28]);
  const dark = look === "blueprint" || look === "chalk" || glowing;
  // A colour as a uniform has it: the last number says whether there is one.
  const given = colour => colour ? [...colour.map(v => v / 255), 1] : [0, 0, 0, 0];
  const classes = new Float32Array(128);
  s.hatchAngles.forEach((angle, at) => { classes[at + 1] = angle; });

  // Paints what the geometry buffers hold into `frame`, as `finish` in
  // paint.zig paints a picture: its edges, blurs and shading. `layer` says
  // how the picture differs from a whole one: one under the glass casts
  // no shadow, the glass is shaded less and is see-through, and what is
  // over it leaves the paper out as the glass does and casts no shadow.
  const paint = (frame, range, layer) => {
    const shade = (layer.shade === undefined ? 1 : layer.shade);
    const shadowed = s.shadow && !layer.shadowless;
    gl.bindFramebuffer(gl.FRAMEBUFFER, g.edgeFrame);
    gl.viewport(0, 0, width, height);
    gl.useProgram(g.edge.program);
    bind(0, g.albedo, g.edge.uniforms.uAlbedo);
    bind(1, g.id, g.edge.uniforms.uId);
    bind(2, g.depthTexture, g.edge.uniforms.uDepth);
    gl.uniform1f(g.edge.uniforms.uFrom, inkFrom);
    gl.uniform1f(g.edge.uniforms.uGlow, look === "neon" ? 1 : look === "cyber" ? 2 : 0);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    if (glowing) { gl.bindTexture(gl.TEXTURE_2D, g.glow); gl.generateMipmap(gl.TEXTURE_2D); }
    gl.bindFramebuffer(gl.FRAMEBUFFER, g.coarseFrame);
    gl.viewport(0, 0, Math.ceil(width / 4), Math.ceil(height / 4));
    gl.useProgram(g.coarse.program);
    bind(0, g.edgeTexture, g.coarse.uniforms.uEdge);
    gl.drawArrays(gl.TRIANGLES, 0, 3);

    // The blurs `finish` in paint.zig makes: of the depth, near and wide, for
    // the contact shadows, and of the cover for the drop shadow.
    const smallBlur = blur(g, "small", blurSigma(Math.max(1.6 * scale, 0.004 * width) / 2), width, height, bind, null, range);
    const largeBlur = blur(g, "large", blurSigma(Math.max(6 * scale, 0.022 * width) / 2), width, height, bind, null, range);
    const dropBlur = (shadowed || look === "sticker") && !dark && !["hatch", "cutout", "engraving", "line", "papercut"].includes(look)
      ? blur(g, "drop", blurSigma(0.012 * width), width, height, bind, null, range)
      : largeBlur;
    // The glow of the neon look: the edges' light, blurred as the renderer
    // blurs its ink's, and a little wider for the width the ink has there.
    const glowSigma = Math.hypot(blurSigma(Math.max(2, 0.006 * width)), 0.5 * inkWidth);
    const glowBlur = glowing ? blur(g, "glow", glowSigma, width, height, bind, g.glow, range) : g.albedo;
    const u = g.paint.uniforms;
    gl.bindFramebuffer(gl.FRAMEBUFFER, frame);
    gl.viewport(0, 0, width, height);
    gl.useProgram(g.paint.program);
    bind(0, g.albedo, u.uAlbedo);
    bind(1, g.normal, u.uNormal);
    bind(2, g.edgeTexture, u.uEdge);
    bind(3, range, u.uRange);
    bind(4, glowBlur, u.uGlow);
    bind(5, smallBlur, u.uSmall);
    bind(6, largeBlur, u.uLarge);
    bind(7, dropBlur, u.uDrop);
    bind(8, g.coarseTexture, u.uCoarse);
    bind(9, g.id, u.uId);
    gl.uniform1f(u.uGlowGain, 1.1 * Math.max(inkWidth, 1) * tune.strength);
    gl.uniform2f(u.uSize, width, height);
    gl.uniform1f(u.uScale, scale);
    gl.uniform1f(u.uSamples, samples);
    gl.uniform1i(u.uLook, LOOKS.indexOf(look));
    const occlusion = s.shade * shade;
    gl.uniform3f(u.uOcclusion, occlusion * tune.ao[0], occlusion * tune.ao[1], occlusion * tune.ao[2]);
    gl.uniform4f(u.uInk, inkWidth, inkFrom, inkFull, tune.idInk);
    gl.uniform1f(u.uInkStrength, tune.strength);
    gl.uniform1f(u.uInkTint, s.tint);
    gl.uniform1f(u.uContrast, s.contrast * shade);
    gl.uniform1f(u.uGloss, s.gloss * shade);
    gl.uniform3f(u.uLight, ...lights.from);
    gl.uniform3f(u.uLightColor, ...lights.color);
    gl.uniform4f(u.uShadeColor, ...given(lights.shade));
    gl.uniform4f(u.uSecond, ...lights.second);
    gl.uniform3f(u.uSecondColor, ...lights.secondColor);
    gl.uniform1f(u.uTinted, lights.colored && TAKES_COLOR.includes(look) ? 1 : 0);
    gl.uniform4f(u.uCast, ...lights.cast);
    gl.uniform1f(u.uDots, s.dots);
    gl.uniform4f(u.uDotsInk, ...given(s.dotsColor));
    gl.uniform1f(u.uDotsPure, s.dotsPure ? 1 : 0);
    gl.uniform1f(u.uHatchInvert, s.hatchInvert ? 1 : 0);
    gl.uniform1f(u.uLevels, s.levels || (look === "papercut" ? 7 : 16));
    gl.uniform1f(u.uHatchAngle, s.hatchAngle);
    gl.uniform4fv(u["uHatchAngles[0]"], classes);
    gl.uniform4f(u.uHatchInk, ...given(s.hatchColor));
    gl.uniform4f(u.uHatchPaper, ...given(s.hatchPaper));
    gl.uniform1f(u.uFog, s.fog * shade);
    gl.uniform1f(u.uShadow, shadowed ? 1 : 0);
    gl.uniform1f(u.uHasPaper, paper ? 1 : 0);
    gl.uniform3f(u.uPaper, ...(paper || [255, 255, 255]).map(v => v / 255));
    const ink = layer.ink || plain;
    gl.uniform3f(u.uPlainInk, ...ink.map(v => v / 255));
    gl.uniform1f(u.uOwnInk, s.ink || layer.ink ? 1 : 0);
    gl.uniform1f(u.uTransparent, layer.transparent || s.transparent ? 1 : 0);
    gl.uniform3f(u.uGlass, ...(layer.glass || [1, 0, 0]));
    gl.uniform4f(u.uRimColor, ...given(layer.rimColor));
    // A picture laid over another goes over it, premultiplied as it is.
    if (layer.over) { gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA); } else gl.disable(gl.BLEND);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    gl.disable(gl.BLEND);
  };

  // The ascii look: the characters of each cell, then the characters set.
  const letter = range => {
    gl.bindFramebuffer(gl.FRAMEBUFFER, g.edgeFrame);
    gl.viewport(0, 0, width, height);
    gl.useProgram(g.edge.program);
    bind(0, g.albedo, g.edge.uniforms.uAlbedo);
    bind(1, g.id, g.edge.uniforms.uId);
    bind(2, g.depthTexture, g.edge.uniforms.uDepth);
    gl.uniform1f(g.edge.uniforms.uFrom, inkFrom);
    gl.uniform1f(g.edge.uniforms.uGlow, 0);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    const smallBlur = blur(g, "small", blurSigma(Math.max(1.6 * scale, 0.004 * width) / 2), width, height, bind, null, range);
    const largeBlur = blur(g, "large", blurSigma(Math.max(6 * scale, 0.022 * width) / 2), width, height, bind, null, range);
    const glyphs = s.glyphs;
    // As columnsOf and rowsOf in ascii.zig.
    const columns = Math.max(1, Math.floor(outWidth / Math.max(glyphs.cell, 1)));
    const cellWidth = outWidth / columns, cellHeight = 2 * cellWidth;
    const rows = Math.max(1, Math.floor(outHeight / cellHeight));
    const top = (outHeight - cellHeight * rows) / 2;
    if (!g.cells || g.cellsSize[0] !== columns || g.cellsSize[1] !== rows) {
      if (g.cells) { gl.deleteTexture(g.cells); gl.deleteFramebuffer(g.cellsFrame); }
      g.cells = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, g.cells);
      gl.texStorage2D(gl.TEXTURE_2D, 1, gl.RGBA8, columns, rows);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
      g.cellsFrame = gl.createFramebuffer();
      gl.bindFramebuffer(gl.FRAMEBUFFER, g.cellsFrame);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, g.cells, 0);
      g.cellsSize = [columns, rows];
    }
    if (g.glyphsFrom !== glyphs) {
      if (g.glyphs) gl.deleteTexture(g.glyphs);
      g.glyphs = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, g.glyphs);
      gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.R8, glyphs.slot * glyphs.count, glyphs.slot, 0, gl.RED, gl.UNSIGNED_BYTE, glyphs.cover);
      gl.pixelStorei(gl.UNPACK_ALIGNMENT, 4);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
      g.glyphsFrom = glyphs;
    }
    const ground = paper || PAPER.ascii;
    const dark = (0.2126 * ground[0] + 0.7152 * ground[1] + 0.0722 * ground[2]) / 255 < 0.5;
    let u = g.asciiCell.uniforms;
    gl.bindFramebuffer(gl.FRAMEBUFFER, g.cellsFrame);
    gl.viewport(0, 0, columns, rows);
    gl.useProgram(g.asciiCell.program);
    bind(0, g.edgeTexture, u.uEdge);
    bind(1, g.normal, u.uNormal);
    bind(2, g.albedo, u.uAlbedo);
    bind(3, smallBlur, u.uSmall);
    bind(4, largeBlur, u.uLarge);
    bind(5, range, u.uRange);
    gl.uniform2f(u.uSize, width, height);
    gl.uniform1f(u.uSamples, samples);
    gl.uniform3f(u.uGrid, cellWidth, cellHeight, top);
    gl.uniform1i(u.uRows, rows);
    gl.uniform1f(u.uStep, 3 / Math.max(s.detail, 0.05));
    gl.uniform1f(u.uEdges, s.outline > 0 ? 1 : 0);
    const occlusion = Math.min(1, Math.max(0, s.shade));
    gl.uniform3f(u.uOcclusion, occlusion * tune.ao[0], occlusion * tune.ao[1], occlusion * tune.ao[2]);
    gl.uniform1f(u.uScale, scale);
    gl.uniform1f(u.uGloss, Math.min(2, Math.max(0, s.gloss)));
    gl.uniform3f(u.uLight, ...lights.from);
    gl.uniform4f(u.uSecond, ...lights.second);
    gl.uniform1f(u.uContrast, Math.min(4, Math.max(0, s.contrast)));
    gl.uniform1f(u.uFog, s.fog);
    gl.uniform1f(u.uDark, dark ? 1 : 0);
    gl.uniform3f(u.uPaper, ...ground.map(v => v / 255));
    gl.uniform4f(u.uInk, ...given(s.ink));
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    u = g.asciiGlyph.uniforms;
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.viewport(0, 0, outWidth, outHeight);
    gl.useProgram(g.asciiGlyph.program);
    bind(0, g.cells, u.uCells);
    bind(1, g.glyphs, u.uGlyphs);
    gl.uniform1i(u.uSlot, glyphs.slot);
    gl.uniform2i(u.uOrigin, glyphs.origin[0], glyphs.origin[1]);
    gl.uniform1f(u.uBaseline, glyphs.baseline);
    gl.uniform3f(u.uGrid, cellWidth, cellHeight, top);
    gl.uniform2i(u.uCount, columns, rows);
    gl.uniform1f(u.uHeight, outHeight);
    gl.uniform4f(u.uPaper, ...(paper ? paper.map(v => v / 255) : [0, 0, 0]), paper ? 1 : 0);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  };

  const fringed = look === "cyber";
  const lettered = look === "ascii";
  const out = !lettered && (samples > 1 || fringed) ? g.outFrame : null;
  if (lettered) {
    geometry(null);
    letter(depthRange());
  } else if (!s.layers) {
    geometry(null);
    paint(out, depthRange(), {});
  } else {
    // Glass, as `rasterize` in root.zig lays it: what is under it, the
    // glass over that as see-through as it is, and what is over it on top.
    // All three fade with depth over the range of the first two.
    const layers = s.layers, glass = s.glass, has = layer => layers.vertices[layer] + layers.spheres[layer] > 0;
    geometry(2);
    const glassRange = depthRange();
    const held = union(glassRange, glassRange, 0);
    geometry(1);
    const range = union(depthRange(), held, 1);
    paint(out, range, { shadowless: true });
    geometry(2);
    const opacity = Math.min(1, Math.max(0, glass.opacity));
    const rim = glass.rim;
    // How much of the face-on opacity a full rim clears, as glassFaceOn has it.
    const faceOn = opacity * (1 - 0.85 * Math.min(1, (1 - opacity) / 0.75) * rim);
    paint(out, range, {
      over: true, transparent: true, shade: Math.min(1, Math.max(0, glass.shade)),
      ink: glass.ink,
      glass: [rim > 0 ? faceOn : opacity, rim, 1],
      rimColor: rim > 0 ? glass.rimColor : null,
    });
    if (has(3)) {
      geometry(3);
      paint(out, range, { over: true, transparent: true, shadowless: true });
    }
  }
  if (lettered) {
    // Set straight onto the page.
  } else if (fringed) {
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.viewport(0, 0, outWidth, outHeight);
    gl.useProgram(g.fringe.program);
    bind(0, g.outTexture, g.fringe.uniforms.uPicture);
    gl.uniform1i(g.fringe.uniforms.uSamples, samples);
    gl.uniform1i(g.fringe.uniforms.uShift, Math.max(1, Math.round(0.0013 * outWidth)));
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  } else if (samples > 1) {
    // Averages the samples of each pixel.
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, g.outFrame);
    gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, null);
    gl.blitFramebuffer(0, 0, width, height, 0, 0, outWidth, outHeight, gl.COLOR_BUFFER_BIT, gl.LINEAR);
  }
  // Nothing of ours stays bound: Chrome on a Mac loses the canvas for good,
  // without an error, when it is resized while the samples are still bound to
  // be read. Every frame after that, as once a panel has been opened or
  // closed, was empty.
  gl.bindFramebuffer(gl.FRAMEBUFFER, null);
}

return { TUNING, PAPER, start, upload, draw };
})();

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
