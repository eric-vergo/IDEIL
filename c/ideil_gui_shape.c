/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Anti-aliased rounded rectangles (raylib's corners are hard-edged triangle fans): a fragment shader
 * evaluates the rounded box's signed distance d per device pixel; fill: coverage of d < 0; stroke: of
 * -thick < d < 0, inside the rect as CSS borders are; a shadow (`thick` < 0): CSS's `box-shadow: 0 0 blur`,
 * σ = blur / 2, coverage ½ erfc(d / σ√2), outside the box only. One quad per shape (the batch is flushed),
 * so rlgl gets a batch of IDEIL_GUI_BATCH (default 16) vertex buffers used in turn. Main thread only. C: raylib's Shader, Rectangle and Color pass by value; the GLSL is a string. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <rlgl.h>
static const char *FS =
  "#version 330\n"
  "in vec2 fragTexCoord; in vec4 fragColor; out vec4 finalColor;\n"
  "uniform vec4 box; uniform vec2 rt; uniform float fbh;\n"
  "void main() {\n"
  "  vec2 p = vec2(gl_FragCoord.x, fbh - gl_FragCoord.y);\n"
  "  vec2 h = box.zw * 0.5; vec2 q = abs(p - box.xy - h) - h + rt.x;\n"
  "  float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rt.x;\n"
  "  float a = clamp(0.5 - d, 0.0, 1.0);\n"
  "  if (rt.y > 0.0) a *= clamp(d + rt.y + 0.5, 0.0, 1.0);\n"
  "  if (rt.y < 0.0) { float x = d / (-rt.y * 0.7071), x2 = x * x;\n"
  "    float e = sign(x) * sqrt(1.0 - exp(-x2 * (1.2732 + 0.147 * x2) / (1.0 + 0.147 * x2)));\n"
  "    a = (0.5 - 0.5 * e) * clamp(d + 0.5, 0.0, 1.0); }\n"
  "  finalColor = vec4(fragColor.rgb, fragColor.a * a);\n"
  "}\n";
static Shader g_sh; static int g_ok = -1, g_box, g_rt, g_fbh;
static int ready(void) {  /* the shader compiled once; 1 when usable */
  if (g_ok < 0) {
    g_sh = LoadShaderFromMemory(NULL, FS);
    g_ok = IsShaderValid(g_sh) && g_sh.id != rlGetShaderIdDefault();
    if (g_ok) { g_box = GetShaderLocation(g_sh, "box"); g_rt = GetShaderLocation(g_sh, "rt"); g_fbh = GetShaderLocation(g_sh, "fbh"); }
  }
  return g_ok;
}
/* A rounded rectangle at (x, y, w, h) points, corner radius `rad` points, filled (`thick` 0) or
 * outlined `thick` points inside; `kp` device pixels per point. Falls back to raylib's shapes when
 * the shader is unavailable. */
void ideil_gui_shape(Rectangle r, float rad, float thick, Color c, float kp) {
  float m = (r.width < r.height ? r.width : r.height) / 2;
  if (rad > m) rad = m;
  if (!ready()) {
    float rn = m > 0 ? rad / m : 0;
    if (thick < 0) return;
    if (thick > 0) DrawRectangleRoundedLinesEx(r, rn, 8, thick, c); else DrawRectangleRounded(r, rn, 8, c);
    return;
  }
  rlDrawRenderBatchActive();
  float box[4] = {r.x * kp, r.y * kp, r.width * kp, r.height * kp}, rt[2] = {rad * kp, (thick < 0 ? thick / 2 : thick) * kp};
  float fbh = (float)ideil_gui_target_h();  /* with the 2x offscreen frame: that texture's height */
  BeginShaderMode(g_sh);
  SetShaderValue(g_sh, g_box, box, SHADER_UNIFORM_VEC4);
  SetShaderValue(g_sh, g_rt, rt, SHADER_UNIFORM_VEC2);
  SetShaderValue(g_sh, g_fbh, &fbh, SHADER_UNIFORM_FLOAT);
  if (thick < 0) { float m2 = -thick * 1.5f; DrawRectangleRec((Rectangle){r.x - m2, r.y - m2, r.width + 2 * m2, r.height + 2 * m2}, c); }
  else DrawRectangleRec(r, c);
  EndShaderMode();
}
static rlRenderBatch g_batch; static int g_nb = 0;
/* After InitWindow: the batch. raylib's own has one buffer, refilled at every flush (each shape, each clip)
 * while the GPU may still read it, so each flush waited for the GPU (9 ms a frame at 1000 points wide). */
void ideil_gui_batch_init(void) {
  const char *e = getenv("IDEIL_GUI_BATCH"); int n = e && atoi(e) > 0 ? atoi(e) : 16;
  if (n > 1) { g_batch = rlLoadRenderBatch(n, 4096); rlSetRenderBatchActive(&g_batch); g_nb = n; }
}
void ideil_gui_shape_unload(void) {  /* the shader and the batch freed (before CloseWindow) */
  if (g_ok > 0) UnloadShader(g_sh);
  g_ok = -1;
  if (g_nb) { rlSetRenderBatchActive(NULL); rlUnloadRenderBatch(g_batch); g_nb = 0; }
}
#endif
