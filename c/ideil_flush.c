/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * Flush a file's data, or a folder's entries, to the disk itself, for Ideil.Rt.IO.Fd.flushToDisk (the
 * crash-recovery copies, which must survive a power cut once written). On macOS `fsync` only hands the
 * data to the drive, whose cache may still lose it; `fcntl(F_FULLFSYNC)` asks the drive to write its cache
 * to the medium. A file system that does not support it (some network and FAT volumes answer ENOTSUP or
 * EINVAL) gets `fsync`, the most it offers. C: fcntl and fsync on a descriptor are POSIX and Darwin calls
 * the toolchain does not reach; when to call it is Lean's. */
#include <lean/lean.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
/* flushToDisk : UInt64 → IO Unit -- F_FULLFSYNC on `fd`, else fsync; an error of the call that ran is the
 * result (errno → IO.Error) */
LEAN_EXPORT lean_obj_res ideil_fd_flush_to_disk(uint64_t fd) {
  int r;
#ifdef F_FULLFSYNC
  do r = fcntl((int)fd, F_FULLFSYNC); while (r < 0 && errno == EINTR);
  if (r < 0 && (errno == ENOTSUP || errno == EINVAL || errno == ENOTTY))
#endif
    do r = fsync((int)fd); while (r < 0 && errno == EINTR);
  if (r < 0) return lean_io_result_mk_error(lean_decode_io_error(errno, NULL));
  return lean_io_result_mk_ok(lean_box(0));
}
