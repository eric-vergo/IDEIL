/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The drawing interface of c/ideil_r.h over raylib and rlgl: the frame, the targets, the window's size, the
 * quads, rectangles and lines, and the clip stack. The rounded boxes are c/ideil_r_raylib_sdf.c's, the
 * textures and images c/ideil_r_raylib_tex.c's. raylib draws in window points (it scales them by the
 * backing), a target in its pixels; a scaled target (the 2x frame of IDEIL_GUI_SCALE=2) through rlgl's
 * matrix, its clips set in its own pixels. Main thread only. C: raylib's structs pass by value. */
#ifdef __APPLE__
#include "ideil_r_raylib.h"
#include <rlgl.h>
static int g_scaled, g_scale = 1, g_th;  /* the current target is scaled by g_scale; its height in pixels */
static IdeilRRect g_clip[8]; static int g_depth;  /* the clip stack (c/ideil_r.h) */
void ideil_r_frame_begin(void) { ideil_r_target(NULL, 1); BeginDrawing(); }  /* the window, a new frame */
/* Draw into `t` (BeginTextureMode), scaled by `scale` through a pushed matrix; NULL: back to the window,
 * a scaled target's queue flushed and its matrix popped first. */
void ideil_r_target(IdeilRTex *t, float scale) {
  if (!t) {
    if (g_scaled) { rlDrawRenderBatchActive(); rlPopMatrix(); g_scaled = 0; }
    EndTextureMode(); return;
  }
  BeginTextureMode(t->rt);
  if (scale != 1) { rlPushMatrix(); rlScalef(scale, scale, 1); g_scaled = 1; g_scale = (int)scale; g_th = t->rt.texture.height; }
}
void ideil_r_clear(uint32_t rgba) { ClearBackground(GetColor(rgba)); }  /* the target cleared */
void ideil_r_flush(void) { rlDrawRenderBatchActive(); }  /* rlgl's batch drawn */
void ideil_r_present(void) { SwapScreenBuffer(); }  /* the window's buffers swapped */
void ideil_r_window_points(int *w, int *h) { *w = GetScreenWidth(); *h = GetScreenHeight(); }  /* points */
void ideil_r_window_pixels(int *w, int *h) { *w = GetRenderWidth(); *h = GetRenderHeight(); }  /* pixels */
float ideil_r_dpi(void) { float k = GetWindowScaleDPI().x; return k > 0 ? k : 1.0f; }  /* pixels per point */
/* DrawTexturePro without origin or rotation; a target's source rows counted from its top. */
void ideil_r_quad(IdeilRTex *t, IdeilRRect s, IdeilRRect d, uint32_t rgba) {
  if (!t) return;
  Rectangle src = {s.x, s.y, s.w, s.h};
  if (t->target) { src.y = (float)t->rt.texture.height - s.y - s.h; src.height = -s.h; }
  DrawTexturePro(t->rt.texture, src, (Rectangle){d.x, d.y, d.w, d.h}, (Vector2){0, 0}, 0, GetColor(rgba));
}
void ideil_r_rect(IdeilRRect r, uint32_t rgba) { DrawRectangleRec((Rectangle){r.x, r.y, r.w, r.h}, GetColor(rgba)); }  /* the rectangle filled */
/* raylib's DrawLineEx: the quadrilateral of the segment widened by thick / 2 on each side. */
void ideil_r_line(float x0, float y0, float x1, float y1, float thick, uint32_t rgba) {
  DrawLineEx((Vector2){x0, y0}, (Vector2){x1, y1}, thick, GetColor(rgba));
}
static IdeilRRect meet(IdeilRRect a, IdeilRRect b) {  /* the intersection of two rectangles */
  float x0 = a.x > b.x ? a.x : b.x, y0 = a.y > b.y ? a.y : b.y;
  float x1 = a.x + a.w < b.x + b.w ? a.x + a.w : b.x + b.w;
  float y1 = a.y + a.h < b.y + b.h ? a.y + a.h : b.y + b.h;
  return (IdeilRRect){x0, y0, x1 > x0 ? x1 - x0 : 0, y1 > y0 ? y1 - y0 : 0};
}
/* The scissor at `r` cut to whole units: BeginScissorMode, or in a scaled target the rectangle in its
 * pixels (rows from the bottom) after a flush. */
static void scissor(IdeilRRect r) {
  int x = (int)r.x, y = (int)r.y, w = (int)r.w, h = (int)r.h, s = g_scale;
  if (!g_scaled) { BeginScissorMode(x, y, w, h); return; }
  rlDrawRenderBatchActive(); rlEnableScissorTest(); rlScissor(s * x, g_th - s * (y + h), s * w, s * h);
}
void ideil_r_clip_push(IdeilRRect r) {  /* r met with the top; kept when fewer than eight are */
  if (g_depth > 0) r = meet(r, g_clip[g_depth - 1]);
  if (g_depth < 8) g_clip[g_depth++] = r;
  scissor(r);
}
void ideil_r_clip_pop(void) {  /* the top dropped: the one below, or none (EndScissorMode) */
  if (g_depth > 0) g_depth--;
  if (g_depth > 0) scissor(g_clip[g_depth - 1]); else EndScissorMode();
}
void ideil_r_clip_reset(void) { if (g_depth > 0) EndScissorMode(); g_depth = 0; }  /* every clip dropped */
#endif
