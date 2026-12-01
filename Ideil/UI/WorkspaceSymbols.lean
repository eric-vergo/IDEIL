/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Go to Symbol in Workspace: the request and its answer

The records the reducer and the engine bridge exchange for VS Code's workspace symbol search
(`#` in quick open, *Go to Symbol in Workspace…*): the reducer puts a `WsRequest` in
`State.wsSymReq?` whenever the query changes (`Ideil.UI.RunSymbols`); the bridge answers it off the
main thread, from the language server's `workspace/symbol` on the external engine or from the
built modules' `.ilean` files (`Ideil.Project.WorkspaceSymbols`), merged with the open documents'
outlines (`WsLive`), and hands back a `WsAnswer` through `EngineUpdate.wsSymbols`.
-/

namespace Ideil.UI

open Ideil.Core

/-- The declarations of an open document's live outline, for the search: (full name, 0-based
line, codepoint column of the name). Its file's declarations in the built modules' index are left
out of the answer. -/
structure WsLive where
  /-- The document's path. -/
  path : System.FilePath
  /-- Its declarations. -/
  decls : Array (String × Nat × Nat)
deriving Repr, BEq, Inhabited

/-- A workspace symbol search (`State.wsSymReq?`). -/
structure WsRequest where
  /-- Increases with every request; the answer carries it. -/
  id : Nat
  /-- The workspace root. -/
  root : System.FilePath
  /-- The query as typed (without quick open's `#`). -/
  query : String
  /-- The first request since the picker opened: the index looks at the built modules again. -/
  refresh : Bool := false
  /-- The open documents whose outline replaces the index's declarations of their file. -/
  live : Array WsLive := #[]
  /-- The open Lean documents with unsaved changes: the index's rows of their files are marked as
  edited since their build. -/
  edited : Array System.FilePath := #[]
deriving Repr, BEq, Inhabited

/-- One declaration found. -/
structure WsRow where
  /-- Its name, as the language server shows it. -/
  name : String
  /-- Its source file. -/
  path : System.FilePath
  /-- Shown on the right of the row: the file relative to the workspace, or the package's or the
  toolchain's module (VS Code shows the relative path of the symbol's file). -/
  detail : String
  /-- 0-based line of the name. -/
  line : Nat
  /-- Column of the name: UTF-16 code units when `utf16` (the `.ilean` files', the server's), else
  codepoints (a live outline's). -/
  col : Nat
  /-- `col` counts UTF-16 code units. -/
  utf16 : Bool := true
  /-- Opened read-only (a package's or the toolchain's file). -/
  readOnly : Bool := false
deriving Repr, BEq, Inhabited

/-- The bridge's answer to a `WsRequest`. -/
structure WsAnswer where
  /-- The request's `id`. -/
  id : Nat
  /-- The declarations found, best first. -/
  rows : Array WsRow := #[]
  /-- The workspace's own source modules that are not built (their declarations are missing);
  0 when the language server answered. -/
  unbuilt : Nat := 0
  /-- Built modules and declarations indexed (0 when the language server answered). -/
  modules : Nat := 0
  /-- Declarations indexed. -/
  symbols : Nat := 0
  /-- How long reading the index took when this request read it (ms). -/
  loadMs? : Option Nat := none
  /-- How long the query took (ms). -/
  queryMs : Nat := 0
  /-- Why there is no answer (the engine's server lacks the request). -/
  message? : Option String := none
deriving Repr, BEq, Inhabited

namespace WsAnswer

/-- The missing-modules row: `12 modules not built: their symbols are missing`. -/
def unbuiltText (n : Nat) : String :=
  if n == 1 then "1 module not built: its symbols are missing"
  else s!"{n} modules not built: their symbols are missing"

end WsAnswer

end Ideil.UI
