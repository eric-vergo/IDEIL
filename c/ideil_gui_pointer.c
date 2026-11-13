/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The pointer now and the window's frame changes, for the hover that follows a window moved or
 * resized under a still pointer (c/ideil_gui_input.c). Through GLFW, which asks AppKit itself: the
 * pointer's live location in content points from the top-left, the window's position and size in
 * points. Both builds link it. Main thread. C: GLFW's window and cursor functions are C. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <string.h>
typedef struct GLFWwindow GLFWwindow;
GLFWwindow *ideil_gui_glfw_window(void);  /* c/ideil_gui_mbtn.c: the hooked window, 0 before */
void glfwGetCursorPos(GLFWwindow *w, double *x, double *y);
void glfwGetWindowPos(GLFWwindow *w, int *x, int *y);
void glfwGetWindowSize(GLFWwindow *w, int *width, int *height);
/* Whether the window's position or size changed since the last call (never on the first). */
int ideil_gui_frame_changed(void) {
  static int last[4], seen = 0; int f[4]; GLFWwindow *w = ideil_gui_glfw_window();
  if (!w) return 0;
  glfwGetWindowPos(w, &f[0], &f[1]); glfwGetWindowSize(w, &f[2], &f[3]);
  int ch = seen && memcmp(f, last, sizeof f) != 0;
  memcpy(last, f, sizeof f); seen = 1; return ch;
}
/* The pointer in content points from the top-left; 1 when it is inside the content. */
int ideil_gui_pointer_now(double *x, double *y) {
  GLFWwindow *w = ideil_gui_glfw_window(); int ww = 0, wh = 0;
  if (!w) return 0;
  glfwGetCursorPos(w, x, y); glfwGetWindowSize(w, &ww, &wh);
  return *x >= 0 && *y >= 0 && *x < ww && *y < wh;
}
#endif
