# WP6-D3b status: the Architecture part's user-interface and GUI-shell chapters

2026-11-12, Opus agent; no subagent used. Branch `wt-d3b` (worktree `/Users/eric/Github/IDEIL-wt-d3b`),
cut from main `d18c977`; main merged three times (C2c's style pass; `e5563c0` with D4's API reference;
`575b419` with F3). `.lake` and `manual/.lake` APFS clones of the main
checkout's.

## What landed

| Part | Where |
|---|---|
| 14 chapters (the two placeholders rewritten, 12 new), each with `htmlSplit := .never` | `manual/Manual/Architecture/Ui*.lean`, `Gui*.lean` |
| 27 Lean examples, every one an `#eval` whose output is checked (`leanOutput`); all pure (state, events and the reducer, layout, rendering to rows of text, the hit map, the view model, themes, the display map, the GUI's decoders, render plan, menu encoding and script parser); none reaches an `@[extern]` | the chapters |
| Module mapping gate now covers **every** module: `gated` is always true in `scripts/docs-coverage.sh` (header and `docs-build.sh` header updated); mutation-checked with a scratch `Ideil/UI/Zzz.lean` (FAIL, then removed) | `scripts/docs-coverage.sh`, `scripts/docs-build.sh` |
| The Architecture part page: imports and `{include}`s of the new chapters in place of the two placeholder lines (so the order goes up the stack: UI chapters, GUI chapters, then The Test System), and two cards (UI, GUI) that the part page lacked | `manual/Manual/Architecture.lean` |
| Overview: the layer list points at the specific UI/GUI chapters; the closing "placeholders" sentence replaced. Testing: "all GUI suites take a lock" corrected (background instances take none), the named-targets reference points at its new section | `Overview.lean`, `Testing.lean` |
| Module mentions in the new chapters use `{api}` (235 converted); API pages regenerated (`bash scripts/api-coverage.sh --update`: module pages link back to the new chapters) | chapters, `manual/Manual/Api/` |
| Read-through captures, 15 pages × light/dark | `docs/qa/round7/d3b/` (force-added) |

## Chapters

| # | Chapter (tag) | File | Words (prose, approx.) | Examples (checked) |
|---|---|---|---|---|
| 2.12 | The User Interface (`arch-ui`), the part's map | `Ui.lean` | 910 | 1 (1) |
| 2.13 | State and Events (`arch-ui-state`) | `UiState.lean` | 1810 | 3 (3) |
| 2.14 | The Reducer and Commands (`arch-ui-reducer`) | `UiReducer.lean` | 2070 | 2 (2) |
| 2.15 | Editing and Navigation (`arch-ui-editing`) | `UiEditing.lean` | 1960 | 4 (4) |
| 2.16 | Around the Editor (`arch-ui-workspace`): panel, tree, git, search, terminal, special tabs, workspace, blueprint | `UiWorkspace.lean` | 2040 | 3 (3) |
| 2.17 | Layout and Cell Views (`arch-ui-views`) | `UiViews.lean` | 1490 | 2 (2) |
| 2.18 | Pixel Chrome and Hit Testing (`arch-ui-chrome`), incl. view models and how to convert a surface | `UiChrome.lean` | 2170 | 2 (2) |
| 2.19 | Themes (`arch-ui-themes`) | `UiThemes.lean` | 1110 | 2 (2) |
| 2.20 | Math Preview (`arch-ui-math`) | `UiMath.lean` | 1380 | 2 (2) |
| 2.21 | The Shell Loop and the Engine Bridge (`arch-ui-shell`) | `UiShell.lean` | 1790 | 1 (1) |
| 2.22 | The GUI Shell (`arch-gui`): backend, threads, frame loop, live resize, launch and bundle | `Gui.lean` | 1640 | — |
| 2.23 | GUI Rendering and Input (`arch-gui-render`) | `GuiRender.lean` | 1280 | 3 (3) |
| 2.24 | Web Tabs and Native Integration (`arch-gui-native`): menus, dialogs, web tabs, link rules, math renderer | `GuiWeb.lean` | 1390 | 1 (1) |
| 2.25 | Testing the GUI (`arch-gui-testing`) | `GuiTesting.lean` | 1000 | 1 (1) |

About 22 000 words. The proposed split of the brief was followed, with the feature chapters split in
two (editing/navigation; everything around the editor) and the shell loop and bridge as the UI part's
last chapter. "Panels, Tabs and the Workspace" was retitled "Around the Editor": a comma in a title
makes the page's URL `Panels___-…` (D3a's finding). Diagrams are plain text (≤ 66 columns), example
lines ≤ 60 columns (Verso's code linter), outputs fit the text column (checked by the capture script:
no overflowing `pre` on any of the 15 pages).

## Coverage

`bash scripts/docs-coverage.sh`: modules described by the Architecture part — Ideil.Core 12/12,
Ideil.Edit 7/7, Ideil.Engine 19/19, Ideil.Kernel 3/3, Ideil.Lang 15/15, Ideil.Project 21/21,
Ideil.Rt 9/9, Ideil.Term 8/8, **Ideil.UI 166/166, IdeilGui 15/15, roots (`Main`, `Ideil`) 2/2;
total 277/277, all gated** (was 93/93 gated + 15/183 report-only). FEATURES rows 693/693, `IDEIL_*`
89/89. `api-coverage.sh`: PASS (277 modules).

## Acceptance

| Check | Result |
|---|---|
| `bash scripts/docs-build.sh` (final tree, under `scripts/crashpad_off.py`) | PASS, no warnings: 359 pages, 79 MB, coverage PASS (277/277 gated) |
| `bash scripts/api-coverage.sh` | PASS |
| `bash scripts/accept.sh` (on `ec0b238`, before the last merge of main) | **ACCEPT PASS (13 checks)**, wall 392 s: build, qa (QA PASS 151 s), pty (225 OK), engine (301), docs-bundle, gui-smoke, gui-regress (golden PASS), mac-free, bundle-test, menu-check, mac-locked, idle-cpu (0 %), crashdump (0 new). The first run failed only `qa` → `brand` (a bare `Ideil` in the new header of `docs-coverage.sh`), fixed |
| after merging main (F3, `575b419`; no conflict but the night log) | docs-build PASS again (359 pages), api-coverage PASS; accept.sh not re-run (F3's own run passed) |

## Read-through

The 15 pages (part page and the 14 chapters) rendered by headless Chromium (Playwright from
`tests/harness/node_modules`) at 1280 × 900 in light and dark; a script also reported every `pre`
whose content is wider than its box. Fixed from it: two example outputs (Find's matches, the theme
row) that ran past the column, now one result per line. Diagrams and definition lists read correctly
in both schemes.

## Things in the code that contradicted the docs (found while writing)

1. `docs/decisions/WP6-M2-renderer.md` ("the setting stays off by default") vs the code: the math
   preview is on by default (`State.mathPreviewDefault := true`, `docs/decisions/WP6-F1-math-default.md`).
   The chapter follows the code.
2. The Test System chapter said "All GUI suites take a lock"; since parallel tests, scripted runs are
   background instances and take none. Corrected (one sentence, and the intro's "under a lock").
3. The `ideil` main loop does not rely on `VTIME=1` reads as the tick, as `Ideil/UI/App.lean`'s module
   docstring says: it polls standard input and the terminal panel's pty with a 100 ms timeout
   (`Ideil.Rt.poll`), reads with one `read(2)`, and flushes a lone Esc after 50 ms of silence.
4. `IdeilGui.plan` repaints the unchanged left and right neighbours of every changed run (glyph ink
   overhang); neither `IdeilGui/Render.lean`'s module docstring nor `plan`'s says so (the chapter
   shows it in an example).
5. `docs/decisions/WP6-B5-view-models.md` is accurate against the code (Find and Help are the only
   view-model surfaces; the hit map's layer order is as listed).

## Docstring errors for the fix package (production code untouched)

- `Ideil/UI/Update.lean`, `State.updateCore`: "Focus and app messages have no handler yet" — app
  messages have a long handler chain (and focus events are used by the update hooks).
- `Ideil/UI/Update.lean`, module docstring "Key dispatch, in order": misses that an open dialog takes
  every key first, the terminal panel / scratchpad / pop-ups / find bar stages of `dispatchKey`, the
  special tabs' keys and `macTextKey` before the key map.
- `Ideil/UI/App.lean`, module docstring: "Each stdin read returns within 100 ms (`VTIME=1`)" (see 3).
- `IdeilGui/Render.lean`: the neighbour repaint (see 4).

## Not done / notes

- No app screenshots (none needed); `scripts/docs-shots.sh` not run.
- `manual/Manual/Architecture.lean`: besides the include lines (inserted in place, not appended, so the
  chapters stay in stack order) two cards were added to the part page; D4 does not edit this file.
- Crash dumps: one new dump appeared during this package,
  `~/Library/Application Support/Code/Crashpad/completed/04ddb893-5ba7-4278-b391-030978d4cafc.dmp`
  (98 KB, 01:55, before any docs build of this package; probably a scratch `lake env lean` run outside
  `crashpad_off.py`). Not deleted; listed for the overseer. Every docs and API build ran under
  `scripts/crashpad_off.py`.
