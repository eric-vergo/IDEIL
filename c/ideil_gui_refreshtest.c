/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * A test object: the display link's refreshes (c/ideil_gui_refresh.c) driven by ideil-native-test
 * (LeanTests/LinkPace.lean) without a link. The test sets the rules, gives ticks, lets a frame wait, and
 * arms ideil_gui_pace_between, which then runs a frame's wait (ideil_gui_link_want) at the one place in a tick
 * where the tick has looked at the waits but not yet set its stop flag: the order of the two threads that
 * a stopped link must survive, made in one thread. The GUI's test build links it for the hook, which does
 * nothing unless armed; the product has c/ideil_gui_nohooks.c's. C: the refreshes are C. */
#ifdef __APPLE__
#include <stdint.h>
#include <time.h>
#include <lean/lean.h>
void ideil_gui_link_rules(unsigned pause, unsigned window, unsigned cap);
int ideil_gui_pace_tick(uint64_t up, uint64_t t, uint64_t p); int ideil_gui_link_want(void);
uint64_t ideil_gui_link_wait(uint64_t t, uint64_t iv); void ideil_gui_pace_closing(void);
static int g_armed, g_between;  /* the hook runs a wait at the next stop; what that wait said (0: none) */
/* The hook (the tick's thread): when armed, a frame's wait, once; 1 + its answer is kept. */
void ideil_gui_pace_between(void) { if (g_armed) { g_armed = 0; g_between = 1 + ideil_gui_link_want(); } }
/* The rules (ideil_gui_link_rules). */
LEAN_EXPORT lean_obj_res ideil_linktest_rules(uint32_t pause, uint32_t window, uint32_t cap, lean_obj_arg w) {
  ideil_gui_link_rules(pause, window, cap); return lean_io_result_mk_ok(lean_box(0));
}
/* The uptime clock now (ns), the clock of the ticks' `up`. */
LEAN_EXPORT lean_obj_res ideil_linktest_now(lean_obj_arg w) {
  return lean_io_result_mk_ok(lean_box_uint64(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)));
}
/* A tick at `up` (also its trace time) of period `p`: 2 the link goes on, 1 it stops, 0 it stops at close. */
LEAN_EXPORT lean_obj_res ideil_linktest_tick(uint64_t up, uint64_t p, lean_obj_arg w) {
  return lean_io_result_mk_ok(lean_box((size_t)(ideil_gui_pace_tick(up, up, p) + 1)));
}
/* A frame's wait without its sleep: 1 when the link was stopped and the wait starts it. */
LEAN_EXPORT lean_obj_res ideil_linktest_want(lean_obj_arg w) {
  return lean_io_result_mk_ok(lean_box((size_t)ideil_gui_link_want()));
}
/* Arms the hook for the next tick that stops the link. */
LEAN_EXPORT lean_obj_res ideil_linktest_arm(lean_obj_arg w) {
  g_armed = 1; g_between = 0; return lean_io_result_mk_ok(lean_box(0));
}
/* What the hook's wait said: 0 it did not run, 1 the wait did not start the link, 2 it did. */
LEAN_EXPORT lean_obj_res ideil_linktest_between(lean_obj_arg w) { return lean_io_result_mk_ok(lean_box((size_t)g_between)); }
/* A frame's whole wait from now, refreshes `iv` ns apart: #[the refresh it ended on (0: it timed out),
 * its length in ns]. */
LEAN_EXPORT lean_obj_res ideil_linktest_wait(uint64_t iv, lean_obj_arg w) {
  uint64_t t = clock_gettime_nsec_np(CLOCK_UPTIME_RAW), k = ideil_gui_link_wait(t, iv);
  uint64_t d = clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - t;
  lean_object *a = lean_mk_empty_array();
  a = lean_array_push(a, lean_box_uint64(k)); a = lean_array_push(a, lean_box_uint64(d));
  return lean_io_result_mk_ok(a);
}
/* The window closes (ideil_gui_pace_closing). */
LEAN_EXPORT lean_obj_res ideil_linktest_close(lean_obj_arg w) {
  ideil_gui_pace_closing(); return lean_io_result_mk_ok(lean_box(0));
}
#endif
