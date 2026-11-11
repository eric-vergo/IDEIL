/* IDEiL GUI anti-aliased rounded rectangles (round 5 V4, docs/decisions/WP5-V4-rendering.md),
 * linked only into ideil-gui. Under 100 lines; see docs/PURITY.md. raylib's DrawRectangleRounded
 * draws its corners as 8 hard-edged triangle fans (stair-stepped arcs, broken 1 point outlines on
 * Retina); VS Code's corners are the browser's: exact arcs with one device pixel of coverage
 * anti-aliasing. A fragment shader evaluates the rounded box's signed distance per device pixel
 * instead (fill: coverage of d < 0; stroke: of -thick < d < 0, the outline inside the rect, as
 * CSS borders are; a shadow, `thick` < 0: CSS's `box-shadow: 0 0 blur`, σ = blur / 2, coverage
 * 1/2 erfc(d / σ√2) from the box's distance, outside the box only: what is under it stays). Each
 * shape is one quad with its own uniforms (the batch is flushed per shape). Main thread only. */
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
static int ready(void) {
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
  float fbh = (float)ideil_gui_target_h();  /* T0: the 2x offscreen texture's height */
  BeginShaderMode(g_sh);
  SetShaderValue(g_sh, g_box, box, SHADER_UNIFORM_VEC4);
  SetShaderValue(g_sh, g_rt, rt, SHADER_UNIFORM_VEC2);
  SetShaderValue(g_sh, g_fbh, &fbh, SHADER_UNIFORM_FLOAT);
  if (thick < 0) { float m2 = -thick * 1.5f; DrawRectangleRec((Rectangle){r.x - m2, r.y - m2, r.width + 2 * m2, r.height + 2 * m2}, c); }
  else DrawRectangleRec(r, c);
  EndShaderMode();
}
void ideil_gui_shape_unload(void) { if (g_ok > 0) UnloadShader(g_sh); g_ok = -1; }
#endif
