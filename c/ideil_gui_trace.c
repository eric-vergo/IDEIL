/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The frame's end and its timestamps. ideil_gui_end_frame is raylib's EndDrawing taken apart: the batch
 * flush, the swap and the wait to the display's pace (c/ideil_gui_pace.c); the event poll is not here but at
 * the start of the loop's next step (ideil_gui_poll_events). The steps are stamped: with IDEIL_GUI_TRACE=1
 * it prints `ftc` per frame, the GLFW callbacks stamp the frame's first input, each scroll callback prints
 * `fwh` (format: docs/status/WP7-FE1.md and WP7-FE6.md, reader scripts/trace-stats.py). Times are CLOCK_MONOTONIC_RAW in ns, the clock of Lean's IO.monoNanosNow.
 * Main thread only (callbacks run inside the poll). C: raylib's frame calls and GLFW's callbacks are C API. */
#ifdef __APPLE__
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <stdint.h>
#include "ideil_gui.h"
#include <rlgl.h>
typedef struct GLFWwindow GLFWwindow;
typedef void (*CharFn)(GLFWwindow *, unsigned int);
typedef void (*KeyFn)(GLFWwindow *, int, int, int, int);
GLFWwindow *glfwGetCurrentContext(void);
CharFn glfwSetCharCallback(GLFWwindow *, CharFn);
KeyFn glfwSetKeyCallback(GLFWwindow *, KeyFn);
uint64_t ideil_gui_pace_interval(void); void ideil_gui_pace_wait(void);  /* c/ideil_gui_pace.c */
void ideil_gui_livelayer_swapped(void);  /* c/ideil_gui_livelayer.m: the live layer goes after a swap */
static int g_on = -1;  /* IDEIL_GUI_TRACE=1 */
static uint64_t g_b, g_first, g_take_first; static unsigned g_n, g_nw, g_take_n, g_take_nw, g_frame;
static uint64_t g_q, g_qp;  /* the last event poll's start and the one before it */
static CharFn g_char; static KeyFn g_key;
uint64_t ideil_gui_now_ns(void) { return clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW); }  /* the trace clock */
int ideil_gui_trace_on(void) {  /* 1 with IDEIL_GUI_TRACE=1 (read once) */
  if (g_on < 0) { const char *e = getenv("IDEIL_GUI_TRACE"); g_on = e && e[0] == '1' && !e[1]; }
  return g_on;
}
/* A GLFW input callback ran (wheel: a scroll callback): the first one since the last drain is stamped. */
void ideil_gui_stamp_input(int wheel) {
  if (!ideil_gui_trace_on()) return;
  if (!g_n) g_first = ideil_gui_now_ns();
  g_n++; if (wheel) g_nw++;
}
/* A scroll callback's raw offsets (lines for a notch, GLFW's 0.1 x points for precise deltas). */
void ideil_gui_trace_wheel(double dx, double dy) {
  if (!ideil_gui_trace_on()) return;
  ideil_gui_stamp_input(1);
  fprintf(stderr, "fwh v=1 t=%llu dx=%.4f dy=%.4f\n", (unsigned long long)ideil_gui_now_ns(), dx, dy);
}
/* ideil_gui_mouse drained the callbacks' events: they belong to the frame being built (summed with any
 * drained in a step that drew no frame). */
void ideil_gui_stamp_take(void) {
  if (!g_n) return;
  if (!g_take_n) g_take_first = g_first;
  g_take_n += g_n; g_take_nw += g_nw; g_n = g_nw = 0;
}
void ideil_gui_stamp_begin(void) { if (ideil_gui_trace_on()) g_b = ideil_gui_now_ns(); }  /* ideil_gui_begin */
void ideil_gui_stamp_poll(void) { if (ideil_gui_trace_on()) { g_qp = g_q; g_q = ideil_gui_now_ns(); } }  /* the poll */
/* on_char, on_key: the stamp, then the callbacks they were chained in front of (c/ideil_gui_keys.c's). */
static void on_char(GLFWwindow *w, unsigned int cp) { ideil_gui_stamp_input(0); if (g_char) g_char(w, cp); }
static void on_key(GLFWwindow *w, int k, int sc, int a, int m) { ideil_gui_stamp_input(0); if (g_key) g_key(w, k, sc, a, m); }
/* After c/ideil_gui_keys.c set its callbacks (c/ideil_gui_mbtn.c's hook): chained in front, stamps only. */
void ideil_gui_trace_hook(void) {
  GLFWwindow *w = glfwGetCurrentContext();
  if (!w || !ideil_gui_trace_on()) return;
  g_char = glfwSetCharCallback(w, on_char);
  g_key = glfwSetKeyCallback(w, on_key);
  fprintf(stderr, "ft-clock v=1 src=c t=%llu\n", (unsigned long long)ideil_gui_now_ns());
}
/* After ideil_gui_compose (main thread): flush, swap, the pace's wait, stamped; `ftc` when tracing (v=2:
 * `q` is the poll at the start of this frame's step, `qp` the poll before it, `r` the pace in ns). */
void ideil_gui_end_frame(void) {
  rlDrawRenderBatchActive(); uint64_t w = ideil_gui_now_ns();
  SwapScreenBuffer(); uint64_t s = ideil_gui_now_ns();
  ideil_gui_livelayer_swapped();
  ideil_gui_pace_wait();
  if (!ideil_gui_trace_on()) return;
  fprintf(stderr, "ftc v=2 n=%u b=%llu w=%llu s=%llu p=%llu in=%llu ni=%u nw=%u q=%llu qp=%llu r=%llu\n",
    ++g_frame, (unsigned long long)g_b, (unsigned long long)w, (unsigned long long)s,
    (unsigned long long)ideil_gui_now_ns(), (unsigned long long)(g_take_n ? g_take_first : 0), g_take_n, g_take_nw,
    (unsigned long long)g_q, (unsigned long long)g_qp, (unsigned long long)ideil_gui_pace_interval());
  g_take_n = g_take_nw = 0;
}
#endif
