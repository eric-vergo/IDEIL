# WP3-T3: the integrated terminal panel

## Decision

- **A fourth panel tab** `PanelTab.terminal` ("Terminal" in the header after References). The
  panel's visibility and height stay the build panel's (`build.visible`, `prefs.panelRows`), so the
  header drag, F10 and "Hide Panel" work unchanged. `Panel.draw` draws the header (hint
  `(F6 leaves, Alt-` hides)`) and leaves the body to `Terminal.draw`, called from `View.drawPanel`.
  `nextPanelTab` cycles build → problems → references → terminal.
- **State.** `Ideil/UI/Terminal.lean` (pure, imported by `State`): `TerminalState {id vt scroll
  alive spawnRequested exit? cwd}` with a manual `Inhabited` (`VtScreen` has no `BEq`/`Repr`;
  `State` only derives `Inhabited`). One shell, `id = 1`.
- **Reducer** `Ideil/UI/RunTerminal.lean`, hooks as `docs/plan3/terminal.md` §4.2:
  `dispatchKey` tries `termKey` first in its no-overlay branch; Shift-Tab passes when
  `termCaptures`; `.app` tries `termMsg`; `.mouse` tries `termMouse` right before `p4Mouse`;
  `update` runs `termSync` after `treeKick`; `Command.handlers` gets `RunTerminal.handle` (after
  `RunMenu`, before `RunCore`; it only matches its two commands).
- **Pass-through set**: `m.cmd` or a key-map binding to focusNext / focusPrev / quit /
  toggleTerminal / zoom (looked up with focus `.panel`). Everything else — Esc, Tab, arrows,
  Left/Right (not the panel tab switch), Ctrl-C, Ctrl-S, F-keys — goes to the shell, encoded by
  `Encode.key` with `{ m with cmd := false }` and the emulator's modes.
- **Key map**: `Alt-\`` (TUI and GUI) and `Ctrl-\`` (`gui := true`, listed as macOS-owned so the
  GUI shows `Ctrl-\`` rather than `Cmd-\``, which is the system's window cycling key).
  `killTerminal` is palette and context menu only (`ContextMenu.forTerminal`: Kill Shell, Hide
  Panel, used for the panel body and header while the terminal tab is active).
- **Life cycle.** `toggleTerminal`: hides the panel when the terminal has the keys, else shows
  the tab, focuses it and spawns when no shell runs (also after an exit). `termSync` (after every
  update, only while the tab is visible): no shell, not exited → spawn (covers a click on the
  "Terminal" header label and the window growing past 12 rows); running → `ptyResize` when the
  body size differs from the emulator's. After `ptyExited` the exit line
  `[process exited N] press Enter to restart` is drawn under the cursor row; Enter respawns (a
  fresh `VtScreen`), other keys do nothing. A failed spawn sets `exit? := 127` (no respawn loop)
  and the message `Cannot start the shell: …`.
- **Output** sets `scroll := 0` (spec). The wheel over the body scrolls 3 rows a notch, clamped to
  the scrollback; in the alternate screen it sends 3 × Up/Down instead (no mouse reporting to the
  program). Drag/release over the body are not taken (a header drag passes over the body). A left
  press focuses the panel.
- **Cursor**: `View.render` uses `Terminal.cursor?` whenever focus is the panel and the tab is the
  terminal (none when scrolled back, DECTCEM off, or no shell).
- **Shell side** (`App.lean`): `TermConn {id pty}`, `Shell.term?`. `spawnShell` closes any old
  shell first, resolves `IDEIL_SHELL` / `SHELL` / `/bin/zsh` with `Pty.resolveProgram`, args from
  `IDEIL_SHELL_ARGS` (split on spaces, empty → none) else `-l`; the environment drops
  `TERM_PROGRAM*`, `TERM_SESSION_ID`, `IDEIL_SHELL*` and also any inherited `TERM`/`COLORTERM`/
  `IDEIL` (so the added `TERM=xterm-256color COLORTERM=truecolor IDEIL=1` are the only ones); a cwd
  that is not a directory falls back to inheriting ours. Answers (`ptySpawned`, `ptyExited` after
  a kill) are pushed as finished jobs, so they arrive through the next `drainJobs`.
  `drainTerminal` runs in `tickOnce` after `drainJobs`: flush while pending, ≤ 4 reads of 64 KB
  (stops at 256 KB), `none` → `close 100` → `ptyExited`. `tickOnce`'s quit path closes the shell
  (SIGHUP, 100 ms, SIGKILL, reaped); a crash closes the master with the process, which hangs the
  shell up as well. The GUI gets all of this through the shared `tickOnce`.

## Deviations

- Scenario numbers 61–63 (50/51 taken), as the brief says.
- `termMouse` returns `none` for drag/release (spec listed only wheel and press).
- `TERM`, `COLORTERM`, `IDEIL` are also removed from the inherited environment before adding ours
  (avoids duplicate entries in `envp`).
- The exit line goes on the row under the cursor (the spec does not pin the row).

## Tests

Unit `TermT` (43 checks in `LeanTests/Unit.lean`), GUI stub section 15 in
`LeanTests/GuiFeatures.lean`, pty scenarios `61_terminal_echo`, `62_terminal_resize_scroll`,
`63_terminal_focus_keys`; real GUI driven with `scripts/mac-drive.sh` (Ctrl-`, `ls`, `ls -G /`
colours, `sleep 30` + Ctrl-C, Cmd-Q reaps the shell).
