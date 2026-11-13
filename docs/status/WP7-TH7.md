# WP7-TH7 status: the theme designer's Check page

Branch `wt-th7` in `../IDEIL-wt-th7`, from main `fa1dcb86` (TH3, TH5, TH5b, TH6, TH14, FE12 merged;
TH16 not landed: built against the "unknown terminal colours" case). Model: Opus.
Spec: the architecture record's TH7 section (sections 1 to 12 and 14), changed by the owner's
decisions 81 (no colour-blindness view) and 82 (the terminal's colours, TH16). Decision file:
`docs/decisions/WP7-TH7-check-page.md`.

## Findings that shape the plan (measured on main `fa1dcb86`)

- IDEiL Dark has 11 (terminal), 27 (GUI in cells) and 33 (pixel GUI) failing measured pairs, IDEiL
  Light 18, 34 and 45. Most are the terminal scene's program output (colours the program chose,
  and the editor text on the ANSI background swatches the program writes); the rest: border glyphs
  in cells judged as text (4.5) though they are marks (3.0), outlines drawn in their own fill
  colour (1.00), and five real pairs the rule table does not solve (`chrome.dim` on the inactive
  and the menu selection, `chrome.focusBorder` on the button, `chrome.inputBorder` on the
  secondary button, `chrome.listFocusOutline` on the completion selection, `chrome.borderLine` on
  the menu selection in cells).
- Reverse-video pairs exist on darkPlusGui (`panel.selection`): Fix moved the slot's foreground.

## Plan

1. The model (`Ideil/UI/ThemeCheck.lean`): what a measured pair is (counted, the program's
   output, drawn in its own colour, computed, the terminal's own colours), its target (a cell's
   mark ink is a line, 3.0), the Check list (failing measured pairs worst first, then the
   declared ones of slots no scene draws), before/after of Fix, the reason a pair cannot be
   fixed; page counts from it.
2. Fix on the channel actually drawn (reverse video), from the measured colours; `a` jointly per
   value and channel; Fix on a `.default` owner makes an override and says so first.
3. The Check page in cells (`Ideil/UI/ThemeEditor/Check.lean`): rows, selection, keys `f`, `a`,
   `F`, `q`, `c`, mouse (row, Fix, controls); the hint rows list `a` and `F`.
4. Depth (`q`): a job measures every scene's terminal rendition at 256 / 16 colours, attributed by
   position through the truecolour terminal map; the preview shows the rendition with its caption;
   the 16-colour border swap labelled.
5. IDEiL Dark and Light: zero measured failures in every front end (rule table surfaces).
6. Pixels: the Check page's rows and controls in `PxThemeEd`, targets; digest row 25.
7. Tests (`LeanTests/ThCheck.lean`), a pty scenario at 16 colours, a hidden GUI run by mouse.
8. Docs, decision file, BUGS rows, API pages; gate; main merged.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake` and `manual/.lake`); the measurements above.
