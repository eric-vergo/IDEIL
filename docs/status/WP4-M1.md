# WP4-M1 status: dialogs, popups, find bar (mouse parity)

Done (worktree branch `wt-m1`, on `claude/ideil-research-scope-az6yia` at d801c5d: B1, B4, B6 merged).
Decision file: `docs/decisions/WP4-M1-dialogs.md`. User doc: `docs/QA-GUI.md` (`mouse hwheel` step).

## What landed

- `Ideil/UI/Dialog.lean` (new): `DialogAction`, `Dialog`, `rect` / `buttonCells` / `buttonAt` /
  `moveSel` / `keyButton?` / `draw`. `Overlay.prompt (d : Dialog)` replaces the dead text prompt
  (`State.openDialog`, `State.dialog?`).
- `Ideil/UI/RunDialog.lean` (new): `dialogRun`, `dialogKey`, `dialogMouse`, `dialogPointer?`,
  `helpMouse`, `helpPointer?`, `m1Pointer?`. Hooks: `Update.keyEvent` (first), `updateCore` mouse
  chain (first: `dialogMouse <|> helpMouse <|> popupMouse`), `.tick` (`dragAutoScroll`), `dispatchKey`
  prompt arm; `Run.lean` import; `IdeilGui/Loop.lean` `shapeAt` one line.
- Confirmations as dialogs in both shells, keys kept: quit `[Save All] [Discard] [Cancel]` (Ctrl-Q,
  Ctrl-S, Esc; `[Quit] [Cancel]` when only the terminal's command blocks), close `[Save] [Discard]
  [Cancel]` (Ctrl-W, Esc, the tab's × again), overwrite `[Overwrite] [Revert] [Cancel]` (Ctrl-S, Esc),
  Replace in Files `[Replace N] [Cancel]` (Enter, Esc). `State.quitDialog`, `closeDialogFor`,
  `overwriteDialog` (Reduce.lean), the replace dialog in `RunSearch.replaceInFilesCmd`; `RunCore`
  quit, `Reduce.closeTab`, `App.runCmd .save` open them.
- Key Reference: `[×]` on the title row, wheel scrolls, click outside closes (`KeyMap.helpRect`,
  `helpCloseCells`, `helpCloseAt`).
- Completion popup: click on a row accepts, wheel scrolls (`RunNav.popupMouse`,
  `completionAcceptRow`). Hover box: wheel scrolls long docs (`HoverState.all/scroll/visible`), a
  `Go to Definition` link row (`gotoAnchor` for text hovers, `defOf?` for goal hovers; `hoverLinkRun`);
  `cellOf` / `hoverRect` / `completionRect` moved from `View.lean` to `RunNav.lean`.
- Find bar: `[↑] [↓] [Aa] [×]` and `[Replace] [All]` (`FindButton`, `FindState.buttonCells/buttonAt`,
  `matchCase`, `Find.search … cs?`), `State.findToggleCase` (Alt-C in the bar; `Command.findToggleCase`
  `Find: Toggle Match Case`), `findButtonRun`, `findButtonAt`; hand pointer over the buttons.
- Drag-select auto-scroll on the tick (`State.dragAt?`, `dragAutoScroll`).
- Horizontal wheel: `MouseKind.wheelLeft/wheelRight` (SGR 66/67; GUI kinds 6/7 from GLFW's x-offset,
  `c/ideil_gui_input.c` 63 lines, PURITY row updated), `State.hscrollBy` (4 columns), Shift-wheel over
  the text in the TUI; script step `mouse hwheel`.
- Tests: `LeanTests/DialogsMouse.lean` (`M1Tests`, 93 checks: dialog geometry, every button and key of
  the four flows, `run`/`deletePath` arms, TUI frame / GUI deco box, key reference, completion, hover,
  find bar buttons incl. a narrow bar, drag auto-scroll, horizontal wheel decoders + reducer + script,
  stub pointer/deco, the script's pinned cells); `LeanTests/Unit.lean` prompt block → dialog checks,
  U5 confirm → dialog; `tests/scenarios/92_dialogs_mouse.txt` (SGR clicks on the quit / close dialogs,
  find bar buttons, key reference `[×]` / wheel / outside, Shift-wheel + SGR 66);
  `tests/gui/dialogs_mouse.txt` (+ `r15` in `scripts/gui-smoke.sh`, embedded engine for the hover).
- Hot spots: `State.lean` one `-- M1` block (`dragAt?`) + `openDialog`/`dialog?`; `Commands.lean`
  `-- M1` block; `Update.lean` named hook lines; `View.lean` `drawDialog` + one dispatch arm + the
  decorations block; `Loop.lean` one line; `lakefile.lean` one lib; `Gui.lean` import + run line;
  `gui-smoke.sh` one line; `Run.lean` one import. `Hover.lean`, `Find.lean`, `RunPanel.lean`,
  `RunNav.lean`, `Reduce.lean`, `KeyMap.lean`, `Input.lean`, `IdeilGui/Mouse.lean`, `Script.lean`
  carry the feature code; `RunTerminal/RunSplit/ThemeEditor` gained the two new `MouseKind` arms.

## Inventory rows closed (`docs/plan4/mouse-inventory.md`)

- §1 Quit confirmation: buttons `[Save All] [Discard] [Cancel]` (closed).
- §1 Close confirmation: `[Save] [Discard] [Cancel]`; the TUI without `tabClose` has the dialog now (closed).
- §1 Overwrite after the file changed on disk: `[Overwrite] [Revert] [Cancel]` (closed).
- §1 Replace-in-Files confirmation: `[Replace N] [Cancel]` (closed).
- §1 Key Reference: `[×]`, click outside, wheel (closed).
- §1 Hover box: `Go to Definition` row, wheel past `maxRows` (closed).
- §1 Completion popup: click to accept, wheel (closed).
- §1 `Overlay.popup` / "`Overlay.prompt` is never constructed": `.prompt` is the shared dialog
  (closed; `Overlay.popup` stays as it was, unused).
- §4 Text: auto-scroll while drag-selecting past the edge (closed); middle-click paste not in M1's scope.
- §4 Horizontal scroll: horizontal wheel + Shift-wheel (closed).
- §10 Find bar: Next / Prev / Close buttons, Replace One / Replace All buttons (closed); the replace
  row still opens with Ctrl-F / Edit ▸ Replace (menu = mouse path); click-to-place caret in a field not
  in M1's scope.
- §12 Scrollbars: the key reference, the hover box and the completion popup scroll with the wheel
  (the tab strip and the theme list are M2 / W5; the GUI scrollbars are M2).

## Acceptance (on `wt-m1` after merging `claude/ideil-research-scope-az6yia`, nothing new to merge)

- `lake build --wfail`: Build completed successfully (344 jobs)
- `lake exe ideil-test`: unit: 1073 passed, 0 failed
- `lake exe ideil-gui-test`: gui stub: 1154 passed, 0 failed (M1: 93 checks in `LeanTests/DialogsMouse.lean`)
- `lake exe ideil-engine-test`: engine-unit: 283 passed, 0 failed
- `bash scripts/purity-check.sh`: purity-check: PASS (`c/ideil_gui_input.c` 63 lines)
- `home-leak-check.sh` ideil-test / ideil-gui-test / ideil-engine-test: nothing written under HOME (exit 0) ×3
- pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`): Ran 191 tests in 393.9s, OK (skipped=3) (incl. the new `92_dialogs_mouse`; 07, 09, 12, 31, 32, 04, 66 unchanged and green)
- `bash scripts/gui-smoke.sh`: PASS (exit 0; incl. `r15` = `tests/gui/dialogs_mouse.txt`, 6 shots: dialogs_quit, dialogs_close, dialogs_find, dialogs_help, dialogs_hover, dialogs_hover_jump — read, see below)
- `bash scripts/gui-regress.sh`: gui-regress: PASS (idle-cpu PASS)
- `bash scripts/bundle-app.sh --test`: bundle-app: OK (`dist/IDEIL.app`; worker PASS)
- `mac-menu-check.sh` / real-input `mac-drive.sh`: blocked: macOS Automation permission pending
  (`osascript … System Events` times out, exit 124; deferred to QA-3). Menus are unchanged by M1.

## Real check: the TUI at 120×40 with SGR mouse (`tests/harness/cli.mjs`, `IDEIL_ENGINE=off`, q.lean)

Screen dumps read: Ctrl-Q on the dirty tab → the `┌─ Quit ─…┐` box centred (rows 17–20, x 43..75)
with `[Save All] [Discard] [Cancel]` and the message line as before; click on `[Cancel]` (SGR 67;20)
→ gone, app alive. Ctrl-F `p` → `1/7  Ctrl-F replace [↑] [↓] [Aa] [×]` on row 37; click `[Aa]`
(112;38) → `Match case: on`, click `[↓]` (108;38) → `2/6`, click `[×]` (117;38) → bar closed.
Key Reference → `[×]` on its title row; wheel (SGR 65 inside) → row 3 shows `Ctrl-Y  Redo`; click
`[×]` (86;2) → closed. Ctrl-W → `┌─ Close Tab ─…┐` with `[Save] [Discard] [Cancel]`; click
`[Cancel]` → tab kept. GUI shots of `tests/gui/dialogs_mouse.txt` read (`/tmp/m1/shots/`): the
rounded quit and close dialogs, the find bar with `1/6`, `[Aa]` highlighted and the buttons, the key
reference with `[×]`, the hover box `hp : p / Go to Definition`, and the cursor on the `hp` binder
(`Ln 1, Col 25`) after the click on the row.

## For M2 / M3

- Open a dialog with `s.openDialog { title, body, buttons := #[("Delete", .deletePath p), ("Cancel", .cancel)] }`;
  M2 replaces the `deletePath` arm's body in `RunDialog.dialogRun` (the dialog is already closed
  there; `s0` is the state to act on). `DialogAction.run c` runs any command from a button.
- Button idiom: `Dialog.buttonCells rc` → `(index, x, width)`; `FindState.buttonCells w` → `(button,
  row, x, width)`; the hand pointer comes from `State.m1Pointer?` (append to it or to `shapeAt`).
- `Command.findToggleCase` (`Find: Toggle Match Case`) has no menu entry yet (M3's coverage test).
- `mouse hwheel` script step; `MouseKind.wheelLeft/wheelRight` reach every mouse handler (most
  handlers have a wildcard arm; `RunTerminal`, `RunSplit`, `ThemeEditor` got explicit arms).

## Open items for QA-3

- Real GUI input (trackpad horizontal scroll → `GetMouseWheelMoveV().x` sign and Shift-wheel on macOS),
  dialog buttons and the hover link with a real mouse; `mac-menu-check.sh` (Automation permission).
- `[Save]` on the close dialog saves but leaves the tab open (decision 3). **F-3 (QA7-305):** it now closes the tab once the save completed (`docs/decisions/WP4-F3-fixes.md`).
- The completion popup by mouse in the real app (click a row while typing).
