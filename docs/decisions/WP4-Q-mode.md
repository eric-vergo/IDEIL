# WP4-Q: the final QA round ran in scripted-GUI mode

Date 2026-11-09, pass Q (`docs/qa/round5/FINDINGS.md`), build `4ab3900`.

## Probe

`timeout 8 osascript -e 'tell application "System Events" to get name of first process whose frontmost is true'`
→ exit 124, as for QA-2 and QA-3 (Automation / Accessibility still not granted to the agent's terminal).
`scripts/mac-drive.sh`, `scripts/mac-menu-check.sh` and `screencapture` therefore cannot drive or capture
`dist/IDEIL.app`.

## Decision

Run Q exactly as QA-2 / QA-3 (`WP4-QA2-mode.md`, `WP4-QA3-mode.md`):

- GUI: the real `.lake/build/bin/ideil-gui` through `scripts/gui-drive.sh` + `IDEIL_GUI_SCRIPT` (my scripts under
  `/tmp/q/scripts/`, `menu` / `mouse` / `type` / `key` steps), the real WKWebView with `IDEIL_WEB_TRACE=1`, real
  engines (supervised on `/tmp/ideil-preflight-mathlib`, external on the 4.34.1 Rokicki copy `/tmp/rok4`), the real
  `lake exe vbp build` on `/tmp/rok4`. Every shot read with the Read tool.
- "Every mouse-only script re-run by hand": `bash scripts/gui-smoke.sh /tmp/q/smoke` ran all 21
  `tests/gui/*_mouse.txt` scripts with their own environments (PASS, 108 shots); every shot was read (2×2 contact
  sheets at 1000 px per shot) and judged against the script's intent (FINDINGS §4).
- TUI: real input through `tests/harness/cli.mjs` (keys, SGR 1006 press/release/middle/right/wheel/drag), 120×40,
  80×24, the M3 defaults (`IDEIL_COMMAND_BAR` / `IDEIL_CHROME` unset). The 20-minute soak ran on a second harness
  daemon (`IDEIL_HARNESS_PORT_FILE=/tmp/q/soak.port`) with a Python driver sampling `ps -o rss=` every 30 s.
- PLAN-4 "Verification (end of round)" item 2 (the Finder / `/Applications/IDEIL.app` walk) was done as its scripted
  equivalent on the real binary; the parts that need the window server stay in FINDINGS §10 (deferred list).

## Deviation to note

One harness session (TUI T9–T21, 10:24–10:28) was started from zsh with its `--env` flags in an unquoted `$E`
variable; zsh does not word-split, so that session ran without `IDEIL_RECENT/THEME/SESSION/SCRATCH_HISTORY=off`
and wrote `~/.config/ideil/scratch` (4 scratch commands, created 10:26; the user's `config` was not modified). My
attempt to delete that file was refused by the permission classifier, so it is left for the user to remove
(`rm ~/.config/ideil/scratch`); it did not exist before the pass. Every other session passed the flags literally.
