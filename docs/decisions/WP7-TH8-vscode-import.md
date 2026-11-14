# WP7-TH8: importing and exporting VS Code colour themes

Package TH8 (round 7), one of the four theme designer extras the owner chose. The specification is
the package's brief (no block in `docs/PLAN-7.md`).

## What was built

- `Ideil/Project/ThemeImport.lean`: the import as a pure function of a theme file's text and the
  texts of the files it includes (`ofTexts`), the reading of those files with the limits (`load`),
  and the export (`exportText`, `save`). In the Project layer because it uses Lean's JSON parser,
  which the UI core may not import.
- The slot to VS Code key map is emitted by `scripts/gen-theme-vscode.py` into
  `Ideil/UI/ThemeVsCode.lean` (`KeyRow`, `keyMap`, `nullFallbacks`), with the token fallbacks
  (`TOKEN_FALLBACK`); the presets' tables are unchanged.
- Commands `importVsCodeTheme`, `exportVsCodeTheme` (palette, View menu after Save Theme, the
  designer's `I` and `E`); the path pick kinds `themeImport` and `themeExport`; the jobs
  `importTheme`, `exportTheme`; the designer's import preview (`ThemeEditor/Import.lean`).

## Choices between alternatives

1. **How the preview shows the imported theme.** (a) The imported theme becomes the theme in use
   while it is previewed, the theme it replaced remembered; (b) the preview alone draws the
   imported theme while the window keeps the old one. Taken: (a). It is what VS Code's Color Theme
   pick does (the whole workbench previews the theme under the selection; Esc reverts), and the
   preview, its probes, the Check page's counts and the pair job all already follow the theme in
   use, so no second theme has to be threaded through them. Cancel is a `setTheme` of the
   remembered spec; the designer's recipe and undo history are not touched while previewing (the
   recipe job is not issued meanwhile), so Cancel leaves everything as it was.
2. **When Fit runs.** At Accept, through the existing recipe job (off the main thread, as for any
   theme set from outside the designer), not inside the import job: the brief asks for it, a
   cancelled import costs no fit, and the counts do not need the fit (contrast problems are the
   imported theme's declared pairs below their target, `ThemeRules.failures`).
3. **Round trip of an export.** VS Code's keys cannot carry every slot (two slots on one key with
   different colours, alpha keys, slots without a key, `reverse`, the radius). Taken: an `ideil`
   object in the exported file with the exact style of exactly the slots whose import of the VS Code
   part differs; VS Code ignores unknown top-level properties. The alternative, accepting a lossy
   round trip, would fail the acceptance. Dark 2026 needs no `ideil` object at all.
4. **Links in include paths.** Refused when any component of the path below the theme's folder is
   a link, rather than followed when the target stays inside: simpler to state and to check, and
   no real theme needs a link.
5. **Numbers in a theme file.** A number longer than 32 characters or with an exponent is read as
   `0` before the JSON parser sees it (a theme has no use for one; parsing such numbers costs
   time), and nesting deeper than 64 levels is refused.

## Defaults taken, pending the owner's review

- Unset keys stay `.default` (the brief); VS Code would show its registry default there. The
  surface an alpha colour is blended onto follows VS Code's null fallbacks, then the editor
  background, then `#1E1E1E` (dark) or `#FFFFFF` (light).
- Import in the app uses the native Open panel; export always uses the path prompt (there is no
  native save panel and no new Objective-C may be added), prefilled with
  `<start folder>/<theme-name>-color-theme.json`. VS Code itself has neither command; its
  "Developer: Generate Color Theme From Current Settings" opens the JSON in an editor instead.
- Export refuses a path that is not `.json`, the theme file in use, and an existing file that is
  not a colour theme; an existing colour theme is replaced without asking.
- Generic token fallbacks: `keyword.control`, `storage.type`, `storage` for keywords; `support.function`,
  `entity.name` for functions; `variable` for variables and properties; and so on
  (`TOKEN_FALLBACK`).
- The theme's name is the file's `name` cleaned as theme names are (`ThemeFile.cleanName`), else
  the file name without `.json`.
- While a preview is shown only viewing keys act (pages, rows, scenes, `v`), and a press only on the
  toolbar and the page pills.
- `ThemeRecipe.inferLinks` (near-equal link candidates) is not applied after the fit: links would
  move colours away from the imported values.

## References

- `docs/status/WP7-TH8.md`, `docs/THEMES.md`, the manual's Themes chapter (guide and architecture).
