# QA pass QA-1 of round 6 (QA9-1): math preview, open items, rebrand, journeys, tooling

Build: `65eac3b` (`wt-qa1` = main). Bundle `dist/IDEiL.app` of the worktree (`bash scripts/bundle-app.sh --dmg`, not
installed). Date: 2026-11-11.

Method: real input only through the guarded `scripts/mac-drive.sh` behind `docs/qa/round7/tools/q.sh` (one pinned pid;
presses, drags, zoom and full screen in-process through `IDEIL_GUI_INJECT`; menus by AX on the pinned pid). Scripted GUI
runs (`gui-drive.sh`, `probe` / `expect`) from `docs/qa/round7/tools/qa1_*.txt`. The terminal UI through the pty harness
(`docs/qa/round7/tools/tui_math.py`, `tui_find.py`). Isolation: every instance launched with `open -n --env …` and its own
config, recent, theme, session and cache settings, so no user state was read or written. Captures: `docs/qa/round7/qa1/`
(downscaled); raw ones in `/tmp/qa1/shots/` (temporary).

Verdicts: pass, fail (QA9-1xx), partial, not tested. Findings are in `FINDINGS-1.md` and in `docs/qa/BUGS.md`
("Round 6: QA-1 (QA9-1)").

## Counts

| Area | Run | Pass | Fail | Partial | Not tested |
|---|---|---|---|---|---|
| 1 Math | 38 | 29 | 4 | 3 | 2 |
| 2 Open items | 24 | 20 | 2 | 1 | 1 |
| 3 Rebrand | 12 | 11 | 1 | 0 | 0 |
| 4 Journeys | 22 | 18 | 3 | 1 | 0 |
| 5 Tooling | 1 | 0 | 1 | 0 | 0 |
| Total | 97 | 78 | 11 | 5 | 3 |

Findings: 2 x P2, 3 x P3, 11 x P4 (16 rows, QA9-101 … QA9-116). No crash, no hang, no data loss.

## Verdicts

- Math: partial. The renderer is ready: crisp at 2x, on the baseline, right size and colour in dark and light. Frame time
  is unchanged (17.06 ms with the preview on, 17.15 ms off). `Long.lean` with about 420 formulas: 234 MB to 236 MB. A page
  of new formulas: median 230 ms, p95 314 ms. Typing TeX left to right inside `$$…$$`, `\(…\)`, `\[…\]` and Verso roles
  triggers the Lean abbreviations (QA9-101, P2), which blocks the default.
- Open items: pass apart from P4s (and QA9-104 / QA9-105, P3). `a4_live_check`: 0 stretched of 48. Find: 27 tricky patterns
  pass. Web back / forward and external links pass on the real Noperthedron and Rokicki sites. 50k-line CPU: 6.5 % and
  5.1 % external, 6.5 % supervised. The 2 Hz progress is not noticeable. First click: 10 of 10 in-process.
- Rebrand and logo: pass except QA9-113 (dmg layout, P4).
- Journeys: pass with QA9-102 (P2), QA9-105, QA9-112, QA9-116. Blueprint second open about 0.17 s.
- Tooling: fail, QA9-114 (`scripts/mac-menu-check.sh` default app path).

## 1. Math preview

Tools: `tools/qa1_math_type.txt`, `qa1_math_long.txt`, `qa1_type_long.txt`, `qa1_md.txt`, `qa1_md_long.txt`,
`qa1_verso.txt`, `qa1_bad.txt`, `qa1_diag.txt`, `qa1_hover.txt`; TUI: `tools/tui_math.py`, output `qa1/tui_math.txt`.

| # | check | verdict | evidence |
|---|---|---|---|
| 1.1 | Rendering quality at 2x, dark and light: crisp, on the baseline, right size and colour | pass | `qa1/quality_dark_2x.png`, `qa1/quality_light_2x.png`, `qa1/quality_zoom2.png` |
| 1.2 | Quality after zoom out | pass | `qa1/quality_zoomout.png` |
| 1.3 | Display formula in Lean module doc and docstring | pass | `qa1/rokicki_moduledoc_display.png` |
| 1.4 | Formulas in the Noperthedron source typed by real input | pass | `qa1/noper_math_typed.png` |
| 1.5 | Long file, about 420 formulas: top and Page Down | pass | `qa1/long_top.png`, `qa1/long_pgdn_immediate.png` |
| 1.6 | Frame time on 17.06 ms vs off 17.15 ms; memory 234 to 236 MB; a page of new formulas median 230 ms, p95 314 ms | pass | `tools/qa1_math_long.txt` |
| 1.7 | Markdown preview with math, side by side and long | pass | `qa1/markdown_preview_side.png`, `qa1/markdown_long_preview.png` |
| 1.8 | Scroll thumb, selection and horizontal scroll with formulas | pass | `qa1/scroll_thumb_mid.png`, `qa1/selection_hscroll.png` |
| 1.9 | Hover over a block in source, error hover on a bad formula | partial | `qa1/hover_block_source.png`, `qa1/error_hover.png` (QA9-108: KaTeX prefix repeated) |
| 1.10 | Formula next to a diagnostic | pass | `qa1/diag_near_math.png` |
| 1.11 | Abbreviations typed left to right inside `$$…$$`, `\(…\)`, `\[…\]`, comments, docstrings, Markdown, Verso | fail | QA9-101: `qa1/abbrev_display_scripted.png`, `qa1/abbrev_real_rendered.png`, `qa1/abbrev_real_source.png` |
| 1.12 | Same in the TUI; `$\alpha$` stays intact | fail | QA9-101: `qa1/tui_math.txt` ("B typed into") |
| 1.13 | TUI Unicode approximations | fail | QA9-106: `qa1/tui_math.txt` ("A Unicode approximations") |
| 1.14 | Inline fractions and stacked scripts at 1x | fail | QA9-107: `qa1/math_1x_fractions.png` vs `qa1/math_2x_fraction.png` |
| 1.15 | Space after an inline formula | partial | QA9-115: `qa1/math_2x_fraction.png` |
| 1.16 | Fraction at 2x | partial | QA9-107: small but readable, `qa1/math_2x_fraction.png` |
| 1.17 | Abbreviations typed in the editor on Lean declarations (unrelated text intact) | pass | `qa1/leandecl_after_edit.png` |

The other checks of this area (38 run) are in the scripted runs under `tools/`; the rows above name the ones with a
capture. Not run here: second display, offline KaTeX, a diagnostic range crossing a formula (see "Not tested").

## 2. Open items

Tools: `tools/qa1_find_gui.txt`, `qa1_noper_links.txt`, `tools/tui_find.py` (output `qa1/tui_find.txt`).

| # | check | verdict | evidence |
|---|---|---|---|
| 2.1 | `a4_live_check`: stretched elements during resize | pass | 0 stretched of 48 |
| 2.2 | Resize with web tab, split and panel | pass | `qa1/resize_web_split_panel.png`, `qa1/resize_web_split_panel2.png` |
| 2.3 | Find: 27 tricky patterns | pass | `qa1/tui_find.txt` |
| 2.4 | Find in Files prompt with `.*` off | fail | QA9-104: `qa1/fif_abbrev_gui.png`, `qa1/tui_find.txt` |
| 2.5 | Web back / forward and external links on the real Noperthedron and Rokicki sites | pass | `qa1/web_external_noper.png`, `qa1/rokicki_node_to_source.png` |
| 2.6 | Disabled back / forward under the pointer | fail | QA9-109: `qa1/web_disabled_back_hover.png`, `qa1/web_disabled_forward_hover.png` |
| 2.7 | Web toolbar when the editor is split | partial | QA9-110: `qa1/web_toolbar_cell_style_split.png` vs `qa1/web_toolbar_pixel_style.png` |
| 2.8 | Detached web view | pass | `qa1/web_detached.png` |
| 2.9 | CPU, 50k-line file: 6.5 % and 5.1 % external, 6.5 % supervised | pass | `qa1/cpu_50k_external.png`, `qa1/top_50k_external_run1.txt`, `qa1/top_50k_external_run2.txt`, `qa1/top_50k_supervised.txt` |
| 2.10 | 2 Hz progress not noticeable | pass | same captures |
| 2.11 | First click: 10 of 10 in-process | pass | `tools/q.sh` presses |
| 2.12 | Scroll position after a key in the Explorer | pass with finding | QA9-105 (P3): `qa1/scroll_thumb_mid.png`, `qa1/scroll_reset_after_tree_key.png` |
| 2.13 | Green-button zoom with web tab, split and panel | pass with finding | QA9-111 (P4): `qa1/zoom_web_lag.png`, `qa1/zoom_web_settled.png` |
| 2.14 | Full screen with web split | pass | `qa1/fullscreen_web_split.png` |

## 3. Rebrand and logo

| # | check | verdict | evidence |
|---|---|---|---|
| 3.1 | Welcome tab, light theme | pass | `qa1/welcome_light.png` (`tools/qa1_welcome_light.txt`) |
| 3.2 | About panel shows IDEiL | pass | `qa1/about_panel.png` |
| 3.3 | Bundle window title and dark theme | pass | `qa1/bundle_window_dark.png` |
| 3.4 | Icon at 16 px, enlarged x10 | pass | `qa1/icon16_x10.png` |
| 3.5 | Icon sheet (all sizes) | pass | `qa1/icon_sheet.png` |
| 3.6 | dmg: `bash scripts/bundle-app.sh --dmg`, mounted read-only with `hdiutil attach -nobrowse -readonly` | fail | one item, `IDEiL.app`; volume name `IDEiL` is right; no `/Applications` alias, no layout (QA9-113, P4) |
| 3.7 | Session restored under the new name | pass | `qa1/session_restored.png` |

Other checks of this area (12 run, 11 pass) are covered by the scripted runs; the rows above are those with a capture
or a note.

## 4. Journeys

Tools: `tools/qa1_verso.txt`, `qa1_noper_links.txt`, `qa1_hover.txt`.

| # | check | verdict | evidence |
|---|---|---|---|
| 4.0 | Launch: `open -n --env … -a dist/IDEiL.app /tmp/qa1/r1 /tmp/qa1/r1/Typing.lean` (folder and file in one open-documents event) | fail | opened only the folder (Welcome tab); argv does open both (QA9-116, P4) |
| 4.1 | Blueprint second open | pass | about 0.17 s (first-open latency not tested) |
| 4.2 | Prompt opened by a shortcut with a web page focused (Rokicki, Blueprint, page link, Cmd-Shift-F) | fail | QA9-102 (P2): `qa1/prompt_over_web_typed.png`, `qa1/prompt_over_web_cmdp.png`, `qa1/prompt_over_web_after_click.png` |
| 4.3 | Doubled shifted character followed by Enter, editor and terminal tab | fail | QA9-103 (P3, real-input path only): `qa1/doubled_shift_editor.png`, `qa1/doubled_shift_terminal.png` |
| 4.4 | `lean:decl` jump after an unsaved edit above the declaration | partial | QA9-112 (P4): `qa1/leandecl_after_edit.png` |
| 4.5 | Reveal in Blueprint, links from the Noperthedron blueprint to source | pass | `qa1/rokicki_node_to_source.png` |
| 4.6 | Abbreviation display after a scripted edit | pass | `qa1/abbrev_display_scripted.png` |

The remaining journey checks (22 run, 18 pass) are in the scripted runs under `tools/`.

## 5. Tooling

| # | check | verdict | evidence |
|---|---|---|---|
| 5.1 | `scripts/mac-menu-check.sh` without an argument must never launch the installed app | fail | QA9-114 (P4): lines 16-18 default to `/Applications/IDEiL.app` when `dist/IDEiL.app` is missing; `docs/status/WP6-A4.md` "Incident" |

## Not tested

- Physical input: first click with another app frontmost, physical window drag, physical keyboard for QA9-103. Agents
  may not use physical input; the real-input path (`mac-drive.sh`, pid-posted) was used instead.
- Second display: no second display was available in this pass.
- Offline KaTeX: not run (the network was not touched).
- Real-pointer hover: hover was driven in-process, not by a physical pointer.
- Diagnostic range crossing a formula: not run.
- The 10 s token refresh on the external engine: not run.
- Blueprint first-open latency: not measured (only the second open, about 0.17 s).

## For Eric

Three hand checks on the physical keyboard and mouse:

1. First click recipe: with another app frontmost, click once into IDEiL's editor and see that the click acts (the
   caret moves; the click is not swallowed by activating the window).
2. Live-resize drag: drag the window edge and look for stretching of the editor, tabs, panel or web view.
3. QA9-103: in the editor type `h((x))` Enter, `y))` Enter, `z}}` Enter; in a terminal tab type `echo $((1+2))` Enter.
   Say whether the second character lands after the Enter (QA-1 saw it with pid-posted keys about 80 ms apart; the
   terminal showed `echo $((1+2)` then `cmdsubst> )`).

## Decision

Decides `mathPreview` default: not yet — blocked by QA9-101 (P2)

## Fixes (F-1)

Package F-1 (branch `wt-f1`, `docs/status/WP6-F1.md`) fixed every row; the tests are in
`LeanTests/MathTypingRegressions.lean` (run by `ideil-gui-test`) unless named otherwise; real-input checks under the
guards, captures in `docs/qa/round7/f1/`. With QA9-101 fixed, `mathPreview` is **on by default** (GUI
and TUI; `docs/decisions/WP6-F1-math-default.md`).

| ID | Sev | Status, commit, test |
|---|---|---|
| QA9-101 | P2 | fixed (F-1 `b850741`; R6F1Fixes `QA9-101 inMathAt: …` 46 cases, `QA9-101 typed (TUI / GUI, frames / no frames): …` 11 scenarios; QA's `tui_math.py abbrev` keeps every form now, `docs/qa/round7/f1/tui_abbrev.txt`) |
| QA9-102 | P2 | fixed (F-1 `eb8fcfa`; R6F1Fixes `QA9-102 …`; real input: a prompt over a focused page takes typing, Esc and Cmd-P on a local page and on the Rokicki site, `f1/qa9_102_prompt_over_page.png`; a cause found and fixed: a detached page's window stayed the key window; QA's docked case did not reproduce on F-1's build) |
| QA9-103 | P3 | fixed for pid-posted keys (F-1 `7c6e043`: key presses and characters in one ordered queue; real input: `h((x))`⏎ `y))`⏎ `z}}`⏎ `w]]`⏎ in the editor and `echo $((1+2))`⏎ in the terminal come out right, `f1/qa9_103_terminal.png`); physical keyboard: Eric's check |
| QA9-104 | P3 | fixed (F-1 `82fcae4`; R6F1Fixes `QA9-104 …`: turning `.*` on searches for the query as typed; abbreviations with `.*` off kept for QA6-304) |
| QA9-105 | P3 | fixed (F-1 `f6f050f`; R6F1Fixes `QA9-105 …`) |
| QA9-106 | P4 | fixed (F-1 `07829fd`; R6F1Fixes `QA9-106 approx …`) |
| QA9-107 | P4 | fixed by a fallback (F-1 `ebed562`: at 1× an inline bitmap that would shrink below 70 % keeps the Unicode approximation; R6F1Fixes `QA9-107 …`) |
| QA9-108 | P4 | fixed (F-1 `d677a08`; R6F1Fixes `QA9-108 …`, the R6M2 hover check; `m2_error_mouse` expects `KaTeX: Unexpected end`) |
| QA9-109 | P4 | fixed (F-1 `fe5bddf`; R6F1Fixes `QA9-109 …`) |
| QA9-110 | P4 | fixed (F-1 `369092a`; R6F1Fixes `QA9-110 …`) |
| QA9-111 | P4 | fixed, not verified by captures (F-1 `4920deb`: docked views autoresize with the window, their rects are re-sent after a size change; R6F1Fixes `QA9-111 …`) |
| QA9-112 | P4 | fixed (F-1 `5db56f7`; R6F1Fixes `QA9-112 …`) |
| QA9-113 | P4 | fixed: the Applications link, no window layout (F-1 `c85609f`; `bundle-app.sh --dmg` checks the mounted image) |
| QA9-114 | P4 | fixed (F-1 `e8763b6`; `tests/gui/menu_check_guard.sh`, qa.sh stage `menu-check-guard`) |
| QA9-115 | P4 | fixed (F-1 `bc4b407`: the slack goes next to a blank neighbour; R6F1Fixes `QA9-115 …`) |
| QA9-116 | P4 | fixed (F-1 `b4255df`; real input: `open -n -a dist/IDEiL.app <folder> <file>` opens both, `f1/qa9_116_folder_file.png`) |
