# WP7-BP8 status: axioms per declaration, memoised; the node view's Axioms row

Worktree `../IDEIL-wt-bp8`, branch `wt-bp8` (from `7f3de0e3`). Fork work: verso-blueprint
`feat/declaration-axioms` off `sbs` (`fad89488`), worktree
`/Users/eric/Github/verso-blueprint/.worktrees/declaration-axioms` (the fork's
`blueprint_harness create-worktree`, reference sync skipped). Fork tooling: `/tmp/bp8-env.sh`
(WP5-S3's recipe). Pins are not moved here (BP13 moves them).

## Steps

1. Read the brief, AGENT-RULES, the fork decisions, BP2's records and the stats discovery.
   On the pinned toolchain (`v4.35.0`) `native_decide` adds a fresh axiom per use named
   `<decl>._native.native_decide.ax_<n>_<m>` (`Lean.Meta.nativeEqTrue`); `Lean.ofReduceBool`,
   `Lean.ofReduceNat` and `Lean.trustCompiler` no longer exist. Lean's `collectAxioms` already
   answers imported declarations from each module's exported axiom table.
2. Fork commits `ff1e14ad` (capture: `Informal.Data.declarationAxioms`, `AxiomClass`,
   `ExternalRef.axioms`, literate declarations) and `b5e1e8d5` (node view row, CSS); Lean test
   `BlueprintAxioms` (fixture with a sorry, a project axiom, `native_decide`, classical and
   axiom-free theorems, a literate declaration) and `BlueprintNodeView` updated.
3. Fork doc commit `ae0b92b5` (MANUAL "Node views"). Fork suites on the branch: `lake build`,
   `lake test` exit 0; `validate-test-blueprints.sh`: generation and panel regression OK, browser
   suite 6 failed, 98 passed, 100 skipped (BP2's baseline, the same six). The validation's
   `uv run` fetched the browser suite's Python packages into a fresh venv (pygments, playwright
   and eight more; no browser download): BP2 had avoided that by copying the venv in.
4. Test project copies `/tmp/rok5-bp8`, `/tmp/noper5-bp8`: VersoBlueprint moved to `ae0b92b5` by
   editing the copy's manifest `rev` (commit fetched from the local clone; no `lake update`),
   `lake build VersoBlueprint vbp`, `lake exe vbp build`. Every Rokicki node view (58/58) has the
   Axioms row; Noperthedron 68/69 (the one without is `«thm:main»`, which has no Lean), two of
   them "none" (`«def:pe»`, `«def:root_boxes»`). Both projects use the standard three only.
5. Capture time, a clean rebuild of the blueprint library (`lake build RokickiBlueprint` /
   `lake build Contents`, dependencies built), timing lock held, one run each:

   | Project | before (`fad89488`) | after (`ae0b92b5`) | load average (1 min) |
   |---|---|---|---|
   | Rokicki | 44.3 s | 37.4 s | 18.0 / 8.4 |
   | Noperthedron | 50.3 s | 36.5 s | 15.7 / 13.1 |

   The difference is machine noise; measured directly in each project's environment the walk over
   every node's declarations (82 Rokicki, 126 Noperthedron) takes 0.24 ms and 0.33 ms the first
   time and 0.04 ms and 0.06 ms memoised (`collectAxioms` alone 0.21 ms and 0.27 ms), because Lean
   answers imported declarations from their modules' axiom tables.
6. IDEiL: the `nodeview` flow (`tests/gui/nodeview_flow.py`, `t1b_web_nodeview.txt`) keeps three
   Axioms-row expects when the site has the row; `T1B_NODEVIEW_PROJECTS="/tmp/rok5-bp8
   /tmp/noper5-bp8" bash tests/gui/t1b.sh /tmp/bp8-t1b nodeview` PASS, 22 expects each (19 + 3).
   On the shared sites (built at `fad89488`) the row is absent (0 views), so the steps drop there
   until BP13 moves the pins. Captures `docs/qa/round8/bp8/`.
7. Fork: `feat/declaration-axioms` merged into `sbs` (`1bb4bd56`, tree equal to the branch);
   pushed `feat/declaration-axioms` and `sbs` to `origin` only. Pins not moved (BP13).
8. Gate: `lake build --wfail` and the test executables; `bash scripts/qa.sh --quick` → QA PASS
   (590 s). Main (`claude/ideil-research-scope-az6yia`) merged; rebuilt with `--wfail` including the
   test executables; `nodeview` flow PASS again (22 expects each); quick gate repeated (the merge
   touched `docs/FEATURES.md`) → QA PASS (323 s; `unit` passed on retry after the timing check
   "50k first frame < 150 ms" failed under load).
9. Cleaned up: the fork worktree `.worktrees/declaration-axioms` and its `_out/declaration-axioms`
   removed (the branch stays, merged and pushed); `/tmp/rok5-bp8`, `/tmp/noper5-bp8` removed.

## Not run here (for the end batch)

- `bash scripts/accept.sh`; the node view's tags ("sorry", "extra axiom", "trusts compiled code")
  in a real browser (the real sites have the standard axioms only; the fixture covers the
  markup); the shared sites and pins (BP13).
