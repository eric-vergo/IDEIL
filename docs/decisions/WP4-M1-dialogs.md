# WP4-M1: dialogs, popups, find bar (mouse parity)

## What

- `Ideil/UI/Dialog.lean` (new, pure): `DialogAction | cancel | saveAll | discard | save | overwrite |
  revert | replaceAll | run (c : Command) | deletePath (p : FilePath)`, `Dialog {title body buttons :
  Array (String × DialogAction) sel keys : Array (Key × Nat)}`, `Dialog.rect cols rows` (centred above
  the status bar, `body.size + 3` rows, wide enough for the title, the body and the buttons),
  `buttonCells` (right-aligned on the last inner row, one space apart), `buttonAt`, `buttonRow`,
  `cancelIdx`, `moveSel`, `selected`, `keyButton?`, `draw` (terminal: `┌─┐│└┘` frame with the title
  on the top edge; GUI: blank frame cells, `View.decorations` adds the rounded `Deco.box` and clips
  the pane lines under it; buttons in `accent`, the selected one in `popupSel`).
- `Overlay.prompt (d : Dialog)` replaces the dead `Prompt`/`PromptKind`/`promptKey`/`drawPrompt`
  (`State.openDialog`, `State.dialog?`).
- `Ideil/UI/RunDialog.lean` (new): `State.dialogRun run a`, `dialogKey run d k m` (Left/Right/Up/Down/
  Tab move, Enter/Space run the selected button, Esc = cancel, the dialog's `keys` run their button,
  every other key is swallowed), `dialogMouse run m` (left press on a button runs it, motion over a
  button selects it, everything else is swallowed except the F-2/QA6-210 case: the `×` of the very
  tab a close dialog is about closes it), `dialogPointer?`, `helpMouse` (`[×]` or a press outside
  closes the key reference, the wheel scrolls it 3 rows), `helpPointer?`, `m1Pointer?` (one line in
  `IdeilGui.Loop.shapeAt`). Hooks: `Update.keyEvent` takes the dialog first (before the modes and the
  overwrite disarm), `updateCore`'s mouse branch starts with `dialogMouse <|> helpMouse <|> popupMouse`.
- The confirmations: `Command.quit` and `State.closeTab` keep `Mode.confirmQuit` / `confirmClose i`
  and the message-line text (the pty tests and the TUI read it) and open `State.quitDialog`
  (`[Save All] [Discard] [Cancel]`, or `[Quit] [Cancel]` when only the terminal's command is in the
  way; keys Ctrl-Q → Discard, Ctrl-S → Save All) / `State.closeDialogFor name` (`[Save] [Discard]
  [Cancel]`, Ctrl-W → Discard); the shell's `.save` on `.changedOnDisk` opens `State.overwriteDialog`
  (`[Overwrite] [Revert] [Cancel]`, Cancel selected, Ctrl-S → Overwrite, Revert = `Cmd.checkDisk false
  true`); Replace in Files' confirmation is a dialog `[Replace N] [Cancel]` (`replaceConfirmText`
  returns the text and `N`; Enter confirms, Esc cancels as the input did; `DialogAction.replaceAll`
  runs `doReplace` directly).
- Key reference: `KeyMap.helpRect` (moved from `View`), `helpCloseCells`/`helpCloseAt`; `[×]` drawn on
  the title row (accent).
- Completion popup / hover box: `cellOf`, `hoverRect`, `completionRect` moved from `View.lean` to
  `RunNav.lean`; `State.popupMouse` (completion: a left press on a row accepts it, the wheel scrolls
  one row keeping `sel` in view; hover: the wheel scrolls `HoverState.scroll` through `all`, a press on
  the last row runs `hoverLinkRun`, other presses and motion inside are swallowed so a mouse-opened
  hover survives the pointer moving onto it), `popupPointer?`. `HoverState` gains `all` (every row),
  `scroll`, `defOf?`, `gotoAnchor`, `visible`, `maxScroll`, `scrollBy`, `hasLink`, `linkText`;
  `Hover.layoutAll`; text hovers set `gotoAnchor` (the row asks for the definition at the anchor), goal
  hovers set `defOf?` (the row jumps there). The box is one row taller and at least 18 wide when it
  has the row.
- Find bar: `FindButton | prev | next | matchCase | close | replaceOne | replaceAll`,
  `FindState.matchCase : Option Bool` (`caseOn`, `caseTag` in `forQuery` so a toggle makes the hits
  stale), `Find.search … (cs? : Option Bool)`, `FindState.rowButtons/buttonsW/buttonCells/buttonAt`
  (right-aligned one cell from the edge; dropped on bars narrower than `labelW + 8 + buttons + 2`),
  `draw` (buttons in accent, `[Aa]` in `panelSel` while the case rule is on; with buttons shown the
  hint only names the replace key / `Alt-Enter all`), `barShowsCount` accounts for the buttons.
  `State.findToggleCase` (smart → on → off → smart, with a message), `findButtonRun`, `findButtonAt`;
  `p4Mouse` tries the buttons first; Alt-C in the bar; `Command.findToggleCase` (`Find: Toggle Match
  Case`, M3 puts it in a menu).
- Drag-select auto-scroll: `State.dragAt?` (the last `Drag.select` cell), `State.dragAutoScroll` on
  every `.tick` (one line per tick past the top / bottom edge, the selection extended to the edge row).
- Horizontal wheel: `MouseKind.wheelLeft | wheelRight` (SGR 66 / 67 in `Input.sgrMouse`; GUI kinds 6 / 7
  from `GetMouseWheelMoveV().x` in `c/ideil_gui_input.c`, 63 lines; `IdeilGui.Mouse.kindOf`),
  `State.hscrollBy` (4 columns, clamped to the widest line in view), Shift-wheel over the text is
  horizontal too; script step `mouse hwheel <col> <row> [count]`.

## Deviations from the plan text

1. **The message-line prompt stays under the dialog.** PLAN-4 says the confirmations "become dialogs";
   the message line keeps its old text (`Unsaved changes in a.lean. Ctrl-Q again discards, …`) and
   the `confirm` style while the dialog is up. Reason: the pty tests, `LeanTests` (FAFixes, F1Fixes,
   Unit) and the TUI users read it, and it documents the keys the dialog honours. The modes
   `confirmQuit` / `confirmClose` stay too (menu `Quit`/`Close Tab` twice, the F-2 tab-× rule, the
   tests that construct the mode directly, which still get the legacy key handling without a dialog).
2. **`Dialog.buttons` is `Array (String × DialogAction)` as pinned; the keys are a separate field**
   `keys : Array (Key × Nat)` (today's prompt keys), so callers do not have to invent a richer button
   type.
3. **`DialogAction.save` added** (the close dialog's `[Save]`): it switches to the tab and emits
   `Cmd.save`; the tab stays open (clean) because the save is asynchronous in the shell. VS Code closes
   after saving; a `saveAndClose` command would need a shell round trip and is left for a fix pass.
   **Superseded by F-3 (QA7-305, `docs/decisions/WP4-F3-fixes.md`):** the tab carries
   `closeAfterSave` and the shell's save answer closes it (`State.closeAfterSaved`).
4. **Discard on the quit dialog keeps the mode** (`overlay := none` only, `Cmd.quit` emitted), so the
   F1Fixes check "Ctrl-Q again quits (mode stays confirmQuit)" holds unchanged.
5. **`DialogAction.deletePath` is an arm only**: it closes the dialog with the message `Delete <p>: not
   wired yet (M2)`; M2 replaces the arm's body (one line in `RunDialog.dialogRun`).
6. **The hover's `Go to Definition` row is shown for every text hover** (`gotoAnchor`): the plain hover
   answer carries no location, so the row asks the engine for the definition at the anchor (what F12
   there does). Goal-term hovers jump to their `defOf?` directly.
7. **The hover's `…` row stays while unscrolled**; the wheel shows the rest (`visible`), so the
   existing `hover at most 8 rows` checks hold.
8. **Hint text under the find bar's buttons shrinks** to `<key> replace` / `Alt-Enter all` (the
   buttons say the rest); narrow bars (no room for the buttons) keep the full hints. The QA5-13
   `Cmd-H replace` check holds.
9. **Script `quit` on a dirty tab**: the quit dialog comes up and the driver's Ctrl-Q (five frames
   later) is the dialog's Discard key, so every existing script keeps quitting.
10. **GuiFeatures / Gui.lean tests adjusted** for the modal dialog: the demo's end state may hold the
    quit dialog (`overlay.isNone || dialog?.isSome`); the requestPaste check clears the overlay with
    the mode.
11. Completion by mouse has no mouse-only GUI script step (triggering completion needs typing or the
    `Trigger Completion` menu item M3 adds); the stub tests cover the click and the wheel.
