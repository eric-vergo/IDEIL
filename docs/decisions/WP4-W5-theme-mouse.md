# WP4-W5: mouse control on the colour theme page

Round 4, package W5 (docs/PLAN-4.md "Theme page mouse (W5)", docs/plan4/a-welcome-session-palette-theme.md
"W5" + Addendum "W5 additions"). Every control of the Color Theme tab is reachable by mouse;
`tests/gui/theme_mouse.txt` proves it with mouse-only steps.

## Picker row layout (`Ideil/UI/ColorPicker.lean`)

| row | content |
|-----|---------|
| 0 | title, ellipsized to `titleW` = 30 cells; `[✓]` at 34, `[✗]` at 37 (`titleCells`: OK, Cancel) |
| 1–2 | hue strip / `▲`, new / old swatches (unchanged) |
| 3–10 | the 16 × 8 grid (unchanged) |
| 11 | `fieldCells := #[(.r, 1, 7), (.g, 9, 7), (.b, 17, 7), (.hex, 25, 8)]`; R/G/B drawn `◂R 86 ▸` (glyphs dim, value padded to 5); `invalid` at `invalidCol` = 33 |
| 12 | flags (unchanged) |
| 13 (`buttonRow`) | `[OK]` 1, `[Cancel]` 7, `[Default]` 17 (`buttonCells`), then the hint `Tab ←→` at 29, or the hex error from 28 |

- `PickButton | ok | cancel | dflt`; `Picker.buttonStep`: ok = Enter, cancel = Esc (restores
  `orig`), dflt closes with the edited colour (`p.field`) set to `.default` (flags as edited).
- `Picker.press … (drag := false) (shift := false)`: `◂`/`▸` (`nudgeAt`) bump the component ∓1/±1,
  Shift ±16, live; a press elsewhere on a field focuses it (as before); row 0 / `buttonRow` map
  the buttons; a drag never hits them.
- `Picker.wheel p fc rx ry up shift`: hue strip ±15° (Shift ±1°); grid one lightness row
  (`gridL`, clamped; Shift: one saturation column); R/G/B ±1 (Shift ±16); else `none`.
  **Direction rule**: wheel down acts as Right / Down (hue +15, next = darker row, +1).
- `Picker.clickable` adds the title glyphs and the buttons (the nudges were already inside the
  field cells).

## Compact rule

`compactH := flagRow + 1` (13): the compact box (`placeBox` when < 14 rows are free) keeps the
flags row and drops only the buttons row. OK / Cancel stay reachable there through the title's
`[✓][✗]` (present in both sizes) and Enter / Esc; `[Default]` is the action row's `[fg=dflt]` /
`[bg=dflt]`. `F4Fixes.pickerFits` needed no change (it compares with `compactH`).

## The list

- `ThemeEditorState.wheelTop? : Option Nat` (in `ColorPicker.lean`, at the end of the struct):
  `ThemeEditor.listTop` returns it (clamped) when set, so the wheel shows rows without the
  selection (the old "snaps back" behaviour). Wheel step `wheelLines` (3).
- Cleared by: a plain movement key (Up/Down/PgUp/PgDn/Home/End, intercepted in
  `themeEditorKey` only while `wheelTop?` is set: `clearWheel` then `normalKey`, so the key
  path in `Update.lean` is untouched); a press on the sample (selection jumps); opening the
  picker when the selection is out of the wheel's view; `openThemeEditor` switching to the tab.
  `clearWheel` moves the buffer's scroll line to the slot at the wheel's top row, so the list
  stays where it was (at most one row off when that row is a group's first slot).
- **Deviation**: a press on a visible slot row (and the action row / swatches) keeps
  `wheelTop?`: the pressed row is in view by construction, and clearing would shift the list
  under the pointer by up to one row. Switching tabs by the tab bar does not clear it (no hook in
  `switchTab`, a hot spot); coming back shows the list where it was left.
- Wheel over the list with the picker open does nothing (the box hangs from the selected row).

## Slot action row

The list's last row (formerly a hint) is `[fg…] [fg=dflt] [bg…] [bg=dflt] [B][I][U][R]`
(`SlotAction | pickFg | pickBg | dfltFg | dfltBg | flag j`, `actionCells` (x, width, action),
44 cells from x = 1). `actionCellsFit` keeps the controls that fit in the list's width.
Lit flags in `accent` bold, unlit dim; background-only slots dim `[fg…]`/`[fg=dflt]` and
`State.slotAction` refuses them with a message (QA6-410), `clickable` is false there. New key
`D` = background → default. The old hint text (`Enter/b pick …`) is gone; the message line
still says `Enter picks a colour, Esc closes` when the tab opens.

## Sample click: re-derivation

`SampleGeo` / `sampleGeo a` (rx ry rw rh sh gw ivH ivY side rule status) is factored out of
`draw` and used by `draw`, `slotAtSample`, `clickable`. `slotAtSample s l col row` **re-derives**
the slot from `sampleState s` instead of recording a per-cell map while drawing: the sample is
drawn by `View.drawEditorRow` (private to `View`, passed in as a function), so recording would
need a parallel slot buffer threaded through every layer of the editor row; re-deriving is pure,
cheap and unit-checked. Priority (top layer first): gutter marker cell → `diag*` (else git mark →
`git*`, else `gutter`), number cells → `gutterCurrent`/`gutter`; text: diagnostic span → `diag*`;
error lens text → `lens*`; selection → `selection`; past the line end → `currentLineBg`/`editor`;
bracket pair → `bracketMatchBg`; trailing whitespace → `trailingWsBg`; lexer / semantic span →
`ThemeSlot.ofToken kind`; else `currentLineBg` (cursor line) / `editor`. Mini infoview
(`infoSlotAt`, from the rendered rows): `⊢` → `infoTurnstile`, the rest of that row →
`infoGoal`, a `case`/`goal` header → `infoCase`, a hypothesis' names → `infoHyp` (its type →
`infoGoal`), a message row → `msgWarning`, a section title → `header`; the `─`/`│` rules → `dim`;
the status strip → `status`.

`ThemeSlot.ofToken : Lex.Kind → ThemeSlot` (end of `ThemeSpec.lean`) is an exhaustive match with
no wildcard; `W5ThemeMouse` checks `themeSlot? t (ofToken k) == some (t.token k)` for all 16
kinds on Dark+, the GUI's Dark+, Dark 16 and Light+.

A press on the sample selects the slot (message `<key> — from the sample`); a double press
opens its foreground picker (bg-only slots: background, the existing `openPicker` rule).

## Hand pointer

`ThemeEditor.clickable` (already used by `IdeilGui/Loop.lean` `shapeAt`, no change there):
the picker's targets (incl. nudges, buttons, title glyphs) while it is open; otherwise the
buttons, whole slot rows, the live action controls and every sample cell with a slot.

## Tests

- `LeanTests/ThemeDesignerMouse.lean` (`W5Tests` lean_lib, run by `ideil-gui-test`): list wheel and
  Down clearing; picker wheel (hue, grid, G, Shift), nudges, `[Cancel]`/`[OK]`/`[Default]`, title
  `✓`; compact box (13 rows, flags, no buttons, `✗`, a flag); each action control; `slotAtSample`
  table; `ofToken`; `clickable`; `ScriptCells` replaying `tests/gui/theme_mouse.txt` at 140×40;
  stub backend (hand, wheel repaint of the list's first row, `[Cancel]` restores `#569CD6`).
- `tests/scenarios/86_theme_mouse.txt` (pty, SGR wheel and clicks).
- `tests/gui/theme_mouse.txt` (mouse-only, `r9` in `scripts/gui-smoke.sh`).
- `LeanTests/Unit.lean` ThemeEdT and `F4Fixes` needed no edits: none of their checks indexes the
  field columns, and `pickerFits` compares with `compactH`; both stay green, as do
  `72_theme_editor` and `tests/gui/f4_theme.txt` (via gui-regress).
- `scripts/mac-drive.sh wheel <x> <y> <n> [shift]` (JXA `CGEventCreateScrollWheelEvent2`) added
  for the real-input check.

## Open issues

- The mini infoview shows 5 rows, so its message row (`msgWarning`) is mapped but never on screen
  in the sample.
- When fewer than 13 rows are free on both sides (a very small window: `f4_picker_small.png` at
  100×24 with the panel open), `placeBox`'s pre-existing last case cuts the box to the area, so
  the flags row can be cut there; the title's `[✓][✗]` stay.
- `listTop` (pre-existing) follows the buffer's scroll line, which mouse selection does not move,
  so after a sample press the list may re-scroll to keep the new selection at its bottom edge.
- Wheel direction for the picker values follows "down = Right/Down"; a user may expect wheel up
  to increase. Revisit in QA-1 if it reads wrong.
