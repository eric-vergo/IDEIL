/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's event queue: each event of the view packed into the words IdeilGui.Keys and
 * IdeilGui.Mouse decode. Key words: the key number from Lean's key map (IdeilGui.NativeKeys.encode, GLFW's
 * numbering; bit 15: the key repeats) and the modifier bits 24-27; text (c/ideil_native_text.c) and the input
 * method's messages (bit 31, c/ideil_native_mark.m) go in whole. Mouse words: 3 per event, in the order
 * edges, drags, wheels, moved; the pointer follows motion events only.
 * Each event stamps its arrival (NSEvent.timestamp on the trace clock). Main thread. C: plain memory. */
#ifdef __APPLE__
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include "ideil_native.h"
enum { KN = 65536, EN = 256, WN = 128 };  /* the rings: key words, button edges, scroll events */
static uint32_t g_k[KN]; static unsigned g_kh = 0, g_kt = 0; static uint16_t g_map[128];
typedef struct { uint32_t hdr; double x, y; } Edge; typedef struct { double x, y; } Scroll;
static Edge g_e[EN]; static unsigned g_ne = 0; static Scroll g_w[WN]; static unsigned g_nw = 0;
static double g_px, g_py, g_lx, g_ly; static uint32_t g_down, g_m; static int g_moved;  /* pointer, at last drain, buttons, mods */
static uint64_t g_first; static unsigned g_n, g_nwh;  /* the first arrival, the events, the scroll events */
/* The key map from Lean: n bytes, 2 per macOS key code, low byte first (IdeilGui.NativeKeys.encode). */
void ideil_native_set_map(const uint8_t *b, size_t n) {
  for (size_t i = 0; i < 128; i++) g_map[i] = 2 * i + 1 < n ? (uint16_t)(b[2 * i] | b[2 * i + 1] << 8) : 0;
}
/* An event arrived (`wheel`: a scroll event): the first since the last drain is stamped; `mods` is the
 * modifier state from now on (the drags', wheels' and motion's bits at the drain). */
void ideil_native_note(double ts, int wheel, uint32_t mods) {
  g_m = mods;
  uint64_t now = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW), up = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
  if (!g_n) g_first = ts > 0 ? (uint64_t)(ts * 1e9) + (now - up) : now;  /* uptime -> the trace clock */
  g_n++; if (wheel) g_nwh++;
}
/* The key words' modifier bits: 24 Control or Command, 25 Shift, 26 Option, 27 Command. */
uint32_t ideil_native_keymods(uint32_t m) {
  return (m & 10 ? 1u << 24 : 0) | (m & 1 ? 1u << 25 : 0) | (m & 4 ? 1u << 26 : 0) | (m & 8 ? 1u << 27 : 0);
}
size_t ideil_native_room(void) { return KN - (g_kt - g_kh); }  /* the free words of the ring */
int ideil_native_push(const uint32_t *w, size_t n) {  /* n words into the ring, all (1) or none (0) */
  if (ideil_native_room() < n) return 0; for (size_t i = 0; i < n; i++) g_k[g_kt++ % KN] = w[i]; return 1; }
int ideil_native_pop(uint32_t *w) {  /* the newest word out of the ring into w (0: none) */
  if (g_kh == g_kt) return 0; *w = g_k[--g_kt % KN]; return 1; }
/* A key press (a modifier's too) or repeat: its key number from the map (a repeat only for a key marked
 * so); 1 if its word is in the queue (0: no word, or the queue had no room). The word leaves 4 words of
 * room after it, for its taken word and a composition's end (c/ideil_native_text.c). */
int ideil_native_key(unsigned mac, int repeat, uint32_t m, double ts) {
  ideil_native_note(ts, 0, m); uint32_t w = ideil_native_keyword(mac, m);
  return w && (!repeat || (g_map[mac] & 0x8000)) && ideil_native_room() > 4 && ideil_native_push(&w, 1);
}
uint32_t ideil_native_keyword(unsigned mac, uint32_t m) {  /* the key word of macOS key code mac (0: none) */
  uint16_t e = mac < 128 ? g_map[mac] & 0x7fff : 0; return e ? e | ideil_native_keymods(m) : 0; }
static uint32_t mousemods(uint32_t m) { return (m & 1 ? 32u : 0) | (m & 10 ? 64u : 0) | (m & 4 ? 128u : 0); }  /* the mouse words' bits 5-7 */
/* A press or release of button b (0 left, 1 right, 2 middle; others ignored) at its event's point. */
void ideil_native_button(int b, int down, double x, double y, uint32_t m, double ts) {
  ideil_native_note(ts, 0, m);
  if (b < 0 || b > 2) return;
  if (g_ne < EN) g_e[g_ne++] = (Edge){(down ? 0u : 1u) | (uint32_t)b << 3 | mousemods(m), x, y};
  g_down = down ? g_down | 1u << b : g_down & ~(1u << b);
}
void ideil_native_motion(double x, double y, uint32_t m, double ts) { ideil_native_note(ts, 0, m); g_px = x; g_py = y; }  /* the pointer moved here */
/* A scroll event's offsets (lines, or 0.1 x points for precise deltas); a full queue adds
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
static uint32_t px(double v, double k) { return v > 0 ? (uint32_t)(v * k) : 0; }  /* points -> canvas pixels */
lean_object *ideil_gui_push3(lean_object *a, uint32_t h, uint32_t x, uint32_t y);  /* c/ideil_gui_words.c */
lean_object *ideil_gui_wheel_words(lean_object *a, double dx, double dy, uint32_t m, uint32_t x, uint32_t y);
/* Append the mouse words since the last drain (IdeilGui.Mouse), points scaled by `k` to canvas pixels. */
lean_object *ideil_native_drain_mouse(lean_object *a, double k) {
  uint32_t seen = 0, m = mousemods(g_m), x = px(g_px, k), y = px(g_py, k);
  int moved = g_px != g_lx || g_py != g_ly;
  for (unsigned i = 0; i < g_ne; i++) { a = ideil_gui_push3(a, g_e[i].hdr, px(g_e[i].x, k), px(g_e[i].y, k)); seen |= 1u << ((g_e[i].hdr >> 3) & 3); }
  for (uint32_t b = 0; b < 3; b++) if (!(seen >> b & 1) && (g_down >> b & 1) && moved) a = ideil_gui_push3(a, 2 | b << 3 | m, x, y);
  for (unsigned i = 0; i < g_nw; i++) a = ideil_gui_wheel_words(a, g_w[i].x, g_w[i].y, m, x, y);
  if (moved) a = ideil_gui_push3(a, 5 | 3u << 3 | m, x, y);
  g_ne = g_nw = 0; g_lx = g_px; g_ly = g_py; g_moved = moved;
  return a;
}
void ideil_native_queue_reset(void) {  /* nothing queued, no button down, the pointer at the origin */
  g_kh = g_kt = g_ne = g_nw = g_n = g_nwh = 0; g_down = g_m = 0; g_px = g_py = g_lx = g_ly = 0; g_moved = 0; }
int ideil_native_moved(void) { return g_moved; }  /* whether the pointer moved before the last mouse drain */
/* The arrival stamps of the events since the last call: the first's time (0: none), the count, the scroll
 * events' count; then reset. */
void ideil_native_stamps_take(uint64_t *first, unsigned *n, unsigned *nw) {
  *first = g_n ? g_first : 0; *n = g_n; *nw = g_nwh; g_n = g_nwh = 0; }
lean_object *ideil_native_drain_stamps(lean_object *a) {  /* the same, appended to a Lean array */
  uint64_t f; unsigned n, nw; ideil_native_stamps_take(&f, &n, &nw);
  return lean_array_push(lean_array_push(lean_array_push(a, lean_box_uint64(f)), lean_box_uint64(n)), lean_box_uint64(nw));
}
#endif
