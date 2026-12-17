/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * The canvas's cell runs, queued. Lean's thread lowers a few hundred runs a frame to primitives
 * (IdeilGui.LowerText.runPrims); a hand-off to the main thread for each (ideil_gui_on_main) costs about 10 µs,
 * so a run's bytes from the Lean thread are copied into a queue, and the main thread replays the queue
 * (c/ideil_gui_pxplay.c) before each job it runs for that thread (c/ideil_gui_main.c), while the thread waits:
 * the runs are drawn in the order sent and before any later call (another thread's job may draw them
 * earlier, still in order, inside the same frame; the queue has a lock). A full queue is drawn at once (one
 * hand-off). Main thread draws only. C: the queue is plain memory shared by two threads. */
#ifdef __APPLE__
#include <pthread.h>
#include <string.h>
#include "ideil_gui.h"
#define NBYTES (1024 * 1024)
static uint8_t g_q[NBYTES]; static size_t g_used = 0;
static pthread_mutex_t g_mu = PTHREAD_MUTEX_INITIALIZER;
void ideil_gui_replay(const uint8_t *p, size_t n);  /* c/ideil_gui_pxplay.c */
/* Main thread, before a job of the Lean thread (which waits): draw the queued runs, empty the queue. */
void ideil_gui_runq_drain(void) {
  pthread_mutex_lock(&g_mu); ideil_gui_replay(g_q, g_used); g_used = 0; pthread_mutex_unlock(&g_mu);
}
/* One run's primitives (Lean's `rlRunPrims`): queued from the Lean thread, drawn at once on the main thread
 * or when they do not fit the queue. */
LEAN_EXPORT lean_obj_res ideil_gui_run_prims(b_lean_obj_arg b) {
  const uint8_t *p = lean_sarray_cptr(b); size_t n = lean_sarray_size(b);
  if (pthread_main_np()) { ideil_gui_runq_drain(); ideil_gui_replay(p, n); }
  else if (n > NBYTES) MAIN(ideil_gui_runq_drain(); ideil_gui_replay(p, n););
  else {
    pthread_mutex_lock(&g_mu);
    if (g_used + n > NBYTES) {  /* full: drawn now */
      pthread_mutex_unlock(&g_mu); MAIN(ideil_gui_runq_drain();); pthread_mutex_lock(&g_mu); }
    memcpy(g_q + g_used, p, n); g_used += n;
    pthread_mutex_unlock(&g_mu);
  }
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
