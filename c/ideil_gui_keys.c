/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Keyboard hooks on GLFW (reachable because ideil-gui links raylib statically): raylib's char queue holds
 * 16 code points a frame, so a GLFW char callback keeps every one of a longer burst in a 64 Ki ring; F12 is
 * kept from raylib, whose built-in capture would write screenshotNNN.png; every key press is queued too.
 * Callbacks run inside glfwPollEvents on the main thread; the drain in ideil_gui_poll's MAIN. C: GLFW
 * callbacks are C function pointers. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <raylib.h>
typedef struct GLFWwindow GLFWwindow;
typedef void (*CharFn)(GLFWwindow *, unsigned int);
typedef void (*KeyFn)(GLFWwindow *, int, int, int, int);
GLFWwindow *glfwGetCurrentContext(void);
CharFn glfwSetCharCallback(GLFWwindow *, CharFn);
KeyFn glfwSetKeyCallback(GLFWwindow *, KeyFn);
#define QN 65536
static uint32_t g_q[QN]; static unsigned g_head = 0, g_tail = 0;
static KeyFn g_raylib_key = 0;
static void push(uint32_t v) {  /* one packed char or key into the ring */
  if (g_tail - g_head < QN) g_q[g_tail++ % QN] = v;  /* 64 Ki per frame: never in practice */
}
static void on_char(GLFWwindow *w, unsigned int cp) { (void)w; push(cp | 1u << 30); }  /* a typed character, flagged with bit 30 */
/* GLFW: key 301 = F12 (= raylib KEY_F12); action 1 press, 2 repeat; mods bit 0 shift,
 * 1 ctrl, 2 alt, 3 super. Packed as IdeilGui.Keys (bit 24 ctrl/cmd, 25 shift, 26 alt). */
/* Every key press goes into the same ring as the characters, in arrival order (raylib reads its own key
 * queue before the characters, so an Enter could overtake a character typed before it). repeats: the keys
 * that auto-repeat in the editor. on_key: queue the press, then raylib's callback (but never for F12). */
static int repeats(int k) {
  return k == KEY_BACKSPACE || k == KEY_DELETE || (k >= KEY_RIGHT && k <= KEY_UP) || k == KEY_PAGE_UP ||
    k == KEY_PAGE_DOWN || k == KEY_ENTER || k == KEY_TAB; }
static void on_key(GLFWwindow *w, int key, int sc, int action, int mods) {
  if (key > 0 && (action == 1 || (action == 2 && repeats(key))))
    push((uint32_t)key | (mods & 10 ? 1u << 24 : 0) | (mods & 1 ? 1u << 25 : 0) | (mods & 4 ? 1u << 26 : 0) |
      (mods & 8 ? 1u << 27 : 0));
  if (key != KEY_F12 && g_raylib_key) g_raylib_key(w, key, sc, action, mods);  /* F12: never raylib's */
}
/* After InitWindow (main thread): these hooks, the mouse's, injection, live resize; 1 when in place. */
int ideil_gui_hook_keys(void) {
  GLFWwindow *w = glfwGetCurrentContext();
  if (!w) return 0;
  glfwSetCharCallback(w, on_char);
  g_raylib_key = glfwSetKeyCallback(w, on_key);
  ideil_gui_hook_mouse();  /* c/ideil_gui_mbtn.c */
  ideil_gui_inject_start();  /* IDEIL_GUI_INJECT test input (c/ideil_gui_inject.m) */
  ideil_gui_live_hook();  /* live resize (c/ideil_gui_live.m) */
  return 1;
}
/* Append the queued chars (bit 30, ORed with the current `mods`) and key presses to `a`, in order. */
lean_object *ideil_gui_drain_keys(lean_object *a, uint32_t mods) {
  while (g_head != g_tail) {
    uint32_t v = g_q[g_head++ % QN];
    a = lean_array_push(a, lean_box_uint32(v & 1u << 30 ? v | mods : v));
  }
  return a;
}
void ideil_gui_stamp_input(int wheel); void ideil_gui_trace_clock(void); int ideil_gui_trace_on(void);
static CharFn g_tchar; static KeyFn g_tkey;
/* t_char, t_key: the stamp, then the callbacks they were chained in front of (this file's). */
static void t_char(GLFWwindow *w, unsigned int cp) { ideil_gui_stamp_input(0); if (g_tchar) g_tchar(w, cp); }
static void t_key(GLFWwindow *w, int k, int sc, int a, int m) { ideil_gui_stamp_input(0); if (g_tkey) g_tkey(w, k, sc, a, m); }
/* After the hooks above (main thread, tracing only): the stamps chained in front, the trace clock's line. */
void ideil_gui_trace_hook(void) {
  GLFWwindow *w = glfwGetCurrentContext();
  if (!w || !ideil_gui_trace_on()) return;
  g_tchar = glfwSetCharCallback(w, t_char); g_tkey = glfwSetKeyCallback(w, t_key);
  ideil_gui_trace_clock();
}
#endif
