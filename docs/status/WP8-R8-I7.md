# R8-I7: sentinel on main, project TeX macros, Enter on a very long line, real-display scripts

Seat O1. Worktree `/Users/eric/Github/IDEIL-wt-r8-i7`, branch `wt-r8-i7`, from main `424976d6`. Scratch
`/tmp/r8-i7-*`. The sentinel run is done by the Sonnet subagent in this worktree before any change.

## Progress

| Step | State | Commit |
|---|---|---|
| 1. Sentinel on main `424976d6` | done: clean (one load-bound retry) | none needed |
| 2. Project TeX macros in the editor (R8-I6 row 49) | done | `27e7c938`, `e3f0203f` |
| 3. Enter mid-line on a very long line (BUGS R8-I6-02) | done, proved | `1c8b57a6` (statements), `940173cd` (proofs), `4227225d` |
| 4. Real-display scripts require an explicit build binary | done | `5cc02a6e` |
| 5. Batch gate, landing | gate passed; landing | |

## Sentinel (main `424976d6`, the Sonnet subagent)

| Suite | Result | Load |
|---|---|---|
| `qa.sh --quick` | QA PASS (746 s); engine-unit `ok(retried)`: two wall-time checks of a dead supervised worker failed at load 17.6, passed on qa's retry and three runs alone (load-bound); gui-timing TH18 not comparable (by design) | 6.7 at start, 17.6 during |
| `gui-regress.sh --no-idle` (goldens included, hidden; `IDEIL_WATCH=off` because the owner's toggle is on for `golden`) | PASS, 9 jobs | 6-12 |
| pty, whole (`run_par.py`, stress tests included) | OK, 335 tests | 4.6-12 |
| `gui-smoke.sh` hidden | PASS, 97 jobs | 11-12 |

## Measured

Enter in the middle of a 2,000,000-character line (`IDEIL_LONG_LINE_PROFILE=enterMid`, timing lock, load
7-8, median of 200 frames): non-ASCII 20.1 -> 6.7 ms, ASCII 19.3 -> 6.7 ms. `LongLine.timing` now measures
it: 1.7 / 3.5 / 5.9 ms at 2,000 / 200,000 / 2,000,000 characters. The differential editor test: 160 runs of
500 steps, 0 failures.

## Defaults taken, pending the owner's review

1. Project macros are read where the generated sites read them (Verso `tex_prelude` in the Lean files of a
   Verso blueprint; a leanblueprint folder's TeX files and their `\input`s), not `.sty` files.
2. They are read again after a save and when the window gains the focus (not on a timer).
3. Restricted folders read nothing (their formulas use KaTeX's macros only).
4. A definition declaring more arguments than its body uses takes as many as the body uses (KaTeX's
   `macros` option); the sites' `\def` prelude takes the declared count.
5. Caps: 4,000 Lean files of at most 1 MiB (32 MiB in all), 4 MiB of macro text, 2,000 definitions,
   names of at most 64 characters, bodies of at most 4,096.
6. `mac-menu-check.sh` keeps its default (the test bundle `dist/test/IDEiL.app`, a test path); only
   `flicker_check.sh` lost its default.

## Run

- `batch-gate.sh --id R8-I7 --targets "ideil ideil-gui ideil-test ideil-gui-test ideil-fuzz ideil-product
  ideil-gui-product" --units TexMacrosTest.run,LongLine.run,LongLine.timing,EditDiff.run,LargeFileChrome.run,
  LeanTests.WorkspaceTrust.run,LeanTests.TexBackend.run,LeanTests.PaneMath.run,LeanTests.MathEdges.run,
  LeanTests.MathCost.run,R6M2Math.run --proofs --manual` with the unit suite, fuzz targets `tex-macros` and
  `tex-statement`, smoke flows `tex_macros`, `m2_markdown`, `m2_error`, `flicker_check.sh --selftest`,
  `accept.sh --selftest`: every step ok but `purity` (two ledger function lists) and `proofs` (the generated
  page); after those, `--no-build --proofs --manual`: `api` (pages after main's merge); after
  `api-coverage.sh --update`, `--no-build --manual`: BATCH GATE PASS. Proofs: 186 theorems, standard axioms only.
- `mac-drive.sh selftest` (dry run, nothing posted): PASS.

## Not run

qa.sh --quick stages left to the sentinel: auto-blueprint crashdump dmg-build engine-unit fuzz (whole) gui-<k>
gui-timing provenance pty unit-timing. `flicker_check.sh` on the display (needs the GUI lock and real drags;
only its guard was exercised), `mac-menu-check.sh` (real menus), `accept.sh` (only its self-test).
