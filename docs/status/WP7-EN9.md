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
- [x] 7. Measurements (decision file sections 3, 6, 8): check 88-91 ms first, 0.0 kept; PartialSums chapter
      shared 8.61 s vs lean+plugins 7.44 s (1.16), built-in 25.99 s (3.35); gate before/after under load
      9.9-31: RSS 1.00 both, wall noisy both sides (fails 1x before, 2x after); start rule: full lookup kept.
- [x] 8. Docs: decision file; Engine/Rt chapters, guide, BUGS, FEATURES, PURITY, THIRD-PARTY, API pages.
- [x] 8b. Suites: run.sh 403/0 (shared), 400/3 on builtin before the lanes cleared the variable (now 3/0, 5/0);
      engine-unit 504/0 (shared), builtin 500/4 before the default-only checks were guarded (15/0 now);
      kernel 11/0. Parent (37045a00, throw-away worktree, removed): plugin fixture crashes (134), no
      `--runtime-check`, no fallback note.
- [x] 9. Gate: first quick gate failed pty (tests matched the worker by the name `ideil-engine`; the harness
      now knows `ideil-engine-rt` too) and docs (a generated API page of an unnamed syntax; named now);
      engine-unit and gui-test-home timed out under load (49 s and 82 s alone). Second: QA PASS (217 s).
      Main `f2a088d5` merged (no conflicts; shared ledgers and the lakefile changed on both sides),
      rebuilt `--wfail` with every test executable and both products, own tests re-run, QA PASS (321 s).
- [x] 10. Copies `/tmp/rok5-en9`, `/tmp/pnt7-en9`, scratch and logs removed.

Not run (end batch): `accept.sh`, `bundle-app.sh --test` (its launches; its new checks were run by hand
on a product assembly), the golden and GUI smoke suites, a notarized signing.
