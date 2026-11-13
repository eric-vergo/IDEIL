# WP7-EN5b status: Lake lookup reused across the files of a project

Branch `wt-en5b` in `/Users/eric/Github/IDEIL-wt-en5b` (from `6718e57a`). Test copies
`/tmp/pnt7-en5b`, `/tmp/rok5-en5b` (APFS copies; delete when done). Decision file
`docs/decisions/WP7-EN5b-lake-reuse.md`. Specification: the task brief (owner's decision 56).

## Plan

1. `Ideil/Project/Setup.lean`: the per-project record (key: workspace root; stamp: mtime and size of
   `lakefile.lean`, `lakefile.toml`, `lake-manifest.json`, `lean-toolchain` in the root), filled by the
   first file's lookup (`lake env printenv` in the same side-by-side step as `setup-file`), the fast
   start, the per-file check at utility class, the verdict and the merge of a late answer.
2. `Ideil/Project/Engines.lean`: engines start from the record and carry the check in `ProjectInfo`.
3. Bridge (minimum): the poll acts on the check's verdict (late warning, one restart with the right
   setup); the same-workspace tab switch checks the new file behind.
4. Tests: record unit tests, stand-in `lake` (start before `setup-file` returns, check still runs),
   restart case, trust case.
5. Measurements on `/tmp/pnt7-en5b`, `/tmp/rok5-en5b` under the timing lock; precompiled-library
   decision with evidence.
6. Docs (Engine chapter, decision file, FEATURES, BUGS), api coverage, gate, main merged.

## Steps

- [x] Worktree, symlinks, build directories cloned.
- [x] Setup.lean: record, stamps (four root files, mtime + size), one `lake env printenv` beside
      `setup-file`, `startSetup`, `checkFile` (utility), `lateVerdict` / `judge`, `plugins` parsed.
- [x] Engines.lean: `ProjectInfo.setup?/check?/checkFile?`, `withCheck`, `recheck`, `lateVerdict?`.
- [x] Bridge: Poll step 1b (late warning; one restart via shutdown + `openOp`), `switchOp` recheck
      behind `engineAllowed`.
- [x] Tests `LeanTests/LakeReuse.lean` (engine-unit 401/0), probe `LeanTests/LakeReuseProbe.lean`
      (`ideil-engine-test --lake-reuse-probe`); parent worktree `IDEIL-wt-en5b-base` (remove at end).
- [x] Precompiled evidence on rok5 (plugins, not dynlibs, in Lake 5) -> decision written.
- [x] Docs: decision file, Engine + Project chapters, FEATURES row, BUGS rows.
- [x] Measurements under the timing lock (load 18-60): later pnt7 files start their engine in
      20-43 ms with the record (5-60 s before); first file unchanged within noise (the changed Lake
      run: medians 11.9 s before, 11.8 s after, five pairs); rok5 precompiled, full lookups both
      sides. Tables in the decision file. Copies and the parent worktree removed.
- [x] First quick gate (before the merge): purity (a direct `IO.FS.realPath`) and feature-coverage
      (`LakeReuse` not counted as a unit file) fixed and re-run alone: PASS; fuzz `web-location`
      failed as on the parent (fixed on main by FX1).
- [x] Main (`7f3de0e3` and later) merged: conflicts in BUGS, lakefile, coverage.tsv (both sides kept);
      `lake build --wfail` and every test executable built; engine-unit 401/0; API pages and the
      Non-Lean chapter current.
- [x] Quick gate after the merge: `QA PASS (quick, 713s)` (unit and engine-unit passed on their retry: the 50k first-frame timing and B6 evalScratch under load).
- [x] Main `040ddb35` merged (FEATURES: both blocks kept); build --wfail and every test executable built; engine-unit 401/0; feature-coverage, docs-coverage, api-coverage, purity PASS (the merge touched only shared ledgers of this package, so the quick gate was not repeated).
