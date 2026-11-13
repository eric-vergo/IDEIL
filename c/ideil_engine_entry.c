/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The engine library's entry, `ideil_engine_main`, linked into libideil_engine.dylib only (the
 * shared-runtime worker; c/ideil_engine_rt.c calls it). Lean compiles the root module's `main` with hidden
 * visibility, which a library does not export, so the launcher cannot look it up; this exported function
 * calls it. C: an exported symbol of the library, which Lean code cannot declare. */
#include <lean/lean.h>

int main(int argc, char **argv);

/* The engine's `main` (EngineMain.lean) with the launcher's arguments (LEAN_EXPORT: default
 * visibility). */
LEAN_EXPORT int ideil_engine_main(int argc, char **argv) {
  return main(argc, argv);
}
