/* IDEiL terminal shim. Keep under 100 lines; every function listed in docs/PURITY.md. */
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
static char g_elog[1024];            /* $TMPDIR/ideil-stderr-<pid>.log (WP-13: per process) */
static lean_object *g_text = NULL;   /* dirty buffer text for the crash handler (owned) */
static char g_rpath[4096];           /* where to write it; "" = nothing to recover */
static volatile sig_atomic_t g_dying = 0, g_winch = 0;
static struct sigaction g_old[32];
static const int g_sigs[] = {SIGTERM, SIGHUP, SIGINT, SIGQUIT, SIGABRT, SIGSEGV, SIGBUS};
/* Async-signal-safe (tcsetattr, fstat, unlink, write): cooked mode, main screen, cursor, no empty log. */
static void restore_tty(void) {
  if (!g_raw) return; g_raw = 0; tcsetattr(STDIN_FILENO, TCSANOW, &g_saved);
  struct stat st; if (g_err >= 0 && fstat(STDERR_FILENO, &st) == 0 && st.st_size == 0) unlink(g_elog);
  static const char m[] = "\x1b[0m\x1b[?2004l\x1b[?25h\x1b[?1049l";
  if (write(STDOUT_FILENO, m, sizeof m - 1) < 0) return;
}
static void write_recovery(void) {
  lean_object *t = g_text; if (t == NULL || g_rpath[0] == 0) return;
  int fd = open(g_rpath, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, 0600); if (fd < 0) return;
  const char *p = lean_string_cstr(t); size_t n = lean_string_size(t) - 1;
  while (n > 0) { ssize_t k = write(fd, p, n); if (k <= 0) break; p += k; n -= (size_t)k; }
  close(fd);
}
/* Fatal signal: save the buffer, restore the tty, then run the previous disposition
   (SIGSEGV/SIGBUS return and re-fault into Lean's stack-overflow handler). */
static void on_fatal(int sig) {
  if (!g_dying) {
    g_dying = 1; write_recovery(); restore_tty();
    static const char a[] = "IDEiL crashed (details: ", b[] = "). Unsaved edits: <file>.ideil-recover\n";
    if ((sig == SIGSEGV || sig == SIGBUS || sig == SIGABRT) && write(STDOUT_FILENO, a, sizeof a - 1) > 0
        && write(STDOUT_FILENO, g_elog, strlen(g_elog)) > 0) g_dying = write(STDOUT_FILENO, b, sizeof b - 1);
  }
  sigaction(sig, &g_old[sig], NULL);
  if (sig != SIGSEGV && sig != SIGBUS) raise(sig);
}
static void at_exit(void) { restore_tty(); }
static void on_winch(int sig) { (void)sig; g_winch = 1; }
static void install_handlers(void) {
  static int done = 0; if (done) return; done = 1;
  atexit(at_exit);
  const char *d = getenv("TMPDIR"); if (d == NULL || d[0] == 0) d = "/tmp";
  snprintf(g_elog, sizeof g_elog, "%s%sideil-stderr-%d.log", d, d[strlen(d) - 1] == '/' ? "" : "/", (int)getpid());
  struct sigaction sa; memset(&sa, 0, sizeof sa);
  sa.sa_handler = on_fatal; sa.sa_flags = SA_ONSTACK; sigemptyset(&sa.sa_mask);
  for (size_t i = 0; i < sizeof g_sigs / sizeof g_sigs[0]; i++) sigaction(g_sigs[i], &sa, &g_old[g_sigs[i]]);
  sa.sa_handler = on_winch; sa.sa_flags = SA_RESTART; sigaction(SIGWINCH, &sa, NULL);
}
/* winched : IO Bool  -- a SIGWINCH arrived since the last call (QA1-12: shrink+grow in one tick) */
LEAN_EXPORT lean_obj_res ideil_term_winched(lean_obj_arg w) {
  int r = g_winch; g_winch = 0; return lean_io_result_mk_ok(lean_box(r != 0));
}
/* setRecovery : @& String → String → IO Unit  -- path "" clears */
LEAN_EXPORT lean_obj_res ideil_term_set_recovery(b_lean_obj_arg path, lean_obj_arg text, lean_obj_arg w) {
  lean_object *old = g_text;
  g_rpath[0] = 0; g_text = text; strncpy(g_rpath, lean_string_cstr(path), sizeof g_rpath - 1);
  if (old) lean_dec(old);
  return lean_io_result_mk_ok(lean_box(0));
}
/* enableRaw : IO Unit  -- also installs the crash/exit handlers once, and sends stderr to
   g_elog while raw (runtime dumps would corrupt the screen; QA1-01). O_NOFOLLOW: no symlink games. */
LEAN_EXPORT lean_obj_res ideil_term_enable_raw(lean_obj_arg w) {
  install_handlers();
  if (!g_raw && tcgetattr(STDIN_FILENO, &g_saved) == 0) {
    struct termios t = g_saved;
    t.c_lflag &= ~(ECHO | ICANON | ISIG | IEXTEN);
    t.c_iflag &= ~(IXON | ICRNL | BRKINT | INPCK | ISTRIP); t.c_oflag &= ~(OPOST);
    t.c_cflag |= CS8; t.c_cc[VMIN] = 0; t.c_cc[VTIME] = 1; /* 100 ms read timeout */
    tcsetattr(STDIN_FILENO, TCSAFLUSH, &t); g_raw = 1;
    int fd = open(g_elog, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, 0600);
    if (fd >= 0) { g_err = dup(STDERR_FILENO); dup2(fd, STDERR_FILENO); close(fd); }
  }
  return lean_io_result_mk_ok(lean_box(0));
}
/* disableRaw : IO Unit  -- also gives stderr back (and removes the log if nothing was written) */
LEAN_EXPORT lean_obj_res ideil_term_disable_raw(lean_obj_arg w) {
  if (g_raw) { tcsetattr(STDIN_FILENO, TCSAFLUSH, &g_saved); g_raw = 0; }
  struct stat st; if (g_err >= 0 && fstat(STDERR_FILENO, &st) == 0 && st.st_size == 0) unlink(g_elog);
  if (g_err >= 0) { dup2(g_err, STDERR_FILENO); close(g_err); g_err = -1; }
  return lean_io_result_mk_ok(lean_box(0));
}
/* winSize : IO (UInt32 × UInt32)  -- (cols, rows), 0,0 if unknown */
LEAN_EXPORT lean_obj_res ideil_term_win_size(lean_obj_arg w) {
  struct winsize ws; uint32_t cols = 0, rows = 0;
  if (ioctl(STDOUT_FILENO, TIOCGWINSZ, &ws) == 0) { cols = ws.ws_col; rows = ws.ws_row; }
  lean_object *pair = lean_alloc_ctor(0, 2, 0);
  lean_ctor_set(pair, 0, lean_box_uint32(cols)); lean_ctor_set(pair, 1, lean_box_uint32(rows));
  return lean_io_result_mk_ok(pair);
}
