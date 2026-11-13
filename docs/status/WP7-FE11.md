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
| 0 | (this commit) | worktree set up; status file |
