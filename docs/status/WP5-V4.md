# WP5-V4 status: visual polish review (VS Code 1.145.2, Dark 2026)

Branch `wt-v4` (worktree `/Users/eric/Github/IDEIL-wt-v4`, cut from main `ac60c74`). Findings:
`docs/qa/round6/VISUAL.md`; side-by-side images `docs/qa/round6/v4/`. Decisions:
`docs/decisions/WP5-V4-rendering.md` (anti-aliased shapes, soft shadows),
`docs/decisions/WP5-V4-text.md` (CoreText text and icons), `docs/decisions/WP5-V4-titlebar.md` (one
title row). Not merged into main, not pushed. Resume: read the rounds below, continue at the first
open row of VISUAL.md.

## Method

- Reference: the running VS Code 1.145.2 window (`screencapture -l <id> -o -x`, never driven; an
  unfocused window showing tabs, the panel with the terminal, the status bar), its workbench CSS / JS
  and theme JSON for every state the capture does not show (side bar, quick pick, menus, find,
  dialogs, hover, notifications).
- IDEIL: `scripts/v3-shots.sh` (framebuffer PNGs) plus a native window capture right after each
  shot (to see the traffic lights / title bar), scripts for tabs (hover, close hover, first tab
  active), the title bar, the palette (no results, filtered, selection), a tab's menu, a dialog,
  Light 2026, the empty window; 1440 × 900 points at 2x.
- Comparison: crops of the same regions side by side at 1x–8x (`nearest`), pixel sampling of
  fills / borders / text ink rows and columns.

## Rounds

(filled in per round)

## Timings

(filled in)

## Acceptance

(filled in)
