/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The GUI's drawing interface: the only way a C or Objective-C file of the GUI draws. Two backends, each
 * its own archive: raylib and rlgl (c/ideil_r_raylib*.c, ideil-gui) and Metal (c/ideil_r_metal*,
 * ideil-gui-metal); no other file may import a drawing function (the reach gate's `drawSymbols`).
 * Windowing, input and timing are not here. Invariants:
 * - Threads: the main thread only, except the images in memory at the end (any thread).
 * - Coordinates: x right, y down, from the top-left of the current target, in its units: the window's
 *   points (scaled to its pixels), a target's pixels, or a scaled target's pixels / scale (an integer).
 * - Colours: 0xRRGGBBAA, straight alpha. Every primitive blends src * a + dst * (1 - a) on all four
 *   channels, on the encoded values (no linearisation): a target's alpha falls below 1 under a
 *   translucent draw; the window is opaque, its readback has alpha 1.
 * - Rasterisation: quads, rectangles and lines are not anti-aliased; pixel centres decide coverage;
 *   textures are sampled at texel centres; a negative source width or height mirrors over
 *   [x, x + |w|]; a line is a quadrilateral thick / 2 on each side of the segment, its ends square.
 * - Order: primitives draw in call order into a queue; `ideil_r_flush` sends it to the GPU; a readback
 *   sees only what was flushed; `ideil_r_present` shows the window's flushed frame (it does not flush).
 * - Textures: the backend owns each texture and its handle, valid from `_new` to `_free`; the caller
 *   flushes before a free when it drew the texture since the last flush, and the backend keeps it until
 *   the GPU is done with it. A new target's texels are undefined until its first clear. An update after
 *   trilinear sampling made the mipmaps leaves them stale.
 * - Clips: a stack. A push clips to its rectangle met with the one below; a pop returns to the one
 *   below, or to none. Eight are kept: a push on eight clips but is not kept. Clip rectangles are cut
 *   to whole units toward zero, each field alone. `ideil_r_clip_reset` drops them all. A clear ignores
 *   the clips.
 * C: raylib is a C API taking structs by value; the Objective-C files include this header too (it
 * names no backend's type). */
/* Order, the rules every caller keeps (IdeilGui.Prim states them for a frame's primitives):
 * - The clip stack is one for all targets, and a change of target neither saves nor clears it: it is
 *   empty at each `ideil_r_target` and `ideil_r_frame_begin` (every push popped before).
 * - Targets do not nest: from a target, the next target is the window (`ideil_r_target(NULL, 1)`).
 * - Between `ideil_r_sdf` and `ideil_r_sdf_end`: rectangles, quads, lines, boxes and clips only; never
 *   a change of target, a readback or a present.
 * - `ideil_r_readback_surface` comes after the flush and before the present. */
#ifndef IDEIL_R_H
#define IDEIL_R_H
#ifdef __APPLE__
#include <stddef.h>
#include <stdint.h>
typedef struct { float x, y, w, h; } IdeilRRect;  /* a rectangle in the current target's units */
typedef struct IdeilRTex IdeilRTex;              /* a texture or a target, the backend's */
/* An image in memory: w x h RGBA8 pixels, rows from the top, straight alpha; `px` from malloc. */
typedef struct { unsigned char *px; int w, h; } IdeilRImage;
enum { IDEIL_R_RGBA8, IDEIL_R_GRAY_ALPHA };  /* texel formats: 8-bit RGBA; 8-bit grey and alpha, sampled (g, g, g, a) */
enum { IDEIL_R_POINT, IDEIL_R_BILINEAR, IDEIL_R_TRILINEAR };  /* sampling (trilinear: mipmapped) */

void ideil_r_init(void); void ideil_r_shutdown(void);  /* after the window opened; before it closes */
/* The frame's start: the window is the target. Then the target `t` from now, drawn at `scale` pixels
 * per unit (1 or 2); NULL: the window again. */
void ideil_r_frame_begin(void); void ideil_r_target(IdeilRTex *t, float scale);
void ideil_r_clear(uint32_t rgba);                   /* the whole target set to `rgba` */
void ideil_r_flush(void);                            /* the queued draws sent to the GPU */
void ideil_r_present(void);                          /* the window's frame shown (the swap) */
/* The window's size in points and in pixels; its pixels per point (1 when unknown). */
void ideil_r_window_points(int *w, int *h); void ideil_r_window_pixels(int *w, int *h);
float ideil_r_dpi(void);

/* The rectangle `src` of `t` (texels; from the top-left for every texture, a target's too; a negative
 * width or height mirrors) drawn into `dst`, its texels times `rgba`. */
void ideil_r_quad(IdeilRTex *t, IdeilRRect src, IdeilRRect dst, uint32_t rgba);
void ideil_r_rect(IdeilRRect r, uint32_t rgba);  /* the rectangle filled */
/* The segment from (x0, y0) to (x1, y1) as a quadrilateral `thick` wide, centred on it. */
void ideil_r_line(float x0, float y0, float x1, float y1, float thick, uint32_t rgba);
/* An anti-aliased rounded box `r`, corner radius `rad` (at most half the shorter side): filled when
 * `thick` is 0, outlined `thick` inside when positive, a soft shadow of blur -`thick` outside it when
 * negative; `kp` device pixels per unit. `ideil_r_sdf_end` closes a run of ops holding boxes (raylib:
 * the shader that draws them, which also draws the other primitives, stays bound until then). */
void ideil_r_sdf(IdeilRRect r, float rad, float thick, uint32_t rgba, float kp); void ideil_r_sdf_end(void);
void ideil_r_clip_push(IdeilRRect r); void ideil_r_clip_pop(void); void ideil_r_clip_reset(void);

/* A w x h texture of `format` from `px` (rows from the top; NULL: all zero), sampled by points, its
 * edges repeated; NULL on a failure. A w x h RGBA8 target, cleared by its first `ideil_r_clear`; NULL on
 * a failure too (a caller that draws into NULL draws into the window). */
IdeilRTex *ideil_r_texture_new(int w, int h, int format, const void *px);
IdeilRTex *ideil_r_target_new(int w, int h);
/* The texels (x, y, w, h) of `t` replaced by `px` (its format, rows from the top). */
void ideil_r_texture_update(IdeilRTex *t, int x, int y, int w, int h, const void *px);
/* Sampling: one of the enum above (trilinear makes the mipmaps once); edges clamped, not repeated. */
void ideil_r_texture_filter(IdeilRTex *t, int filter); void ideil_r_texture_clamp(IdeilRTex *t);
void ideil_r_texture_size(const IdeilRTex *t, int *w, int *h);
void ideil_r_texture_free(IdeilRTex *t);  /* NULL: nothing */
/* The pixels of target `t` (NULL: the window's framebuffer, its pixel size) as an image; 0 on a
 * failure. The window's framebuffer into the IOSurface `surface` (an IOSurfaceRef, w x h BGRA pixels):
 * rows flipped to the top first, alpha set to 1, the GPU finished; 0 on a failure. */
int ideil_r_readback(IdeilRTex *t, IdeilRImage *out);
int ideil_r_readback_surface(void *surface, int w, int h);

/* Images in memory (any thread): `bytes` (`n`, a PNG, JPEG, GIF or BMP; `ext` ".png" or NULL, a hint)
 * decoded, unless more than IDEIL_R_MAX_PIXELS pixels (an untrusted project's header alone could ask for
 * gigabytes); `im` written as a PNG at `path` (`rgb`: without its alpha); the PNG `over` drawn scaled
 * into the PNG `base` at the pixel rect (x, y, w, h), from the same rect of `over` when `same`, else
 * all of it, saved in place; an image's pixels freed. 1 = done. */
#define IDEIL_R_MAX_PIXELS (1 << 26)
int ideil_r_decode(const char *ext, const void *bytes, int n, IdeilRImage *out);
int ideil_r_png_save(const char *path, const IdeilRImage *im, int rgb);
int ideil_r_png_overlay(const char *base, const char *over, int same, int x, int y, int w, int h);
void ideil_r_image_free(IdeilRImage *im);
#endif
#endif
