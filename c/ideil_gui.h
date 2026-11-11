/* IDEiL GUI shared declarations (WP2-P8), included by the raylib shims c/ideil_gui*.c.
 * Under 100 lines; see docs/PURITY.md. No code but `ideil_gui_dpi`: the main-thread macro and the globals that
 * c/ideil_gui.c (drawing), c/ideil_gui_win.c (cells, size), c/ideil_gui_font.c and
 * c/ideil_gui_input.c (mouse in canvas pixels) share. */
#ifndef IDEIL_GUI_H
#define IDEIL_GUI_H
#ifdef __APPLE__
#include <lean/lean.h>
#include <raylib.h>
#include <stdlib.h>
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */
#define MAIN(...) ideil_gui_on_main(^{ __VA_ARGS__ })
/* Cell width/height and font size in canvas pixels (HiDPI: physical pixels), defined in
 * c/ideil_gui_win.c. g_w/g_h: the canvas size (render size); g_w = 0 forces a new canvas. */
extern int g_cw, g_ch, g_fs, g_w, g_h;
extern RenderTexture2D g_canvas;
/* Round 5 V2: the theme's clear (editor background) and cursor colours (c/ideil_gui_win.c). */
extern Color g_clear, g_cursor;
/* QA-0: a pending full-window PNG path (empty: none), saved by ideil_gui_end (c/ideil_gui_win.c). */
extern char g_shot[1024];
/* c/ideil_gui_win.c (WP3-U1): draw the stored decorations; called inside ideil_gui_end's MAIN. */
void ideil_gui_replay_decos(float k);
/* c/ideil_gui_image.c (round 4 C3): draw the stored images (inside ideil_gui_end's MAIN); unload. */
void ideil_gui_replay_images(float k); void ideil_gui_images_unload(void);
/* c/ideil_gui_imgmem.c (round 6 M2): the keyed bitmaps (math), replayed and unloaded by the above. */
void ideil_gui_replay_mem(float k); void ideil_gui_imgmem_unload(void);
/* c/ideil_gui_font.c */
void ideil_gui_load_font(const char *path, int size);
Font *ideil_gui_font_for(int cp);
void ideil_gui_unload_fonts(void);
void ideil_gui_draw_cp(int cp, float x, float y, Color c, int cells);
Font ideil_gui_load_cps(const char *path, int size, const int *cps, int n);
/* c/ideil_gui_glyphs.c (F-A, QA6-A01): fonts loaded on demand for code points no font has */
Font *ideil_gui_dyn_for(int cp);
Font *ideil_gui_math_for(int cp);
int ideil_gui_dyn_reload(void);
void ideil_gui_dyn_unload(void);
/* c/ideil_gui_keys.c (F-A): GLFW char/key hooks, drained by ideil_gui_poll. */
int ideil_gui_hook_keys(void);
lean_object *ideil_gui_drain_keys(lean_object *a, uint32_t mods);
/* c/ideil_gui_mbtn.c (round 5 F-3): button edges and wheel sums from GLFW, drained by ideil_gui_mouse. */
int ideil_gui_hook_mouse(void); int ideil_gui_mouse_hooked(void); Vector2 ideil_gui_take_wheel(void);
/* round 5 R (V-4), c/ideil_gui_inject.m, main thread: the window's frame changed since the last call;
 * the pointer now (content points from the top-left): 1 inside the content, 0 outside */
int ideil_gui_frame_changed(void); int ideil_gui_pointer_now(double *x, double *y);
lean_object *ideil_gui_drain_edges(lean_object *a, float k, uint32_t *seen);
void ideil_gui_inject_start(void);  /* c/ideil_gui_inject.m (round 5 F-3) */
/* Round 6 A4 (live resize): c/ideil_gui.c's compose; c/ideil_gui_live.m's poll flag, the resize hook,
 * whether a live frame was drawn since the last call; c/ideil_gui_inject3.m's size probe */
void ideil_gui_compose(void); extern int ideil_gui_in_poll; void ideil_gui_live_hook(void);
int ideil_gui_live_taken(void); void ideil_gui_live_mark(void);
/* c/ideil_gui_menu.m (WP3-U3): regular activation policy + activate, after InitWindow. */
void ideil_gui_cocoa_activate(void);
int ideil_gui_title_unify(void);  /* round 5 V4: c/ideil_gui_titlebar.m */
/* Round 5 V1 (pixel chrome): c/ideil_gui_ui.c (UI font, TrueType helpers), _px.c, _icons.c */
float ideil_gui_ttf_prep(unsigned char *d, int sz, int face); float ideil_gui_ttf_ratio(const char *path);
Font ideil_gui_load_face(const char *path, int face, float size, int em, const int *cps, int n);
float ideil_gui_ui_text(const char *s, float x, float y, int size, int weight, Color c, int draw, float kp);
void ideil_gui_replay_px(float k); void ideil_gui_ui_unload(void); void ideil_gui_icons_unload(void);
int ideil_gui_icon_draw(int cp, float x, float y, int size, Color c, float kp);
void ideil_gui_image_px(const char *path, Rectangle r);  /* round 6 A1b: c/ideil_gui_image.c, chrome op 9 */
/* Round 5 V3: c/ideil_gui_tiles.c (the canvas tile by tile, the cursor at a point); _px.c's under layer */
void ideil_gui_blit(float k); void ideil_gui_cursor_px(float k); void ideil_gui_replay_px_under(float k);
/* Round 5 V4: c/ideil_gui_shape.c (anti-aliased rounded rectangles) */
void ideil_gui_shape(Rectangle r, float rad, float thick, Color c, float kp); void ideil_gui_shape_unload(void);
/* Round 5 V4: c/ideil_gui_uitext.c (UI text from CoreText glyphs, c/ideil_gui_ct.m) */
int ideil_gui_uitext_on(void); float ideil_gui_uitext_box(int size, int weight); void ideil_gui_uitext_unload(void);
float ideil_gui_uitext(const char *s, float x, float y, int size, int weight, Color c, int draw, float kp);
typedef struct { int cp, key, page, x, y, w, h, ox, oy; float adv; } IdeilGlyph;  /* an atlas entry */
IdeilGlyph *ideil_gui_glyph(int cp, int size, float k, int weight, int fid); Texture2D ideil_gui_glyph_page(int page);
int ideil_gui_mono_draw(int cp, float x, float y, Color c, int cells, int bold);  /* c/ideil_gui_monotext.c */
void ideil_gui_mono_font(const char *path, int em);
/* Round 5 V6: the backing scale (points -> pixels); IDEIL_GUI_SCALE=1 forces a 1x backing store
 * (no FLAG_WINDOW_HIGHDPI) so 1x rendering can be captured on a Retina display; round 6 T0:
 * IDEIL_GUI_SCALE=2 renders at 2x on a 1x display too (c/ideil_gui_scale.c: a 2x offscreen frame). */
int ideil_gui_offscreen(void); int ideil_gui_render_w(void); int ideil_gui_render_h(void); int ideil_gui_target_h(void);
void ideil_gui_scissor(int x, int y, int w, int h); void ideil_gui_target_begin(void); int ideil_gui_target_end(void);
void ideil_gui_target_unload(void); void ideil_gui_wk_scale(void *view); double ideil_gui_wk_div(double screen);
static inline float ideil_gui_dpi(void) { const char *e = getenv("IDEIL_GUI_SCALE"); if (e && e[0] == '1' && !e[1]) return 1.0f;
  if (e && e[0] == '2' && !e[1]) return 2.0f;
  float k = GetWindowScaleDPI().x; return k > 0 ? k : 1.0f; }
#endif
#endif
