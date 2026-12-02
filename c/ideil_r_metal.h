/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The Metal backend's own declarations, shared by c/ideil_r_metal*.{c,m} and by no other file but the
 * native GUI's window (c/ideil_gui_nwin.m, which hands the backend its layer and window size). The
 * drawing calls of c/ideil_r.h are recorded here as vertices and passes (c/ideil_r_metal_rec.c, plain C)
 * and encoded into one command buffer at each flush (c/ideil_r_metal_enc.m). Every function is
 * documented where it is defined. Main thread. C: the record is plain C; the Metal objects are held by the
 * Objective-C files as retained pointers (`void *`). */
#ifndef IDEIL_R_METAL_H
#define IDEIL_R_METAL_H
#ifdef __APPLE__
#include "ideil_r.h"
/* A texture or a target: the MTLTexture (retained), its size, its texel format (c/ideil_r.h), whether it
 * is a target, its sampler (filter 0-2 of c/ideil_r.h, clamp 0 repeat / 1 clamp), its mipmap levels. */
struct IdeilRTex { void *mtl; int w, h, format, target, filter, clamp, levels; };
/* One vertex, 32 bytes: the position in the pass's units, the texture coordinate (or a box's offset from
 * its centre in device pixels), the box's shape (z <= 1: not a box; c/ideil_r_metal_msl.c), the colour. */
typedef struct { float x, y, u, v, sx, sy, sz; uint32_t rgba; } IdeilMVert;
/* A run of vertices drawn with one texture, sampler and scissor (`sw` < 0: none; device pixels). */
typedef struct { void *tex; int sampler, sx, sy, sw, sh; unsigned first, count; } IdeilMDraw;
/* A render pass: its target texture, cleared first when `clear` (to `rgba`), its units' scale to clip
 * space (2 k / width, 2 k / height for k pixels per unit), its draws. */
typedef struct { void *tex; int clear; uint32_t rgba; float kx, ky; unsigned first, count; } IdeilMPass;
/* c/ideil_r_metal_rec.c: the frame's record, read by the encoder and reset after it. */
extern IdeilMVert *ideil_m_verts; extern unsigned ideil_m_nverts;
extern IdeilMDraw *ideil_m_draws; extern unsigned ideil_m_ndraws;
extern IdeilMPass *ideil_m_passes; extern unsigned ideil_m_npasses;
void ideil_m_record_reset(void);
void ideil_m_emit(IdeilRTex *t, const IdeilMVert *v, unsigned n);  /* n vertices under the clip */
/* c/ideil_r_metal.m: the window's texture (the frame the drawable gets at present) and its pixel size. */
void *ideil_m_window_texture(int *w, int *h);
/* c/ideil_r_metal.m and c/ideil_r_metal_enc.m: the device and queue; the white texture shapes use. */
void *ideil_m_device(void); void *ideil_m_queue(void); IdeilRTex *ideil_m_white(void);
void ideil_m_wait(void);  /* the last committed command buffer completed */
/* c/ideil_r_metal.m, from the native GUI's window: the layer maker for c/ideil_native.h, the view whose
 * size the window has, and whether its backing store has the display's pixels (0: one pixel a point,
 * IDEIL_GUI_SCALE=1). */
void *ideil_r_metal_layer(void); void ideil_r_metal_view(void *view, int hidpi);
#endif
#endif
