# WP3-F4: fix pass for QA-4 (QA6-401..418, QA6-102 hint, Replace in Files title)

Tests: `LeanTests/ThemeDesignerRegressions.lean` (run by `ideil-gui-test`), `helloTests` in `LeanTests/Engine.lean`
(`ideil-engine-test`), real GUI script `tests/gui/f4_theme.txt`
(`GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/f4_theme.txt tests/fixtures/theme_sample.lean`).

## Decisions

- **QA6-401, the sample always shows.** Of the two options in the plan, a mix: `layout` drops the
  infoview while the Color Theme tab is active (a layout override, the preference is kept, so
  every file tab shows it again; F9 / the bar glyph on the theme tab say "The infoview is hidden
  on the Color Theme tab"). The **panel is kept** (the theme editor recolours it live, and
  QA6-402's test case is "the terminal panel open"); instead the sample's 16 lines take priority
  over the mini infoview, which only shows when they all fit with it. `ThemeEditor.geo`: list and
  sample side by side when the area has `listFullW` (= longest key + 28 = 52) + 22 columns (the
  list takes half, at least 52, so keys are never cut); else, in 24+ rows, the sample (≤ 18
  rows, half the area) under the list with a `─` rule; else only the list (keys cut with `…` as
  a last resort). At 140 × 40 with the sidebar and the infoview on, the tab has 112 columns.
- **QA6-402, the picker.** `ThemeEditor.placeBox` places the box with `Hover.place` over the
  whole tab area (list and sample); with fewer than 14 free rows above and below the selected
  row it is the compact box (`ColorPicker.compactH` = 12: title, hue strip, cursor, grid, the
  R G B hex row; no flags or hint, Space/Tab still reach the flags); when even that does not fit
  it goes inside the area over the selected row (top or bottom half), cut to the area.
  `Picker.draw` draws into a box-sized screen and copies the `w × h` corner, so the content never
  runs past the frame (`ThemeEditor.decos` is the same rectangle).
- **QA6-409**: grid lightness rows 100 85 70 50 35 20 10 0 % (8 rows kept, so the box keeps its
  14 rows; white and black stay reachable); `gridCell` picks the nearest row.
- **QA6-410**: `ThemeSlot.bgOnly` (key ends in `Bg`, or `chrome.sidebar`); `openPicker` turns a
  foreground request into the background for those (Enter, double-click, fg swatch).
- **QA6-411**: `Picker.hexErr` / `hexDone`: a non-hex character, or a digit right after six
  applied digits, is refused (`invalid hex: G`, `invalid hex: more than 6 digits`) on the hint row
  and as `invalid` next to the reversed red hex field (so the compact box shows it too); the
  pending input is dropped and the next digits start a new value. `#` first is accepted;
  `.paste` of `#RRGGBB` applies at once.
- **QA6-412**: `setSlotStyle` renames the spec `<name> (edited)` (once). The Color Theme list
  shows such a spec first, `current`, with no action; the list's cursor starts on the `current`
  item (presets too).
- **QA6-413**: `ThemeSpec.ofText` (the file loader) now ignores a line with any bad word as a
  whole (`parseStyle?`); `ofLines` (lenient, used by the round-trip tests) is unchanged.
  `parseColor?` refuses `idx:` ≥ 256 and `std:`/`bright:` ≥ 8. `ThemeFile.badLinesReport` reads
  the file once more at launch for the message `theme.conf: N lines ignored (first: line K)`,
  appended to the start message.
- **QA6-414**: in `Theme.ofSpec` on 16 colours only, `border`, `borderLine`, `panelEdge`,
  `findEdge` whose foreground equals the editor or sidebar background become `bright:0` (or
  `std:7` when that background is itself black / dark grey). The weak grey text was not changed.
- **QA6-404**: `Layout.maxInfoWidth cols sideW` (drag and Ctrl-Alt-Left/Right): with a shown
  sidebar the infoview stops where `sidebarFits` still holds.
- **QA6-405**: `commandBarMouse` checks "preference on, rectangle empty" before toggling.
- **QA6-406**: `UIConfig.clamp` (sidebar 10..200, infoview 20..300, panel rows 3..100) applied in
  `withConfig`; `configSaved` keeps the raw values, so the next debounced save rewrites the file.
- **QA6-407**: `Config.save` / `ThemeFile.save` / `saveHome` return the path; `AppMsg.themeSaved`
  and `configSaved` carry it (default arguments keep old constructors valid). Full paths, no `~`.
- **QA6-408**: `State.infoAuto` (set by the auto-show, cleared by `toggleInfoview`); `uiConfig`
  saves `configSaved.infoview` while it is set.
- **QA6-417**: `Hover.ofAnswer … paneW` wraps at `min 60 text.w - 2`. Goal-term hovers (E2b) are
  unchanged.
- **QA6-418**: `switchTab (record := true)` pushes the place left (`recordNav`; untitled tabs
  are skipped); `jumpToLoc` (back / forward / jumps that already pushed) passes `false`; the
  shell's `openFile` without `goto` records before `openDoc`.
- **QA6-102 hint**: `Supervised` keeps `Conn.hello` (set by the worker's `hello`); `status`
  appends ` [no answer]` to the label and gives the note `worker not responding: a macOS
  permission prompt may be open` once when the worker has not said hello `IDEIL_WORKER_HELLO_MS`
  (10 000) after its spawn. The bridge (`supervisedStalled`) also counts a supervised engine still
  being created 10 s after its op started (the QA-4 case: `lake`'s children blocked before any
  worker existed): status `supervised ○ (worker not responding: …)`, and once the message
  `Engine: worker not responding: …`. Fault `IDEIL_FAULT=worker-hang-hello`
  (`IDEIL_FAULT_HANG_MS`, default 60 000) sleeps before the worker starts; `Supervised.create`
  takes `env` and `helloMs?` for the test.
- **QA6-403**: U+2600-26FF and U+2900-297F joined the fixed font ranges (`c/ideil_gui_font.c`,
  94 lines), so `⚠` / `⤢` come from Apple Symbols at every zoom instead of the on-demand fonts.
- **Replace in Files** query step: title `Replace in Files: find (Enter continues, Esc cancels)`.

## Deviations

- The panel is not hidden on the theme tab (see QA6-401 above).
- At 100 × 24 with the sidebar the tab area is too small for any sample (72 columns, 19 rows):
  the list alone shows there; the picker is the compact box.
- QA6-414's weak greys and QA6-102's root cause (the macOS prompt) are not changed.
