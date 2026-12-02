/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's event queue: each event of the view packed into the words the GLFW hooks pack, so
 * IdeilGui.Keys and IdeilGui.Mouse decode both alike. Key words: the GLFW code from Lean's key map
 * (IdeilGui.NativeKeys.encode; bit 15: the key repeats) and the modifier bits 24-27; text: each code point
 * with bit 30, filtered as GLFW's char callback does. Mouse words: 3 per event, in c/ideil_gui_input.c's
 * order (edges, drags, wheels, moved); the pointer follows motion events only, as GLFW's cursor does.
 * Each event stamps its arrival (NSEvent.timestamp on the trace clock). Main thread. C: plain memory. */
#ifdef __APPLE__
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include "ideil_native.h"
enum { KN = 65536, EN = 256, WN = 128 };  /* the rings: key words, button edges, scroll events */
static uint32_t g_k[KN]; static unsigned g_kh = 0, g_kt = 0; static uint16_t g_map[128];
typedef struct { uint32_t hdr; double x, y; } Edge;
typedef struct { double x, y; } Scroll;
static Edge g_e[EN]; static unsigned g_ne = 0; static Scroll g_w[WN]; static unsigned g_nw = 0;
static double g_px, g_py, g_lx, g_ly; static uint32_t g_down, g_m;  /* pointer, at last drain, buttons, mods */
static uint64_t g_first; static unsigned g_n, g_nwh;  /* the first arrival, the events, the scroll events */
/* The key map from Lean: n bytes, 2 per macOS key code, low byte first (IdeilGui.NativeKeys.encode). */
void ideil_native_set_map(const uint8_t *b, size_t n) {
  for (size_t i = 0; i < 128; i++) g_map[i] = 2 * i + 1 < n ? (uint16_t)(b[2 * i] | b[2 * i + 1] << 8) : 0;
}
/* An event arrived (`wheel`: a scroll event): the first since the last drain is stamped; `mods` is the
 * modifier state from now on (the drags', wheels' and motion's bits, as GLFW's IsKeyDown at the drain). */
void ideil_native_note(double ts, int wheel, uint32_t mods) {
  g_m = mods;
  uint64_t now = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW), up = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
  if (!g_n) g_first = ts > 0 ? (uint64_t)(ts * 1e9) + (now - up) : now;  /* uptime -> the trace clock */
  g_n++; if (wheel) g_nwh++;
}
/* The key words' modifier bits: 24 Control or Command, 25 Shift, 26 Option, 27 Command. */
static uint32_t keymods(uint32_t m) {
  return (m & 10 ? 1u << 24 : 0) | (m & 1 ? 1u << 25 : 0) | (m & 4 ? 1u << 26 : 0) | (m & 8 ? 1u << 27 : 0);
}
static void kpush(uint32_t v) { if (g_kt - g_kh < KN) g_k[g_kt++ % KN] = v; }  /* one word into the ring */
/* A key press (a modifier's too) or repeat: its GLFW code from the map; a repeat only for a key marked so. */
void ideil_native_key(unsigned mac, int repeat, uint32_t m, double ts) {
  ideil_native_note(ts, 0, m);
  uint16_t e = mac < 128 ? g_map[mac] : 0;
  if ((e & 0x7fff) && (!repeat || (e & 0x8000))) kpush((e & 0x7fffu) | keymods(m));
}
/* Committed text: each code point, but none with Command, controls, or AppKit's function-key range. */
void ideil_native_text(const uint32_t *cp, size_t n, uint32_t m, double ts) {
  ideil_native_note(ts, 0, m);
  for (size_t i = 0; i < n && !(m & 8); i++)
    if (cp[i] >= 32 && !(cp[i] > 126 && cp[i] < 160) && (cp[i] & 0xff00) != 0xf700) kpush(cp[i] | 1u << 30 | keymods(m));
}
static uint32_t mousemods(uint32_t m) { return (m & 1 ? 32u : 0) | (m & 10 ? 64u : 0) | (m & 4 ? 128u : 0); }  /* the mouse words' bits 5-7 */
/* A press or release of button b (0 left, 1 right, 2 middle; others ignored) at its event's point. */
void ideil_native_button(int b, int down, double x, double y, uint32_t m, double ts) {
  ideil_native_note(ts, 0, m);
  if (b < 0 || b > 2) return;
  if (g_ne < EN) g_e[g_ne++] = (Edge){(down ? 0u : 1u) | (uint32_t)b << 3 | mousemods(m), x, y};
  g_down = down ? g_down | 1u << b : g_down & ~(1u << b);
}
void ideil_native_motion(double x, double y, uint32_t m, double ts) { ideil_native_note(ts, 0, m); g_px = x; g_py = y; }  /* the pointer moved here */
/* A scroll event's offsets as GLFW gives them (lines, or 0.1 x points for precise deltas); a full queue adds
 * to its last entry. `phase` goes only to the trace's `fwh` line (IDEIL_GUI_TRACE=1). */
void ideil_native_scroll(double dx, double dy, uint32_t m, int phase, double ts) {
  ideil_native_note(ts, 1, m);
  if (g_nw < WN) g_w[g_nw++] = (Scroll){dx, dy}; else { g_w[WN - 1].x += dx; g_w[WN - 1].y += dy; }
  const char *t = getenv("IDEIL_GUI_TRACE");
  if (t && t[0] == '1' && !t[1]) fprintf(stderr, "fwh v=1 t=%llu dx=%.4f dy=%.4f ph=%d\n",
    (unsigned long long)clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW), dx, dy, phase);
}
/* Append the queued key and text words to `a`, in arrival order. */
lean_object *ideil_native_drain_keys(lean_object *a) {
  while (g_kh != g_kt) a = lean_array_push(a, lean_box_uint32(g_k[g_kh++ % KN]));
  return a;
}
static lean_object *push3(lean_object *a, uint32_t h, uint32_t x, uint32_t y) {  /* one event's 3 words */
  return lean_array_push(lean_array_push(lean_array_push(a, lean_box_uint32(h)), lean_box_uint32(x)), lean_box_uint32(y)); }
static uint32_t px(double v, double k) { return v > 0 ? (uint32_t)(v * k) : 0; }  /* points -> canvas pixels */
static uint32_t hund(double v) {  /* c/ideil_gui_mbtn.c's hund (IdeilGui.Mouse.wheelHund); 0 for NaN */
  double a = v < 0 ? -v : v; return v != v ? 0 : a > 655.35 ? 65535u : (uint32_t)(a * 100 + 0.5); }
/* Append the mouse words since the last drain (IdeilGui.Mouse), points scaled by `k` to canvas pixels. */
lean_object *ideil_native_drain_mouse(lean_object *a, double k) {
  uint32_t seen = 0, m = mousemods(g_m), x = px(g_px, k), y = px(g_py, k);
  int moved = g_px != g_lx || g_py != g_ly;
  for (unsigned i = 0; i < g_ne; i++) { a = push3(a, g_e[i].hdr, px(g_e[i].x, k), px(g_e[i].y, k)); seen |= 1u << ((g_e[i].hdr >> 3) & 3); }
  for (uint32_t b = 0; b < 3; b++) if (!(seen >> b & 1) && (g_down >> b & 1) && moved) a = push3(a, 2 | b << 3 | m, x, y);
  for (unsigned i = 0; i < g_nw; i++) {  /* the vertical word first; bit 25 on the second of a pair */
    double wv = g_w[i].y, wh = g_w[i].x; uint32_t ay = hund(wv) << 8, ax = hund(wh) << 8, pair = ay && ax ? 1u << 25 : 0;
    if (ay) a = push3(a, (wv > 0 ? 3 : 4) | 3u << 3 | m | ay, x, y);
    if (ax) a = push3(a, (wh > 0 ? 6 : 7) | 3u << 3 | m | ax | pair, x, y);
  }
  if (moved) a = push3(a, 5 | 3u << 3 | m, x, y);
  g_ne = g_nw = 0; g_lx = g_px; g_ly = g_py;
  return a;
}
/* Append the arrival stamps of the events since the last call: the first's time (0: none), the count, the
 * scroll events' count; then reset. */
lean_object *ideil_native_drain_stamps(lean_object *a) {
  a = lean_array_push(lean_array_push(a, lean_box_uint64(g_n ? g_first : 0)), lean_box_uint64(g_n));
  a = lean_array_push(a, lean_box_uint64(g_nwh)); g_n = g_nwh = 0; return a;
}
#endif
