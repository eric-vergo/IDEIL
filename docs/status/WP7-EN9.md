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
- [x] 1. Lakefile targets `ideil-engine-lib` (`.lake/build/lib/libideil_engine.dylib`, 9.7 MB, `@rpath`
      install names, no rpath, entry `ideil_engine_main`) and `ideil-engine-rt` (C launcher, 34 KB); both
      default targets. Evidence: dyld binds `@rpath/…` to an already-loaded image (scratch test).
- [x] 2. Pins: `Ideil/Engine/RuntimePins.lean` (`build_runtime_pins%`, shasum at compile time);
      `Ideil/Rt/SharedRuntime.lean` + `c/ideil_rtcheck.c` (CommonCrypto sha256, dladdr);
      `Ideil/Engine/SharedRuntime.lean` (`check` kept per path/size/mtime, `workerCommand`, message).
- [x] 3. Supervisor: `Supervised.Fallback` (exit 70 before hello → built-in worker, relaunched after the old
      reader failed its requests; `waitIdle` waits), `createSupervised (worker?, servePrecompiled?)`,
      `hostsPlugins` from the runtime image. `ideil-engine --runtime-check`, `--runtime-pins`, `engine note:`.
- [x] 4. Tests: `LeanTests/SharedRuntime.lean` (`--shared-runtime`, 21/0, 12 runs clean after the race
      fixes); run.sh lanes `plugins` (3/0) and `runtime` (5/0); fixture `tests/fixtures/pluginproj`.
- [x] 5. Probe `--lake-reuse-probe --late [--serve-precompiled B]` for the start rule.
- [x] 6. Bundle: launcher in Contents/MacOS, library in Contents/Frameworks (stamped, signed, no rpath);
      `--same` and paths checks; pins vs BUILD-INPUTS.json (`build-manifest.py` records the five libs);
      product-check covers both. Product assembly `--no-docs` into /tmp: provenance PASS, static PASS.
- [ ] 7. Measurements (running: `/tmp/en9-scratch/measure.sh`, results in `/tmp/en9-scratch/m/`).
- [ ] 8. Docs: decision file; Engine/Rt chapters, guide, BUGS, FEATURES, PURITY done (uncommitted parts
      committed with this step).
- [ ] 9. Gate (build, own tests, qa.sh --quick), main merged.

Resume notes: do not rebuild while `/tmp/en9-scratch/measure.sh` runs (it uses `.lake/build/bin`).
`c/ideil_engine_entry.c` changed (LEAN_EXPORT) after the last build: rebuild `ideil-engine-lib`.
