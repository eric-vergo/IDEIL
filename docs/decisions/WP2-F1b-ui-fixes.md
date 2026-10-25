# WP2-F1b: fix round 3, UI side

Choices made while fixing QA4-01..03 and QA5-03..16 (UI half). Tests: `LeanTests/Unit.lean`
block `-- F1b`, scenarios `tests/scenarios/F1b_*.txt`, `33_problems_panel`, `42_references_rename`.

1. **Binary files (QA4-01)** are refused in `State.openDoc` (pure), keyed on the exact
   `Document.loadError` text `not valid UTF-8 text`; the shell (`App.openFile`) keeps
   `openDoc`'s message instead of its own "Empty buffer" one (a two-line change in `App.lean`).
   The command line still opens such a file as before (QA1-14's read-only empty tab), since
   there is no other tab to stay on. Hidden names are by suffix (`FileTree.hiddenSuffixes`:
   `.ideil-recover .olean .ilean .o .png .jpg .jpeg .gif .icns`), in the listing, the sort and
   the quick-open scan; there is no content sniffing in the tree.
2. **Tab bar (QA4-02)**: no stored scroll. `State.tabBarItems w` derives the first visible tab
   from the active one each frame (the smallest first index that fits the tabs up to the
   active one plus the markers), so the bar can jump when switching; mouse hits use the same
   function. Labels are at most 24 cells including the padding and the `*`.
3. **Clip markers (QA4-03)** overwrite the edge cell (no extra column): the cursor can sit on a
   `»`/`«` cell; geometry is unchanged.
4. **Problems rows (QA5-03)**: `file:L:C severity: message`, the place first so it always fits;
   columns are 1-based in Problems and References (QA5-11), as the status bar. Lake's own
   output in the Build tab keeps Lean's 0-based columns.
5. **Saved text (QA5-07)** is recorded lazily (`EditorDoc.savedLines`, the lines before the
   first edit or undo after a clean state), so neither load nor save needs a hook; comparison is
   `Array String` equality (shared line pointers make it cheap).
6. **Centring (QA5-08)** is a one-shot flag `State.centerJump`, set by `pushNav`, `jumpToLoc`,
   the go-to-line preview and accept, and F8; cleared at the start of each key and mouse event.
   It stays set through `App.openFile`'s `ensureVisible`, so cross-file jumps centre too. Find's
   next/previous do not centre (unchanged).
7. **Infoview auto-show (QA5-09)**: needs `cols ≥ infoWidth + 60 (+ sidebar)`: 100 columns by
   default. `LeanTests/Gui.lean`'s infoview step moved from 80 to 100 columns accordingly.
8. **Shell keys (QA5-10, QA5-13)**: `State.isGui` (default `false`; the GUI shell sets it) picks
   `KeyMap.guiKeysFor` (GUI bindings first, `Ctrl-` shown as `Cmd-` on macOS) for the palette and
   the find bar's replace hint; `Command.guiOnly` (zoom) hides commands in the TUI palette. The
   key reference (F1 help box) stays terminal keys.
9. **Gutter (QA5-14)**: `Layout.compute` takes the line count; number column = digits + 1
   (at least 4), so `textLeft` stays 6 below 1000 lines and every pty geometry is unchanged.
10. **Restore from recovery copy**: palette command; the shell reads `<file>.ideil-recover`
    (`AppJob.readRecovery` → `AppMsg.recoveryLoaded`), the reducer applies it as one undoable
    edit (dirty). The recovery file itself is left alone (delete it by hand once saved).

Test pins changed with intent: the 5001-line fixture now has a 7-column gutter
(`03_big5k_navigation`, `08_resize`, `test_editor.py` big-file and resize rows); `05_goals_pane`
expects the `»` on its clipped row; `40_goto_definition` no longer requires `[2/2]` in the status
bar (dropped first at 100 columns, QA5-05); `33_problems_panel` / `42_references_rename` follow
the new row format and the selected rename prompt.
