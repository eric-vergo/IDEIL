/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * What the shared-runtime worker's check needs (Ideil.Rt.SharedRuntime): the sha256 of a file, read in
 * 1 MiB blocks (the toolchain's runtime library is 170 MB), and the file of the loaded image that holds
 * the Lean runtime (the executable when it is linked statically, libleanshared.dylib when it is shared).
 * Verify This Build (Ideil.Project.BuildVerify) uses the same digest, also over bytes in memory (a
 * program normalised before it is hashed), and memmem to find the identity slot in a 200 MB program.
 * C: CommonCrypto's digest and dladdr are system C APIs the toolchain does not reach; a Lean sha256 over
 * 170 MB would cost seconds where this costs a tenth of one. */
#include <errno.h>
#include <fcntl.h>
#include <lean/lean.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#ifdef __APPLE__
#include <CommonCrypto/CommonDigest.h>
#include <dlfcn.h>
#endif

/* hex : the lowercase hex of a finished digest, as a Lean string. */
#ifdef __APPLE__
static lean_obj_res hex(const unsigned char *d) {
  char out[2 * CC_SHA256_DIGEST_LENGTH + 1];
  for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) snprintf(out + 2 * i, 3, "%02x", d[i]);
  return lean_mk_string(out);
}
#endif

/* sha256File : @& String → IO String -- the lowercase hex sha256 of the file's bytes; an IO error
 * when it cannot be opened or read (and on systems without CommonCrypto). */
LEAN_EXPORT lean_obj_res ideil_sha256_file(b_lean_obj_arg path, lean_obj_arg w) {
  (void)w;
#ifdef __APPLE__
  int fd = open(lean_string_cstr(path), O_RDONLY | O_CLOEXEC);
  if (fd < 0) return lean_io_result_mk_error(lean_decode_io_error(errno, path));
  enum { BLOCK = 1 << 20 };
  unsigned char *buf = malloc(BLOCK);
  if (!buf) { close(fd); return lean_io_result_mk_error(lean_decode_io_error(ENOMEM, path)); }
  CC_SHA256_CTX c;
  CC_SHA256_Init(&c);
  ssize_t n;
  while ((n = read(fd, buf, BLOCK)) > 0 || (n < 0 && errno == EINTR))
    if (n > 0) CC_SHA256_Update(&c, buf, (CC_LONG)n);
  int err = n < 0 ? errno : 0;
  free(buf);
  close(fd);
  if (err) return lean_io_result_mk_error(lean_decode_io_error(err, path));
  unsigned char d[CC_SHA256_DIGEST_LENGTH];
  CC_SHA256_Final(d, &c);
  return lean_io_result_mk_ok(hex(d));
#else
  return lean_io_result_mk_error(lean_decode_io_error(ENOSYS, path));
#endif
}

/* sha256Bytes : @& ByteArray → String -- the lowercase hex sha256 of the bytes ("" without
 * CommonCrypto). */
LEAN_EXPORT lean_obj_res ideil_sha256_bytes(b_lean_obj_arg b) {
#ifdef __APPLE__
  CC_SHA256_CTX c;
  CC_SHA256_Init(&c);
  const unsigned char *p = lean_sarray_cptr(b);
  for (size_t left = lean_sarray_size(b), n; left > 0; left -= n, p += n) {
    n = left < (1u << 30) ? left : (1u << 30);  /* CC_LONG is 32 bits */
    CC_SHA256_Update(&c, p, (CC_LONG)n);
  }
  unsigned char d[CC_SHA256_DIGEST_LENGTH];
  CC_SHA256_Final(d, &c);
  return hex(d);
#else
  return lean_mk_string("");
#endif
}

/* bytesFind : @& ByteArray → @& ByteArray → USize → USize -- the first index at or after start
 * where needle occurs in hay, else hay's size (memmem). */
LEAN_EXPORT size_t ideil_bytes_find(b_lean_obj_arg hay, b_lean_obj_arg needle, size_t start) {
  size_t n = lean_sarray_size(hay), m = lean_sarray_size(needle);
  if (start > n) return n;
  const uint8_t *h = lean_sarray_cptr(hay);
  const uint8_t *p = memmem(h + start, n - start, lean_sarray_cptr(needle), m);
  return p ? (size_t)(p - h) : n;
}

/* runtimeImage : Unit → IO String -- the path of the loaded image that defines the Lean runtime's
 * lean_io_mark_end_initialization; "" when it is not known. */
LEAN_EXPORT lean_obj_res ideil_runtime_image(lean_obj_arg u, lean_obj_arg w) {
  (void)u;
  (void)w;
#ifdef __APPLE__
  Dl_info i;
  if (dladdr((const void *)&lean_io_mark_end_initialization, &i) && i.dli_fname)
    return lean_io_result_mk_ok(lean_mk_string(i.dli_fname));
#endif
  return lean_io_result_mk_ok(lean_mk_string(""));
}
