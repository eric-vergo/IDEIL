# WP6-B2 status: shared production helpers + dead code (round 6)

Branch `wt-b2` (worktree `/Users/eric/Github/IDEIL-wt-b2`), cut from main `163c946`. Briefs: `docs/PLAN-6.md` "B2" and
`docs/review/ROUND6-REVIEW.md` (B1) §1, §3, §6, §7 with the overseer's decisions on Q2–Q9. Decisions:
`docs/decisions/WP6-B2-helpers.md` (homes, kept variants, dead code), `WP6-B2-decl-heads.md` (Q2),
`WP6-B2-fixes.md` (Q5, Q6, Q8). New checks: `LeanTests/R6B2Helpers.lean`, its own executable `ideil-b2-test`
(one `lean_exe` stanza at the end of `lakefile.lean`; B4 folds it into a suite runner and removes its root `main`).

## Outcome

Every B2 cluster of B1 §7 steps 1–9 done, one commit per cluster, the pinning tests committed before each merge.
Behaviour unchanged except the recorded Q2 / Q5 / Q6 / Q8 changes. Not done: B1 §7 step 10 (compile-once regex in
`SearchQuery`, optional, owner not asked).

## Lines (production: `Ideil/`, `IdeilGui/`, the four roots; "code lines" = without comments and blank lines)

| | files | lines | code lines |
|---|---|---|---|
| before (`163c946`) | 219 | 56,916 | 40,228 |
| after (B2 head, also after merging main `64c73d3`, which changes no production Lean) | 230 | 57,026 | 40,078 |

−150 code lines, +109 lines in all: the 11 new modules carry module docs and a docstring per public definition (the
style and API passes need them), 11 test aliases stay, and Q8 / Q2 add code. Far from B1's −450 estimate: the
message sweep (272 sites) shortens lines rather than removing them, and most merged copies were one-liners.

## Deprecated aliases (remove once B4 has migrated `LeanTests/`)

| Alias | Now | Used by |
|---|---|---|
| `PxMenu.bgOf s x d` | `s.theme.bgOr x d` | `F3Round5` |
| `FileTree.normPath` | `Ideil.Core.Path.normPath` | `Unit`, `Gui`, `W1Welcome`, `R6B2Helpers` |
| `FileTree.relTo root p` | `Path.relToOr p root` | `Unit`, `R6B2Helpers` |
| `FileTree.absOf cwd p` | `Path.absOf p cwd` | `Unit`, `R6B2Helpers` |
| `Git.relTo root p` | `Path.relTo? p root` | `Unit`, `R6B2Helpers` |
| `Ideil.Project.normPath` | `Path.normPathRooted` | `F12Round5`, `R6B2Helpers` |
| `Ideil.Project.isUnder` | `Path.isUnder` | `F12Round5`, `R6B2Helpers` |
| `PxTabs.cpClose`, `PxPanel.cpClose` | `PxIcons.cpClose` | `V3Chrome` |
| `PxScroll.unblend` | `PxIcons.sliderUnblend` | `V3Chrome` |
| `Ideil.Project.Serve.percentDecode` | `Ideil.Core.Url.percentDecode` | `B8Web`, `R6B2Helpers` |

Plain `abbrev`/`def` with a "Deprecated alias (round 6 B2)" docstring, not `@[deprecated]` (its warning would fail
`--wfail` on the test executables).

New test file: `LeanTests/R6B2Helpers.lean` (341 lines, 77 checks).

## Acceptance (tree = `wt-b2` merged with main `64c73d3`, 2026-11-11)

| Check | Result |
|---|---|
| `scripts/qa.sh` (full, 592 s) | all stages ok **except `theme-sync` FAIL(1)**: the known red stage on every branch (VS Code auto-updated to 1.146.0, `gen-theme-vscode.py` no longer parses it; X2 is fixing it, not on main yet). build, unit-build, unit **1076/0** (= before), gui-test **2787/0** (= before), gui-test-home, purity, brand, crashdump-selftest, engine-unit **303/0** (= before), abbrev-sync, menu-check-guard, feature-coverage, pty (**225 tests OK**, 4 skipped for want of `IDEIL_MATHLIB_DIR`), docs (12 pages), crashdump (0 new dumps) |
| pty Mathlib tests (`test_mathlib`, `test_fr4`, `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | 8 OK, 0 skipped |
| `lake exe ideil-b2-test` | 77 passed, 0 failed |
| `tests/engine/run.sh` | 300 passed, 0 failed |
| `scripts/home-leak-check.sh` | nothing written under HOME by `ideil-gui-test`, `ideil-test`, `ideil-engine-test`, `ideil-b2-test` |
| `scripts/gui-smoke.sh` | PASS |
| `scripts/gui-regress.sh` | PASS (goldens 0 px) |
| `scripts/bundle-app.sh --test` | OK |
| `scripts/mac-menu-check.sh` | PASS |
| `scripts/mac-smoke.sh` | MAC SMOKE PASS |
| `scripts/purity-check.sh` | PASS; runtime-IO hits under `Ideil/` 20 before, 20 after (the `realPath` row moved `Project/Session.lean` → `Project/ConfigDir.lean`) |
| `lake build --wfail` (all default targets + `ideil-test ideil-gui-test ideil-engine-test ideil-gui ideil-features ideil-b2-test`) | no warnings |

The pty scenarios and the stub suites passed unchanged: neither Q2 nor Q8 touches a recorded scenario (scenario
`24_comment_toggle` is a Lean file). The unit/stub counts are equal to before; B2's checks are in `ideil-b2-test`.

## Flakes

None seen in this run.

## Open notes

- `ideil-b2-test` is a separate `lean_exe` (`lakefile.lean`, last stanza) with its own root `main`: B4 should fold
  `R6B2Helpers` into a runner (and drop its `main`) — B2 did not edit `LeanTests/Gui.lean`.
- `qa.sh` does not run `ideil-b2-test` yet (it would need a stage; `qa.sh` belongs to the scripts track).
- Q2 follow-ups not done: `elab`/`macro`/`syntax` heads, `mutual`; `Lex.keywords` separate on purpose.
- B1 §7 step 10 (compile the regex once per `SearchQuery`) not done (optional; output unchanged either way).
- D2 (user guide): Toggle Line Comment now follows the file's language (Q8).
