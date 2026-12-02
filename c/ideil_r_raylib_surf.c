/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The window's framebuffer read back into an IOSurface (`ideil_r_readback_surface` of c/ideil_r.h), for
 * the live layer (c/ideil_gui_livelayer.m): through raylib's GL context, a rectangle texture bound to the
 * surface is a framebuffer's colour; the window's framebuffer is blitted into it with its rows flipped, the
 * alpha set to 1 (blending leaves it below 1 at anti-aliased edges, which the window server would composite
 * as premultiplied over what lies below the layer: text drawn bolder; the GL surface is opaque), and the GPU
 * waited for, so the surface is complete before the window server can show it. The texture and the
 * framebuffer are deleted after; the surface keeps the pixels. Main thread, raylib's context current. C:
 * GL and CGL are C APIs. */
#ifdef __APPLE__
#define GL_SILENCE_DEPRECATION
#include "ideil_r.h"
#include <IOSurface/IOSurfaceRef.h>
#include <OpenGL/gl3.h>
#include <OpenGL/OpenGL.h>
#include <OpenGL/CGLIOSurface.h>
int ideil_r_readback_surface(void *surface, int w, int h) {  /* see above; 0 on a failure */
  GLuint tex = 0, fbo = 0;
  glGenTextures(1, &tex); glBindTexture(GL_TEXTURE_RECTANGLE, tex);
  int ok = CGLTexImageIOSurface2D(CGLGetCurrentContext(), GL_TEXTURE_RECTANGLE, GL_RGBA, w, h, GL_BGRA,
    GL_UNSIGNED_INT_8_8_8_8_REV, (IOSurfaceRef)surface, 0) == kCGLNoError;
  glGenFramebuffers(1, &fbo); glBindFramebuffer(GL_FRAMEBUFFER, fbo);
  glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_RECTANGLE, tex, 0);
  ok = ok && glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE;
  glBindTexture(GL_TEXTURE_RECTANGLE, 0); glBindFramebuffer(GL_FRAMEBUFFER, 0);
  if (ok) {
    glBindFramebuffer(GL_READ_FRAMEBUFFER, 0); glBindFramebuffer(GL_DRAW_FRAMEBUFFER, fbo);
    glBlitFramebuffer(0, 0, w, h, 0, h, w, 0, GL_COLOR_BUFFER_BIT, GL_NEAREST);
    GLfloat cc[4]; glGetFloatv(GL_COLOR_CLEAR_VALUE, cc); glColorMask(GL_FALSE, GL_FALSE, GL_FALSE, GL_TRUE);
    glClearColor(0, 0, 0, 1); glClear(GL_COLOR_BUFFER_BIT);
    glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE); glClearColor(cc[0], cc[1], cc[2], cc[3]);
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    glFinish();
  }
  glDeleteFramebuffers(1, &fbo); glDeleteTextures(1, &tex);
  return ok;
}
#endif
