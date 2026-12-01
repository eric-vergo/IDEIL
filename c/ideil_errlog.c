/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The per-user temporary folder (the first of $TMPDIR and the folder confstr names that is a directory of
 * this user that neither its group nor others may write; never a shared folder such as /tmp) and what lives
 * there. The stderr log files of the GUI (a Finder launch) and of the terminal UI (while the screen is raw):
 * a fresh `<dir>/<name>-<pid>.log` (`-<pid>-<k>.log` when that name is taken), created with mode 0600 and
 * O_EXCL, never through a link and never an existing file. For the Lean side (`Ideil.Project.Recovery`, the
 * recovery copies when there is no settings folder): the folder itself, and a directory made private to
 * this user. C: it runs before any Lean code (the GUI's entry), from the tty layer's C, and needs
 * confstr, opens that do not follow a link and fchmod, which Lean's runtime does not offer. */
#include <errno.h>
#include <fcntl.h>
#include <lean/lean.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
/* Candidate `i` for the per-user temporary folder, written to `d` (n bytes): 0 is $TMPDIR (when set and
 * not empty), 1 the per-user folder confstr names. 1 when there is that candidate, else 0. */
static int temp_candidate(int i, char *d, size_t n) {
  if (i == 0) {
    const char *t = getenv("TMPDIR");
    if (!t || !*t) return 0;
    snprintf(d, n, "%s", t); return 1;
  }
#ifdef _CS_DARWIN_USER_TEMP_DIR
  size_t k = confstr(_CS_DARWIN_USER_TEMP_DIR, d, n);
  return k > 0 && k <= n;
#else
  return 0;
#endif
}
/* The per-user temporary folder in `r` (PATH_MAX bytes): the first candidate whose real path is a directory of
 * this user that neither its group nor others may write (so a $TMPDIR naming the shared /tmp gives way to
 * confstr's folder), as that real path; 0 when there is none. */
static int user_temp(char *r) {
  char d[1024]; struct stat st;
  for (int i = 0; i < 2; i++)
    if (temp_candidate(i, d, sizeof d) && realpath(d, r) && stat(r, &st) == 0 && S_ISDIR(st.st_mode)
        && st.st_uid == getuid() && !(st.st_mode & (S_IWGRP | S_IWOTH)))
      return 1;
  return 0;
}
/* Open a new log `<dir>/<name>-<pid>.log` in the per-user temporary folder (`-<pid>-<k>.log`, k < 16, when
 * a file has the name), its path in `out` (n bytes); the descriptor, or -1 (and `out` empty) when there is
 * no such folder or no free name. It is created (O_EXCL), so an existing file or link is never written. */
int ideil_errlog_open(const char *name, char *out, size_t n) {
  char d[PATH_MAX]; out[0] = 0;
  if (!user_temp(d)) return -1;
  for (int k = 0; k < 16; k++) {
    if (k == 0) snprintf(out, n, "%s/%s-%d.log", d, name, (int)getpid());
    else snprintf(out, n, "%s/%s-%d-%d.log", d, name, (int)getpid(), k);
    int fd = open(out, O_WRONLY | O_APPEND | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd >= 0) return fd;
    if (errno != EEXIST) break;
  }
  out[0] = 0;
  return -1;
}
/* The per-user temporary folder for the Lean side (`user_temp`); "" when there is none. */
LEAN_EXPORT lean_obj_res ideil_user_temp_dir(lean_obj_arg w) {
  char r[PATH_MAX];
  return lean_io_result_mk_ok(lean_mk_string(user_temp(r) ? r : ""));
}
/* Make `p` this user's private directory: created with mode 0700 when missing and `create` is set, then
 * opened without following a link at `p`, kept only when it is a directory owned by this user, and its mode
 * set to 0700. True when `p` is such a directory now. */
LEAN_EXPORT lean_obj_res ideil_private_dir(b_lean_obj_arg p, uint8_t create, lean_obj_arg w) {
  const char *s = lean_string_cstr(p); struct stat st; int ok = 0;
  if (create) mkdir(s, 0700);
  int fd = open(s, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
  if (fd >= 0) {
    ok = fstat(fd, &st) == 0 && S_ISDIR(st.st_mode) && st.st_uid == getuid()
      && ((st.st_mode & 07777) == 0700 || fchmod(fd, 0700) == 0);
    close(fd);
  }
  return lean_io_result_mk_ok(lean_box(ok));
}
