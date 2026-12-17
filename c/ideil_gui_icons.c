/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * Icons from the bundled Codicons font (vendor/codicons, CC BY 4.0; Lean finds the file:
 * `IdeilGui.Native.codiconPath`): the file named to CoreText as font id 2 (c/ideil_gui_ct.m). Lean rasterises
 * and draws the icons as glyphs of its atlas (IdeilGui.LowerText.iconPrims). Main thread only. C: CoreText
 * is called through c/ideil_gui_ct.m. */
#ifdef __APPLE__
#include <stdio.h>
#include <unistd.h>
#include "ideil_gui.h"
void ideil_ct_set_font(int fid, const char *path);  /* c/ideil_gui_ct.m */
static char g_path[1024] = "";
static int g_ok = 0;
/* The font file; 1 when it exists (an empty path or a missing file: no icons, Lean draws text). */
LEAN_EXPORT lean_obj_res ideil_gui_icons_load(b_lean_obj_arg path) {
  const char *p = lean_string_cstr(path);
  MAIN(snprintf(g_path, sizeof g_path, "%s", p); g_ok = g_path[0] && access(g_path, F_OK) == 0; ideil_ct_set_font(2, g_path););
  return lean_io_result_mk_ok(lean_box(g_ok));
}
#endif
