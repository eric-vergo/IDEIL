# WP3-U2: right-click context menus

Design: `docs/plan3/ui.md` section "U2". This file records what was built and where it departs from
the design.

## What exists

- `Ideil/UI/ContextMenu.lean` (data; imports only `Commands`, `Layout`, `KeyMap`, so `State` can
  hold a menu): `MenuAction (command | openPath | revealPath | copyPath | closeTab | closeOthers |
  saveTab | panelJump | panelClear)`, `MenuItem {title keys action}`, `ContextMenu {items sel rect
  «from»}` and the builders:
  - `forText hasSel identUnder isGui writable`: Cut (selection and writable), Copy (selection),
    Paste (writable), Go to Definition / Show Hover / Find All References (identifier), Rename
    Symbol (identifier and writable), Toggle Line Comment (writable), Select All.
  - `forTree p isDir`: Open (a folder row says "Open / Close Folder"), Reveal in Sidebar, Copy Path,
    Refresh; `forTreeEmpty` (below the last row): Refresh.
  - `forTab i active`: Close, Close Others, Save (the Ctrl-W / Ctrl-S key shown only on the active
    tab, the one those keys act on).
  - `forPanel (i : Option Nat)`: Jump (a list row), Hide Panel.
  - `forInfoview`: Pin / Unpin, Toggle Infoview.
  - `keys` is `(KeyMap.shellKeysFor isGui c)[0]?` (`keyOf`): the GUI's list already applies
    `KeyMap.macLabel` on macOS (`Cmd-C`, but `Ctrl-Space` stays), the TUI's shows terminal keys.
- `Overlay.contextMenu (m : ContextMenu)` in `State.lean`.
- `Ideil/UI/RunMenu.lean`:
  - `openContextMenu s col row`: region by `Layout.hit`. Text / gutter: the clicked buffer cell
    (`bufPosAt`) inside `selection?` keeps the selection and the cursor; otherwise `pressText`
    (a one-click press: cursor there, selection dropped, the drag it starts is cleared). The
    identifier test (`identAt`) is `Buffer.wordAt` at the click: identifier characters, not
    starting with a digit, and not in a comment/docstring/string/char literal
    (`inCommentOrString` at the word's first character). Tree row: `scroll + row offset` into
    `FileTree.rows` (the row is selected and the sidebar focused). Tab: `State.tabAt`. Panel row:
    `panel.listPos` scroll + offset (row selected, panel focused). Infoview: its menu. Status bar,
    message line, find bar, borders: nothing opens (the press does what it did before: nothing for
    the right button).
  - `showMenu`: the box is `Hover.place ⟨0, 0, cols, rows⟩ col row (width items) items.size`
    (below the clicked row when it fits, else above; moved left to stay on the screen); rows that
    do not fit are dropped. Opening closes the hover/completion popups, the mouse-rest hover and
    a pending chord.
  - `openContextMenuAtCursor` (`Command.contextMenu`, Shift-F10 / palette "Show Context Menu"):
    the editor's cursor cell, the tree's selected row, the panel's selected row (else its
    header), the infoview's title row, according to the focus.
  - `menuKey`: Up/Down (clamped), Home/PgUp, End/PgDn, Enter runs the selected row, Esc closes;
    any other key (and anything with Ctrl/Alt) returns `none`, and `dispatchKey` closes the menu
    and runs `commandKey` on it (so `x` types, Shift-F10 reopens at the cursor, Ctrl-Q quits).
  - `menuMouse`: a left press on a row runs it; another button's press on a row selects it;
    motion over a row (GUI `.drag`/`.none`) selects it; a press outside the box returns `none`
    (the caller closes the menu and handles the press as usual, so a right press elsewhere opens
    a new menu there); every other event (the opening press's release, wheel, motion outside) is
    swallowed.
  - `runMenuAction run s a` takes `Command.run` as an argument: `Run.lean` imports `RunMenu` for
    `RunMenu.handle`, so `RunMenu` cannot import `Run` (the same cycle U11 met). `.command c` runs
    `c` after the menu closed, i.e. through the normal handler chain.
  - New commands (appended after `restoreRecovery`): `contextMenu`, `closeOtherTabs` ("Close
    Other Tabs"), `copyPath` ("File: Copy Path": the active document's absolute path).
    `RunMenu.handle` sits before `RunCore.handle` in `Command.handlers`.
- `Update.lean` hooks: `dispatchKey` has the `.contextMenu` arm (after `.prompt`); in
  `updateCore .mouse`, `menuMouse` goes first, then (a press) the menu closes, `navMouseClose`
  runs, and a right press without Ctrl in normal mode with no overlay opens the menu (after
  `findBlur`), before `navMouse` / `p4Mouse` / `treeMouse` / `RunInfoview.press`. `.resize`
  closes the menu (its rectangle was placed for the old size). `menuCommand` (U3's menu bar)
  already clears any overlay, so a menu-bar command closes the context menu too.
- `Reduce.mouseEvent` gets a `.contextMenu` arm (exhaustive match; never reached because
  `Update` handles the menu first).
- Drawing (`View.lean`): `contextMenuRect` (the rect clipped to the screen), `drawContextMenu`
  (completion-row style: `th.popup` fill, the selected row `th.popupSel`, title from the left +1,
  keys right-aligned and dim except on the selected row), drawn over the panes and the nav popups;
  the terminal cursor is hidden when it falls inside the box. GUI decorations while the menu is
  open: the usual pane lines with the parts under the box cut out (`clipDecos`: lines are split,
  boxes that overlap it are dropped), then `Deco.box` around the menu with `th.borderLine` and
  `Theme.radiusPx` (all four corners rounded). Other overlays still suppress all decorations, as
  before.
- GUI pointer (`IdeilGui/Loop.lean` `shapeAt`): `pointingHand` over an open menu.
- Key map: `Shift-F10` → `contextMenu` (both shells). The decoder already parsed `CSI 21;2~` as
  Shift-F10 (`csiEvent`: `21 => .fn 10` with the modifier parameter), so `Ideil/Term/Input.lean`
  (T1's file) is **not** touched.
- Harness: `click <col> <row> [left|right]` step in `tests/pty/harness_py.py` (1-based cells →
  `CSI < b ; col ; row M` then `... m`, b = 0 left / 2 right), documented in
  `tests/scenarios/README.md`; `KEYS["<S-F10>"] = "\x1b[21;2~"` (a separate line after the
  `KEYS.update` blocks so T1's key additions merge cleanly) and `S-F10` in `tests/harness/keys.mjs`.

## Deviations

- **Builder file name**: `Ideil/UI/ContextMenu.lean` (the design said `Menu.lean`; U3 took that
  name for `IdeilGui/Menu.lean`). Brief's instruction.
- **Hook position**: the right-press hook runs after `navMouseClose` (the design: before it), so
  opening a menu also closes the hover and completion popups (`showMenu` clears them as well); the
  menu's own mouse handling comes before everything.
- **Builder signatures**: `forTree` / `forTab` / `forInfoview` take a trailing `isGui` (default
  `false`) for the key labels; `forPanel` takes `Option Nat` (no row: Hide Panel only); a
  `forTreeEmpty` builder for the space under the last tree row.
- **Cut / Copy need a selection** (the design listed them unconditionally): without a selection
  they would only say "Nothing selected". Toggle Line Comment and Rename need a writable file
  (they fail on a read-only tab).
- **Close Others / Close Other Tabs keep dirty tabs** open and say "N tab(s) with unsaved changes
  kept open", instead of asking per tab (Ctrl-W still asks for one tab). No data is lost without a
  prompt.
- **Build tab**: a right press on the Build tab's body offers only Hide Panel (it has no list
  rows; `panelJump` on it is a no-op).
- **Reveal in Sidebar** on a tree row expands the tree to it and selects it (it is already shown,
  so this mainly focuses the sidebar on that row).
- The native menu bar (U3) does not list Close Other Tabs / Copy Path (they are in the palette);
  adding them is a one-line change to `IdeilGui/Menu.lean` if wanted.

## Tests

- `LeanTests/Unit.lean` `ContextMenuTests` (30 checks): items per context (selection / identifier
  / writable combinations, read-only, tree, tab, panel, infoview), key labels, Shift-F10 binding
  (and F10 still Problems), right press on an identifier moves the cursor and offers the
  navigation commands, none in a comment, Esc closes, another key closes and still types, Down,
  right press inside the selection keeps anchor and cursor, Enter on Copy copies, outside clears
  the selection, left press on a row runs it, press outside closes and places the cursor, motion
  selects, the opening release keeps the menu, Shift-F10 at the cursor, read-only menu, tab menu,
  Close Others leaves one tab (and `docSwitched`), Close Other Tabs keeps a dirty tab, Copy Path
  sets the clipboard state and `Cmd.setClipboard`, the menu row is drawn, `Command.all`.
- `LeanTests/GuiFeatures.lean` section 14 (stub backend): right press opens the menu, `deco box …
  r6 all` around it, `cursor-shape pointing-hand` over it, motion moves `sel`, Esc closes it and the
  box is not sent again.
- `tests/scenarios/51_context_menu.txt` (TUI, 100x30, two tabs): right-click on `double` → menu
  with Go to Definition F12 (cursor moved); Esc; right-click on an empty line → no identifier
  items; select `double`, right-click inside → Cut/Copy, cursor unchanged; Enter on Copy, then
  Ctrl-V pastes it; Shift-F10 → menu below the cursor; `x` closes it and types; right-click the
  second tab → Close Others → one tab; Ctrl-B, right-click the tree row → Open / Reveal / Copy Path.
- Real app (`.lake/build/bin/ideil-gui`, `scripts/mac-drive.sh rightclick` + `shot`): see
  `docs/status/WP3-U2.md`.
