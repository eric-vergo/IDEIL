# WP7-LB3 status: the Library page (Get, Update, Remove; links-only items)

Branch `wt-lb3` in `/Users/eric/Github/IDEIL-wt-lb3`, from `dc65cbab`. Model: Opus. Spec:
`docs/PLAN-7.md` §3.6 LB3 and its licence table; `docs/research/round7/OFFLINE-LEARNING.md`.
Preconditions: TR8 merged (`/tmp/ideil-merged/TR8`). Scratch `/tmp/lb3-*`.

## Plan

1. Model (UI core): the catalogue's format and parser, the item kinds (get, included, link,
   waiting), the installed record, the view state, the actions each row offers, the licence
   dialog, git's progress lines.
2. Project side: the cache folder (`IDEIL_LIBRARY=<dir>|off`), the catalogue's place (bundle,
   source tree; a test-build hook), the fetch (git init / fetch / checkout with TR2's guarded
   arguments, FE7's spawn at utility class, progress, Cancel), Update (the toolchain's tag into a
   fresh copy, the old one to the Trash), Remove (to the Trash, the trust record dropped).
3. Jobs and messages (one marked block in `App/Jobs.lean`), TR7's effect table extended.
4. The page: a `Library` tab (cells; pixels if the budget allows), keys and mouse, the Help menu
   entry and palette commands; trust after Get through TR7's prompt.
5. Tests: stub (reducer and shell with a local `file://` repository), GUI flow `t1b.sh library`.
6. Docs, ledgers, decision file; gate; main merged.

## Steps

- [x] 0. Worktree, symlinks, `.lake` clones.
- [x] 1. Model: `Ideil/UI/LibraryState.lean` (catalogue format and parser, kinds, view, progress
      lines); `mac/library/catalogue.txt` (the licence table's rows).
- [x] 2. Project side: `Ideil/Project/CacheDir.lean` (the cache rule, shared with the
      auto-blueprint), `Ideil/Project/Library.lean` (folder, catalogue, fetch, Update, Remove,
      `removeTree`); test hook `IDEIL_LIBRARY_CATALOGUE`.
- [x] 3. Jobs `libraryScan`, `libraryFetch`, `libraryCancel`, `libraryRemove` (one marked block in
      `App/Jobs.lean`), messages, effects (`tool` for git and the Trash), TR7's table extended.
- [x] 4. The tab (`Ideil/UI/Library.lean`, `RunLibrary.lean`, `PxLibrary.lean`), Help ▸ Library,
      keys, mouse, wheel, dialogs, trust on Get and Update, probe `library`.
- [x] 5. Tests: `LeanTests/Library.lean` (48 checks, `ideil-gui-test` 4011 passed, 0 failed);
      `bash tests/gui/t1b.sh /tmp/lb3-t1b library`: PASS, 24 expects.
- [x] 6. Docs: FEATURES, PURITY, coverage map, guide (Lean, Help menu, caches, environment),
      Sites architecture, decision file, BUGS QA10-LB301 (found, open), API pages.
- [x] 7. Gate: first `qa.sh --quick` failed style (a test line) and docs (`**` emphasis in the
      guide), fixed. Main (`1a4f5742`: FE12, TH14, BP13) merged; the one conflict, `tests/gui/t1b.sh`'s
      flow list, keeps both (`stats`, `library`). Build `--wfail` with every test executable; API pages
      and the Non-Lean chapter regenerated. `qa.sh --quick` on the merged head: one run failed only
      `gui-test` at its 120 s cap under load (alone: 4050 passed, 0 failed, 53 s); the next run
      `QA PASS (quick, 168s)`. `t1b.sh library` on the merged head: PASS, 24 expects. Main merged
      again (`bc9cb051`, BP16: FEATURES, Sites, coverage map); `qa.sh --quick`: `QA PASS (quick, 310s)`.

## Not run

`bash scripts/accept.sh` (end batch), the golden suite, the other `t1b.sh` flows, a real fetch of
Mathematics in Lean (not allowed to this package; LB4's), the product bundle (LB2 bundles the
catalogue).
