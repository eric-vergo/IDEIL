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
