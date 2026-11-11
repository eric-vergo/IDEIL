/* IDEiL GUI main-thread trampoline (WP-14), linked only into ideil-gui. See docs/PURITY.md.
 * Cocoa (and so raylib/GLFW) must run on the process main thread, but the Lean 4.35 runtime's
 * lean_run_main always runs the Lean `main` on a fresh big-stack thread. ideil-gui is linked
 * with `-e _ideil_gui_entry`: the entry point starts the normal C `main` (Lean's) on a second
 * thread and keeps the main thread serving jobs; c/ideil_gui.c sends every raylib call here
 * with ideil_gui_on_main. (dispatch_main() is no good: it exits the main thread.)
 * Also (WP2-P8): stderr goes to $TMPDIR/ideil-gui-stderr-<pid>.log (removed at exit when
 * empty), as the terminal ideil keeps its stderr; fonts moved to c/ideil_gui_font.c. */
#ifdef __APPLE__
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <unistd.h>
static char g_log[1024];
static void drop_empty_log(void) {
  struct stat st; fflush(stderr);
  if (g_log[0] && stat(g_log, &st) == 0 && st.st_size == 0) unlink(g_log);
}
/* Before any Lean code, when stderr is not a terminal (Finder launch) and IDEIL_GUI_STDERR is unset. */
static void ideil_gui_log_stderr(void) {
  const char *t = getenv("TMPDIR"), *d = t && *t ? t : "/tmp/";
  snprintf(g_log, sizeof g_log, "%s%sideil-gui-stderr-%d.log", d, d[strlen(d) - 1] == '/' ? "" : "/", (int)getpid());
  if (freopen(g_log, "a", stderr) == NULL) { g_log[0] = 0; return; }
  setvbuf(stderr, NULL, _IONBF, 0); atexit(drop_empty_log);
}
extern int main(int argc, char **argv);
char **ideil_gui_cocoa_prelaunch(int *argc, char **argv);  /* c/ideil_gui_cocoa.m (WP3-U3b) */
static int g_argc; static char **g_argv;
static pthread_mutex_t g_mu = PTHREAD_MUTEX_INITIALIZER; static pthread_cond_t g_cv = PTHREAD_COND_INITIALIZER;
static void (^g_job)(void) = NULL; static unsigned long g_done = 0;
static void *run_lean_main(void *unused) { (void)unused; exit(main(g_argc, g_argv)); }
void ideil_gui_wake(void);  /* c/ideil_gui_idle.m (F-1, QA7-101) */
/* Round 6 A4 (c/ideil_gui_live.m): a live frame asked by the main thread from inside a resize
 * (g_live 1), drawn by the Lean thread (2) while it waits here; its jobs go through g_inner. */
static void (^g_inner)(void) = NULL; static int g_live = 0; static void (*g_live_fn)(void); static pthread_t g_lean;
static int take_live(void) {  /* lock held */
  if (g_live != 1 || !g_live_fn || !pthread_equal(pthread_self(), g_lean)) return 0;
  g_live = 2; pthread_mutex_unlock(&g_mu); g_live_fn(); pthread_mutex_lock(&g_mu);
  g_live = 0; pthread_cond_broadcast(&g_cv); return 1;
}
void ideil_gui_live_register(void (*fn)(void)) {
  pthread_mutex_lock(&g_mu); g_live_fn = fn; g_lean = pthread_self(); pthread_mutex_unlock(&g_mu);
}
/* Run `b` on the main thread and wait for it. Callers are serialised; F-1: a busy main thread
 * (the idle peek) is woken at once instead of after its timeout. */
void ideil_gui_on_main(void (^b)(void)) {
  if (pthread_main_np()) { b(); return; }
  pthread_mutex_lock(&g_mu);
  if (g_live == 2 && pthread_equal(pthread_self(), g_lean)) {  /* a job of the live frame */
    g_inner = b; pthread_cond_broadcast(&g_cv);
    while (g_inner != NULL) pthread_cond_wait(&g_cv, &g_mu);
    pthread_mutex_unlock(&g_mu); return;
  }
  if (g_job != NULL) ideil_gui_wake();
  while (g_job != NULL) if (!take_live()) pthread_cond_wait(&g_cv, &g_mu);
  g_job = b; unsigned long ticket = g_done;
  pthread_cond_broadcast(&g_cv);
  while (g_done == ticket) if (!take_live()) pthread_cond_wait(&g_cv, &g_mu);
  pthread_mutex_unlock(&g_mu);
}
/* Main thread, inside a job: ask for the live frame, run its jobs until it is drawn; 0 when the
 * Lean thread did not take it within `ms` (it was busy outside ideil_gui_on_main). */
int ideil_gui_live_serve(int ms) {
  struct timeval now; gettimeofday(&now, NULL);
  long ns = now.tv_usec * 1000L + (ms % 1000) * 1000000L;
  struct timespec dl = {now.tv_sec + ms / 1000 + ns / 1000000000L, ns % 1000000000L};
  pthread_mutex_lock(&g_mu);
  int r = g_live_fn && !g_live;
  if (r) { g_live = 1; pthread_cond_broadcast(&g_cv); }
  while (r) {
    if (g_inner != NULL) {
      void (^j)(void) = g_inner; pthread_mutex_unlock(&g_mu); j(); pthread_mutex_lock(&g_mu);
      g_inner = NULL; pthread_cond_broadcast(&g_cv);
    } else if (g_live == 0) break;
    else if (g_live == 2) pthread_cond_wait(&g_cv, &g_mu);
    else if (pthread_cond_timedwait(&g_cv, &g_mu, &dl) != 0 && g_live == 1) { g_live = 0; r = 0; }
  }
  pthread_mutex_unlock(&g_mu); return r;
}
int ideil_gui_entry(int argc, char **argv) {
  if (!isatty(2) && getenv("IDEIL_GUI_STDERR") == NULL) ideil_gui_log_stderr();
  argv = ideil_gui_cocoa_prelaunch(&argc, argv);  /* IDEiL.app: the document, PATH (U3b) */
  g_argc = argc; g_argv = argv;
  pthread_attr_t at; pthread_t t; pthread_attr_init(&at); pthread_attr_setstacksize(&at, 64u << 20);
  if (pthread_create(&t, &at, run_lean_main, NULL) != 0) return main(argc, argv);
  pthread_mutex_lock(&g_mu);
  for (;;) {  /* never returns: the Lean thread calls exit */
    while (g_job == NULL) pthread_cond_wait(&g_cv, &g_mu);
    void (^job)(void) = g_job;
    pthread_mutex_unlock(&g_mu); job(); pthread_mutex_lock(&g_mu);
    g_job = NULL; g_done++; pthread_cond_broadcast(&g_cv);
  }
}
#endif
