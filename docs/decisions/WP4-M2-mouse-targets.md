# WP4-M2: scrollbars, gutter, status bar, tab strip, breadcrumbs, panel, tree, outline (mouse parity)

## What

- `Ideil/UI/Scrollbar.lean` (new): pure geometry `Scrollbar.thumb total visible top height`,
  `topFor` (the inverse, rounded), `hit` (`above | thumb grab | below`), `page`; the state side
  `State.scrollInfo pane`, `setScrollTop`, `scrollbarsOn` (GUI + `ChromePrefs.scrollbars`),
  `scrollTracks` (the tree's track stops above the OUTLINE section, the panel's starts under its
  button row), `scrollThumbs`, `scrollbarAt`, `scrollbarDecosView` (`Deco.boxFill` thumbs in the
  `dim` colour). `Layout.ScrollPane | editor | tree | infoview | panel`, `Layout.scrollbars` (the
  1-cell tracks: the text's last column, the column left of the sidebar's border, the infoview's
  and the panel's last column), `ChromePrefs.scrollbars`. `Drag.scrollbar p`, `State.sbGrab?`.
- `Ideil/UI/RunMouse.lean` (new): `scrollbarMouse` (thumb drag, click-in-track paging),
  `gutterMouse` (`gutterCell?`, `gutterMarker?`: diagnostic mark → cursor + message + the Quick
  Fix list when the line has fixes; lightbulb → Quick Fix…; git bar → `ContextMenu.forGitHunk`;
  declaration mark → `declMarkPress`: the status in the message line, the Problems tab on the row
  for ✗ ? !), `tabStripMouse` (wheel / horizontal wheel scroll the strip through
  `State.tabFirst?`, middle press closes, `‹ ›` scroll), `crumbMouse` (the file segment →
  `ContextMenu.forCrumbFile` with the siblings from the tree's listing), `panelM2Mouse` (the
  header's `[+]` / `[⟳]`, a Build row with an entry jumps), `outlineMouse` (wheel →
  `State.outlineScroll?`), `m2Mouse` (the hook), `m2Msg` (the `.app` hook: a pending `Revert
  hunk`'s HEAD text, the tree answers), `m2Pointer?`; `RunM2.handle` (`Terminal: New Shell`,
  `Search: Run Last Search Again`).
- `Ideil/UI/RunTreeOps.lean` (new): `treeTarget?`, `treeOpPrompt` (a quick-pick input with the
  `[Create]` / `[Rename]` accept row, `State.treeOp?`), `treeNewPrompt` (default names
  `new-file.lean` / `new-folder`, selected), `treeRenamePrompt`, `treeDeleteDialog` (M1's dialog
  `[Delete] [Cancel]`, Cancel selected), `treeOpAccept` (hidden command), `treeRelist`,
  `treeMsg` (`pathCreated` → list again, reveal, open a file; `pathRenamed` → the tabs under the
  path re-pointed in both groups; `pathDeleted` → the tabs closed), `RunTreeOps.handle`.
  Commands `treeNewFile | treeNewFolder | treeRename | treeDelete | treeOpAccept` (titles
  `Explorer: New File…` …). `AppJob.createFile / createDir / renamePath / deletePath` with
  `AppMsg.pathCreated / pathRenamed / pathDeleted`; the arms in `App.lean` run as tasks through
  `Ideil.Rt.IO` (no `IO.FS`). `RunDialog.dialogRun`'s `deletePath` arm emits the job.
- `RunChrome.StatusHit` gains `engine | kernel | check | fixes | help | file`
  (`m2StatusHit`, both bars): engine → Restart Engine, kernel / check → `forStatusKernel` (the
  labels in full, Restart Engine, Build Project), `N fixes` → Quick Fix…, `F1 help` → the key
  reference, the file item (the whole shown path) → `forStatusFile` (Reveal in Sidebar / Copy
  Path / Revert), the branch → `forStatusBranch` (Commit… / Stash / Diff with HEAD / Refresh).
- `ContextMenu`: `MenuAction.tabThen i c | treeNew dir isDir | treeRename p | treeDelete p |
  hunkShow line | hunkRevert line`; `forTab` gains `Copy Path / Reveal in Sidebar / Revert / Diff
  with HEAD / Compare With…` (`path` argument); `forTree` gains `New File… / New Folder… /
  Rename… / Delete…` (`treeOps`), `forTreeEmpty root` the two New rows; `forStatusFile`,
  `forStatusBranch`, `forStatusKernel`, `forGitHunk`, `forCrumbFile`. `RunMenu` runs them
  (`hunkShowMsg`, `hunkRevertAsk`; `Git.hunkAt / oldStart / hunkSummary / revertHunk` pure).
- `Panel.headerButtons / headerButtonCells / headerButtonAt`: `[+]` on the Terminal tab, `[⟳]`
  on Build (not while running), Search, Audit; drawn right before ` ⤢ ×` (`View.drawPanelHeaderButtons`).
- `RunPanel.p4Mouse`: one click on a Problems / References / Audit row jumps (Search did already).
- `RunSplit`: a tab released over another tab of its own strip is reordered there
  (`reorderTabRaw`; the cross-group drop stays).
- `State.tabBarItems` honours `tabFirst? = (first, activeWhenSet)` while the active tab is the one it
  was scrolled for; `Chrome.outlineScroll` honours `outlineScroll?`.
- Hooks: `Update.updateCore` mouse chain (`m2Mouse` before `splitMouse`), `.app` chain (`m2Msg`
  first); `Run.lean` (`RunTreeOps.handle, RunM2.handle`); `View.decorations` one line, `drawPanel`
  one line; `IdeilGui/Loop.lean` `shapeAt` one line; `Commands.lean`, `State.lean`, `AppMsg.lean`
  one `-- M2` block each.

## Deviations from the plan text

1. **The panel's `+` / `⟳` are header buttons, not `Panel.buttons` rows.** PLAN-4 says "via B1's
   `Panel.buttons`" (the body's button row). The Terminal tab's body is the shell (a button row
   would cost it a line and `Terminal.bodyRect` / the pty size), and the Search / Audit bodies are
   drawn without the button-row offset, so the buttons sit in the header, right-aligned before
   ` ⤢ ×` (`Panel.headerButtons`; `prefs.chrome.panelButtons`), where VS Code has them too.
2. **New File… / New Folder… prompts start with a default name** (`new-file.lean` / `new-folder`,
   selected so typing replaces it). VS Code starts empty; the default gives the mouse-only path
   (the `[Create]` row) something to create, as `tests/gui/targets_mouse.txt` needs, and is harmless
   with the keyboard. The prompt's title is fixed (no path: its row count must not depend on the
   path's length, the script pins the accept row's cell); the place is in the message line.
3. **The kernel / check items open a small menu** (`kernel: …` / `check: …` in full, Restart
   Engine, Build Project) instead of a "check / toggle": no command toggles the kernel check today
   (`IDEIL_KERNEL` / `IDEIL_CHECKER` are launch settings); the menu shows the labels the bar may
   have cut and offers the actions that re-run them. M3 may add a toggle command and a row here.
4. **`Show diff` in the git bar's menu is the hunk's summary** in the message line (`Hunk: lines
   4–6 changed (HEAD lines 4–5, 2 lines)`); `Diff with HEAD` (the third row) is the side-by-side
   tab. `Revert hunk` refuses a dirty tab (the hunks describe the saved text) and otherwise fetches
   the HEAD text (`AppJob.gitShow`, taken by `m2Msg` before `diffMsg` opens a diff) and puts the
   hunk's HEAD lines back as one undoable edit (`Hunk reverted (Ctrl-S saves, Ctrl-Z undoes)`).
   `Hunk` has no old start: `Git.oldStart` derives it from the hunks before it (`-U0` hunks come in
   order), a pure deletion's old lines start after `newStart`.
5. **Scrollbars: GUI only, the focused group only, no Scratchpad thumb.** The terminal draws no
   track (the thumb is a `Deco`; the wheel and keys scroll there); the split editor's other group
   keeps its text's last column (its own thumb would need the inactive state's geometry: M3 / a fix
   pass — **done by F-3**, QA7-311 follow-up: `ScrollPane.editor2` on `text2`, scrolled in place);
   the Scratchpad's rows scroll from the bottom and B6 owns them. The editor's thumb covers
   the last text column (the `»` clip marker's cell) as an overlay, like VS Code's.
6. **The editor's scrollbar does not overscroll**: `total = lineCount` (the thumb reaches the
   bottom when the last line is the last shown), while the wheel still scrolls until the last line is
   at the top (`scrollPaneBy`); the thumb then stays at the bottom.
7. **The tab strip's scroll (`tabFirst?`) is forgotten once the active tab changes** (a switch by
   key, click or close), so the strip shows the active tab again as before; while it holds, the active
   tab may be out of view (as in VS Code). `reorderTabRaw` resets it.
8. **The outline's wheel position wins over the cursor-follow rule until the tab or the symbols
   change** (`outlineScroll?` is clamped, never reset by a cursor move). Keyboard focus for the
   outline is not a new `Focus` stop: F6 reaches the sidebar whose keys drive the tree; the outline
   rows are reached by the wheel and a click, the symbols by `Go to Symbol…` (Ctrl-T). Recorded for
   QA-3 as an open item.
9. **The status bar's file item is the whole shown path** (from the double-space boundary before
   the last component), so the pty scenario and the GUI script can click a fixed column whatever the
   path's length (`/private/tmp/…/Main.lean` or `…/dir/File.lean`).
10. **`Delete…` deletes directories recursively** (`Ideil.Rt.IO.removeAll`), after the dialog with
    `[Cancel]` selected (Enter cancels; `[Delete]` or the click deletes). Nothing goes to the Trash
    (`Rt.IO` has no Finder call); the dialog says "This cannot be undone.". The tabs of the deleted
    file (or under the folder) close in both groups (a group left empty joins / keeps an untitled tab).
11. **A rename re-points the tabs by path prefix** (the file, or every tab under a renamed folder,
    both groups) and keeps their text, undo and dirty state; the engine follows through
    `.docSwitched`. The workspace folder itself cannot be renamed or deleted from the Explorer
    commands (a message).
12. **`Terminal: New Shell`** kills the running shell (`ptyKill` with the old id), bumps
    `TerminalState.id` and spawns a new one, so the old shell's `ptyExited` is ignored; with no shell
    it spawns one. `Search: Run Last Search Again` repeats `panel.search.query` (a message when none).
13. The TUI pty scenario (`93_mouse_targets`) has no gutter mark click (the marks need the engine
    or git); the GUI script clicks the E mark with the embedded engine and the stub tests cover the
    diagnostic / lightbulb / git / declaration marks.
