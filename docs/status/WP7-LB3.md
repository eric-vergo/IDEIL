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
