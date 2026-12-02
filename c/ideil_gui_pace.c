/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The frame's pace, after each present (c/ideil_gui_trace.c): frames that follow each other are one refresh of
 * the window's display apart; whether a frame is drawn is IdeilGui.Loop's decision. One switch
 * (ideil_gui_pace_use_link, from Lean) picks the clock: the display link (c/ideil_gui_link.m), whose ticks give
 * the refreshes' phase and come into this file's kqueue, or, without a link, a timer grid at the display's rate
 * (ideil_gui_display_hz, asked again on the first frame half a second after the last query). IDEIL_GUI_REFRESH=
 * <hz> (24..480) fixes the rate of both (tests: a 60 Hz display on a 120 Hz Mac). Main thread, except
 * ideil_gui_pace_tick (the link's thread) and ideil_gui_wake_loop (any thread: ends the loop's idle wait, so an
 * engine answer that arrives while the loop idles is drawn at once). C: the wait is the kernel's and Mach's. */
#ifdef __APPLE__
#include <mach/mach_time.h>
#include <sys/event.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <time.h>
#include "ideil_gui.h"
void ideil_gui_wake(void);  /* c/ideil_gui_idle.m: end a running idle wait (any thread) */
void ideil_gui_link_resume(void); void ideil_gui_trace_tick(uint64_t t, uint64_t p);  /* link.m, trace.c */
#define FALLBACK_HZ 60
#define QUERY_NS 500000000ull  /* the rate is asked again at most every half second of drawing */
static uint64_t g_interval, g_queried, g_next;  /* ns of CLOCK_UPTIME_RAW; g_next: the last frame's slot */
static int g_fixed = -1;  /* IDEIL_GUI_REFRESH, read once: the rate in Hz, 0 when unset */
static int g_link;  /* 1: the display link paces */
static _Atomic uint64_t g_tick, g_up, g_period, g_seen;  /* the last tick (trace, uptime ns), its period; a wait's end */
static _Atomic unsigned g_ticks, g_waited;  /* the ticks so far; their count when a frame last waited */
static uint64_t now_ns(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW); }
/* The pace's kqueue (made on the main thread before the link starts): the timer and the link's ticks. */
static int pace_kq(void) {
  static int kq = -2; if (kq != -2) return kq;
  kq = kqueue(); struct kevent ev; EV_SET(&ev, 2, EVFILT_USER, EV_ADD | EV_CLEAR, 0, 0, NULL);
  if (kq >= 0) kevent(kq, &ev, 1, NULL, 0, NULL);
  return kq;
}
int ideil_gui_refresh_fixed(void) {  /* IDEIL_GUI_REFRESH's rate in Hz (read once), 0 when unset */
  if (g_fixed < 0) { const char *e = getenv("IDEIL_GUI_REFRESH"); int v = e ? atoi(e) : 0; g_fixed = v >= 24 && v <= 480 ? v : 0; }
  return g_fixed;
}
/* The timer's rate in Hz: IDEIL_GUI_REFRESH, else the window's display's, else 60 (outside 24..480: unknown). */
static int refresh_hz(void) {
  if (ideil_gui_refresh_fixed()) return g_fixed;
  int hz = ideil_gui_display_hz();
  return hz >= 24 && hz <= 480 ? hz : FALLBACK_HZ;
}
/* The pace's interval in ns: the link's period, else asked again when the last query is older than QUERY_NS. */
uint64_t ideil_gui_pace_interval(void) {
  if (g_link && g_period) return g_period;
  uint64_t t = now_ns();
  if (!g_interval || t - g_queried >= QUERY_NS) { g_interval = 1000000000ull / refresh_hz(); g_queried = t; }
  return g_interval;
}
/* Sleep until `ns` of CLOCK_UPTIME_RAW: a one-shot kqueue timer marked critical, which the kernel does not
 * coalesce with others (a plain sleep in an app that is not frontmost woke 1.3 ms late, enough to miss
 * every 120 Hz refresh); mach_wait_until if the kqueue is not there. */
static void wait_until(uint64_t ns) {
  int kq = pace_kq();
  uint64_t t = now_ns(); struct kevent ev;
  if (ns <= t) return;
  EV_SET(&ev, 1, EVFILT_TIMER, EV_ADD | EV_ONESHOT, NOTE_NSECONDS | NOTE_CRITICAL, (int64_t)(ns - t), NULL);
  if (kq >= 0 && kevent(kq, &ev, 1, NULL, 0, NULL) >= 0) {  /* a link's tick on the same kqueue: wait on */
    while (kevent(kq, NULL, 0, &ev, 1, NULL) >= 0 && ev.filter != EVFILT_TIMER) {}
    return;
  }
  static mach_timebase_info_data_t tb; if (!tb.denom) mach_timebase_info(&tb);
  mach_wait_until(ns * tb.denom / tb.numer);
}
/* The link's thread, at each refresh (`up` uptime ns, `t` trace ns) of period `p` ns: the tick gives the phase,
 * is counted, and ends a wait for it. 0 stops the link: no frame waited for it in the last two refreshes. */
int ideil_gui_pace_tick(uint64_t up, uint64_t t, uint64_t p) {
  g_up = up; g_tick = t; g_period = p; unsigned n = ++g_ticks;
  struct kevent ev; EV_SET(&ev, 2, EVFILT_USER, 0, NOTE_TRIGGER, 0, NULL); kevent(pace_kq(), &ev, 1, NULL, 0, NULL);
  ideil_gui_trace_tick(t, p);
  return n - g_waited < 3;
}
void ideil_gui_pace_use_link(int on) { pace_kq(); g_link = on; }  /* the switch (main thread) */
uint64_t ideil_gui_pace_seen(void) { return g_seen; }  /* the tick the last wait ended on (0: none) */
/* After the present. With the link: until the first refresh after it, a critical timer at the phase of a tick
 * of the last four refreshes (one wake, where the tick itself would be a thread late under load), else until
 * the next tick (the link starting again), at most one and a half intervals. Else frames that follow each other end on
 * a grid one interval apart (a late wake-up does not delay the next frame), and after a pause longer than one
 * interval the grid starts again at this frame. */
void ideil_gui_pace_wait(void) {
  uint64_t iv = ideil_gui_pace_interval(), t = now_ns();
  if (g_link) {
    unsigned k = g_ticks; uint64_t end = t + iv + iv / 2, tt = g_tick, up = g_up, p = g_period; g_waited = k;
    ideil_gui_link_resume();
    if (p && up && t >= up && t - up < 4 * p) {
      uint64_t n = (t - up) / p + 1; wait_until(up + n * p); g_seen = tt + n * p; g_next = 0; return;
    }
    for (struct kevent ev; g_ticks == k && (t = now_ns()) < end;)
      kevent(pace_kq(), NULL, 0, &ev, 1, &(struct timespec){0, (long)(end - t)});
    g_seen = g_ticks != k ? g_tick : 0; g_next = 0; return;
  }
  if (!g_next || t > g_next + iv) { g_next = t; return; }
  g_next += iv; wait_until(g_next);
}
/* The frame loop's wake from Lean (any thread, IdeilGui.Native.rlWake): the idle wait (c/ideil_gui_idle.m)
 * returns at once, and the loop's next step polls and draws what changed. */
LEAN_EXPORT lean_obj_res ideil_gui_wake_loop(lean_obj_arg w) { ideil_gui_wake(); return lean_io_result_mk_ok(lean_box(0)); }
#endif
