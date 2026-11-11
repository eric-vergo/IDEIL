/* IDEiL GUI live resize (round 6 A4, QA8-308; docs/decisions/WP6-A4-resize.md), linked only into
 * ideil-gui. Objective-C, ARC. Under 100 lines; see docs/PURITY.md.
 * While the user drags the window's edge, AppKit's live-resize loop runs inside raylib's event
 * poll (EndDrawing in ideil_gui_end), on the main thread, and no Lean frame runs: the last frame
 * was shown stretched. GLFW reports each new size from that loop (windowDidResize: -> raylib's
 * framebuffer-size callback, then the window-size callback; a display with another scale: the
 * content-scale callback). Chained after raylib's callbacks, ideil_gui_live_frame asks the Lean
 * thread, which is waiting for the poll's job in ideil_gui_on_main (c/ideil_gui_main.c), for a
 * live frame: `IdeilGui.Loop.liveResize` lays the shown state out at the new size (no event, no
 * update) and draws it; its raylib calls come back here as jobs, run on this thread, and its last
 * one, ideil_gui_present_only (c/ideil_gui.c), swaps without polling. Lean objects stay on the
 * Lean thread, raylib calls on the main thread. A size change outside the poll (the idle wait)
 * only wakes the loop. IDEIL_GUI_LIVE=off: no hook. IDEIL_GUI_LIVE_LOG=1 logs `live <w> <h> <drawn> <ms
 * to the swap> <ms> <in-live-resize> t=<s>`. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include <lean/lean.h>
#include <stdio.h>
#include <string.h>
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */
int ideil_gui_live_serve(int ms); void ideil_gui_live_register(void (*fn)(void));
void ideil_gui_wake(void);                /* c/ideil_gui_idle.m */
void *GetWindowHandle(void); void rlDrawRenderBatchActive(void); void SwapScreenBuffer(void);  /* raylib */
void ideil_gui_compose(void);             /* c/ideil_gui.c */
typedef struct GLFWwindow GLFWwindow;     /* GLFW (bundled in libraylib.a; no glfw3.h installed) */
typedef void (*SizeFn)(GLFWwindow *, int, int);
typedef void (*ScaleFn)(GLFWwindow *, float, float);
GLFWwindow *glfwGetCurrentContext(void);
SizeFn glfwSetWindowSizeCallback(GLFWwindow *, SizeFn);
ScaleFn glfwSetWindowContentScaleCallback(GLFWwindow *, ScaleFn);
int ideil_gui_in_poll = 0;  /* set by ideil_gui_end around EndDrawing */
static int g_drawing = 0, g_taken = 0, g_log = -1; static double g_t1;
static SizeFn g_size; static ScaleFn g_scale;
static lean_object *g_fn;  /* the Lean closure (IO Unit), called on the Lean thread only */
static void call_lean(void) {
  lean_inc(g_fn);
  lean_dec(lean_apply_1(g_fn, lean_io_mk_world()));
}
/* Main thread, after raylib took the new size. */
void ideil_gui_live_frame(void) {
  if (!ideil_gui_in_poll || g_drawing || !g_fn) { ideil_gui_wake(); return; }
  g_drawing = 1;
  double t0 = CACurrentMediaTime();
  int ok = ideil_gui_live_serve(100);
  g_drawing = 0;
  if (g_log < 0) { const char *e = getenv("IDEIL_GUI_LIVE_LOG"); g_log = e && e[0] == '1'; }
  if (g_log) {
    NSWindow *w = (__bridge NSWindow *)GetWindowHandle(); NSSize s = w.contentView.bounds.size;
    fprintf(stderr, "live %.0f %.0f %d %.1f %.1f %d t=%.3f\n", s.width, s.height, ok, (g_t1 - t0) * 1000,
      (CACurrentMediaTime() - t0) * 1000, (int)w.inLiveResize, t0);
  }
}
static void on_size(GLFWwindow *w, int a, int b) { if (g_size) g_size(w, a, b); ideil_gui_live_frame(); }
static void on_scale(GLFWwindow *w, float a, float b) { if (g_scale) g_scale(w, a, b); ideil_gui_live_frame(); }
/* After InitWindow and raylib's callbacks (main thread). */
void ideil_gui_live_hook(void) {
  GLFWwindow *w = glfwGetCurrentContext(); const char *e = getenv("IDEIL_GUI_LIVE");
  if (!w || (e && !strcmp(e, "off"))) return;  /* off: the old behaviour (a test baseline) */
  g_size = glfwSetWindowSizeCallback(w, on_size);
  g_scale = glfwSetWindowContentScaleCallback(w, on_scale);
}
/* The live frame's end: the canvas composed and swapped, without EndDrawing's event poll and frame
 * wait; the next frame repaints the whole canvas (ideil_gui_live_taken, in ideil_gui_begin). */
LEAN_EXPORT lean_obj_res ideil_gui_present_only(lean_obj_arg w) {
  ideil_gui_on_main(^{ g_t1 = CACurrentMediaTime(); ideil_gui_compose(); rlDrawRenderBatchActive(); SwapScreenBuffer(); g_taken = 1; });
  return lean_io_result_mk_ok(lean_box(0));
}
int ideil_gui_live_taken(void) { int t = g_taken; g_taken = 0; return t; }
/* The live frame's Lean side (`IO Unit`), from the Lean thread that runs the loop. */
LEAN_EXPORT lean_obj_res ideil_gui_live_set(lean_obj_arg f, lean_obj_arg w) {
  if (g_fn) lean_dec(g_fn);
  g_fn = f;
  ideil_gui_live_register(call_lean);
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
