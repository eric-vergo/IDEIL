/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * A test hook, the 2x offscreen frame: with IDEIL_GUI_SCALE=2, on a 1x or a 2x window, the canvas is made at 2
 * pixels per point and the frame is composed into a 2x target (c/ideil_r.h, scale 2), then drawn onto the
 * window at half size; shots read that target, so scripted runs give a Retina display's image on any display.
 * Otherwise nothing changes. Main thread. C: the frame's other steps are C (c/ideil_gui.c). */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <string.h>
static IdeilRTex *g_big; static int g_bw = 0, g_bh = 0, g_on = -1, g_active = 0;
int ideil_gui_offscreen(void) {  /* 1 when IDEIL_GUI_SCALE=2, whatever the backing (a hidden window's is stale) */
  if (g_on < 0) { const char *e = getenv("IDEIL_GUI_SCALE"); g_on = e && !strcmp(e, "2"); }
  return g_on;
}
/* _render_w / _render_h: the canvas size in pixels, the window's framebuffer, or 2x its points offscreen. */
int ideil_gui_render_w(void) {
  int w, h; if (ideil_gui_offscreen()) { ideil_r_window_points(&w, &h); return 2 * w; }
  ideil_r_window_pixels(&w, &h); return w;
}
int ideil_gui_render_h(void) {
  int w, h; if (ideil_gui_offscreen()) { ideil_r_window_points(&w, &h); return 2 * h; }
  ideil_r_window_pixels(&w, &h); return h;
}
/* Start of the composed frame (inside ideil_gui_compose, after the frame began): the 2x target, made at
 * the window's size, drawn into at scale 2 and cleared. */
void ideil_gui_target_begin(void) {
  if (!ideil_gui_offscreen()) return;
  int w, h; ideil_r_window_points(&w, &h); w *= 2; h *= 2;
  if (w != g_bw || h != g_bh) {
    ideil_r_texture_free(g_big);
    g_big = ideil_r_target_new(w, h); g_bw = w; g_bh = h;
    ideil_r_texture_filter(g_big, IDEIL_R_BILINEAR);
  }
  ideil_r_target(g_big, 2); g_active = 1;
  ideil_r_clear(g_clear);
}
/* End of the composed frame: a requested shot is saved from the 2x target (opaque RGB, as the window's
 * readback gives), then the target goes onto the window. 1 = the shot was handled. */
int ideil_gui_target_end(void) {
  if (!g_active) return 0;
  ideil_r_target(NULL, 1); g_active = 0;
  if (g_shot[0]) {
    IdeilRImage im;
    if (ideil_r_readback(g_big, &im)) { ideil_r_png_save(g_shot, &im, 1); ideil_r_image_free(&im); }
    g_shot[0] = 0;
  }
  int sw, sh; ideil_r_window_points(&sw, &sh);
  ideil_r_quad(g_big, (IdeilRRect){0, 0, (float)g_bw, (float)g_bh}, (IdeilRRect){0, 0, (float)sw, (float)sh}, 0xFFFFFFFFu);
  return 1;
}
void ideil_gui_target_unload(void) { ideil_r_texture_free(g_big); g_big = NULL; g_bw = g_bh = 0; }  /* the 2x target freed */
#endif
