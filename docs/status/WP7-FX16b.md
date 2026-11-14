# WP7-FX16b status: small visible defects

Branch `wt-fx16b` in `/Users/eric/Github/IDEIL-wt-fx16b`, from main `ebe53d06`. Model: Opus. Spec: the task
brief (no PLAN-7 block). Preconditions FX13, FX-FE2, FX-TR2c, FX11 merged (markers present). Scratch and logs
`/tmp/fx16b-*`. Test module `LeanTests/VisibleDefects.lean` (`IDEIL_TEST_UNITS=LeanTests.VisibleDefects.run`).

## Steps

- [x] 0. Worktree, symlinks, `.lake` clones; first build.
- [x] 1. QA10-FX1305 (All messages press in the GUI): not reproduced. The original flow, unchanged, and a
      copy expecting `▸` before and `▾` after the press: 11 hidden runs on main (8 side by side, load 12-13)
      and 6 on FX13's tested tree (`06690a52`, built in a scratch worktree `/tmp/fx16b-bisect`): every run
      expanded the section. Stub sweep (`allMessagesPress`): at 34 window heights that show the heading
      (whole or in part) a press expands it and a second press collapses it. The flow now expects it.
- [x] 3. QA10-FX1307 (status bar press and an input prompt): not a product defect. At 1280 points the
      status bar's centre (`@card:status`) is on the `Ln, Col` item (x 625-708): the press closed the prompt
      and the item's command opened Go to Line again (VS Code does the same: the quick input hides on the
      blur, the item's command shows it). A press on the bar's empty middle closes the prompt
      (`promptOutsidePress`); `chrome_v3_mouse` presses `@card:status by -200 0` again.
- [x] 2. QA10-FX1306 (find widget past a narrow group): the widget's box narrowed but its input and buttons
      kept their full-width places, so ↑ ↓ × ran past the box and the group (× at x 1002-1022 in a group ending
      at 983), and the hit map gave that × to the infoview. Fixed by VS Code's rules read from the pinned copy
      (1.145.3, `FindWidget._tryUpdateWidgetWidth` and the `narrow-` / `collapsed-` / `reduced-find-widget`
      CSS): `PxFind.fit` (419, at most the editor less 43; count gone at ≤ 447; 257 at ≤ 378; 170 without ↑ ↓,
      toggles and replace buttons at ≤ 328), buttons from the box's right, the input takes the rest.
      `findNarrow` (widths 300-1440, the flow's split case, the × press); `chrome_v3_mouse` shows the
      infoview first and expects the × to close the widget (hidden run PASS).
- [x] 4. Cursor-line outline (`01edeef7`): four 1-point edges instead of one stroked box; the left edge is the
      gutter's last point, so no edge covers a text glyph (the cells are drawn opaque by the canvas, so a
      literal "under" is not possible without the canvas drawing it; decision file). With the border unset each
      edge is in the colour of the cells under it. `lineOutline` (Dark 2026, Dark Modern); TH12's `lineBox?`
      and click region follow. Golden `pane_math` re-baselined in its own commit (`11eee6a9`: the 4 px at x 291
      pt, y 185-188 are the `d` of `def` again); the other eleven goldens 0 px (`v3_6_find` 18 px in the status
      bar, as on main). Frame digests regenerated in their own commit (every scene; hit columns unchanged).
- [x] 5. OUTLINE section (`bd96d8f8`): VS Code 1.145.3's Outline view has Follow Cursor OFF by default
      (`_followCursor=!1`; with it on, a cursor move reveals the symbol in the middle). IDEiL now does as the
      default: the section neither follows the cursor nor returns to it after the wheel (`outlineStays`; M2's
      title follows; pty 44, 45, 73, 95 OK).
- [x] 6. Scroll bar track (`387a0cf6`): a press off the thumb centres the thumb on it and holds the thumb for a
      drag (VS Code: `getDesiredScrollPositionFromOffset`, then `_sliderPointerDown`); `Scrollbar.jump`.
      `trackJump`; M2 / F3 checks and `targets_mouse` (now `by 0 120`, scroll 120) follow; hidden flow PASS.
- [x] 7. (`c49dcefb`) QA10-QATR1-04: the editor painter and the diff halves show a character as every cell does
      (`Screen.safeChar`: C1 as U+FFFD), no second definition. QA10-QATR1-06: VS Code 1.145.3's
      `InvisibleCharacters` table boxes U+00A0, U+2000–U+200A, U+202F, U+205F, U+3000 (all locales' union);
      `Invisible.isOtherSpace` / `spaceMarker` (`␣`) beside the marked set, and `Screen.safeTextChar` /
      `safeText` (the pixel chrome's text ops, their measurement, the window titles) show them as `␣`; cells keep
      a blank per space (TR14; the math preview's U+00A0 placeholders are cells). `c1InText`,
      `oddSpacesInNames` (the tab, Explorer, breadcrumbs and title through the stub backend).
- [x] 8. (`6a336c26`) "50k first frame": now "lexes within the frame's budget, < 50 ms": lexed lines ≤
      `FarLex.budget` + the 24 rows shown (1,021 measured; 50,000 without the budget) and CPU < 50 ms (0–20 ms
      measured in ten runs at load 13–23 under the timing lock; 118–126 ms when it lexed everything). TH18's
      embed row: made robust, the cost not removed: 160 back-to-back pairs (order alternated), the median of
      the differences (`ThBudget.pairedDiffs`); and a timing unit picked by name or run in a run of every unit
      now goes through the timing stage's rule (`Support.runUnitNow`: lock, retry, not comparable above the load
      limit). Same probe, `IDEIL_TEST_UNITS=ThBudget.timing`, three runs each, timing lock: before 0.47 / 0.29 /
      0.68 ms at 2560 × 1440 (1440 × 900: 0.14 / 0.13 / 0.09), load 14.2–14.8; after 0.39 / 0.39 / 0.40 ms
      (0.11 / 0.11 / 0.11), load 17.4–18.5. Other TH18 rows fail at these loads (below the 24-core limit, so
      counted): the end batch measures on a quiet machine.
- [x] 9. Light gate (below); main merged.

## Gate (light)

- `LEAN_NUM_THREADS=8 lake build --wfail` (885 jobs) and `--wfail ideil-test ideil-gui-test ideil-engine-test
  ideil-fuzz ideil-product ideil-gui-product ideil-gui ideil` (1356 jobs): pass.
- Stub: `IDEIL_TEST_UNITS=LeanTests.VisibleDefects.run` 21/0; `IDEIL_FE17_ONLY` 567/0, `FE18` 898/0, `FXFE2`
  442/0, `FXTR2C` 381/0, `TH12` 53/0, `TX6` 138/0, `MATH_EDGES` 129/0; units M2Mouse, F3Round4, F3Round5,
  V3Chrome, R6B5bVM, R6A3Find, ThDraw, LocalHardening, U9Bounds, V5Polish with VisibleDefects 469/0;
  `R6B5aHit` (digests regenerated) and the chrome units 91/0. `ideil-test` 1082/0. `ideil-fuzz --no-selftest`
  FUZZ PASS (48 targets, 94,000 inputs).
- pty: scenarios 44, 45, 73, 95 (outline), 68, 89: OK.
- GUI, hidden: `gui-regress --flow infoview_click` PASS; `gui-smoke --flow chrome_v3` PASS; `--flow targets`
  PASS; `gui-regress --flow golden` PASS (watched by the owner's toggle): eleven at 0 px after `pane_math`'s
  re-baseline, `v3_6_find` 18 px (from main).
- Static: style (0 enforced violations; the 15 left are in `docs/research/round7/c/probe/`, on main), brand,
  purity, layer, local_headers, gui-flow-check, proofs-check (122 theorems): PASS.
- Not run: `qa.sh`, `accept.sh` (rule), the whole pty and GUI suites, the engine suite (untouched).
- After merging main (`211584e2`, FX16a and FX-SC; BUGS.md: both blocks kept): the same build (889 and 1364
  jobs) and the same stub, unit, fuzz, pty and static checks pass (FXTR2C 383/0, units 504/0); the flows
  infoview_click, chrome_v3, targets PASS; goldens: all twelve 0 px (FX16a re-baselined `v3_6_find`).

## Docs to write

- Guide, editor (scroll bars): a press in a scroll bar's track off the thumb scrolls so the thumb is centred
  on the press, and the button held then drags the thumb (VS Code's default, `editor.scrollbar.scrollByPage`
  off); it no longer pages. Applies to every scroll bar (editor groups, Explorer, panel, infoview).
- Guide, side bar (OUTLINE section): the section does not follow the cursor (VS Code's Outline view with
  Follow Cursor off, its default); it starts at the first symbol and stays where the wheel leaves it. The
  current symbol is still highlighted.
- Guide, find widget: in a narrow editor the widget narrows as VS Code's: no match count at an editor 447 points
  wide or less; 257 points wide at 378 or less; 170 wide without ↑ ↓, the option toggles and the Replace
  buttons at 328 or less; it stays inside its editor group.
- Guide, editor (cursor line): the current line's outline (`editor.currentLineBorder`) never covers the text;
  its left edge is the gutter's last point.
- Guide, Explorer / names (TR14's invisible-characters section): in the GUI the spaces other than U+0020 that
  VS Code's invisible highlight boxes (U+00A0, U+2000–U+200A, U+202F, U+205F, U+3000) show as `␣` in file names
  and every other text of the pixel chrome and in the window title; the editor and the terminal UI show them as
  blanks. A C1 control (U+0080–U+009F) in the editor shows as U+FFFD in the GUI as in the terminal UI.
- Architecture, UI / pixel chrome: `PxFind.Fit`, `PxFind.fit` (the find widget's narrow rules; the buttons
  placed from the box's right); `Scrollbar.jump` (the track press); `Chrome.outlineScroll` (no following);
  the cursor line's outline as four `hline` / `vline` decorations; `Screen.safeTextChar`,
  `Invisible.isOtherSpace`, `Invisible.spaceMarker`.
- Testing chapter: a timing unit picked by `IDEIL_TEST_UNITS` or run in a run of every unit is judged by the
  timing stage's rule (lock, retry, not comparable above `IDEIL_TIMING_MAX_LOAD`), `LeanTests/Support/Units.lean`.
- FEATURES rows: track press jumps (`VisibleDefects` "track: …", `tests/gui/targets_mouse.txt`); the Outline
  does not follow the cursor (`VisibleDefects` "outline: …"); the narrow find widget (`VisibleDefects`
  "find: …", `chrome_v3_mouse`); the cursor line's outline off the text (`VisibleDefects` "outline Dark …",
  golden `pane_math`); names show other spaces as `␣` (`VisibleDefects` "names: …"); C1 controls in the editor
  (`VisibleDefects` "C1 controls …"). The FEATURES row of the Outline that says it follows the cursor, if any,
  and any row naming "a press in the track pages" are now wrong.
- FEATURES rows whose test titles changed (feature-coverage reports them until they follow): line 539
  "Vertical scrollbar … track paging" names `M2Mouse: M2 state: a press below the thumb pages down`, now
  `M2 state: a press below the thumb jumps there (the last row: the end)`; line 606 "Editor thumb … track
  paging" names `M2 state: a press above the thumb pages up`, now `M2 state: a press above the thumb jumps
  there (the first row: the top)`; line 609 names `M2 panel: … a press above pages up`, now `… a press above
  jumps there`. The rows' "track paging" is now "a track press jumps there".
- API pages: new public declarations `PxFind.Fit`, `PxFind.fit`, `Scrollbar.jump`, `Invisible.isOtherSpace`,
  `Invisible.spaceMarker`, `Screen.safeTextChar` (`bash scripts/api-coverage.sh --update` was not run: nothing
  was removed or renamed).
- Screenshots: manual shots that show a scroll bar press, the OUTLINE section after a cursor move, or a
  narrow find widget may differ; none was regenerated.
