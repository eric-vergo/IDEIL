# WP3-U10b status: theme editor page and colour picker

**Done.** "Preferences: Color Theme Editor" (palette, "Edit theme…" in the Color Theme list,
View > Color Theme Editor in the macOS menu) opens a read-only `Color Theme` tab: the 74 slots
under group headers with fg / bg swatches, hex and flags on the left, and on the right a live
sample file drawn by the real editor row (keywords, docstring, string, number, char, attribute,
`sorry`, `#eval`, a selection, git marks, a warning and an error with lenses), a mini infoview
with coloured goal terms and a status strip. Enter / `b` open the colour picker (hue strip,
16 × 8 saturation / lightness grid, R / G / B / hex fields, Bold / Italic / Underline / Reverse,
new / old swatches) on the fg / bg; edits apply live to every tab; Esc in the picker restores,
Enter keeps; `i` / `u` / `d` on the list; mouse press / drag in both shells, GUI pointing hand and
rounded box. `[Save]` / Ctrl-S write `~/.config/ideil/theme.conf` (even with `IDEIL_THEME=off`),
`[Reset]` / "Preferences: Reset Theme" restore Dark+, `[Light+]` applies Light+. Light+ borders
darkened to `#CECECE` (QA6-112).

Files: `Ideil/UI/ColorPicker.lean`, `Ideil/UI/ThemeEditor.lean`, `tests/fixtures/theme_sample.lean`,
`tests/scenarios/72_theme_editor.txt` (new); hooks in `Ideil/UI/{State,App,Commands,Run,RunTheme,
Update,View,ThemeSpec}.lean`, `Ideil/Project/ThemeFile.lean` (`saveHome`), `IdeilGui/{Loop,Menu}.lean`,
`LeanTests/{Unit,GuiFeatures}.lean`; docs `docs/THEMES.md`, `docs/MAC-APP.md`,
`tests/scenarios/README.md`. Decision: `docs/decisions/WP3-U10b-theme-editor.md`.

Deviations: key hook before the key map (not in `baseKey`); `ThemeEditorState` declared in
`ColorPicker.lean`; HSL as floats; hue keys 15° / Shift 1°; left list ≥ 48 columns; scenario 72.

Open (for QA-4): the picker box is 40 × 14 and is cut when the list area is shorter than ~16 rows
(tiny windows); typing hex into the picker cannot use `b`/`d` shortcuts (they are hex digits);
no "Save As…" (Save writes the theme file or `~/.config/ideil/theme.conf`); the 16-colour TUI
shows the edited colours quantised (the picker's grid too); the spec name is not changed by
edits.
