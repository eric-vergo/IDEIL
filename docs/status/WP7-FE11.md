# WP7-FE11 status: the sub-point primitive

Branch `wt-fe11` (worktree `/Users/eric/Github/IDEIL-wt-fe11`), cut from main `a8f42d91` (FE9 merged). Model: Opus.
Spec: `docs/PLAN-7.md` §3.1 FE11 and the task brief (the theme designer's `ChromeOp.translate`; LeAnTeX's display
list, `/Users/eric/Github/LeAnTeX/docs/display-list.md`).

## Plan

1. `ChromeOp` (`Ideil/Term/Screen.lean`): signed sub-point operations in hundredths of a point: `rule`, `glyph`,
   `tile` (a block of the canvas at a sub-point origin, clipped like any op), `shift` (any op drawn moved by a
   sub-point offset); `ChromeOp.bounds`, `ChromeOp.translateSub`, `ChromeOp.translate` over every constructor.
2. Backend fields (`IdeilGui/Backend.lean`), `Render.drawChrome`, the stub's log lines, the raylib backend.
3. C: the op store's fields signed 32 bits (`c/ideil_gui_px.c`), the shift applied to the next op, rule and glyph
   drawing at device pixels (`c/ideil_gui_subpt.c`, new), the canvas block at a sub-point origin
   (`c/ideil_gui_tiles.c`), glyph faces from font files (`c/ideil_gui_uitext.c` key, a constant in
   `c/ideil_gui_ct.m`).
4. Tests: `LeanTests/SubPoint.lean` (stub log of each op, translate per constructor with a constructor count
   taken from the environment, bounds); one golden: a tile at a half-point offset at 2x.
5. Docs: decision file, FEATURES row, PURITY rows, architecture chapter, API pages; gate; main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | `afc6edc1` | worktree set up; status file |
| 1 | `be5cf617` | `ChromeOp.rule`, `glyph`, `tile`, `shift`; `bounds`, `translateSub`, `translate`; backend fields, stub lines, raylib; C (store fields signed, kinds 10-13 in `c/ideil_gui_px.c`, drawing in `c/ideil_gui_tiles.c`, faces 3-31); `LeanTests/SubPoint.lean` |
| 2 | `61733242` | the sample hook `IDEIL_GUI_SUBPT_SAMPLE` (`IdeilGui.Render.subPointSample`), the golden run in `tests/gui/golden.sh`; FEATURES rows; decision file; Term chapter |
| 3 | `a2b26467` | the new golden `half_tile` (its own commit) |
| 4 | `5d70da14` | API pages, Non-Lean chapter |
| 5 | `33f5e6f5`, `…` | status; the two test hooks in the environment guide, manual coverage row (docs gate) |
| 6 | `2737f2c4` | main (FE9b, BP3, TR9) merged: ledgers keep both blocks |
| 7 | `aa9bdf54` | `IDEIL_GUI_TILE_SHIFT`, `IDEIL_GUI_SUBPT_SAMPLE` became hooks of TR9's table (`guiTileShift`, `guiSubptSample`): the product binary holds neither name (`product-check.sh static` PASS, 18 hook names) |
| 8 | (merge) | main (EN2) merged: FEATURES keeps both blocks; the gate on that head |

## Evidence so far

- Stub suite: `gui stub: 3797 passed, 0 failed` (before the sample check was added; 3798 checks after). Planted
  fault: the `tile` sample removed from `LeanTests/SubPoint.lean` → `FAIL: translate: a sample of every constructor
  of ChromeOp`, restored.
- `scripts/gui-regress.sh --no-idle` (golden flow watched): PASS; the nine existing goldens 0 px; `half_tile` 0 px
  against its reference. Raw 2x shots: the editor tile is the unshifted one moved by exactly one device pixel
  (3,646,346 of 3,646,928 pixels equal; 67,944 differ at 0 px offset); rules on exact device rows.

- Merged head: stub suite `gui stub: 3842 passed, 0 failed`; `scripts/gui-regress.sh --no-idle` PASS (golden flow
  watched; ten goldens at 0 px, `half_tile` among them).

## Gate

- Build: `lake build --wfail` and `ideil-gui`, `ideil-gui-product`, `ideil-gui-test`, `ideil-test`,
  `ideil-engine-test` on the final merged head.
- `bash scripts/qa.sh --quick` on the final merged head (main with EN2), load average 11 to 28:
  `QA PASS (quick, 663s)`, every stage ok; retried and passed alone: `unit` (2 MB paste timing), `gui-test`
  (R6M2 keystroke-frame timing), `gui-test-home` (time cap), `engine-unit` (B6 evalScratch). The same stages
  passed without retry on the first head (`QA PASS (quick, 205s)`).
- Not run (end batch): `scripts/accept.sh`, the full `gui-smoke.sh`, the product launch check, idle CPU.
