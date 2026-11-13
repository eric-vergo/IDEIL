# WP7-TH2: the theme designer's slot metadata

2026-11-13, TH2. The theme designer groups the 188 slots into tabs by what they paint, shows each
value's contrast against every surface it is drawn on, and checks that what it calls drawn is what the
sample scenes draw. `Ideil/UI/ThemeSlot.lean` gains that metadata as functions; the constructors,
`all`, `group` and `key` are unchanged, so the generator's slot list, `ThemeVsCode.lean` and the tables
of `docs/THEMES.md` stay valid.

## One table, projections for the parts

- **Chosen: one `info : ThemeSlot → Info` match, one line per slot, with `tab`, `heading`, `paints`,
  `surfaces`, `surface`, `drawnIn` as projections.** All the facts about a slot sit on one line, so a
  reviewer (or the package that draws a slot) changes one place.
- *Five separate matches of 188 arms each*: the same facts spread over five places. Rejected.
- Slots are indexed by their position in `all` (`index`); no new index.

## Names

- `section` is a Lean keyword, so the subheading is `heading` (with `headings tb`, the designer's
  order of a tab's subheadings, written out rather than derived from `all`, whose order would put
  "Plain text" first on Syntax).
- `surface` is the usual surface (the first of `surfaces`): the card's "contrast against every surface"
  needs them all, a declared pair needs one.

## What a slot paints

- **Chosen: `Paints` = text, mark, fill, text on its own fill, mark on its own fill.** Text and marks
  have different WCAG targets (4.5:1 and 3:1), and the card needs to know whether a slot is a
  foreground, a surface or both. A slot with its own surface lists itself first among its surfaces.
- *Two booleans (uses foreground, uses background)*: loses the text/mark distinction. Rejected.

## Front ends

- **Chosen: three front ends, `gui` (pixel chrome), `guiCells` (`IDEIL_PX_CHROME=off`) and
  `terminal`, as a `Reach` record per slot, with `drawnIn fe` to compare against measured scenes front
  end by front end.** The painters differ between all three: the pixel chrome replaces the cell tab
  strip, status line, panel edge and find edge; the cell GUI keeps them; the terminal ignores the
  decorations and draws its own borders. With only "GUI" and "terminal", `panel.edge` and
  `panel.findEdge` would be neither drawn nor undrawn.
- *Two front ends, GUI meaning pixel chrome*: `panel.edge` and `panel.findEdge` would join the
  undrawn list although `IDEIL_PX_CHROME=off` draws them. Rejected.
- **A slot read as the fallback of another counts as drawn** (`chrome.tabActiveBg` under an unset
  `chrome.widget`, `chrome.header` under an unset `infoview.case`): a theme that leaves the first slot
  `default` shows it. A measured scene of one preset can therefore show fewer slots than `drawnIn`
  says; the comparison has to take the preset into account.

## How the facts were found

The painters were read, not the docstrings: every `get`, `bgOr`, `fgOr` and `slotFg` read of a slot in
`Ideil/UI/Px*.lean` and `IdeilGui/Palette.lean`, every use of a `Theme` field in the cell views, and the
branches on `isGui`, `pxGeom` and `InfoviewState.gui` around them; then which cell rows are tiles in
the pixel GUI (the editor groups, the infoview body, the panel body; `Layout/Cells.lean`). The GUI suite
re-checks the pixel half mechanically: every slot a `Px*` file or the palette reads must count as drawn
there.

Findings beside the 41 undrawn slots (whose list in `docs/THEMES.md` is confirmed): `infoview.goal`,
`hyp`, `turnstile` and `case` are drawn by the pixel GUI only (`InfoviewState.gui` is
`pxGeom.isSome`); `panel.edge` and `panel.findEdge` only by the cell GUI; `chrome.border`,
`chrome.borderActive` and `chrome.helpBorder` only by the terminal; `chrome.tabBar`,
`chrome.confirm` and `chrome.promptBorder` only in cells.

## Defaults taken, pending the owner's review

- Tab labels "Status and Git", "Info and Panel", "Terminal" (the brief's words; the mock-up shortens
  them to "Status+Git", "Info+Panel", "Term", which the designer's interface may do).
- Diagnostics, messages and the error lens are on Status and Git (the severity colours), as the mock-up
  files them, not on Editor.
- `chrome.header` (pane headings) and `chrome.accent` are on Workbench; `editor.linkActive` on Widgets
  (Hover); `panel.findEdge` and `chrome.helpBorder` on Widgets (Widgets and find); the list slots on
  Workbench (Lists).
- The sixteen ANSI colours are text on the terminal panel, the panel and the editor.
