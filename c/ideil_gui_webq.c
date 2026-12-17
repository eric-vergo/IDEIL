/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * The web tabs' event queue: "kind\tid\targ" lines pushed by the web views (c/ideil_gui_webview*.m, any
 * thread) and drained in order by Lean each frame (ideil_gui_webview_poll). At most 64 lines; what a page can
 * cause in bulk (nav, open, blocked: its own navigations) takes at most 48 of them, so a page that floods the
 * queue cannot push out the events Lean needs to follow it (commit, done, hist, title, a press, a jump):
 * those keep the last 16 places. A line that does not fit is dropped. C: plain memory with a lock; the
 * strings arrive as CoreFoundation strings (an NSString is one), read with CoreFoundation's C API. */
#ifdef __APPLE__
#include <CoreFoundation/CoreFoundation.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <lean/lean.h>
#define CAP 64
#define BULK 48
void ideil_gui_wake(void);  /* c/ideil_gui_idle.m: end a running idle wait (any thread) */
static char *g_q[CAP]; static int g_n = 0;
static pthread_mutex_t g_mu = PTHREAD_MUTEX_INITIALIZER;
/* Whether events of `kind` are ones a page's script can cause in bulk. */
static int bulk(const char *kind) {
  return !strcmp(kind, "nav") || !strcmp(kind, "open") || !strcmp(kind, "blocked");
}
/* `s` as a new UTF-8 C string ("" for NULL); NULL when out of memory. */
static char *utf8(CFStringRef s) {
  if (!s) return strdup("");
  CFIndex n = CFStringGetMaximumSizeForEncoding(CFStringGetLength(s), kCFStringEncodingUTF8) + 1;
  char *b = malloc((size_t)n);
  if (b && !CFStringGetCString(s, b, n, kCFStringEncodingUTF8)) b[0] = 0;
  return b;
}
/* Queue the event "kind\tid\targ" for Lean (any thread; declared with NSString arguments in
 * c/ideil_gui_mac.h) and wake the idle wait; dropped when it does not fit (see the header). */
void ideil_webview_push(CFStringRef kind, long id, CFStringRef arg) {
  char *k = utf8(kind), *a = utf8(arg), *l = NULL;
  int made = k && a && asprintf(&l, "%s\t%ld\t%s", k, id, a) >= 0;
  pthread_mutex_lock(&g_mu);
  int ok = made && g_n < (bulk(k) ? BULK : CAP);
  if (ok) g_q[g_n++] = l;
  pthread_mutex_unlock(&g_mu);
  if (!ok && made) free(l);
  free(k); free(a);
  if (ok) ideil_gui_wake();
}
/* The queued lines, in order, as a Lean array; the queue is emptied. */
LEAN_EXPORT lean_obj_res ideil_gui_webview_poll(void) {
  lean_object *a = lean_mk_empty_array();
  pthread_mutex_lock(&g_mu);
  for (int i = 0; i < g_n; i++) { a = lean_array_push(a, lean_mk_string(g_q[i])); free(g_q[i]); }
  g_n = 0;
  pthread_mutex_unlock(&g_mu);
  return lean_io_result_mk_ok(a);
}
#endif
