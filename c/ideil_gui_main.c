/* IDEIL GUI main-thread trampoline (WP-14), linked only into ideil-gui. See docs/PURITY.md.
 * Cocoa (and so raylib/GLFW) must run on the process main thread, but the Lean 4.35 runtime's
 * lean_run_main always runs the Lean `main` on a fresh big-stack thread. ideil-gui is linked
 * with `-e _ideil_gui_entry`: the entry point starts the normal C `main` (Lean's) on a second
 * thread and keeps the main thread serving jobs; c/ideil_gui.c sends every raylib call here
 * with ideil_gui_on_main. (dispatch_main() is no good: it exits the main thread.)
 * Also: font loading with fallbacks (called on the main thread from c/ideil_gui.c). */
#ifdef __APPLE__
#include <pthread.h>
#include <stdlib.h>
#include <raylib.h>
/* Fonts: the monospace primary, then fallbacks for the glyphs it lacks (∧ ⊢ ∀ ℕ ⟨⟩ ✓ ...). */
static Font g_fonts[3]; static int g_nfonts = 0;
/* ASCII, Latin-1, Greek, punctuation, sub/superscripts, letterlike, arrows, math, boxes,
 * geometric shapes, dingbats, ⟨⟩, double-struck */
static const int RANGES[][2] = {{0x20, 0x7e}, {0xa0, 0xff}, {0x370, 0x3ff}, {0x2000, 0x206f},
  {0x2070, 0x209f}, {0x2100, 0x214f}, {0x2190, 0x21ff}, {0x2200, 0x22ff}, {0x2500, 0x25ff},
  {0x2700, 0x27bf}, {0x27e8, 0x27ef}, {0x1d538, 0x1d56b}};
void ideil_gui_load_font(const char *path, int size) {
  int n = 0, k = 0; size_t nr = sizeof RANGES / sizeof RANGES[0];
  for (size_t i = 0; i < nr; i++) n += RANGES[i][1] - RANGES[i][0] + 1;
  int *cps = malloc(sizeof(int) * n);
  for (size_t i = 0; i < nr; i++) for (int c = RANGES[i][0]; c <= RANGES[i][1]; c++) cps[k++] = c;
  const char *paths[] = {path, "/System/Library/Fonts/SFNSMono.ttf",
    "/System/Library/Fonts/Apple Symbols.ttf", "/Library/Fonts/Arial Unicode.ttf"};
  for (int i = 0; i < 4 && g_nfonts < 3; i++) {
    if (paths[i][0] == 0 || !FileExists(paths[i])) continue;
    if (i == 1 && g_nfonts == 1) continue;  /* a user font replaces SF Mono */
    Font f = LoadFontEx(paths[i], size * 2, cps, n);  /* 2x atlas, drawn at size: sharper */
    if (f.glyphCount == 0 || f.texture.id == 0) continue;
    SetTextureFilter(f.texture, TEXTURE_FILTER_BILINEAR); g_fonts[g_nfonts++] = f;
  }
  free(cps);
  if (g_nfonts == 0) g_fonts[g_nfonts++] = GetFontDefault();
}
/* The first font with a real glyph for `cp` (raylib maps missing glyphs to '?'). */
Font *ideil_gui_font_for(int cp) {
  for (int i = 0; i < g_nfonts; i++)
    if (g_fonts[i].glyphs[GetGlyphIndex(g_fonts[i], cp)].value == cp) return &g_fonts[i];
  return &g_fonts[0];
}
void ideil_gui_unload_fonts(void) {
  for (int i = 0; i < g_nfonts; i++) if (g_fonts[i].texture.id != GetFontDefault().texture.id) UnloadFont(g_fonts[i]);
}
extern int main(int argc, char **argv);
static int g_argc; static char **g_argv;
static pthread_mutex_t g_mu = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t g_cv = PTHREAD_COND_INITIALIZER;
static void (^g_job)(void) = NULL;
static unsigned long g_done = 0;
static void *run_lean_main(void *unused) { (void)unused; exit(main(g_argc, g_argv)); }
/* Run `b` on the main thread and wait for it. Callers are serialised. */
void ideil_gui_on_main(void (^b)(void)) {
  if (pthread_main_np()) { b(); return; }
  pthread_mutex_lock(&g_mu);
  while (g_job != NULL) pthread_cond_wait(&g_cv, &g_mu);
  g_job = b; unsigned long ticket = g_done;
  pthread_cond_broadcast(&g_cv);
  while (g_done == ticket) pthread_cond_wait(&g_cv, &g_mu);
  pthread_mutex_unlock(&g_mu);
}
int ideil_gui_entry(int argc, char **argv) {
  g_argc = argc; g_argv = argv;
  pthread_attr_t at; pthread_t t;
  pthread_attr_init(&at);
  pthread_attr_setstacksize(&at, 64u << 20);
  if (pthread_create(&t, &at, run_lean_main, NULL) != 0) return main(argc, argv);
  pthread_mutex_lock(&g_mu);
  for (;;) {  /* never returns: the Lean thread calls exit */
    while (g_job == NULL) pthread_cond_wait(&g_cv, &g_mu);
    void (^job)(void) = g_job;
    pthread_mutex_unlock(&g_mu);
    job();
    pthread_mutex_lock(&g_mu);
    g_job = NULL; g_done++;
    pthread_cond_broadcast(&g_cv);
  }
}
#endif
