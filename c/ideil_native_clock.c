/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * The uptime clock (CLOCK_UPTIME_RAW, which NSEvent timestamps and the display link's ticks use; it stops while
 * the machine sleeps) turned into the frame trace's clock (CLOCK_MONOTONIC_RAW, which Lean's IO.monoNanosNow
 * reads; it goes on). The two differ by the time slept. The difference is read between two reads of the
 * uptime clock, and of four tries the one with the shortest gap between them is kept, so a thread that
 * stops between two reads does not move the result; the error is at most half that gap. Any thread.
 * C: the clocks are the kernel's. */
#ifdef __APPLE__
#include <stdint.h>
#include <time.h>
#include <lean/lean.h>
/* The trace clock's time, in ns, of `s` seconds of the uptime clock (0 or less: now). */
uint64_t ideil_native_trace_ns(double s) {
  uint64_t best = 0, gap = UINT64_MAX;
  for (int i = 0; i < 4 && gap > 250; i++) {
    uint64_t u0 = clock_gettime_nsec_np(CLOCK_UPTIME_RAW), m = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW),
      u1 = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
    if (u1 - u0 < gap) { gap = u1 - u0; best = m - (u0 + gap / 2); }
  }
  return s > 0 ? (uint64_t)(s * 1e9) + best : clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW);
}
/* The uptime clock read now, on the trace clock (IdeilGui.NativeView.uptimeOnTrace; its check). */
LEAN_EXPORT lean_obj_res ideil_native_uptime_on_trace(void) {
  return lean_io_result_mk_ok(lean_box_uint64(ideil_native_trace_ns(clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e9)));
}
#endif
