# WP6-B4 status: shared test support, generated lakefile stanzas, research slices removed

2026-11-11, Opus agent; one Sonnet subagent did the per-file sweep of the test modules (seven
batches, each reviewed). Branch `wt-b4` (worktree `/Users/eric/Github/IDEIL-wt-b4`), cut from main
`163c946`; main `64c73d3` (T0 + X1) merged before the acceptance run (`9e64d79`; the one conflict,
`lakefile.lean`, resolved by adding T0's `ideil_gui_scale.c` as a row of the generated table).
Briefs: `docs/PLAN-6.md` B4 and `docs/review/ROUND6-REVIEW.md` §2.1, §2.2, §7.

## Outcome

Behaviour-preserving: **every check of `ideil-test`, `ideil-gui-test` and `ideil-engine-test` runs
under the same name with the same outcome as on `163c946`** (compared name by name, not only by
count: see "Oracle"). Every C object, archive and executable link line of the lakefile refactor was
byte-identical to `163c946`'s before the merge.

| Part | Result | Commits |
|---|---|---|
| `lakefile.lean` tables | 40 C objects from 8 `c_objects` tables (one `cObj`, one `buildO` call, `-O2 -fPIC -Werror` first), 43 one-root test libraries from one `test_libs` table (two local macros). Names, flags, link order, `ideil_gui_r6_a`, the 32-entry `moreLinkObjs` literal unchanged | `10f0d1e` |
| C header tracking (added scope) | `cObj` hashes the local headers a source includes (transitively) into `buildO`'s extra trace | `8a959e4` |
| Research slices removed (added scope) | `IdeilNative/`, `IdeilSys/`, `Ideil/Rt/Bignum.lean`, `native-test/`, `rt-test/`, `c/ideil_mem.h`, `c/ideil_rt_glue.c`, `scripts/sys-purity.sh`, 5 Lake targets; 2,347 lines. Record: `docs/decisions/WP6-B4-remove-research-slices.md` (last commit with them: `163c946`) | `88b3324`, `4cb7e59` |
| `LeanTests/Support` | `Check`, `Events`, `Mouse`, `Fixtures`, `TempDir` (185 lines) + the three mains on it | `7ad4680` |
| Sweep of 56 test modules | 7 batches | `085186e` `fda4129` `c519944` `ca9aad4` `1368347` `63fcb3e` `de122c5`, review fix `97cb3d4` |

Line counts: `lakefile.lean` **573 → 346** (322 before the header tracking and the `TestSupport`
library; the slice removal took 30 of the 251). `LeanTests/`: **18,996 → 18,887** (the 64 top-level
files 18,702 + `Support/` 185; 123 of the drop is the Bignum test leaving `Rt.lean`). The sweep itself
is about line-neutral: the deleted copies (~300 lines) are offset by Support, imports/opens and the
temp-dir wrappers. The review's −600 estimate assumed the `tui`/`doc` builders and the `press`
families would merge; most of them differ (below).

## What moved into `LeanTests/Support`

- `Check.lean`: `abbrev Check` (was in 53 files), `Result`, `count` / `countPair` (the counters of the
  three mains; each keeps its own failure line), `failIndented`, `disableHomeFiles` (the 6-line block of
  the Gui and Unit mains), `IDEIL_TEST_NAMES` (set: every passing check also prints `PASS: <name>` on
  stdout; unset: output as before).
- `Events.lean`: `evs` (removed from 28 files), `keys` (4), `cmd` (7), `typed` (4), `typeStr` (Gui),
  `hasJob` (10), `frame` (3).
- `Mouse.lean` (separate namespace, opened selectively): `mouse`, `press`, `release`, `click` (15 files;
  B4Docs/B5Sorries/B6Scratch's press+release `press` became `click`).
- `Fixtures.lean`: `guiDocs`, `guiDoc` (built in the copies' order; 12 builders now call them).
- `TempDir.lean`: `withTempDir`, `withRtTempDir`, `withDirAt` (removal in `finally`, errors ignored).

Temp dirs: every `createTempDir` in the test modules and the Unit main is now removed in a `finally`
(fixed or timestamped `/tmp` paths: C4Split, F2Round4, R6A3Find, R6S5Resident, W3Mru, Unit U5 by hand
`try … finally`). The never-removed ones are fixed: F1Round4, FVRound4, F2Round4's copy, R6S5Resident,
and Unit's two git dirs. Measured: a stub + unit + engine-unit run leaves nothing in `$TMPDIR` or
`/tmp` (before: two `tmp.*` dirs per unit run).

## Deliberately left local (they are not the same function)

- `W5ThemeMouse`: `evs` returns `State`; `mouse` has `clicks` and `.none` for moves; its `keys`.
- `keys` in F3Fixes / F4Fixes (`updateKey`, `State` only); `typeStr` in Unit (via `feed`), F4Fixes, FRound4
  (a `List Event`); `cmd` in C4Split / F12Round5 (`Command.run`), T1Coverage / V7Polish (no `evs`).
- `press` in U9Bounds / W5ThemeMouse (`clicks`), C4Split's state-level `mouse`/`click`, R6M2Math's `frame`
  (`PxFrame.screen`), R6M1Math/R6M2Math's state-level `key`.
- GUI builders that set something before `initTheme` (B6Scratch, C1Lang: `engineLabel`; F12Round5: the
  infoview pref), use `State.ofDoc` (W1Welcome, W2Session, W5ThemeMouse, P1PickMouse), or are their own
  (B5's `guiSorries`, V3Chrome's `guiDocs`). All `tui` / `doc` / `tdoc` builders (14 + 19, five bodies each).
- The runner list in `Gui.lean` stays an explicit list (it is the order); its 74 lines now pass one `ck`.

Not done: splitting `LeanTests/Unit.lean` by subject (review §4, step 3). `scripts/feature-coverage.py`
finds checks by name per top-level `LeanTests/<File>.lean` (`Unit: …` refs in `docs/FEATURES.md`, 185 unit
refs), so a split means moving refs and teaching the script subdirectories; left for a later package.

## Oracle

1. Before any edit, `163c946` was built with the three counters patched to print `PASS: <name>`
   (`/tmp/b4/names.patch`, not committed) and the sorted names recorded; after every batch,
   `/tmp/b4/compare.sh` ran the binaries with `IDEIL_TEST_NAMES=1` and diffed the sorted names
   (digits normalised: timings and temp paths are in some names): `same` for all three, every time.
2. Lakefile: the `.trace` files of every C object (`traceArgs`, `depHash`), of `libideil_c.a` and of
   every executable, and the executables' `.rsp` link files, compared with `163c946`'s: identical
   (only the three test mains differed, from the name-listing patch); `lake build` after the refactor
   rebuilt nothing.
3. Header tracking: appending a comment to `c/ideil_gui.h` rebuilds exactly the 17 objects that include
   it; reverting rebuilds the same 17; a bare `touch` rebuilds nothing (content hashes).

## Acceptance (on `8a959e4`, main `64c73d3` merged)

| Suite | Result |
|---|---|
| `lake build --wfail` (all targets incl. every test exe, `ideil-gui`, `ideil-features`) | PASS |
| `scripts/qa.sh` (full, 536 s) | every stage ok except `theme-sync=FAIL(1)`: VS Code auto-updated to 1.146.0 and `gen-theme-vscode.py` no longer parses it (all branches; X2 is fixing it) |
| — unit / stub / engine-unit | 1076 / 2787 / 303 passed, 0 failed (baseline 1076 / 2787 / 303), names identical |
| — pty | 225 tests OK (4 skipped) |
| — purity (adapted: 41 `c_objects` rows through `cObj`, 1 of 1 compile calls with `-Werror`), brand, feature-coverage, docs, home-leak, crashdump (0 new dumps) | PASS |
| `tests/engine/run.sh` | 300 passed, 0 failed |
| `scripts/home-leak-check.sh` on `ideil-gui-test` and `ideil-test` | nothing written under HOME |
| `scripts/gui-regress.sh` | PASS (goldens 0 px) |
| `scripts/mac-smoke.sh` (incl. `gui-smoke.sh`, `bundle-app.sh --test`, lights, mathlib-check) | MAC SMOKE PASS |
| `scripts/mac-menu-check.sh` | PASS (after mac-smoke built `dist/IDEiL.app`; the first try, before it, exited 2: no app) |
| `ideil-kernel-test` / `ideil-rt-test` | 5 / 18 passed |

Test counts changed only by the removal: `ideil-rt-test` lost the 178,995 Bignum checks (the 18 IO
checks stay); `mac-smoke` lost its `native-test` and `rt-test` steps.

## Open notes

- `purity-check.sh`'s `-Werror` gate counts `c_objects` rows and requires every `buildO`/`compileO`
  call in the lakefile to pass `-Werror` (one call now, in `cObj`).
- For B2: the test support needed no new production API; nothing to request.
- Flake seen once by the sweep (not reproduced): `ideil-engine-test`'s two QA7-311 worker-memory checks
  ("worker exceeded 64 MB of growth (RSS 115 MB)") under parallel load; `Engine.lean` was not touched by
  the sweep.
