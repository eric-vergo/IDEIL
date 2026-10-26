# WP3-U10a status: data-driven theme

**Done.** Themes are data: `ThemeSlot` (74 slots, 8 groups, text keys), `ThemeSpec` (`name`,
`styles`, `radiusPx`; `get? get set overlay complete isComplete`), presets `darkPlus`,
`darkPlusGui` (= `Theme.gui`, darkPlus + a 7-slot GUI overlay), `dark16`, `light` (VS Code
Light+), a text format (`toLines` / `ofLines`, round trip exact), `Theme.ofSpec spec caps`
(quantised for 16/256 colours), the theme file `~/.config/ideil/theme.conf` with `IDEIL_THEME=
path|light|dark|off`, `State.themeSpec / caps / themeCustom? / themeStart?`, `State.setTheme`,
`initTheme`, `darkPreset`; commands Color Theme… (quick pick of the presets + Custom), Save
Theme (`Cmd.io (.saveTheme spec)` → `AppMsg.themeSaved`), Dark+ (Reset), Light, Dark 16-Colour,
Custom; live apply with a full repaint (`Cmd.redraw`). Default-theme frames are unchanged in
both shells (unit field-wise equality, GUI stub frame + log identity, every pty scenario,
gui-smoke and gui-regress).

Files: `Ideil/UI/ThemeSlot.lean`, `Ideil/UI/ThemeSpec.lean`, `Ideil/UI/RunTheme.lean`,
`Ideil/Project/ThemeFile.lean` (new); hook lines in `Ideil/UI/State.lean` (import, `AppJob.saveTheme`,
an appended field block), `Ideil/UI/AppMsg.lean` (`themeSaved`), `Ideil/UI/Commands.lean`
(6 constructors, titles), `Ideil/UI/QuickPick.lean` (`titleOverride?`), `Ideil/UI/Run.lean`
(handler), `Ideil/UI/Update.lean` (`.app (.themeSaved ok)`), `Ideil/UI/View.lean` (`render`:
`fillDefaults`), `Ideil/UI/App.lean` (`initialState` reads the theme, `run` uses `initTheme caps`,
the `.saveTheme` job), `IdeilGui/Loop.lean` (`initTheme {}` instead of `Theme.gui`),
`LeanTests/Unit.lean` (`ThemeTests`, 42 checks), `LeanTests/GuiFeatures.lean` (section 15,
4 checks), `tests/scenarios/62_theme_light.txt`, `tests/pty/harness_py.py` (`IDEIL_THEME=off`),
`scripts/gui-drive.sh` (`IDEIL_THEME=off`), `docs/THEMES.md`.
Decision: `docs/decisions/WP3-U10a-theme-data.md`.

Deviations: two extra commands (`themeDark16`, `themeCustom`) so every quick-pick item is a
command; `tabActiveBg` and `sidebar` slots added (existing `Theme` fields); the presets are
projected from `Theme.dark`/`dark16`/`gui` (`ofTheme`) rather than `Theme.dark` becoming a
wrapper over `ofSpec` (keeps the structure defaults the single source, same equality).

Open (for U10b / QA-4):
- Hard-coded colours outside `Theme` still ignore the spec: `Infoview` (`targetStyle` cyan,
  `insertedStyle` green, …), `View` status-bar/prompt literals, `IdeilGui.Raylib.defaultFg/Bg`
  (masked by `fillDefaults` when `editor` has colours). The `info*`, `lens*`, `git*`, `diff*`,
  `accent`, `success`, `commandBar`, `breadcrumbFg`, `indentGuide`, `progress`, `borderActive`,
  `currentLineBorder` slots exist for the packages that will draw them.
- Light+ in a 16-colour terminal quantises to ANSI white/black; legibility not reviewed (QA-4).
- U10b live edits: call `setTheme` and emit `Cmd.redraw` (or rely on the cell diff).
- Light+ was checked only by tests and the pty scenario, not by eye in the GUI.
