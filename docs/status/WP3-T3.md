# WP3-T3 status: integrated terminal panel

**Done.** `PanelTab.terminal` with `TerminalState` (VT emulator from T2, pty from T1): Alt-` /
Ctrl-` (GUI) toggles and focuses it, spawning `$SHELL -l` (`IDEIL_SHELL`, `IDEIL_SHELL_ARGS`) in
the workspace root on a pty of the panel body's size; keys go to the shell except Cmd chords,
F6 / Shift-F6, Ctrl-Q, the toggle and zoom; Shift-Tab passes through; wheel scrollback with a
`[-N]` header marker (alt screen: arrow keys); the shell's cursor is the screen cursor (hidden
under DECTCEM off); the pty follows window resizes, header drags and zoom (`termSync`); DSR / DA
replies go back to the shell; `[process exited N] press Enter to restart`; "Terminal: Kill
Shell" (palette, right-click on the panel); quitting closes the shell (SIGHUP, then SIGKILL).
Both shells drain the pty in the shared `tickOnce` (≤ 256 KB a tick); the TUI wakes on the master.

Files: `Ideil/UI/Terminal.lean` (new), `Ideil/UI/RunTerminal.lean` (new), `Ideil/UI/AppMsg.lean`
(`Bytes`, three messages), `Ideil/UI/State.lean` (four jobs, `State.term`), `Ideil/UI/Panel.lean`,
`Ideil/UI/RunPanel.lean`, `Ideil/UI/RunMenu.lean`, `Ideil/UI/ContextMenu.lean` (`forTerminal`),
`Ideil/UI/Commands.lean`, `Ideil/UI/KeyMap.lean`, `Ideil/UI/Run.lean`, `Ideil/UI/Update.lean`,
`Ideil/UI/View.lean`, `Ideil/UI/App.lean` (shell side), `LeanTests/Unit.lean` (`TermT`, 43
checks), `LeanTests/GuiFeatures.lean` (section 15), `tests/scenarios/61..63_terminal_*.txt`,
`tests/scenarios/README.md`, `docs/MAC-APP.md`, `docs/decisions/WP3-T3-terminal-panel.md`.

Real GUI check (mac-drive.sh, real keys): Ctrl-` opened the user's login zsh in the panel,
`ls` and `ls -G /` (colours) rendered, `sleep 30` + Ctrl-C returned the prompt with `^C`, Cmd-Q
quit and the zsh was reaped.

Open issues for QA-1: see the T3 report (vim / less / large output / resize storms untested by
hand; no mouse reporting to programs; no selection/copy of terminal text; the header hint shows
Alt-` in the GUI too).
