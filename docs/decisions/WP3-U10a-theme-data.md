# WP3-U10a: data-driven theme

## Decision

- **`ThemeSlot`** (`Ideil/UI/ThemeSlot.lean`): 74 slots in 8 groups (Editor 12, Tokens 13,
  Semantic 3, Chrome 21, Infoview 5, Panel 6, Diagnostics 9, Git 5): the plan's list plus
  `tabActiveBg` and `sidebar`, which `Theme` already has fields for (U1). `all` (editor order),
  `group`, `key` (`token.keyword`, `editor.selection`, `chrome.accent`, `editor.text` for the
  `editor` slot), `ofKey?`, `index`.
- **The presets are projected from today's themes, not the other way round.** `Theme.dark` /
  `dark16` / `gui` stay literally as they were in `Ideil/UI/Theme.lean` (the `Theme` structure's
  defaults are Dark+, and every `{} : Theme` in the code is Dark+); `ThemeSpec.ofTheme t name
  extras` reads each slot back out of a `Theme` (`themeSlot?`; the slots `Theme` has no field for
  come from `darkExtras` / `extras16`). So `darkPlus := ofTheme Theme.dark`, `dark16 := ofTheme
  Theme.dark16`, `darkPlusGui := ofTheme Theme.gui`, and `Theme.ofSpec (ofTheme t) {}` is `t`
  field for field (unit-checked for all three, the function fields at every `Lex.Kind` /
  `Severity`). No colour value is duplicated, and nothing outside the theme modules changed.
- **`Theme.gui` is a preset** (`ThemeSpec.darkPlusGui`, name "Dark+"), equal to
  `darkPlus.overlay ThemeSpec.guiOverlay` (7 slots: current line, tab bar, active tab, border,
  panel header, popup, sidebar; unit-checked). `State.darkPreset` is the shell's built-in Dark+:
  `darkPlusGui` when `isGui`, `dark16` when `!caps.has256`, else `darkPlus`. "Dark+" in the
  Color Theme list and `resetThemeDark` use it, so Reset in the GUI gives the GUI chrome back.
  `IdeilGui.run` now calls `st.initTheme {}` instead of setting `Theme.gui`; the stub frame and
  the stub's draw log are identical (GuiFeatures section 15).
- **`Theme.ofSpec sp caps`**: one lookup per slot when the theme is built; `token` indexes a
  16-entry array, `diag` / `messageFg` match on three bound values. Colours are run through
  `Ansi.quantize caps` unless `caps.full` (the GUI and truecolour terminals: unchanged). The
  terminal output is the same either way (`quantize` is idempotent and `Ansi` quantises again).
- **Start-up**: `initialState` reads `IDEIL_THEME` / `theme.conf` synchronously
  (`ThemeFile.load` → `themeStart?`, `themeCustom?`) and ends with `.initTheme {}`; the
  terminal's `run` calls `st.initTheme caps` where it used to swap in `Theme.dark16`, the GUI
  `st.initTheme {}` after `isGui := true`. `themeStart? = none` means "the shell's Dark+".
- **Live apply**: `State.setTheme sp` sets `themeSpec` and `theme := Theme.ofSpec sp caps`
  (one `Theme` serves every tab and pane). The theme commands also emit `Cmd.redraw`, which both
  shells already turn into `prev := none` (full repaint); no `themeVersion` was needed.
  U10b's live edits should do the same (or rely on the cell diff, which already repaints every
  changed cell and re-sends changed decos).
- **Light themes paint the defaults**: `View.render` runs `Screen.fillDefaults s.theme.editor`,
  which gives every cell still at `Color.default` the editor's fg/bg when `editor` has explicit
  colours. A no-op for `editor := {}` (both Dark+ presets), so no default-theme frame changes.
  Without it the GUI's light theme would show `#1E1E1E` everywhere the views draw `{}`.
- **Commands** (appended after `copyPath`): `colorTheme`, `saveTheme`, `resetThemeDark`,
  `themeLight` (pinned) plus **`themeDark16`** and **`themeCustom`** (deviation: the Color Theme
  quick pick's items are `PickAction.command`s, so each preset needs a command). Titles
  "Preferences: Color Theme…", "Preferences: Save Theme", "Preferences: Dark+ Theme (Reset)",
  "Preferences: Light Theme", "Preferences: Dark 16-Colour Theme", "Preferences: Custom Theme
  (theme.conf)". No key bindings. Handler `Ideil/UI/RunTheme.lean` (`RunTheme.handle` in
  `Command.handlers`).
- **Quick pick**: the list is a `.symbols`-mode pick with `QuickPickState.titleOverride?`
  (new field, default `none`) = "Color Theme (Enter applies, Esc closes)"; the current theme's
  item has detail `current`.
- **Saving**: `Cmd.io (.saveTheme spec)` → shell task `ThemeFile.save` (writes `sp.complete`
  in the text format, `mkdirAll` first) → `AppMsg.themeSaved ok` → `State.themeSavedMsg`
  (message; `themeCustom? := themeSpec` on success). With `IDEIL_THEME=off` there is no file
  and Save reports "Theme not saved".
- **Text format** (`docs/THEMES.md`): `toLines` writes `name`, `radius`, then every slot in
  `ThemeSlot.all` order; `ofLines` folds lines over `darkPlus.complete`, so missing slots keep
  Dark+, unknown keys / words / malformed colours are ignored, and `ofLines ∘ toLines = id` on
  complete specs (all four presets unit-checked). Colours print as `#RRGGBB` (upper case; either
  case parses), `idx:N`, `std:N`, `bright:N`, `default`; an empty style prints `default`; a
  style with only a background prints `fg:default bg:…`.
- **Harness**: `tests/pty/harness_py.py` sets `IDEIL_THEME=off` by default, `scripts/gui-drive.sh`
  passes it too (the user's theme file must not change test frames).

## Tests

`LeanTests/Unit.lean` `ThemeTests` (42 checks): slot keys unique / `ofKey?`; presets complete
and round-trip; `complete` fills; `ofSpec` of the three projected presets field-wise equal to
`Theme.dark` / `gui` / `dark16`; `guiOverlay`; the text-format examples; colour parsing;
`ofLines` with unknown keys / comments / garbage; Light+ colours; quantisation at 16/256;
`ThemeFile.choose` for `light` / `off` / a path (temp file); `IDEIL_THEME=light` start state
renders `theorem` with fg `#0000FF` and fills default cells, the dark start leaves them;
`initTheme` picks `dark16` / `darkPlusGui`; commands (`themeLight` → `#[.redraw]`, reset, the
pick with 3 / 4 items, Enter on Light+, `saveTheme` job, `themeSaved`). `LeanTests/GuiFeatures.lean`
section 15: GUI start spec, frame and stub log identical to `Theme.gui`'s, light in the GUI
paints every cell. Scenario `tests/scenarios/62_theme_light.txt` (`IDEIL_COLORS=24`,
`IDEIL_THEME=light`: keyword `fg=0000ff`, comment `008000`, string `a31515`, text black on
white / `#F3F3F3` current line).
