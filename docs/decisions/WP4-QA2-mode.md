# WP4-QA2: QA pass 2 ran in scripted-GUI mode

Date 2026-11-09, pass QA-2 (`docs/qa/round5/PASS-2.md`), build `75802fc`.

## Decision

macOS Automation / Accessibility was not granted to this session's host application
(`timeout 8 osascript -e 'tell application "System Events" to get name of first process whose
frontmost is true'` timed out, exit 124; `screencapture -x` answered `could not create image from
display`). `scripts/mac-drive.sh` and `scripts/mac-menu-check.sh` therefore cannot drive or capture
`dist/IDEIL.app`. Following the plan's fallback (night log 2026-11-09 05:45), QA-2 ran as:

* **GUI**: the real `.lake/build/bin/ideil-gui` binary through `scripts/gui-drive.sh` with
  `IDEIL_GUI_SCRIPT` scripts (`/tmp/qa2/scripts/*.txt`, steps `wait move mouse menu key type resize
  shot quit`). `menu <Menu> <Item>` fires the same `AppMsg.command` the macOS menu bar sends; mouse
  cells are injected into the app loop; `shot` is the real window content (2240 × 1600 px). The web
  window is the real `WKWebView` (`IDEIL_WEB_TRACE=1` gives `open/nav/done/closed`), the engines are
  the real ones (supervised on the Lean 4.35.0 preflight project, external on the 4.34.1 Rokicki
  copy), `lake exe vbp build` is the real build on `/tmp/rok4`.
* **TUI**: real input through `tests/harness/cli.mjs` (keys, SGR mouse, screen dumps, PNG shots).
* Every package's own `*_mouse.txt` scripts stayed in `tests/gui/`; the pass wrote its own under
  `/tmp/qa2/scripts/` and never changed product code.

## What this mode cannot cover (deferred to the real-input verification pass)

| area | why |
|---|---|
| the native macOS menu bar (`mac-menu-check.sh`: `Apple, IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window`), key equivalents shown there | needs System Events |
| the web window's content (KaTeX math typeset, the d3 dependency graph, `◀ ▶ ⟳`, the `Lean` button → `jumpFromUrl`, Cmd-W / Cmd-Q with the web window key, the red close button) | the in-app `shot` captures the main window only; `screencapture` is refused; buttons inside an `NSWindow` need real events. The trace (`open → done`, `closed x y w h`) and the server log (`GET … 200` for the site's JS) are the evidence used instead |
| real pointer feel: hand pointer over links / buttons, hover timing, diagonal moves across submenus, trackpad wheel direction, drag of a tab to the other group, split-border drag, scrollbar thumb drag | scripted events are delivered as cells; no OS pointer |
| focus / activation: keyboard focus after a native panel, the editor window becoming key when the web window closes, Dock drop / `open -a` into a running instance | needs the window server |
| `IDEIL_PID` pinned multi-instance checks on `dist/IDEIL.app` | `open -n … --args` instances cannot be driven |
| screen-recording-dependent captures (title bar, two windows side by side) | permission |

Everything else in the QA-2 row (blueprint build / cancel / serve / stop, the reader tab in both shells,
docs lookup, work queue, sorry tracker, scratchpad, split by menu and keys, dialogs, the `≡` and
status-bar menus, the infoview checklist) was exercised on the real binaries; see PASS-2.md.

## Cell arithmetic note for the next pass

The Read tool scales a 2240 × 1600 shot to 2000 px wide: multiply read coordinates by 1.12 before
dividing by the cell size (16 × 40 px at 140 × 40). Rows also shift by one when the tab bar appears
(two or more tabs). Three A-series sessions of this pass pressed one row / a few columns off because
of this; the corrected cells are in `/tmp/qa2/scripts/a4_reader2.txt` and `a5_leanlink.txt`.
