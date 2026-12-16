/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * The system calls of a checked save for Ideil/Rt/IO.lean (`Ideil.Rt.IO.writeChecked`): an exclusive create, an
 * open for writing in place, ftruncate, the permission bits, ACL and extended attributes of the old file put
 * on its replacement, an atomic swap of two names, realpath and access(W_OK). The toolchain lookup uses access(X_OK). One call per wrapper, errno ->
 * IO.Error; every decision (when to create, swap, swap back or write in place) is Lean's. C: O_EXCL,
 * renamex_np(RENAME_SWAP) / renameat2(RENAME_EXCHANGE), fcopyfile, fchmod, ftruncate, realpath and access have
 * no binding in the toolchain's runtime, and c/ideil_sys.c has no room under the 100-line rule. */
#include <lean/lean.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/stat.h>
#ifdef __APPLE__
#include <copyfile.h>
#endif
#define ERR(p) lean_io_result_mk_error(lean_decode_io_error(errno, p))
#define OK(o) lean_io_result_mk_ok(o)
#define S(o) lean_string_cstr(o)
#define RETRY(e) ({ long r_; do r_ = (e); while (r_ < 0 && errno == EINTR); r_; })
/* open(2) for writing that creates the file and fails (EEXIST) when the name is taken by anything, a dangling
 * symbolic link included; close-on-exec; `mode` less the umask */
LEAN_EXPORT lean_obj_res ideil_sys_open_excl(b_lean_obj_arg p, uint32_t mode, lean_obj_arg w) {
  long f = RETRY(open(S(p), O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, (mode_t)mode));
  return f < 0 ? ERR(p) : OK(lean_box_uint64((uint64_t)f));
}
/* open(2) for writing in place: no create, no truncation, through links; close-on-exec */
LEAN_EXPORT lean_obj_res ideil_sys_open_in_place(b_lean_obj_arg p, lean_obj_arg w) {
  long f = RETRY(open(S(p), O_WRONLY | O_CLOEXEC));
  return f < 0 ? ERR(p) : OK(lean_box_uint64((uint64_t)f));
}
/* ftruncate(2) of descriptor fd to len bytes */
LEAN_EXPORT lean_obj_res ideil_sys_ftruncate(uint64_t fd, uint64_t len, lean_obj_arg w) {
  return RETRY(ftruncate((int)fd, (off_t)len)) < 0 ? ERR(NULL) : OK(lean_box(0));
}
/* The permission bits (0777) of the file `src` put on descriptor `dst` (fchmod; its failure is the result), then,
 * on macOS, its ACL and extended attributes (fcopyfile without COPYFILE_STAT, so the times and the ownership stay
 * the new file's; a failure there is not reported: the text is what a save must keep). */
LEAN_EXPORT lean_obj_res ideil_fd_copy_meta(b_lean_obj_arg src, uint64_t dst, lean_obj_arg w) {
  struct stat s;
  if (stat(S(src), &s) < 0) return ERR(src);
  if (RETRY(fchmod((int)dst, s.st_mode & 0777)) < 0) return ERR(src);
#ifdef __APPLE__
  int sfd = (int)RETRY(open(S(src), O_RDONLY | O_NONBLOCK | O_CLOEXEC));
  if (sfd >= 0) { fcopyfile(sfd, (int)dst, NULL, COPYFILE_ACL | COPYFILE_XATTR); close(sfd); }
#endif
  return OK(lean_box(0));
}
/* Exchange the names a and b in one step (both must exist; neither is replaced); ENOTSUP and friends on a
 * volume that cannot */
LEAN_EXPORT lean_obj_res ideil_sys_rename_swap(b_lean_obj_arg a, b_lean_obj_arg b, lean_obj_arg w) {
#ifdef __APPLE__
  return RETRY(renamex_np(S(a), S(b), RENAME_SWAP)) < 0 ? ERR(b) : OK(lean_box(0));
#else
  return RETRY(renameat2(AT_FDCWD, S(a), AT_FDCWD, S(b), RENAME_EXCHANGE)) < 0 ? ERR(b) : OK(lean_box(0));
#endif
}
/* realpath(3): the absolute path with every symbolic link, `.` and `..` resolved */
LEAN_EXPORT lean_obj_res ideil_sys_realpath(b_lean_obj_arg p, lean_obj_arg w) {
  char buf[PATH_MAX];
  if (!realpath(S(p), buf)) return ERR(p);
  return OK(lean_mk_string(buf));
}
/* access(2) with W_OK: whether this process may write the file `p` (1) or not (0) */
LEAN_EXPORT lean_obj_res ideil_sys_writable(b_lean_obj_arg p, lean_obj_arg w) {
  return OK(lean_box(access(S(p), W_OK) == 0 ? 1 : 0));
}
/* Whether this process has permission to execute the program at p. */
LEAN_EXPORT lean_obj_res ideil_sys_executable(b_lean_obj_arg p, lean_obj_arg w) {
  return OK(lean_box(access(S(p), X_OK) == 0 ? 1 : 0));
}
