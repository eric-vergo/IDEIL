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

#doc (Manual) "Editing and Navigation" =>
%%%
tag := "arch-ui-editing"
htmlSplit := .never
%%%

The features of the editor proper: finding text, moving through diagnostics and back again, the
requests that go to the engine (definitions, hovers, completion, references, rename, code
actions, documentation), the infoview, the per-declaration status, outlines and breadcrumbs, the
scratchpad, files that change on disk, and the split editor. Each is a small pure module of state
and helpers plus the reducer code in a `Run` module ({ref "arch-ui-arrangement"}[How the Modules
Are Arranged]); the User Guide's {ref "editing"}[Editing], {ref "search"}[Search] and
{ref "lean"}[Lean] chapters describe them from the user's side.

# The Find Bar
%%%
tag := "arch-ui-editing-find"
%%%

{name}`Ideil.UI.FindState` holds the bar: the query and replacement fields with their cursors,
which field has the focus, the matches and the current one. A {name}`Ideil.UI.SearchQuery` is the
query as data — the text, a forced match case or `none` for *smart case* (case-insensitive unless
the query has an upper-case letter), whole words, and whether it is a regular expression — and
{name}`Ideil.UI.Find.search` finds its matches, line by line, with the
{ref "arch-regex"}[regular-expression engine] for patterns. The project-wide search uses the same
type and the same function, so the bar and Find in Files always agree on what matches.

```lean (name := uiFindEx)
open Ideil.UI in
#eval do
  let ls := #["foo Foo", "fooo"]
  let re : SearchQuery := { text := "fo+$", regex := true }
  let qs : List SearchQuery := ["foo", "Foo", re]
  for q in qs do
    let ms := (Find.search ls q).1.map
      fun ((a, b) : Ideil.Core.Pos × Ideil.Core.Pos) =>
        s!"{a.line}:{a.col}-{b.col}"
    IO.println s!"{q.text}: {ms}"
```

```leanOutput uiFindEx
foo: #[0:0-3, 0:4-7, 1:0-3]
Foo: #[0:4-7]
fo+$: #[0:4-7, 1:0-4]
```

The matches are recomputed after every event that can change them (`findRefresh`: an edit, an
undo, a tab switch), and the visible ones are a decoration layer of the editor rows. Replace All is
one undo step. The bar is one of the two surfaces drawn from a *view model*, so the terminal's
bar and the GUI's widget cannot disagree on what it shows
({ref "arch-ui-chrome-vm"}[View Models]).

# Diagnostics, Back and Forward
%%%
tag := "arch-ui-editing-nav"
%%%

F8 and Shift-F8 move to the next and previous diagnostic by position from the caret, wrapping at
the ends. Every jump that leaves the current place — go to line, go to definition, an outline or
Problems or References entry — first pushes where the caret was onto a
{name}`Ideil.UI.NavStack`, and Go Back and Go Forward walk it like a browser's history; each list
holds at most a hundred places. The stack stores a path and a position, so going back can reopen a
tab that was closed.

# Requests to the Engine
%%%
tag := "arch-ui-editing-requests"
%%%

Go to definition, hover, completion, references, rename, the outline's symbols, code actions,
documentation lookup and the scratchpad all ask the engine something about the current text. The
reducer cannot call the engine, so every such feature uses one protocol:

```
  command ─▶ State.navReq? := { id, kind, pos, path }
                 │ (the bridge sees it on its next poll)
                 ▼
  bridge task ─▶ engine ─▶ EngineUpdate.<field> := (id, answer)
                 │ applyEngineUpdate
                 ▼
  State.navInbox ─▶ next tick: navTick handles it
                    (may emit Cmd.openFile …); stale ids dropped
```

A request is a {name}`Ideil.UI.NavRequest`: a fresh id, a {name}`Ideil.UI.NavKind` (hover,
definition, completion, references, symbols, rename, the audit, a goal's hover, code actions,
documentation, a scratchpad command), the position and the path. Only the latest request is
answered; an answer whose id is not the latest is dropped, so a slow answer for an old position
never opens a pop-up where the user no longer is. Answers wait in the inbox for the next tick
because they may need a command — a definition in another file opens it — which only a reducer
step can emit ({ref "arch-ui-state-engine"}[Engine Updates]).

```lean (name := uiNavEx)
open Ideil.Core Ideil.Term Ideil.UI in
#eval do
  let b := (Buffer.ofString "x := foo").setCursor ⟨0, 6⟩
  let s := State.ofDoc { buf := b, doc := { path := "A" } }
  let (s, _) := Command.gotoDefinition.run s
  let some r := s.navReq? | return
  IO.println s!"request {r.id}: {reprStr r.kind}"
  let loc : UILocation :=
    { path := "/p/B.lean", selection := (⟨4, 4⟩, ⟨4, 7⟩) }
  let s := s.applyEngineUpdate
    { path := some "A",
      definitions := some (r.id, #[loc]) }
  let (_, cmds) := s.update (.tick 100)
  for c in cmds do
    match c with
    | .openFile p _ (some g) =>
      IO.println s!"open {p} at {g.line}:{g.col}"
    | c => IO.println (reprStr c)
```

```leanOutput uiNavEx
request 1: Ideil.UI.NavKind.definition
open /p/B.lean at 4:4
Ideil.UI.Cmd.redraw
```

Some requests are *automatic*: the outline's symbols once per text version, the code actions at
a caret that has rested, completion after `.` or the second character of a word, the hover under a
resting pointer in the GUI. An automatic request never replaces a pending request the user asked
for, and never goes out while a completion is pending; it waits for a free slot. When the engine
cannot answer one (an older Lean server without the request), the bridge answers it empty, without
a message for an automatic request.

: Completion ({name}`Ideil.UI.CompletionState`)

  The engine's items, already ranked, are filtered on the client while the user types: the prefix
  runs from the start of the identifier component under the caret to the caret; items whose label
  starts with it come first, then the other fuzzy matches, each group in the engine's order.
  Accepting replaces the prefix (or the item's own replacement range) with the item's text. Enter
  on a popup the user has not navigated, whose selection is exactly the typed word, inserts a
  newline, as VS Code does.

: Hover ({name}`Ideil.UI.HoverState`)

  The signature, then the docstring, wrapped into a box below the anchor's row (above when there
  is no room), with a *Go to Definition* row when the definition is known; any key, edit or press
  closes it, the wheel scrolls a box whose text was cut.

: References and rename

  References fill the panel's References tab. Rename asks for the new name in an input prompt; its
  Enter runs the command again with the typed name
  ({name Ideil.UI.State.pickAccepted?}`State.pickAccepted?`), and the engine's edits
  are applied to every open document as one undo step each.

: Code actions

  Each edit bumps the document's edit generation; once the caret's line and generation have
  rested for 300 ms an automatic request asks for the actions there. The answer is stored with
  the line and generation it was computed for and shown only while both are still the caret's: a
  light bulb in the gutter and a status item. Quick Fix… lists them, preferred first. *Try exact?
  here* is an action without edits that asks the engine again at a `sorry`, where it runs `exact?`.

: Documentation ({name}`Ideil.UI.DocsUrl.docsUrl?`)

  The definition's source file and the hover's full name become a page of the hosted Mathlib
  documentation: a file of a Lake package or of the toolchain maps to its module's page, with the
  name as the anchor. A project's own files have no hosted page.

```lean (name := uiDocsEx)
open Ideil.UI in
#eval
  let page (path name : String) :=
    (DocsUrl.docsUrl? "/p" path name).map
      (·.replace DocsUrl.docsBase "<docs>/")
  (page "/p/.lake/packages/mathlib/Mathlib/Logic/Basic.lean"
     "Not.elim",
   page "/p/P/A.lean" "foo")
```

```leanOutput uiDocsEx
(some "<docs>/Mathlib/Logic/Basic.html#Not.elim", none)
```

# The Infoview
%%%
tag := "arch-ui-editing-infoview"
%%%

The infoview is VS Code's Lean infoview as text. {name}`Ideil.UI.Infoview.render` lays out, one
row of exactly the pane's width per screen row, a title (the file and position, `pinned` or
`(updating…)` when the goals are older than the text) and the sections *Tactic state* (one
collapsible block per goal: its hypotheses and the target), *Expected type*, *Messages* (the
diagnostics covering the caret's line) and *All messages* (the whole file, collapsed at first).
The rows, their toggles, their jump targets and their hoverable spans come from one builder, so a
press on a row always means the row that is drawn there. The state of the pane
({name}`Ideil.UI.Infoview.InfoviewState`) holds the goals, the pinned position, what is collapsed,
the scroll and the selection.

The goals are the user interface's own mirror of the engine's goal type, with the text of each
hypothesis and target tagged by spans, so that a span can be hovered (the engine answers a goal
hover for it) or followed to its definition. The pane can be pinned to a position (the goals stop
following the caret), and it shows itself the first time a document has goals unless the user has
toggled it for that document.

# Declaration Status
%%%
tag := "arch-ui-editing-decl"
%%%

The gutter's leading cell shows, per declaration, whether it is still elaborating, has an error,
uses `sorry`, has a warning, or was accepted — and, when a kernel check ran, the kernel's verdict
({ref "arch-kernel"}[Kernel Checks]). {name}`Ideil.UI.UIDeclStatuses` is the user interface's
mirror of the engine's statuses; it keeps the line texts it was computed for, and the mark of a
line is found through a *stale-line index*: a line moved by an insertion or deletion is found at
its new index, an edited line has no mark until the engine answers again. The same index serves
the semantic tokens ({ref "arch-ui-views-caches"}[Frame Caches]). The kernel's results are merged
in purely ({name}`Ideil.UI.KernelFacts`), so the merge is unit-tested without a kernel.

# Outlines and Breadcrumbs
%%%
tag := "arch-ui-editing-outline"
%%%

The side bar's OUTLINE section, the breadcrumbs and Go to Symbol show a file's symbols. For a Lean
file they come from the engine, but a syntactic outline is shown at once and for tabs without an
engine ({name}`Ideil.UI.Outline.leanSymbols`): namespaces, sections and declarations after any doc
comment, attributes and modifiers, with the kinds the language server uses, so the icons agree when
the engine's answer replaces it. Other languages get their own scanners
({name}`Ideil.UI.Outline.symbols`: Markdown headings, TOML tables, Python, shell functions, YAML
keys); the scanners are described with the lexers in {ref "arch-lang-outline"}[Outlines Without an
Engine].

```lean (name := uiOutlineEx)
open Ideil.UI in
#eval do
  let lines := #["namespace A", "/-- doc -/",
    "theorem t : True := trivial", "section", "def f := 1",
    "end", "end A"]
  for (s : UISymbol) in Outline.leanSymbols lines do
    let indent := "".pushn ' ' (2 * s.depth)
    IO.println s!"{indent}{s.kind} {s.name}"
```

```leanOutput uiOutlineEx
namespace A
  declaration t
  section <section>
    declaration f
```

The chrome's pure parts are in {api}`Ideil.UI.Chrome`: the breadcrumbs' segments, the outline
section's rows, the indent guides, the status bar's items. {api}`Ideil.UI.RunChrome` asks for the
symbols once per text version while the outline or the breadcrumbs are shown, and handles presses on
those items. The syntactic outline of a file over 10,000 lines is computed in a task, at most every
250 ms while the text changes, and applied when it arrives: a scan of such a file takes longer than
a frame. For the same reason the engine's outline of such a file is merged with the syntactic one
(the declarations only the scanner finds) in a task too; the rows shown stay until it answers.

# The Scratchpad
%%%
tag := "arch-ui-editing-scratch"
%%%

The scratchpad is a panel tab that evaluates `#eval` and `#check` commands in the active file's
context: the engine elaborates the typed text after the file's last command and answers with its
messages. {name}`Ideil.UI.ScratchState` holds the output rows, the input line and the history
(capped, with the typed draft restored past the newest entry); the run is a navigation request of
kind `scratch`. While the tab has the focus it takes the keys, except a pass-through set and every
Ctrl chord the input does not use, so Ctrl-R still restarts the engine.

# Files Changed on Disk
%%%
tag := "arch-ui-editing-disk"
%%%

Every open tab, shown or not, is compared with its file every two seconds, and at once when the
window regains the focus, when the active tab changes, on Refresh and before a diff or an audit: the
shell looks at the files ({name Ideil.UI.Cmd.checkDisk}`Cmd.checkDisk`,
{name}`Ideil.Rt.IO.observe`) and the reducer decides ({name}`Ideil.UI.RunDisk.decide`). A tab
whose path no longer holds the file recorded at load or save (its modification time, device, inode
and size), or holds a file where the tab recorded none, is reloaded when it is
unmodified (the caret and scroll kept where the new text allows, the undo history dropped), and
gets a one-line notice when it is modified; *Revert File* then reloads it. A reload that fails keeps
the tab's text as unsaved changes, says why once and sets
{name Ideil.UI.EditorDoc.reloadFailed}`EditorDoc.reloadFailed` ({name}`Ideil.UI.RunDisk.failedDoc`);
the tab keeps its record of the old file, so its save asks. A tab whose file is gone
keeps its text as unsaved changes and says so. A diff or an audit therefore never certifies text
that is no longer on disk, and neither does a tab's check mark: a reloaded tab that is not shown has
a new text generation, so its mark is "changed since its last check" until it is shown, and a tab
with unsaved changes has no positive mark. A file replaced by one with the same modification time,
size and inode is not noticed.

# The Split Editor
%%%
tag := "arch-ui-editing-split"
%%%

Two editor groups sit side by side. As {ref "arch-ui-state-docs"}[Documents and Editor Groups]
explains, the focused group is always `docs` and `active` and the other waits in `other?`, so the
split is invisible to the handlers; the layout puts the other group's rectangles beside the focused
one's. A file is never open in both groups: opening it focuses the group that has it. A press or
the wheel in the other group focuses it and handles the same event again there; a tab dragged
across moves to the other group, and a group left without tabs closes.

# Testing
%%%
tag := "arch-ui-editing-tests"
%%%

Each feature has unit checks on its pure module (the search's matching and smart case, the
completion filter, the docs URL table, the outline scanners, the stale-line index) and reducer
checks that drive it through `update` with canned engine answers, including late and stale ones.
The engine suite and the pty scenarios run the same features against real engines.

# Modules
%%%
tag := "arch-ui-editing-modules"
%%%

: {api}`Ideil.UI.Find`, {api}`Ideil.UI.RunPanel`, {api}`Ideil.UI.Nav`

  The find bar's state and search; the reducer of the find bar, the panel's tabs, the
  diagnostics navigation and back and forward; the navigation stack and the mirrors of the
  engine's locations, symbols and edits.

: {api}`Ideil.UI.RunNav`, {api}`Ideil.UI.Completion`, {api}`Ideil.UI.Hover`,
  {api}`Ideil.UI.CodeActions`

  The engine-backed navigation's reducer; the completion pop-up; the hover box; code actions.

: {api}`Ideil.UI.DocsUrl`, {api}`Ideil.UI.RunDocs`

  From a definition's file to a hosted documentation page; the command.

: {api}`Ideil.UI.Infoview`, {api}`Ideil.UI.RunInfoview`

  The infoview as text and its state; its commands, mouse and keys.

: {api}`Ideil.UI.DeclStatus`, {api}`Ideil.UI.Chrome`, {api}`Ideil.UI.RunChrome`

  Declaration statuses and the kernel merge; the chrome's pure parts; presses on them and the
  symbols request.

: {api}`Ideil.UI.Outline`, {api}`Ideil.UI.OutlineLean`

  Syntactic outlines for files without an engine, and for Lean before the engine answers.

: {api}`Ideil.UI.Scratch`, {api}`Ideil.UI.RunScratch`

  The scratchpad's state and drawing; its reducer.

: {api}`Ideil.UI.RunDisk`, {api}`Ideil.UI.RunLang`, {api}`Ideil.UI.RunSplit`

  Files changed on disk, New File and Save As; Change Language Mode; the split editor and the pixel
  tab strip's scrolling.
