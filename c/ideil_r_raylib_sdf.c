/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The rounded boxes of c/ideil_r.h (`ideil_r_sdf`), anti-aliased (raylib's corners are hard-edged triangle
 * fans): a fragment shader evaluates the rounded box's signed distance d per device pixel; fill: coverage of
 * d < 0; stroke: of -thick < d < 0, inside the rect as CSS borders are; a shadow (`thick` < 0): CSS's
 * `box-shadow: 0 0 blur`, σ = blur / 2, coverage ½ erfc(d / σ√2), outside the box only. A box travels in its
 * four vertices (the offset from its centre in device pixels as the texture coordinate; the half size, and the
 * radius and thickness packed in quarter pixels, plus 2, as the normal, `flat`). The shader also draws every
 * other primitive exactly as raylib's default one does (a normal's z of 1 or less: the texture times the
 * colour), so it stays bound through a run of ops (`ideil_r_sdf_end` at its end) and the batch is not flushed
 * between a box and the text beside it; a texture change only starts a new draw in the same upload. Also the
 * backend's start and end (`ideil_r_init`, `ideil_r_shutdown`): rlgl's multi-buffered batch. Main thread
 * only. C: raylib's Shader, Rectangle and Color pass by value; the GLSL is a string. */
#ifdef __APPLE__
#include "ideil_r_raylib.h"
#include <stdlib.h>
#include <rlgl.h>
static const char *VS =
  "#version 330\n"
  "in vec3 vertexPosition; in vec2 vertexTexCoord; in vec3 vertexNormal; in vec4 vertexColor;\n"
  "out vec2 fragTexCoord; out vec4 fragColor; flat out vec3 fragShape; uniform mat4 mvp;\n"
  "void main() { fragTexCoord = vertexTexCoord; fragColor = vertexColor; fragShape = vertexNormal;\n"
  "  gl_Position = mvp * vec4(vertexPosition, 1.0); }\n";
static const char *FS =
  "#version 330\n"
  "in vec2 fragTexCoord; in vec4 fragColor; flat in vec3 fragShape; out vec4 finalColor;\n"
  "uniform sampler2D texture0; uniform vec4 colDiffuse;\n"
  "void main() {\n"
  "  if (fragShape.z < 1.5) { finalColor = texture(texture0, fragTexCoord) * colDiffuse * fragColor; return; }\n"
  "  float z = fragShape.z - 2.0, hi = floor(z / 16384.0), rad = (z - hi * 16384.0) * 0.25, th = (hi - 512.0) * 0.25;\n"
  "  vec2 q = abs(fragTexCoord) - fragShape.xy + rad;\n"
  "  float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rad;\n"
  "  float a = clamp(0.5 - d, 0.0, 1.0);\n"
  "  if (th > 0.0) a *= clamp(d + th + 0.5, 0.0, 1.0);\n"
  "  if (th < 0.0) { float x = d / (-th * 0.7071), x2 = x * x;\n"
  "    float e = sign(x) * sqrt(1.0 - exp(-x2 * (1.2732 + 0.147 * x2) / (1.0 + 0.147 * x2)));\n"
  "    a = (0.5 - 0.5 * e) * clamp(d + 0.5, 0.0, 1.0); }\n"
  "  finalColor = vec4(fragColor.rgb, fragColor.a * a);\n"
  "}\n";
static Shader g_sh; static int g_ok = -1, g_on;
static int ready(void) {  /* the shaders compiled once; 1 when usable */
  if (g_ok < 0) { g_sh = LoadShaderFromMemory(VS, FS); g_ok = IsShaderValid(g_sh) && g_sh.id != rlGetShaderIdDefault(); }
  return g_ok;
}
void ideil_r_sdf_end(void) { if (g_on) { EndShaderMode(); g_on = 0; } }  /* the default shader back (a flush) */
static int qd(float v, int hi) { int n = (int)(v * 4 + 0.5f); return n < 0 ? 0 : n > hi ? hi : n; }  /* quarter pixels, clamped */
/* A rounded box at (x, y, w, h) units, corner radius `rad`, filled (`thick` 0) or outlined `thick`
 * inside (a shadow of blur -`thick` when negative); `kp` device pixels per unit. Falls back to raylib's
 * shapes when the shader is unavailable. */
void ideil_r_sdf(IdeilRRect rr, float rad, float thick, uint32_t rgba, float kp) {
  Rectangle r = {rr.x, rr.y, rr.w, rr.h}; Color c = GetColor(rgba);
  float m = (r.width < r.height ? r.width : r.height) / 2;
  if (rad > m) rad = m;
  if (!ready()) {
    float rn = m > 0 ? rad / m : 0;
    if (thick < 0) return;
    if (thick > 0) DrawRectangleRoundedLinesEx(r, rn, 8, thick, c); else DrawRectangleRounded(r, rn, 8, c);
    return;
  }
  if (!g_on) { BeginShaderMode(g_sh); g_on = 1; }
  float t = (thick < 0 ? thick / 2 : thick) * kp;  /* device pixels; a shadow's sigma as before, negative */
  float z = (float)(qd(rad * kp, 16383) + 16384 * qd(t + 128, 1022) + 2);  /* below 2^24: exact as a float */
  float m2 = thick < 0 ? -thick * 1.5f : 0, x0 = r.x - m2, y0 = r.y - m2, x1 = r.x + r.width + m2, y1 = r.y + r.height + m2;
  Matrix tm = rlGetMatrixTransform();  /* the 2x frame's scale (ideil_r_target) applies to normals too */
  float sx = tm.m0 > 0 ? tm.m0 : 1, sy = tm.m5 > 0 ? tm.m5 : 1;
  float cx = r.x + r.width / 2, cy = r.y + r.height / 2, hx = r.width * kp / 2 / sx, hy = r.height * kp / 2 / sy;
  float vx[4] = {x0, x0, x1, x1}, vy[4] = {y0, y1, y1, y0};
  rlCheckRenderBatchLimit(4); rlSetTexture(rlGetTextureIdDefault()); rlBegin(RL_QUADS); rlColor4ub(c.r, c.g, c.b, c.a);
  for (int i = 0; i < 4; i++) { rlTexCoord2f((vx[i] - cx) * kp, (vy[i] - cy) * kp); rlNormal3f(hx, hy, z); rlVertex2f(vx[i], vy[i]); }
  rlEnd(); rlSetTexture(0); rlNormal3f(0, 0, 1);  /* the other ops' normal */
}
static rlRenderBatch g_batch; static int g_nb = 0;
/* After InitWindow: the batch. raylib's own has one buffer, refilled at every flush (each shape, each clip)
 * while the GPU may still read it, so each flush waited for the GPU (9 ms a frame at 1000 points wide). */
void ideil_r_init(void) {
  const char *e = getenv("IDEIL_GUI_BATCH"); int n = e && atoi(e) > 0 ? atoi(e) : 16;
  if (n > 1) { g_batch = rlLoadRenderBatch(n, 4096); rlSetRenderBatchActive(&g_batch); g_nb = n;
    for (int i = 0; i < n; i++) {  /* the normals (the shapes' boxes) attached: rlgl does it for its own batch only */
      rlEnableVertexArray(g_batch.vertexBuffer[i].vaoId); rlEnableVertexBuffer(g_batch.vertexBuffer[i].vboId[2]);
      rlSetVertexAttribute(2, 3, RL_FLOAT, 0, 0, 0); rlEnableVertexAttribute(2); rlDisableVertexArray(); } }
}
void ideil_r_shutdown(void) {  /* the shader and the batch freed (before CloseWindow) */
  if (g_ok > 0) UnloadShader(g_sh);
  g_ok = -1;
  if (g_nb) { rlSetRenderBatchActive(NULL); rlUnloadRenderBatch(g_batch); g_nb = 0; }
}
#endif
