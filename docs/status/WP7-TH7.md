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
- [x] 1-2. `ThemeCheck` (judged pairs, the list, Fix previews lazily for rows in view, Fix all),
      `ThemeRecipe.fixOn` / `fixJointOn` / `inkIn` / `setInk` (the drawn channel), `Paint.cellRole`;
      counts, list column, card and Fix all read the same judgement.
- [x] 3. Check page in cells (`ThemeEditor/Check.lean`, rows in `Pages.lean`), keys `f` `a` `F` `q`
      `Enter` `c`, mouse; hint rows list `a`, `F`, `q`.
- [x] 4. Depth job (`AppJob.themeDepth`, `ThemeCheck/Depth.lean`), the depth view and caption, the
      16-colour fallback summary row.
- [x] 5. IDEiL Dark / Light: 0 failures in terminal, cells and pixels (five surfaces added to TH2's
      table; frame digests of the two presets re-recorded in their own commit `7ef7e993`).
- [x] 6. Pixel rows and targets in `PxThemeEd` (digest row 25 unchanged: the hit digests pass).
- [x] 7. `LeanTests/ThCheck.lean` (32 checks incl. timing), `tests/scenarios/TH7_check_depth16.txt`,
      `tests/gui/check_mouse.txt` (hidden run passes, in `gui-smoke.sh`). The reversed-cell check
      fails on the parent `fa1dcb86` ("no failing pair"), passes here.
- [x] 8. Docs: guide, themes chapter, decision file, FEATURES, coverage row, BUGS QA10-TH7-01..04,
      QA10-TH3-01 closed for the Check page, API pages.
- [x] 9. Main merged twice: `02abdd80` (TH15, TH16, FE13b: conflicts in the ledgers, `Gui.lean`,
      `ThemeEditor.lean`, `Preview.lean`, the frame digests; the Check page now measures with the
      terminal's answered colours, and at a reduced depth nothing is embedded and the preview
      shows the terminal rendition's cells); the designer golden re-baselined in its own commit
      `22b2d71c` (the pills' counts). `qa.sh --quick`: `QA PASS (quick, 434s)` (th-provenance
      passed on its retry: TH5's timing under load); an earlier run failed only in timing checks
      of code this package does not touch under load (B9, R6M2, large file, a fuzz TeX extreme),
      which passed alone. Then main `146882ba` merged (ledgers only): build `--wfail` with the
      test executables, `IDEIL_TH7_ONLY` 32 / 0, the scenario, feature-coverage pass.
- Timing (load 19.7, `LeanTests/ThCheck.lean`, median / p95 ms): cells ↓ 5.6/6.0, f 8.4/8.7, a
  (every failure as one edit) 19.5/20.0, q 1.4/1.6, Enter 2.1/2.3, report build 1.3/1.5; pixels
  ↓ 10.3/11.0 (a move to another scene composes it), f 13.9/14.3, a 25.9/27.2; for comparison f
  on terminal.black outside the Check page 5.7/6.2.

Not run (end-of-round batch): `accept.sh`, the full `gui-smoke.sh` (the new `check_mouse` walk ran
alone, hidden), a hand test in a real terminal and in the window.
