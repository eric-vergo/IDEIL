/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The frame's end and its timestamps. ideil_gui_end_frame is the flush
 * and the present of c/ideil_r.h and the wait to the display's pace (c/ideil_gui_pace.c); the event poll is not here but at
 * the start of the loop's next step (ideil_gui_poll_events). The steps are stamped: with IDEIL_GUI_TRACE=1
 * it prints `ftc` per frame, the window's input stamps the frame's first input (the native view's queue),
 * each scroll event prints `fwh`, each display link tick `ftk`, each answer of the screen `ftp` (format:
 * IdeilGui/FrameTrace.lean, reader scripts/trace-stats.py). Times are CLOCK_MONOTONIC_RAW in ns, the clock of Lean's IO.monoNanosNow.
 * Main thread only (callbacks run inside the poll), except ideil_gui_trace_tick (the display link's thread) and
 * ideil_gui_trace_presented (a Metal thread). C: plain counters and stderr. */
#ifdef __APPLE__
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <stdint.h>
#include <stdatomic.h>
#include "ideil_gui.h"
uint64_t ideil_native_trace_ns(double s);  /* c/ideil_native_clock.c: the uptime clock on the trace clock */
uint64_t ideil_gui_pace_interval(void); void ideil_gui_pace_wait(void);  /* c/ideil_gui_pace.c */
uint64_t ideil_gui_pace_seen(void);  /* c/ideil_gui_refresh.c */
void ideil_gui_livelayer_swapped(void);  /* c/ideil_gui_livelayer.m: the live layer goes after a swap */
static int g_on = -1; static uint64_t g_q, g_qp;  /* IDEIL_GUI_TRACE=1; the last poll's start, the one before */
static uint64_t g_b, g_first, g_take_first; static unsigned g_n, g_nw, g_take_n, g_take_nw, g_frame;
uint64_t ideil_gui_now_ns(void) { return clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW); }  /* the trace clock */
static _Atomic uint64_t g_pt[64]; static _Atomic unsigned g_pn[64], g_pw;  /* the screen's answers (below) */
/* A drawable's presented handler (c/ideil_r_metal.m, a Metal thread) puts the frame's number and its presentedTime
 * (uptime s; 0: not shown) in a ring of atomics, which the main thread drains as `ftp` lines. */
void ideil_gui_trace_presented(unsigned n, double t) {  /* any thread */
  unsigned i = atomic_fetch_add(&g_pw, 1) % 64;
  atomic_store_explicit(&g_pt[i], t > 0 ? (uint64_t)(t * 1e9) : 0, memory_order_relaxed);
  atomic_store_explicit(&g_pn[i], n, memory_order_release);
}
static void drain_presented(void) {  /* main thread: `ftp v=1 n=<frame> t=<on screen, trace clock; 0: not>` */
  for (int i = 0; i < 64; i++) {
    unsigned n = atomic_exchange_explicit(&g_pn[i], 0, memory_order_acquire);
    uint64_t t = atomic_load_explicit(&g_pt[i], memory_order_relaxed); if (!n) continue;
    fprintf(stderr, "ftp v=1 n=%u t=%llu\n", n, (unsigned long long)(t ? ideil_native_trace_ns(t / 1e9) : 0));
  }
}
int ideil_gui_trace_on(void) {  /* 1 with IDEIL_GUI_TRACE=1 (read once) */
  if (g_on < 0) { const char *e = getenv("IDEIL_GUI_TRACE"); g_on = e && e[0] == '1' && !e[1]; }
  return g_on;
}
unsigned ideil_gui_trace_tag(void) { return ideil_gui_trace_on() ? g_frame + 1 : 0; }  /* the next `ftc`'s n; 0: off */
/* An input callback ran (wheel: a scroll callback): the first one since the last drain is stamped. */
void ideil_gui_stamp_input(int wheel) {
  if (!ideil_gui_trace_on()) return;
  if (!g_n) g_first = ideil_gui_now_ns();
  g_n++; if (wheel) g_nw++;
}
/* A scroll event's raw offsets (lines for a notch, 0.1 x points for precise deltas). */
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
void ideil_gui_stamp_poll(void) {  /* the poll; the screen's answers since the last one */
  if (ideil_gui_trace_on()) { g_qp = g_q; g_q = ideil_gui_now_ns(); drain_presented(); } }
/* The trace clock's line, once the window's input is hooked (tracing only). */
void ideil_gui_trace_clock(void) {
  if (ideil_gui_trace_on()) fprintf(stderr, "ft-clock v=1 src=c t=%llu\n", (unsigned long long)ideil_gui_now_ns());
}
/* A display link's tick (its thread): `ftk` with the refresh's time and period (tracing only). */
void ideil_gui_trace_tick(uint64_t t, uint64_t p) {
  if (ideil_gui_trace_on()) fprintf(stderr, "ftk v=1 t=%llu p=%llu\n", (unsigned long long)t, (unsigned long long)p);
}
/* The native view's arrival stamps (c/ideil_native_queue.c): `n` events (`nw` scroll events) since its last
 * drain, the first at `first` (tracing only). */
void ideil_gui_stamp_add(uint64_t first, unsigned n, unsigned nw) {
  if (!ideil_gui_trace_on() || !n) return;
  if (!g_n || first < g_first) g_first = first;
  g_n += n; g_nw += nw;
}
/* After ideil_gui_compose (main thread): flush, swap, the pace's wait, stamped; `ftc` when tracing (v=2:
 * `q` is the poll at the start of this frame's step, `qp` the poll before it, `r` the pace in ns, `k` the
 * display link's refresh the wait ended at, 0: the timer, or a wait that timed out; `d` 1 when the present
 * acquired a drawable, 0 when it did not: a window that is not visible shows nothing). */
void ideil_gui_end_frame(void) {
  ideil_r_flush(); uint64_t w = ideil_gui_now_ns();
  int d = ideil_r_present(); uint64_t s = ideil_gui_now_ns();
  ideil_gui_livelayer_swapped();
  ideil_gui_pace_wait();
  if (!ideil_gui_trace_on()) return;
  fprintf(stderr, "ftc v=2 n=%u b=%llu w=%llu s=%llu p=%llu in=%llu ni=%u nw=%u q=%llu qp=%llu r=%llu k=%llu d=%d\n",
    ++g_frame, (unsigned long long)g_b, (unsigned long long)w, (unsigned long long)s,
    (unsigned long long)ideil_gui_now_ns(), (unsigned long long)(g_take_n ? g_take_first : 0), g_take_n, g_take_nw,
    (unsigned long long)g_q, (unsigned long long)g_qp, (unsigned long long)ideil_gui_pace_interval(),
    (unsigned long long)ideil_gui_pace_seen(), d);
  g_take_n = g_take_nw = 0;
}
#endif
