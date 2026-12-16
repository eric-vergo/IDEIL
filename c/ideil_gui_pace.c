/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * The frame's pace, after each present (c/ideil_gui_trace.c): frames that follow each other are one refresh of
 * the window's display apart; whether a frame is drawn is IdeilGui.Loop's decision. One switch
 * (ideil_gui_pace_use_link, from Lean) picks the clock: the display link (c/ideil_gui_link.m), whose
 * refreshes and wait are c/ideil_gui_refresh.c's, or, without a link, a timer grid at the display's rate
 * (ideil_gui_display_hz, asked again on the first frame half a second after the last query). IDEIL_GUI_REFRESH=
 * <hz> (24..480) fixes the rate of both (tests: a 60 Hz display on a 120 Hz Mac). Main thread, except
 * ideil_gui_wake_loop (any thread: ends the loop's idle wait, so an engine answer that arrives while the loop
 * idles is drawn at once). C: the wait is the kernel's. */
#ifdef __APPLE__
#include <stdlib.h>
#include <time.h>
#include "ideil_gui.h"
void ideil_gui_wake(void);  /* c/ideil_gui_idle.m: end a running idle wait (any thread) */
void ideil_gui_wait_until(uint64_t ns); uint64_t ideil_gui_pace_period(void);  /* c/ideil_gui_refresh.c */
uint64_t ideil_gui_link_wait(uint64_t t, uint64_t iv);  /* c/ideil_gui_refresh.c */
#define FALLBACK_HZ 60
#define QUERY_NS 500000000ull  /* the rate is asked again at most every half second of drawing */
static uint64_t g_interval, g_queried, g_next;  /* ns of CLOCK_UPTIME_RAW; g_next: the last frame's slot */
static int g_fixed = -1;  /* IDEIL_GUI_REFRESH, read once: the rate in Hz, 0 when unset */
static int g_link;  /* 1: the display link paces */
static uint64_t now_ns(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW); }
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
  uint64_t p = ideil_gui_pace_period();
  if (g_link && p) return p;
  uint64_t t = now_ns();
  if (!g_interval || t - g_queried >= QUERY_NS) { g_interval = 1000000000ull / refresh_hz(); g_queried = t; }
  return g_interval;
}
void ideil_gui_pace_use_link(int on) { g_link = on; }  /* the switch (main thread) */
/* After the present. With the link: until the next refresh (ideil_gui_link_wait). Else frames that follow
 * each other end on a grid one interval apart (a late wake-up does not delay the next frame), and after a
 * pause longer than one interval the grid starts again at this frame. */
void ideil_gui_pace_wait(void) {
  uint64_t iv = ideil_gui_pace_interval(), t = now_ns();
  if (g_link) { ideil_gui_link_wait(t, iv); g_next = 0; return; }
  if (!g_next || t > g_next + iv) { g_next = t; return; }
  g_next += iv; ideil_gui_wait_until(g_next);
}
/* The frame loop's wake from Lean (any thread, IdeilGui.Native.rlWake): the idle wait (c/ideil_gui_idle.m)
 * returns at once, and the loop's next step polls and draws what changed. */
LEAN_EXPORT lean_obj_res ideil_gui_wake_loop(void) { ideil_gui_wake(); return lean_io_result_mk_ok(lean_box(0)); }
#endif
