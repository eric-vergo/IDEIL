/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The canvas's cell runs, queued. Lean's thread sends a few hundred runs a frame; each was one hand-off to
 * the main thread (ideil_gui_on_main), about 10 µs, most of a live frame's Lean side. Now a run from the
 * Lean thread is copied into a queue, and the main thread draws the queue before each job it runs for that
 * thread (c/ideil_gui_main.c), while the thread waits: the runs are drawn in the order sent and before any
 * later call, as before (another thread's job may draw them earlier, still in order, inside the same frame;
 * the queue has a lock). A full queue is drawn at once (one hand-off). Main thread draws only. C: raylib
 * draws the glyphs; the queue is plain memory. */
#ifdef __APPLE__
#include <pthread.h>
#include <string.h>
#include "ideil_gui.h"
typedef struct { uint32_t col, row, fg, bg, flags, off; } Run;
#define NRUN 2048
#define NTEXT (256 * 1024)
static Run g_q[NRUN]; static int g_n = 0;
static char g_text[NTEXT]; static int g_used = 0;
static pthread_mutex_t g_mu = PTHREAD_MUTEX_INITIALIZER;
/* A run of cells at (col, row) on the canvas, drawn now (main thread): background bg, text fg
 * (0xRRGGBBAA); flags 1 bold, 2 underline, 8 one wide character over two cells. Glyphs from the
 * CoreText atlas, else the raylib fonts. */
static void draw(uint32_t col, uint32_t row, const char *p, uint32_t fg, uint32_t bg, uint32_t flags) {
  int x = col * g_cw, y = row * g_ch, n = 0, sz;
  for (const char *q = p; *q; q += sz) { GetCodepointNext(q, &sz); n++; }
  Color f = GetColor(fg);
  DrawRectangle(x, y, n * g_cw, g_ch, GetColor(bg));
  for (int i = 0; *p; p += sz, i++) {
    int cp = GetCodepointNext(p, &sz);
    if (cp == ' ') continue;
    int cells = flags & 8 ? 2 : 1;  /* a lone wide (CJK) character spans two cells */
    if (ideil_gui_mono_draw(cp, (float)(x + i * g_cw), (float)y, f, cells, flags & 1)) continue;
    ideil_gui_draw_cp(cp, (float)(x + i * g_cw), (float)y, f, cells);
    if (flags & 1) ideil_gui_draw_cp(cp, (float)(x + i * g_cw + 1), (float)y, f, cells);
  }
  if (flags & 2) DrawRectangle(x, y + g_ch - 2, n * g_cw, 1, f);
}
/* Main thread, before a job of the Lean thread (which waits): draw the queued runs, empty the queue. */
void ideil_gui_runq_drain(void) {
  pthread_mutex_lock(&g_mu);
  for (int i = 0; i < g_n; i++) { Run *r = &g_q[i]; draw(r->col, r->row, g_text + r->off, r->fg, r->bg, r->flags); }
  g_n = 0; g_used = 0; pthread_mutex_unlock(&g_mu);
}
/* One run (Lean's `rlRun`): queued from the Lean thread, drawn at once on the main thread. */
LEAN_EXPORT lean_obj_res ideil_gui_run(uint32_t col, uint32_t row, b_lean_obj_arg text,
    uint32_t fg, uint32_t bg, uint32_t flags, lean_obj_arg w) {
  const char *t = lean_string_cstr(text); int len = (int)strlen(t);
  if (pthread_main_np()) { ideil_gui_runq_drain(); draw(col, row, t, fg, bg, flags); }
  else if (len + 1 > NTEXT) MAIN(ideil_gui_runq_drain(); draw(col, row, t, fg, bg, flags););
  else {
    pthread_mutex_lock(&g_mu);
    if (g_n == NRUN || g_used + len + 1 > NTEXT) {  /* full: drawn now */
      pthread_mutex_unlock(&g_mu); MAIN(ideil_gui_runq_drain();); pthread_mutex_lock(&g_mu); }
    memcpy(g_text + g_used, t, (size_t)len + 1);
    g_q[g_n++] = (Run){col, row, fg, bg, flags, (uint32_t)g_used}; g_used += len + 1;
    pthread_mutex_unlock(&g_mu);
  }
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
