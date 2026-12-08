/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Loopback TCP for the in-process static site server (Ideil.Project.Serve over Ideil.Rt.Net): the
 * listening and accepting socket, the shutdown that ends a connection when the server stops, and the path of
 * an open file (the server checks the file it opened, not the path it looked up); reads and writes reuse
 * c/ideil_sys.c, readiness Rt.poll
 * (c/ideil_pty.c). Everything HTTP is Lean. C: the toolchain's TCP is libuv under Std.Internal, which
 * Ideil/ may not use (scripts/purity-check.sh). Any thread. */
#include <lean/lean.h>
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <netinet/in.h>
#include <stdint.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <stdio.h>
#include <unistd.h>

static lean_obj_res fail(int fd) {  /* errno as an IO.Error, closing fd (if >= 0) first */
  int e = errno;
  if (fd >= 0) close(fd);
  return lean_io_result_mk_error(lean_decode_io_error(e, NULL));
}

/* A TCP socket listening on 127.0.0.1:port (0 = any free port), close-on-exec and non-blocking
 * (accept after poll never waits). Returns fd | bound port << 32. */
LEAN_EXPORT lean_obj_res ideil_net_listen(uint32_t port, lean_obj_arg w) {
  int fd = socket(AF_INET, SOCK_STREAM, 0);
  if (fd < 0) return fail(-1);
  int one = 1;
  setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
  fcntl(fd, F_SETFD, FD_CLOEXEC);
  struct sockaddr_in a = {0};
  a.sin_family = AF_INET;
  a.sin_port = htons((uint16_t)port);
  a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  if (bind(fd, (struct sockaddr *)&a, sizeof a) < 0 || listen(fd, 64) < 0) return fail(fd);
  socklen_t n = sizeof a;
  if (getsockname(fd, (struct sockaddr *)&a, &n) < 0) return fail(fd);
  fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK);
  return lean_io_result_mk_ok(lean_box_uint64((uint64_t)fd | (uint64_t)ntohs(a.sin_port) << 32));
}

/* One pending connection of the listening `fd`: a blocking, close-on-exec descriptor without
 * SIGPIPE and with 10 s read/write timeouts (a stalled client frees its thread); UINT64_MAX when
 * none is pending. */
LEAN_EXPORT lean_obj_res ideil_net_accept(uint64_t fd, lean_obj_arg w) {
  int c = accept((int)fd, NULL, NULL);
  if (c < 0) {
    if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR || errno == ECONNABORTED)
      return lean_io_result_mk_ok(lean_box_uint64(UINT64_MAX));
    return fail(-1);
  }
  fcntl(c, F_SETFL, fcntl(c, F_GETFL) & ~O_NONBLOCK);
  fcntl(c, F_SETFD, FD_CLOEXEC);
  int one = 1;
#ifdef SO_NOSIGPIPE
  setsockopt(c, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof one);
#endif
  struct timeval tv = {10, 0};
  setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
  setsockopt(c, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv);
  return lean_io_result_mk_ok(lean_box_uint64((uint64_t)c));
}

/* shutdown(2) of both directions of the connection `fd`: a read or a write that blocks on it in another thread
 * returns at once, and the peer sees the end. The descriptor stays open: the thread that owns it closes it. */
LEAN_EXPORT lean_obj_res ideil_net_shutdown(uint64_t fd, lean_obj_arg w) {
  shutdown((int)fd, SHUT_RDWR);
  return lean_io_result_mk_ok(lean_box(0));
}

/* The path of the file open on descriptor `fd`, as the system names it now (fcntl F_GETPATH on macOS, the
 * link /proc/self/fd/<fd> elsewhere): every link resolved. */
LEAN_EXPORT lean_obj_res ideil_fd_path(uint64_t fd, lean_obj_arg w) {
  char buf[PATH_MAX];
#ifdef F_GETPATH
  if (fcntl((int)fd, F_GETPATH, buf) < 0) return fail(-1);
#else
  char l[64];
  snprintf(l, sizeof l, "/proc/self/fd/%d", (int)fd);
  ssize_t n = readlink(l, buf, sizeof buf - 1);
  if (n < 0) return fail(-1);
  buf[n] = 0;
#endif
  return lean_io_result_mk_ok(lean_mk_string(buf));
}
