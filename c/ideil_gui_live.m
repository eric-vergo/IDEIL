/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Live resize. While the user drags the window's edge, AppKit's live-resize loop runs inside raylib's event
 * poll (ideil_gui_poll_events, c/ideil_gui_pace.c) on the main thread, and no Lean frame runs. GLFW reports each new size
 * from that loop; chained after raylib's callbacks, ideil_gui_live_frame asks the Lean thread (waiting in
 * ideil_gui_on_main, c/ideil_gui_main.c) for a live frame: `IdeilGui.Loop.liveResize` lays the shown state
 * out at the new size and draws it, its raylib calls run here as jobs, and ideil_gui_present_only swaps
 * without polling. Lean objects stay on the Lean thread, raylib calls on the main thread. A size change
 * outside the poll only wakes the loop. IDEIL_GUI_LIVE=off: no hook; IDEIL_GUI_LIVE_LOG=1 logs `live <w>
 * <h> <drawn> <ms of the Lean side> <ms> <in-live-resize> t=<s> c=<ms to compose and flush> s=<ms to swap>`. Objective-C (ARC): GLFW's C callbacks,
 * raylib's SwapScreenBuffer and NSWindow.inLiveResize. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#import <QuartzCore/QuartzCore.h>
#include <lean/lean.h>
#include <stdio.h>
#include <string.h>
int ideil_gui_live_serve(int ms); void ideil_gui_live_register(void (*fn)(void));
void rlDrawRenderBatchActive(void); void SwapScreenBuffer(void);  /* raylib */
void ideil_gui_compose(void);             /* c/ideil_gui.c */
typedef struct GLFWwindow GLFWwindow;     /* GLFW (bundled in libraylib.a; no glfw3.h installed) */
typedef void (*SizeFn)(GLFWwindow *, int, int);
typedef void (*ScaleFn)(GLFWwindow *, float, float);
GLFWwindow *glfwGetCurrentContext(void);
SizeFn glfwSetWindowSizeCallback(GLFWwindow *, SizeFn);
ScaleFn glfwSetWindowContentScaleCallback(GLFWwindow *, ScaleFn);
int ideil_gui_in_poll = 0;  /* set by ideil_gui_poll_events around the poll */
static int g_drawing = 0, g_taken = 0, g_log = -1; static double g_t1, g_t2, g_t3;
static SizeFn g_size; static ScaleFn g_scale;
static lean_object *g_fn;  /* the Lean closure (IO Unit), called on the Lean thread only */
static void call_lean(void) {  /* the Lean thread: run the closure once (kept) */
  lean_inc(g_fn);
  lean_dec(lean_apply_1(g_fn, lean_io_mk_world()));
}
/* Main thread, after raylib took the new size: inside the poll, a live frame drawn by Lean; else a wake. */
void ideil_gui_live_frame(void) {
  if (!ideil_gui_in_poll || g_drawing || !g_fn) { ideil_gui_wake(); return; }
  g_drawing = 1;
  double t0 = CACurrentMediaTime();
  int ok = ideil_gui_live_serve(100);
  g_drawing = 0;
  if (g_log < 0) { const char *e = getenv("IDEIL_GUI_LIVE_LOG"); g_log = e && e[0] == '1'; }
  if (g_log) {
    NSWindow *w = IDEIL_NSWINDOW(); NSSize s = w.contentView.bounds.size;
    fprintf(stderr, "live %.0f %.0f %d %.1f %.1f %d t=%.3f c=%.1f s=%.1f\n", s.width, s.height, ok, (g_t1 - t0) * 1000,
      (CACurrentMediaTime() - t0) * 1000, (int)w.inLiveResize, t0, (g_t2 - g_t1) * 1000, (g_t3 - g_t2) * 1000);
  }
}
static int g_exp = -1;  /* EXPERIMENT IDEIL_GUI_LIVE_EXP bits: 1 refresh, 2 finish, 4 gravity, 8 caflush */
static int exp_on(int bit) { if (g_exp < 0) { const char *e = getenv("IDEIL_GUI_LIVE_EXP"); g_exp = e ? atoi(e) : 0; } return g_exp & bit; }
void glFinish(void); void ideil_gui_livelayer_present(int, int); void ideil_gui_livelayer_end(void);
static void on_size(GLFWwindow *w, int a, int b) { if (g_size) g_size(w, a, b);
  if (exp_on(1) && IDEIL_NSWINDOW().inLiveResize) return; ideil_gui_live_frame(); }
typedef void (*RefreshFn)(GLFWwindow *); RefreshFn glfwSetWindowRefreshCallback(GLFWwindow *, RefreshFn);
static void on_refresh(GLFWwindow *w) { if (exp_on(1) && IDEIL_NSWINDOW().inLiveResize) ideil_gui_live_frame(); }  /* raylib's, then a live frame */
static void on_scale(GLFWwindow *w, float a, float b) { if (g_scale) g_scale(w, a, b); ideil_gui_live_frame(); }  /* a new backing scale: the same */
/* After InitWindow and raylib's callbacks (main thread): chain the size and content-scale callbacks. */
void ideil_gui_live_hook(void) {
  GLFWwindow *w = glfwGetCurrentContext(); const char *e = getenv("IDEIL_GUI_LIVE");
  if (!w || (e && !strcmp(e, "off"))) return;  /* off: no live frames (a test baseline) */
  g_size = glfwSetWindowSizeCallback(w, on_size);
  g_scale = glfwSetWindowContentScaleCallback(w, on_scale);
  if (exp_on(1)) glfwSetWindowRefreshCallback(w, on_refresh);
  if (exp_on(16)) [[NSNotificationCenter defaultCenter] addObserverForName:NSWindowDidEndLiveResizeNotification object:nil
    queue:nil usingBlock:^(NSNotification *n) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC),
      dispatch_get_main_queue(), ^{ if (!IDEIL_NSWINDOW().inLiveResize) ideil_gui_livelayer_end(); }); }];
  if (exp_on(4)) { NSView *v = IDEIL_NSWINDOW().contentView; v.layerContentsPlacement = NSViewLayerContentsPlacementTopLeft;
    v.layer.contentsGravity = kCAGravityTopLeft; }
}
/* The live frame's end: the canvas composed and swapped, without the pace's
 * wait; the next frame repaints the whole canvas (ideil_gui_live_taken, in ideil_gui_begin). */
LEAN_EXPORT lean_obj_res ideil_gui_present_only(lean_obj_arg w) {
  ideil_gui_on_main(^{ g_t1 = CACurrentMediaTime(); ideil_gui_compose(); rlDrawRenderBatchActive(); g_t2 = CACurrentMediaTime();
    if (exp_on(16)) { NSView *v = IDEIL_NSWINDOW().contentView; NSSize b = [v convertRectToBacking:v.bounds].size;
      ideil_gui_livelayer_present((int)b.width, (int)b.height); }
    if (exp_on(2)) glFinish();
    if (!exp_on(16) || exp_on(32)) SwapScreenBuffer(); if (exp_on(2)) glFinish(); if (exp_on(8)) [CATransaction flush]; g_t3 = CACurrentMediaTime(); g_taken = 1; });
  return lean_io_result_mk_ok(lean_box(0));
}
int ideil_gui_live_taken(void) { int t = g_taken; g_taken = 0; return t; }  /* a live frame drew since the last call */
/* The live frame's Lean side (`IO Unit`), from the Lean thread that runs the loop. */
LEAN_EXPORT lean_obj_res ideil_gui_live_set(lean_obj_arg f, lean_obj_arg w) {
  if (g_fn) lean_dec(g_fn);
  g_fn = f;
  ideil_gui_live_register(call_lean);
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
