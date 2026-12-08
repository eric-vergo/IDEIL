/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The recovery folder held open (Ideil/Project/Recovery.lean): a private folder opened once, and the
 * copies created, read, renamed into place and removed relative to its descriptor, never through a
 * link, so a folder swapped for a link while IDEiL runs is never written through (the data and its
 * flush are Ideil.Rt.IO's, on the descriptor this file opens). Also a process's start time, the
 * part of an instance's id that tells a live instance that wrote copies from a reused pid, and the
 * machine's hardware UUID, which Lean hashes into the host part of the id. One syscall step per
 * wrapper, errno -> IO.Error, any thread; what to hold, when and why is Lean's. C: openat, renameat,
 * unlinkat, proc_pidinfo and gethostuuid are calls the toolchain's IO.FS does not reach. */
#include <lean/lean.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <unistd.h>
#include <sys/stat.h>
#include <time.h>
#ifdef __APPLE__
#include <libproc.h>
#include <sys/proc_info.h>
#include <uuid/uuid.h>
#endif
#define ERR(e) (errno = (e), lean_io_result_mk_error(lean_decode_io_error(errno, NULL)))
#define OK(o) lean_io_result_mk_ok(o)
#define S(o) lean_string_cstr(o)
/* hold : UInt64 → String → Bool → IO UInt64 -- the folder `name` relative to the held folder `dfd`
 * (2^64 - 1: `name` is a path), made with mode 0700 when `create` and missing, opened with
 * O_DIRECTORY | O_NOFOLLOW (a link at `name` fails), owned by this user (else EACCES); its mode is kept */
LEAN_EXPORT lean_obj_res ideil_dir_hold(uint64_t dfd, b_lean_obj_arg name, uint8_t create, lean_obj_arg w) {
  int at = dfd == UINT64_MAX ? AT_FDCWD : (int)dfd;
  if (create && mkdirat(at, S(name), 0700) != 0 && errno != EEXIST) return ERR(errno);
  int fd = openat(at, S(name), O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
  if (fd < 0) return ERR(errno);
  struct stat st; int e = 0;
  if (fstat(fd, &st) != 0) e = errno;
  else if (!S_ISDIR(st.st_mode)) e = ENOTDIR;
  else if (st.st_uid != getuid()) e = EACCES;
  if (e) { close(fd); return ERR(e); }
  return OK(lean_box_uint64((uint64_t)fd));
}
/* openExcl : UInt64 → String → UInt32 → IO UInt64 -- a new file `name` in the held folder, opened to
 * write with O_CREAT | O_EXCL | O_NOFOLLOW and the permission bits `mode`: never an existing file,
 * never through a link */
LEAN_EXPORT lean_obj_res ideil_at_open_excl(uint64_t dfd, b_lean_obj_arg name, uint32_t mode, lean_obj_arg w) {
  int fd = openat((int)dfd, S(name), O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, (mode_t)mode);
  return fd < 0 ? ERR(errno) : OK(lean_box_uint64((uint64_t)fd));
}
/* rename : UInt64 → String → String → IO Unit -- `src` renamed over `dst`, both in the held folder (a
 * link at `dst` is replaced, never followed) */
LEAN_EXPORT lean_obj_res ideil_at_rename(uint64_t dfd, b_lean_obj_arg src, b_lean_obj_arg dst, lean_obj_arg w) {
  return renameat((int)dfd, S(src), (int)dfd, S(dst)) != 0 ? ERR(errno) : OK(lean_box(0));
}
/* read : UInt64 → String → UInt64 → IO ByteArray -- `name` in the held folder, a regular file of at
 * most `max` bytes, opened without following a link and without blocking (else ELOOP, EFTYPE, EFBIG) */
LEAN_EXPORT lean_obj_res ideil_at_read(uint64_t dfd, b_lean_obj_arg name, uint64_t max, lean_obj_arg w) {
  int fd = openat((int)dfd, S(name), O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
  if (fd < 0) return ERR(errno);
  struct stat st;
  int bad = fstat(fd, &st) != 0 ? errno : !S_ISREG(st.st_mode) ? EFTYPE : (uint64_t)st.st_size > max ? EFBIG : 0;
  if (bad) { close(fd); return ERR(bad); }
  lean_object *a = lean_alloc_sarray(1, 0, (size_t)st.st_size); size_t off = 0;
  while (off < (size_t)st.st_size) {
    ssize_t k = read(fd, lean_sarray_cptr(a) + off, (size_t)st.st_size - off);
    if (k < 0 && errno == EINTR) continue;
    if (k < 0) { int e = errno; lean_dec(a); close(fd); return ERR(e); }  /* a read error is the answer */
    if (k == 0) break;  /* the file got shorter: what was read (the caller compares it) */
    off += (size_t)k;
  }
  lean_to_sarray(a)->m_size = off; close(fd); return OK(a);
}
/* unlink : UInt64 → String → IO Unit -- `name` removed from the held folder (a link itself, never what
 * it names); a name that is not there is no error */
LEAN_EXPORT lean_obj_res ideil_at_unlink(uint64_t dfd, b_lean_obj_arg name, lean_obj_arg w) {
  if (unlinkat((int)dfd, S(name), 0) != 0 && errno != ENOENT) return ERR(errno);
  return OK(lean_box(0));
}
/* startTime : UInt32 → IO UInt64 -- when the process `pid` started, in microseconds after 1970; 0 when
 * there is no such process (or this system cannot tell) */
LEAN_EXPORT lean_obj_res ideil_proc_start_us(uint32_t pid, lean_obj_arg w) {
#ifdef __APPLE__
  struct proc_bsdinfo bi;
  if (proc_pidinfo((int)pid, PROC_PIDTBSDINFO, 0, &bi, (int)sizeof bi) == (int)sizeof bi)
    return OK(lean_box_uint64(bi.pbi_start_tvsec * 1000000ull + bi.pbi_start_tvusec));
#else
  (void)pid;
#endif
  return OK(lean_box_uint64(0));
}
/* hostUuid : IO String -- this machine's hardware UUID as text (gethostuuid, waiting at most 2 s); "" when the
 * system cannot tell. Lean hashes it before it is written anywhere. */
LEAN_EXPORT lean_obj_res ideil_host_uuid(lean_obj_arg w) {
  char t[40] = "";
#ifdef __APPLE__
  uuid_t u; struct timespec ts = {2, 0};
  if (gethostuuid(u, &ts) == 0) uuid_unparse_lower(u, t);
#endif
  return OK(lean_mk_string(t));
}
