# WP6-E status: purity review (round 6)

Branch `wt-e` (worktree `/Users/eric/Github/IDEIL-wt-e`), cut from main `8f4e2fd`, main `1027aa5` (B2b) merged
before the acceptance run. Brief: `docs/PLAN-6.md` "E", `docs/review/ROUND6-REVIEW.md` §2.3–2.4. Decisions:
`docs/decisions/WP6-E-purity.md`. Two Sonnet sweeps (Python; shell + JavaScript), one at a time, every hunk
reviewed: code-neutrality checked mechanically (C/ObjC token by token, Python by AST without docstrings, shell and
JS with comment lines removed) and comments read against the code.

## Outcome

Every non-Lean file of IDEiL is in the ledger (`docs/PURITY.md`: 1423 tracked non-Lean files, 134 `code` rows,
the rest under data / docs / fixture / config / third-party rows); every code file has the Apache header, a
purpose and why-not-Lean comment, and a comment on every function; the gate enforces all of it and proves it with
a self-test; `LICENSE` added; the third-party notices complete; the manual's Non-Lean Surface chapter generated
from the ledger. No C file split, all under 100 lines.

## Documentation, before (`8f4e2fd`) → after

| Group | Files | Functions | Documented before | Documented after | Header before → after |
|---|---|---|---|---|---|
| C / Objective-C (`c/`) | 43 → 44 (`ideil_gui_mac.h` new) | 291 | 143 | 291 | 0 → 44 |
| Shell | 45 → 41 (4 dead tools gone) | 92 → 91 | 37 | 91 | 0 → 41 |
| Python | 40 → 40 (1 dead gone, `purity-doc.py` new) | 416 → 446 | 84 | 446 | 0 → 40 |
| JavaScript (`mac-drive.js`, `tests/harness/*.mjs`) | 5 | 67 | 6 | 67 | 0 → 5 |
| HTML / plist (`mac/`, `page.html`, harness page) | 4 | — | — | — | 0 → 4 |

(Counted with the final checker, `scripts/purity-doc.py count`, on both trees; "before" includes the dead tools.)

## Totals (`python3 -I scripts/purity-doc.py totals`)

The product (`Ideil/`, `IdeilGui/`, the roots vs the C / Objective-C linked into it, the plist, Credits and the
KaTeX page): Lean 56,520 lines, non-Lean 3,466 lines in 46 files: **94.2 % Lean**. Everything IDEiL wrote
(tests, tooling and the manual included): non-Lean 18,503 lines, Lean 87,315: 82.5 % Lean. By group:
`docs/PURITY.md` "Totals".

## Commits (on `wt-e`)

`1d24a85` LICENSE · `356914e` dead QA tools · `ce8d3ea` `c/ideil_gui_mac.h` · `b45c752` C comments ·
`8037e4b` Python · `f5f6cf1` Objective-C · `6d92719` plist / HTML headers + third-party notices · `0e517f2` shell +
JavaScript (+ the six `--help` ranges) · `c204373` ledger, gate, chapter · `c55552c` chapter names as code ·
`e7b61d3` merge main `1027aa5` · then this status, the decision and the night-log line.

## Acceptance (on the merged tree)

| Check | Result |
|---|---|
| `lake build --wfail` | PASS |
| `scripts/qa.sh` (full) | **QA PASS** (632 s): build, unit, gui-test, home-leak, purity (extended: ledger 0 problems over 1423 files, docs 0 problems over 134 files, self-test PASS, chapter current), brand + selftest, crashdump-selftest, engine-unit, abbrev-sync, theme-sync, menu-check-guard, feature-coverage, pty (225 tests OK, 4 skipped), docs (45 pages, coverage PASS), crashdump |
| `tests/engine/run.sh` | 300 passed, 0 failed |
| `scripts/gui-smoke.sh` | PASS on the rerun; first run FAIL in `t1b_fresh_flow` (`tab = Chapter.lean; got: Chapter One`, a web-page jump not within 10 s), then PASS inside `mac-smoke` and alone; see "Flakes" |
| `scripts/gui-regress.sh` | PASS, goldens 0 px |
| `scripts/bundle-app.sh --test` | OK (also inside mac-smoke) |
| `scripts/mac-menu-check.sh` | PASS |
| `scripts/mac-smoke.sh` | MAC SMOKE PASS |
| crash dumps | 0 new (both GUI runs; qa.sh's own stage) |

All GUI runs held `/tmp/ideil-gui.lock`. The first GUI batch's `bundle-app.sh --test` did not run (my loop quoted
the command with its argument as one path: `No such file`), so `mac-menu-check` found no `dist/` and failed; both
rerun and passed.

## Flakes

`t1b_fresh_flow` failed once (step 39, the page's Lean link did not open `Chapter.lean` within 10 s), passed in the
next two gui-smoke runs. E changed no web-tab code (comments and the shared declaration header only, which the
compiler checks against the definitions); the B2 status reports web-flow flakes of the same kind.

## Not done / open

- `scripts/lib.sh`, `IDEIL_UNIT`, one `IDEIL_GUI_SCALE` parser, the shared line queue: skipped with reasons
  (decision §6).
- Owner: GMP (LGPL) is linked statically into both executables — decide before a public binary release
  (decision §9); `style_guide.png` at the root.
- Inline comments in shell / Python left as they were may still carry old ticket names (headers and every
  rewritten comment are clean; all of `c/` is clean).
