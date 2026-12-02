/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The GUI's process entry and main-thread job queue. Cocoa (so raylib/GLFW) needs the process main thread,
 * but Lean's runtime runs the Lean `main` on a new thread; ideil-gui is linked with `-e _ideil_gui_entry`,
 * which starts Lean's C `main` on a second thread and serves its jobs (ideil_gui_on_main) on the main one.
 * C: this runs before any Lean code. With IDEIL_GUI_STDERR=log stderr goes to ideil-gui-stderr-<pid>.log in the
 * per-user temporary folder (c/ideil_errlog.c). */
#ifdef __APPLE__
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <unistd.h>
static char g_log[1024];
static void drop_empty_log(void) {  /* atexit: remove the stderr log if nothing was written */
  struct stat st; fflush(stderr); if (g_log[0] && stat(g_log, &st) == 0 && st.st_size == 0) unlink(g_log); }
int ideil_errlog_open(const char *name, char *out, size_t n);  /* c/ideil_errlog.c */
/* Before any Lean code, when asked (IDEIL_GUI_STDERR=log): a Finder launch's stderr otherwise goes nowhere. */
static void ideil_gui_log_stderr(void) { int fd = ideil_errlog_open("ideil-gui-stderr", g_log, sizeof g_log);
  if (fd >= 0) { dup2(fd, STDERR_FILENO); close(fd); setvbuf(stderr, NULL, _IONBF, 0); atexit(drop_empty_log); } }
extern int main(int argc, char **argv);
char **ideil_gui_cocoa_prelaunch(int *argc, char **argv);  /* c/ideil_gui_cocoa.m */
static int g_argc; static char **g_argv;
static pthread_mutex_t g_mu = PTHREAD_MUTEX_INITIALIZER; static pthread_cond_t g_cv = PTHREAD_COND_INITIALIZER;
static void (^g_job)(void) = NULL; static unsigned long g_done = 0;
static void *run_lean_main(void *unused) { (void)unused; exit(main(g_argc, g_argv)); }  /* the Lean thread */
void ideil_gui_wake(void); void ideil_gui_runq_drain(void);  /* c/ideil_gui_idle.m, c/ideil_gui_runq.c */
/* Live resize (c/ideil_gui_live.m): a frame asked by the main thread from inside a resize (g_live 1),
 * drawn by the Lean thread (2) while it waits here; that frame's jobs go through g_inner. */
static void (^g_inner)(void) = NULL; static int g_live = 0; static void (*g_live_fn)(void); static pthread_t g_lean;
static void (^g_ask)(void) = NULL; static int g_asked = 0;  /* a job the main thread asked; 1 while it runs */
/* Lock held, on the Lean thread: an asked job run, or (`live`) an asked live frame drawn; 1 if one was. */
static int take_live(int live) {
  if (!pthread_equal(pthread_self(), g_lean)) return 0;
  void (^a)(void) = g_ask && !g_asked ? g_ask : NULL;
  if (!a && (!live || g_live != 1 || !g_live_fn)) return 0;
  if (a) g_asked = 1; else g_live = 2;
  pthread_mutex_unlock(&g_mu); if (a) a(); else g_live_fn(); pthread_mutex_lock(&g_mu);
  if (a) { g_ask = NULL; g_asked = 0; } else g_live = 0;
  pthread_cond_broadcast(&g_cv); return 1; }
void ideil_gui_live_register(void (*fn)(void)) {  /* the calling thread draws live frames with fn (NULL: kept) */
  pthread_mutex_lock(&g_mu); if (fn) g_live_fn = fn; g_lean = pthread_self(); pthread_mutex_unlock(&g_mu); }
/* Run `b` on the main thread and wait for it (at once when called there). Callers are serialised; a busy
 * main thread (the idle peek) is woken at once instead of after its timeout. */
void ideil_gui_on_main(void (^b)(void)) {
  if (pthread_main_np()) { b(); return; }
  pthread_mutex_lock(&g_mu);
  if (g_live == 2 && pthread_equal(pthread_self(), g_lean)) {  /* a job of the live frame */
    g_inner = b; pthread_cond_broadcast(&g_cv);
    while (g_inner != NULL) if (!take_live(0)) pthread_cond_wait(&g_cv, &g_mu);
    pthread_mutex_unlock(&g_mu); return;
  }
  if (g_job != NULL) ideil_gui_wake();
  while (g_job != NULL) if (!take_live(1)) pthread_cond_wait(&g_cv, &g_mu);
  g_job = b; unsigned long ticket = g_done; pthread_cond_broadcast(&g_cv);
  while (g_done == ticket) if (!take_live(1)) pthread_cond_wait(&g_cv, &g_mu);
  pthread_mutex_unlock(&g_mu); }
static struct timespec after(int ms) {  /* the clock time `ms` from now */
  struct timeval now; gettimeofday(&now, NULL); long ns = now.tv_usec * 1000L + (ms % 1000) * 1000000L;
  return (struct timespec){now.tv_sec + ms / 1000 + ns / 1000000000L, ns % 1000000000L}; }
/* Main thread, inside a job: ask for the live frame, run its jobs until it is drawn; 0 when the
 * Lean thread did not take it within `ms` (it was busy outside ideil_gui_on_main). */
int ideil_gui_live_serve(int ms) {
  struct timespec dl = after(ms); pthread_mutex_lock(&g_mu); int r = g_live_fn && !g_live;
  if (r) { g_live = 1; pthread_cond_broadcast(&g_cv); }
  while (r) {
    if (g_inner != NULL) {
      void (^j)(void) = g_inner; pthread_mutex_unlock(&g_mu); ideil_gui_runq_drain(); j(); pthread_mutex_lock(&g_mu);
      g_inner = NULL; pthread_cond_broadcast(&g_cv);
    } else if (g_live == 0) break;
    else if (g_live == 2) pthread_cond_wait(&g_cv, &g_mu);
    else if (pthread_cond_timedwait(&g_cv, &g_mu, &dl) != 0 && g_live == 1) { g_live = 0; r = 0; }
  }
  pthread_mutex_unlock(&g_mu); return r; }
/* Main thread, inside a job: `b` run by the Lean thread (ideil_gui_live_register's) as it waits in
 * ideil_gui_on_main; 0 when it did not take it within 250 ms. */
int ideil_gui_ask(void (^b)(void)) {
  struct timespec dl = after(250); pthread_mutex_lock(&g_mu); g_ask = b; pthread_cond_broadcast(&g_cv);
  while (g_ask && (g_asked ? !pthread_cond_wait(&g_cv, &g_mu) : !pthread_cond_timedwait(&g_cv, &g_mu, &dl))) {}
  int ok = !g_ask; g_ask = NULL; pthread_mutex_unlock(&g_mu); return ok; }
/* The process entry point: stderr, the app's launch (document, PATH), the Lean thread, then the job loop. */
int ideil_gui_entry(int argc, char **argv) {
  const char *el = getenv("IDEIL_GUI_STDERR"); if (el && !strcmp(el, "log")) ideil_gui_log_stderr();
  argv = ideil_gui_cocoa_prelaunch(&argc, argv); g_argc = argc; g_argv = argv;  /* IDEiL.app: the document, PATH */
  pthread_attr_t at; pthread_t t; pthread_attr_init(&at); pthread_attr_setstacksize(&at, 64u << 20);
  if (pthread_create(&t, &at, run_lean_main, NULL) != 0) return main(argc, argv);
  pthread_mutex_lock(&g_mu);
  for (;;) {  /* never returns: the Lean thread calls exit */
    while (g_job == NULL) pthread_cond_wait(&g_cv, &g_mu);
    void (^job)(void) = g_job;
    pthread_mutex_unlock(&g_mu); ideil_gui_runq_drain(); job(); pthread_mutex_lock(&g_mu);  /* queued runs first */
    g_job = NULL; g_done++; pthread_cond_broadcast(&g_cv);
  }
}
#endif
