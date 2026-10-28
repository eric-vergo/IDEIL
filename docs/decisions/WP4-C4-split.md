# WP4-C4: split editor

## What

Two editor groups side by side in both shells (`Ideil/UI/RunSplit.lean`).

- **State**: `EditorGroup {docs active}`; `State.other? : Option EditorGroup`, `activeGroup`
  (0 left, 1 right), plus `drawingOther` and `splitDropHover` (appended). `docs/active/cur` are
  always the focused group's; `focusGroup g` swaps (`swapped`) and emits `.docSwitched`, so the
  engine and the infoview follow the focused group with no change in `EngineBridge` (beyond
  `buildData` resolving build entries over `allDocs`). Accessors `isSplit`, `allDocs`,
  `swapped`, `otherCur?`, `otherHas`, `mapAllDocs`, `toGroupWith p` (focus the other group when
  only it has a matching tab), `dropFocusedGroup`, `inactiveLook`, `EditorDoc.isBlank`.
- **Layout**: `Layout.compute … (split : Option (Nat × Bool)) (lineCount2)`: the `Nat` is
  `prefs.splitWidth` (right group width incl. the border column, 0 = half; resolved and clamped
  to `[30, ew - 30]` by `Layout.splitRightWidth`), the `Bool` "focused group is the right one".
  Rects `gutter2 text2 tabBar2 breadcrumbs2 splitBorder`, regions of the same names; the focused
  group keeps `gutter/text/tabBar/breadcrumbs` on whichever side. A split shows both tab bars
  (one tab is enough). Dropped (rects empty, the group kept) below `splitMinCols = 80` editor
  columns; `wideBorder?` covers the border ±1 in the GUI.
- **Drawing**: `View.drawSplit` draws the other group through `drawTabBar/drawBreadcrumbs/
  drawEditor` on `s.inactiveLook` with `layout s2`, plus the `│` border column (blank in the GUI);
  `tabDecos` factored out of `decorations`, which adds the other group's tab boxes, a `vline` on
  the border (thick accent while dragged) and a thick accent `hline` on the drop target's tab bar
  during a tab drag (TUI: `borderActive` on that tab bar, `drawDragHighlight`). `splitImages`
  draws an image tab of the other group. `prepareFrame` prepares both groups' visible tabs;
  `refreshPreviews` runs over both groups (a preview follows its source in the other group).
- **All open tabs** → `allDocs`: `anyDirty`, `quitPromptFor`, `problems` (+ `isOpen`), Save All
  (App, both groups), `checkDisk` (second pass on the swapped state), recovery files, `.openFile`
  (focuses the group that has the file), `untitledName`/`saveUntitled`, `openPath`, `openDoc`,
  `openImageDoc`, `openDiffDoc`, `compareDiff`/`knownFile?`/`comparatorFinish`/`gitShown`,
  Replace in Files (the other group's open files are replaced in their buffers:
  `RunSearch.otherPlan` + `replaceInBufs`), the sidebar's dirty marks, `openThemeEditor`,
  `openWelcome`, `jumpToLoc`/search and audit jumps, `jumpToBuildEntry`, git hunks
  (`mapAllDocs`), `setWorkspace`'s read-only rule, the session (W2: both groups' tabs,
  `splitWidth`), the tick that redraws for a pending preview.
- **Close / join**: `closeTabNow` on a group's last tab with a split → the other group is the only
  one. `joinEditors`: the other group's tabs after the focused group's (blank tabs dropped).
- **Commands** (`Commands.lean`, palette): `splitEditor` (View: Split Editor Right, Ctrl-\ both
  shells, Cmd-\ on macOS), `joinEditors` (Ctrl-K J), `focusGroup1/2` (GUI Ctrl-1/2 = Cmd-1/2,
  `IdeilGui/Keys.lean` maps KEY_ONE/KEY_TWO with Ctrl; TUI Ctrl-K 1 / Ctrl-K 2),
  `focusOtherGroup` (Ctrl-K O), `moveTabToOther`, `openToSide`. View menu: Split Editor Right,
  Join Editors, Focus Other Editor Group. Tab menu: `Open to the Side`, `Move to Other Group`
  (`MenuAction.openToSide i | moveTabToOther i`). Status: ` G1`/` G2` after the tab counter only
  while split.
- **Mouse** (`State.splitMouse`, hook in `Update.updateCore` after the popups close and before the
  right-press menu branch): a press (any button) or the wheel in `text2/gutter2/tabBar2/
  breadcrumbs2` focuses the other group and the same event runs once more through `updateCore`
  (`fuel` parameter, default 1, structural recursion; the second run sees `.text`…). Border:
  press → `Drag.splitBorder`, motion sets `prefs.splitWidth` (saved by the UI config's debounced
  `configKick` like the other widths: `UIConfig.splitWidth`, written only when non-zero), double
  click → half, release ends. Tab drag: a press on a tab label switches to it and sets
  `Drag.tab i`; motion over the other group shows `Move <name> to the other group (release)`;
  release there → `moveTabToOther i`; without a split a release over the right half of the text
  area splits and moves (needs 2+ tabs); elsewhere nothing. `Drag.select` still starts only on
  `.text` presses. `shapeAt`: border resize-ew, `text2` ibeam, `tabBar2`/`breadcrumbs2` hand.
- **F6**: stops are left group, right group, sidebar, infoview, panel (absolute group order);
  callers emit `.docSwitched` when the group changed.
- **C2 hooks**: `openPreview true` → `openInOtherGroup` (a preview already open anywhere is moved
  or focused); the toolbar's `[Open to the side]` → `openFileInOther src`.

## The same file is never open twice

Opening a file that the other group shows focuses that group (`toGroupWith` in `openDoc`,
`openPath`, `.openFile`, image/diff/theme/welcome tabs, jumps). One `EditorDoc` per path keeps one
`Buffer`, one `Undo`, one `Document` (dirty flag, `savedLines`, mtime policy for save and
`checkDisk`), one diagnostics set and one engine text per file. Two copies would disagree after
the first edit (two dirty buffers for one file, two saves racing on the mtime check, the engine
bridge keyed by path receiving either text); sharing one buffer would need a document-id
indirection at every `modifyDoc` site. A Markdown preview (pseudo path) beside its source is the
intended "same content twice" case.

## Deviations

- **New group content**: a blank untitled tab (`untitled-N.lean`, not dirty, `Lang.text` so no
  engine runs for it); a file opened in that group, an image or a moved tab replaces it.
- **"Open to the Side" moves** the tab (VS Code duplicates; duplicates are forbidden here). With
  no split and a single tab, the source group keeps a blank tab.
- **Markdown "to the side" when the window is too narrow** (fewer than 80 editor columns) opens
  the preview as a tab in the focused group (C2's old behaviour) instead of refusing; this keeps
  `markdown_mouse.txt` (100 columns with the sidebar) meaningful. The tab menu / command
  `Open to the Side` and `splitEditor` refuse with `Split needs at least 80 editor columns (now N)`.
- **The infoview's auto-show never hides a visible split** (`applyInfoUpdate`): found in the GUI
  run, where the first goals of a Lean tab opened the infoview at 140 columns with the sidebar
  and the split disappeared. F9 still shows it (the split then hides until there is room).
- **Re-dispatch**: the second pass (`fuel = 0`) still runs `splitMouse` without the refocus, so a
  press on a tab of the unfocused group focuses it and starts the tab drag in one press (found in
  the real-input check). `scripts/mac-drive.sh` gained the key name `Backslash` (key code 42).
- **Scenario number 85** (W2 took 84). `updateCore` gained `(fuel : Nat := 1)`.
- `RunMenu.closeOtherTabs` stays per group.
- Session restore (W2) restores both groups' tabs as one group; the split itself is not restored.

## Open issues

- **Cmd-\ in the real app**: with synthetic input (`mac-drive.sh key Backslash cmd`, Quartz key
  code 42 + Command) the split did not happen, while Ctrl-\ (same key code + Control) split,
  Cmd-1 / Cmd-2 focused the groups, Cmd-/ toggled a comment and View > Split Editor Right worked.
  The reducer maps `.ctrl '\\'` with `{ctrl, cmd}` to `splitEditor` (checked) and
  `Keys.ofKeyCode 92` gives `.ctrl '\\'`, so the key seems not to reach raylib with Command held
  (an AppKit / GLFW path for this key). To check with a physical keyboard in QA-2; the menu item
  and Ctrl-\ are the working paths meanwhile.

- The Comparator audit opens / switches tabs in the focused group; with one of its two files in
  the other group it focuses that group, and may report "could not open" if the pair is split
  across groups. Join first (rare; not seen in tests).
- Git hunks are asked for the focused group's tabs only; a tab of the other group gets its marks
  when focused.
- Diagnostics/goals for the other group's tab are those it had when it lost the focus (the engine
  follows the focused tab, as with background tabs).
- Breadcrumbs of a blank untitled tab show the working directory path.
