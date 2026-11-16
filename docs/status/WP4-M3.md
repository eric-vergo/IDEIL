# WP4-M3 status: menus everywhere (mouse parity)

Done (worktree branch `wt-m3`, from `claude/ideil-research-scope-az6yia` at e649ce0 = every B package + M1 + M2;
nothing new on the branch to merge before the acceptance).
Decision files: `docs/decisions/WP4-M3-menus.md` (the tree, the moves, the exemption list, the two-level
menu, the panel menu), `docs/decisions/WP4-M3-command-bar-default.md` (the product decision for the user).

## What landed

- **One menu tree for both shells** (`Ideil/UI/MenuTree.lean`, new): `MenuTree.menus` is the table of
  the command menus (File, Edit, View, Go, Lean, Git, Blueprint, Terminal); `IdeilGui/Menu.lean`'s
  `menus` is `IDEIL ++ tree ++ Window` (the C side unchanged), so the macOS bar is now `IDEIL, File,
  Edit, View, Go, Lean, Git, Blueprint, Terminal, Window` (`scripts/mac-menu-check.sh` wants `Apple, …`
  in that order). `tuiOnly` entries (File ▸ Quit, View ▸ Redraw Screen) exist in the terminal's menu
  only; `Command.guiOnly` entries (Zoom, Scrollbars, the web window) in the GUI's only.
- **New / moved menu items**: `Lean` (Build Project, Cancel Build, Restart Engine | Quick Fix…, Show
  Hover, Rename Symbol | Comparator: Audit, Compare With… | Scratchpad), `Git` (Commit…, Stash,
  Refresh | Diff with HEAD), `Terminal` (New Shell, Kill Shell, Toggle Terminal); `File` gains Revert
  File, the Explorer group (New File… / New Folder… / Rename… / Delete… / Refresh), Copy Path, Reveal in
  Sidebar, Close Other Tabs; `Edit` gains Replace One / All, Find: Toggle Match Case, Run Last Search
  Again, Duplicate Line, Move Line Up / Down, Trigger Completion; `View` gains Pin / Unpin Infoview,
  Error Lens, Unicode Abbreviations, Scrollbars (new command `View: Toggle Scrollbars`, GUI), the theme
  group (Color Theme…, Color Theme Editor, Save Theme, Dark+, Dark 16, Light+, Custom), Image: Fit /
  Actual Size, the split group in full (Focus First / Second Group, Move Tab to Other Group, Open to the
  Side); `Go` gains Find All References. Moved: Build / Cancel Build (View → Lean), Quick Fix… (Edit →
  Lean), Diff with HEAD (Go → Git), Scratchpad (Blueprint → Lean). Full table in the decision file.
- **Coverage test** (`LeanTests/MenusMouse.lean`, part 2): every `Command.all` entry is in the tree or in a
  `ContextMenu.for*` menu (every variant sampled with its options on), except the exemption list with
  one-word reasons: `wordLeft` / `wordRight` (cursor), `deleteWordLeft` / `deleteWordRight` (editing),
  `focusNext` / `focusPrev` (focus), `sidebarNarrower` / `sidebarWider` / `infoviewWider` /
  `infoviewNarrower` (drag), `contextMenu` (mouse), `acceptPathPick` / `treeOpAccept` (hidden),
  `scratchRun` / `scratchClear` / `scratchHistory` / `workQueueRefresh` / `resetTheme` (button). The
  test also fails when an exempt command gains an entry.
- **TUI mouse path**: the command bar's `≡` button (`Layout.barMenuCol = 6`, `BarHit.menu`, hit 5..7;
  both shells, shown whenever the bar is; in `accent` while open) opens the tree as a two-level
  context menu: the top level lists the menu names (`MenuTree.topItems`, rows `.submenu name`), a row
  (press, Enter, Right, or the GUI pointer resting on it) opens its items beside the parent
  (`RunMenu.openSubmenu` / `submenuRect`: to the right, or the left at the screen edge; moved up or
  clipped when the rows do not fit below), the parent stays drawn with its row selected
  (`ContextMenu.parent?`, `MenuParent`); Left goes back, Right on a plain row goes to the next menu,
  Esc or a press outside closes, `≡` again closes. A **right press on the status bar** opens the panel
  menu (`ContextMenu.forStatusPanel`: Problems / Build / Terminal / Search / Audit / Work Queue /
  Sorries / Scratchpad + Key Reference; `MenuAction.panelTab`, `RunMenu.showPanelTab`: shows, never
  hides) in both shells, so the panel is reachable by mouse even below 100 columns.
- **`IDEIL_COMMAND_BAR` default**: on in the terminal at 100+ columns whatever `IDEIL_CHROME` says
  (`State.barPrefs`); `off` still disables; GUI and `IDEIL_CHROME` unchanged. The pty harness keeps
  the pre-M3 rule as its default (`on` iff `IDEIL_CHROME=on`), computed after a scenario's `env`
  lines, so the 44 scenarios at 100+ columns that pin rows are untouched; `unenv IDEIL_COMMAND_BAR`
  sees the real default (scenario 94). `docs/MAC-APP.md`, `tests/scenarios/README.md`, `docs/QA-GUI.md`
  updated; `docs/NIGHT-REPORT-3.md` left as round-3 history.
- Hot spots: `Commands.lean` one `-- M3` block (`toggleScrollbars`: constructor / `all` / `guiOnly` /
  `title`); `IdeilGui/Menu.lean` (`menus` from the tree); `lakefile.lean` `M3Tests`; `Gui.lean` import +
  run line; `gui-smoke.sh` the r20 block; `Layout.lean` (`BarHit.menu`, `barMenuCol`, `barHit?` arm);
  `RunBounds.lean` (`barPrefs`, the `.menu` arm); `ContextMenu.lean` (`-- M3` blocks); `RunMenu.lean`
  (`-- M3` block + the `menuKey` / `menuMouse` / `openContextMenu` / `runMenuAction` / `handle` arms);
  `View.lean` (`≡`, the parent box in `drawContextMenu` / `decorations` / the cursor rule). No new C;
  `docs/PURITY.md` unchanged. Three GUI scripts follow the moved items (`blueprint_build_mouse`: `menu
  Lean Cancel Build`; `scratchpad_mouse`: `menu Lean Scratchpad`; `targets_mouse`: `menu Lean Build
  Project`) with their pins in `B1Blueprint` / `B6Scratch` / `M2Mouse`; `U3Menus` (bar, File) and
  `B5Sorries` (Blueprint's last group) updated.
- Tests: `LeanTests/MenusMouse.lean` (`M3Tests`, 92 checks (80 check sites + 12 pinned script cells): the bar and every menu's titles, tidy
  separators, the TUI / GUI row filters, `encode` ids, the coverage rule and its list, `toggleScrollbars`,
  `barPrefs`, the bar at 120×40 / 99×40 / 80×24, the `≡` hits and glyph, the top level's rows and
  rendering, the Lean submenu's geometry and rows, a row runs its command, parent-row press and motion
  switching, `≡` toggling, outside press, the key paths (Down / Right / Enter / Left / Esc / End / the
  next menu), the right-edge and 120×12 clipped placements, the GUI pointer and GUI rows, the status
  menu on the plain and chrome bars and every row's effect, the cells of `tests/gui/menus_mouse.txt` and
  `tests/scenarios/94_tui_menus.txt` with the rows the scenario reads); `tests/scenarios/94_tui_menus.txt`
  (120×40 at the defaults: `≡` → names, `≡` again closes, `≡` → Lean → Scratchpad, keyboard `≡` Down
  Down Right Enter → Toggle Sidebar, status right press → Problems); `tests/gui/menus_mouse.txt` (r20 in
  gui-smoke, 7 shots `menus_*.png`: `≡`, Lean submenu, Restart Engine, `menu Git Refresh`, `menu
  Terminal New Shell`, the status menu, Build).

## Menu table (for R's report)

| Menu | Items (`\|` = separator; GUI / TUI marks where a shell differs) |
|---|---|
| IDEIL (native, GUI) | About IDEIL \| Hide IDEIL, Hide Others, Show All \| Quit IDEIL |
| File | New File, Open File…, Open Folder…, Open Recent…, Close Folder \| Save, Save All, Revert File \| Explorer: New File…, Explorer: New Folder…, Explorer: Rename…, Explorer: Delete…, Explorer: Refresh \| Copy Path, Reveal in Sidebar \| Restore from Recovery Copy \| Close Tab, Close Other Tabs \| Quit (TUI) |
| Edit | Undo, Redo \| Cut, Copy, Paste, Select All \| Find, Replace, Find Next, Find Previous, Replace One, Replace All, Find: Toggle Match Case \| Find in Files…, Replace in Files…, Run Last Search Again \| Toggle Line Comment, Duplicate Line, Move Line Up, Move Line Down \| Trigger Completion |
| View | Toggle Sidebar, Toggle Infoview, Pin / Unpin Infoview, Problems \| Command Palette…, Key Reference \| Zoom In, Zoom Out, Reset Zoom (GUI) \| Error Lens, Unicode Abbreviations, Scrollbars (GUI) \| Color Theme…, Color Theme Editor, Save Theme, Dark+ Theme, Dark Theme (16 Colours), Light+ Theme, Custom Theme (theme.conf) \| Change Language Mode…, Markdown: Open Preview, Open Preview to the Side, Image: Fit to Window, Image: Actual Size \| Welcome, Reopen Session Tabs \| Split Editor Right, Join Editors, Focus First Editor Group, Focus Second Editor Group, Focus Other Editor Group, Move Tab to Other Group, Open to the Side \| Open URL in Web View…, Close Web View (GUI) \| Redraw Screen (TUI) |
| Go | Go to Definition, Open Documentation, Find All References, Back, Forward \| Go to File…, Go to Line…, Go to Symbol… \| Next Problem, Previous Problem \| Next Tab, Previous Tab |
| Lean | Build Project, Cancel Build, Restart Engine \| Quick Fix…, Show Hover, Rename Symbol \| Comparator: Audit, Compare With… \| Scratchpad |
| Git | Commit…, Stash, Refresh \| Diff with HEAD |
| Blueprint | Build, Build and Serve, Stop Server \| Open, Open in Web View (GUI), Open in Browser \| Work Queue, Sorry Tracker |
| Terminal | New Shell, Kill Shell, Toggle Terminal |
| Window (native, GUI) | Minimize, Zoom \| Bring All to Front |
| status bar, right press | Problems, Build, Terminal, Search, Audit, Work Queue, Sorries, Scratchpad, Key Reference |

## Inventory rows closed (`docs/plan4/mouse-inventory.md`)

- §2 Command bar: "The bar itself: not shown in the TUI by default" (closed: on at 100+ columns);
  "No Terminal / Build entry point" (closed: `≡` ▸ Terminal / Lean ▸ Build Project, the status
  menu's Build / Terminal).
- §4 Error lens "no toggle anywhere by mouse" (closed: View ▸ Error Lens). Zoom by mouse stays the
  View menu (GUI; Ctrl+wheel not in scope).
- §6 Status bar: `⑂ branch` "only Git: Refresh" was M2's; the message line still has no handler.
- §8 Bottom panel: "TUI without the command bar: no way to open the panel by mouse" (closed: the
  status bar's right-press panel menu, both bars, any width).
- "Commands with no macOS-menu or context-menu entry": every row closed: `redraw` (TUI View),
  `replaceOne` / `replaceAll` / `completion` / `toggleAbbrev` (Edit / View), `revealInSidebar` /
  `copyPath` (File), `colorTheme` / `resetThemeDark` / `themeDark16` / `themeCustom` / `themeLight` /
  `saveTheme` (View), `toggleTerminal` (Terminal), `toggleErrorLens` (View), `gitCommit` / `gitStash`
  / `gitRefresh` (Git), `compareWith` / `comparatorAudit` / `restartEngine` (Lean), `revertFile`
  (File), `duplicateLine` / `moveLineUp` / `moveLineDown` (Edit), `closeOtherTabs` (File). Left on
  the exemption list with a reason: the word motions / deletions, `focusNext` / `focusPrev`, the
  width commands, `contextMenu`, the hidden accepts, the panel / theme-editor buttons.
- "TUI only: everything that appears only in the macOS menus has no mouse path in the terminal"
  (closed: the `≡` menu shows the same tree, plus Quit and Redraw Screen).
- M2's notes for M3: `treeNewFile` / `treeNewFolder` / `treeRename` / `treeDelete` (File),
  `newTerminal` (Terminal), `searchAgain` (Edit), `findToggleCase` (Edit) all have entries;
  `treeOpAccept` exempt (hidden).

## Acceptance (on `wt-m3` after `git merge claude/ideil-research-scope-az6yia`: 192d7c1 (M2's `--wfail` fix) merged as 25bb7cd; the suites below ran on cd67927 = e649ce0 + M3, then the build / unit / stub / engine / purity / home-leak set again on 25bb7cd with the same tails)

| Check | Tail |
|---|---|
| `lake build --wfail` | Build completed successfully (368 jobs); `lake build --wfail ideil-test ideil-gui-test ideil-engine-test`: Build completed successfully (438 jobs), no warnings |
| `lake exe ideil-test` | unit: 1073 passed, 0 failed |
| `lake exe ideil-gui-test` | gui stub: 1587 passed, 0 failed (M3: 92 checks in `LeanTests/MenusMouse.lean`) |
| `lake exe ideil-engine-test` | engine-unit: 283 passed, 0 failed |
| `bash scripts/purity-check.sh` | purity-check: PASS (no new C) |
| `home-leak-check.sh` ideil-test / ideil-gui-test / ideil-engine-test | nothing written under HOME (exit 0) ×3 |
| pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 196 tests in 402.8 s, OK (skipped=3) (incl. `94_tui_menus`; 64 / 73 / 93 keep their bar through the harness rule) |
| `bash scripts/gui-smoke.sh` | gui-smoke: PASS (exit 0; r20 = `tests/gui/menus_mouse.txt`, 7 shots `menus_*.png`; the three scripts with moved `menu` steps pass) |
| `bash scripts/gui-regress.sh` | gui-regress: PASS (idle-cpu 30 ms in 10 s, 0 %) |
| `bash scripts/bundle-app.sh --test` | bundle-app: OK dist/IDEIL.app (worker PASS) |
| `mac-menu-check.sh`, real-input `mac-drive.sh` | blocked: macOS Automation permission pending (`timeout 8 osascript … System Events` exit 124; deferred to QA-3). The bar list in the script is updated; `U3Menus` / `M3Menus` pin the layout. |

## Real check

- TUI at 120×40 with SGR mouse (`tests/harness/cli.mjs`, `IDEIL_ENGINE=off`, no `IDEIL_COMMAND_BAR`
  → the bar by default, `/tmp/m3/tui/proj/Main.lean`): row 0 ` ◀ ▶  ≡ … Main.lean — proj … ▯ ▭ ▯`;
  a press on `≡` (SGR `0;7;1`) listed `File Edit View Go Lean Git Blueprint Terminal` on rows 1..8 at
  x 6; a press on `Lean` (`0;9;6`) opened `Build Project F7 / Cancel Build / Restart Engine Ctrl-R /
  Quick Fix… Alt-Enter / Show Hover F4 / Rename Symbol F2 / Comparator: Audit / Compare With… /
  Scratchpad` beside it from row 5 at x 17 with the parent still drawn; a press on `Restart Engine`
  (`0;20;8`) closed both and showed `Restarting engine`; a right press on the status bar (`2;10;40`)
  opened `Problems F10 / Build / Terminal Alt-\` / Search Alt-Shift-F / Audit / Work Queue / Sorries /
  Scratchpad / Key Reference` above the bar (rows 30..38), a press on `Problems` (`0;12;31`) showed
  the panel with `[Problems (0)]`; `≡` then Down Down Right opened the View items (`Toggle Sidebar
  Ctrl-B` first), Esc closed everything; Ctrl-Q quit. Screen dumps read with `cli.mjs text`.
- GUI (`tests/gui/menus_mouse.txt` through gui-drive at 140×40, embedded engine, shots read with the
  Read tool): `menus_lean.png` shows the top level (`File … Terminal`, `Lean` highlighted) with the
  Lean items and their keys (`Build Project Cmd-Shift-B`, `Restart Engine Cmd-R`, `Show Hover Cmd-K
  Cmd-I`, `Rename Symbol F2`) in a rounded box beside it and `≡` in blue; `menus_restart.png` the
  editor alone with `Restarting engine` in the message line; `menus_status_menu.png` the panel menu
  above the status bar (`Problems Cmd-Shift-M`, `Terminal Ctrl-\``, `Search Cmd-Shift-F`, …, `Key
  Reference`) over the terminal tab the `menu Terminal New Shell` step had opened (`eric@Mac … %`);
  `menus_status_build.png` the `[Build]` tab shown after the Build row.
- `mac-menu-check.sh` / real-input `mac-drive.sh`: blocked (Automation permission; QA-3).

## Open items for QA-3

- The real macOS bar: `mac-menu-check.sh` with the new list (`Apple, IDEIL, File, Edit, View, Go, Lean,
  Git, Blueprint, Terminal, Window`), a real click on Lean ▸ Restart Engine, Git ▸ Refresh, Terminal ▸
  New Shell; key equivalents shown for the new items (`Cmd-Shift-B`, `Cmd-R`, `Cmd-.`, `F2`, `Alt-C`,
  `Alt-Up` …) are display-only as before (decision U3-1).
- A long submenu on a short window: View (30 rows TUI / 36 GUI) is clipped below 40 rows (moved to
  row 0, the tail dropped); a scrolling menu or a split View menu if QA-3 finds it in the way.
  **F-3 (QA7-302):** menus taller than their box scroll (`▲` / `▼` rows, wheel, keys). **F-3
  (QA7-303):** below 100 columns the status bar's panel menu gains `Menu ▸` opening the `≡` tree.
- The GUI pointer resting on a parent row switches the submenu (as the stub shows); check the feel
  with a real pointer (a diagonal move from a parent row to its submenu crosses the rows below it).
- `View ▸ Scrollbars` is a session toggle (not in the UI config), as the other chrome parts.
- The status-bar menu's `Search` shows the Search tab (empty before a search): Edit ▸ Find in Files…
  is the prompt.
- Quit from the terminal's `≡` ▸ File ▸ Quit goes through the quit dialog as Ctrl-Q does.
