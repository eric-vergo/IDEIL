/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The raylib backend's own declarations, shared by c/ideil_r_raylib*.c and by no other file: what a
 * texture handle of c/ideil_r.h holds. Main thread. C: raylib's structs pass by value. */
#ifndef IDEIL_R_RAYLIB_H
#define IDEIL_R_RAYLIB_H
#ifdef __APPLE__
#include "ideil_r.h"
#include <raylib.h>
/* A texture (`rt.texture` alone) or a render target (`target` 1: `rt` whole, its texture stored with
 * its rows from the bottom, so a quad from it is flipped). */
struct IdeilRTex { RenderTexture2D rt; int target; };
#endif
#endif
