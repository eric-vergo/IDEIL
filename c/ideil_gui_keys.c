/* IDEiL GUI keyboard hooks (F-A), linked only into ideil-gui. Under 100 lines; see docs/PURITY.md.
 * ideil-gui links raylib statically (lakefile) so GLFW's public API is reachable here:
 * - QA6-A04: raylib's char queue holds 16 code points per frame (MAX_CHAR_PRESSED_QUEUE) and drops
 *   the rest silently; our GLFW char callback keeps every code point in a 64 Ki ring instead.
 * - QA6-A08: raylib's built-in screen capture (SUPPORT_SCREEN_CAPTURE) writes screenshotNNN.png
 *   into the cwd on F12; our key callback keeps F12 away from raylib (so it never sees it). Other
 *   keys go to raylib's callback too (its key-down state), and every press is queued here.
 * Callbacks run inside glfwPollEvents (EndDrawing, main thread); the drain runs in
 * ideil_gui_poll's MAIN block, also on the main thread. */
#ifdef __APPLE__
#include "ideil_gui.h"
typedef struct GLFWwindow GLFWwindow;
typedef void (*CharFn)(GLFWwindow *, unsigned int);
typedef void (*KeyFn)(GLFWwindow *, int, int, int, int);
GLFWwindow *glfwGetCurrentContext(void);
CharFn glfwSetCharCallback(GLFWwindow *, CharFn);
KeyFn glfwSetKeyCallback(GLFWwindow *, KeyFn);
#define QN 65536
static uint32_t g_q[QN]; static unsigned g_head = 0, g_tail = 0;
static KeyFn g_raylib_key = 0;
static void push(uint32_t v) {
  if (g_tail - g_head < QN) g_q[g_tail++ % QN] = v;  /* 64 Ki per frame: never in practice */
}
static void on_char(GLFWwindow *w, unsigned int cp) { (void)w; push(cp | 1u << 30); }
/* GLFW: key 301 = F12 (= raylib KEY_F12); action 1 press, 2 repeat; mods bit 0 shift,
 * 1 ctrl, 2 alt, 3 super. Packed as IdeilGui.Keys (bit 24 ctrl/cmd, 25 shift, 26 alt). */
/* QA9-103: every key press goes into the same ring as the characters, in arrival order (raylib's
 * own key queue is read before the characters, so an Enter landing in the frame of a character
 * typed before it overtook it: `))` + Enter gave `)` / Enter / `)`). Repeats only for the keys
 * that repeat in the editor (as raylib's IsKeyPressedRepeat list before). */
static int repeats(int k) {
  return k == KEY_BACKSPACE || k == KEY_DELETE || (k >= KEY_RIGHT && k <= KEY_UP) || k == KEY_PAGE_UP ||
    k == KEY_PAGE_DOWN || k == KEY_ENTER || k == KEY_TAB; }
static void on_key(GLFWwindow *w, int key, int sc, int action, int mods) {
  if (key > 0 && (action == 1 || (action == 2 && repeats(key))))
    push((uint32_t)key | (mods & 10 ? 1u << 24 : 0) | (mods & 1 ? 1u << 25 : 0) | (mods & 4 ? 1u << 26 : 0) |
      (mods & 8 ? 1u << 27 : 0));
  if (key != KEY_F12 && g_raylib_key) g_raylib_key(w, key, sc, action, mods);  /* F12: never raylib's */
}
/* After InitWindow (main thread). Returns 1 when the hooks are in place. */
int ideil_gui_hook_keys(void) {
  GLFWwindow *w = glfwGetCurrentContext();
  if (!w) return 0;
  glfwSetCharCallback(w, on_char);
  g_raylib_key = glfwSetKeyCallback(w, on_key);
  ideil_gui_hook_mouse();  /* round 5 F-3 (QA8-302): c/ideil_gui_mbtn.c */
  ideil_gui_inject_start();  /* round 5 F-3: IDEIL_GUI_INJECT test input (c/ideil_gui_inject.m) */
  ideil_gui_live_hook();  /* round 6 A4: live resize (c/ideil_gui_live.m) */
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
#endif
