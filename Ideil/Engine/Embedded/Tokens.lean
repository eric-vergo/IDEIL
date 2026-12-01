/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import Lean.Server.FileWorker.SemanticHighlighting
import Ideil.Engine.Embedded.Requests

/-!
# Embedded engine: semantic tokens

`semanticTokens` runs the `computeSemanticTokens` of the toolchain on the finished commands. It
decodes the LSP delta encoding (UTF-16 units) into codepoint `Token`s. It never waits for the
elaboration. During the elaboration of the current version, it uses the finished prefix. After the
version is fully reported, it uses all commands (as `finishedSnaps` does for navigation).
-/

namespace Ideil.Engine.Embedded

open Lean Lean.Server RequestM

/-- The finished commands, and a flag that is true if they are all of the commands. -/
def finishedSnapsWithComplete (st : State) (d : DocState) :
    RequestM (List Snapshots.Snapshot × Bool) := do
  let doc ← readDoc
  let r ← st.report.get
  if r.done && r.gen == d.gen then
    return ((← IO.wait doc.cmdSnaps.waitAll.task).1, true)
  else
    let (snaps, _, complete) ← doc.cmdSnaps.getFinishedPrefix
    return (snaps, complete)

/-- The token kind of an LSP semantic token type name. -/
def tokenKindOfName : String → TokenKind
  | "keyword" => .keyword
  | "variable" => .variable
  | "property" => .property
  | "function" => .function
  | "leanSorryLike" => .sorryLike
  | _ => .other

/-- Decodes LSP semantic token data into codepoint tokens. The data is in groups of five: delta
line, delta start, length, type and modifiers, with positions in UTF-16 units. -/
def decodeTokens (text : FileMap) (data : Array Nat) : Array Token := Id.run do
  let mut out : Array Token := #[]
  let mut line := 0
  let mut char := 0
  let mut i := 0
  while i + 4 < data.size do
    let dLine := data[i]!
    let dStart := data[i + 1]!
    let len := data[i + 2]!
    let ty := data[i + 3]!
    i := i + 5
    if dLine > 0 then
      line := line + dLine
      char := dStart
    else
      char := char + dStart
    let start := Pos.ofLsp text ⟨line, char⟩
    let stop := Pos.ofLsp text ⟨line, char + len⟩
    let kind := tokenKindOfName (Lsp.SemanticTokenType.names[ty]?.getD "")
    out := out.push { line := start.line, col := start.col, len := stop.col - start.col, kind }
  return out

/-- Semantic tokens of the finished commands of the current version. -/
def semanticTokens (st : State) : IO (Option Tokens) := do
  let r ← runRequest st (timeoutMs := st.goalTimeoutMs) fun d => RequestM.asTask do
    let (snaps, complete) ← finishedSnapsWithComplete st d
    let res ← FileWorker.computeSemanticTokens (← readDoc) 0 none snaps
    let covered := match snaps.getLast? with
      | some s => (d.dmeta.text.toPosition s.endPos).line - 1
      | none => 0
    return (res, covered, complete)
  let some (res, coveredThroughLine, complete) := r | return none
  let some d ← st.doc.get | return none
  return some { tokens := decodeTokens d.dmeta.text res.data, version := d.dmeta.version,
                coveredThroughLine, complete }

end Ideil.Engine.Embedded
