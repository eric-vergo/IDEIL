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

| Round | Shots | What was compared | Result |
|---|---|---|---|
| 0 (baseline) | `v3-shots.sh` on `ac60c74` | tab strip, card corners (8x), text (5x), status bar, panel header, activity bar, palette, menu, find, title row | VIS-001..025 written; the tab strip's active tab square with a doubled left edge, stair-stepped corners everywhere, stb text lighter than CoreText's, two title rows |
| 1 | the reference state, tabs (hover, close hover, first active), title (window capture), palette (no results, filtered, selection), tab menu, dialog, Light 2026, empty window | the same regions after the shader, CoreText, the connected tabs, the unified title bar | VIS-001..033 fixed or partly fixed; the traffic lights in IDEIL's row; Welcome and Problems in pixels |
| 2 | + a docked web page (split, toast, palette, menu), Problems with the engine on, the inactive window | F-12's hand-overs, the web toolbar, panel body colour | VIS-034..044; overlays never under a page |
| 3 | the reference state, tabs, Light 2026, palette, title, web | regressions after the merge of main `c366083` | the toolbar in pixels, rounded holes, the light strip colour |
| 4 | 1024 × 700 and 1920 × 1200 reference states, editor zoom +3 / −2, Problems, Welcome | sizes and zoom | no clipping or overlap; the `›` overflow marker crowds the split button at 1024 (VIS-045, S3) |

Side by side (IDEIL first, VS Code second, same region, labelled): `docs/qa/round6/v4/` — `00_tabs_before_after`
(V3 / V4 / VS Code), `01_tabs`, `02_title_left`, `03_title_right`, `04_activity`, `05_status_left`,
`06_status_right`, `07_panel_header`, `08_text_zoom`, `09_text_before_after`, `10_corner_zoom`; IDEIL only (no
such state on the reference capture): `11_window_v4`, `12_welcome_v4`, `13_problems_v4`, `14_web_overlays_v4`,
`15_palette_v4`, `16_light_v4`.

## Timings

| Measure | Before (`ac60c74`) | After |
|---|---|---|
| 50k-line GUI frame, 1440 × 900 @200 % (`V1Pixel.timing`, 3 runs) | first 309 ms, keystroke 8–9 ms (152 ops, chrome 79) | first 305–323 ms, keystroke 7–9 ms (161 ops, chrome 91) |
| idle CPU (gui-regress) | 30 ms / 10 s | see Acceptance |
| glyph rasterisation (CoreText, first frame) | — (stb atlases at load) | ≈ 150 glyphs once; nothing on a keystroke frame |

## Acceptance (on the state merged with main `c366083` (F-12), 2026-11-10)

| Check | Result |
|---|---|
| `lake build --wfail` (+ test exes, `ideil-gui`) | Build completed successfully |
| `bash scripts/qa.sh` | QA PASS (full, 486 s): unit 1074, gui stub 2093, engine-unit 303 passed 0 failed; purity, abbrev-sync, theme-sync ok; feature-coverage PASS; pty Ran 217, OK (skipped=4). (First run: all stages ok but `unit` 1 timing check, `50k first frame < 150 ms` at 169 ms under other agents' load; `ideil-test` alone right after: 122 ms) |
| `bash tests/engine/run.sh` | engine tests: 298 passed, 0 failed |
| `bash scripts/home-leak-check.sh` ×3 | nothing written under HOME ×3 |
| `bash scripts/gui-regress.sh` | PASS: v2_dark2026 editor-bg 1000‰, sidebar-bg 962‰, status-band 895‰, keyword-ink 96‰, darkplus-keyword 0‰, palette-bg 920‰, palette-sel 822‰, panel-pill 60‰; idle-cpu 20 ms in 10 s (0 %) |
| `bash scripts/mac-menu-check.sh` | PASS |
| `bash scripts/mac-smoke.sh` | MAC SMOKE PASS (gui-smoke PASS in 1584 s, bundle-app --test OK, bundle ships ideil-engine, mathlib-check PASS) |
| `bash scripts/purity-check.sh` | PASS (new: `c/ideil_gui_shape.c` 61, `_uitext.c` 94, `_monotext.c` 41, `_ct.m` 91, `_titlebar.m` 94; `_ui.c` 99, `_webview3.m` 86, `_webview4.m` 61) |
| feature coverage | PASS (613 rows) |
| theme-sync | OK (the generated `ThemeVsCode.lean` matches VS Code) |

## Reference states for T1 part 2 (golden images)

`bash scripts/v3-shots.sh` (unchanged script and states) on this branch. Stable from run to run (two runs on the final binary compared pixel by pixel, the table below):
`v3_1_project`, `v3_2_split_tabs`, `v3_3_problems`,
`v3_4_palette`, `v3_5_tab_menu`, `v3_6_find`, **except** two regions that carry the run's temporary folder
name (`/tmp/ideil-v3-review.XXXXXX`): the status bar's file path (left group, after the problem counts) and,
in `v3_0_empty`, the side bar's root header and the command center (`Welcome — ideil-v3-review.XXXXXX`):
mask them (or compare the tab strip, title row, side bar tree, panel, overlays only). The window counts as
focused in scripted runs (`ideil_gui_window_focused`), so the shell colour does not depend on what else is
on screen; the text cursor is drawn without blinking. The framebuffer shots do not contain the traffic
lights (native buttons): only window captures do.

| Shot (two runs, final binary) | pixels differing (> 8 per channel) | where (points) |
|---|---|---|
| `v3_1_project` | 3993 | 258–452 × 880–891: the status bar's file path (the temporary folder) |
| `v3_2_split_tabs`, `v3_3_problems`, `v3_4_palette`, `v3_5_tab_menu`, `v3_6_find` | 0 | — |
