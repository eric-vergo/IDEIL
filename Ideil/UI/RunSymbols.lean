/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunNav
import Ideil.UI.Debounce
import Ideil.UI.FileTree

/-!
# Go to Symbol in Workspace

VS Code's workspace symbol search (its `workbench.action.showAllSymbols`, Cmd-T on macOS): quick
open with the `#` prefix lists the declarations of the whole workspace whose names match the query,
best first, each with its file relative to the workspace; Enter opens the declaration at its name,
Esc closes the picker where it was.

* `Command.workspaceSymbols` opens quick open with `#` (`openWorkspaceSymbols`); typing `#` in
  quick open does the same.
* `wsSync`, run after every key the open picker takes (`Update.dispatchKey`), puts a
  `WsRequest` for the query in `State.wsSymReq?` when it changed. The first one of an opening asks
  the index to look at the built modules again (`WsRequest.refresh`); every one carries the open
  Lean documents' outlines (`wsLive`), which take the place of their files' declarations in the
  built modules' index, as Lean's server takes an open file's own information over its `.ilean`.
* The engine bridge answers off the main thread (`Ideil.UI.EngineBridge.Symbols`): the external
  engine from its server's `workspace/symbol`, the other engines from the built modules'
  `.ilean` files. The answer becomes the picker's rows (`QuickPickState.withWsAnswer`): VS Code
  scores the server's answer with its own fuzzy scorer and sorts it by that score and then by name,
  and so does the picker (`QuickPick.wsRank`, `FuzzyScore`), filtering the rows it has while the
  next answer comes. A query of several words asks the server for the first; the others match the
  row's file (`FuzzyScore.serverQuery`, `symbolScore?`). Above the rows a row
  names the workspace's modules that are not built (their declarations are missing), or why the
  server gives no answer.
* Enter (`openSymbol`) goes to the declaration's name, as a definition jump does (Go Back
  returns): a column the `.ilean` files or the server give in UTF-16 code units is converted with
  the line's text (the open tab's, else the file's on disk through `AppJob.symbolAt`).
-/

namespace Ideil.UI

open Ideil.Core

namespace State

/-- The declarations of an outline (preorder with depth) with their full names: a declaration's
name below its enclosing namespaces (a `_root_.` name without them), as (full name, line, column
of the name). Sections add nothing. -/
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

/-- The open picker lists workspace symbols for a query not asked for yet: ask
(`State.wsSymReq?`, a new id; the first request of an opening refreshes the index). A query is
asked `QuickPick.wsDelayMs` after the last key that changed it (`QuickPickState.wsPending`); the
empty query, which only starts the index's refresh, is asked at once. Run after every key and on
every tick. -/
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

/-- Go to Symbol in Workspace…: quick open with `#`, the index asked for at once (it is read in
the background while the query is typed). -/
def openWorkspaceSymbols (s : State) : State :=
  (s.openQuickPick .files true "#").wsSync

/-- Open the workspace symbol on 0-based `line` of `p`, its name at column `col` (UTF-16 code
units when `utf16`), as a definition jump. -/
def openSymbol (s : State) (p : System.FilePath) (line col : Nat) (utf16 readOnly : Bool) :
    State × Array Cmd :=
  let go (c : Nat) := s.gotoLocation { path := p, selection := (⟨line, c⟩, ⟨line, c⟩), readOnly }
  if !utf16 then go col else
  match s.allDocs.find? (·.doc.path == p) with
  | some d => go (Text.colOfUtf16 (d.buf.lines[line]?.getD "") col)
  | none => (s, #[.io (.symbolAt p line col readOnly)])

/-- `AppMsg.symbolTarget`: the declaration's position, its column read from the file. -/
def symbolTargetMsg (s : State) (p : System.FilePath) (pos : Pos) (readOnly : Bool) :
    State × Array Cmd :=
  s.gotoLocation { path := p, selection := (pos, pos), readOnly }

end State

namespace RunSymbols

/-- Go to Symbol in Workspace…; `none`: not ours. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .workspaceSymbols => some (s.openWorkspaceSymbols, #[])
  | _ => none

end RunSymbols

end Ideil.UI
