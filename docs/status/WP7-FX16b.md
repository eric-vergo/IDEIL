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
- [ ] 4. Cursor-line outline under the text; pane_math re-baseline.
- [ ] 5. Outline follows the cursor after the wheel.
- [ ] 6. Scroll bar track press jumps.
- [ ] 7. C1 controls in editor text; Unicode spaces in names.
- [ ] 8. Two timing bounds.
- [ ] 9. Light gate; main merged; Docs to write.
