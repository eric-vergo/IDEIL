/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Declarations shared by the C files of ideil-gui (c/ideil_gui*.c); the Objective-C files use
 * c/ideil_gui_mac.h. The main-thread macro, the globals of the canvas and the cross-file functions (each
 * documented where it is defined); no code but `ideil_gui_dpi`. The files draw through
 * c/ideil_r.h only; the window's and the input's raylib calls are in the files that include raylib's header
 * themselves (the native build's are c/ideil_gui_nwin.m and c/ideil_gui_ninput.m). Every drawing and window call belongs on the main thread. C: the files it serves are C. */
#ifndef IDEIL_GUI_H
#define IDEIL_GUI_H
#ifdef __APPLE__
#include <lean/lean.h>
#include "ideil_r.h"
#include <stdlib.h>
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c: run b on the main thread, wait for it */
#define MAIN(...) ideil_gui_on_main(^{ __VA_ARGS__ })
/* Cell width/height in canvas pixels (HiDPI: physical pixels), defined in c/ideil_gui_win.c.
 * g_w/g_h: the canvas size (render size); g_w = 0 forces a new canvas. */
extern int g_cw, g_ch, g_w, g_h;
extern IdeilRTex *g_canvas;  /* the cell canvas, a target of c/ideil_r.h */
/* The theme's clear colour (editor background), 0xRRGGBBAA (c/ideil_gui_win.c). */
extern uint32_t g_clear;
/* c/ideil_gui_win.c: 1 when ideil_gui_end reads back the window for a shot; the shot's pixels kept for Lean
 * (rgb: its alpha is to be dropped). */
extern int g_shot; void ideil_gui_shot_keep(IdeilRImage *im, int rgb);
/* c/ideil_gui_image.c: every texture of Lean's caches freed (c/ideil_gui_imgmem.c's table). */
void ideil_gui_images_unload(void); void ideil_gui_imgmem_unload(void);
/* c/ideil_gui_keys.c: GLFW char/key hooks, drained by ideil_gui_poll. */
int ideil_gui_hook_keys(void);
lean_object *ideil_gui_drain_keys(lean_object *a, uint32_t mods);
/* c/ideil_gui_mbtn.c: button edges and scroll events from GLFW, drained by ideil_gui_mouse (whose
 * c/ideil_gui_words.c packs the words); c/ideil_gui_wheelinj.c: the wheel's test injection. */
int ideil_gui_hook_mouse(void); int ideil_gui_mouse_hooked(void);
lean_object *ideil_gui_drain_wheel(lean_object *a, uint32_t m, uint32_t x, uint32_t y);
/* c/ideil_gui_words.c: one event's 3 words; one scroll event's words (shared with the native view). */
lean_object *ideil_gui_push3(lean_object *a, uint32_t hdr, uint32_t x, uint32_t y);
lean_object *ideil_gui_wheel_words(lean_object *a, double dx, double dy, uint32_t m, uint32_t x, uint32_t y);
void ideil_gui_wheel_inject_start(void);
void ideil_gui_window_resize(int w, int h);  /* c/ideil_gui_input.c: the window's content, points */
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
/* c/ideil_gui_frame.c: the cells and font at the start; everything unloaded at the close. The window's
 * (c/ideil_gui.c, c/ideil_gui_nwin.m): its display's refresh rate (0: unknown), a function after each size
 * or scale change. c/ideil_gui_trace.c: the event poll's start, for the frame trace. */
void ideil_gui_cells_init(uint32_t cw, uint32_t ch, uint32_t fs, const char *font); void ideil_gui_unload(void);
int ideil_gui_display_hz(void); void ideil_gui_live_attach(void (*fn)(void)); void ideil_gui_stamp_poll(void);
/* c/ideil_gui_menu.m: regular activation policy + activate, after InitWindow. */
void ideil_gui_cocoa_activate(void);
int ideil_gui_title_unify(void);  /* c/ideil_gui_titlebar.m */
/* The frame's primitives (c/ideil_gui_pxplay.c), inside ideil_gui_end's MAIN */
void ideil_gui_replay_frame(void);
void ideil_gui_mono_font(const char *path, int em);  /* c/ideil_gui_monotext.c */
/* c/ideil_gui_scale.c: the 2x offscreen frame of IDEIL_GUI_SCALE=2 on a 1x display (a test hook).
 * ideil_gui_dpi: the backing scale, pixels per point; IDEIL_GUI_SCALE=1 forces 1 (no FLAG_WINDOW_HIGHDPI,
 * so 1x rendering can be captured on a Retina display), =2 forces 2; else the window's (c/ideil_r.h). */
int ideil_gui_offscreen(void); int ideil_gui_render_w(void); int ideil_gui_render_h(void);
void ideil_gui_target_begin(void); int ideil_gui_target_end(void);
void ideil_gui_target_unload(void);
static inline float ideil_gui_dpi(void) { const char *e = getenv("IDEIL_GUI_SCALE"); if (e && e[0] == '1' && !e[1]) return 1.0f;
  if (e && e[0] == '2' && !e[1]) return 2.0f;
  return ideil_r_dpi(); }
#endif
#endif
