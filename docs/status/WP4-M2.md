# WP4-M2 status: scrollbars, gutter, status bar, tabs, panel, tree, outline (mouse parity)

Done (worktree branch `wt-m2`, from `claude/ideil-research-scope-az6yia` at 1408f7c (B1, B4, B6, M1); `0557b70` (B2, B5, the M1 `String.ofList` fix) merged before the acceptance, keep-both in the hot spots `AppMsg` / `Commands` / `Run` / `RunChrome` / `State` / `View` / `Gui.lean` / `lakefile` / `gui-smoke.sh`; `RunPanel.p4Mouse` takes M2's rule (every list tab jumps on one click, which covers B5's Work Queue / Sorries)).
Decision file: `docs/decisions/WP4-M2-mouse-targets.md`.

## What landed

- **GUI scrollbars** (`Ideil/UI/Scrollbar.lean`, `Layout.scrollbars`, `ChromePrefs.scrollbars`,
  `Drag.scrollbar`): a 1-cell track at the right edge of the editor's text, the tree (left of the
  sidebar's border, above the OUTLINE section), the infoview's body and the panel's body (Build
  output, the list tabs, the terminal's scrollback); the thumb is a `Deco.boxFill` in the `dim`
  colour (stub: `deco fill x y 1 len …`); a press on the thumb drags it (`Scrollbar.topFor`), a
  press above / below pages; the pointer is a hand over the thumb. GUI with the chrome on; the
  terminal draws none (`RunMouse.scrollbarMouse`).
- **Gutter clicks** (`RunMouse.gutterMouse`): the marker cell's diagnostic mark puts the cursor on
  the diagnostic and shows its message (the Quick Fix list when the line has fixes), the lightbulb
  runs Quick Fix…, a git bar opens `Show diff / Revert hunk / Diff with HEAD` (`Git.hunkAt /
  hunkSummary / revertHunk`; the revert fetches the HEAD text and is one undoable edit), a
  declaration mark shows its status (`theorem t: goals accomplished, kernel verified`) and for
  `✗ ? !` opens the Problems tab on its row; hand pointer over the marks.
- **Status bar** (`RunChrome.StatusHit` + `engine | kernel | check | fixes | help | file`, both
  bars): engine → Restart Engine, kernel / check → a menu with the full labels + Restart Engine /
  Build Project, `N fixes` → Quick Fix…, `F1 help` → the key reference, the file item (the whole
  shown path) → `Reveal in Sidebar / Copy Path / Revert`, `⑂ branch` → `Commit… / Stash / Diff
  with HEAD / Refresh`; the language and blueprint items as before.
- **Tab strip** (`RunMouse.tabStripMouse`, `State.tabFirst?`, `RunSplit.reorderTabRaw`): the
  wheel (and the horizontal wheel) scrolls the strip, `‹ ›` scroll it, a middle press closes the
  tab, a tab dragged onto another tab of its own strip is reordered there (C4's cross-group drop
  stays); the tab menu gains `Copy Path / Reveal in Sidebar / Revert / Diff with HEAD / Compare
  With…` (`MenuAction.tabThen`).
- **Breadcrumbs**: the file segment opens `Reveal in Sidebar / Copy Path` + the files next to it
  (from the tree's listing; listed on demand) (`RunMouse.crumbMouse`, `ContextMenu.forCrumbFile`).
- **Panel**: one click on a Problems / References / Audit row jumps (`p4Mouse`), a Build row with
  an entry jumps (`panelM2Mouse`); header buttons `[+]` (Terminal: a fresh shell, `Command.newTerminal`)
  and `[⟳]` (Build: build again; Search: `Command.searchAgain`; Audit: audit again) right before
  ` ⤢ ×` (`Panel.headerButtons`, `View.drawPanelHeaderButtons`).
- **Tree** (`Ideil/UI/RunTreeOps.lean`): context menu `New File… / New Folder… / Rename… /
  Delete…` on every row (`New File… / New Folder…` below the rows too), commands `Explorer: New
  File… / New Folder… / Rename… / Delete…` (`treeNewFile …`, on the selected row else the active
  file), names through the quick-pick input prompt with a clickable `[Create]` / `[Rename]` row
  (default names `new-file.lean` / `new-folder`, selected), Delete through M1's dialog `[Delete]
  [Cancel]` (`DialogAction.deletePath` wired: `AppJob.deletePath` → `AppMsg.pathDeleted` → the
  directory listed again, the file's tabs closed); `AppJob.createFile / createDir / renamePath` +
  `AppMsg.pathCreated / pathRenamed` (a created file opens; a rename re-points the open tabs, in
  both groups, by path prefix). `Open as Workspace` kept.
- **Outline**: the wheel scrolls the section (`State.outlineScroll?`), a click still focuses +
  jumps; no new keyboard focus stop (decision 8).
- Hot spots: `State.lean` one `-- M2` block each in `AppJob`, `Drag`, `State` (+ `TreeOp` before
  `State`, `tabBarItems` reads `tabFirst?`); `AppMsg.lean` `-- M2` block; `Commands.lean` `-- M2`
  block (constructors / `all` / `hidden` / `title` / `noMru`); `Run.lean` one import + one handler
  line; `Update.lean` two named hook lines (`m2Mouse` before `splitMouse`, `m2Msg` first in `.app`);
  `View.lean` one import, `drawPanelHeaderButtons` + one call line, one `decorations` line;
  `IdeilGui/Loop.lean` `shapeAt` one line; `lakefile.lean` `M2Tests`; `Gui.lean` import + run line;
  `gui-smoke.sh` the r19 block; `RunDialog.lean` the `deletePath` arm. Feature code in
  `Scrollbar.lean`, `RunMouse.lean`, `RunTreeOps.lean`, `ContextMenu.lean`, `RunMenu.lean`,
  `RunChrome.lean`, `RunPanel.lean`, `RunSplit.lean`, `Chrome.lean`, `Panel.lean`, `Git.lean`,
  `Layout.lean`, `App.lean` (four job arms). No new C, `docs/PURITY.md` unchanged (the jobs use
  `Ideil.Rt.IO`); `docs/QA-GUI.md` unchanged (no new script step).
- Tests: `LeanTests/ScrollbarsTabsMouse.lean` (`M2Tests`, 165 checks (140 check sites, the pinned script cells counted once each): scrollbar geometry at 80×24 / 140×40 /
  5000-in-10 and the inverse, thumb drag and paging through the reducer (editor, tree, Build output),
  stub `deco fill` once per change + hand pointer, the gutter hit table and every mark (diagnostic →
  message / Quick Fix list, lightbulb, git bar menu → Show diff / Revert hunk via a fake HEAD text /
  dirty refusal, declaration marks → message / Problems), the status hit table on both bars and
  every item's action, the tab strip (overflow, wheel, `‹ ›`, middle press, reorder by drag, the
  menu rows), the breadcrumbs' menu, the panel (single click, Build rows, header buttons, `[+]` ids,
  Search again), the outline's wheel, the tree flows through fake jobs (prompt, default / typed /
  bad names, `[Create]` by mouse, created file opened, rename re-points both groups, Delete dialog
  buttons, deleted tabs closed), the GUI script replayed through `update` with its cells pinned, the
  pty scenario's cells); `LeanTests/Unit.lean` U2 tab / tree menu expectations extended;
  `LeanTests/DialogsMouse.lean` the `deletePath` arm check; `tests/scenarios/93_mouse_targets.txt`
  (SGR: the status file item → Copy Path, a middle press closes a tab, tree New File… by the mouse +
  the prompt, Delete → `[Cancel]` / `[Delete]`); `tests/gui/targets_mouse.txt` (r19 in
  `scripts/gui-smoke.sh`, 15 shots: thumb drag + paging, the E mark, the status file menu →
  Reveal, the crumb menu → a sibling, tab wheel / `‹` / reorder drag / middle press, Problems
  row, the header's Terminal label → `[+]`, Build → `[⟳]`, `×`, tree New Folder… → `[Create]`,
  Delete… → `[Cancel]`, → `[Delete]`; gui-smoke checks the folder is gone).

## Inventory rows closed (`docs/plan4/mouse-inventory.md`)

- §3 Tab strip: `‹ ›` clickable (closed); wheel over the tabs scrolls them (closed); middle-click
  closes (closed); drag reorders (closed; C4's cross-group drag kept); right-click gains Copy
  Path / Reveal in Sidebar / Revert / Diff with HEAD / Compare With (closed).
- §4 Vertical scroll: the GUI scrollbar (closed; TUI: wheel / keys, decision 5). Gutter line
  numbers: a plain click still places the cursor (line select / drag over lines not in scope).
  Declaration marks: click shows the status, opens Problems on the row (closed). Diagnostic markers:
  click shows the message / Quick Fix (closed). Lightbulb: click runs Quick Fix (closed). Git bars:
  Show diff / Revert hunk / Diff with HEAD (closed). Error lens toggle by mouse: M3 (View menu).
- §5 Breadcrumbs: the file segment → Reveal in Sidebar / Copy Path + siblings (closed).
- §6 Status bar: file name (closed: its menu), engine label (closed: Restart Engine), kernel / check
  labels (closed: their menu), `N fixes` (closed: Quick Fix), `F1 help` (closed: the key reference),
  `⑂ branch` (closed: Commit… / Stash / Diff with HEAD / Refresh); `Spaces: 2` / `UTF-8` / `LF` stay
  informational; the plain (TUI) bar's engine / kernel / check / fixes / help / file items are
  clickable too. The message line stays without a handler.
- §8 Bottom panel: Problems / References / Audit rows single-click jump (closed); Build rows jump
  on click (closed); New Shell (`[+]` on the Terminal tab, `Terminal: New Shell`) (closed); the
  Search tab's re-run (`[⟳]`, `Search: Run Last Search Again`) (closed); `Esc hides` stays the
  keyboard way, ` ×` the mouse way.
- §9 Sidebar: right-click New file / folder, rename, delete + the commands (closed); OUTLINE rows:
  the wheel scrolls them (closed); keyboard focus for the outline: not a new stop (decision 8,
  QA-3 item).
- §12 Scrollbars: the GUI has them for the editor, the tree, the infoview and the panel / terminal
  (closed); the tab strip scrolls with the wheel (closed); the theme-editor list was W5's, the
  quick pick P1's, the key reference / hover / completion M1's.

## Acceptance (on `wt-m2` after `git merge claude/ideil-research-scope-az6yia`: 0557b70 merged, commit 0f985de)

| Check | Tail |
|---|---|
| `lake build --wfail` | Build completed successfully (366 jobs) |
| `lake exe ideil-test` | unit: 1073 passed, 0 failed |
| `lake exe ideil-gui-test` | gui stub: 1495 passed, 0 failed (M2: 165 checks in `LeanTests/ScrollbarsTabsMouse.lean`) |
| `lake exe ideil-engine-test` | engine-unit: 283 passed, 0 failed |
| `bash scripts/purity-check.sh` | purity-check: PASS (no new C; the jobs use `Ideil.Rt.IO`) |
| `home-leak-check.sh` ideil-test / ideil-gui-test / ideil-engine-test | nothing written under HOME (exit 0) ×3 |
| pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 195 tests in 402.0 s, OK (skipped=3) (incl. `93_mouse_targets`) |
| `bash scripts/gui-smoke.sh` | gui-smoke: PASS (exit 0; r19 = `tests/gui/targets_mouse.txt`, 15 shots `targets_*.png`, "new-folder created and deleted by mouse") |
| `bash scripts/gui-regress.sh` | gui-regress: PASS (idle-cpu 20 ms in 10 s, 0 %) |
| `bash scripts/bundle-app.sh --test` | bundle-app: OK dist/IDEIL.app (document / argv / worker PASS) |
| `mac-menu-check.sh`, real-input `mac-drive.sh` | blocked: macOS Automation permission pending (`timeout 8 osascript … System Events` exit 124; deferred to QA-3) |

Before the merge the same suites ran green on 5ba48fe (unit 1073, stub 1319, engine 283, pty 192 OK, gui-smoke PASS,
purity PASS, home-leak ×3).

## Real check

- TUI at 120×40 with SGR mouse (`tests/harness/cli.mjs`, `IDEIL_ENGINE=off IDEIL_CHROME=on`, a
  temp project with `Main.lean` / `Other.lean` / `lakefile.lean`): a click on the status bar's file
  item (SGR `0;17;40`) opened `Reveal in Sidebar / Copy Path / Revert` above the bar, a click on
  `Copy Path` → `Copied /tmp/m2/tui/proj/Main.lean`; Ctrl-B, a right press on `Other.lean`'s row
  → `Open / New File… / New Folder… / Rename… / Delete… / Reveal in Sidebar / Copy Path / Refresh`;
  `New File…` → the prompt `> new-file.lean  New file (Enter creates, Esc cancels)` with the
  `[Create]` row and `New file in /tmp/m2/tui/proj/`; a click on `[Create]` → `Created
  new-file.lean`, the file in the tree and open in a tab; a right press on a row → `Delete…` → the
  `┌─ Delete ─┐` box (`Delete lakefile.lean? / This cannot be undone. / [Delete] [Cancel]`), a click
  on `[Delete]` → `Deleted lakefile.lean`, the row gone, the file gone from disk; a middle press
  (SGR `1;30;2`) on the `Main.lean ×` tab closed it. Screen dumps read with `cli.mjs text`.
- GUI (`tests/gui/targets_mouse.txt` through gui-drive, shots read with the Read tool): the
  editor's thumb (a grey rounded bar in the last column) sat on rows 18–23 after the drag (the view
  at line 92) and on rows 25–30 after the page down (line 127; the rows measured with
  `tests/gui/png_probe.py ink`); the `E` mark click put the cursor at `Ln 1, Col 16` with
  `error: Type mismatch …` in the message line; the file menu above the status bar; the crumb menu
  with the six siblings; the strip after the wheel (`‹ type_error.lean × ok.lean × …`), after the
  reorder (`type_error.lean` first, `Moved type_error.lean to position 1`) and after the middle
  press (`[1/5]`, no `ok.lean`); the Problems row click (`Ln 1, Col 16`, the row selected); the
  Terminal tab with `[+]` and a fresh `eric@Mac work %` prompt (`New shell`); the Build tab with
  `[⟳]` after the re-run; the tree menu; the `[Create]` prompt; `▸ new-folder` as the first row
  (`Created folder new-folder`); the Delete dialog (`[Delete] [Cancel]`, Cancel selected); the
  tree without it (`Deleted new-folder`); gui-smoke confirms the folder is gone from disk.
- `mac-menu-check.sh` / real-input `mac-drive.sh`: blocked: macOS Automation permission pending
  (`osascript … System Events` times out; deferred to QA-3). The macOS menus are unchanged by M2.

## For M3

- New commands with no menu entry yet (the coverage test's list): `treeNewFile`, `treeNewFolder`,
  `treeRename`, `treeDelete` (`Explorer: …`; a `File` or `Explorer` submenu, and the tree's
  context menu already has them), `newTerminal` (`Terminal: New Shell`, the Terminal menu),
  `searchAgain` (`Search: Run Last Search Again`), M1's `findToggleCase`; `treeOpAccept` is hidden
  (a prompt's accept, exempt).
- The status bar's right-press panel menu (M3) can reuse `State.showMenu … .status` as the item
  menus here do; the status items take the left press only.
- `Panel.headerButtons` is the place for more header buttons (B5's Work Queue / Sorries `[Refresh]`
  could move there); `Panel.headerButtonCells` right-aligns them before ` ⤢ ×`.
- A `kernel check` toggle command would slot into `ContextMenu.forStatusKernel`.

## Open items for QA-3

- Real GUI input: the thumb drag with a real pointer (the drag events come from GLFW motion while
  pressed), the hand pointer over the thumb / marks / `‹ ›` / `[+] [⟳]`, a middle press with a
  real mouse (`MouseButton.middle` from `c/ideil_gui_input.c`), the tab reorder drag.
- `mac-menu-check.sh` (Automation permission), as for B1 / B4 / M1.
- The infoview's and the terminal's thumbs with real content (the stub covers the geometry; the GUI
  script has no infoview with `IDEIL_INFOVIEW_AUTO=off`).
- The split editor's other group has no scrollbar (decision 5); the Scratchpad tab none.
- The outline has no keyboard focus stop (decision 8).
- `Revert hunk` on a real git repository (the stub test uses a fake HEAD text through
  `AppMsg.gitShown`); `Show diff` is a summary line, not a peek view.
- The `Delete…` of a folder is recursive and permanent (no Trash).
