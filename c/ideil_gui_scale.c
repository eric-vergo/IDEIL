/* IDEiL GUI 2x offscreen backing (round 6 T0), linked only into ideil-gui. Under 100 lines; see
 * docs/PURITY.md and docs/decisions/WP6-T0-display.md. Test hook: with IDEIL_GUI_SCALE=2 on a window
 * whose backing is 1x (a non-Retina display), the canvas is made at 2 pixels per point, and the frame
 * is composed into a 2x render texture (window points scaled by 2, as raylib's Retina viewport does)
 * that is then drawn onto the window at half size. Shots read that texture, so a scripted run gives
 * the same 2880 x 1800 image as on a Retina display, and the goldens compare on any display.
 * On a 2x backing (or without the variable) nothing changes: the window's framebuffer is used. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <rlgl.h>
#include <string.h>
#include <objc/message.h>
#include <objc/runtime.h>
static RenderTexture2D g_big; static int g_bw = 0, g_bh = 0, g_on = -1, g_active = 0;
int ideil_gui_offscreen(void) {
  if (g_on < 0) { const char *e = getenv("IDEIL_GUI_SCALE"); g_on = e && !strcmp(e, "2"); }
  return g_on && GetWindowScaleDPI().x < 1.5f;
}
/* The canvas size in pixels: the window's framebuffer, or 2x its points offscreen. */
int ideil_gui_render_w(void) { return ideil_gui_offscreen() ? 2 * GetScreenWidth() : GetRenderWidth(); }
int ideil_gui_render_h(void) { return ideil_gui_offscreen() ? 2 * GetScreenHeight() : GetRenderHeight(); }
/* The height of the framebuffer being drawn (the shape shader flips gl_FragCoord with it). */
int ideil_gui_target_h(void) { return g_active ? g_bh : GetRenderHeight(); }
/* BeginScissorMode in window points; offscreen the rectangle is set in the 2x texture's pixels. */
void ideil_gui_scissor(int x, int y, int w, int h) {
  if (!g_active) { BeginScissorMode(x, y, w, h); return; }
  rlDrawRenderBatchActive(); rlEnableScissorTest(); rlScissor(2 * x, g_bh - 2 * (y + h), 2 * w, 2 * h);
}
/* Start of the composed frame (inside ideil_gui_compose, after BeginDrawing). */
void ideil_gui_target_begin(void) {
  if (!ideil_gui_offscreen()) return;
  int w = 2 * GetScreenWidth(), h = 2 * GetScreenHeight();
  if (w != g_bw || h != g_bh) {
    if (g_bw) UnloadRenderTexture(g_big);
    g_big = LoadRenderTexture(w, h); g_bw = w; g_bh = h;
    SetTextureFilter(g_big.texture, TEXTURE_FILTER_BILINEAR);
  }
  BeginTextureMode(g_big); rlPushMatrix(); rlScalef(2, 2, 1); g_active = 1;
  ClearBackground(g_clear);
}
/* End of the composed frame: a requested shot is saved from the 2x texture (opaque RGB, as
 * LoadImageFromScreen gives), then the texture goes onto the window. 1 = the shot was handled. */
int ideil_gui_target_end(void) {
  if (!g_active) return 0;
  rlDrawRenderBatchActive(); rlPopMatrix(); EndTextureMode(); g_active = 0;
  if (g_shot[0]) {
    Image im = LoadImageFromTexture(g_big.texture); ImageFlipVertical(&im);
    ImageFormat(&im, PIXELFORMAT_UNCOMPRESSED_R8G8B8); ExportImage(im, g_shot); UnloadImage(im); g_shot[0] = 0;
  }
  DrawTexturePro(g_big.texture, (Rectangle){0, 0, (float)g_bw, (float)-g_bh},
    (Rectangle){0, 0, (float)GetScreenWidth(), (float)GetScreenHeight()}, (Vector2){0, 0}, 0, WHITE);
  return 1;
}
void ideil_gui_target_unload(void) { if (g_bw) UnloadRenderTexture(g_big); g_bw = g_bh = 0; }
/* The math view (c/ideil_gui_math.m) typesets at the window's device scale; offscreen it is told 2x
 * (WebKit's `_setOverrideDeviceScaleFactor:`, the hook of WebKit's own tests) so the formula bitmaps
 * are drawn at 2x, not a 1x rendering scaled up. Without that method nothing is set. */
static int g_wk2 = 0;  /* 1: the math view renders at 2x */
void ideil_gui_wk_scale(void *view) {
  if (!view || !ideil_gui_offscreen()) return;
  SEL s = sel_registerName("_setOverrideDeviceScaleFactor:"), r = sel_registerName("respondsToSelector:");
  if (((BOOL (*)(void *, SEL, SEL))objc_msgSend)(view, r, s)) { ((void (*)(void *, SEL, double))objc_msgSend)(view, s, 2.0); g_wk2 = 1; }
}
/* The device scale the math view's snapshots are rendered at (the snapshot width is in its points). */
double ideil_gui_wk_div(double screen) { return g_wk2 ? 2.0 : screen; }
#endif
