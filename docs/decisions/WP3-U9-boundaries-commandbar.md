# WP3-U9: draggable boundaries, rounded corners, command bar

## Decision

- **Layout.** `LayoutPrefs.commandBar` / `commandBarMinCols`, `Layout.commandBar : Rect`,
  `Region.commandBar`. `Layout.compute` is `computeBase` (the old function) when the bar is off;
  with it on (and `cols ≥ commandBarMinCols`, `rows ≥ 8`) it is `computeBase … (rows - 1)` with
  every rectangle one row lower (`Rect.down`) and the bar on row 0. Every handler already worked
  in layout coordinates, so nothing else moved. Bar parts: `Layout.barBox` (width
  `min 60 (cols / 2)`, centred), `barCols`, `barHit? : BarHit (back forward centre sidebar panel
  infoview)`.
- **Who gets the bar.** `State.barPrefs bar chrome gui`: `IDEIL_COMMAND_BAR=on|off` wins; else on in
  the GUI; in the terminal only with `IDEIL_CHROME=on`, in windows of 100+ columns
  (`commandBarMinCols := 100`). The harness sets neither, so every existing scenario is unchanged.
- **Wide hits.** `Layout.hit col row (wide := false)`; `wideBorder?` covers the sidebar border
  `x+w-2 … x+w` and the infoview border `x-1 … x+1` on the pane's rows. `State.hitAt` passes
  `isGui`. Only the border press (`State.boundaryMouse`) and the pointer shape (`IdeilGui.shapeAt`)
  use it; text, tree and infoview presses keep the narrow hit. The panel header was not widened
  (the row above is text).
- **Mouse order.** `Update.updateCore`'s mouse branch gets one hook after the context menu:
  `RunCore.commandBarMouse Command.run s m <|> s.boundaryMouse m` (`Ideil/UI/RunBounds.lean`), so a
  wide border press wins over the tree / text handlers, and the drag motion and release of any
  resize go straight to `mouseEvent` (whose drag code is unchanged). The terminal's body selection
  (F-1) is untouched: only a double click on the header row is new there (reset).
- **Double click** on a border (`Mouse.clicks ≥ 2`, stamped by the shell) resets: sidebar 28,
  infoview 40, `panelRows := none`.
- **Dragging** shows: terminal, the border's cells in `th.borderActive` (`View.drawDragHighlight`;
  the header row's foreground for the panel); GUI, the border's `vline`/`hline` deco becomes
  `thick` in `th.accent.fg`.
- **Pointer shapes.** `CursorShape.resizeNS` (code 4, `MOUSE_CURSOR_RESIZE_NS`, +1 entry in
  `c/ideil_gui_input.c`, still 61 lines) over the panel header; `resizeEW` on the wide borders;
  `pointingHand` over the bar's targets.
- **UI config.** `Ideil/UI/Config.lean` (`UIConfig {sidebarWidth infoWidth panelRows sidebar
  infoview chrome version}`, `toLines/ofLines/ofText`; `sidebar`/`infoview`/`chrome` are `Option`
  so an absent key keeps each shell's default), `Ideil/Project/Config.lean` (`IDEIL_CONFIG=path|off`,
  default `~/.config/ideil/config`; `Config.disabled` ref set by the test executables, which cannot
  set their own environment). `initialState` reads it (`State.withConfig`); `State.configKick`
  (after every event in `State.update`) remembers a changed `uiConfig` with the time it first took
  that shape and emits one `Cmd.io (.saveConfig cfg)` once it held for 2 s, or at once when the
  same event list has `Cmd.quit` (the save is put before the quit). The shell writes it
  synchronously (a few bytes) and answers `AppMsg.configSaved`; a failure shows a message.
- **Rounded corners (GUI).** `Deco.box … th.radiusPx .all` around the bar's centre box, the hover
  box, the completion popup and the quick pick; its `+--+` cells are blank in the GUI
  (`QuickPickState.gui`). Pane decorations are cut out under the quick pick box with U2's
  `clipDecos`. The C replay already handled radius, `.top` and `thick` (U1), so no C change.
- **Quick pick in the bar.** `QuickPickState.drawCursor … (anchor : Option (x, y, w))`: with the bar
  shown, `drawAnchored` puts `> query` (title dim on the right) in the centre box on row 0 and
  the items under it at the same width in popup colours; the cursor stays in the bar. Keys and
  modes are unchanged.
- **Theme.** `Theme.borderActive/commandBar/accent : Style` (from the existing spec slots via
  `Theme.ofSpec`; `Theme.dark` defaults equal `darkExtras`, `Theme.dark16` the `extras16` values),
  no new slot.

## Deviations

- Scenario number **64** (`tests/scenarios/64_boundaries.txt`; 57 was the design's, 62/63 are taken).
- The U9 unit checks live in `LeanTests/BoundsCommandBar.lean`, run by `ideil-gui-test` (one file for the
  pure and the stub checks, to keep `LeanTests/Unit.lean` free of edits other packages also make).
- The panel and side panes got no outer rounded frame: the panes fill the window edge to edge,
  and a rounded frame there showed square cell backgrounds in its corners; the lifted tab, the
  bar box and every popup are rounded.
- `UIConfig.chrome` is stored and kept but not applied (U8 owns `ChromePrefs`).
- The GUI test scripts that click by cell moved one row down: `tests/gui/qa_smoke.txt` (tree rows
  1, 2 → 2, 3), `tests/gui/infoview_click.txt` (rows +1) and the ink probe rows in
  `scripts/gui-regress.sh` (3-12 → 4-13). Every launcher script sets `IDEIL_CONFIG=off`.
