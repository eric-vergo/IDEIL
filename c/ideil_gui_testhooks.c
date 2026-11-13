/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * A test hook of the C side, linked into the test build only (lakefile.lean's ideil_gui_hooks_a; the
 * product links c/ideil_gui_nohooks.c instead): whether a step script (IDEIL_GUI_SCRIPT) drives the run,
 * for c/ideil_gui_input.c, which then leaves the pointer to the script so that shots stay repeatable. The
 * Lean side reads the same variable through Ideil.Rt.TestHooks. C: c/ideil_gui_input.c asks it from C. */
#ifdef __APPLE__
#include <stdlib.h>
#include "ideil_gui.h"
/* 1 when IDEIL_GUI_SCRIPT is set (read once). */
int ideil_gui_scripted(void) {
  static int on = -1;
  if (on < 0) on = getenv("IDEIL_GUI_SCRIPT") != NULL;
  return on;
}
#endif
