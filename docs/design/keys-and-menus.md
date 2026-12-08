# Commands, keys and menus

Every action a user can take in IDEiL is a *command*: a constructor of one closed inductive type. Keys,
the command palette, the macOS menu bar, the terminal's `≡` menu, context menus, buttons and the key
reference all name commands, and the documentation of keys is generated from the same table that
dispatches them. This note covers the command list and how a command runs, the key map, the quick pick,
the macOS menu bar with its command queue, context menus and the shared menu tree, the terminal's
command bar, and the decoding of Backspace and Esc in the terminal.

Where it lives: `Ideil/UI/Commands.lean` (the list and titles), `Ideil/UI/Run.lean` (dispatch),
`Ideil/UI/KeyMap.lean` (the key map), `Ideil/UI/Update.lean` (key dispatch, `macTextKey`,
`State.menuCommand`), `Ideil/UI/QuickPick.lean`, `Ideil/UI/MenuTree.lean`, `Ideil/UI/ContextMenu.lean`,
`Ideil/UI/RunMenu.lean`, `IdeilGui/Menu.lean` and `c/ideil_gui_menu.m` (the macOS bar),
`Ideil/UI/RunBounds.lean` (`barPrefs`), `Ideil/Term/Input.lean` (the terminal's decoder),
`IdeilGui/Keys.lean` (the GUI's key words), `Ideil/Edit/Abbrev.lean` (Unicode abbreviations). The
manual's generated Key Reference and Command Reference (`manual/Manual/Guide/KeyReference.lean`,
`manual/Manual/Guide/CommandReference.lean`, written by `scripts/docs-reference.sh`) list every binding
and every menu entry.

## The problem

1. One set of commands for two front ends (a terminal UI and a macOS GUI), with keys that differ where
   the platforms differ, and with every displayed key being the key that actually runs.
2. Keys that a Mac user of VS Code already knows.
3. Every command reachable by mouse, in both front ends, without keeping two menu tables.
4. A native macOS menu bar whose key equivalents never change what the editor does with a key (a paste
   into the find field must stay a paste).
5. Terminal input that is decoded the same way on every terminal: Backspace as `0x7f` or `0x08`, Alt as
   `ESC` followed by a key, and a lone Esc.

## The design

### Commands and their dispatch

`Command` (`Ideil/UI/Commands.lean`) is the closed list of editor commands, with `Command.all` and
`Command.title` (the palette title, such as "Blueprint: Build"). The file has no dependencies, so
`State` can mention commands. `Command.run c s` (`Ideil/UI/Run.lean`) asks each handler of
`Command.handlers` in turn and the first that returns `some` wins; a command nobody implements says "Not
available yet: <title>". A command family lives in its own `Ideil/UI/Run<Area>.lean` with
`handle : Command → State → Option (State × Array Cmd)` matching only its own constructors, and is added
to `handlers` with one line. Handlers earlier in the list take precedence, which is how a family overrides
a core behaviour. `Command.guiOnly` marks commands only the GUI has (zoom, the web window); `noMru` keeps
panel-button commands out of the palette's recently-used list.

### The key map

`KeyMap.table` holds single keys, `KeyMap.chords` the second key after the `Ctrl-K` prefix
(`chordPrefix`). A `Binding` is:

- `key`, `mods`: the key and its modifiers; for a `.ctrl c` key only Shift and Alt are compared (the
  terminal sends a bare control byte, the GUI sets `mods.ctrl` too); every other key compares all three;
- `cmd`, `label` (the display name: `Ctrl-S`, `F8`, `Alt-Up`), `scope` (`any`, `editor`, `sidebar`:
  editing commands bind only in the editor, `F2` renames a symbol in the editor and a file in the
  sidebar);
- `gui`: only the GUI can produce the key (the terminal has no distinct byte sequence for it);
- `mac`: `some true`, only in the macOS GUI; `some false`, everywhere but the macOS GUI (the terminal and
  another platform's GUI keep it); `none`, everywhere;
- `control`: in the macOS GUI, the Control key itself. The GUI decodes Cmd as `ctrl` plus `Mods.cmd`, so a
  `.ctrl` row matches Cmd; a `control` row keeps its `Ctrl-` label there and matches only without Cmd. A
  Control row comes before the Cmd row of the same letter, because a `.ctrl` row without `control` matches
  both.

`KeyMap.lookup` and `lookupChord` take the focus, the event and whether the shell is the macOS GUI
(`KeyMap.macGui`); the reducer, the GUI shell's zoom keys and the terminal panel's pass-through pass it.
Display: `keysFor` (every label, GUI-only ones marked "(GUI)"), `tuiKeysFor` (the terminal's), `guiKeysFor`
(the GUI's: on macOS through `appLabel`, which writes `Ctrl-` as `Cmd-` except for a `control` binding and
the keys macOS keeps for itself, `macOwned`: `Ctrl-H`, `Ctrl-Space`, `Ctrl-Tab`, ``Ctrl-` ``, and which
leaves out the rows the macOS app does not have), `shellKeysFor`. `KeyMap.helpLines` is the key reference
(Help: Key Reference), generated from the table. So the menus' key equivalents, the palette's hints, the
key reference and the manual's references are all read from one table.

**The keys the macOS app advertises are the keys that run there.** Every row the app shows is a row the
app matches: rows that the macOS text keys or Option's composed characters would take are `mac := some
false`, and the macOS-only equivalents are separate `mac := some true` rows. `Update.macTextKey`, ahead of
the key map in the macOS GUI only, keeps just the text keys that are not commands: Cmd-Left/Right (line
start, first non-blank toggling with column 0, and line end), Cmd-Up/Down (file top and bottom), with Shift
extending the selection, Cmd-Backspace/Delete (delete to line start or end), Control-1..9 (switch to tab
n, from any pane; Option-digit types its character), and Cmd-3..9, which do nothing (there is no third
editor group). The find field has its own text keys (`Find.macFieldKey`).

**The macOS app's keys follow VS Code for Mac's defaults.** The terminal keeps its terminal keys: every
difference is a `mac := some true` or `mac := some false` row, so `tuiKeysFor` is the same for every
command. The rules applied:

1. A key that VS Code for Mac binds to another command is off in the app. If IDEiL has VS Code's command
   the key goes to it (Cmd-O opens a file, Cmd-G finds the next match, Cmd-] indents); otherwise the key
   does nothing (Cmd-L, Cmd-E, Cmd-D, Cmd-T as outline, Cmd-0, F4, F5, F7, F9, F10, Cmd-K Cmd-P, …).
2. A command for which VS Code has a default key gets that key (Save All Cmd-Option-S, New File Cmd-N,
   Close Other Tabs Cmd-Option-T, Open Recent Control-R, New Terminal ``Control-Shift-` ``, Change Language
   Mode Cmd-K M, Color Theme Cmd-K Cmd-T, the key reference Cmd-K Cmd-S, Copy Path Cmd-K P, Close Folder
   Cmd-K F, next and previous editor Cmd-Option-Right/Left, Go to Line Control-G, Go Back and Forward
   Control-minus and Control-Shift-minus, word moves Option-Left/Right, Move Line Option-Up/Down).
3. Small editing commands VS Code binds: Copy Line Up (Option-Shift-Up), Duplicate Line as VS Code's Copy
   Line Down (Option-Shift-Down), Indent Line (Cmd-]), Outdent Line (Cmd-[).
4. A Lean-specific command whose key collided moves to the Lean 4 extension's or VS Code's analogue
   (Toggle Infoview Cmd-Shift-Enter, Build Project Cmd-Shift-B, Problems Cmd-Shift-M, Show Hover Cmd-K
   Cmd-I), or to no key (Open Documentation, Pin/Unpin Infoview, Infoview Wider/Narrower, Sidebar: Refresh:
   the menus, the palette and the buttons have them).

Departures from VS Code for Mac, as design:

- ``Option-` `` toggles the terminal besides ``Control-` ``: VS Code leaves it unbound, so it collides with
  nothing.
- Cmd-R restarts the Lean engine: VS Code has no editor default on it.
- Option-Enter is Quick Fix besides Cmd-.: VS Code binds it only inside views IDEiL does not have, and the
  terminal UI names Alt-Enter for Quick Fix.
- The Explorer renames with F2 and opens with Enter in both front ends (one tree code), where VS Code for
  Mac renames with Enter.
- Cmd-K 1, Cmd-K 2, Cmd-K J and Cmd-K V stay (IDEiL's own; no VS Code default on them).
- Reset Zoom has no key: VS Code's is Cmd-Numpad0, and IDEiL does not tell the keypad's 0 from the main
  row's; Cmd-0 is VS Code's Focus Side Bar.
- Cmd-Shift-[ and Cmd-Shift-] are not bound: the key event for a shifted bracket depends on the layout;
  Cmd-Option-Left/Right do not.
- Cmd-, does nothing: IDEiL has no settings editor.
- Copy Line Up/Down and Indent/Outdent are in no menu (VS Code has them in its Selection menu, which IDEiL
  does not have).

`Cmd-[` needs one decoder line (`IdeilGui.Keys.ofKeyCode`: the left bracket with Cmd is `.char '['`, since
`.ctrl '['` would be Esc). The GUI's packed key words are decoded by `IdeilGui.Keys.decodeEvents`
(`proofs/IdeilProofs/Gui/Keys.lean`).

**The terminal UI's keys** are terminal keys: F1 opens the palette (GUI also Ctrl-Shift-P); Ctrl-P quick
open; Ctrl-G go to line; Ctrl-T the outline; F7 builds; F9 toggles the infoview; F8 / Shift-F8 next and
previous problem; F12 go to definition; Alt-Left/Right and Ctrl-O back and forward; Esc b / Esc f and
Alt-Backspace / Alt-D word motion and deletion; Alt-Up/Down and Ctrl-Shift-Up/Down move lines; Ctrl-K
chords; Shift-F10 the context menu. The help box is not a key of its own: it is the palette's "Help: Key
Reference".

### The quick pick

One widget (`QuickPickState`, `Overlay.quickPick`) serves the command palette, quick open with its `>`
(commands), `@` (symbols), `#` (workspace symbols) and `:` (line) prefixes, the outline, go to line, the
Open Folder / Open File path prompt and one-line input prompts (rename, Find in Files, the commit
message). The mode is computed from the query when the box was opened as quick open, so Backspace over the
prefix returns to files. Line mode previews the cursor as the user types and Esc restores the origin. The
box is centred, `min 70 (cols - 4)` wide, with a title row, the input row and up to 12 item rows; with the
command bar shown it hangs under the bar's centre box, the input on the bar's row. `geometry` gives the rows
that both the drawing and the mouse use. An empty query lists commands in recently-used order, then
`Command.all`'s.

### macOS app identity and the native menu bar

After the window opens, the app sets the regular activation policy and activates itself
(`ideil_gui_cocoa_activate`; a background test instance never activates), and builds the menu bar once
from `IdeilGui.Menu.encode`: one line per entry, `menu\ttitle\tkeyspec\tid`, where `id` is the entry's
index in `Menu.flat` or a native selector ending in `:`, and `keyspec` is one modifier character (`'0'`
plus 1 Cmd, 2 Shift, 4 Option, 8 Control) followed by the key equivalent's characters. The bar, left to
right:

- the native **IDEiL** menu (About IDEiL, Hide IDEiL Cmd-H, Hide Others, Show All, Quit IDEiL Cmd-Q;
  Quit is `Command.quit`, IDEiL's own quit, not `terminate:`);
- the command menus of the shared tree (below): File, Edit, View, Go, Lean, Git, Blueprint, Terminal;
- the native **Window** menu (Minimize Cmd-M, Zoom, Bring All to Front);
- **Help** (Documentation, Library, Key Reference, Verify This Build, About IDEiL as AppKit's About panel),
  set as AppKit's Help menu, which adds its search field.

The C side (`c/ideil_gui_menu.m`) knows nothing of what the menus contain. An item fires inside the main
thread's event poll; its id goes into a 64-slot ring under a mutex, which `ideil_gui_menu_poll` drains from
the Lean thread each frame (`Backend.pollMenu`). `Menu.eventOf` turns an id into an event:

- **Chosen with the mouse**: `AppMsg.command c` → `State.menuCommand`, which sets the mode to normal,
  closes any palette, quick pick, prompt, popup and pending chord, runs the command, and does the same
  clean-up a key event does.
- **Fired from its key equivalent** (bit 16, `Menu.keyFlag`, set when AppKit fires the item inside the bar's
  key-equivalent dispatch, `performKeyEquivalent:` of the bar, a subclass of `NSMenu`):
  the key itself, as the native view would have delivered it. The command menus' delegate claims no key equivalent
  (`menuHasKeyEquivalent:` answers NO), but AppKit still fires an item on its equivalent before the view
  sees the key; turning it back into the key means the editor sees exactly what it would without the menu,
  so Cmd-V in the find bar pastes into the query, a pending Cmd-K chord sees its second key, the quit and
  close prompts see the repeated key, and the terminal panel passes the key on.

An item chosen with the mouse, VoiceOver or the Help menu's search is its command even while AppKit's current
event is still a key press (a key held, no release yet): the flag comes from the dispatch, never from the current
event. `tests/gui/menu_pick_after_key.txt` (app flow `menupick`) presses Command-K without a release and then
chooses View ▸ Toggle Sidebar as VoiceOver does: the sidebar closes. Alternative not taken: the current event's
type (a key-down), which an old key press keeps after its dispatch, so such a choice became the key (after
Command-K the chord ended as not bound) or was ignored while a panel was key; and matching the current event's
characters and modifiers to the item's key equivalent, which depends on the layout and on Shift's characters.

The IDEiL and Window menus keep their native key equivalents (Cmd-H, Cmd-Option-H, Cmd-M). With a panel
window (About) or a detached web window key, items fired from keys are ignored except that Cmd-W closes that
window (and Cmd-Q quits from a web window); a focused page gets its edit keys first. Chords, `Esc b` and the
keys macOS owns get no key equivalent (`Menu.keySpec`). Items are always enabled; an unavailable command
answers on the message line as from the palette.

How the app starts and receives documents is in `mac-bundle.md`.

### Menus everywhere: one tree

`MenuTree.menus` is the one table of command menus, shared by the macOS bar and the terminal's `≡` button.
An entry is a titled command or a separator; `tuiOnly` entries (Quit, Redraw Screen) are left out of the
macOS bar, GUI-only commands are left out of the terminal's menu, and the terminal's menu drops separators.
A command appears once in the bar. The terminal's `≡` (on the command bar) opens the tree as a two-level
context menu (`RunMenu.openMenuBar`): the top level lists the menu names, a row opens its submenu beside it
(`ContextMenu.parent?` keeps the parent level drawn). Keys: Up/Down, Enter or Right opens a submenu, Right on
a plain row goes to the next menu, Left back to the parent, Esc closes everything; Left/Right on the top
level are swallowed. A press on `≡` while its menu is open closes it. A menu taller than its box scrolls,
spending its first and last rows on `▲` / `▼`.

The coverage test (`LeanTests/MenusMouse.lean`) reads `MenuTree.commands` and the context menus: every
command is in a menu or a context menu, or on an exemption list with a one-word reason (cursor and editing
keys, focus keys, drag operations, the right button itself, hidden prompt accepts, panel and header
buttons). It also fails when an exempt command gains a menu entry, so the list stays honest.

### Context menus

A right press (or Shift-F10, `Command.contextMenu`, at the cursor's cell, the tree's selected row, the
panel's selected row or the infoview's title, by focus) opens `Overlay.contextMenu` with items for the
region under the cell (`Layout.hit`): the text and gutter (`ContextMenu.forText`: Cut and Copy with a
selection, Paste in a writable file, Go to Definition, Show Hover, Find All References and Open
Documentation over an identifier, Rename Symbol over one in a writable file, Toggle Line Comment, Select
All, Quick Fix when one is offered), a file tree row or the space below it, a tab or a web tab, a panel row,
the terminal, the infoview, the command bar, the palette's rows, the status bar's items (the file, the
branch, the kernel check, the panel menu), a git hunk in the gutter, a breadcrumb.

- In the text, a press inside the selection keeps it and the cursor; elsewhere the cursor moves there first.
  An identifier counts only outside comments, strings and character literals (`Buffer.wordAt` plus the
  lexer's state at its first character).
- The box is placed below the clicked row when it fits, else above, and moved left to stay on screen; it is
  drawn in the completion popup's style.
- Keys: Up/Down/Home/End, Enter runs the row, Esc closes; any other key closes the menu and is dispatched
  as usual (so a typed letter is typed).
- Mouse: a left press on a row runs it; GUI motion over the box moves the selection; a press outside closes
  the menu and then acts as usual (a right press elsewhere opens a new menu there); everything else is
  swallowed.
- `.command c` items run through the normal handler chain after the menu closed. The functions that run a
  `MenuAction` take `Command.run` as an argument, since `Run.lean` imports `RunMenu`.
- Close Others keeps tabs with unsaved changes open and says how many were kept; no data is lost without a
  prompt.

### The command bar in the terminal

The command bar (row 0: back, forward, `≡`, the centre box with the file and workspace, the layout
toggles) carries the whole menu tree by mouse, so it is the terminal's menu bar. `RunBounds.barPrefs`:
`IDEIL_COMMAND_BAR=on|off` wins; otherwise the bar is on in the GUI, and in the terminal at 100 columns or
more (and 8 rows or more, `Layout.barShown`), whatever `IDEIL_CHROME` says. 100 columns is where the bar's
three parts fit beside a 60-column centre box. Below that the terminal keeps the plain layout, and the
status bar's right-press panel menu is the mouse path to the panel. The pty harness keeps the bar off unless a
scenario sets `IDEIL_CHROME=on` (`tests/pty/harness_py.py`) so that scenarios pinning row numbers stay valid; a scenario that unsets
`IDEIL_COMMAND_BAR` sees the real default.

### Backspace, Esc and Alt in the terminal

The terminal decoder (`Ideil/Term/Input.lean`) is a pure function from input bytes to events; the IO side
feeds it chunks, and an incomplete trailing sequence is kept and flushed when a read times out with no new
bytes (`Decoder.timeout`).

- **`0x08` is Backspace**, like `0x7f`: many terminals send `^H` for Backspace or Ctrl-Backspace, so binding
  it to anything else would turn a deletion into another action. Ctrl-H is therefore not a key in the
  terminal. In GUIs other than the macOS app, Ctrl-H is Replace (VS Code's key); in the macOS app Control-H
  is left to macOS and Replace is Cmd-Option-F.
- **Alt** is `ESC` followed by the key: `ESC <char>`, `ESC DEL` (Alt-Backspace), `ESC CR` (Alt-Enter), and
  xterm's `CSI 1;<m>X` modifier parameters. Other control bytes: `0x00` is Ctrl-Space, `0x1d` Ctrl-],
  `0x1f` Ctrl-/.
- **A lone Esc** is a bare `ESC` that no byte followed before the read timed out. String control sequences
  (OSC, DCS, APC, PM, SOS) are never keys: they are swallowed whole up to their terminator (the decoder's
  docstring states the rules, `terminal.md` the terminal's side).
- **Esc in the editor** closes the topmost thing: the quick pick or a popup, a pending chord, then a pending
  Unicode abbreviation, the selection, the panel, the message. For a pending abbreviation (`\` followed by
  letters), Esc gives `Outcome.cancel .unknown`: the pending state is dropped, the typed text stays, and the
  key is consumed, since `.unknown` is the no-op key (`Ideil/Edit/Abbrev.lean`).
- **A space always finalises** a pending abbreviation: the space cancels or completes it and is typed, as the
  Lean 4 extension in VS Code does on whitespace. The one table key that contains a space (`"+ "`) is
  therefore unreachable by typing a space.

## Alternatives considered

- **The key map in each shell, or keys and menus in separate tables**: the documentation would drift from
  what dispatches. The single table with per-shell rows (`mac`, `control`) keeps every displayed key true.
- **Command menus that consume their key equivalents**: a key equivalent would become a menu command, which
  closes overlays first; Cmd-V in the find bar or the palette would close it instead of pasting.
- **The terminal UI's keys in the macOS app (Cmd-O for Go Back, Cmd-D for Duplicate Line, F-keys)**: the app's
  goal is VS Code's look and feel, and a Mac user's VS Code habits would do something else.
- **Hand-written macOS menus beside a terminal menu table**: one tree, wrapped by the two native menus, makes
  a command added to the bar appear in the terminal's menu by construction.
- **Close Others asking per dirty tab**: keeping dirty tabs open loses nothing and asks nothing.
- **The command bar off by default in the terminal**: the terminal would have no mouse path to the menus,
  the palette, quick open and the pane toggles.
- **`0x08` as Ctrl-H for help**: it fires on terminals that send `^H` for Backspace.
- **A fourth abbreviation outcome for Esc**: `cancel .unknown` expresses it with the existing no-op key.

## What is tested and what is proved

Tested:

- the key map, lookups per shell and the macOS rows: `LeanTests/MacAppKeys.lean`,
  `LeanTests/WebToolbarKeyRegressions.lean`, `LeanTests/MacKeysRegressions.lean`,
  `LeanTests/KeyChordRegressions.lean`, `LeanTests/KeySequenceRegressions.lean`, `LeanTests/Unit.lean`;
- the macOS menu bar (entries, key specs, `encode`, the polled ids, key equivalents fired as keys):
  `LeanTests/MacMenuBar.lean`, `scripts/mac-menu-check.sh` (real menu clicks on the app), the app flow
  `menupick` (a choice while a key press is current is the command);
- the menu tree, coverage, the `≡` menu and the panel menu: `LeanTests/MenusMouse.lean`,
  `LeanTests/MenuTerminalRegressions.lean`, `LeanTests/PlaceholderMenuRegressions.lean`,
  `tests/gui/menus_mouse.txt`, `tests/scenarios/94_tui_menus.txt`, `tests/scenarios/149_panel_header_menu.txt`;
- context menus: `LeanTests/Unit.lean`, `tests/scenarios/51_context_menu.txt`;
- the quick pick: `LeanTests/QuickPickMouse.lean`, `LeanTests/CommandMru.lean`;
- the command bar default: `LeanTests/BoundsCommandBar.lean`, `LeanTests/MenusMouse.lean`;
- Backspace as `0x08`: `tests/scenarios/22_ctrl_h_backspace.txt`; abbreviations and Esc:
  `tests/scenarios/27_abbrev_alpha.txt`, `tests/scenarios/28_abbrev_eager_space_tab.txt`, `LeanTests/Unit.lean`.

Proved: `proofs/IdeilProofs/Gui/Keys.lean` `decode_keyWord` (a packed key decodes to its key and modifiers)
and `decode_charWord` (a packed character decodes to typed text, without Alt, and to nothing while Ctrl or
Cmd is held), over a model of the C packer; that the C code computes what the model states is read off the
source, not proved.

## Known limits

- Menu items are never disabled; an unavailable command answers on the message line.
- The terminal cannot produce the GUI-only keys; its palette, key reference and menus show terminal keys
  only.
- A key that depends on the keyboard layout (a shifted bracket) is not bound in the app.
- The terminal's lone Esc is decided by a read timeout, so an Esc followed at once by a letter is read as
  Alt and that letter.
