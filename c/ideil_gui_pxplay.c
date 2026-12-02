/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The frame's primitives replayed: Lean lowers a frame's stored layers (the chrome, the canvas tiles, the
 * cell decorations, the image tabs, the cursor) and the editor's cell runs to byte arrays of primitives with
 * every coordinate final, the glyphs, masks and pictures as quads of the textures that Lean's caches name
 * (IdeilGui.Lower, IdeilGui.LowerText, the encoding in IdeilGui.Prim); this file walks such an array and makes
 * one call of c/ideil_r.h for each primitive, with no arithmetic other than the decoding. Also the glyph
 * faces' fonts. Main thread, inside ideil_gui_end's MAIN or a run queue's drain, except the setter (the Lean
 * thread). C: the callees are C. */
#ifdef __APPLE__
#include <string.h>
#include "ideil_gui.h"
/* The frame's bytes (`IdeilGui.encode`), held from the last ideil_gui_frame_set: set on the Lean thread
 * only between that thread's main-thread jobs, and read only inside them (compose), so the two never meet. */
static lean_object *g_frame;
/* The frame's bytes from Lean (owned), the bytes held before released. */
LEAN_EXPORT lean_obj_res ideil_gui_frame_set(lean_obj_arg b, lean_obj_arg w) {
  if (g_frame) lean_dec(g_frame);
  g_frame = b; return lean_io_result_mk_ok(lean_box(0));
}
/* The field words of each code (IdeilGui.arity): 0 rect, 1 quad, 2 line, 3 sdf, 4 sdf end, 5 clip push,
 * 6 clip pop. */
static const unsigned AR[7] = {5, 10, 6, 8, 0, 4, 0};
static float F(uint32_t v) { float f; memcpy(&f, &v, 4); return f; }  /* the float of its bits */
static IdeilRRect R(const uint32_t *a) { return (IdeilRRect){F(a[0]), F(a[1]), F(a[2]), F(a[3])}; }
IdeilRTex *ideil_gui_tex(int id);  /* c/ideil_gui_imgmem.c */
/* Texture id `id`'s texture: 1 the canvas (IdeilGui.TexCmd.canvasId), else the texture table's. */
static IdeilRTex *tex(uint32_t id) { return id == 1 ? g_canvas : ideil_gui_tex((int)id); }
/* Every primitive of the `n` bytes at `p` in order; a short or unknown primitive ends the walk. */
void ideil_gui_replay(const uint8_t *p, size_t n) {
  const uint8_t *end = p + n;
  uint32_t a[10], c;
  while (end - p >= 4) {
    memcpy(&c, p, 4); p += 4;
    if (c > 6 || (size_t)(end - p) < 4u * AR[c]) return;
    memcpy(a, p, 4u * AR[c]); p += 4u * AR[c];
    switch (c) {
    case 0: ideil_r_rect(R(a), a[4]); break;
    case 1: ideil_r_quad(tex(a[0]), R(a + 1), R(a + 5), a[9]); break;
    case 2: ideil_r_line(F(a[0]), F(a[1]), F(a[2]), F(a[3]), F(a[4]), a[5]); break;
    case 3: ideil_r_sdf(R(a), F(a[4]), F(a[5]), a[6], F(a[7])); break;
    case 4: ideil_r_sdf_end(); break;
    case 5: ideil_r_clip_push(R(a)); break;
    case 6: ideil_r_clip_pop(); break;
    }
  }
}
/* The frame's primitives (the last ideil_gui_frame_set). */
void ideil_gui_replay_frame(void) {
  if (g_frame) ideil_gui_replay(lean_sarray_cptr(g_frame), lean_sarray_size(g_frame));
}
void ideil_ct_set_font(int fid, const char *path);  /* c/ideil_gui_ct.m */
/* Glyph face `face` (3-31) is the font file at `path` ("": none). Lean empties its atlas after it and keeps
 * which faces have a file (a face without one draws in the UI font, face 0). */
LEAN_EXPORT lean_obj_res ideil_gui_glyph_face(uint32_t face, b_lean_obj_arg path, lean_obj_arg w) {
  const char *p = lean_string_cstr(path);
  if (face >= 3 && face < 32) MAIN(ideil_ct_set_font((int)face, p););
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
