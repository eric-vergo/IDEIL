# WP3-U4: elaboration progress bar + error lens

## Decision

- **Bridge**: nothing new was needed. E1b already tracks `loc.lastProgress` and emits
  `EngineUpdate.progressLine := some p` on change (`p` = the engine's `progressLine` while busy,
  `none` when idle, reset on a tab switch), `applyEngineUpdate` stores it in
  `EditorDoc.progressLine`, and the label already reads `<kind> ⟳ L42` for every engine kind.
  U4 only factored the tag into a pure `EngineBridge.progressTagOf progress? errored` (unit
  checked in `GuiFeatures`, since `Unit.lean` does not import the bridge).
- **Progress bar** (`View.drawEditorRow`, both shells): the marker cell (`gutter.x + gutter.w - 1`)
  of every row with `line ≥ progressLine` shows `▎` (U+258E) in `th.progress`, unless the row
  has a diagnostic marker (`E/W/I` win: `diagsOnLine` non-empty, which includes rows inside a
  multi-line diagnostic). The leading gutter cell is untouched (U8's declaration marks).
- **Error lens** (`View.drawLens`, called from `drawEditorRow` after the text, before the `»`
  mark): when `State.errorLens`, the first diagnostic of `diagsOnLine line` (most severe first)
  whose `start.line == line`; text = first line of its message, trimmed; drawn at `x + 2` (`x` =
  the cell after the drawn text) with `ellipsize msg (right - x - 2)`, style `th.lens sev` with
  the row's background (current-line bg) when the style has none. Skipped when fewer than 6
  cells remain, when the row is cut on the right (`»`), or for an empty message. It starts two
  cells after the text, so it never covers the selected line-break cell or the cursor (which is
  at most at the line end); it is screen-only, so the mouse maps clicks beyond the text to the
  line end as before (unit checked).
- **State / command / env**: `State.errorLens : Bool := true` (appended field);
  `initialState` sets it from `IDEIL_ERROR_LENS` (`off` disables; both shells use
  `initialState`); `Command.toggleErrorLens` "View: Toggle Error Lens" (appended, no key, palette
  only), handled in `RunCore.handle`: flips the flag, message "Error lens on/off", `#[.redraw]`.
- **Theme**: `Theme.progress : Style` (Dark+ `{ fg := #E09030 }`, `dark16` `std 3`) and
  `Theme.lens : Severity → Style` (Dark+ `#F14C4C` / `#CCA700` / `#3794FF`, `dark16` `bright 1` /
  `std 3` / `std 4`, all italic). `ThemeSpec.themeSlot?` now reads the `progress` / `lens*` slots
  from the `Theme` (so `darkPlus`/`dark16`/`darkPlusGui` are still projected from the structures,
  U10a's rule), the corresponding `darkExtras`/`extras16` cases were removed, and `Theme.ofSpec`
  maps the slots back. `themeDiff` (unit) compares the new fields. Light+: progress `#B86E00`,
  lens `#C72E0F` / `#9A6E00` / `#1A85FF` italic (darker than the diagnostic colours, legible on
  white).
- **Harness**: `tests/pty/harness_py.py` defaults `IDEIL_ERROR_LENS=off`, so no existing scenario
  changed; scenario `65_progress_lens.txt`.

## Deviations

- Scenario number 65 (52 in the plan; 52-64 are taken or reserved).
- "Dimmed" is the lens slot colour itself (the `Style` has no dim/faint attribute); the lens
  differs from code by italic and by having no underline.
- The Dark+ progress slot changed from U10a's placeholder `#0E70C0` (VS Code's blue progress bar)
  to the spec's orange `#E09030`. A `theme.conf` saved before U4 keeps its saved values for these
  slots (blue progress, non-italic lens).
- `scripts/gui-drive.sh` does not set `IDEIL_ERROR_LENS=off` (it is U9's area and the GUI
  regression fixtures show no diagnostics on the checked rows; gui-regress passes with the lens on).

## Tests

`LeanTests/Unit.lean` `u4Tests` (18 checks): `▎` on rows ≥ 3 in `th.progress`, `E` beats progress,
`some none` clears, leading cell untouched, theme colours; lens text = first line of the most
severe diagnostic at `x + 2`, italic + severity fg, only on the start line, absent when off,
ellipsized at the right edge, absent under 6 cells and on `»` rows, after the selected line break;
a click on the lens puts the cursor at the line end; toggle flips + redraws, palette title; status
shows `supervised ⟳ L42`. `themeDiff` covers `progress` / `lens`. `LeanTests/GuiFeatures.lean`
section 17: lens in the GUI frame when on / absent when off, in the stub's draw log;
`progressTagOf`. Scenario `65_progress_lens.txt` (embedded engine, `IDEIL_ERROR_LENS=on`).
