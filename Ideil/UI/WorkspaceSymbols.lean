/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Go to Symbol in Workspace: the request and its answer

The records that the reducer and the engine bridge exchange for the workspace symbol search of VS
Code. This is `#` in quick open, *Go to Symbol in Workspace…*:

* The reducer puts a `WsRequest` in `State.wsSymReq?` when the query changes
  (`Ideil.UI.RunSymbols`).
* The bridge answers it off the main thread. On the external engine, the answer comes from
  `workspace/symbol` of the language server. Otherwise, it comes from the `.ilean` files of the
  built modules (`Ideil.Project.WorkspaceSymbols`). It is merged with the outlines of the open
  documents (`WsLive`).
* The bridge gives back a `WsAnswer` through `EngineUpdate.wsSymbols`.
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
  /-- It increases with each request, and the answer carries it. -/
  id : Nat
  /-- The workspace root. -/
  root : System.FilePath
  /-- The query as typed (without quick open's `#`). -/
  query : String
  /-- True if this is the first request after the picker opened. Then the index examines the built
  modules again. -/
  refresh : Bool := false
  /-- The open documents whose outline replaces the declarations of their file in the index. -/
  live : Array WsLive := #[]
  /-- The open Lean documents with unsaved changes. The rows of their files in the index are marked
  as edited after their build. -/
  edited : Array System.FilePath := #[]
deriving Repr, BEq, Inhabited

/-- One declaration found. -/
structure WsRow where
  /-- Its name, as the language server shows it. -/
  name : String
  /-- Its source file. -/
  path : System.FilePath
  /-- Shown on the right of the row: the file relative to the workspace, or the module of the
  package or of the toolchain. VS Code shows the relative path of the file of the symbol. -/
  detail : String
  /-- 0-based line of the name. -/
  line : Nat
  /-- The column of the name: UTF-16 code units when `utf16` (the `.ilean` files, the server),
  otherwise codepoints (a live outline). -/
  col : Nat
  /-- True if `col` counts UTF-16 code units. -/
  utf16 : Bool := true
  /-- True if the file is opened read-only (a file of a package or of the toolchain). -/
  readOnly : Bool := false
deriving Repr, BEq, Inhabited

/-- The bridge's answer to a `WsRequest`. -/
structure WsAnswer where
  /-- The request's `id`. -/
  id : Nat
  /-- The declarations found, best first. -/
  rows : Array WsRow := #[]
  /-- The own source modules of the workspace that are not built (their declarations are missing).
  The value is 0 when the language server answered. -/
  unbuilt : Nat := 0
  /-- Built modules and declarations indexed (0 when the language server answered). -/
  modules : Nat := 0
  /-- Declarations indexed. -/
  symbols : Nat := 0
  /-- How long the read of the index took, when this request read it (ms). -/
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
