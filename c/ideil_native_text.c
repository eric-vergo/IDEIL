/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's text words (IdeilGui.Keys, IdeilGui.Compose): committed text as code points with bit 30,
 * after the erase message when it replaces text before the caret, and the hold that keeps the input method's
 * words after the word that says it took the key. A message goes in whole or not at all, in the order it
 * came: a commit (its erase message and its code points) is one message, so Lean never gets an erase without
 * its text or part of a text, and a commit longer than the queue (65536 words) is refused whole. While a key
 * is with the input method (ideil_native_hold), what it sends (marked text, committed text) waits here; the
 * hold has the queue's size, so nothing goes past it to the queue, and a message that does not fit what is
 * left of it is refused whole. At the release the taken word, when there is one, goes first, so it follows
 * its key word directly and Lean withdraws that key word, not a word the input method sent; then the held
 * words, all or none. When the key came back as a command, its key word (the last in the queue) moves after
 * the held words, so the text goes in before the command acts (a dead key's accent, then Return: the accent,
 * then the break). Main thread. C: plain memory. */
#ifdef __APPLE__
#include <stdlib.h>
#include <string.h>
#include "ideil_native.h"
enum { HN = 65536 };  /* the held words: as many as the queue holds (c/ideil_native_queue.c) */
static uint32_t g_h[HN]; static size_t g_nh; static int g_holding;
static uint32_t g_refused;  /* the commits refused */
uint32_t ideil_native_refused(void) { return g_refused; }  /* the commits refused (tests) */
/* n words to the queue, or to the hold while a key is with the input method: all (1) or none (0). */
int ideil_native_put(const uint32_t *w, size_t n) {
  if (!g_holding) return ideil_native_push(w, n);
  if (HN - g_nh < n) return 0;
  memcpy(g_h + g_nh, w, n * 4); g_nh += n; return 1;
}
void ideil_native_hold(void) { g_holding = 1; g_nh = 0; }  /* a key goes to the input method */
/* The input method is done with the key: `first` (when not 0), then the held words, to the queue; with
 * `late` (a command came back for the key), the key word queued last goes after the held words. */
void ideil_native_release(uint32_t first, int late) {
  uint32_t k = 0; g_holding = 0;
  late = late && g_nh && ideil_native_pop(&k);
  if (first) ideil_native_push(&first, 1);
  ideil_native_push(g_h, g_nh); g_nh = 0;
  if (late) ideil_native_push(&k, 1);
}
/* A code point that goes to Lean as text: not a control (below 32, 127-159) and not one of AppKit's
 * function keys (U+F700-U+F7FF only: the same block of another plane, 🟢 U+1F7E2 among them, is text). */
static int kept(uint32_t c) { return c >= 32 && !(c > 126 && c < 160) && (c < 0xf700 || c > 0xf7ff); }
/* How many of the n code points cp, committed with modifiers m, go to Lean: none with Command. */
size_t ideil_native_kept(const uint32_t *cp, size_t n, uint32_t m) {
  size_t c = 0;
  for (size_t i = 0; i < n && !(m & 8); i++) c += kept(cp[i]);
  return c;
}
/* Committed text that replaces the k code points before the caret, as one message: the erase message (bits
 * 31 and 29, and k) when k is not 0, then each code point that ideil_native_kept keeps, with bit 30 and the
 * modifier bits. Nothing when no code point is kept, so no erase either. 1 when it went in. */
int ideil_native_text(const uint32_t *cp, size_t n, unsigned k, uint32_t m, double ts) {
  ideil_native_note(ts, 0, m);
  size_t c = ideil_native_kept(cp, n, m), j = 0;
  uint32_t *w = c && c + (k != 0) <= HN ? malloc((c + 1) * 4) : NULL;
  if (!w) return 0;
  if (k) w[j++] = 0xa0000000u | (k < 0xffff ? k : 0xffff);
  for (size_t i = 0; i < n; i++) if (kept(cp[i])) w[j++] = cp[i] | 1u << 30 | ideil_native_keymods(m);
  int ok = ideil_native_put(w, j); free(w); return ok;
}
#endif
