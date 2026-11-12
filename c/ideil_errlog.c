/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The stderr log files of the GUI (a Finder launch) and of the terminal UI (while the screen is raw):
 * `<dir>/<name>-<pid>.log` in $TMPDIR, else the per-user temporary folder, never the shared /tmp; opened
 * appending, created with mode 0600, never through a symbolic link, and kept only when it is a regular
 * file of this user. C: it runs before any Lean code (the GUI's entry) and from the tty layer's C. */
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
/* The folder of the logs in `d` (n bytes): $TMPDIR when set, else confstr's per-user temporary folder;
 * 0 when there is none (no log: the shared /tmp is never used). */
static int log_dir(char *d, size_t n) {
  const char *t = getenv("TMPDIR");
  if (t && *t) { snprintf(d, n, "%s", t); return 1; }
#ifdef _CS_DARWIN_USER_TEMP_DIR
  size_t k = confstr(_CS_DARWIN_USER_TEMP_DIR, d, n);
  return k > 0 && k <= n;
#else
  return 0;
#endif
}
/* Open the log `<dir>/<name>-<pid>.log`, its path in `out` (n bytes); the descriptor, or -1 (and `out`
 * empty) when there is no folder, the name is taken by a link or by a file that is not this user's. */
int ideil_errlog_open(const char *name, char *out, size_t n) {
  char d[1024]; out[0] = 0;
  if (!log_dir(d, sizeof d)) return -1;
  size_t k = strlen(d);
  snprintf(out, n, "%s%s%s-%d.log", d, k > 0 && d[k - 1] == '/' ? "" : "/", name, (int)getpid());
  int fd = open(out, O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600);
  struct stat st;
  if (fd >= 0 && (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) || st.st_uid != getuid())) {
    close(fd); fd = -1;
  }
  if (fd < 0) out[0] = 0;
  return fd;
}
