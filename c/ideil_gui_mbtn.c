/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Mouse hooks on GLFW: raylib keeps one state per button per frame, so a press and its release inside one
 * frame (a trackpad tap, an 8 ms click) leave no edge, and it keeps only a frame's last scroll event. Here
 * the button callback queues every edge in order with its event's point and modifiers and the scroll
 * callback every scroll event with its own offsets (a full queue adds to its last entry: nothing is
 * dropped); raylib's callbacks still run. Callbacks run inside glfwPollEvents on the main
 * thread; ideil_gui_mouse (c/ideil_gui_input.c) drains them there. Under IDEIL_GUI_TRACE=1 every callback is
 * stamped and each scroll event logged (c/ideil_gui_trace.c). C: GLFW callbacks are C function pointers. */
#ifdef __APPLE__
#include "ideil_gui.h"
typedef struct GLFWwindow GLFWwindow;
typedef void (*BtnFn)(GLFWwindow *, int, int, int);
typedef void (*ScrollFn)(GLFWwindow *, double, double);
GLFWwindow *glfwGetCurrentContext(void);
BtnFn glfwSetMouseButtonCallback(GLFWwindow *, BtnFn);
ScrollFn glfwSetScrollCallback(GLFWwindow *, ScrollFn);
void glfwGetCursorPos(GLFWwindow *, double *, double *);
int ideil_gui_event_point(double *x, double *y);  /* c/ideil_gui_inject.m */
void ideil_gui_stamp_input(int wheel); void ideil_gui_trace_wheel(double dx, double dy);  /* c/ideil_gui_trace.c */
void ideil_gui_trace_hook(void);
#define EN 256
typedef struct { uint32_t hdr; float x, y; } Edge;
static Edge g_e[EN]; static unsigned g_n = 0;
#define WN 128
typedef struct { double x, y; } Scroll;
static Scroll g_sq[WN]; static unsigned g_nw = 0;
static GLFWwindow *g_win = 0;
static BtnFn g_rl_btn = 0; static ScrollFn g_rl_scroll = 0;
static int g_hooked = 0;
/* GLFW mods: bit 0 shift, 1 ctrl, 2 alt, 3 super -> IdeilGui.Mouse's bits 5-7. */
static uint32_t mods_of(int mods) {
  return (mods & 1 ? 32u : 0) | (mods & 10 ? 64u : 0) | (mods & 4 ? 128u : 0);
}
static void on_btn(GLFWwindow *w, int b, int action, int mods) {  /* queue a press / release, then raylib's */
  ideil_gui_stamp_input(0);  /* the trace's arrival time (IDEIL_GUI_TRACE=1) */
  if (b >= 0 && b < 3 && (action == 0 || action == 1) && g_n < EN) {
    /* the point of the event being dispatched, not GLFW's cursor: that follows motion events
     * only, and a press at a new point with no motion before it (a tap) brings none */
    double x = 0, y = 0;
    if (!ideil_gui_event_point(&x, &y)) glfwGetCursorPos(w, &x, &y);
    g_e[g_n++] = (Edge){(action == 1 ? 0u : 1u) | (uint32_t)b << 3 | mods_of(mods), (float)x, (float)y};
  }
  if (g_rl_btn) g_rl_btn(w, b, action, mods);
}
static void on_scroll(GLFWwindow *w, double dx, double dy) {  /* queue the event, then raylib's */
  if (g_nw < WN) g_sq[g_nw++] = (Scroll){dx, dy};
  else { g_sq[WN - 1].x += dx; g_sq[WN - 1].y += dy; }
  ideil_gui_trace_wheel(dx, dy);  /* stamped and logged when tracing */
  if (g_rl_scroll) g_rl_scroll(w, dx, dy);
}
/* After InitWindow (main thread), from ideil_gui_hook_keys. Returns 1 when hooked. */
int ideil_gui_hook_mouse(void) {
  GLFWwindow *w = glfwGetCurrentContext();
  if (!w) return 0;
  g_rl_btn = glfwSetMouseButtonCallback(w, on_btn);
  g_rl_scroll = glfwSetScrollCallback(w, on_scroll);
  ideil_gui_trace_hook();  /* the key and char callbacks stamped too (IDEIL_GUI_TRACE=1) */
  g_win = w; g_hooked = 1; ideil_gui_wheel_inject_start();  /* IDEIL_GUI_INJECT's wheel lines */
  return 1;
}
GLFWwindow *ideil_gui_glfw_window(void) { return g_win; }  /* the hooked window (0 before the hook) */
int ideil_gui_mouse_hooked(void) { return g_hooked; }  /* 1 once the hooks are installed */
/* Append the frame's button edges (3 words each, IdeilGui.Mouse) to `a`, positions scaled by `k`
 * (window points -> canvas pixels); `seen` gets bit b set for each button with an edge. */
lean_object *ideil_gui_drain_edges(lean_object *a, float k, uint32_t *seen) {
  for (unsigned i = 0; i < g_n; i++) {
    Edge e = g_e[i];
    a = lean_array_push(a, lean_box_uint32(e.hdr));
    a = lean_array_push(a, lean_box_uint32(e.x > 0 ? (uint32_t)(e.x * k) : 0));
    a = lean_array_push(a, lean_box_uint32(e.y > 0 ? (uint32_t)(e.y * k) : 0));
    *seen |= 1u << ((e.hdr >> 3) & 3);
  }
  g_n = 0;
  return a;
}
/* Append each queued scroll event (and reset): its words from c/ideil_gui_words.c. */
lean_object *ideil_gui_drain_wheel(lean_object *a, uint32_t m, uint32_t x, uint32_t y) {
  for (unsigned i = 0; i < g_nw; i++) a = ideil_gui_wheel_words(a, g_sq[i].x, g_sq[i].y, m, x, y);
  g_nw = 0;
  return a;
}
void _glfwInputScroll(GLFWwindow *w, double x, double y);  /* GLFW (raylib's static copy) */
void _glfwInputCursorPos(GLFWwindow *w, double x, double y);
/* The wheel injection's delivery (c/ideil_gui_wheelinj.c, test build, main thread): GLFW's pointer to content
 * point (x, y); one scroll event through _glfwInputScroll, where -[GLFWContentView scrollWheel:] ends. */
void ideil_gui_wheel_at(double x, double y) { if (g_win) _glfwInputCursorPos(g_win, x, y); }
void ideil_gui_wheel_one(double dx, double dy) { if (g_win) _glfwInputScroll(g_win, dx, dy); }  /* one scroll event, see above */
#endif
