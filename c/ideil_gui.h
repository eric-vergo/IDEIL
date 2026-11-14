/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Declarations shared by the raylib C files of ideil-gui (c/ideil_gui*.c); the Objective-C files use
 * c/ideil_gui_mac.h, since raylib.h clashes with AppKit. The main-thread macro, the globals of the canvas
 * and the cross-file functions (each documented where it is defined); no code but `ideil_gui_dpi`. C
 * because raylib is a C API taking structs by value. Every raylib call belongs on the main thread. */
#ifndef IDEIL_GUI_H
#define IDEIL_GUI_H
#ifdef __APPLE__
#include <lean/lean.h>
#include <raylib.h>
#include <stdlib.h>
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c: run b on the main thread, wait for it */
#define MAIN(...) ideil_gui_on_main(^{ __VA_ARGS__ })
/* Cell width/height and font size in canvas pixels (HiDPI: physical pixels), defined in
 * c/ideil_gui_win.c. g_w/g_h: the canvas size (render size); g_w = 0 forces a new canvas. */
extern int g_cw, g_ch, g_fs, g_w, g_h;
extern RenderTexture2D g_canvas;
/* The theme's clear (editor background) and cursor colours (c/ideil_gui_win.c). */
extern Color g_clear, g_cursor;
/* A pending full-window PNG path (empty: none), saved by ideil_gui_end (c/ideil_gui_win.c). */
extern char g_shot[1024];
/* c/ideil_gui_win.c: draw the stored decorations; called inside ideil_gui_end's MAIN. */
void ideil_gui_replay_decos(float k);
/* c/ideil_gui_image.c: draw the stored images (inside ideil_gui_end's MAIN); unload. */
void ideil_gui_replay_images(float k); void ideil_gui_images_unload(void);
/* c/ideil_gui_imgmem.c: the keyed bitmaps (math), replayed and unloaded by the above. */
void ideil_gui_replay_mem(float k); void ideil_gui_imgmem_unload(void);
void ideil_imgmem_draw_sub(const char *key, float x, float y, Color c, float kp);  /* chrome op 14 */
/* c/ideil_gui_font.c */
void ideil_gui_load_font(const char *path, int size);
Font *ideil_gui_font_for(int cp);
void ideil_gui_unload_fonts(void);
void ideil_gui_draw_cp(int cp, float x, float y, Color c, int cells);
Font ideil_gui_load_cps(const char *path, int size, const int *cps, int n);
/* c/ideil_gui_glyphs.c: fonts loaded on demand for code points no font has */
Font *ideil_gui_dyn_for(int cp);
Font *ideil_gui_math_for(int cp);
int ideil_gui_dyn_reload(void);
void ideil_gui_dyn_unload(void);
/* c/ideil_gui_keys.c: GLFW char/key hooks, drained by ideil_gui_poll. */
int ideil_gui_hook_keys(void);
lean_object *ideil_gui_drain_keys(lean_object *a, uint32_t mods);
/* c/ideil_gui_mbtn.c: button edges and scroll events from GLFW, drained by ideil_gui_mouse (whose
 * ideil_gui_push3 appends one event's words); c/ideil_gui_wheelinj.c: the wheel's test injection. */
int ideil_gui_hook_mouse(void); int ideil_gui_mouse_hooked(void);
lean_object *ideil_gui_drain_wheel(lean_object *a, uint32_t m, uint32_t x, uint32_t y);
lean_object *ideil_gui_push3(lean_object *a, uint32_t hdr, uint32_t x, uint32_t y);
void ideil_gui_wheel_inject_start(void);
/* c/ideil_gui_pointer.c, main thread: the window's frame changed since the last call;
 * the pointer now (content points from the top-left): 1 inside the content, 0 outside */
int ideil_gui_frame_changed(void); int ideil_gui_pointer_now(double *x, double *y);
/* c/ideil_gui_testhooks.c (the product: c/ideil_gui_nohooks.c): 1 when a step script drives the run */
int ideil_gui_scripted(void);
lean_object *ideil_gui_drain_edges(lean_object *a, float k, uint32_t *seen);
void ideil_gui_inject_start(void);  /* c/ideil_gui_inject.m */
/* Live resize: c/ideil_gui.c's compose; c/ideil_gui_live.m's poll flag, the resize hook,
 * whether a live frame was drawn since the last call; c/ideil_gui_inject3.m's size probe */
void ideil_gui_compose(void); extern int ideil_gui_in_poll; void ideil_gui_live_hook(void);
int ideil_gui_live_taken(void); void ideil_gui_live_mark(void);
/* c/ideil_gui_menu.m: regular activation policy + activate, after InitWindow. */
void ideil_gui_cocoa_activate(void);
int ideil_gui_title_unify(void);  /* c/ideil_gui_titlebar.m */
/* Pixel chrome: c/ideil_gui_ui.c (UI font, TrueType helpers), _px.c, _pxplay.c, _icons.c */
float ideil_gui_ttf_prep(unsigned char *d, int sz, int face); float ideil_gui_ttf_ratio(const char *path);
Font ideil_gui_load_face(const char *path, int face, float size, int em, const int *cps, int n);
float ideil_gui_ui_text(const char *s, float x, float y, int size, int weight, Color c, int draw, float kp);
void ideil_gui_replay_px(float k); void ideil_gui_ui_unload(void); void ideil_gui_icons_unload(void);
typedef struct { uint8_t kind; int32_t a, b, c, d, e, f; uint32_t color, s; } IdeilPxOp;  /* _px.c's ops */
IdeilPxOp *ideil_gui_px_store(int *n, const char **pool);  /* _px.c's store, replayed by _pxplay.c */
int ideil_gui_icon_draw(int cp, float x, float y, int size, Color c, float kp);
void ideil_gui_image_px(const char *path, Rectangle r);  /* c/ideil_gui_image.c, chrome op 9 */
/* c/ideil_gui_tiles.c (the canvas tile by tile, the cursor at a point); _px.c's under layer */
void ideil_gui_blit(float k); void ideil_gui_cursor_px(float k); void ideil_gui_replay_px_under(float k);
void ideil_gui_blit_at(int col, int row, int cols, int rows, float x, float y, float k);  /* the sub-point ops */
void ideil_gui_rule_sub(float x, float y, float w, float h, Color c, float kp);
void ideil_gui_glyph_sub(int cp, float x, float y, float size, int face, int mirror, Color c, float kp);
/* c/ideil_gui_shape.c (anti-aliased rounded rectangles) */
void ideil_gui_shape(Rectangle r, float rad, float thick, Color c, float kp); void ideil_gui_shape_unload(void);
void ideil_gui_batch_init(void);  /* rlgl's multi-buffered batch */
/* c/ideil_gui_uitext.c (UI text from CoreText glyphs, c/ideil_gui_ct.m) */
int ideil_gui_uitext_on(void); float ideil_gui_uitext_box(int size, int weight); void ideil_gui_uitext_unload(void);
float ideil_gui_uitext(const char *s, float x, float y, int size, int weight, Color c, int draw, float kp);
typedef struct { int cp, key, page, x, y, w, h, ox, oy; float adv; } IdeilGlyph;  /* an atlas entry */
IdeilGlyph *ideil_gui_glyph(int cp, int size, float k, int weight, int fid); Texture2D ideil_gui_glyph_page(int page);
int ideil_gui_mono_draw(int cp, float x, float y, Color c, int cells, int bold);  /* c/ideil_gui_monotext.c */
void ideil_gui_mono_font(const char *path, int em);
/* c/ideil_gui_scale.c: the 2x offscreen frame of IDEIL_GUI_SCALE=2 on a 1x display (a test hook).
 * ideil_gui_dpi: the backing scale, pixels per point; IDEIL_GUI_SCALE=1 forces 1 (no FLAG_WINDOW_HIGHDPI,
 * so 1x rendering can be captured on a Retina display), =2 forces 2; else raylib's DPI scale. */
int ideil_gui_offscreen(void); int ideil_gui_render_w(void); int ideil_gui_render_h(void); int ideil_gui_target_h(void);
void ideil_gui_scissor(int x, int y, int w, int h); void ideil_gui_target_begin(void); int ideil_gui_target_end(void);
void ideil_gui_target_unload(void); void ideil_gui_wk_scale(void *view); double ideil_gui_wk_div(double screen);
static inline float ideil_gui_dpi(void) { const char *e = getenv("IDEIL_GUI_SCALE"); if (e && e[0] == '1' && !e[1]) return 1.0f;
  if (e && e[0] == '2' && !e[1]) return 2.0f;
  float k = GetWindowScaleDPI().x; return k > 0 ? k : 1.0f; }
#endif
#endif
