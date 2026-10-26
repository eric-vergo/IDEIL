# WP3-U10b: theme editor page and colour picker

## Decision

- **Tab**: `State.openThemeEditor` (command `openThemeEditor`, "Preferences: Color Theme
  Editor"; also "Edit theme…" at the end of the Color Theme quick pick and View > Color Theme
  Editor in the macOS menu bar) pushes, or switches to, a read-only `EditorDoc` with
  `kind := .themeEditor`, `buf := Buffer.ofLines (ThemeSlot.all.map (·.key))` (so Up / Down /
  PgUp / PgDn, the cursor line and `Ln N` are the selected slot), pseudo path `<Color Theme>`,
  label `Color Theme`, `gitHunks := some #[]`. Read-only tabs have no engine. Esc closes it.
- **State**: `ThemeEditorState {picker : Option Picker, flagsCol, dragging}` in
  `EditorDoc.themeEd`. It is declared in `Ideil/UI/ColorPicker.lean` (not `ThemeEditor.lean`)
  because `EditorDoc` (in `State.lean`) needs the type and `ThemeEditor.lean` needs `State`. The
  spec's `sel` is the buffer's cursor line (no second copy). The picker lives in the tab's state:
  no overlay.
- **Picker** (`Ideil/UI/ColorPicker.lean`, pure): `Picker {slot, field : fg | bg, hsl, hexInput,
  focus : hueStrip | slGrid | r | g | b | hex | flags, orig, style}`. HSL is held as `Float`s
  (degrees, percent, percent) and the colour is always `hslToRgb hsl`: with whole-percent HSL an
  R/G/B ±1 step can round back to the same colour and the 16-colour palette does not round-trip
  within ±1 (`(0, 0, 238)` → 47 % → 240); with floats every RGB edit is exact. A grey keeps the
  previous hue. `rgbToHsl`, `hslToRgb`, `hslNat` (rounded, for tests and display), `hexOf`,
  `parseHex`, `rgbOfColor` (std / bright / idx through `Ansi.ansi16` / `idxRgb`; `default` →
  the editor's colour, else `#D4D4D4` / `#1E1E1E`).
- **Picker keys** (`Picker.key`): Tab next part; Left / Right adjust: hue one cell (15°) and
  Shift 1° (deviation from "±1, Shift ±16": a 1° step makes the strip unusable from the
  keyboard), grid one column and Shift 1 % saturation (Up / Down: one row, Shift 1 % lightness;
  off the grid's top / bottom to the previous / next part), R / G / B ±1 and Shift ±16, flags
  choose a flag; Up / Down elsewhere switch parts; hex digits go to `hexInput` (applied at 6,
  Backspace edits); Space toggles the focused flag; Enter keeps and closes; Esc restores `orig`.
  Ctrl chords and function keys are not taken (Ctrl-S saves with the picker open).
- **Slot list keys** (`State.themeEditorKey`): Enter = picker on fg, `b` = picker on bg, `i` / `u`
  toggle italic / underline, `d` sets fg to `.default`, Ctrl-S saves, Esc closes the tab. The
  hook is in `Update.commandKey` **before** `KeyMap.lookup` (not in `baseKey`, deviation): Tab,
  Enter, Ctrl-S and the Shift-arrows are taken by the key map / `modKey` before `baseKey` sees them.
- **Live apply**: every picker step that changes the colour calls `State.setSlotStyle` =
  `setTheme (themeSpec.set slot st)` + `Cmd.redraw` (both shells repaint, so GUI decos follow).
  The spec keeps its name (the Color Theme list then marks no preset `current`).
- **Drawing** (`ThemeEditor.draw`, dispatched from `View.drawEditor` with `drawEditorRow` passed
  in, so `ThemeEditor.lean` does not import `View`): the editor area (gutter + text) splits at
  `w / 2`, at least 48 columns on the left (the 44 of the spec left the keys at 13 cells next to
  the GUI sidebar). Left: the button row `[Save] [Reset] [Light+]  Theme: <name>`, group
  headers (in `header` rather than dim, so they stand out), slot rows `  key ■ #569CD6 ■ #264F78 BIUR` (swatch = `■` with fg = bg =
  the colour, `·` for default; `bright:N` prints as `brightN` to fit 7 cells; selected row in
  `popupSel`), a hint row. Right (when ≥ 21 columns remain): a `│`, the sample through the real
  editor row on a throwaway state (`docs := #[sampleDoc]`, `errorLens := true`, `prepareFrame`;
  canned warning + error, two git hunks, a selection on `answer`, the cursor on line 9), a `─`
  rule and a 5-row mini infoview (`Infoview.render` of canned `UIGoals` with E2b spans, the
  warning as the message), a status strip in `status`. It uses `s.theme`, which `setTheme`
  keeps equal to `Theme.ofSpec s.themeSpec s.caps`. The terminal cursor is hidden on the tab.
- **Picker box**: `Hover.place`d in the slot list (`40 × 14`), anchored at the selected row's
  fg column; GUI: a rounded `Deco.box` (`ThemeEditor.decos`, one line in `View.decorations`).
- **Mouse** (`State.themeEditorMouse`, before `navMouse` in `Update.updateCore`, both shells):
  press on a slot row selects it, a double-click or a press on a swatch opens the picker (fg / bg),
  a press on a flag letter toggles it; the buttons run Save / Reset / Light+. In the picker a
  press on the hue strip / grid sets the colour and starts a drag (`dragging`); drags are clamped
  to the strip / grid, so dragging past an edge pins the extreme (black, white, grey, full
  saturation); release ends it. A press on a field focuses it, on a flag toggles it; a press
  outside the box closes the picker keeping the colour, then acts on the list. GUI pointer:
  `ThemeEditor.clickable` → `pointingHand` in `IdeilGui/Loop.shapeAt` (strip, grid, fields,
  flags, swatches, flag letters, buttons).
- **Save**: new `AppJob.saveThemeHome spec` → `ThemeFile.saveHome`: the `IDEIL_THEME` path, else
  `~/.config/ideil/theme.conf` **even with `IDEIL_THEME=off`**; answered by the existing
  `AppMsg.themeSaved`. `[Save]`, Ctrl-S on the tab and `saveTheme` while the tab is active
  (`ThemeEditor.handle` before `RunTheme.handle`) use it; `saveTheme` elsewhere is unchanged
  (`off` writes nothing). Nothing is written without Save. `resetTheme` = `applyTheme darkPreset`.
- **Light+ touch-up** (QA6-112): `border` / `borderLine` / `panelEdge` / `findEdge` `#E5E5E5` →
  `#CECECE` (invisible on `#F3F3F3`). Seen in the real GUI with the editor open (shot below);
  every other Light+ pane was legible.
- **Sample**: `ThemeEditor.sampleText` is a string literal equal to
  `tests/fixtures/theme_sample.lean` (unit-checked), not `include_str` (no build dependency on
  a test fixture).

## Tests

Unit `ThemeEdT` (29 checks): tab opened / read-only / 74 lines, every slot listed, the page
shows a slot, `[Save]` and the sample's `theorem`; opening twice switches; 12 × Down = token.keyword;
Enter → fg picker; `ff0000` applies live (and `Cmd.redraw`); Enter closes; the sample's `theorem`
cell is `#FF0000`; Esc restores; G +1 / Shift +16; `d`, `i`, `u`, `b`; Ctrl-S and `saveTheme` →
`saveThemeHome`; Reset; Esc closes the tab and the real theme stays red; mouse press on hue cell 8
→ 120°, grid press + drag past the edge → black, release, clickable; `#FF0000 ↔ (0,100,50)`, greys,
16-palette round trip ±1, hex; fixture equality; palette. The Color Theme pick counts in
`ThemeTests` went to 4 / 5 ("Edit theme…"). GuiFeatures section 20: a hand over the hue strip, a
press on hue cell 8 turns `#569CD6` into `#56D656` and the stub draws the swatch run in it, the
picker's rounded deco box. Scenario `tests/scenarios/72_theme_editor.txt` (72, not 58: 58-71 are
taken). Real GUI (`scripts/gui-drive.sh`): the page (Dark+), the picker open, a hue press + grid
drag recolouring the sample's keywords to `#FF2424`, `[Light+]`, the light file tab.
