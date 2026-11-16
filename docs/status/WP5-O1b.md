# WP5-O1b status: merge the scanner's declarations into the engine outline

Branch `wt-o1b`. Design: decision 9 in `docs/decisions/WP5-O1-outline.md` (overseer decision: merge).

## Finding

Lean 4.35.0's server (`lake serve`, Mathlib v4.35.0) omits both of these from
`textDocument/documentSymbol`: Mathlib `lemma`s and the declarations inside `mutual … end`.
Checked on a probe file importing `Mathlib.Logic.Function.Basic` and `Mathlib.Tactic.Lemma`:
`theorem thmB` and `def after` are listed, while `lemma lemA`, `/-- doc -/ @[simp] lemma lemC`,
and the `mutual` defs `even` and `odd` are not. The probe ran in the Mathlib workspace
`/tmp/rok5-mod`; the preflight project `/tmp/ideil-preflight-mathlib` exists but was not needed.

## Done

- `Outline.mergeLean eng syn (byLine := true)` (`Ideil/UI/OutlineLean.lean`) merges the scanner's
  declarations into the engine's rows:
  - the engine's rows are kept as they are;
  - a scanner declaration is added only when no engine declaration has its name line, or its
    name and start line;
  - added rows go in source order, with depth taken from the innermost enclosing engine
    namespace or section;
  - scanner namespaces and sections are never added.
- `RunNav.engineOutline` applies the merge to every non-empty engine answer on a Lean tab, and
  Ctrl-T lists the merged outline. The scanner rows come from the shown syntactic outline when it
  is for the current `editGen`, otherwise from a fresh scan. An answer for an older `editGen` adds
  only the names the answer lacks.
- Tests:
  - `LeanTests/LeanOutline.lean`: 11 new `O1b` checks covering `mutual`, `lemma` (in a
    namespace, a section and at the top level), depth from the engine rows, no duplicates
    (an identical answer, an instance name, a range starting at `open … in`), stale answers,
    the state (no flicker, an older answer) and Ctrl-T. The existing "different answer"
    check now expects the merge.
  - `LeanTests/Unit.lean` "outline lists symbols indented": its made-up answer omits `def a`,
    which is now merged in.
  - Scenario `95_outline_external` now expects `even` and `odd` to stay after the answer. The
    comments of `tests/gui/outline_external_mouse.txt` and `tests/fixtures/oldtc/Oldtc/Slow.lean`
    are updated, keeping the fixture's line count.

## Test results (worktree)

- `lake build --wfail` (default targets, `ideil-gui-test`, `ideil-test`): built.
- `scripts/qa.sh`:
  - unit 1073/0, gui stub 1802/0 (was 1791), engine-unit 303/0;
  - pty: 209 tests, 1 failure, `FA_QA6-A06_check_badge_tab_switch`. It is a timeout under load
    (load average 11–14 from another agent's builds) and passed 3 of 3 times when rerun alone.
  - An earlier run failed 4 pty tests. That run had `IDEIL_CONFIG=/tmp/ideil-o1b` exported, which
    overrides the harness's own `IDEIL_CONFIG=off` default, so the palette's recently-used list
    leaked between tests. The scripts isolate the config themselves.
- `tests/engine/run.sh`: `engine tests: 292 passed, 0 failed` (`SKIP mathlib --def`, as before).
- `scripts/gui-smoke.sh`: PASS, 110 shots, no SKIP. In `outline_external_engine.png` the engine
  is idle (`external ✓`) and the OUTLINE still shows `{} Slow`, `ƒ even`, `ƒ odd`, `ƒ after`.
- `scripts/gui-regress.sh`: `idle-cpu: PASS`, `gui-regress: PASS`.
