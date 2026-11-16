# WP5-V3 status: chrome rebuild (VS Code 1.145.2, Dark 2026, floating panels)

Branch `wt-v3` (worktree `/Users/eric/Github/IDEIL-wt-v3`, cut from `51a798f`). Decision file:
`docs/decisions/WP5-V3-chrome.md`. Main 716f7d7 (B9) merged in a9bf824. Not merged into main, not pushed. Resume: continue from the first element
below that is not `done`.

## Elements (in commit order)

| # | Element | Status | Metric (source) | Commit |
|---|---|---|---|---|
| 0 | Composed layout: canvas tiles, cards, grid fit, points ↔ cells, cursor / images / web views at their tiles | done | cards 4 apart, title 32, activity 44 at x 4 (reference capture) | b261695 |
| 1 | Named targets (`Ideil/UI/PxTargets.lean`), script `@name` steps, targets file, `mac-drive.sh target/clicktarget/targets`, tile-aware `mac-drive.sh cell` | done | — | 6add415 |
| 2 | Status bar: `.packed`, left / right groups, hover background | done | items 22 in a 28 area, label margin 3 + padding 5, side padding 12, text 12, codicons 16, `statusBarItem.hoverBackground` (CSS `.statusbar-item-label`) | 6add415 |
| 3 | Tab strip: connected tabs, always shown, file icons, close on active / hover, dirty dot ↔ ×, dividers, overflow `‹ ›` (by tab, the cell strip's), split / more group actions, per-group strips, web tabs' globe | done | strip 32 (`EDITOR_TAB_HEIGHT.modernUI`), padding 8, icon 16 + 6, label 13, actions 28 (close 16 + 2 padding), tab widths rounded up to whole cells (≤ 7 pt), min 80, label ≤ 220 (capture) | b607cbf |
| 4 | Activity bar (Explorer, Search, Source Control + badge, Blueprint, gear) and side bar (EXPLORER title + hover actions, the root as a section header, 22 point rows, twisties, file / folder icons, git letters, OUTLINE section, selection focused / unfocused, hover, indent guides on hover, Open Folder button) | done | activity card 44, items 44, icons 24 at x 12, active square 32 r4 (capture); title 35, rows 22, indent 8, twistie 16, icon 16 + 6, label 13, header 11 bold (JS `ITEM_HEIGHT`, CSS `.monaco-icon-label:before`) | 2e4ebec |
| 5 | Breadcrumbs: segments with icons (file, symbols), chevron separators, hover colour, per group | done | 22 (`BreadcrumbsControl.HEIGHT`), 20 in, icon 16 + 3, text 13, separators 16 (capture) | 63ec96f |
| 6 | Panel header: title-case tabs on pills, count badges, the tab's buttons / Maximize / Close as icons, the sash between the cards | done | header 35 (`HEADER_HEIGHT`), pills 24 r4 from 5 in, 4 apart, padding 8, text 13 (capture; the classic uppercase 11 is not what 1.145.2 draws) | 2534f31 |
| 7 | Overlay scrollbars (editor 14, lists 10; hover / active colours) and sashes (side bar gap, panel gap; highlight while hovered / dragged) | done | `editor.scrollbar.verticalScrollbarSize` 14, list sliders 10, `--vscode-sash-size` 4 = the card gap (CSS `.monaco-sash`, floating panels) | 203c755 |
| 8 | Quick pick / palette: centred widget, input box with the focus border, 22 rows, matched characters, key caps, tags, shadow, radius | done | width 600 (`MAX_WIDTH`), radius 12 (`cornerRadius.xLarge`), header padding 6 6 4, input 26 r6, rows 22 r3 padding 4, caps 11 pt r3 padding 5 (CSS `.quick-input-*`, `.monaco-keybinding-key`) | f6f5ef9 |
| 9 | Context menus and the `≡` tree: rounded box, shadow, 24 point rows, selection, key hints, submenu chevrons, the submenu beside its parent | done | rows 24 with 4 margins r6, padding 4, container radius 8 (`.monaco-menu` styles in the bundle) | 7887248 |
| 10 | Find / replace widget: top-right overlay, chevron, inputs with the focus border, the case toggle inside, count, ↑ ↓ × and Replace / Replace All as icons | done | 419 × 33 (66), 14 in from the right, input 24, buttons 20 (VS Code's `findWidget` CSS / constants; the 2026 radius 4) | 4556005 |
| 11 | Title bar (≡, ← →, command center, layout toggles), dialogs (icon, title, body, primary / secondary buttons), the message line as a toast | done | title 32, command center 22 r6 ≤ 38 % / 600 (CSS `.command-center`), dialog 480 r8, buttons 26 ≥ 80, toast 450 at 7 from the right (CSS `.notification-toast`) | 0360562 |
| 12 | Infoview header: a 32 point strip with the `Lean InfoView` tab, the position, pin / pause as icon actions | done | tab strip 32 (the infoview is an editor group in VS Code) | 67132df |

## Acceptance (on the state merged with main 716f7d7 (B9), 2026-11-10)

| Check | Result |
|---|---|
| `lake build --wfail` (+ test exes, `ideil-gui`) | Build completed successfully |
| `bash scripts/qa.sh` | QA PASS (full, 503 s): unit 1074, gui stub 2035, engine-unit 303 passed 0 failed; purity, abbrev-sync, theme-sync ok; feature-coverage PASS (606 rows); pty Ran 216, OK (skipped=4) |
| `bash tests/engine/run.sh` | engine tests: 292 passed, 0 failed |
| `bash scripts/home-leak-check.sh` ×3 | nothing written under HOME ×3 |
| `bash scripts/gui-smoke.sh` | PASS (incl. `chrome_v3_mouse`) |
| `bash scripts/gui-regress.sh` | PASS: qa6_a12 edge x=486 1302 px → 2; infoview_click ink 16840 → 0; v2_dark2026 editor-bg 1000‰, sidebar-bg 926‰, status-band 914‰, keyword-ink 79‰, darkplus-keyword 0‰, palette-bg 964‰, palette-sel 910‰, panel-pill 12‰; idle-cpu 30 ms in 10 s (0 %) |
| `bash scripts/bundle-app.sh --test` | bundle-app: OK (document, argv, worker PASS) |
| `bash scripts/mac-menu-check.sh` | PASS |
| `bash scripts/mac-smoke.sh` | MAC SMOKE PASS (its gui-smoke 1458 s, bundle-app, mathlib-check) |

Earlier runs on the way: gui-smoke failed on `gui-session-check` (a scripted `resize` before the first
composed frame), `blueprint_build_mouse` (the panel opening took rows from the script's grid),
`open_docs_mouse` / `palette_mru_mouse` (one-document scripts' cells under the always-shown strip):
fixed by the pending resize, the scripted grid and `legacyCell`.

## Timings (M2 Ultra, other agents' load)

| Measure | Before (V1/V2) | After |
|---|---|---|
| 50k-line GUI frame, 1440 × 900 @200 % (`V1Pixel.timing`) | first 319 ms, keystroke 5 ms (V1 status bar only) | first 305–311 ms, keystroke 8 ms (149 ops, all chrome, the composed frame) |
| chrome ops per frame | 67 µs (16 ops) | 2.5 ms (70 ops) |
| idle CPU (gui-regress) | 30 ms / 10 s | 30 ms / 10 s (0 %) |
| unit 50k first / keystroke frame (TUI) | unchanged (cells) | unchanged |

Chrome ops are resent only when they change (`Render.plan`); a pointer move triggers a frame only when
the chrome's ops change.

## Test hook and scripts

- Named targets: `Ideil/UI/PxTargets.lean` (the names: the decision file's "Named targets"); script steps
  `mouse <kind> @<name>`, `move @<name>`, `resize <w> <h> pt`; the targets file and
  `scripts/mac-drive.sh targets | target <name> | clicktarget <name> [n]`; `mac-drive.sh cell` through the tiles.
- New scripts: `tests/gui/chrome_v3_mouse.txt` (gui-smoke; every press by name), the reference state
  `scripts/v3-shots.sh` with `tests/gui/v3_reference_mouse.txt`, `v3_empty_mouse.txt`, `v3_web_mouse.txt`
  on `tests/fixtures/v3review`.
- The existing `*_mouse.txt` scripts keep their cell steps (scripted cells are grid cells; the scripts'
  `resize <cols> <rows>` gives exactly that grid; before the first composed frame it waits for the
  layout's extras).
- Unit / stub: `LeanTests/PixelChrome.lean` (blocks `run tabs side crumbs panel scroll pick menus find
  overlays`), `LeanTests/PixelChromeBase.lean` §2 / §5 / §6 / §9 rewritten for the composed layout.

## Probe changes (`scripts/gui-regress.sh`, `tests/gui/png_probe.py`)

- `png_probe.py inkpt / nearpt`: rectangles in window points (0 = a Retina shot); the composed layout
  has no uniform cell grid.
- `infoview_click`: the goal rows at points 490–770 × 101–281 (the infoview's tile), thresholds unchanged.
- `v2_dark2026`: the script sizes the window 1200 × 800 points; the probes are point rectangles of the
  same roles; V2's `panel-edge` (#3994BC top line) became `panel-pill` (#2C2D2E, the active tab's pill):
  VS Code 1.145.2's panel has no accent edge.
- `qa6_a12`: unchanged (the side bar card's border column carries #2A2B2C and is gone after Ctrl-B).

## Self-review (shots in `docs/qa/round6/v3/`, 1440 × 900 @2x)

Round 1 (`*_round1.png`) against the reference capture and the CSS: the slider was opaque and always
shown (VS Code: translucent, only while the pointer is over the pane) → alpha 133, shown on hover;
multi-key details (`Cmd-Shift-M, F10`) became broken caps → the first alternative's caps; menu key
hints were `Cmd-W` → `⌘W`; the strips' square corners poked out of the card's rounded corners →
`PxTabs.topRounded`; a wrong `IDEIL_CONFIG` in the runner showed a toast. Round 2 (`*_round2.png`):
the eight states (empty window, project + tree + outline, split with an overflowing strip and a dirty
tab, Problems, palette, tab menu, find widget, web tab) match the reference's structure; the remaining
differences are listed in the report / the decision file's deviations.

## Notes

- Reference: one window capture of the running VS Code (`screencapture -l`, no interaction), kept
  outside the repository; measurements in the decision file.
