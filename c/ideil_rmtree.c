/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * rm -r for Ideil.Rt.IO.removeAll, every step relative to an open directory descriptor: a folder is opened with
 * O_NOFOLLOW and its entries are examined (fstatat without following), opened and removed (unlinkat) through that
 * descriptor, so a folder swapped for a symbolic link while the removal runs cannot redirect it out of the tree; a
 * link is unlinked, never followed. C: each step must be relative to an open folder descriptor, and openat, fstatat,
 * fdopendir and unlinkat have no Lean binding; Ideil/Rt/ uses no runtime IO of the toolchain. c/ideil_sys.c had no
 * room. */
#include <lean/lean.h>
#include <errno.h>
#include <fcntl.h>
#include <dirent.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>

#define DEPTH 100 /* folders nested deeper are refused (ELOOP), so the open descriptors stay bounded */

static int remove_at(int dfd, const char *name, int depth);

/* Empty the folder of the open descriptor dfd (taken over and closed): 0, or the first errno. A pass removes what
 * readdir shows; the listing is read again until a pass finds nothing (removals during readdir may hide entries). */
static int clear(int dfd, int depth) {
  DIR *d = fdopendir(dfd);
  if (!d) { int e = errno; close(dfd); return e; }
  int err = 0, n = 1;
  while (!err && n) {
    rewinddir(d); n = 0; struct dirent *e;
    while (!err && (e = readdir(d)))
      if (strcmp(e->d_name, ".") && strcmp(e->d_name, "..")) { err = remove_at(dirfd(d), e->d_name, depth); n++; }
  }
  closedir(d);
  return err;
}

/* Remove the entry name of the folder dfd: a real folder (not followed if it became a link) emptied through its own
 * descriptor, then removed; anything else unlinked. 0 when it is gone, else the errno. */
static int remove_at(int dfd, const char *name, int depth) {
  struct stat s;
  if (fstatat(dfd, name, &s, AT_SYMLINK_NOFOLLOW) < 0) return errno == ENOENT ? 0 : errno;
  if (S_ISDIR(s.st_mode)) {
    if (depth <= 0) return ELOOP;
    int sub = openat(dfd, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (sub >= 0) {
      int err = clear(sub, depth - 1);
      if (err) return err;
      return unlinkat(dfd, name, AT_REMOVEDIR) < 0 && errno != ENOENT ? errno : 0;
    }
    if (errno != ELOOP && errno != ENOTDIR) return errno;  /* swapped for a link or a file: unlink that */
  }
  return unlinkat(dfd, name, 0) < 0 && errno != ENOENT ? errno : 0;
}

/* removeAll's work on the path p: trailing slashes dropped (a slash would make open and unlink resolve a link), an
 * empty path, "/" and a last component "." or ".." refused (EINVAL); then p itself unlinked when it is not a real
 * folder, else emptied through its descriptor and removed; an IO.Error naming p on the first failure. */
LEAN_EXPORT lean_obj_res ideil_sys_remove_tree(b_lean_obj_arg p) {
  char *path = strdup(lean_string_cstr(p));
  if (!path) return lean_io_result_mk_error(lean_decode_io_error(ENOMEM, p));
  size_t n = strlen(path);
  while (n > 1 && path[n - 1] == '/') path[--n] = 0;
  const char *last = strrchr(path, '/') ? strrchr(path, '/') + 1 : path;
  int err = 0;
  if (!n || !strcmp(path, "/") || !strcmp(last, ".") || !strcmp(last, "..")) err = EINVAL;
  else {
    int fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) err = (errno != ELOOP && errno != ENOTDIR) ? errno : (unlink(path) < 0 ? errno : 0);
    else if (!(err = clear(fd, DEPTH)) && rmdir(path) < 0) err = errno;
  }
  free(path);
  if (err) return lean_io_result_mk_error(lean_decode_io_error(err, p));
  return lean_io_result_mk_ok(lean_box(0));
}
