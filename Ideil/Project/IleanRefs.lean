/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Ilean
import Ideil.Project.Workspace
import Ideil.Project.ConfigDir
import Ideil.Rt.IO
import Ideil.Engine.Types
import Ideil.UI.Nav

/-!
# Find All References across the built modules

The engine answers Find All References for the open file from its own elaboration. The uses in the
other files come from the `.ilean` files of the built modules (`Ideil.Project.Ilean`), as the
language server of Lean answers them. `find` does these steps:

1. It changes the definition of the identifier into the `.ilean` identifier. The definition is the
   Go to Definition answer of the engine at the same position.
2. It looks for the uses of the identifier in the built modules of the workspace.
3. It returns them as the rows of the References tab (`UIProjectRefs`).

The identifier comes from these rules:

* For a definition in a different module, it is a declaration of the `.ilean` of that module.
  Its name starts on the line of the definition, nearest to its column.
* For a definition in the open file, it is a declaration of the `.ilean` of the file. The text at
  the definition names it (its full name ends with that text). It is on the same line, or on the
  nearest line when the file changed after its build.

A local variable, a constant of the toolchain, or a file that was never built gives no identifier.
Then `indexed` stays false, and the caller counts the other files by text instead.

These modules are read:

* for a declaration of the package of the workspace itself, the modules of that package (no
  package imports the workspace);
* for a declaration of a package, the modules of the workspace and of each package.

The module of the open file itself is not included, because the live answer of the engine
replaces it.
-/

namespace Ideil.Project.IleanRefs

open Lean Lean.Lsp System Ideil.Core Ideil.UI
open Ideil.Project (Ilean.ModuleFile)

/-- `p` after `realPath` (itself when it cannot be resolved). -/
def real (p : FilePath) : IO FilePath := do
  return (← Ideil.Project.ConfigDir.canonical p.toString : String)

/-- The lines of `p` (lossy UTF-8, `#[]` when it cannot be read), without their `\r`. -/
def readLines (p : FilePath) : IO (Array String) := do
  let b ← try Ideil.Rt.IO.readBytes p catch _ => return #[]
  let t := Ideil.Rt.IO.decodeLossy b
  return (t.splitOn "\n").toArray.map fun l => (l.dropSuffix "\r").toString

/-- The built module whose source is `path` (compared after `realPath`). -/
def moduleOfSource? (mods : Array Ilean.ModuleFile) (path : FilePath) :
    IO (Option Ilean.ModuleFile) := do
  if let some m := mods.find? (·.source == path) then return some m
  let want ← real path
  for m in mods do
    let src ← m.findSource
    if src.toString.isEmpty then continue
    if src == path || (← real src) == want then return some m
  return none

/-- True if `name` is `short` or ends with `.short` (a declaration named `short` inside namespaces).
-/
def nameEndsWith (name short : String) : Bool :=
  !short.isEmpty && (name == short || name.endsWith ("." ++ short))

/-- The declaration of `i` (the `.ilean` of the open file) for which a definition named `short` at
`line` stands. It is the same name on the same line. Else (`moved`: the file changed after its
build), it is the nearest line with that name. -/
def localDecl? (i : Lean.Server.Ilean) (short : String) (line : Nat) (moved : Bool) :
    Option Ilean.Decl :=
  let cands := (Ilean.decls i).filter (nameEndsWith ·.name short)
  match cands.find? (·.selection.start.line == line) with
  | some d => some d
  | none =>
    if !moved then none else
    let dist (d : Ilean.Decl) : Nat :=
      let l := d.selection.start.line
      if l ≥ line then l - line else line - l
    cands.foldl (init := none) fun best d =>
      match best with
      | some b => if dist d < dist b then some d else some b
      | none => some d

/-- The `.ilean` identifier that definition `loc` stands for, with the module that defines it
(see the module docstring), in the workspace at `root`. `doc?` is the open file's module and
`docLines` its current text. -/
def identOf? (root : FilePath) (doc? : Option Ilean.ModuleFile)
    (docLines : Array String) (loc : Engine.Location) :
    IO (Option (RefIdent × Ilean.ModuleFile)) := do
  let line := loc.selection.start.line
  match loc.module? with
  | some m =>
    let some f ← Ilean.moduleFile? root m | return none
    let i ← try Ilean.load f catch _ => return none
    let text := (← readLines (← f.findSource))[line]?.getD ""
    let some d := Ilean.declAt? i line (Ilean.utf16OfCol text loc.selection.start.col)
      | return none
    return some (.const f.module.toString d.name, f)
  | none =>
    let some f := doc? | return none
    let i ← try Ilean.load f catch _ => return none
    let text := docLines[line]?.getD ""
    let short := String.ofList ((text.toList.drop loc.selection.start.col).take
      (loc.selection.stop.col - min loc.selection.stop.col loc.selection.start.col))
    if loc.selection.stop.line != line then return none
    let moved ← Ilean.isStale f
    let some d := localDecl? i short line moved | return none
    return some (.const f.module.toString d.name, f)

/-- The rows of `uses`, grouped by file in the order of files of `uses`, sorted by path. IDEiL reads
the text of each file one time, for the line and the codepoint column. -/
def rowsOf (uses : Array Ilean.Use) : IO (Array UIRefRow) := do
  let mut byFile : Array (Ilean.ModuleFile × Array Ilean.Use) := #[]
  for u in uses do
    match byFile.findIdx? (·.1.ilean == u.file.ilean) with
    | some k => byFile := byFile.modify k fun (f, us) => (f, us.push u)
    | none => byFile := byFile.push (u.file, #[u])
  let sorted := byFile.qsort (·.1.source.toString < ·.1.source.toString)
  let mut out := #[]
  for (f, us) in sorted do
    let src ← f.findSource
    if src.toString.isEmpty then continue
    let lines ← readLines src
    let stale ← Ilean.isStale f
    let mut seen : Array (Nat × Nat) := #[]
    for u in us do
      let l := u.range.start.line
      let key := (l, u.range.start.character)
      if seen.contains key then continue
      seen := seen.push key
      let text := lines[l]?.getD ""
      out := out.push
        { path := src, pos := ⟨l, Ilean.colOfUtf16 text u.range.start.character⟩, text,
          stale, readOnly := !f.package.isEmpty }
  return out

/-- The identifier for which a declaration of the open file stands. IDEiL finds it from the in-file
references `inFile` of the engine. When the declaration is defined there, one of them is its
name. The result is the first range whose text names a declaration of the `.ilean` of the file on
its line. If the file changed after its build, any line counts. Go to Definition answers nothing on
the name of a declaration itself, so IDEiL finds the declaration under the cursor in this way. -/
def identInFile? (doc : Ilean.ModuleFile) (docLines : Array String) (inFile : Array Engine.Range) :
    IO (Option (RefIdent × Ilean.ModuleFile)) := do
  let i ← try Ilean.load doc catch _ => return none
  let moved ← Ilean.isStale doc
  for r in inFile do
    if r.start.line != r.stop.line then continue
    let text := docLines[r.start.line]?.getD ""
    let short := String.ofList ((text.toList.drop r.start.col).take (r.stop.col - min r.stop.col
      r.start.col))
    if let some d := localDecl? i short r.start.line moved then
      return some (.const doc.module.toString d.name, doc)
  return none

/-- The references outside the open file `docPath` (current text `docLines`) of an identifier, read
from the built modules of the workspace around `docPath`. The identifier is the one whose
definition is `loc?` (the Go to Definition answer of the engine at the cursor). Else, it is the
declaration of the open file among `inFile` (the in-file references of the engine). The result has
`indexed = false` when there is no workspace, no built module of it, or no `.ilean` identifier. -/
def find (docPath : FilePath) (docLines : Array String) (loc? : Option Engine.Location)
    (inFile : Array Engine.Range := #[]) : IO UIProjectRefs := do
  if loc?.isNone && inFile.isEmpty then return {}
  let some ws ← Project.find? docPath | return {}
  let own ← Ilean.modules ws.root (withPackages := false)
  if own.isEmpty then return {}
  let abs ← Project.absolutize docPath
  let doc? ← moduleOfSource? own abs
  let viaDef ← match loc? with
    | some loc => identOf? ws.root doc? docLines loc
    | none => pure none
  let found ← match viaDef, doc? with
    | some x, _ => pure (some x)
    | none, some d => identInFile? d docLines inFile
    | none, none => pure none
  let some (id, home) := found | return {}
  -- no package imports the workspace: a declaration of its own is used in its modules only
  let scope ← if home.package.isEmpty then pure own else Ilean.modules ws.root
  let scope := match doc? with
    | some d => scope.filter (·.ilean != d.ilean)
    | none => scope
  let uses ← Ilean.usesOf scope id
  let rows ← rowsOf uses
  let unbuilt := (← Ilean.unbuilt ws.root own).size
  let name := match id with | .const _ n => n | .fvar _ n => n
  return { indexed := true, name, rows, unbuilt }

end Ideil.Project.IleanRefs
