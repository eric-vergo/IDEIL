# WP3-U9 status: draggable boundaries, rounded corners, command bar

**Done.** The sidebar and infoview borders drag with the mouse in both shells (GUI: a cell either
side of the line, `resize-ew` pointer, the line thick accent while dragging; terminal: the `│`
column in `borderActive` while dragging); the panel resizes by its header (`resize-ns` pointer in
the GUI). A double click on a border resets it (sidebar 28, infoview 40, panel automatic).
Widths, panel rows and pane visibility persist in `~/.config/ideil/config` (`IDEIL_CONFIG=path|off`),
saved 2 s after the last change and on quit. The command bar (GUI on; terminal with
`IDEIL_CHROME=on` at 100+ columns; `IDEIL_COMMAND_BAR=on|off` overrides) shows `◀ ▶`, a rounded
`file — workspace` box that opens quick open and hosts its input and list, and `▯ ▭ ▯` toggles.
Rounded GUI outlines around the bar box, hover, completion and quick pick (U1's tab and U2's menu
were already rounded). Keyboard resizing is unchanged.

Files: `Ideil/UI/Layout.lean` (bar rect, `computeBase`, wide hits, bar parts), `Ideil/UI/Config.lean`
(new), `Ideil/Project/Config.lean` (new), `Ideil/UI/RunBounds.lean` (new: border presses, resets,
bar hits, config debounce), `Ideil/UI/State.lean` (`hitAt`, config fields, `AppJob.saveConfig`),
`Ideil/UI/AppMsg.lean` (`configSaved`), `Ideil/UI/Run.lean` (import), `Ideil/UI/Update.lean` (mouse
hook, `configSaved`, `configKick`), `Ideil/UI/App.lean` (config read, save job, bar env),
`Ideil/UI/View.lean` (`drawCommandBar`, `drawDragHighlight`, quick pick anchor, decorations),
`Ideil/UI/QuickPick.lean` (`drawAnchored`, blank GUI border), `Ideil/UI/Theme.lean` +
`ThemeSpec.lean` (`borderActive commandBar accent`), `IdeilGui/Backend.lean` (`resizeNS`),
`IdeilGui/Loop.lean` (`shapeAt`, bar and config at start), `c/ideil_gui_input.c` (+1 shape),
`LeanTests/BoundsCommandBar.lean` (new, 17 checks), `LeanTests/Gui.lean`, `LeanTests/Unit.lean` (config
off), `lakefile.lean` (test root), `tests/scenarios/64_boundaries.txt`, `tests/pty/harness_py.py`
(`IDEIL_CONFIG=off`), GUI scripts (`IDEIL_CONFIG=off`, rows shifted by the bar), docs
(`MAC-APP.md`, `THEMES.md`, `PURITY.md`, scenarios README).
Decision: `docs/decisions/WP3-U9-boundaries-commandbar.md`.

Verified in the real app (`.lake/build/bin/ideil-gui` on a copy of `tests/fixtures/ok.lean`,
`IDEIL_CONFIG` = a scratch file, `scripts/mac-drive.sh` with `IDEIL_PID` pinned): the bar shows
` ◀ ▶`, the rounded `ok.lean — u9` box and the glyphs (sidebar glyph blue); `drag 384 240 448 240`
moved the sidebar border from column 27 to about 36 and the config file then read
`sidebarWidth = 36`; a double click on the border reset it to 28; a click on the centre box
opened quick open with `> ` in the bar and `ok.lean  recent` hanging under it; Cmd-Q wrote
`sidebarWidth = 28`.
