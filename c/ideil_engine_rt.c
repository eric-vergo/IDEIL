/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The shared-runtime engine worker's launcher, `ideil-engine-rt <lib dir> <engine library> <arguments...>`.
 * It loads the Lean toolchain's shared runtime from <lib dir> by absolute path (the libraries the
 * supervisor has checked against the hashes of IDEiL's build, Ideil.Engine.SharedRuntime), then IDEiL's
 * engine library, whose references to them are `@rpath` install names that bind to the copies already
 * loaded, and runs the engine's entry with argv[0] and the arguments. Lake's plugins, which the engine
 * loads later, bind to the same copies the same way. Nothing is looked up through a search path: the
 * launcher has no rpath, so no user's path is built into it, and it refuses to run when any DYLD_*
 * variable is set (dyld would look a library loaded by path up in DYLD_LIBRARY_PATH first); IDEiL starts
 * it without them (Ideil.Engine.SharedRuntime.loaderEnv).
 * Exit status: the engine's; 70 when a DYLD_* variable is set, or a library cannot be loaded or has no
 * entry (the reason on stderr, before any engine output); 64 on a bad command line.
 * C, not Lean: it runs before any Lean runtime exists in the process, linked against the system's libraries
 * only. */
#include <dlfcn.h>
#include <limits.h>
#include <stdio.h>
#include <string.h>
extern char **environ;

/* The toolchain's libraries, each after the ones it links. */
static const char *const libs[] = {"libleanshared.dylib", "libleanshared_1.dylib", "libleanshared_2.dylib",
                                   "libInit_shared.dylib", "libLake_shared.dylib"};

/* The handle of `path` loaded with every symbol global (Lean's interpreter and plugins look symbols up in
 * the whole process), or NULL after printing dyld's reason. */
static void *load(const char *path) {
  void *h = dlopen(path, RTLD_NOW | RTLD_GLOBAL);
  if (!h) fprintf(stderr, "ideil-engine-rt: cannot load %s\n", dlerror());
  return h;
}

/* Refuses any DYLD_* variable, loads the libraries, then the engine, and runs `ideil_engine_main` with the
 * arguments after the two paths (argv[0] kept). */
int main(int argc, char **argv) {
  if (argc < 3) {
    fprintf(stderr, "usage: ideil-engine-rt <toolchain lib dir> <engine library> [arguments...]\n");
    return 64;
  }
  for (char **e = environ; *e; e++)
    if (!strncmp(*e, "DYLD_", 5)) {
      fprintf(stderr, "ideil-engine-rt: refusing to run with %.*s set\n", (int)strcspn(*e, "="), *e);
      return 70;
    }
  char p[PATH_MAX];
  for (size_t i = 0; i < sizeof libs / sizeof *libs; i++) {
    if (snprintf(p, sizeof p, "%s/%s", argv[1], libs[i]) >= (int)sizeof p) return 64;
    if (!load(p)) return 70;
  }
  void *engine = load(argv[2]);
  if (!engine) return 70;
  int (*entry)(int, char **) = (int (*)(int, char **))dlsym(engine, "ideil_engine_main");
  if (!entry) {
    fprintf(stderr, "ideil-engine-rt: %s\n", dlerror());
    return 70;
  }
  argv[2] = argv[0];
  return entry(argc - 2, argv + 2);
}
