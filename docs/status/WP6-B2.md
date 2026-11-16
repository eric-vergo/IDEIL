# WP6-B2 status: shared production helpers + dead code (round 6)

Branch `wt-b2` (worktree `/Users/eric/Github/IDEIL-wt-b2`), cut from main `163c946`. Briefs: `docs/PLAN-6.md` "B2" and
`docs/review/ROUND6-REVIEW.md` (B1) §1, §3, §6, §7 with the overseer's decisions on Q2–Q9. Decisions:
`docs/decisions/WP6-B2-helpers.md` (homes, kept variants, dead code), `WP6-B2-decl-heads.md` (Q2),
`WP6-B2-fixes.md` (Q5, Q6, Q8). New checks: `LeanTests/SharedHelpers.lean`, run by `ideil-gui-test` since B2b (it had
its own executable `ideil-b2-test` until then). Integration with B4 and X2: section "Integration (B2b)" below.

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

## Deprecated aliases (all 11 removed by B2b)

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

New test file: `LeanTests/SharedHelpers.lean` (341 lines, 77 checks).

## Integration (B2b, 2026-11-11)

Opus agent, same worktree. Main `85e461d` (B4) merged at `11d751f`, main `56ba5ef` (X2) at `2039735`, main `8f4e2fd`
(User Guide) at `8111672`; head `4ef210b` before this status commit.

- **Conflicts.** `lakefile.lean`: B4's generated structure kept, R6B2Helpers is the row `| R6B2Tests R6B2Helpers` of
  `test_libs`, the `ideil-b2-test` stanza is gone. `docs/NIGHT-LOG-6.md`: both lines kept (B2, then B4). X2 merged
  without conflicts.
- **R6B2Helpers in a runner** (`5c12964`): `run (check : Check)` called last in `LeanTests/Gui.lean`'s `main`, so it
  runs in `qa.sh`'s `gui-test` stage. It uses `LeanTests.Support` (`Check`, and `withTempDir` instead of its own
  `try … finally`), and its own `abbrev Check` and root `main` are gone.
- **Aliases** (`5b343e5`, `4ef210b`): all 11 removed. The tests (`Unit`, `Gui`, `W1Welcome`, `F12Round5`, `F3Round5`,
  `V3Chrome`, `R6B2Helpers`) now call `Path.normPath` / `relToOr` / `relTo?` / `absOf` / `normPathRooted` / `isUnder`,
  `Theme.bgOr`, `PxIcons.cpClose` / `sliderUnblend`. `PxTabs` and `PxPanel` had used their local `cpClose` (missing
  from the table above) and now use `PxIcons.cpClose`. `Ideil.Project.Serve.percentDecode` went last, after main
  brought the User Guide: `manual/Manual/Api/Ideil/Project/Serve.lean` now documents `Ideil.Core.Url.percentDecode`
  ("Request paths are percent-decoded by the shared URL helper"), and `Serve.resolvePath` and `B8Web` call it.
- **Newly dead** (`b565d6e`): `leandefs.py dead` on the merged tree found two definitions with no callers left
  after B2's own deletions: `Project.engineCwd` (its only caller was `EngineBridge.engineCwd`) and `PxLayout.ofCells`
  (its only caller was `Layout.pxOf`). `git grep -w` showed only the definitions, so both are deleted. A second run
  found nothing new (57 → 55 candidates); the rest are B1's / B2's keep-with-reason entries. `IdeilNative`: nothing
  left (B4 removed it).
- **B1 §7 step 10** (`8082539`): `Find.search` and `Search.inLines` take `compiled` (default `q.compiled?`), and
  `Project.Search.searchFiles` compiles the query once and passes it to every file. Output unchanged; per-call
  compiling stays for single buffers (find bar, open documents).
- **FEATURES** (`b514a0c`): the `toggleComment` row says Toggle Line Comment follows the file's language (Q8), with
  stub refs to the R6B2Helpers Q8 checks.

Check names (`IDEIL_TEST_NAMES=1`, sorted, digits normalised; main `56ba5ef` built in a temporary worktree):
`ideil-test` 1076 = 1076 identical, `ideil-engine-test` 303 = 303 identical, `ideil-gui-test` 2787 → 2864: exactly
B2's 77 names added, none removed.

Lines (B2b's own counter: code = without blank lines and comments; it counts B2's head as 39,902 where B2's said
40,078):

| Tree | production files / lines / code | `LeanTests/` lines | all `.lean` lines | `lakefile.lean` |
|---|---|---|---|---|
| main `56ba5ef` | 218 / 56,520 / 39,745 | 18,878 | 82,662 | 346 |
| main `8f4e2fd` (User Guide: `manual/` only) | 218 / 56,520 / 39,745 | 18,878 | 87,315 | 346 |
| B2 head `dca2f2d` | 230 / 57,026 / 39,902 | 19,337 | 85,355 | 579 |
| merged, final (`4ef210b`) | 229 / 56,575 / 39,575 | 19,210 | 87,706 | 347 |

Against main: production +11 files, +55 lines, −170 code lines; `LeanTests/` +332 (R6B2Helpers, 77 checks).

### Acceptance on the merged tree

Final tree `4ef210b` (main `8f4e2fd` merged). The GUI suites ran on `b514a0c` (main `56ba5ef`) and the last
`mac-smoke` on `4ef210b`. The commits in between are the docs-only User Guide merge and the `percentDecode` switch.

| Check | Result |
|---|---|
| `lake build --wfail` (default targets + `ideil-test ideil-gui-test ideil-engine-test ideil-gui ideil-features`) | no warnings (on `b514a0c` and on `4ef210b`) |
| `scripts/qa.sh` (full) | **QA PASS** on `b514a0c` (563 s) and on `4ef210b` (538 s): every stage ok, `theme-sync` included; unit **1076/0**, gui-test **2864/0** (2787 + 77), engine-unit **303/0**, pty **225 OK** (4 skipped), docs, crashdump 0 new |
| check names (`IDEIL_TEST_NAMES=1`) | unit and engine-unit identical to main `56ba5ef`; gui-test = main + B2's 77, none lost |
| pty Mathlib tests (`test_mathlib`, `test_fr4`, `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | 8 OK |
| `tests/engine/run.sh` | 300 passed, 0 failed |
| `scripts/home-leak-check.sh` (`ideil-gui-test`, `ideil-test`, `ideil-engine-test`) | nothing written under HOME |
| `scripts/docs-build.sh` (with `docs-coverage.sh`), `docs-reference.sh --check`, `brand-check.sh`, `feature-coverage.sh`, `purity-check.sh` on `4ef210b` | PASS (31 pages; docs-coverage PASS) |
| `scripts/gui-smoke.sh` | PASS |
| `scripts/gui-regress.sh` | PASS, goldens 9/9 at 0 px |
| `scripts/bundle-app.sh --test` | OK |
| `scripts/mac-menu-check.sh` | PASS |
| `scripts/mac-smoke.sh` | **MAC SMOKE PASS** (third run, on `4ef210b`); the first two runs failed in their gui-smoke step on a flake, see "Flakes" |
| crash dumps | 0 new in every guarded run (`crashdump-check.sh run`) |

## Acceptance (B2 alone: `wt-b2` merged with main `64c73d3`, 2026-11-11; B2b's is below)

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

B2 alone: none. B2b: two failures in the gui-smoke step inside `mac-smoke`, each in a different web flow, while the
same flows passed in standalone `gui-smoke` and in the third `mac-smoke`:

1. `blueprint_build_mouse`: "Open in Browser did not reach IDEIL_OPEN_URL". The shot before it shows Build and
   Serve still building (`blueprint ⟳ · rebuilding`) when the script's fixed `wait 2000` ran out. Timing.
2. `t1b_web_noper`: the Dependency Graph page had no `<svg>` within 20 s. Cause not found. One
   candidate: the page loads `marked` synchronously from cdn.jsdelivr.net over the phone hotspot (curl: 2.7 s just
   after). Rerun alone under the lock: `t1b: PASS (t1b_web_noper: 20/13s)`.

Neither flow touches B2's code beyond `Url.percentDecode` (same function as before). The QA7-311 worker-memory and
`50k first frame` flakes did not appear.

## Open notes

- Done by B2b: R6B2Helpers runs in `ideil-gui-test` (and so in `qa.sh`); all 11 aliases are removed.
- Q2 follow-ups not done: `elab`/`macro`/`syntax` heads, `mutual`; `Lex.keywords` separate on purpose.
- B1 §7 step 10 done by B2b for project search (`searchFiles`).
- D2 (user guide): Toggle Line Comment now follows the file's language (Q8). `docs/FEATURES.md` says so since B2b.
