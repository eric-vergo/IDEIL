# WP4-M3: menus everywhere (the menu tree, the macOS bar, the `≡` menu, the panel menu)

## What

- `Ideil/UI/MenuTree.lean` (new, pure): `MenuDef {title cmd? tuiOnly}`, `MenuTree.menus` (the one table
  of the command menus: File, Edit, View, Go, Lean, Git, Blueprint, Terminal), `names`, `entries`,
  `guiEntries` (the bar's: no `tuiOnly` entries), `items isGui name` (the terminal's rows: separators
  dropped, `Command.guiOnly` dropped in the terminal, `tuiOnly` dropped in the GUI), `topItems` (one
  `.submenu name` row per menu), `commands` (the coverage test's menu side).
- `IdeilGui/Menu.lean`: `menus = #[appMenu] ++ MenuTree.names.map ofTree ++ #[windowMenu]`; the C side
  (`c/ideil_gui_menu.m`) is unchanged (it builds whatever `encode` lists). Bar: `IDEIL, File, Edit,
  View, Go, Lean, Git, Blueprint, Terminal, Window`.
- `ContextMenu`: `MenuAction.submenu name`, `MenuAction.panelTab t`, `MenuParent {items rect sel}`,
  `ContextMenu.parent?` (a submenu's parent level, kept drawn), `parentRowAt`, `parentRect`,
  `toParent?`, `forStatusPanel` (Problems / Build / Terminal / Search / Audit / Work Queue / Sorries /
  Scratchpad / Key Reference).
- `RunMenu`: `openMenuBar` (the `≡` press: `showMenu MenuTree.topItems` hanging from the bar cell),
  `submenuRect` (to the parent's right, or its left at the screen edge; the first row on the parent's
  row when the rows fit below, else moved up, else clipped to the screen), `openSubmenu`, `menuBack?`,
  `menuSibling` (the parent's row `j`: its submenu, or the row selected), `showPanelTab` (`run` for
  the terminal / scratchpad / problems so a shell is spawned and the history loaded; the other tabs by
  switching), `menuKey` (Enter / Right open a submenu row, Right on a plain row goes to the next menu,
  Left back to the parent; Left / Right swallowed on the `≡` top level; Esc closes everything),
  `menuMouse` (a press on a parent row opens that submenu, the GUI's motion over a parent row switches,
  `≡` while its menu is open closes it; a press outside closes and acts as before), `openContextMenu`'s
  `.status` arm (the panel menu), `RunMenu.handle`'s `.toggleScrollbars`.
- `Layout.BarHit.menu`, `Layout.barMenuCol = 6` (hit 5..7, left of the centre box); `View.drawCommandBar`
  draws `≡` (accent while its menu is open); `View.drawContextMenu` draws the parent level first;
  `decorations` boxes both; the cursor hides under both.
- `Command.toggleScrollbars` (`View: Toggle Scrollbars`, GUI only): the `ChromePrefs.scrollbars` part.
- `State.barPrefs`: the terminal's default is now the bar at 100+ columns (see
  `WP4-M3-command-bar-default.md`).
- Tests `LeanTests/MenusMouse.lean` (coverage, layout, geometry, keys, the panel menu, the script cells),
  `tests/gui/menus_mouse.txt` (gui-smoke r20), `tests/scenarios/94_tui_menus.txt`; `U3Menus`,
  `B1Blueprint`, `B5Sorries`, `B6Scratch`, `M2Mouse` expectations updated for the moved items.

## The menu table (the macOS bar; the terminal's `≡` shows the same minus GUI-only / plus TUI-only)

| Menu | Items (`\|` = separator) |
|---|---|
| IDEIL (native) | About IDEIL \| Hide IDEIL, Hide Others, Show All \| Quit IDEIL (`Command.quit`) |
| File | New File, Open File…, Open Folder…, Open Recent…, Close Folder \| Save, Save All, Revert File \| Explorer: New File…, Explorer: New Folder…, Explorer: Rename…, Explorer: Delete…, Explorer: Refresh \| Copy Path, Reveal in Sidebar \| Restore from Recovery Copy \| Close Tab, Close Other Tabs (TUI: \| Quit) |
| Edit | Undo, Redo \| Cut, Copy, Paste, Select All \| Find, Replace, Find Next, Find Previous, Replace One, Replace All, Find: Toggle Match Case \| Find in Files…, Replace in Files…, Run Last Search Again \| Toggle Line Comment, Duplicate Line, Move Line Up, Move Line Down \| Trigger Completion |
| View | Toggle Sidebar, Toggle Infoview, Pin / Unpin Infoview, Problems \| Command Palette…, Key Reference \| Zoom In, Zoom Out, Reset Zoom (GUI) \| Error Lens, Unicode Abbreviations, Scrollbars (GUI) \| Color Theme…, Color Theme Editor, Save Theme, Dark+ Theme, Dark Theme (16 Colours), Light+ Theme, Custom Theme (theme.conf) \| Change Language Mode…, Markdown: Open Preview, Open Preview to the Side, Image: Fit to Window, Image: Actual Size \| Welcome, Reopen Session Tabs \| Split Editor Right, Join Editors, Focus First Editor Group, Focus Second Editor Group, Focus Other Editor Group, Move Tab to Other Group, Open to the Side \| Open URL in Web View…, Close Web View (GUI) (TUI: \| Redraw Screen) |
| Go | Go to Definition, Open Documentation, Find All References, Back, Forward \| Go to File…, Go to Line…, Go to Symbol… \| Next Problem, Previous Problem \| Next Tab, Previous Tab |
| Lean | Build Project, Cancel Build, Restart Engine \| Quick Fix…, Show Hover, Rename Symbol \| Comparator: Audit, Compare With… \| Scratchpad |
| Git | Commit…, Stash, Refresh \| Diff with HEAD |
| Blueprint | Build, Build and Serve, Stop Server \| Open, Open in Web View (GUI), Open in Browser \| Work Queue, Sorry Tracker |
| Terminal | New Shell, Kill Shell, Toggle Terminal |
| Window (native) | Minimize, Zoom \| Bring All to Front |

Status bar, right press (both shells): Problems, Build, Terminal, Search, Audit, Work Queue, Sorries,
Scratchpad, Key Reference.

## Decisions

1. **One tree for both shells.** The bar used to be written by hand in `IdeilGui/Menu.lean`; the
   terminal's `≡` menu needs the same table in `Ideil/UI`, so the table moved to `MenuTree.lean` and
   the GUI wraps it with the two native menus. The coverage test reads `MenuTree.commands`, so a
   command added to the bar is in the terminal's menu by construction.
2. **Moves, not copies.** `Build Project` and `Cancel Build` left View for Lean, `Quick Fix…` left Edit
   for Lean, `Git: Diff with HEAD` left Go for Git (as `Diff with HEAD`), `Scratchpad` left Blueprint
   for Lean (it is a `#eval` tool, not a blueprint one; `Sorry Tracker` stays beside `Work Queue`
   as B5 paired them). Three GUI scripts (`blueprint_build_mouse`, `scratchpad_mouse`,
   `targets_mouse`) and the tests pinning them follow. A command appears once in the bar.
3. **Exemptions (the coverage test's list, one word each).** `wordLeft` / `wordRight` (cursor),
   `deleteWordLeft` / `deleteWordRight` (editing), `focusNext` / `focusPrev` (focus: a click on a
   pane), `sidebarNarrower` / `sidebarWider` / `infoviewWider` / `infoviewNarrower` (drag),
   `contextMenu` (mouse: the right button itself), `acceptPathPick` / `treeOpAccept` (hidden: a
   prompt's accept), `scratchRun` / `scratchClear` / `scratchHistory` / `workQueueRefresh` /
   `resetTheme` (button: the panel's `[Run] [Clear] [History]`, `[Refresh]`, the theme editor's
   `[Reset]`). The test also fails when an exempt command gains a menu entry, so the list stays
   honest. Everything else is in a menu: the theme presets and Save Theme, the image commands,
   Pin / Unpin Infoview, Show Hover, Rename Symbol, Find All References, Trigger Completion,
   Unicode Abbreviations, Error Lens, Redraw Screen (TUI), Quit (TUI), the Explorer group.
4. **`toggleScrollbars` is a new command** (the plan's "Scrollbars toggle"): `View: Toggle
   Scrollbars`, GUI only (the terminal answers with a message); it flips `ChromePrefs.scrollbars`,
   which is not saved in the UI config (as the other chrome parts).
5. **Two levels, one overlay.** A submenu is an ordinary `ContextMenu` whose `parent?` holds the
   top level's rows, box and selected row; `MenuAction.submenu name` names a tree menu. `View`
   (30 rows in the terminal, 36 in the GUI) needs a 40-row window to show whole; at fewer rows the
   submenu is moved up to row 0 and clipped (120×12: 12 rows). A scrolling menu is left for QA-3.
   **F-3 (QA7-302):** the box keeps every item and scrolls (`ContextMenu.scroll`,
   `docs/decisions/WP4-F3-fixes.md`).
6. **`≡` toggles.** A press on `≡` while its menu is open closes it (and is swallowed), rather than
   closing and reopening it as a press outside the box would.
7. **The panel menu shows, never hides.** `panelTab t` on a tab that is already shown focuses the
   panel; the terminal, the scratchpad and the problems go through their commands (`toggleTerminal`
   spawns the shell, `scratchpad` loads the history), the other tabs by switching `panel.tab`
   (an empty Search / Audit / Work Queue / Sorries tab shows its header; the `[Refresh]` / search
   prompt fill it). `Search` therefore does not open the Find in Files prompt: the menu is the panel's.
8. **Keys in the two-level menu.** Right on a submenu row opens it; Right on a plain row inside a
   submenu goes to the next menu (as menu bars do); Left goes back to the parent level; Esc closes
   everything (the deliverable: "Esc / outside closes"); Left / Right on the `≡` top level are
   swallowed rather than closing the menu and moving the cursor.
