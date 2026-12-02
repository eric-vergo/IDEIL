/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The frame's pace and the loop's event poll. ideil_gui_pace_wait runs after each frame's swap
 * (c/ideil_gui_trace.c): frames that follow each other are spaced by one refresh interval of the display
 * the window is on (120 Hz on this Mac's display, 60 on a 60 Hz one, a ProMotion display's top rate), and the
 * loop draws no frame at all while nothing changes (IdeilGui.Loop). The rate is GLFW's (raylib's
 * GetMonitorRefreshRate of GetCurrentMonitor), queried on the first frame and again on the first frame
 * half a second after the last query, so a window moved to another display takes that display's rate
 * within half a second of drawing; IDEIL_GUI_REFRESH=<hz> (24..480) fixes it (tests: a 60 Hz display on a
 * 120 Hz Mac). ideil_gui_poll_events is the event poll at the start of every loop step, before the step
 * reads its input, so an event that woke the idle wait is handled in that step's frame and an event for a
 * native view (a web page's scroll) is dispatched at once; a window resize inside it draws live frames
 * (c/ideil_gui_live.m). Main thread. ideil_gui_wake_loop (any thread) ends the loop's running idle wait, so
 * an engine answer that arrives while the loop idles is drawn at once. C: raylib's and GLFW's calls are C
 * API, the wait is Mach's. */
#ifdef __APPLE__
#include <mach/mach_time.h>
#include <sys/event.h>
#include <stdlib.h>
#include <time.h>
#include "ideil_gui.h"
#include <raylib.h>
void ideil_gui_stamp_poll(void);  /* c/ideil_gui_trace.c: the poll's start, for the frame trace */
void ideil_gui_wake(void);  /* c/ideil_gui_idle.m: end a running idle wait (any thread) */
#define FALLBACK_HZ 60
#define QUERY_NS 500000000ull  /* the rate is asked again at most every half second of drawing */
static uint64_t g_interval, g_queried, g_next;  /* ns of CLOCK_UPTIME_RAW; g_next: the last frame's slot */
static int g_fixed = -1;  /* IDEIL_GUI_REFRESH, read once: the rate in Hz, 0 when unset */
static uint64_t now_ns(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW); }
/* The refresh rate the frames are paced to, in Hz: IDEIL_GUI_REFRESH, else the window's display's,
 * else 60 (a rate outside 24..480 is taken as unknown). */
static int refresh_hz(void) {
  if (g_fixed < 0) {
    const char *e = getenv("IDEIL_GUI_REFRESH"); int v = e ? atoi(e) : 0;
    g_fixed = v >= 24 && v <= 480 ? v : 0;
  }
  if (g_fixed) return g_fixed;
  int hz = GetMonitorRefreshRate(GetCurrentMonitor());
  return hz >= 24 && hz <= 480 ? hz : FALLBACK_HZ;
}
/* The pace's interval in ns (asked again when the last query is older than QUERY_NS). */
uint64_t ideil_gui_pace_interval(void) {
  uint64_t t = now_ns();
  if (!g_interval || t - g_queried >= QUERY_NS) { g_interval = 1000000000ull / refresh_hz(); g_queried = t; }
  return g_interval;
}
/* Sleep until `ns` of CLOCK_UPTIME_RAW: a one-shot kqueue timer marked critical, which the kernel does not
 * coalesce with others (a plain sleep in an app that is not frontmost woke 1.3 ms late, enough to miss
 * every 120 Hz refresh); mach_wait_until if the kqueue is not there. */
static void wait_until(uint64_t ns) {
  static int kq = -2;
  if (kq == -2) kq = kqueue();
  uint64_t t = now_ns();
  if (ns <= t) return;
  struct kevent ev;
  EV_SET(&ev, 1, EVFILT_TIMER, EV_ADD | EV_ONESHOT, NOTE_NSECONDS | NOTE_CRITICAL, (int64_t)(ns - t), NULL);
  if (kq >= 0 && kevent(kq, &ev, 1, &ev, 1, NULL) >= 0) return;
  static mach_timebase_info_data_t tb;
  if (!tb.denom) mach_timebase_info(&tb);
  mach_wait_until(ns * tb.denom / tb.numer);
}
/* After the swap: frames that follow each other end on a grid one interval apart (a late wake-up does
 * not delay the next frame); after a pause longer than one interval the grid starts again at this frame. */
void ideil_gui_pace_wait(void) {
  uint64_t iv = ideil_gui_pace_interval(), t = now_ns();
  if (!g_next || t > g_next + iv) { g_next = t; return; }
  g_next += iv;
  wait_until(g_next);
}
/* The event poll (GLFW's, through raylib's PollInputEvents): the callbacks fill the input queues the
 * step then drains (c/ideil_gui_keys.c, c/ideil_gui_mbtn.c); AppKit dispatches every queued event, a live
 * resize among them. */
LEAN_EXPORT lean_obj_res ideil_gui_poll_events(lean_obj_arg w) {
  MAIN(ideil_gui_stamp_poll(); ideil_gui_in_poll = 1; PollInputEvents(); ideil_gui_in_poll = 0;);
  return lean_io_result_mk_ok(lean_box(0));
}
/* The frame loop's wake from Lean (any thread, IdeilGui.Raylib.rlWake): the idle wait (c/ideil_gui_idle.m)
 * returns at once, and the loop's next step polls and draws what changed. */
LEAN_EXPORT lean_obj_res ideil_gui_wake_loop(lean_obj_arg w) {
  ideil_gui_wake();
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
