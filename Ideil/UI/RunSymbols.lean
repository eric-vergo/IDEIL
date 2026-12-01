/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunNav
import Ideil.UI.Debounce
import Ideil.UI.FileTree

/-!
# Go to Symbol in Workspace

The workspace symbol search of VS Code (its `workbench.action.showAllSymbols`, Cmd-T on macOS).
Quick open with the `#` prefix lists the declarations of the whole workspace whose names match the
query, best first. Each has its file relative to the workspace. Enter opens the declaration at its
name, and Esc closes the picker where it was.

* `Command.workspaceSymbols` opens quick open with `#` (`openWorkspaceSymbols`). A typed `#` in
  quick open does the same.
* `wsSync` runs after each key that the open picker takes (`Update.dispatchKey`). When the query
  changed, it puts a `WsRequest` for it in `State.wsSymReq?`. The first request after the picker
  opens asks the index to examine the built modules again (`WsRequest.refresh`).
* Each request carries the outlines of the open Lean documents (`wsLive`). These take the place of
  the declarations of their files in the index of the built modules. The Lean server also prefers
  the own information of an open file over its `.ilean`.
* The engine bridge answers off the main thread (`Ideil.UI.EngineBridge.Symbols`). The external
  engine answers from `workspace/symbol` of its server, and the other engines from the `.ilean`
  files of the built modules.
* The answer becomes the rows of the picker (`QuickPickState.withWsAnswer`). VS Code scores the
  answer of the server with its own fuzzy scorer, and sorts it by that score and then by name. The
  picker does the same (`QuickPick.wsRank`, `FuzzyScore`), and filters the rows that it has until
  the next answer comes.
* A query of more than one word asks the server for the first word. The other words match the file
  of the row (`FuzzyScore.serverQuery`, `symbolScore?`).
* A row above the rows names the modules of the workspace that are not built, because their
  declarations are missing. Or it tells why the server gives no answer.
* Enter (`openSymbol`) goes to the name of the declaration, as a definition jump does (Go Back
  returns). The `.ilean` files or the server can give a column in UTF-16 code units. IDEiL converts
  it with the text of the line: the text of the open tab, or otherwise of the file on disk through
  `AppJob.symbolAt`.
-/

namespace Ideil.UI

open Ideil.Core

namespace State

/-- The declarations of an outline (preorder with depth) with their full names, as (full name, line,
column of the name). The full name is the name of a declaration below the namespaces around it (a
`_root_.` name without them). Sections add nothing. -/
def liveDecls (syms : Array UISymbol) : Array (String × Nat × Nat) := Id.run do
  let mut stack : Array (Nat × String) := #[]
  let mut out := #[]
  for x in syms do
    stack := stack.filter (·.1 < x.depth)
    if x.kind == "namespace" then
      stack := stack.push (x.depth, x.name)
    else if x.kind == "declaration" then
      let name :=
        if x.name.startsWith "_root_." then (x.name.drop 7).toString
        else ".".intercalate ((stack.map (·.2)).push x.name).toList
      out := out.push (name, x.selection.1.line, x.selection.1.col)
  return out

/-- The open Lean documents with an outline, for the search (`WsRequest.live`). -/
def wsLive (s : State) : Array WsLive :=
  s.allDocs.filterMap fun d =>
    if d.kind != .text || d.lang != .lean || d.symbols.isEmpty || d.isUntitled then none
    else some { path := d.doc.path, decls := liveDecls d.symbols }

/-- The open picker lists workspace symbols for a query that was not asked for yet. This asks for it
(`State.wsSymReq?`, a new id). The first request after the picker opens refreshes the index.

* A query is asked `QuickPick.wsDelayMs` after the last key that changed it
  (`QuickPickState.wsPending`).
* The empty query, which only starts the refresh of the index, is asked at once.

This runs after each key and on each tick. -/
def wsSync (s : State) : State :=
  match s.overlay with
  | some (.quickPick q) =>
    if q.effMode != .wsSymbols then s else
    -- the language server is asked for the first word of a query of several (VS Code)
    let query := FuzzyScore.serverQuery q.filterText
    let isAsked := q.wsAsked.any (·.2 == query)
    let act :=
      if query.isEmpty && !isAsked then Debounce.Action.save else
      Debounce.decide isAsked q.wsPending query s.nowMs QuickPick.wsDelayMs false
    match act with
    | .idle => s
    | .clearPending => { s with overlay := some (.quickPick { q with wsPending := none }) }
    | .wait p => { s with overlay := some (.quickPick { q with wsPending := some p }) }
    | .save =>
    let q := { q with wsPending := none }
    let id := (s.wsSymReq?.map (·.id)).getD 0 + 1
    let edited := (s.allDocs.filter fun d => d.lang == .lean && d.doc.dirty).map (·.doc.path)
    let req : WsRequest :=
      { id, root := s.tree.rootOrCwd, query, refresh := q.wsGot == 0, live := s.wsLive, edited }
    { s with wsSymReq? := some req,
             overlay := some (.quickPick { q with wsAsked := some (id, query) }) }
  | _ => s

/-- Go to Symbol in Workspace…: quick open with `#`. The index is asked for at once, so IDEiL reads
it in the background when the user types the query. -/
def openWorkspaceSymbols (s : State) : State :=
  (s.openQuickPick .files true "#").wsSync

/-- Opens the workspace symbol on 0-based `line` of `p`, with its name at column `col` (UTF-16 code
units when `utf16`), as a definition jump. -/
def openSymbol (s : State) (p : System.FilePath) (line col : Nat) (utf16 readOnly : Bool) :
    State × Array Cmd :=
  let go (c : Nat) := s.gotoLocation { path := p, selection := (⟨line, c⟩, ⟨line, c⟩), readOnly }
  if !utf16 then go col else
  match s.allDocs.find? (·.doc.path == p) with
  | some d => go (Text.colOfUtf16 (d.buf.lines[line]?.getD "") col)
  | none => (s, #[.io (.symbolAt p line col readOnly)])

/-- `AppMsg.symbolTarget`: the position of the declaration, with its column read from the file. -/
def symbolTargetMsg (s : State) (p : System.FilePath) (pos : Pos) (readOnly : Bool) :
    State × Array Cmd :=
  s.gotoLocation { path := p, selection := (pos, pos), readOnly }

end State

namespace RunSymbols

/-- Go to Symbol in Workspace…, or `none` if the command is not of this family. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .workspaceSymbols => some (s.openWorkspaceSymbols, #[])
  | _ => none

end RunSymbols

end Ideil.UI
