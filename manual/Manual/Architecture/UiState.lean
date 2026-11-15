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

#doc (Manual) "State and Events" =>
%%%
tag := "arch-ui-state"
htmlSplit := .never
%%%

The reducer's world is three types: the {name}`Ideil.UI.State` it transforms, the
{name}`Ideil.Term.Event`s it is fed, and the {name}`Ideil.UI.Cmd`s it returns. This chapter
describes them, the documents the state holds, the engine's updates, and the two files — the
settings and the per-project session — that the editor remembers between runs.

# The State Record
%%%
tag := "arch-ui-state-record"
%%%

{name}`Ideil.UI.State` is one flat record of about two hundred fields. Every subsystem's fields
sit side by side under a comment that names the subsystem and the module of its reducer: the open
documents and the active one, the window size, the mode and the overlay, the layout preferences,
the focus, the engine's labels, the build panel, the find bar, the panel's tabs, the file tree,
the navigation requests, the theme, git, the split editor, the session, the web tabs, the
formulas laid out for the math preview. A flat record is deliberate: a reducer step is a function
`State → State`, and a record update touches only the fields it names, so features do not need to
agree on a nesting, and one feature's step cannot break another's invariants by restructuring a
shared sub-record.

Three kinds of field need a word.

* *Time.* The state never reads a clock. `nowMs` is the shell's monotonic time, set by every
  {name}`Ideil.Term.Event.tick`; debounces, double clicks, toasts and tooltips are computed from
  it. A test advances time by feeding a tick.
* *Measurements.* A few fields are set by the GUI shell before a frame and never by the reducer:
  the pixel geometry (`pxGeom`: the window and cell sizes in points), the UI font's advances
  (`uiMetrics`), the pointer (`hoverPt`). In the terminal they keep their defaults (`pxGeom =
  none` means "no pixel chrome"), so every pixel rule is switched off by one field.
* *Engine results.* The engine's labels, diagnostics and goals are owned by the engine bridge,
  which writes them only through {name}`Ideil.UI.State.applyEngineUpdate` (below).

The record and its small types are {api}`Ideil.UI.State.Record`; the accessors and updates per
subsystem are in the modules that import it, and {api}`Ideil.UI.State` imports them all.

: The modes ({name}`Ideil.UI.Mode`)

  `normal`, `help` (the key reference is up), `confirmQuit` and `confirmClose`. A mode captures
  every key before anything else sees it.

: The overlay ({name}`Ideil.UI.Overlay`)

  At most one of a dialog (`prompt`), a quick pick or a context menu. Overlays take keys
  and the mouse before the panes do.

: The focus ({name}`Ideil.UI.Focus`)

  The editor, the side bar, the infoview or the panel: where a key that is not bound everywhere
  goes. The key map is focus-aware ({ref "arch-ui-keymap"}[The Key Map]).

: Drags ({name}`Ideil.UI.Drag`)

  A border, the panel header, a text selection, a tab, a scrollbar thumb: what a mouse motion with
  a button held continues.

# Documents and Editor Groups
%%%
tag := "arch-ui-state-docs"
%%%

Each tab is an {name}`Ideil.UI.EditorDoc`: the {name}`Ideil.Core.Buffer` and its
{name}`Ideil.Core.Undo` history, the {name}`Ideil.Core.Document` on disk, the scroll position
and selection anchor, and everything computed for the tab — its diagnostics and goals, the
infoview's state, the syntax-highlight cache, the semantic tokens, the declaration statuses, the
git hunks, the outline's symbols, the math spans. A tab also has a kind
({name}`Ideil.UI.DocKind`): text, a side-by-side diff, the theme editor, the Welcome page, an image,
a Markdown preview, or a web page. Every kind but text is read-only, and each special kind keeps
one line per selectable row in its buffer, so the movement keys, `Ln N` and scrolling work on it
without code of their own.

The reducer is written against *the active document*. `State.docs` and
{name Ideil.UI.State.active}`State.active` are the tabs
of the focused editor group, and the accessors {name}`Ideil.UI.State.cur`,
{name}`Ideil.UI.State.buf` and {name}`Ideil.UI.State.doc` read `docs[active]`; every setter
replaces it through {name}`Ideil.UI.State.modifyDoc`. No handler indexes `docs` itself. The split
editor keeps the other group in {name Ideil.UI.State.other?}`State.other?` (an
{name}`Ideil.UI.EditorGroup`), and focusing the
other group swaps the two ({name}`Ideil.UI.State.focusGroup`), so every handler that works on "the
tabs" works on the focused group without knowing that a split exists.

# Events
%%%
tag := "arch-ui-state-events"
%%%

{name}`Ideil.Term.Event` is what the reducer is fed:

```
  key k mods     a key and its modifiers (terminal or GUI)
  mouse m        a press, release, drag, motion or wheel at a cell
  resize c r     the screen is now c × r cells
  focus gained   the terminal's focus report
  closeRequest   the window's close button (treated like Ctrl-Q)
  tick now       the shell's clock, once per iteration, first
  app m          the answer of a job or a platform request
```

The first three are what a terminal can say, decoded by {api}`Ideil.Term.Input` or by the GUI's
input decoder; {name}`Ideil.Term.Event.ofInput` embeds a decoded event. The last carries an
{name}`Ideil.UI.AppMsg`, and there are about forty: a directory listing, the workspace scan, a
search's hits, git's status and diffs, the terminal panel's output, a file read, a native dialog's
answer, a session loaded, a site served, a web view's event, a menu-bar choice (`command`), the font
size the GUI changed to, and so on. Each answer names what it answers — a search's id, a terminal's
id, the path it was about — so that the reducer can drop an answer that no longer matters: a search
the user has replaced, a directory that was collapsed, a tab that was closed.

The type is defined in {api}`Ideil.UI.Event`, in the user interface's layer, because of that last
case; the name keeps the `Ideil.Term` namespace where the shells and the tests refer to it
({ref "arch-term-input"}[Input Decoding]).

# Commands and Jobs
%%%
tag := "arch-ui-state-cmds"
%%%

What the reducer asks for is an array of {name}`Ideil.UI.Cmd`s, run by the shell in order: save,
save all, quit, redraw, tell the engine the text changed (`docChanged`) or the tab switched
(`docSwitched`), restart the engine, build, put text on the clipboard, ask for the clipboard, set
the title, open a file, compare the open tabs with the disk, open a URL, a blueprint operation —
and `io`, which carries one of about fifty {name}`Ideil.UI.AppJob`s: list a directory, scan the
workspace, search, replace on disk, run git, spawn or feed the terminal's shell, read a file,
show a native dialog, load or save a session, create, rename or delete a path, serve a site, find
a declaration's source, run a script in a web page, and so on.

A job answers with exactly one {name}`Ideil.UI.AppMsg`, named in its docstring; a project search
also hands its hits on in batches while it runs ({name}`Ideil.UI.AppMsg.searchBatch`, through
{name}`Ideil.UI.streamed`, which {name}`Ideil.UI.drainJobs` delivers before the job's own
answer), so the Search tab fills while the search goes on. Most run in a task,
and their answers reach the reducer on a later iteration; a few are *synchronous* — the shell
finishes them before it runs the next command — because they are small writes that must be on disk
before a quit (the settings, the session, the scratchpad's history) or because they block on the
user anyway (a native dialog).

Commands as data are what make the editor testable end to end. Here the reducer asks for a
project search, and its answer is fed back by hand, as the shell would:

```lean (name := uiStateJobEx)
open Ideil.Core Ideil.Term Ideil.UI in
#eval do
  let s := { (State.ofDoc { buf := .ofString "a" }) with
    tree := { root := "/p" } }
  let (s, _) := Command.findInFiles.run s
  let type (s : State) c := (s.update (.key (.char c))).1
  let s := "sorry".toList.foldl type s
  let (s, cmds) := s.update (.key .enter)
  for c in cmds do
    if let Cmd.io (.searchFiles id root q) := c then
      IO.println s!"search {id} in {root} for {q.text}"
  let hit : SearchHit :=
    { path := "/p/A.lean", pos := ⟨3, 2⟩, len := 5,
      text := "  sorry" }
  let batch :=
    AppMsg.searchBatch 1 #[hit] "/p/A.lean" 1 4
  let (s, _) := s.update (.app batch)
  IO.println s!"{s.search.hits.size} hit while \
    running: {s.search.running.isSome}"
  let done := AppMsg.searchDone 1 #[] false
  let (s, _) := s.update (.app done)
  IO.println s!"{s.search.hits.size} hit, Search tab: \
    {s.panel.tab == PanelTab.search}"
```

```leanOutput uiStateJobEx
search 1 in /p for sorry
1 hit while running: true
1 hit, Search tab: true
```

# Engine Updates
%%%
tag := "arch-ui-state-engine"
%%%

The engine's results do not arrive as events. Once per tick the engine bridge returns an array of
{name}`Ideil.UI.EngineUpdate`s, partial updates whose every field is optional: the engine, kernel
and check labels, a message, the build panel's data, the blueprint's mirror, and for the document
the bridge follows — its diagnostics, goals, semantic tokens, declaration statuses — and the
answers of navigation requests. The shell merges each with
{name}`Ideil.UI.State.applyEngineUpdate`.

The document fields are *tagged with the path* they were computed for, and applied only when that
is still the active tab's path; otherwise they are dropped. Answers are computed on other threads
and may arrive after a tab switch, and a late answer for the tab the user left must not land on the
one they are looking at. Navigation answers (a definition, a hover, completions) may need to emit
commands — opening a file — which a `State → State` merge cannot do, so they are queued as
{name}`Ideil.UI.NavAnswer`s in {name Ideil.UI.State.navInbox}`State.navInbox` and handled by the
next tick, which goes through
the reducer and can.

```lean (name := uiStateEngineEx)
open Ideil.Core Ideil.Term Ideil.UI in
#eval
  let a : EditorDoc :=
    { buf := .ofString "theorem t : 1 = 1 := rfl",
      doc := { path := "A.lean" } }
  let b : EditorDoc :=
    { buf := .ofString "x", doc := { path := "B.lean" } }
  let s : State := { docs := #[a, b] }
  let d : Diag := { start := ⟨0, 0⟩, stop := ⟨0, 7⟩,
                    severity := .error, message := "boom" }
  let late := s.applyEngineUpdate
    { path := some "B.lean", diagnostics := some #[d] }
  let ok := s.applyEngineUpdate
    { path := some "A.lean", diagnostics := some #[d] }
  let (s2, cmds) := Command.nextTab.run s
  (late.cur.diagnostics.size, ok.cur.diagnostics.size,
   s2.title, cmds.map reprStr)
```

```leanOutput uiStateEngineEx
(0, 1, "IDEiL - B.lean", #["Ideil.UI.Cmd.docSwitched"])
```

The update for `B.lean` arrived while `A.lean` was active and was dropped. Switching tabs asks the
shell for `docSwitched`, which tells the bridge to follow the new tab.

# Settings and Sessions
%%%
tag := "arch-ui-state-files"
%%%

Two files are the user interface's own formats, read and written by the project services
({ref "arch-project-config"}[Settings Files]) and parsed here, so that the reducer can hold them:

: The settings, {name}`Ideil.UI.UIConfig`

  `~/.config/ideil/config`: the pane widths and the panel height, which panes are shown, the split
  and web window geometry, and a few switches. One `key = value` per line; unknown keys and bad
  values are skipped, and the values are clamped ({name}`Ideil.UI.UIConfig.clamp`), so an old or
  hand-edited file never stops the editor from starting or makes it lay out an absurd window.
  The GUI also writes the pane sizes in points, so a zoom keeps the panes the same size on screen.

: The session, {name}`Ideil.UI.Session`

  One file per project root: the open tabs with their cursors, scroll and group, the active tab,
  the layout and the window size. {name}`Ideil.UI.Session.ofState` computes what would be saved
  (text tabs with a path inside the root; diff, theme, image, preview and web tabs never), and
  {name}`Ideil.UI.State.applySession` restores it as one {name Ideil.UI.Cmd.openFile}`Cmd.openFile`
  per tab, the active tab
  last. A file of another version, or without a root, reads as nothing, so the editor opens empty
  rather than with another project's tabs. `applySessionPrefs` notes the cell size it derived the
  panes' cells at also before the window's size is known, so the first frame does not lay them out
  again.

Neither is written on every change. After every event the reducer compares the current value with
the saved one ({name}`Ideil.UI.State.configKick`, {name}`Ideil.UI.State.sessionKick`), and one
rule, {name}`Ideil.UI.Debounce.decide`, says when to write: a value that differs is remembered
with the time it was first seen in that shape, and saved once it has stayed so for two seconds —
or at once when the same events carry a quit, in which case the save is put before the quit.
Dragging a border therefore writes the settings once, two seconds after the drag ends.

```lean (name := uiStateSessionEx)
open Ideil.Core Ideil.Term Ideil.UI in
#eval do
  let d : EditorDoc := { buf := .ofString "a\nb",
                         doc := { path := "/p/A.lean" } }
  let s : State := { docs := #[d], tree := { root := "/p" },
                     sessionOn := true }
  let some sess := Session.ofState s | return
  for (l : String) in Session.toLines sess do
    if l.startsWith "tab" then
      IO.println (l.replace "\t" " → ")
  let at_ (s : State) t := { s with nowMs := t }.sessionKick
  let (s, c1) := at_ s 1000
  let (s, c2) := at_ s 2500
  let (_, c3) := at_ s 3000
  IO.println s!"at 1.0 s: {c1.size}, 2.5 s: {c2.size}, \
    3.0 s: {c3.size} commands"
```

```leanOutput uiStateSessionEx
tab = /p/A.lean → 0 → 0 → 0
at 1.0 s: 0, 2.5 s: 0, 3.0 s: 1 commands
```

The command at three seconds is the session's save, a synchronous job.

# Testing
%%%
tag := "arch-ui-state-tests"
%%%

The state is plain data, so the unit suite builds states directly, as the examples do, and checks
the accessors, the group swap, the merge of engine updates (late answers dropped, navigation
answers queued), the settings and session formats (round trips, unknown keys, clamping, a session
of another version read as nothing) and the debounce rule with injected times.

# Modules
%%%
tag := "arch-ui-state-modules"
%%%

: {api}`Ideil.UI.State`, {api}`Ideil.UI.State.Record`

  The record and its small types; the umbrella that imports every part.

: {api}`Ideil.UI.State.Doc`, {api}`Ideil.UI.State.Access`, {api}`Ideil.UI.State.Groups`

  `EngineUpdate`, `EditorDoc`, `EditorGroup`; the active document's accessors and setters, the
  message line; the editor groups, tab names and the window title.

: {api}`Ideil.UI.State.Cmd`, {api}`Ideil.UI.State.Nav`, {api}`Ideil.UI.State.Engine`

  `Cmd`, `AppJob` and the blueprint operations; the navigation requests and answers; merging
  engine updates and keeping stale diagnostics aligned while the engine catches up.

: {api}`Ideil.UI.State.Problems`, {api}`Ideil.UI.State.Blueprint`

  The Problems tab's rows; the blueprint mirror the bridge updates.

: {api}`Ideil.UI.Event`, {api}`Ideil.UI.AppMsg`, {api}`Ideil.UI.PickKind`, {api}`Ideil.UI.SearchHit`

  The reducer's event type; the answers of jobs; what a path pick asks for; a search hit and a
  `sorry` found on disk (small modules, so that the message type can carry them without a cycle).

: {api}`Ideil.UI.Config`, {api}`Ideil.UI.Session`, {api}`Ideil.UI.SessionText`,
  {api}`Ideil.UI.Debounce`

  The settings; the session's reducer side and its file format; the debounced-save rule.

: {api}`Ideil.UI.BackupText`, {api}`Ideil.UI.RunBackup`

  A recovery copy's text (the header, `decode`'s checks) and the reducer's side of hot exit: the
  restore of the unsaved buffers at the start
  ({name Ideil.UI.State.applyBackups}`State.applyBackups`), the close request that never
  waits on a dialog.
