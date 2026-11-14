# WP7-PV4 status: Verify This Build

Branch `wt-pv4` in `/Users/eric/Github/IDEIL-wt-pv4`, from `bcb115b9`. Model: Opus. Spec: `docs/PLAN-7.md`
§3.7 PV4 and the task brief (decision 77: the toolchain's runtime is EN9's check, not this one).
Preconditions PV3, PV1, TR9, EN9, LB2: markers present. Scratch `/tmp/pv4-*`.

## Plan

1. Lean checker `Ideil/Project/BuildVerify.lean` (manifests read with bounds, walk without links,
   Mach-O normalisation as `scripts/build-manifest.py`, manual tree hash, terminal editor beside the
   app, `codesign --verify`); report types and text `Ideil/UI/VerifyBuild.lean`; `sha256Bytes` in
   `c/ideil_rtcheck.c`.
2. Command **Help: Verify This Build** (both UIs): job with progress and Cancel, dialog per group;
   `ideil --verify-build [APP]`.
3. Tests: stub module (reducer, checker on a synthetic bundle written by the reference script: matches,
   flipped byte, missing, extra, damaged manifest, path escape, link); fuzz target for the manifest
   reader; pty test of the terminal UI's command beside a bundle; accept.sh row.
4. Two-folder GUI rebuild comparison script (run in the end batch).
5. Docs (This Build page, guide, architecture), FEATURES, PURITY, decision file, BUGS; gates; main merged.

## Steps

- [x] 0. Worktree, symlinks, `.lake` clones; main `bcb115b9` fast-forwarded.
- [x] 1. Checker and report types; `sha256Bytes`, `bytesFind` (memmem) in `c/ideil_rtcheck.c`.
- [x] 2. Command in both UIs (dialog, progress, Cancel), `ideil --verify-build`; Help menu entry.
- [x] 3. Tests: `LeanTests/BuildVerify.lean` (47 checks), `tests/build/verify-build.sh` (33 checks),
      `tests/pty/test_verify_build.py` (3 tests), fuzz `build-manifest`, `build-normalise` (planted faults:
      the path rule and the name rule dropped each fail the target); R6D1Help's Help pins updated.
- [x] 4. `tests/build/rebuild-compare.sh` (`--compare` self-checked; the full run is for the end batch).
- [x] 5. Measured on a real test bundle and a full-size one (decision file). Docs: This Build page, Help
      menu, architecture (Gui chapter), FEATURES, coverage, PURITY, API pages, decision file, accept.sh row.
- [ ] 6. Gate (build --wfail with the test and product executables, own tests, static checks); main merged.

## Resume notes

- Scratch: `/tmp/pv4-scratch`, `/tmp/pv4-dist` (test bundle), `/tmp/pv4-full` (full-size copy),
  `/tmp/pv4-syn*` (test apps), logs `/tmp/pv4-*.log`; remove at the end.
