# WP4-QA3 decision: scripted-GUI mode for the mouse parity audit

Date: 2026-11-09. Pass: QA-3 (`docs/qa/round5/PASS-3.md`).

## Probe

`timeout 8 osascript -e 'tell application "System Events" to get name of first process whose frontmost is true'`
→ exit 124 (the Automation permission for the agent's terminal is still not granted, as for QA-2, M1, M2, M3, F-2).
`scripts/mac-drive.sh` (real Quartz input, System Events menus) and `scripts/mac-menu-check.sh` are therefore blocked.

## Decision

Run the pass as QA-2 did (`docs/decisions/WP4-QA2-mode.md`):

- GUI: the real `ideil-gui` binary under `IDEIL_GUI_SCRIPT` through `scripts/gui-drive.sh`, mouse-only scripts
  (`wait move mouse menu resize shot quit`, `type` only for text), shots read with the Read tool. The packages' own
  `tests/gui/*_mouse.txt` were re-run with their `gui-smoke.sh` environments (16 scripts, 89 shots), plus QA-3's own
  scripts under `/tmp/qa3/scripts/` (scrollbars at 40×12 and 300×80, every `≡` menu and the View menu at 30 rows,
  dialog buttons, the infoview on the preflight folder): 46 more shots. Shots: `docs/qa/round5/shots/q3_*.png`.
- TUI: real input through `tests/harness/cli.mjs` (SGR 1006 mouse: press/release, right and middle buttons, wheel),
  120×40 at the M3 defaults (no `IDEIL_COMMAND_BAR`, no `IDEIL_CHROME`), 120×24 and 80×24; dumps `cli.mjs text`.
- What this mode cannot judge is listed in PASS-3.md §11 and stays for the real-input verification pass: hand
  pointers, trackpad gestures, real drags, the macOS menu bar, the web window's content.

## Noted for R

`scripts/gui-smoke.sh` and any `$(bash scripts/gui-drive.sh …)` capture wait for the full `GUI_DRIVE_TIMEOUT` after
the app has exited: gui-drive's watchdog subshell is killed but its `sleep` child keeps the captured pipe open. Each
scripted run therefore costs 60 s of wall time in gui-smoke (the app itself exits in 4–20 s). Redirecting gui-drive's
output to a file (as QA-3's runner does) avoids it; `exec sleep` or `kill` on the sleep's pid would fix the script.
