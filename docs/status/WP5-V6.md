# WP5-V6 status: the remaining cell surfaces on the pixel layer (VS Code 1.145.2, Dark 2026)

Branch `wt-v6` (worktree `/Users/eric/Github/IDEIL-wt-v6`, cut from main `f8e67fd`, main `c72a60b` merged
at `87facff`). Rows: `docs/qa/round6/VISUAL.md` VIS-060…079; before (left) / after (right) images
`docs/qa/round6/v6/`. Decisions: `docs/decisions/WP5-V6-{infoview,panel,theme,popups,1x}.md`. Stub
checks: `LeanTests/CellPagesPixel.lean`. GUI scripts: `tests/gui/v6_infoview.txt`, `v6_pages.txt` (expect
steps), `v6_1x.txt` (gui-smoke, V6 section, with probes). Not merged, not pushed.

## Items of the brief

| # | Item | State |
|---|---|---|
| 1 | Cell pages → pixels | done: infoview body (VIS-060), Search / References tree, Sorries, Audit (062, 063), panel buttons incl. Cancel (064), scratchpad (065), terminal / build / scratchpad padding (066), image controls (067), colour picker (068), diff split / gutter / ruler (069), decl marks (070), input prompts (071), toasts (072), tooltips (073), theme editor under overlays (077). Partly: no checkerboard behind images; the theme editor's live sample stays the editor's cells; the tree's new-file / rename input stays the quick input (not inline); Build output stays monospace lines (as VS Code's Output view) with its error lines coloured; the Welcome tab (V4) verified; the web tab's find bar not re-checked (native) |
| 2 | Hover above-first | done (VIS-074) |
| 3 | No breadcrumbs on non-file tabs | done for the theme editor (VIS-061; Welcome since V5); the key reference is an overlay; there is no settings tab; the sorry tracker is a panel tab |
| 4 | Point-exact infoview / split | infoview done (VIS-076, checked at five zooms); the split ratio not done (still ≤ half a cell: the second group's strip and crumbs place by cell columns) |
| 5 | Tab strip scrollbar | done: draggable, fades (VIS-075) |
| 6 | Completeness sweep | see below |
| 7 | 1x | done: `IDEIL_GUI_SCALE=1`, checked, nothing to fix (VIS-078); `tests/gui/v6_1x.txt` with probes |
| + | Press without prior motion (overseer) | checked: hit tests use the press point; real-app check with `@!target` (no hover first) on a panel pill and a status item; stub checks per widget class (VIS-079) |

## Completeness sweep

Shots (scratch sweeps a–f, `v6_pages`, `v6_infoview`, the v3 states) of: the project, Find in Files
(prompt, results), Sorry Tracker, References, Scratchpad, Terminal, Build, Problems, Color Theme
editor (list, picker, under a pick), New File prompt, image tab, Compare With (pick, diff), Go to
Symbol, Open Recent, Welcome, Markdown preview message, Key Reference, Close / Quit dialogs,
Comparator audit, the find widget, the gear menu, the context / tab menus (v3 states), hover,
suggest (V5 script), toasts, tooltips; the activity bar, title toggles, panel pills and actions.
29 surfaces checked, 17 changed, still cell-drawn by design: the editor text, the terminal grid, the
infoview's code rows, the theme sample and the Build output text (all monospace content, as VS Code);
still not VS Code-like: the tree's inline input (a quick input), no image checkerboard. No ASCII
`[ Button ]` or text-glyph control is left in the GUI chrome (grep of the Px modules; the gutter's
`✓ ✗ ? ⟳` and the panels' `? ○ ✓ ✗` became codicons; the TUI keeps them).

## Timings (`ideil-gui-test`, 3 runs)

| Measure | Before (V5) | After |
|---|---|---|
| 50k-line frame, first | 307–315 ms | 305–320 ms (543 ops) |
| keystroke frame | 8–9 ms | 8 ms (163 ops, chrome 93) |
| chrome ops (87) | 2.4–2.6 ms | 2.4–2.6 ms |
| infoview, 200 hypotheses (composed frame) | — | 4.2–4.5 ms (133 chrome ops; the body's pixel ops 0.55–0.59 ms) |
| idle CPU | 0 % | see acceptance (gui-regress idle-cpu) |

## v3-shots / goldens

`tests/gui/golden.sh` on this state: only `v3_2_split_tabs` changed (52 px at the bottom right: the
toast's new close button); two runs identical; goldens regenerated with `--update-goldens` (only
that file changed). The other six states are pixel-identical to the goldens (V4/V5 regions stable).

## Acceptance (worktree `wt-v6` with main `c72a60b` merged)

| Check | Result |
|---|---|
| `lake build --wfail` (default + test exes, `ideil-gui`) | Build completed successfully |
| `bash scripts/qa.sh` | QA PASS (full, 537 s): unit 1074, gui stub 2207, engine-unit 303 passed 0 failed; purity, abbrev-sync, theme-sync ok; feature-coverage PASS; pty Ran 222, OK (skipped=4) |
| `bash tests/engine/run.sh` | engine tests: 298 passed, 0 failed |
| `bash scripts/home-leak-check.sh` ×3 | nothing written under HOME ×3 |
| `bash scripts/gui-regress.sh` | PASS (goldens PASS after the regeneration; idle-cpu 30 ms in 10 s, 0 %) |
| `bash scripts/mac-menu-check.sh` | PASS |
| `bash scripts/mac-smoke.sh` | MAC SMOKE PASS: gui-smoke PASS (632 s, complete: the V6 section and the t1b flows included), bundle-app --test OK, the bundle ships ideil-engine, mathlib-check PASS, rt-test, native-test |
| fallbacks (`v3_reference_mouse` + sweep a) | `IDEIL_UI_TEXT=stb`, `IDEIL_TITLEBAR=native`: all shots; `IDEIL_PX_CHROME=off`: runs (the cell GUI: all 11 sweep shots), the reference script stops at its first named target after `v3_3` (named targets exist only with pixel chrome, as before) |
| C files | `c/ideil_gui.h` 64, `c/ideil_gui.c` 98 lines (under 100; PURITY rows unchanged: no new file) |
