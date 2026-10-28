/* IDEIL GUI main-thread trampoline (WP-14), linked only into ideil-gui. See docs/PURITY.md.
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
#include <unistd.h>
static char g_log[1024];
static void drop_empty_log(void) {
  struct stat st;
  fflush(stderr);
  if (g_log[0] && stat(g_log, &st) == 0 && st.st_size == 0) unlink(g_log);
}
/* Before any Lean code, when stderr is not a terminal (Finder launch) and IDEIL_GUI_STDERR
 * is unset. */
static void ideil_gui_log_stderr(void) {
  const char *t = getenv("TMPDIR");
  const char *d = t && *t ? t : "/tmp/";
  snprintf(g_log, sizeof g_log, "%s%sideil-gui-stderr-%d.log", d, d[strlen(d) - 1] == '/' ? "" : "/",
    (int)getpid());
  if (freopen(g_log, "a", stderr) == NULL) { g_log[0] = 0; return; }
  setvbuf(stderr, NULL, _IONBF, 0);
  atexit(drop_empty_log);
}
extern int main(int argc, char **argv);
char **ideil_gui_cocoa_prelaunch(int *argc, char **argv);  /* c/ideil_gui_cocoa.m (WP3-U3b) */
static int g_argc; static char **g_argv;
static pthread_mutex_t g_mu = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t g_cv = PTHREAD_COND_INITIALIZER;
static void (^g_job)(void) = NULL;
static unsigned long g_done = 0;
static void *run_lean_main(void *unused) { (void)unused; exit(main(g_argc, g_argv)); }
void ideil_gui_wake(void);  /* c/ideil_gui_idle.m (F-1, QA7-101) */
/* Run `b` on the main thread and wait for it. Callers are serialised; F-1: a busy main thread
 * (the idle peek) is woken at once instead of after its timeout. */
void ideil_gui_on_main(void (^b)(void)) {
  if (pthread_main_np()) { b(); return; }
  pthread_mutex_lock(&g_mu);
  if (g_job != NULL) ideil_gui_wake();
  while (g_job != NULL) pthread_cond_wait(&g_cv, &g_mu);
  g_job = b; unsigned long ticket = g_done;
  pthread_cond_broadcast(&g_cv);
  while (g_done == ticket) pthread_cond_wait(&g_cv, &g_mu);
  pthread_mutex_unlock(&g_mu);
}
int ideil_gui_entry(int argc, char **argv) {
  if (!isatty(2) && getenv("IDEIL_GUI_STDERR") == NULL) ideil_gui_log_stderr();
  argv = ideil_gui_cocoa_prelaunch(&argc, argv);  /* IDEIL.app: the document, PATH (U3b) */
  g_argc = argc; g_argv = argv;
  pthread_attr_t at; pthread_t t;
  pthread_attr_init(&at);
  pthread_attr_setstacksize(&at, 64u << 20);
  if (pthread_create(&t, &at, run_lean_main, NULL) != 0) return main(argc, argv);
  pthread_mutex_lock(&g_mu);
  for (;;) {  /* never returns: the Lean thread calls exit */
    while (g_job == NULL) pthread_cond_wait(&g_cv, &g_mu);
    void (^job)(void) = g_job;
    pthread_mutex_unlock(&g_mu);
    job();
    pthread_mutex_lock(&g_mu);
    g_job = NULL; g_done++;
    pthread_cond_broadcast(&g_cv);
  }
}
#endif
