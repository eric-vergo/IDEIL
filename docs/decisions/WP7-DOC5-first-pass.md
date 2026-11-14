# WP7-DOC5: choices of the first documentation pass

## 1. Which screenshots

The brief named the `theme-editor` and the Welcome shots. Every other shot made by `scripts/docs-shots.sh` also
predated the activity bar's Library icon and the status bar's `F1 commands`, so they were regenerated too, the same
way (hidden background instances under the GUI lock, watch mode off for docs-shots). Alternative: regenerate only the
named two and list the others as stale. Taken: regenerate, since the manual should show the app as it is and the
runs disturb nothing. The blueprint shots need a built blueprint project and were left.

## 2. What docs/THEMES.md is

It had grown as a changelog of the theme work (headings and paragraphs per package). Rewritten as the maintainers'
reference: the presets, the designer's keys and contrast targets in one table, the terminal's colour query, the file
format, where the VS Code presets come from, import and export, the slot keys, the designer's metadata, recipes,
the pixel chrome's colours. What the user sees and does is in the manual's guide chapter, how it is built in the
architecture chapter; the document points to both. The two blocks the tests read (the generated Dark 2026 table and
the undrawn-slot list) are kept byte for byte.

## Defaults taken, pending the owner's review

1. All manual screenshots but the blueprint ones regenerated (section 1).
2. docs/THEMES.md as a reference without history (section 2).
3. The new FEATURES rows keep the matrix's existing `Package` column with the package id, as every row of that
   section does; the chapters and THEMES.md carry no package ids.
