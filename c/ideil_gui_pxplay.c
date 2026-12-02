/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The frame's primitives replayed: Lean lowers a frame's stored layers (the chrome, the canvas tiles, the
 * cell decorations, the cursor) to one byte array of primitives with every snapped coordinate already on
 * its device pixel (IdeilGui.Lower, the encoding in IdeilGui.Prim); this file walks it and makes one call
 * for each primitive, through c/ideil_r.h or a native helper that holds a texture cache, with no arithmetic
 * beyond the decoding. Also the glyph faces and the advance of a glyph op's character. Main thread, inside
 * ideil_gui_end's MAIN, except the setter (the Lean thread). C: the callees are C. */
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
 * 6 clip pop, 7 text, 8 icon, 9 glyph, 10 image, 11 mask, 12 the image tabs; 7, 10 and 11 then have a
 * byte count and the bytes, which end with a zero. */
static const unsigned AR[13] = {5, 10, 6, 8, 0, 4, 0, 6, 6, 9, 4, 4, 1};
static float F(uint32_t v) { float f; memcpy(&f, &v, 4); return f; }  /* the float of its bits */
static IdeilRRect R(const uint32_t *a) { return (IdeilRRect){F(a[0]), F(a[1]), F(a[2]), F(a[3])}; }
static IdeilRTex *tex(uint32_t id) { return id == 1 ? g_canvas : NULL; }  /* texture ids: 1 the canvas */
/* Glyph op 9 (cp, face, px, lk, ox, oy, mirror, kp, rgba): the atlas entry of `cp` (c/ideil_gui_uitext.c)
 * with its origin at device pixel (ox, oy), reflected in the vertical through it when `mirror`. */
static void glyph(const uint32_t *a) {
  float kp = F(a[7]), o = (float)(int32_t)a[4];
  IdeilGlyph *e = ideil_gui_glyph((int)a[0], (int)a[2], F(a[3]), 400, (int)a[1]);
  if (e->adv < 0 || e->page < 0) return;
  float gx = a[6] ? o - e->ox - e->w : o + e->ox, gy = (float)(int32_t)a[5] - e->oy;
  ideil_r_quad(ideil_gui_glyph_page(e->page), (IdeilRRect){e->x, e->y, a[6] ? -e->w : e->w, e->h},
    (IdeilRRect){gx / kp, gy / kp, e->w / kp, e->h / kp}, a[8]);
}
/* Every primitive of the frame in order; a short or unknown primitive ends the walk. */
void ideil_gui_replay_frame(void) {
  if (!g_frame) return;
  const uint8_t *p = lean_sarray_cptr(g_frame), *end = p + lean_sarray_size(g_frame);
  uint32_t a[10], c, n;
  while (end - p >= 4) {
    memcpy(&c, p, 4); p += 4;
    if (c > 12 || (size_t)(end - p) < 4u * AR[c]) return;
    memcpy(a, p, 4u * AR[c]); p += 4u * AR[c];
    const char *s = NULL;
    if (c == 7 || c == 10 || c == 11) {
      if (end - p < 4) return;
      memcpy(&n, p, 4); p += 4;
      if (n == 0 || (size_t)(end - p) < n || p[n - 1]) return;
      s = (const char *)p; p += n;
    }
    switch (c) {
    case 0: ideil_r_rect(R(a), a[4]); break;
    case 1: ideil_r_quad(tex(a[0]), R(a + 1), R(a + 5), a[9]); break;
    case 2: ideil_r_line(F(a[0]), F(a[1]), F(a[2]), F(a[3]), F(a[4]), a[5]); break;
    case 3: ideil_r_sdf(R(a), F(a[4]), F(a[5]), a[6], F(a[7])); break;
    case 4: ideil_r_sdf_end(); break;
    case 5: ideil_r_clip_push(R(a)); break;
    case 6: ideil_r_clip_pop(); break;
    case 7: ideil_gui_uitext(s, F(a[0]), F(a[1]), (int)a[2], (int)a[3], a[4], 1, F(a[5])); break;
    case 8: ideil_gui_icon_draw((int)a[0], F(a[1]), F(a[2]), (int)a[3], a[4], F(a[5])); break;
    case 9: glyph(a); break;
    case 10: ideil_gui_image_px(s, R(a)); break;
    case 11: ideil_imgmem_draw_sub(s, F(a[0]), F(a[1]), a[2], F(a[3])); break;
    case 12: ideil_gui_replay_images(F(a[0])); break;
    }
  }
}
/* The advance of code point `cp` as op 9 draws it in glyph face `face` (3-31: its font, or the font CoreText's
 * cascade picks for a character the font lacks), measured at 16 points, in 1/100000 em; all ones when no font has
 * it (Lean's TeX layout takes it for a character KaTeX's faces lack). */
LEAN_EXPORT lean_obj_res ideil_gui_glyph_advance(uint32_t face, uint32_t cp, lean_obj_arg w) {
  __block uint32_t r = 0xFFFFFFFFu;
  MAIN(float k = ideil_gui_dpi(); IdeilGlyph *e = ideil_gui_glyph((int)cp, (int)(64 * k + 0.5f), k, 400, (int)face);
       if (e->adv >= 0) r = (uint32_t)(e->adv / 16.0f * 100000 + 0.5f););
  return lean_io_result_mk_ok(lean_box_uint32(r));
}
void ideil_ct_set_font(int fid, const char *path);  /* c/ideil_gui_ct.m */
/* Glyph face `face` (3-31) is the font file at `path` ("": none); the atlas is refilled. Lean keeps which
 * faces have a file (a face without one draws in the UI font, face 0). */
LEAN_EXPORT lean_obj_res ideil_gui_glyph_face(uint32_t face, b_lean_obj_arg path, lean_obj_arg w) {
  const char *p = lean_string_cstr(path);
  if (face >= 3 && face < 32) MAIN(ideil_ct_set_font((int)face, p); ideil_gui_uitext_unload(););
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
