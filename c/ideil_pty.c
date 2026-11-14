/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Pseudo-terminals for the integrated terminal: openpt + fork/setsid/TIOCSCTTY/execve, TIOCSWINSZ,
 * tcgetpgrp, poll(2); any thread. Policy (argv/env, PATH lookup, write queue, EOF/EIO, close/kill) is
 * Lean (Ideil/Rt/Pty.lean). C: no Lean binding, and posix_spawn cannot give the child a controlling tty. */
#include <lean/lean.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdlib.h>
#include <termios.h>
#include <unistd.h>
#include <sys/ioctl.h>
#define ERR(p) lean_io_result_mk_error(lean_decode_io_error(errno, p))
#define OK(o) lean_io_result_mk_ok(o)
#define S(o) lean_string_cstr(o)

/* #[master_fd, pid]; prog absolute; argv/envp arrays; cwd "" = inherit */
LEAN_EXPORT lean_obj_res ideil_pty_spawn(b_lean_obj_arg prog, b_lean_obj_arg argv, b_lean_obj_arg envp,
    b_lean_obj_arg cwd, uint32_t cols, uint32_t rows, lean_obj_arg w) {
  size_t n = lean_array_size(argv), k = lean_array_size(envp);
  char **av = calloc(n + 1, sizeof(char *)), **ev = calloc(k + 1, sizeof(char *)), buf[128];
  for (size_t i = 0; i < n; i++) av[i] = (char *)S(lean_array_get_core(argv, i));
  for (size_t i = 0; i < k; i++) ev[i] = (char *)S(lean_array_get_core(envp, i));
  struct winsize ws = {.ws_row = (unsigned short)rows, .ws_col = (unsigned short)cols};
  int m = posix_openpt(O_RDWR | O_NOCTTY), s = -1, e;
  if (m < 0) goto fail;
  fcntl(m, F_SETFD, FD_CLOEXEC); fcntl(m, F_SETFL, O_NONBLOCK); /* a blocking write > 1 byte can block */
  if (grantpt(m) || unlockpt(m) || ptsname_r(m, buf, sizeof buf)) goto fail;
  if ((s = open(buf, O_RDWR | O_NOCTTY | O_CLOEXEC)) < 0) goto fail;  /* dup2 below clears it on 0-2 */
  ioctl(s, TIOCSWINSZ, &ws);
  struct termios t;
  if (tcgetattr(s, &t) == 0) { t.c_iflag |= IUTF8; t.c_cc[VERASE] = 0x7f; tcsetattr(s, TCSANOW, &t); }
  pid_t pid = fork();
  if (pid == 0) { /* child: async-signal-safe calls only */
    setsid(); ioctl(s, TIOCSCTTY, 0);
    dup2(s, 0); dup2(s, 1); dup2(s, 2);
    for (int fd = 3, n = getdtablesize(); fd < n; fd++) close(fd); /* s, m, IDEiL's own fds */
    sigset_t none; sigemptyset(&none); sigprocmask(SIG_SETMASK, &none, NULL);
    int sigs[] = {SIGHUP, SIGINT, SIGQUIT, SIGTERM, SIGPIPE, SIGCHLD, SIGTSTP, SIGTTIN, SIGTTOU};
    for (size_t i = 0; i < sizeof sigs / sizeof sigs[0]; i++) signal(sigs[i], SIG_DFL);
    if (S(cwd)[0]) chdir(S(cwd));
    execve(S(prog), av, ev);
    _exit(127);
  }
  if (pid < 0) goto fail;
  close(s); free(av); free(ev);
  lean_object *a = lean_mk_empty_array();
  a = lean_array_push(a, lean_box_uint64((uint64_t)m));
  return OK(lean_array_push(a, lean_box_uint64((uint64_t)pid)));
fail:
  e = errno; if (s >= 0) close(s); if (m >= 0) close(m);
  free(av); free(ev); errno = e; return ERR(prog);
}
/* TIOCSWINSZ on the master (the kernel sends SIGWINCH to the foreground process group) */
LEAN_EXPORT lean_obj_res ideil_pty_resize(uint64_t fd, uint32_t cols, uint32_t rows, lean_obj_arg w) {
  struct winsize ws = {.ws_row = (unsigned short)rows, .ws_col = (unsigned short)cols};
  return ioctl((int)fd, TIOCSWINSZ, &ws) < 0 ? ERR(NULL) : OK(lean_box(0));
}
/* The terminal's foreground process group (tcgetpgrp on the master), 0 on error */
LEAN_EXPORT lean_obj_res ideil_pty_fg(uint64_t fd, lean_obj_arg w) {
  pid_t g = tcgetpgrp((int)fd); return OK(lean_box_uint64(g < 0 ? 0 : (uint64_t)g)); }
/* fds[i] = fd | (events << 32), events: 1 POLLIN, 2 POLLOUT; result bit i set when ready (HUP/ERR
   count as ready); EINTR → 0; ≤ 64 fds */
LEAN_EXPORT lean_obj_res ideil_pty_poll(b_lean_obj_arg fds, uint32_t timeout_ms, lean_obj_arg w) {
  struct pollfd p[64]; size_t n = lean_array_size(fds);
  if (n > 64) { errno = EINVAL; return ERR(NULL); }
  for (size_t i = 0; i < n; i++) {
    uint64_t v = lean_unbox_uint64(lean_array_get_core(fds, i));
    p[i].fd = (int)(uint32_t)v; p[i].revents = 0;
    p[i].events = (short)(((v >> 32) & 1 ? POLLIN : 0) | ((v >> 32) & 2 ? POLLOUT : 0));
  }
  int r = poll(p, (nfds_t)n, (int)timeout_ms);
  if (r < 0) return errno == EINTR ? OK(lean_box_uint64(0)) : ERR(NULL);
  uint64_t mask = 0;
  for (size_t i = 0; i < n; i++)
    if (p[i].revents & (p[i].events | POLLHUP | POLLERR | POLLNVAL)) mask |= 1ull << i;
  return OK(lean_box_uint64(mask));
}
