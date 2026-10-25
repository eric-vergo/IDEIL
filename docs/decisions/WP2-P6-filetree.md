# WP2-P6: file tree sidebar, quick open, recent files

What was built against docs/plan2/editor.md section 4 (and the P6 paragraph of section 8), and
where it differs.

## Files

- `Ideil/UI/FileTree.lean` (pure): `TreeNode`, `TreeRow`, `FileTree {root cwd rootNode sel
  scroll pending revealing}`, `rows`, `setChildren`, `toggle`, `expand`/`collapse`,
  `expandPath` (reveal), `parentOf`, `nextStartingWith`, `expandedDirs`, `sortEntries`,
  `normPath`/`absOf`/`relTo`, `draw`.
- `Ideil/Project/Tree.lean` (IO through `Ideil.Rt.IO` only): `listEntries`, `walk` /
  `walkCapped` (cap 20 000 files, depth cap 12), `rootFor`, recent files (`readRecent`,
  `addRecent`, `pushRecent`).
- `Ideil/UI/RunTree.lean`: the reducer side (`treeKey`, `treeMouse`, `appMsg`, `treeKick`,
  `openPath`, quick open's `fileItems`/`recentItems`/`requestScan`) and `RunTree.handle`
  (`quickOpen`, `refreshTree`, `revealInSidebar`, `focusNext`/`focusPrev`,
  `sidebarNarrower`/`sidebarWider`), listed before `RunCore.handle`.
- Hooks: `State.lean` P6 block (`tree scan scanTruncated scanPending recent`); `View.drawSidebar`;
  `Update.lean`: `treeKey` in `baseKey`, `treeMouse` before `mouseEvent`, `.app m => appMsg`,
  `treeKick` in `update`, the quick pick's `openPath` accept arm and F5; `QuickPick.lean`
  (`PickAction.openPath`, `QuickPickState.recent/scanning`); `Layout.sidebarWidthFor`;
  `App.lean` (job arms, `drainJobs`, root/recent in `initialState`, recent in `openFile`).

## Deviations and choices

1. **Width source.** The width stays in WP-B's `LayoutPrefs.sidebarWidth` (the layout, the
   border drag and Ctrl-Shift-Left/Right already use it) instead of a `FileTree.width` copy.
   `Layout.sidebarWidthFor` clamps it to `[16, cols / 2]` (`minSidebarWidth` 12 → 16);
   Ctrl-Shift-Left/Right step 2 columns from the clamped width.
2. **Inbox.** Instead of an `IO.Ref (Array Event)` the shell keeps `Shell.jobs : Array (Task
   (Except IO.Error Event))`; `App.drainJobs` takes the finished ones each tick and
   `tickOnce` feeds their events after the input events (both shells go through it). Each
   job produces exactly one event; `listEntries` treats an unreadable directory as empty so a
   listing always answers. The scan runs with `prio := .dedicated`.
3. **Who asks for listings.** `update` runs `treeKick` after every event: a visible sidebar
   whose root is neither listed nor pending emits `Cmd.io (.listDir root)`, so the GUI's
   initial sidebar, Ctrl-B and a resize past 100 columns all list lazily through one rule.
   The first listing also reveals the active file (so the GUI starts with the fixture's
   folder open); F6 into the sidebar and "Reveal in Sidebar" reveal again.
4. **Rows.** The root folder is row 0 (bold), so Left on a top-level entry has a parent and
   the screenshot names the project. Rows are ` ` + 2 spaces per depth + `▸ `/`▾ `/two
   spaces + name + ` ●` when dirty. The selection is drawn (reverse) only while the sidebar
   has the focus; the active file is always bold.
5. **Keys.** Right on an expanded directory moves to its first child (VS Code); on a file it
   opens it like Enter. Opening a file moves the focus to the editor (the tab gets it); Enter
   on the file of the active tab just returns to the editor. A letter jumps to the next row
   whose name starts with it, wrapping.
6. **Paths.** The tree and quick open use absolute normalised paths (`FileTree.absOf`, no
   symlink resolution); tabs may hold relative paths, so `State.openPath` and the shell's
   `openFile` arm compare `absOf cwd` of both. `FileTree.cwd` is set by `initialState`.
7. **Root.** `Tree.rootFor` = the first path's Lake workspace root, else its directory, else
   the working directory. Files inside the IDEIL repo therefore show the repo as the root.
8. **Quick open.** Labels are paths relative to the root (fuzzy matching on the whole path);
   the open tabs come first (detail `open`, action `.tab`), then the scan
   (`PickAction.openPath`, a new constructor), then `(workspace scan truncated at 20000
   files)` when the scan hit the cap. With an empty query the list is the recent files
   (detail `recent`; this session's opens included), falling back to the full list. The scan
   starts on the first Ctrl-P; F5 in files mode rescans. The empty text is `No matching
   files` (was `No matching open files`) or `Scanning the workspace… (F5 rescans)`.
9. **Recent files.** Read synchronously in `initialState` (one small file), written by the
   shell on startup and every successful `openFile`. `IDEIL_RECENT` overrides the file
   (`off` disables it); `tests/pty/harness_py.py` sets `IDEIL_RECENT=off` by default (like
   `IDEIL_RECOVERY`) so the pty suite does not fill the user's list. `Shell.recentOn`
   (true in `runWith` and `IdeilGui.run`, false in the stub tests' hand-built shells) keeps
   `ideil-gui-test` from writing it.
10. **GUI defaults.** The sidebar-on default is set in `IdeilGui/Loop.lean` `run` (one line;
    `Main.lean` has no state to set it on); `Main.lean` defaults to 140x40
    (`IDEIL_GUI_SIZE` still overrides) and the `IDEIL_GUI_DEMO` keys end with F9 instead of
    Ctrl-G (go to line since WP2-P1), so the demo screenshot shows the goals pane again.
11. **Mouse.** A left press on a row selects it, focuses the sidebar and acts like Enter
    (directories toggle, files open); the wheel scrolls the rows without moving the
    selection; the border drag is WP-B's. WP-B's `SidebarState` placeholder is left in place
    (unused; the wheel over the border column still goes to its no-op scroll).

## Not done / for later

- No file watching: F5 re-lists; the scan is per session unless F5 in quick open.
- `.gitignore` is not read (only the fixed ignore list).
- Glyphs `▸ ▾ ●` depend on the GUI font having them (P8 owns fonts).
