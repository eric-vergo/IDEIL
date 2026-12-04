/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's text words (IdeilGui.Keys, IdeilGui.Compose): committed text as code points with bit 30,
 * the erase message, and the hold that keeps the input method's words after the word that says it took the
 * key. While a key is with the input method (ideil_native_hold), what it sends (marked text, committed text,
 * erase messages) waits here; at the release the taken word, when there is one, goes first, so it follows its
 * key word directly and Lean withdraws that key word, not a word the input method sent. When the key came
 * back as a command, its key word (the last in the queue) moves after the held words, so the text goes in
 * before the command acts (a dead key's accent, then Return: the accent, then the break). Held words that do
 * not fit (more than HN) go to the queue at once, and the key word then stays where it is. Main thread.
 * C: plain memory. */
#ifdef __APPLE__
#include <string.h>
#include "ideil_native.h"
enum { HN = 16384 };  /* the held words */
static uint32_t g_h[HN]; static size_t g_nh; static int g_holding, g_spilled;
/* n words to the queue, or to the hold while a key is with the input method: all (1) or none (0). */
int ideil_native_put(const uint32_t *w, size_t n) {
  if (!g_holding || HN - g_nh < n) { g_spilled |= g_holding; return ideil_native_push(w, n); }
  memcpy(g_h + g_nh, w, n * 4); g_nh += n; return 1;
}
void ideil_native_hold(void) { g_holding = 1; g_nh = 0; g_spilled = 0; }  /* a key goes to the input method */
/* The input method is done with the key: `first` (when not 0), then the held words, to the queue; with
 * `late` (a command came back for the key), the key word queued last goes after the held words. */
void ideil_native_release(uint32_t first, int late) {
  uint32_t k = 0; g_holding = 0;
  late = late && g_nh && !g_spilled && ideil_native_pop(&k);
  if (first) ideil_native_push(&first, 1);
  ideil_native_push(g_h, g_nh); g_nh = 0;
  if (late) ideil_native_push(&k, 1);
}
/* The committed text that follows replaces the k code points before the caret: bits 31 and 29, and k. */
void ideil_native_erase(unsigned k) {
  uint32_t w = 0xa0000000u | (k < 0xffff ? k : 0xffff);
  if (k) ideil_native_put(&w, 1);
}
/* Committed text: each code point, but none with Command, controls, or AppKit's function keys U+F700-U+F7FF. */
void ideil_native_text(const uint32_t *cp, size_t n, uint32_t m, double ts) {
  ideil_native_note(ts, 0, m);
  for (size_t i = 0; i < n && !(m & 8); i++)
    if (cp[i] >= 32 && !(cp[i] > 126 && cp[i] < 160) && (cp[i] < 0xf700 || cp[i] > 0xf7ff)) {
      uint32_t w = cp[i] | 1u << 30 | ideil_native_keymods(m); ideil_native_put(&w, 1); }
}
#endif
