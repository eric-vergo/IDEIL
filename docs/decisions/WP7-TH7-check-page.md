# WP7-TH7: the theme designer's Check page

2026-11-13, TH7. Spec: the theme designer's architecture record (package TH7, sections 6.1 to 6.4),
changed by the owner's decisions 81 (no colour-blindness view) and 82 (the terminal's colours are
asked for by TH16). Status: `docs/status/WP7-TH7.md`. Code: `Ideil/UI/ThemeCheck.lean`,
`Ideil/UI/ThemeCheck/Depth.lean`, `Ideil/UI/ThemeEditor/Check.lean`, `ThemeRecipe.fixOn` /
`fixJointOn` / `inkIn` / `setInk`, `Paint.cellRole`, the Check page's rows in `ThemeEditor/Pages.lean`
and `PxThemeEd`, `AppJob.themeDepth`. Tests: `LeanTests/ThCheck.lean`,
`tests/scenarios/TH7_check_depth16.txt`, `tests/gui/check_mouse.txt`.

## 1. Which measured pairs are judged

Measured on main `fa1dcb86`, IDEiL Dark had 11 (terminal), 27 (GUI in cells) and 33 (pixel GUI)
failing measured pairs, and Dark 2026's Editor page kept 16 `editor.text` failures after `a`.
Most were the terminal scene's program output: text in the 256 and 24-bit colours the program
wrote, and the editor's default text on the ANSI background swatches it wrote.

- **Chosen: a pair is judged unless the theme does not decide it** (`ThemeCheck.kindOf`): a side
  is the terminal program's own colour, or the surface is an ANSI colour (a background the program
  wrote: the theme's ANSI colours are a surface nowhere else); the ink is drawn in its own
  surface's colour (an outline in its fill's colour, ratio 1 by construction); a side is computed
  (a blend, a tint, alpha); a side is a fixed colour outside the theme (file and completion icons);
  a side is the terminal's own colour (not measurable). These are listed as information, never
  counted, never fixed. The ANSI colours as text on the terminal's background stay judged (that
  pair is the theme's: `terminal.black` on Dark 2026 is 1.13 and Fix raises it).
- *Judge every measurable pair and let Fix all report the conflicts*: the editor text can never
  meet both its background and bright swatches, so every theme, IDEiL's included, would carry
  failures nobody can act on. VS Code does not hold themes to this either: its terminal raises the
  contrast of such text at draw time (`terminal.integrated.minimumContrastRatio`). Rejected.
- *Move the program's pairs to the Terminal page*: they would still be counted. Rejected.
- The page counts, the list column's ratios, the card and Fix all read the same judgement, so the
  numbers agree everywhere.

## 2. A mark slot's ink in cells is a line

Borders drawn as box characters in cells were judged as text glyphs (4.5:1); in pixels the same
borders are line ops (3:1), and TH2 declares the slots as marks. **Chosen**: `Paint.cellRole` makes
a cell's ink a line when its slot (owner, else drawn) is a mark slot, for the pairs and for the
probe line. *A per-character test (box-drawing glyphs)*: the decode keeps no glyphs per element and
the slot's own declaration says the same. Rejected.

## 3. Fix acts on the channel actually drawn, from the measured colours

For a reversed cell the ink is its slot's background, but Fix moved the slot's foreground, so a
pair showed "meets" while the measured pair failed (TH5b's note; Dark+ GUI's problem-list
selection, 1.09). **Chosen**: the Check list carries the ink's slot and whether its background is
the ink (`ThemeCheck.inkSlot?`), and Fix (`ThemeRecipe.fixOn`, `fixJointOn`) starts from the colour
measured and writes the drawn channel (`setInk`). The owner of the ink is the slot written, so a
`.default` owner becomes an override; the row says so before Fix is pressed and the hint row after.
`fixPairIn` and `fixJointIn` are `fixOn` and `fixJointOn` on the slots' own colours, unchanged for
their callers.

## 4. Declared pairs only for slots no front end draws

The record uses declared pairs "only for slots no scene draws". Per front end that listed every
GUI-only border as a failure in the terminal. **Chosen**: a declared pair joins the list only when
its slot is drawn by no front end (`ThemeSlot.drawn`) and in no measured pair, shadows apart (a
shadow is a cue of depth on the dark side of what it is under, not a mark to read; this closes
QA10-TH3-01 for the Check page).

## 5. IDEiL Dark and IDEiL Light: the rule table solves the surfaces the scenes measure

After 1 to 4, IDEiL Dark and Light still failed five pairs the scenes draw but TH2's surfaces did
not list: `chrome.dim` on the inactive list selection and the menu selection,
`chrome.focusBorder` on the button, `chrome.inputBorder` on the secondary button,
`chrome.listFocusOutline` on the completion selection, `chrome.borderLine` on the menu selection
(cells). **Chosen**: add those surfaces to TH2's table, so the rules solve them. Both presets now
have no failure in any front end; their colours changed (frame digests re-recorded for those two
presets only), and `chrome.borderLine` now moves with the accent seed (it is solved on the
accent's solid fill), which TH3's seed test allows as "what the seed can affect".
*Override the five slots in IDEiL's recipe*: a preset that is its rules would carry hand-set
values. Rejected.

## 6. Depth

The record's design, built as written: a job (`AppJob.themeDepth`) measures every scene's terminal
rendition at 256 or 16 colours, attributed by position through the truecolour terminal map, with
the colours that depth draws (entries 0 to 15 the theme's ANSI colours, or TH16's); the 16-colour
border swap is labelled from the attribution (a colour that is not the quantised value of the slot
the map names), shown as one line under the controls. The preview's own scene at that depth is
drawn on the reducer's step (one render). Fix and Fix all work on the 24-bit colours and say so at
a reduced depth.

## 7. No colour-blindness view

Decision 81: no simulation code, no view, no controls; `c` says the view is not available. TH1's
`simulateWith` / `simulate?` (which answers `none`) and `PreviewView.cvd` were left as they are;
the Check page's modules hold no simulation (a test reads them).

## Defaults taken, pending the owner's review

1. The program's own colours (its output and the background swatches it writes) are not judged
   (section 1).
2. A border drawn in cells is judged at 3:1, as in pixels (section 2).
3. Declared pairs only for slots no front end draws; shadows never (section 4).
4. Five surfaces added to TH2's table so that IDEiL's presets pass (section 5).
5. `F` (Fit to theme) refits the recipe to the theme as it is now, in the recipe job, never from the
   theme file; the colours do not change and `z` takes the old recipe back.
6. `Enter` on the Check page shows the failure's value on its own page with its card; `q` cycles
   24-bit, 256, 16 on every page; the page counts stay the 24-bit counts at a reduced depth.
7. The Check page's controls are buttons in its second row (`[q 24-bit] [a Fix all] [F Fit]`);
   the header's filter and Contrast control of the mock-up are not built (no function behind them
   in this package).
