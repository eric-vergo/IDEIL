/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.UI.App

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "The Reducer and Commands" =>
%%%
tag := "arch-ui-reducer"
htmlSplit := .never
%%%

{name}`Ideil.UI.State.update` is a long chain of small decisions: which part of the editor gets
this key, this press, this answer. This chapter follows an event through the chain, then describes
the vocabulary the chain dispatches to — the closed list of commands, their handlers, the key map —
and the shared widgets that choose a command: the menus, the context menus and the quick pick.

# One Event, Start to Finish
%%%
tag := "arch-ui-reducer-update"
%%%

`update` is {name}`Ideil.UI.State.updateCore`, which routes the event, followed by a fixed list of
*update hooks*: functions of the new state (and of the event and the commands so far) that keep
derived state in step after *any* event, so that no handler has to remember them.

```
  updateCore e                      route the event (below)
  treeKick, gitKick                 list the tree; ask git
  comparatorKick, sorriesKick            the audit; sorries on save
  codeActionsKick, RunChrome.kick   fixes, symbols (debounced)
  refreshPreviews, termSync         previews; the pty's size
  pruneWebTabs, siteKick, bpKick    web tabs; the blueprint
  configKick, sessionKick           debounced saves
  the title changed?                then Cmd.setTitle
```

A hook that needs the shell asks with a command; most return nothing on most events. The ordering
matters only at the end: the two saves are put *before* the commands of the event, so that a quit
writes the settings and the session first.

`updateCore` routes by the event's kind:

: Keys

  {name}`Ideil.UI.State.keyEvent`: an open dialog takes every key; otherwise the mode decides (the
  key reference and the two confirmations capture keys); in `normal` mode the message line is
  cleared and {name}`Ideil.UI.State.dispatchKey` runs. After the key, the hooks of a key event
  run: the completion and hover pop-ups follow the edit, the focus is normalised (a hidden pane
  cannot keep it) and the find matches follow the text. Every key, menu command and dialog answer
  ends with {name}`Ideil.UI.State.revealAfterKey` (with {name}`Ideil.UI.State.revealWanted`): the
  editor scrolls to its caret only when the caret, the text
  ({name Ideil.UI.Cmd.docChanged}`Cmd.docChanged`), the tab or the group
  changed, or a jump asked for it; otherwise its scroll is only clamped (`clampScroll`), so a
  toggle of a pane, Esc or a copy leaves it where it was, as a pane-size change does.

: Mouse events

  A chain of handlers, each returning `none` for an event it does not take: the dialog, the key
  reference and the pop-ups first; an open context menu; the file tree's inline name field; an
  open quick pick (a press outside it closes it and goes on, so a click in the text places the
  caret); then the scrollbars, gutter marks and tab strip; the split editor; a right press opens
  the context menu of the region under it; the command bar, the chrome's items and the pane
  borders; the special tabs' toolbars; the Welcome page; Ctrl-click and the resting pointer; the
  terminal panel, the scratchpad, the panel's lists, the file tree, the infoview; and last
  {name}`Ideil.UI.State.mouseEvent`, the editor text's own presses, drags and wheel. A wheel turn
  during a drag selection extends the selection to the text under the pointer
  ({name Ideil.UI.State.dragAfterWheel}`State.dragAfterWheel`, from the drag kept in
  {name Ideil.UI.State.dragMouse?}`State.dragMouse?`).

: `resize`, `tick`, `closeRequest`, `focus`

  A resize closes an open menu and lays the state out for the new size; a tick records the clock,
  handles queued engine answers and the resting pointer, and fires a blueprint open that was
  waiting for its build; the close button is Ctrl-Q; a focus report is used by the update hooks
  (git and the disk check look again when the window comes back).

: Answers (`app`)

  The common answers have a line each; the others go down a chain of per-feature handlers
  (search, diff, git, the terminal, the scratchpad, the workspace) that ignore what is not theirs.
  A menu-bar choice arrives as {name Ideil.UI.AppMsg.command}`AppMsg.command` and is run by
  {name}`Ideil.UI.State.menuCommand`, which first closes whatever modal state is open, as a click
  on a menu does.

# Key Dispatch
%%%
tag := "arch-ui-reducer-keys"
%%%

In `normal` mode a key meets, in order:

```
  dispatchKey: an open overlay (quick pick, dialog, context
               menu, popup) · the focused terminal panel · the
               focused scratchpad · the completion and hover
               pop-ups · the focused find bar
  commandKey:  a pending Ctrl-K chord · the special tabs
               (theme editor, image, Markdown preview, Welcome)
               · the macOS text keys · KeyMap.lookup → run
               · Shift-selection and Alt-1..9 · the pane's own
               keys: text editing, or the focused pane's list
```

Each stage either takes the key and returns, or passes it on, so the order *is* the priority: the
terminal panel sees a key before the key map, so that Ctrl-C reaches the shell (it has a
pass-through set — Cmd chords, F6, Ctrl-Q, the panel toggle — that it never takes); Esc closes the
innermost thing first because the pop-ups come before the find bar, which comes before the editor.
A key the map does not bind falls through to the pane: in the editor
{name}`Ideil.UI.State.normalKey` inserts a character or moves the caret, in the file tree the
arrows move the selection. An unbound Alt-character is replayed as Esc followed by the character,
which is what a terminal sends for it, so the two shells agree.

{name}`Ideil.UI.State.macTextKey` is the one stage only the macOS app has: VS Code's macOS text
keys that are not commands (Cmd-Left to the line's start, Cmd-Backspace to delete to it,
Option-Shift-arrows to select by word).

# Commands and Their Handlers
%%%
tag := "arch-ui-reducer-commands"
%%%

{name}`Ideil.UI.Command` is the closed list of everything the editor can be asked to do: about
150 commands without arguments, plus a few that carry one (`setLanguage`, `focusGroup`). Every
key binding, menu entry, palette row and context-menu item names a command, never a function, so
that one table can list them all: {name}`Ideil.UI.Command.title` is the palette's title,
{name}`Ideil.UI.Command.all` the list the palette and the feature registry read, and a few
predicates (`guiOnly`, `hidden`, `noMru`) say where a command is offered. The type has no
dependencies, so the state can mention commands (a quick pick's accept action is one).

What a command does is {name}`Ideil.UI.Command.run`. It asks each handler of
{name}`Ideil.UI.Command.handlers` in turn; a handler is a
{name}`Ideil.UI.CommandHandler` — `Command → State → Option (State × Array Cmd)` — that matches
its own family's constructors and returns `none` for the rest. The first `some` wins; a command
nobody implements says "Not available yet". The families are the `Run` modules, one per feature
(`RunPanel` for the find bar and the panel, `RunNav` for navigation, `RunSplit` for the split
editor, and about thirty more), and {name}`Ideil.UI.RunCore.handle`, the basic commands, is last.
The order is the precedence: a family that overrides a basic behaviour comes before `RunCore` —
`RunPanel`'s next and previous diagnostic replace the core's "next build error", the image tab's
zoom replaces the font zoom while an image tab is active.

This design keeps a feature in one place. Adding a command touches the command list (a
constructor, its title, its place in `all`), the handler of its family, and the key map or menu
that offers it; no central `match` over all commands exists.
{name Ideil.UI.Command.run}`Command.run` adds two follow-ups
that every command shares: commands that rely on the disk (Refresh, a diff, an audit) first ask
the shell to compare the open tabs with their files, and an undo or redo while the Search tab
shows hits searches again, so the list never shows lines that are gone.

The building blocks the handlers share — edits, movements, tabs, focus and scrolling, the text keys,
mouse selection — are in {api}`Ideil.UI.Reduce`, below every handler; the editing operations of
{ref "arch-edit"}[Editing Operations] are wrapped as commands by {api}`Ideil.UI.RunEdit`.

# The Key Map
%%%
tag := "arch-ui-keymap"
%%%

The key map is data. {name}`Ideil.UI.KeyMap.table` holds the single keys and
{name}`Ideil.UI.KeyMap.chords` the second keys after the `Ctrl-K` prefix; each is a
{name}`Ideil.UI.Binding`: a key and its modifiers, the command, the label shown for it, a scope
(any pane, the editor, the side bar), and three flags that say which shells have it — `gui` (only
the GUI can produce the key), `mac` (only, or every shell but, the macOS app) and `control` (the
physical Control key in the macOS app, which otherwise reads Ctrl bindings as Cmd).

{name}`Ideil.UI.KeyMap.lookup` is focus-aware — editing commands bind only in the editor, and F2
renames a symbol in the editor and a file in the side bar — and shell-aware. The terminal sends a
bare control byte for Ctrl-letter while the GUI sets the Ctrl modifier too, so for control
characters only Shift and Alt are compared. The macOS app follows VS Code's macOS keys where they
differ from the terminal's, so the same physical key can mean two commands:

```lean (name := uiKeymapEx)
open Ideil.Core Ideil.Term Ideil.UI in
#eval
  let optLeft : Event := .key .left { alt := true }
  (KeyMap.lookup .editor optLeft (mac := false),
   KeyMap.lookup .editor optLeft (mac := true),
   KeyMap.tuiKeysFor .back, KeyMap.guiKeysFor .back,
   KeyMap.lookup .sidebar (.key (.fn 2)),
   KeyMap.lookup .editor (.key (.fn 2)))
```

```leanOutput uiKeymapEx
(some (Ideil.UI.Command.back),
 some (Ideil.UI.Command.wordLeft),
 #["Alt-Left", "Ctrl-O"],
 #["Ctrl--"],
 some (Ideil.UI.Command.treeRename),
 some (Ideil.UI.Command.rename))
```

The labels come from the same table that dispatches ({name}`Ideil.UI.KeyMap.keysFor` and its two
variants), and so does everything that shows a key: the palette's key hints, the macOS menus' key
equivalents, the key reference ({menu}[Help ▸ Key Reference]), and the User Guide's generated
{ref "key-reference"}[Key Reference]. A binding cannot be documented differently from how it
works.

# Menus, Context Menus and the Quick Pick
%%%
tag := "arch-ui-reducer-menus"
%%%

: The menu tree

  {name}`Ideil.UI.MenuTree.menus` is one table of the command menus — File, Edit, View, Go,
  Lean, Git, Blueprint, Terminal, Help — each a list of titled commands and separators
  ({name}`Ideil.UI.MenuDef`). The macOS menu bar is built from it (with the native application
  and Window menus around it, {ref "arch-gui-native-menus"}[Native Menus]), and so is the
  terminal's `≡` menu on the command bar, which shows the tree as a two-level context menu.
  Entries marked `tuiOnly` (Quit, Redraw Screen) are left out of the macOS bar, GUI-only
  commands out of the terminal's menu.

: Context menus

  A right press (or Shift-F10) opens the menu of the region under the cell
  ({name}`Ideil.UI.State.openContextMenu`): the text (with the navigation commands when an
  identifier is under the pointer), the gutter, a file tree row, a tab, a panel row, the infoview.
  The menu is data ({name}`Ideil.UI.ContextMenu`) held as the overlay; its items name commands or
  small actions. A menu taller than its box scrolls, with indicator rows at its ends.

: The quick pick

  One widget ({name}`Ideil.UI.QuickPickState`) serves the command palette, quick open (with the
  `>` commands, `@` symbols and `:` line prefixes), the outline, go to line, the Open Folder path
  prompt and every one-line input prompt (rename, Find in Files, the commit message). Its mode
  ({name}`Ideil.UI.QuickPick.Mode`) says what the rows are and what Enter does; an input prompt
  carries the command its Enter runs, so a multi-step command (Replace in Files asks for the
  query, the replacement, then a confirmation) runs again with the typed text and moves on a step.
  The palette lists the recently used commands first
  ({name Ideil.UI.State.commandMru}`State.commandMru`, saved between runs);
  only the palette and the menu bar record them, since a key is a shortcut, not a choice.

The palette, quick open and the outline share one matcher, {name}`Ideil.UI.Fuzzy.score`: every
query character must appear in order, ignoring case; a character scores more when it continues a
run or starts a word (after a non-alphanumeric character or at a lower-to-upper case change), and
every start position of the first character is tried. {name}`Ideil.UI.Fuzzy.rank` sorts by score,
the shorter candidate first on a tie:

```lean (name := uiFuzzyEx)
open Ideil.UI in
#eval
  Fuzzy.rank "tl"
    #["Toggle Line Comment", "Go to Line…", "Theme: Light+"]
```

```leanOutput uiFuzzyEx
#[(1, 8), (2, 8), (0, 5)]
```

"Go to Line…" and "Theme: Light+" match both letters at word starts. In "Toggle Line Comment" the
`t` starts a word too, but the greedy match takes the first `l` after it, inside "Toggle", which
earns no bonus, so it comes last.

# Dialogs
%%%
tag := "arch-ui-reducer-dialogs"
%%%

A confirmation — quit with unsaved tabs, close a modified tab, overwrite a file changed on disk,
Replace in Files, delete a file — is a {name}`Ideil.UI.Dialog` held as the overlay: a title, body
lines and a row of buttons, each with an action and the keys that press it. The dialog is modal: it
takes every key and every mouse event while it is up ({api}`Ideil.UI.RunDialog`), Left, Right and
Tab move the selection, Enter presses it, Esc presses the cancel button, and the one-key answers of
the old message-line prompts still work (Ctrl-Q discards and quits, Ctrl-S saves all). The message
line repeats the prompt, which is what the terminal tests read.

# Testing
%%%
tag := "arch-ui-reducer-tests"
%%%

The reducer is tested by feeding events to `update` and checking the state and the commands, in
the unit suite (`ideil-test`) and the GUI stub suite (`ideil-gui-test`), and end to end by the pty
scenarios ({ref "arch-testing-scenarios"}[Scenarios]). The key map has round-trip tests — every
binding a shell shows must reach its command in that shell, typed as that shell delivers it — and
the feature registry checks that every command, key and menu entry has a test and a section of the
User Guide ({ref "arch-testing-features"}[The Feature Registry]).

# Modules
%%%
tag := "arch-ui-reducer-modules"
%%%

: {api}`Ideil.UI.Update`, {api}`Ideil.UI.Reduce`

  The reducer: `update`, the key dispatch and the mouse chain; its building blocks.

: {api}`Ideil.UI.Commands`, {api}`Ideil.UI.Run`, {api}`Ideil.UI.RunCore`, {api}`Ideil.UI.RunEdit`

  The command list and titles; {name Ideil.UI.Command.run}`Command.run` and the handler list; the
  basic commands; the
  editing operations as commands.

: {api}`Ideil.UI.KeyMap`

  The bindings, the lookup, the labels.

: {api}`Ideil.UI.MenuTree`, {api}`Ideil.UI.ContextMenu`, {api}`Ideil.UI.RunMenu`

  The menu tree; the context menus as data; opening and running them.

: {api}`Ideil.UI.QuickPick`, {api}`Ideil.UI.RunPick`, {api}`Ideil.UI.Fuzzy`, {api}`Ideil.UI.RunMru`

  The quick pick's state, filtering and drawing; its mouse; the matcher; recently used commands.

: {api}`Ideil.UI.Dialog`, {api}`Ideil.UI.RunDialog`

  The dialog's geometry and drawing; its keys and mouse, and the key reference's mouse.

: {api}`Ideil.UI.RunMouse`, {api}`Ideil.UI.RunBounds`

  The mouse on scrollbars, gutter marks, the tab strip, breadcrumbs, the panel header and the
  outline; pane borders, the command bar and the settings' debounced save.
