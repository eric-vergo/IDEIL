<!-- Round 4 design notes, written by the planning agents on 2026-10-27; PLAN-4.md is the contract and wins where they differ. -->

I've built the inventory below. Four findings matter most:

- **The quick pick has no mouse handling at all.** Every flow that goes through it (palette, Go to File/Symbol/Line, Quick Fix, Rename, Find/Replace in Files, Git Commit, Save As, Compare With, Color Theme) still needs the keyboard to choose, confirm or cancel.
- **The quit/close confirmations and the key reference ignore the mouse.**
- **Neither shell has a scrollbar.**
- **`Overlay.prompt` is never constructed.** It is dead code, so the real yes/no confirmations live elsewhere (details at the end).

Handlers are cited as file:line. The `.mouse` dispatch order is `Update.lean:315-349`: `menuMouse` → right-press opens the context menu → `commandBarMouse` → `RunChrome.mouse` → `boundaryMouse` → `themeEditorMouse` → `navMouse` → `termMouse` → `p4Mouse` → `treeMouse` → `RunInfoview.press` → `mouseEvent`. Every one of these except `mouseEvent` first requires `mode == .normal`, and most also require no open overlay.

**Shell caveats:**
- The macOS menu bar only exists in the GUI on macOS (`c/ideil_gui_menu.m`).
- In the TUI, `ChromePrefs` defaults to all off (`Layout.lean:57-70`, `RunBounds.lean:67-75`). That means no tab ×, no breadcrumbs, no clickable status items, no infoview buttons, no panel `⤢ ×`. The command bar only shows with `IDEIL_CHROME=on` and at least 100 columns.

## 1. Modes and overlays (the biggest gaps)

| Element | Keyboard | Mouse today | Missing |
|---|---|---|---|
| Quick pick (palette, Go to File/Symbol/Line, Color Theme, Quick Fix list, Rename / Find-in-Files / Replace-in-Files / Git Commit / Save As inputs, definition list, Compare With) | Typing, Up/Down/PgUp/PgDn/Home/End, Enter, Esc, F1, F5, Ctrl-A, Ctrl-V (`Update.lean:89-120`) | Ignored (`Reduce.lean:558`). The only exit is a press on the command bar outside its centre box, which closes it (`RunBounds.lean:140-145`). A click elsewhere does not close it, and right-click is blocked (`Update.lean:324`). | Click a row to accept, wheel to scroll, click outside or a × to cancel, an OK button for `.input` modes, a click to place the caret in the query |
| Quit confirmation (`Mode.confirmQuit`) | Ctrl-Q again discards, Ctrl-S saves all, Esc cancels (`Update.lean:265-271`) | Nothing: `mouseEvent` returns early when the mode isn't normal (`Reduce.lean:556`). The GUI menu's Quit again quits, and any other menu item cancels (`Update.lean:285`, `:296`). | `[Discard & Quit] [Save All] [Cancel]` buttons |
| Close confirmation (`Mode.confirmClose`) | Ctrl-W again, Esc | Clicking the same tab's × again closes it (`Reduce.lean:548-554`). The menu's Close Tab works too (`Update.lean:286`). | Explicit Close/Cancel buttons. The TUI without `tabClose` has none of this. |
| Overwrite after the file changed on disk | Ctrl-S again (`App.lean:333`, `Update.lean:257`) | None | Overwrite / Revert buttons |
| Replace-in-Files confirmation | Enter / Esc in a quick-pick input (`RunSearch.lean:157-159`) | None (it is a quick pick) | Confirm / Cancel buttons |
| Key Reference (`Mode.help`) | Esc/F1 close; Up/Down/PgUp/PgDn/Home scroll (`Update.lean:239-251`) | None (`Reduce.lean:556`). In the GUI a menu command closes it (`Update.lean:296`). | Close button or click outside, wheel scroll |
| Context menu | Up/Down/Home/End, Enter, Esc (`RunMenu.lean:201`) | Fine: left press runs a row, motion selects, a press outside closes (`RunMenu.lean:221-243`) | — |
| Hover box | Esc closes; F4 opens | Any press closes it (`RunNav.lean:282`). The GUI opens it on mouse rest (`RunNav.lean:289-295`, `:319-326`). In the TUI there's no rest hover, only the context menu's Show Hover. | No go-to-definition link, no scroll past `maxRows` 8 (`Hover.lean:43`) |
| Completion popup | Up/Down/Tab/Enter/Esc (`RunNav.lean:333-354`) | Any press closes it; items aren't clickable | Click to accept, wheel |
| `Overlay.popup` | Esc/Up/Down (`Update.lean:212-219`) | A press outside closes it (`Reduce.lean:560`) | Never constructed (dead) |

## 2. Command bar (`RunBounds.lean:135-166`, `Layout.lean:276-301`)

| Element | Mouse today | Missing |
|---|---|---|
| `◀ ▶` | Back / Forward | — |
| Centre box | Opens quick open | Quick pick is keyboard-only (see section 1) |
| `▯ ▭ ▯` | Toggle the sidebar; panel (runs `.problems` or hides it); infoview | No Terminal / Build entry point |
| The bar itself | Not shown in the TUI by default | — |

## 3. Tab strip (`Reduce.lean:524-533`, `State.lean:580-654`)

| Element | Mouse today | Missing |
|---|---|---|
| Tab label | Left press switches | — |
| `×` | Closes (dirty → prompt) | Off in the TUI by default (`tabClose`) |
| `‹ ›` overflow markers (`View.lean:397-398`) | Not clickable (not in `tabAt`'s items) | Click to scroll; tabs hidden off-screen can't be reached by mouse |
| Wheel over the tabs | Nothing (`mouseIn` maps `.tabBar` to no pane, `Reduce.lean:510-518`) | Scroll the tabs |
| Middle-click | Ignored (left button only, `Reduce.lean:520`) | Close the tab |
| Drag | None | Reorder |
| Right-click | Close / Close Others / Save (`ContextMenu.lean:88`) | Copy Path, Reveal in Sidebar, Revert, Diff with HEAD, Compare With |

## 4. Editor text and gutter

| Element | Keyboard | Mouse today | Missing |
|---|---|---|---|
| Text | Cursor and selection keys | Click / double / triple / shift-click / drag (`Reduce.lean:466-482`, `:504`), Ctrl-click = definition (`RunNav.lean:296`), right-click menu (`ContextMenu.lean:64`) | No auto-scroll while drag-selecting past the edge (selection clamps, `Reduce.lean:504-506`); no middle-click paste |
| Vertical scroll | PgUp/PgDn | Wheel, 3 lines (`Reduce.lean:508-517`) | No scrollbar (see section 10) |
| Horizontal scroll | Cursor movement only | None: `MouseKind` has no horizontal wheel (`IdeilGui/Mouse.lean:22-25`) and Shift+wheel isn't handled | Horizontal wheel or Shift+wheel |
| Gutter line numbers | — | Click puts the cursor at column 0 of that line (`Reduce.lean:523`) | Line select / drag over lines |
| Declaration marks `✓ ✓✓ ? ! ✗ ⟳` (`View.lean:240-243`) | — | Plain gutter click | Click to show status, jump to the diagnostic, open Problems |
| Diagnostic markers E/W/I (`View.lean:249-252`) | F8 / Shift-F8 | Plain gutter click | Click to show the message or Quick Fix |
| Lightbulb `✦` / `*` (`View.lean:253-254`) | Alt-Enter / Ctrl-. | Plain gutter click | Click to run Quick Fix (and its list is a quick pick) |
| Git bars (`View.lean:259-260`) | — | Plain gutter click | Click to show the hunk diff, revert the hunk, Diff with HEAD |
| Progress bar `▎` | — | — | Informational only |
| Error lens | Palette only | — | No toggle anywhere by mouse |
| Diff tab | Esc closes; F8 / Shift-F8 step through changes | Tab ×, tab menu Close, Go ▸ Next/Previous Problem | — |
| Zoom | Ctrl-= / Ctrl-- / Ctrl-0 | View menu (macOS GUI only) | Ctrl+wheel |

## 5. Breadcrumbs (`RunChrome.lean:111-124`)

| Segment | Mouse today | Missing |
|---|---|---|
| Directory | Opens quick open filtered to that folder | Then keyboard (quick pick) |
| Symbol | Opens the outline quick pick | Then keyboard (quick pick) |
| File | No-op (`:124`) | Reveal in Sidebar / Copy Path |

## 6. Status bar (`View.lean:83-165`, `RunChrome.lean:59-76`, `:133-138`)

| Item | Clickable? |
|---|---|
| `Ln, Col` | Yes, Go to Line (then a quick pick) |
| `⊗ N ⚠ N` | Yes, Problems |
| `⑂ branch` | Yes, but it only runs Git: Refresh (no commit / stash / diff) |
| File name, `*`, `[2/3]`, `[read-only]`, `N changes` | No |
| Engine label (`engine ✓/⟳/✗`) | No; Restart Engine would be the natural action |
| Kernel label, check label | No |
| `N fixes (Alt-Enter)` | No; should run Quick Fix |
| `Spaces: 2`, `UTF-8`, `LF`, `{} lean4` | No |
| `F1 help` (status bar and message line, `View.lean:803-804`) | No; should open the Key Reference |
| Everything, in the TUI | Not clickable unless chrome is on (`statusItems` gate, `:64`) |

The message line (`Region.message`) has no handler at all.

## 7. Infoview (`RunInfoview.lean:109-129`, `RunChrome.lean:139-151`)

| Element | Keyboard | Mouse today | Missing |
|---|---|---|---|
| Body rows | Up/Down/Enter, Left/Right on toggles | Click toggles a section/goal; a message row jumps; a goal span shows its hover; Ctrl-click a const goes to its definition | No text selection or copy |
| Title `⌖` / `‖` | Ctrl-K Ctrl-P (pin); pause has no key | Clickable (GUI chrome only) | TUI: no buttons |
| `[ Restart File ]` row | Enter | Clickable | Only appears in that state |
| Wheel | — | Scrolls (`Reduce.lean:513`) | — |
| Border | Ctrl-Alt-Left/Right | Drag, double-click resets (`RunBounds.lean:120-122`) | — |
| Right-click | — | Pin/Unpin, Toggle Infoview | — |

## 8. Bottom panel (`RunPanel.lean:398-432`, `RunChrome.lean:152-156`)

| Element | Keyboard | Mouse today | Missing |
|---|---|---|---|
| Header tabs | Left/Right | Click switches (`:409-413`) | — |
| `⤢ ×` | — | Maximise / hide (GUI chrome only) | TUI: right-click → Hide Panel only |
| Header drag | — | Resize; double-click resets | — |
| Problems / References / Audit rows | Up/Down/Enter | Single click selects, double click jumps (`:429`); wheel moves the selection | Single-click jump (Search already does it) |
| Search rows | Up/Down/Enter | Single click jumps | No re-run / replace buttons |
| Build tab rows | Enter (`panelEnter`, `Reduce.lean:285`) | Click only focuses (`Reduce.lean:538`). The context menu offers only Hide Panel (row is `none`, `RunMenu.lean:101-105`). Wheel scrolls. | Click a build error to jump |
| Terminal body | Typing | Wheel scrolls the scrollback; click + drag selects (`RunTerminal.lean:117-149`); right-click Copy / Paste / Kill Shell / Hide | Restarting an exited shell is Enter only (`RunTerminal.lean:89`); no "New Shell" item |
| Showing the panel | F10 / F7 / Alt-` | Command bar `▭` (shows Problems) | TUI without the command bar: no way to open the panel by mouse |

## 9. Sidebar

| Element | Keyboard | Mouse today | Missing |
|---|---|---|---|
| Tree rows | Arrows / Enter / type-ahead | Single click selects and activates (a folder toggles, a file opens) (`RunTree.lean:108-127`); wheel scrolls | — |
| Right-click on a tree row | — | Open/Close, Reveal in Sidebar, Copy Path, Refresh (`ContextMenu.lean:78-85`) | New file/folder, rename, delete (no keyboard command for these either) |
| OUTLINE header | — | Folds (`RunChrome.lean:128`) | — |
| OUTLINE rows | — | Jump (`:129-132`) | Wheel over the outline scrolls the tree; outline rows past the visible window can't be reached (its scroll follows the cursor, `Chrome.lean:163`) |
| Border | Ctrl-Shift-Left/Right | Drag, double-click resets | — |

## 10. Find bar (`Find.lean:211-250`, `RunPanel.lean:398-408`)

The bar has no buttons at all, only hint text (`Enter next, Up prev, … Esc closes`, `Alt-Enter all`).

| Action | Mouse today | Missing |
|---|---|---|
| Click a field | Focuses it, caret jumps to the end (`:405-407`) | Click-to-place caret, drag-select |
| Next / Prev / Close / show Replace row | None | Buttons. Edit menu has Next/Previous only (macOS). |
| Replace One / Replace All | None | Buttons. No menu either. |

## 11. Theme editor (`ThemeEditor.lean:383-473`, `ColorPicker.lean:259-334`)

| Action | Keyboard | Mouse today | Missing |
|---|---|---|---|
| Slot fg / bg swatches, flag cells | Enter (fg), `b` (bg), `i` / `u` (flags) (`:396-398`) | Click opens the picker or toggles a flag; double-click opens the fg picker | — |
| Reset fg to default | `d` (`:399-403`) | None | Button |
| `[Save] [Reset] [Light+]` buttons | — | Clickable | No Dark 16 / Custom / Color Theme buttons |
| Picker hue strip, grid, fields, flags | — | Click / drag | — |
| Picker field nudge | Left/Right, Shift for larger steps | None | Nudge controls |
| Picker field focus | Tab | Clicking a field focuses it | — |
| Picker OK | Enter | Implicit: a click outside the picker applies (`:441-443`) | Explicit OK button |
| Picker Cancel / restore | Esc (`ColorPicker.lean:269-270`) | None | Cancel button |
| Hex entry | Typing | — | Text entry, so allowed |
| Wheel | — | Falls through to the editor scroll (`:473` returns `none`) | List scroll |
| Close tab | Esc | Tab × | — |

## 12. Scrollbars

**There is no scrollbar in either shell.** Nothing in `Ideil/` or `IdeilGui/` mentions a scrollbar or thumb. Scrolling is wheel-only, 3 lines (`Reduce.lean:485`, `:508-518`), and only for the editor, sidebar, infoview, panel and terminal. The quick pick, Key Reference, hover box, completion popup, tab strip and theme-editor list cannot be scrolled with the wheel.

## Commands with no macOS-menu or context-menu entry

Each command below is followed by any other mouse path it has today.

- **Missing outright:**
  - `redraw`, `replaceOne`, `replaceAll`, `completion`, `toggleAbbrev`
  - `revealInSidebar`: the tree's "Reveal in Sidebar" only acts on the clicked row, not the active file
  - `colorTheme`, `resetThemeDark`, `themeDark16`, `themeCustom`
  - `toggleTerminal`: only reachable as a panel header tab once the panel is open
  - `toggleErrorLens`, `gitCommit`, `gitStash`, `compareWith`, `comparatorAudit`, `revertFile`
- **Editing and cursor commands** (arguably covered by the "editing" exemption): `duplicateLine`, `moveLineUp`, `moveLineDown`, `wordLeft`, `wordRight`, `deleteWordLeft`, `deleteWordRight`
- **Conditional or indirect paths only:**
  - `restartEngine`: only the infoview's `[ Restart File ]` row, when shown
  - `gitRefresh`: only the status `⑂ branch` (chrome on)
  - `saveTheme`, `resetTheme`, `themeLight`: only the theme editor's buttons
  - `copyPath`: the tree menu covers tree rows; the active-file command has no entry (missing from the tab menu)
  - `closeOtherTabs`: covered by the tab menu's "Close Others" action
- **Mouse equivalents already exist:**
  - `focusNext` / `focusPrev`: click a pane
  - `sidebarNarrower` / `sidebarWider` / `infoviewWider` / `infoviewNarrower`: drag a border
  - `contextMenu`: right-click
- **TUI only:** everything that appears only in the macOS menus has no mouse path in the terminal. That is the whole File / Edit / View / Go set except what the context menus or command bar cover: Save, Save All, New File, Undo/Redo, Find, Build, Problems, Palette, Help, Go to Line/Symbol, Next/Previous Problem and Tab, Diff with HEAD, Theme Editor, Restore Recovery, Quit.

## How the yes/no confirmations are drawn

`Overlay.prompt` is drawn by `drawPrompt` (`View.lean:628-647`): a centred `+--+` box with the title in the top border, a `> input` row, and a list of items. Keys go through `promptKey` (`Reduce.lean:333-358`), and the mouse is ignored (`Reduce.lean:558`). But nothing ever constructs it: the only `.prompt` creation is inside `promptKey`. It is dead code.

The real confirmations are elsewhere:
- **Dirty close and quit:** `Mode.confirmClose` / `Mode.confirmQuit`. They are just the message line in the `th.confirm` style (`View.lean:790-792`), with text from `closePrompt` / `quitPromptFor` (`Reduce.lean:28-35`, `:153`).
- **Replace-all confirmation:** a quick-pick `.input` (`RunSearch.lean:157`).
- **Overwrite after a disk change:** a message-line hint (`App.lean:333`).

Making them clickable is feasible:
- **Message-line prompts:** the message line is a real layout region (`Layout.hit` → `.message`) with no handler. Rendering `[Discard] [Save All] [Cancel]` segments and hit-testing them would mirror `RunChrome.statusHit` (`findSub` on the drawn text). The hook has to sit before `Reduce.lean:556`, the way the confirmClose × check at `Reduce.lean:548-554` already does, because every other mouse handler requires `mode == .normal`.
- **Quick-pick inputs:** they need a mouse handler in place of `Reduce.lean:558` (rows, OK/Cancel buttons, click-outside-to-cancel). `anchoredRect` / `rect` (`QuickPick.lean:245`) already provide the geometry.
- **`Overlay.prompt`:** either delete it, or revive it as the shared dialog box, with buttons drawn in `drawPrompt`.