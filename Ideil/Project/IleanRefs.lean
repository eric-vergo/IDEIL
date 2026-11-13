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

The engine answers Find All References for the open file from its own elaboration; the other
files' uses come from the built modules' `.ilean` files (`Ideil.Project.Ilean`), as Lean's
language server answers them. `find` turns the identifier's definition (the engine's Go to
Definition answer at the same position) into the `.ilean` identifier, looks for its uses in the
workspace's built modules and returns them as the References tab's rows (`UIProjectRefs`).

The identifier: for a definition in another module, the declaration of that module's `.ilean`
whose name starts on the definition's line (nearest to its column); for one in the open file,
the declaration of the file's own `.ilean` named by the text at the definition (its full name ends
with it), on the same line, or the nearest line when the file changed since its build. A local
variable, a constant of the toolchain or a file that was never built give no identifier:
`indexed` stays false and the caller counts the other files by text instead.

Which modules are read: for a declaration of the workspace's own package, the package's modules
(no package imports the workspace); for a declaration of a package, the workspace's and every
package's. The open file's own module is left out: the engine's live answer replaces it.
-/

namespace Ideil.Project.IleanRefs

open Lean Lean.Lsp System Ideil.Core Ideil.UI
open Ideil.Project (Ilean.ModuleFile)

/-- `p` after `realPath` (itself when it cannot be resolved). -/
def real (p : FilePath) : IO FilePath := do
  return (← Ideil.Project.ConfigDir.canonical p.toString : String)

/-- The lines of `p` (lossy UTF-8; `#[]` when it is unreadable), without their `\r`. -/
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

/-- `name` is `short` or ends with `.short` (a declaration named `short` inside namespaces). -/
def nameEndsWith (name short : String) : Bool :=
  !short.isEmpty && (name == short || name.endsWith ("." ++ short))

/-- The declaration of `i` (the `.ilean` of the open file) that a definition named `short` at
`line` stands for: the same name on the same line, else (`moved`: the file changed since its
build) the nearest line with that name. -/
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

/-- The rows of `uses` (grouped by file in `uses`' order of files, sorted by path): each file's
text is read once for the line and the codepoint column. -/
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

/-- The identifier a declaration of the open file stands for, found from the engine's in-file
references `inFile` (one of them is the declaration's name when it is defined there): the first
range whose text names a declaration of the file's `.ilean` on its line (any line when the file
changed since its build). Go to Definition answers nothing on a declaration's own name, so this is
how the declaration under the cursor is found. -/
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

/-- The references outside the open file `docPath` (current text `docLines`) of the identifier
whose definition is `loc?` (the engine's Go to Definition answer at the cursor), else of the
declaration of the open file among `inFile` (the engine's in-file references), read from the
built modules of the workspace around `docPath`. `indexed = false` when there is no workspace, no
built module of it, or no `.ilean` identifier. -/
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
