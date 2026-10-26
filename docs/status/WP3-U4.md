# WP3-U4 status: elaboration progress + error lens

**Done.** The gutter's marker cell shows `▎` in `th.progress` from the elaborating line to the
end of the file while the engine is busy (diagnostic markers win; the leading cell stays U8's),
cleared when idle; the status label reads `<kind> ⟳ L42` (E1b's bridge, tag factored into
`EngineBridge.progressTagOf`). The error lens draws the first line of each line's most severe
diagnostic two cells after the text, ellipsized, italic in the severity colour (`th.lens`);
never on `»` rows or with fewer than 6 cells; `State.errorLens` (default on,
`IDEIL_ERROR_LENS=off`), palette "View: Toggle Error Lens". Both shells.

Files: `Ideil/UI/Theme.lean` (`progress`, `lens`, `lensDefault`, `lens16`), `Ideil/UI/ThemeSpec.lean`
(slots read from / mapped to the new fields; Light+ values), `Ideil/UI/View.lean` (`drawLens`,
`drawEditorRow`), `Ideil/UI/State.lean` (`errorLens`), `Ideil/UI/Commands.lean`
(`toggleErrorLens`), `Ideil/UI/RunCore.lean` (handler), `Ideil/UI/App.lean` (env),
`Ideil/UI/EngineBridge.lean` (`progressTagOf`), `LeanTests/Unit.lean` (`u4Tests`, `themeDiff`),
`LeanTests/GuiFeatures.lean` (section 17), `tests/pty/harness_py.py` (`IDEIL_ERROR_LENS=off`),
`tests/scenarios/65_progress_lens.txt`, `tests/scenarios/README.md`, `docs/THEMES.md`.
Decision: `docs/decisions/WP3-U4-progress-lens.md`.

Deviations: scenario 65 (not 52); Dark+ `panel.progress` changed from `#0E70C0` to `#E09030`;
"dimmed" = the slot colour (no faint attribute).
