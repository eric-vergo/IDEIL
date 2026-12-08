/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The refreshes of the display link (c/ideil_gui_link.m) for the frame's pace (c/ideil_gui_pace.c): the
 * pace's kqueue and its critical timer, the ticks (the refreshes' phase, a count, a user event on the
 * kqueue), whether the link goes on, and the wait for a refresh after a present. The numbers are Lean's
 * (IdeilGui.Pace.Rules, through ideil_gui_link_rules): the refreshes without a waiting frame after which
 * the link stops, the refreshes in which a tick gives the phase, and the longest wait for the tick of a
 * link that starts again. The link's thread stops the link and a frame's wait starts it again; each
 * publishes its flag before it reads the other's, so one of the two always sees the other. The tick
 * calls ideil_gui_pace_between between its first look and its stop flag (a test hook: c/ideil_gui_refreshtest.c;
 * c/ideil_gui_nohooks.c in the product). The link's thread: ideil_gui_pace_tick; else the main thread.
 * C: the wait is the kernel's and Mach's, the flags stdatomic.h's atomics. */
#ifdef __APPLE__
#include <mach/mach_time.h>
#include <sys/event.h>
#include <stdatomic.h>
#include <stdint.h>
#include <time.h>
void ideil_gui_link_resume(void); void ideil_gui_pace_between(void);  /* link.m; the test hook */
static _Atomic uint64_t g_tick, g_up, g_period, g_seen;  /* the last tick (trace, uptime ns), its period; a wait's end */
static _Atomic unsigned g_ticks, g_waited;  /* the ticks so far; their count when a frame last waited */
static _Atomic int g_stopped = 1, g_closing;  /* the link is stopped; the window is closing */
static unsigned g_pause, g_window, g_cap;  /* Lean's (ideil_gui_link_rules), set before the link starts */
static uint64_t now_ns(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW); }
/* The pace's kqueue (made by ideil_gui_link_rules before the link starts): the timer and the link's ticks. */
static int pace_kq(void) {
  static int kq = -2; if (kq != -2) return kq;
  kq = kqueue(); struct kevent ev; EV_SET(&ev, 2, EVFILT_USER, EV_ADD | EV_CLEAR, 0, 0, NULL);
  if (kq >= 0) kevent(kq, &ev, 1, NULL, 0, NULL);
  return kq;
}
/* The rules from Lean: stop after `pause` refreshes no frame waited for; the phase of a tick of the last
 * `window` refreshes; at most `cap` thousandths of a refresh for the tick of a starting link. */
void ideil_gui_link_rules(unsigned pause, unsigned window, unsigned cap) {
  pace_kq(); g_pause = pause; g_window = window; g_cap = cap;
}
/* Sleep until `ns` of CLOCK_UPTIME_RAW: a one-shot kqueue timer marked critical, which the kernel does not
 * coalesce with others (a plain sleep in an app that is not frontmost woke 1.3 ms late, enough to miss
 * every 120 Hz refresh); mach_wait_until if the kqueue is not there. */
void ideil_gui_wait_until(uint64_t ns) {
  int kq = pace_kq();
  uint64_t t = now_ns(); struct kevent ev;
  if (ns <= t) return;
  EV_SET(&ev, 1, EVFILT_TIMER, EV_ADD | EV_ONESHOT, NOTE_NSECONDS | NOTE_CRITICAL, (int64_t)(ns - t), NULL);
  if (kq >= 0 && kevent(kq, &ev, 1, NULL, 0, NULL) >= 0) {  /* a link's tick on the same kqueue: wait on */
    while (kevent(kq, NULL, 0, &ev, 1, NULL) >= 0 && ev.filter != EVFILT_TIMER) {} return; }
  static mach_timebase_info_data_t tb; if (!tb.denom) mach_timebase_info(&tb);
  mach_wait_until(ns * tb.denom / tb.numer);
}
/* The link's thread, at each refresh (`up` uptime ns, `t` trace ns) of period `p` ns: the tick gives the
 * phase, is counted, and ends a wait for it. 1: the link goes on; 0: it stops (no frame waited for it in
 * the last `pause` refreshes); -1: it stops and draws no trace (the window is closing). */
int ideil_gui_pace_tick(uint64_t up, uint64_t t, uint64_t p) {
  if (g_closing) { g_stopped = 1; return -1; }
  g_up = up; g_tick = t; g_period = p; unsigned n = ++g_ticks;
  struct kevent ev; EV_SET(&ev, 2, EVFILT_USER, 0, NOTE_TRIGGER, 0, NULL); kevent(pace_kq(), &ev, 1, NULL, 0, NULL);
  if (n - g_waited <= g_pause) return 1;
  ideil_gui_pace_between();
  g_stopped = 1;  /* published before the second look: a wait after it starts the link again */
  if (n - g_waited > g_pause) return 0;
  int one = 1; return atomic_compare_exchange_strong(&g_stopped, &one, 0);  /* 0: that wait took it */
}
/* A frame waits (main thread): the ticks so far are waited for. 1 when the link was stopped and its caller
 * starts it again (the flag is cleared here, once). */
int ideil_gui_link_want(void) {
  g_waited = g_ticks; int one = 1;
  return !g_closing && atomic_compare_exchange_strong(&g_stopped, &one, 0);
}
/* The window is closing (main thread): the link stops at its next tick, draws no trace and is not
 * started again. */
void ideil_gui_pace_closing(void) { g_closing = 1; }
uint64_t ideil_gui_pace_period(void) { return g_period; }  /* the last tick's period (0: no tick yet) */
uint64_t ideil_gui_pace_seen(void) { return g_seen; }  /* the tick the last wait ended on (0: none) */
/* After a present, at `t` (uptime ns), with refreshes `iv` ns apart: until the first refresh after it, a
 * critical timer at the phase of a tick of the last `window` refreshes (one wake, where the tick itself
 * would be a thread late under load), else until the next tick (the link starting again), at most `cap`
 * thousandths of `iv`. The result is the refresh it ended on (trace ns; 0: it timed out). */
uint64_t ideil_gui_link_wait(uint64_t t, uint64_t iv) {
  unsigned k = g_ticks; uint64_t end = t + iv * g_cap / 1000, tt = g_tick, up = g_up, p = g_period;
  if (ideil_gui_link_want()) ideil_gui_link_resume();
  if (p && up && t >= up && t - up < g_window * p) {
    uint64_t n = (t - up) / p + 1; ideil_gui_wait_until(up + n * p); return g_seen = tt + n * p;
  }
  for (struct kevent ev; g_ticks == k && (t = now_ns()) < end;) {
    struct timespec d = {(time_t)((end - t) / 1000000000u), (long)((end - t) % 1000000000u)};
    kevent(pace_kq(), NULL, 0, &ev, 1, &d); }
  return g_seen = g_ticks != k ? g_tick : 0;
}
#endif
