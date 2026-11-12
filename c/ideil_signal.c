/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Quit signals and the children of the process (Ideil.Rt.Signal). SIGTERM, SIGHUP and SIGINT only set a
 * flag that the shells' loop polls every tick: it then quits in order (settings and session written,
 * recovery copies of dirty tabs, engines shut down). A second such signal, or no exit within 3 s (a loop
 * that is stuck), takes the handler that was there before (the terminal's: the dirty buffer saved, the tty
 * restored) or the default action. Every child started through Ideil.Rt.IO is tracked here; at exit and on
 * that fallback each still-tracked child gets SIGTERM, then SIGKILL 200 ms later at a normal exit. A
 * SIGKILL of this process runs none of this: children then end when their pipes close.
 * C: sigaction, alarm and kill in a signal handler, which may run only async-signal-safe C. */
#include <lean/lean.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>
#define KIDS 256
static volatile sig_atomic_t g_sig = 0;           /* the quit signal seen, 0: none */
static struct sigaction g_prev[32];               /* the handlers before install */
static volatile pid_t g_kids[KIDS];               /* tracked children, 0: a free slot */
static const int g_quit[] = {SIGTERM, SIGHUP, SIGINT};
static void kill_kids(int s) {  /* async-signal-safe: `s` to every tracked child that is still ours */
  for (int i = 0; i < KIDS; i++) {
    pid_t p = g_kids[i]; if (p <= 0) continue;
    if (waitpid(p, NULL, WNOHANG) != 0) { g_kids[i] = 0; continue; }  /* ended, or no child of ours */
    kill(p, s);
  }
}
static int any_kid(void) {  /* whether a tracked child is left */
  for (int i = 0; i < KIDS; i++) if (g_kids[i] > 0) return 1;
  return 0;
}
static void fallback(int sig) {  /* the children told, then the previous handler (or the default) */
  kill_kids(SIGTERM);
  sigaction(sig, &g_prev[sig], NULL);
  raise(sig);
}
static void on_quit(int sig) {  /* first signal: the flag and a 3 s alarm; second: the fallback */
  if (g_sig) { fallback(sig); return; }
  g_sig = sig; alarm(3);
}
static void on_alarm(int sig) { (void)sig; if (g_sig) fallback(g_sig); }  /* the loop did not end */
static void at_exit(void) {  /* a normal exit (IO.Process.exit too): no child outlives the process */
  if (!any_kid()) return;
  kill_kids(SIGTERM); usleep(200000); kill_kids(SIGKILL);
}
/* install : IO Unit -- once; call it after any other handler of these signals (the terminal's) */
LEAN_EXPORT lean_obj_res ideil_sig_install(lean_obj_arg w) {
  static int done = 0;
  if (!done) {
    done = 1; atexit(at_exit);
    struct sigaction sa; memset(&sa, 0, sizeof sa); sigemptyset(&sa.sa_mask);
    sa.sa_handler = on_quit; sa.sa_flags = SA_RESTART;
    for (size_t i = 0; i < sizeof g_quit / sizeof g_quit[0]; i++) sigaction(g_quit[i], &sa, &g_prev[g_quit[i]]);
    sa.sa_handler = on_alarm; sigaction(SIGALRM, &sa, &g_prev[SIGALRM]);
  }
  return lean_io_result_mk_ok(lean_box(0));
}
/* pending : IO UInt32 -- the quit signal received (0: none); it stays set */
LEAN_EXPORT lean_obj_res ideil_sig_pending(lean_obj_arg w) {
  return lean_io_result_mk_ok(lean_box_uint32((uint32_t)g_sig));
}
/* track : UInt64 → IO Unit -- a child to end with the process (a full table: not tracked) */
LEAN_EXPORT lean_obj_res ideil_sig_track(uint64_t pid, lean_obj_arg w) {
  for (int i = 0; i < KIDS && pid > 0; i++) if (g_kids[i] == 0) { g_kids[i] = (pid_t)pid; break; }
  return lean_io_result_mk_ok(lean_box(0));
}
/* untrack : UInt64 → IO Unit -- a child that was reaped (its pid may be reused) */
LEAN_EXPORT lean_obj_res ideil_sig_untrack(uint64_t pid, lean_obj_arg w) {
  for (int i = 0; i < KIDS; i++) if (g_kids[i] == (pid_t)pid) g_kids[i] = 0;
  return lean_io_result_mk_ok(lean_box(0));
}
