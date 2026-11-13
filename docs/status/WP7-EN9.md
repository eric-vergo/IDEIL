# WP7-EN9 status: the shared-runtime engine worker (Lake's plugins loaded, verified, with fallback)

Branch `wt-en9` in `/Users/eric/Github/IDEIL-wt-en9`, from `37045a00`. Model: Opus. Spec: the task
brief (the owner's decision 77, "Ship it, verified, with fallback"); EN7's decision file section 3.
Test copies `/tmp/pnt7-en9`, `/tmp/rok5-en9` (APFS copies; delete when done). Scratch
`/tmp/en9-scratch/`, logs `/tmp/en9-*.log`.

## Plan

1. Lakefile: `ideil-engine-lib` (the engine's objects linked against the toolchain's shared
   runtime, `@rpath` install names, no rpath, an exported entry) and `ideil-engine-rt` (a statically
   linked C launcher that loads the toolchain's libraries by absolute path, then the engine library).
2. Pins: the build toolchain's library hashes compiled into the app; the supervisor checks the
   installed toolchain's libraries once per app run and library state (path, size, mtime).
3. Supervisor: the shared worker by default; the static `ideil-engine` as the fallback with a
   one-time message; the worker detects its runtime and loads the plugins.
4. Start rule for precompiled projects (EN5b / EN7 section 4) decided with measurements.
5. Bundle: the new files in the product and test bundles, manifests, path and hook checks.
6. Tests: engine suite and engine-unit on both workers, pool, trust, stand-in toolchain
   (mismatch, missing), plugin timing on Rokicki, the parity gate before and after.
7. Docs: decision file, Engine chapter, BUGS, FEATURES, PURITY, API pages; gate; main merged.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned.
