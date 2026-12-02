/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Pictures: image tabs and the chrome's picture files. Lean keeps the pictures (IdeilGui.Caches: an
 * 8-picture LRU store), names their textures (c/ideil_gui_imgmem.c) and draws them as primitives
 * (IdeilGui.Lower.lowerImages); this file decodes for it, from the bytes that Lean read and hashed, or from a
 * path. Any thread. C: the decoders are C (c/ideil_r.h). */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <stdio.h>
#include <string.h>
#include <fcntl.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>
/* The picture at `path` decoded from memory: opened without blocking (a FIFO opens at once) and read only
 * when the opened descriptor is a regular file of at most 64 MiB (ImageSource.maxInput in Lean); else no image. */
static IdeilRImage load_regular(const char *path) {
  IdeilRImage im = {0}; struct stat st; int fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
  if (fd < 0) return im; unsigned char *b = NULL; ssize_t n = 0, r = 0;
  const char *ext = strrchr(path, '.'); if (ext == path) ext = NULL;  /* from the last dot, raylib's GetFileExtension */
  if (fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_size <= 67108864 && (b = malloc(st.st_size + 1)))
    while (n <= st.st_size && (r = read(fd, b + n, st.st_size + 1 - n)) > 0) n += r;
  close(fd);
  if (b && n > 0 && n <= st.st_size) ideil_r_decode(ext, b, (int)n, &im);
  free(b); return im;
}
static lean_obj_res packed(IdeilRImage im) {  /* `im` for Lean: width, height (words), RGBA; empty without pixels */
  size_t n = im.px ? (size_t)im.w * im.h * 4 : 0; lean_object *a = lean_alloc_sarray(1, n ? n + 8 : 0, n ? n + 8 : 0);
  if (n) { uint32_t d[2] = {(uint32_t)im.w, (uint32_t)im.h}; memcpy(lean_sarray_cptr(a), d, 8);
    memcpy(lean_sarray_cptr(a) + 8, im.px, n); }
  if (im.px) ideil_r_image_free(&im);
  return lean_io_result_mk_ok(a); }
/* `bytes` decoded as the format of extension `ext` (Lean read them, at most 64 MiB, and checked the header). */
LEAN_EXPORT lean_obj_res ideil_gui_image_decode(b_lean_obj_arg ext, b_lean_obj_arg bytes, lean_obj_arg w) {
  IdeilRImage im = {0}; size_t n = lean_sarray_size(bytes);
  if (n > 0 && n <= 67108864) ideil_r_decode(lean_string_cstr(ext), lean_sarray_cptr(bytes), (int)n, &im);
  return packed(im); }
LEAN_EXPORT lean_obj_res ideil_gui_image_load(b_lean_obj_arg path, lean_obj_arg w) {  /* the file decoded */
  return packed(load_regular(lean_string_cstr(path))); }
void ideil_gui_images_unload(void) { ideil_gui_imgmem_unload(); }  /* main thread: every texture freed */
#endif
