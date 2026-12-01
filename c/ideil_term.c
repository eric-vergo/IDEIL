/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The terminal UI's tty layer: raw mode, the window size, SIGWINCH, and on a fatal signal the dirty buffer
 * saved (beside its copy, renamed over it) and the tty restored. C: termios, ioctl and sigaction have no
 * Lean binding, and a signal handler may run only async-signal-safe C, never Lean. Called from the UI thread. */
#include <lean/lean.h>
#include <termios.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <signal.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static struct termios g_saved;
static volatile int g_raw = 0;
static int g_err = -1;               /* the real stderr while it is redirected to g_elog */
static char g_elog[1024];            /* ideil-stderr-<pid>.log (c/ideil_errlog.c; "" = none) */
static lean_object *g_text = NULL;   /* dirty buffer text for the crash handler (owned) */
static char g_rpath[4096], g_tpath[4112];  /* where to write it ("" = nothing), the name written first */
static volatile sig_atomic_t g_dying = 0, g_winch = 0;
static struct sigaction g_old[32];
static const int g_sigs[] = {SIGTERM, SIGHUP, SIGINT, SIGQUIT, SIGABRT, SIGSEGV, SIGBUS};
int ideil_errlog_open(const char *name, char *out, size_t n);  /* c/ideil_errlog.c */
static void restore_tty(void) {  /* async-signal-safe: cooked mode, main screen, cursor, no empty log */
  if (!g_raw) return; g_raw = 0; tcsetattr(STDIN_FILENO, TCSANOW, &g_saved);
  struct stat st; if (g_err >= 0 && fstat(STDERR_FILENO, &st) == 0 && st.st_size == 0) unlink(g_elog);
  static const char m[] = "\x1b[0m\x1b[?2004l\x1b[?25h\x1b[?1049l";
  if (write(STDOUT_FILENO, m, sizeof m - 1) < 0) return;
}
static void write_recovery(void) {  /* g_text to g_tpath (0600, no link), flushed, renamed over g_rpath; signal-safe */
  lean_object *t = g_text; if (t == NULL || g_rpath[0] == 0) return;
  int fd = open(g_tpath, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, 0600); if (fd < 0) return;
  const char *p = lean_string_cstr(t); size_t n = lean_string_size(t) - 1;
  while (n > 0) { ssize_t k = write(fd, p, n); if (k <= 0) break; p += k; n -= (size_t)k; }
  int ok = n == 0 && (fcntl(fd, F_FULLFSYNC) == 0 || fsync(fd) == 0); close(fd);  /* the old copy or all the new */
  if (ok) rename(g_tpath, g_rpath); else unlink(g_tpath);
}
/* Fatal signal: buffer saved, tty restored, then the old disposition (SEGV/BUS re-fault into Lean's handler). */
static void on_fatal(int sig) {
  if (!g_dying) {
    g_dying = 1; write_recovery(); restore_tty();
    static const char a[] = "IDEiL crashed (details: ", b[] = "). Unsaved edits: ";
    const char *r = g_text != NULL && g_rpath[0] ? g_rpath : "none", *l = g_elog[0] ? g_elog : "no log";
    if ((sig == SIGSEGV || sig == SIGBUS || sig == SIGABRT) && write(STDOUT_FILENO, a, sizeof a - 1) > 0
        && write(STDOUT_FILENO, l, strlen(l)) > 0 && write(STDOUT_FILENO, b, sizeof b - 1) > 0
        && write(STDOUT_FILENO, r, strlen(r)) > 0) g_dying = write(STDOUT_FILENO, "\n", 1);
  }
  sigaction(sig, &g_old[sig], NULL);
  if (sig != SIGSEGV && sig != SIGBUS) raise(sig);
}
static void at_exit(void) { restore_tty(); }  /* atexit: the tty back on any normal exit */
static void on_winch(int sig) { (void)sig; g_winch = 1; }  /* SIGWINCH: only a flag, polled each tick */
static void install_handlers(void) {  /* once: atexit, on_fatal and on_winch */
  static int done = 0; if (done) return; done = 1;
  atexit(at_exit);
  struct sigaction sa; memset(&sa, 0, sizeof sa);
  sa.sa_handler = on_fatal; sa.sa_flags = SA_ONSTACK; sigemptyset(&sa.sa_mask);
  for (size_t i = 0; i < sizeof g_sigs / sizeof g_sigs[0]; i++) sigaction(g_sigs[i], &sa, &g_old[g_sigs[i]]);
  sa.sa_handler = on_winch; sa.sa_flags = SA_RESTART; sigaction(SIGWINCH, &sa, NULL);
}
LEAN_EXPORT lean_obj_res ideil_term_winched(lean_obj_arg w) {  /* winched : IO Bool -- a SIGWINCH since the last call */
  int r = g_winch; g_winch = 0; return lean_io_result_mk_ok(lean_box(r != 0));
}
/* setRecovery : @& String → String → IO Unit -- the buffer on_fatal saves and where (owns `text`); "" clears */
LEAN_EXPORT lean_obj_res ideil_term_set_recovery(b_lean_obj_arg path, lean_obj_arg text, lean_obj_arg w) {
  lean_object *old = g_text;
  g_rpath[0] = 0; g_text = text; snprintf(g_tpath, sizeof g_tpath, "%s.crash.tmp", lean_string_cstr(path));  /* first */
  strncpy(g_rpath, lean_string_cstr(path), sizeof g_rpath - 1);
  if (old) lean_dec(old); return lean_io_result_mk_ok(lean_box(0));
}
/* enableRaw : IO Unit  -- also installs the crash/exit handlers once, and sends stderr to
   g_elog while raw (runtime dumps would corrupt the screen); see c/ideil_errlog.c. */
LEAN_EXPORT lean_obj_res ideil_term_enable_raw(lean_obj_arg w) {
  install_handlers();
  if (!g_raw && tcgetattr(STDIN_FILENO, &g_saved) == 0) {
    struct termios t = g_saved;
    t.c_lflag &= ~(ECHO | ICANON | ISIG | IEXTEN);
    t.c_iflag &= ~(IXON | ICRNL | BRKINT | INPCK | ISTRIP); t.c_oflag &= ~(OPOST);
    t.c_cflag |= CS8; t.c_cc[VMIN] = 0; t.c_cc[VTIME] = 1; /* 100 ms read timeout */
    tcsetattr(STDIN_FILENO, TCSAFLUSH, &t); g_raw = 1;
    int fd = ideil_errlog_open("ideil-stderr", g_elog, sizeof g_elog);
    if (fd >= 0) { g_err = fcntl(STDERR_FILENO, F_DUPFD_CLOEXEC, 0);  /* no child keeps the terminal */ dup2(fd, STDERR_FILENO); close(fd); }
  }
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_term_disable_raw(lean_obj_arg w) {  /* disableRaw : IO Unit -- and stderr back (empty log removed) */
  if (g_raw) { tcsetattr(STDIN_FILENO, TCSAFLUSH, &g_saved); g_raw = 0; }
  struct stat st; if (g_err >= 0 && fstat(STDERR_FILENO, &st) == 0 && st.st_size == 0) unlink(g_elog);
  if (g_err >= 0) { dup2(g_err, STDERR_FILENO); close(g_err); g_err = -1; } return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_term_win_size(lean_obj_arg w) {  /* winSize : IO (UInt32 × UInt32) -- (cols, rows) in cells, 0,0 if unknown */
  struct winsize ws; uint32_t cols = 0, rows = 0;
  if (ioctl(STDOUT_FILENO, TIOCGWINSZ, &ws) == 0) { cols = ws.ws_col; rows = ws.ws_row; }
  lean_object *pair = lean_alloc_ctor(0, 2, 0);
  lean_ctor_set(pair, 0, lean_box_uint32(cols)); lean_ctor_set(pair, 1, lean_box_uint32(rows));
  return lean_io_result_mk_ok(pair);
}
