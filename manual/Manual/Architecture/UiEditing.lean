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

This chapter is about the features of the editor itself:

* text search
* moves through diagnostics, and back again
* the requests that go to the engine: definitions, hovers, completion, references, rename, code
  actions, documentation
* the infoview and the status of each declaration
* outlines and breadcrumbs, and the scratchpad
* files that change on disk, and the split editor.

Each feature is a small pure module of state and helpers, and the reducer code in a `Run` module
({ref "arch-ui-arrangement"}[How the Modules Are Arranged]). The {ref "editing"}[Editing],
{ref "search"}[Search] and {ref "lean"}[Lean] chapters of the User Guide describe them from the
side of the user.

# The Find Bar
%%%
tag := "arch-ui-editing-find"
%%%

{name}`Ideil.UI.FindState` holds the bar: the query and replacement fields with their cursors, the
field that has the focus, the matches and the current match. A {name}`Ideil.UI.SearchQuery` is the
query as data. It holds these items:

* the text
* a forced match case, or `none` for *smart case*. Smart case is case-insensitive, unless the query
  has an upper-case letter.
* whole words
* if it is a regular expression.

{name}`Ideil.UI.Find.search` finds the matches, line by line. For patterns, it uses the
{ref "arch-regex"}[regular-expression engine]. The search of the full project uses the same type and
the same function. Thus the bar and Find in Files always agree on what matches.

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

IDEiL calculates the matches again after each event that can change them (`findRefresh`: an edit,
an undo, a tab switch). The visible matches are a decoration layer of the editor rows. Replace All
is one undo step. The bar is one of the two surfaces that IDEiL draws from a *view model*. Thus the
bar of the terminal and the widget of the GUI cannot disagree on what they show
({ref "arch-ui-chrome-vm"}[View Models]).

# Diagnostics, Back and Forward
%%%
tag := "arch-ui-editing-nav"
%%%

F8 and Shift-F8 go to the next and the previous diagnostic by position from the caret. At the ends,
they wrap.

Each jump that leaves the current place first pushes the position of the caret onto a
{name}`Ideil.UI.NavStack`. Examples are go to line, go to definition, and an entry of the outline,
Problems or References. Go Back and Go Forward walk the stack like the history of a browser. Each
list holds at most a hundred places. The stack stores a path and a position. Thus Go Back can open
again a tab that was closed.

# Requests to the Engine
%%%
tag := "arch-ui-editing-requests"
%%%

Some features ask the engine something about the current text. These are go to definition, hover,
completion, references, rename and the symbols of the outline. Others are code actions,
documentation lookup and the scratchpad. The reducer cannot call the engine. Thus each such feature
uses one protocol:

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

A request is a {name}`Ideil.UI.NavRequest`. It has a new id, a {name}`Ideil.UI.NavKind`, the
position and the path. The kinds are hover, definition, completion, references, symbols, rename,
the audit, the hover of a goal, code actions, documentation, and a scratchpad command.

The bridge answers only the latest request. IDEiL drops an answer whose id is not the latest. Thus a
slow answer for an old position never opens a pop-up at a place where the user no longer is. The
answers wait in the inbox for the next tick, because they can have to give a command. Only a reducer
step can give a command. For example, a definition in a different file opens that file
({ref "arch-ui-state-engine"}[Engine Updates]).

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

Some requests are *automatic*:

* the symbols of the outline, one time for each text version
* the code actions at a caret that has rested
* completion after `.` or after the second character of a word
* in the GUI, the hover under a resting pointer.

An automatic request never replaces a pending request that the user asked for. It never goes out
while a completion is pending. It waits for a free slot. When the engine cannot answer one (an
older Lean server without the request), the bridge answers it empty, without a message for an
automatic request.

: Completion ({name}`Ideil.UI.CompletionState`)

  The items of the engine, already ranked, are filtered on the client while the user types. The
  prefix goes from the start of the identifier component under the caret to the caret. Items whose
  label starts with the prefix come first, then the other fuzzy matches, each group in the order of
  the engine. An accept replaces the prefix (or the replacement range of the item itself) with the
  text of the item.

  Enter on a popup that the user did not navigate, whose selection is exactly the typed word,
  inserts a newline, as VS Code does.

: Hover ({name}`Ideil.UI.HoverState`)

  The signature, then the docstring, wrapped into a box below the row of the anchor (above it when
  there is no space). It has a *Go to Definition* row when the definition is known. Any key, edit or
  press closes it. The wheel scrolls a box whose text was cut.

: References and rename

  References fill the References tab of the panel. Rename asks for the new name in an input prompt.
  Its Enter runs the command again with the typed name
  ({name Ideil.UI.State.pickAccepted?}`State.pickAccepted?`). IDEiL applies the edits of the engine
  to each open document, as one undo step each.

: Code actions

  Each edit increases the edit generation of the document. When the line of the caret and the
  generation have rested for 300 ms, an automatic request asks for the actions there. IDEiL stores
  the answer with the line and generation for which it was calculated. It shows the answer only
  while both are still those of the caret: a light bulb in the gutter and a status item. Quick Fix…
  lists the actions, preferred first. *Try exact? here* is an action without edits that asks the
  engine again at a `sorry`, where it runs `exact?`.

: Documentation ({name}`Ideil.UI.DocsUrl.docsUrl?`)

  The source file of the definition and the full name from the hover become a page of the hosted
  Mathlib documentation. A file of a Lake package or of the toolchain maps to the page of its
  module, with the name as the anchor. The own files of a project have no hosted page.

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

The infoview is the Lean infoview of VS Code as text. {name}`Ideil.UI.Infoview.render` lays out one
row of exactly the width of the pane for each screen row. It shows these parts:

* a title: the file and position, and `pinned` or `(updating…)` when the goals are older than the
  text
* *Tactic state*: one collapsible block for each goal, with its hypotheses and the target
* *Expected type*
* *Messages*: the diagnostics that cover the line of the caret
* *All messages*: the full file, collapsed at first.

One builder makes the rows, their toggles, their jump targets and their spans for hovers. Thus a
press on a row always means the row that is drawn there. The state of the pane
({name}`Ideil.UI.Infoview.InfoviewState`) holds the goals, the pinned position, what is collapsed,
the scroll and the selection.

The goals are the own mirror of the user interface for the goal type of the engine. The text of
each hypothesis and target has tags for spans. Thus you can hover over a span (the engine answers
a goal hover for it), or follow it to its definition. You can pin the pane to a position, and then
the goals stop following the caret. The pane shows itself the first time that a document has
goals, unless the user toggled it for that document.

# Declaration Status
%%%
tag := "arch-ui-editing-decl"
%%%

The leading cell of the gutter shows one state for each declaration. The states are still
elaborating, has an error, uses `sorry`, has a warning, or was accepted. When a kernel check ran, it
also shows the verdict of the kernel ({ref "arch-kernel"}[Kernel Checks]).
{name}`Ideil.UI.UIDeclStatuses` is the mirror of the user interface for the statuses of the engine.
It keeps the line texts for which it was calculated.

IDEiL finds the mark of a line through a *stale-line index*. It finds a line moved by an insertion
or deletion at its new index. An edited line has no mark until the engine answers again. The same
index serves the semantic tokens ({ref "arch-ui-views-caches"}[Frame Caches]). IDEiL merges the
results of the kernel purely ({name}`Ideil.UI.KernelFacts`), so the unit tests check the merge
without a kernel.

# Outlines and Breadcrumbs
%%%
tag := "arch-ui-editing-outline"
%%%

The OUTLINE section of the side bar, the breadcrumbs and Go to Symbol show the symbols of a file.
For a Lean file, they come from the engine. But IDEiL shows a syntactic outline immediately, and
for tabs without an engine ({name}`Ideil.UI.Outline.leanSymbols`). It shows namespaces, sections,
and declarations after any doc comment, attributes and modifiers. It uses the kinds of the language
server, so that the icons agree when the answer of the engine replaces it.

Other languages have their own scanners ({name}`Ideil.UI.Outline.symbols`): Markdown headings, TOML
tables, Python, shell functions, YAML keys. {ref "arch-lang-outline"}[Outlines Without an Engine]
describes the scanners with the lexers.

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

The pure parts of the chrome are in {api}`Ideil.UI.Chrome`. These are the segments of the
breadcrumbs, the rows of the outline section, the indent guides and the items of the status bar.
{api}`Ideil.UI.RunChrome` asks for the symbols one time for each text version while the outline or
the breadcrumbs are shown. It also handles presses on those items.

For a file of more than 10,000 lines, a task calculates the syntactic outline, at most every 250 ms
while the text changes. IDEiL applies it when it arrives, because a scan of such a file takes longer
than a frame. For the same reason, a task also merges the outline of the engine for such a file with
the syntactic outline. The syntactic outline has the declarations that only the scanner finds. The
shown rows stay until it answers.

# The Scratchpad
%%%
tag := "arch-ui-editing-scratch"
%%%

The scratchpad is a panel tab that evaluates `#eval` and `#check` commands in the context of the
active file. The engine elaborates the typed text after the last command of the file, and answers
with its messages. {name}`Ideil.UI.ScratchState` holds the output rows, the input line and the
history. The history is capped, and the typed draft comes back after the newest entry.

The run is a navigation request of kind `scratch`. While the tab has the focus, it takes the keys.
It does not take a pass-through set, and each Ctrl chord that the input does not use. Thus Ctrl-R
still restarts the engine.

# Files Changed on Disk
%%%
tag := "arch-ui-editing-disk"
%%%

IDEiL compares each open tab, shown or not, with its file every two seconds. It also compares
immediately when the window gets the focus again, when the active tab changes, on Refresh, and
before a diff or an audit. The shell looks at the files
({name Ideil.UI.Cmd.checkDisk}`Cmd.checkDisk`,
{name}`Ideil.Rt.IO.observe`), and the reducer decides ({name}`Ideil.UI.RunDisk.decide`).

A tab can find that its path no longer holds the file recorded at load or save (by modification
time, device, inode and size). It can also find a file where the tab recorded none. Then:

* An unmodified tab is reloaded. The caret and scroll stay where the new text permits, and the undo
  history is dropped.
* A modified tab gets a one-line notice. *Revert File* then reloads it.
* If a reload fails, the tab keeps its text as unsaved changes, tells why one time, and sets
  {name Ideil.UI.EditorDoc.reloadFailed}`EditorDoc.reloadFailed`
  ({name}`Ideil.UI.RunDisk.failedDoc`).
  The tab keeps its record of the old file, so its save asks.
* A tab whose file is gone keeps its text as unsaved changes, and tells this.

Thus a diff or an audit never certifies text that is no longer on disk. The check mark of a tab
also never does. A reloaded tab that is not shown has a new text generation. Thus its mark is
"changed since its last check" until it is shown. A tab with unsaved changes has no positive mark.
IDEiL does not see a file replaced by a file with the same modification time, size and inode.

# The Split Editor
%%%
tag := "arch-ui-editing-split"
%%%

Two editor groups are next to each other. {ref "arch-ui-state-docs"}[Documents and Editor Groups]
explains that the focused group is always `docs` and `active`, and the other group waits in
`other?`. Thus the handlers do not see the split. The layout puts the rectangles of the other group
next to those of the focused group. A file is never open in the two groups: an open of the file
focuses the group that has it.

A press or the wheel in the other group focuses it, and handles the same event again there. A tab
dragged across goes to the other group. A group left without tabs closes.

# Testing
%%%
tag := "arch-ui-editing-tests"
%%%

Each feature has unit checks on its pure module. Examples are the match and smart case of the
search, the completion filter and the table of docs URLs. Others are the outline scanners and the
stale-line index. It also has reducer checks that run it through `update` with prepared engine
answers, also late and stale answers. The engine suite and the pty scenarios run the same features
against real engines.

# Modules
%%%
tag := "arch-ui-editing-modules"
%%%

: {api}`Ideil.UI.Find`, {api}`Ideil.UI.RunPanel`, {api}`Ideil.UI.Nav`

  The state and search of the find bar. The reducer of the find bar, the tabs of the panel, the
  navigation of diagnostics, and back and forward. The navigation stack, and the mirrors of the
  locations, symbols and edits of the engine.

: {api}`Ideil.UI.RunNav`, {api}`Ideil.UI.Completion`, {api}`Ideil.UI.Hover`,
  {api}`Ideil.UI.CodeActions`

  The reducer of the navigation that the engine supplies. The completion pop-up. The hover box.
  Code actions.

: {api}`Ideil.UI.DocsUrl`, {api}`Ideil.UI.RunDocs`

  From the file of a definition to a hosted documentation page. The command.

: {api}`Ideil.UI.Infoview`, {api}`Ideil.UI.RunInfoview`

  The infoview as text and its state. Its commands, mouse and keys.

: {api}`Ideil.UI.DeclStatus`, {api}`Ideil.UI.Chrome`, {api}`Ideil.UI.RunChrome`

  Declaration statuses and the kernel merge. The pure parts of the chrome. Presses on them, and the
  symbols request.

: {api}`Ideil.UI.Outline`, {api}`Ideil.UI.OutlineLean`

  Syntactic outlines for files without an engine, and for Lean before the engine answers.

: {api}`Ideil.UI.Scratch`, {api}`Ideil.UI.RunScratch`

  The state and drawing of the scratchpad. Its reducer.

: {api}`Ideil.UI.RunDisk`, {api}`Ideil.UI.RunLang`, {api}`Ideil.UI.RunEol`, {api}`Ideil.UI.RunSplit`

  Files changed on disk, New File and Save As. Change Language Mode. Change End of Line Sequence:
  the pick of LF and CRLF, and the dirty mark of a tab whose sequence is not its file's. One rule
  gives the dirty mark of each tab ({name}`Ideil.Core.Document.unsaved`): changed lines, a
  different sequence, or a file that Lean reads as a different text than the buffer. The split
  editor, and the scrolling of the pixel tab strip.
