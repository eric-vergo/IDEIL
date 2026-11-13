# WP7-TH13 status: scene library

Branch `wt-th13` in `../IDEIL-wt-th13`, from main `f5344b1d` (FE9, TH2, TH3 merged). Model: Opus.
Spec: the theme designer's architecture record (sections 4.1, 8.1, 11 "TH13"). Decision file:
`docs/decisions/WP7-TH13-scenes.md`.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake`); build clean.
- [x] 1. `Scene/Id.lean`, `Scene/Build.lean`, the ten scene modules, `Scene.lean` (first draft builds).
- [x] 2. Measure the reference size, host cell rectangle, scene grid and every minimum on FE9's layout.
- [x] 3. `LeanTests/ThScenes.lean` (acceptance checks), registered in the stub suite.
- [x] 4. Docs: decision file, architecture chapter, FEATURES row, API pages.
- [ ] 5. Gate (`--wfail`, own tests, `qa.sh --quick`), main merged.

## Gate

- `bash scripts/qa.sh --quick` on `wt-th13` before the merge of main: first run `QA FAIL` (`docs`: the
  themes chapter did not import the scene modules; `api`: pages stale after the last edits), fixed;
  second run `QA PASS (quick, 149s)`, every stage ok, none retried.
