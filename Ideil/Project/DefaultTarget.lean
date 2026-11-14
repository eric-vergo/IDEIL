/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Data.HashSet
import Lean.Elab.ParseImportsFast
import Ideil.Project.Workspace
import Ideil.Rt.IO
import Ideil.Project.Tree

/-!
# What a plain `lake build` builds

Build (F7) runs `lake build`, which builds the workspace's default targets: the libraries and
executables named by `defaultTargets` (`lakefile.toml`) or marked `@[default_target]`
(`lakefile.lean`), their root modules, the modules their globs match, and everything those import.
A module outside that set is not built by F7, so a message about it has to name
`lake build <Module>` instead (`Ideil.Project.notBuiltMessage`).

The lakefile is read, never run: `parseToml` and `parseLean` recognise the common forms (a library
or an executable with `roots`, `globs` or `root`; a library with neither has its own name as its
root). The import closure (`closure`) follows the root package's own source files only, reading
headers with Lean's own fast header parser (`Lean.parseImports'`, the one Lake uses). Anything
it cannot read gives `none` (`inDefault?`), and callers then name the explicit command, which is
right in every case.

## Main definitions

* `Pat`, `Pat.matches`: a root module or a glob of a default target.
* `parseToml`, `parseLean`, `patterns?`: the default targets' patterns of a lakefile.
* `closure`: the root package's modules a set of patterns reaches through imports.
* `inDefault?`: whether `lake build` builds a module.
-/

namespace Ideil.Project.DefaultTarget

open System

/-- A module pattern of a default target: a root module (`one`), or the modules below one (`sub`;
`self` when the module itself counts too, as for Lake's `andSubmodules`). -/
inductive Pat where
  /-- Exactly this module. -/
  | one (m : String)
  /-- The modules below `m`, and `m` itself when `self`. -/
  | sub (m : String) (self : Bool)
  deriving Repr, BEq, Inhabited

/-- Whether module `m` is matched by the pattern. -/
def Pat.matches (p : Pat) (m : String) : Bool :=
  match p with
  | .one r => r == m
  | .sub r self => (self && r == m) || m.startsWith (r ++ ".")

/-- `"Foo"` / `«Foo»` / `` `Foo `` without its quotes, guillemets and backtick. -/
def unquote (s : String) : String :=
  (((s.trimAscii.toString.replace "\"" "").replace "«" "").replace "»" "").replace "`" ""
    |>.trimAscii.toString

/-- The items of an array literal `[a, b]` / `#[a, b]` (already joined onto one line). -/
def arrayItems (v : String) : Array String :=
  let inner := ((v.trimAscii.toString.dropWhile (fun c => c == '#' || c == '[')).toString.takeWhile
    (· != ']')).toString
  ((inner.splitOn ",").map (·.trimAscii.toString)).filter (!·.isEmpty) |>.toArray

/-- A TOML glob string: `"A.*"` (`A` and below), `"A.+"` (below `A`), else exactly the module. -/
def tomlGlob (g : String) : Pat :=
  let g := unquote g
  if g.endsWith ".*" then .sub (g.dropEnd 2).toString true
  else if g.endsWith ".+" then .sub (g.dropEnd 2).toString false
  else .one g

/-- A target of a lakefile: its name and module patterns (`roots` / `globs` / `root`; `none` when
it states none: a library then has its own name as its root). -/
structure Target where
  /-- The target's name. -/
  name : String
  /-- Its patterns, when it states any. -/
  pats? : Option (Array Pat) := none
  deriving Repr, Inhabited

/-- The patterns of a target (a target that states none is its own root module). -/
def Target.pats (t : Target) : Array Pat := t.pats?.getD #[.one t.name]

/-- The text of a TOML or Lean lakefile with each array literal joined onto one line, comments
(`#` in TOML, `--` in Lean) dropped. -/
def joinedLines (text : String) (toml : Bool) : Array String := Id.run do
  let mut out := #[]
  let mut acc := ""
  let mut depth : Int := 0
  for l in text.splitOn "\n" do
    let l := if toml then ((l.splitOn "#").headD "") else ((l.splitOn "--").headD "")
    for c in l.toList do
      if c == '[' then depth := depth + 1
      else if c == ']' then depth := depth - 1
    acc := if acc.isEmpty then l else acc ++ " " ++ l.trimAscii.toString
    if depth ≤ 0 then
      out := out.push acc
      acc := ""
      depth := 0
  if !acc.isEmpty then out := out.push acc
  return out

/-- `key = value` / `key := value` on line `l`: the value when the key is `k`. -/
def valueOf? (l : String) (k : String) (sep : String) : Option String :=
  match l.splitOn sep with
  | key :: rest => if key.trimAscii.toString == k then some (sep.intercalate rest) else none
  | [] => none

/-- The default targets' patterns of a `lakefile.toml`: `defaultTargets = [...]`, each
`[[lean_lib]]` / `[[lean_exe]]` with `name`, `roots`, `globs`, `root`. `none` without
`defaultTargets` or when one of them is not a library or executable of the file. -/
def parseToml (text : String) : Option (Array Pat) := Id.run do
  let mut defaults : Option (Array String) := none
  let mut targets : Array Target := #[]
  let mut cur : Option Target := none
  let mut inTarget := false
  for l in joinedLines text true do
    let t := l.trimAscii.toString
    if t.startsWith "[" then
      if let some c := cur then targets := targets.push c
      cur := none
      inTarget := t == "[[lean_lib]]" || t == "[[lean_exe]]"
      if inTarget then cur := some { name := "" }
      continue
    if let some v := valueOf? t "defaultTargets" "=" then
      if !inTarget && cur.isNone then defaults := some ((arrayItems v).map unquote)
    if let some c := cur then
      if let some v := valueOf? t "name" "=" then cur := some { c with name := unquote v }
      else if let some v := valueOf? t "roots" "=" then
        let ps := (c.pats?.getD #[]) ++ (arrayItems v).map (.one ∘ unquote)
        cur := some { c with pats? := some ps }
      else if let some v := valueOf? t "root" "=" then
        cur := some { c with pats? := some ((c.pats?.getD #[]).push (.one (unquote v))) }
      else if let some v := valueOf? t "globs" "=" then
        cur := some { c with pats? := some ((c.pats?.getD #[]) ++ (arrayItems v).map tomlGlob) }
  if let some c := cur then targets := targets.push c
  let some ds := defaults | return none
  let mut out := #[]
  for d in ds do
    let some t := targets.find? (·.name == d) | return none
    out := out ++ t.pats
  return some out

/-- A Lean glob term: `` .submodules `A `` (below `A`), `` .andSubmodules `A `` (`A` and below),
`` .one `A `` or `` `A `` (exactly `A`). -/
def leanGlob (g : String) : Pat :=
  let g := g.trimAscii.toString
  let name := unquote ((g.splitOn " ").getLastD g)
  if g.startsWith ".submodules" || g.startsWith "Glob.submodules" then .sub name false
  else if g.startsWith ".andSubmodules" || g.startsWith "Glob.andSubmodules" then .sub name true
  else .one name

/-- The default targets' patterns of a `lakefile.lean`: every `lean_lib` / `lean_exe` declared
right after `@[default_target]`, with `roots := #[...]`, `globs := #[...]`, `root := ...` in its
`where` block (up to the next declaration). `none` when it marks no default target. -/
def parseLean (text : String) : Option (Array Pat) := Id.run do
  let ls := joinedLines text false
  let mut out := #[]
  let mut found := false
  let mut i := 0
  -- each step moves on by at least one line
  for _ in [0:ls.size] do
    if i ≥ ls.size then break
    let t := (ls[i]?.getD "").trimAscii.toString
    let mut next := i + 1
    if t.startsWith "@[default_target]" then
      -- the declaration: on the same line after the attribute, or on the next line
      let rest := (t.drop "@[default_target]".length).trimAscii.toString
      let (decl, j) := if rest.isEmpty then ((ls[i+1]?.getD "").trimAscii.toString, i + 2)
        else (rest, i + 1)
      let ws := (decl.splitOn " ").filter (!·.isEmpty)
      match ws with
      | kind :: name :: _ =>
        if kind == "lean_lib" || kind == "lean_exe" then
          found := true
          let mut tgt : Target := { name := unquote name }
          let mut k := j
          for _ in [j:ls.size] do
            let b := (ls[k]?.getD "").trimAscii.toString
            if b.startsWith "@[" || b.startsWith "lean_lib" || b.startsWith "lean_exe" ||
                b.startsWith "require" || b.startsWith "package" || b.startsWith "target" ||
                b.startsWith "extern_lib" || b.startsWith "script" then break
            if let some v := valueOf? b "roots" ":=" then
              tgt := { tgt with pats? := some ((tgt.pats?.getD #[]) ++
                (arrayItems v).map (.one ∘ unquote)) }
            else if let some v := valueOf? b "root" ":=" then
              tgt := { tgt with pats? := some ((tgt.pats?.getD #[]).push (.one (unquote v))) }
            else if let some v := valueOf? b "globs" ":=" then
              let ps := (tgt.pats?.getD #[]) ++ (arrayItems v).map leanGlob
              tgt := { tgt with pats? := some ps }
            k := k + 1
          out := out ++ tgt.pats
          next := k
      | _ => pure ()
    i := next
  return if found then some out else none

/-- The default targets' patterns of the workspace's lakefile (`none`: not readable or not
recognised). -/
def patterns? (ws : Workspace) : IO (Option (Array Pat)) := do
  let text ← try Ideil.Rt.IO.readFile ws.lakefile catch _ => return none
  return if ws.lakefile.extension == some "toml" then parseToml text else parseLean text

/-- `A.B.C` → `<root>/A/B/C.lean`. -/
def moduleFile (root : FilePath) (m : String) : FilePath :=
  ((m.splitOn ".").foldl (fun (d : FilePath) (c : String) => d / c) root).addExtension "lean"

/-- The direct imports of the Lean file `text` (Lean's own header parser; `#[]` on a header it
cannot parse). -/
def importsOf (text : String) (fileName : String := "") : IO (Array String) := do
  try
    let h ← Lean.parseImports' text fileName
    return h.imports.map (·.module.toString (escape := false))
  catch _ => return #[]

/-- The modules below module `m` of the root package at `root` (the `.lean` files under
`<root>/A/B/` for `A.B`, outside hidden folders; at most `limit`). The walk is
`Ideil.Project.Tree.walkWith`: a symbolic link to a folder is not followed, a linked file is listed
only when it lies inside that folder, at most 64 levels. -/
def modulesBelow (root : FilePath) (m : String) (limit : Nat := 20000) : IO (Array String) := do
  let dir := (m.splitOn ".").foldl (fun (d : FilePath) (c : String) => d / c) root
  let (fs, _) ← Ideil.Project.Tree.walkWith dir
    { skipName := (·.startsWith "."), keepFile := (·.endsWith ".lean"), links := .files
      cap := limit, depthCap := 64 }
  return (fs.qsort Ideil.Project.Tree.depthFirstLt).map fun r =>
    s!"{m}.{(((r.dropEnd 5).toString).replace "/" ".")}"

/-- The modules of the root package at `root` that `pats` reach through imports: the root
modules, the modules a glob matches (`modulesBelow`), and what they import (each file's header
read once; modules without a file under `root` are not followed; at most `limit` modules). -/
partial def closure (root : FilePath) (pats : Array Pat) (limit : Nat := 20000) :
    IO (Std.HashSet String) := do
  let mut seen : Std.HashSet String := {}
  let mut todo : Array String := #[]
  for p in pats do
    match p with
    | .one m => todo := todo.push m
    | .sub m self =>
      if self then todo := todo.push m
      todo := todo ++ (← modulesBelow root m limit)
  while !todo.isEmpty && seen.size < limit do
    let m := todo.back!
    todo := todo.pop
    if seen.contains m then continue
    let f := moduleFile root m
    unless ← Ideil.Rt.IO.fileExists f do continue
    seen := seen.insert m
    let text ← try Ideil.Rt.IO.readFile f catch _ => pure ""
    for i in ← importsOf text f.toString do
      if !seen.contains i then todo := todo.push i
  return seen

/-- Whether `lake build` in `ws` builds module `m`: it is matched by a default target's pattern
or reached from one through the root package's imports (`closure`). `none` when the lakefile's
default targets cannot be read. -/
def inDefault? (ws : Workspace) (m : String) : IO (Option Bool) := do
  let some pats ← patterns? ws | return none
  if pats.any (·.matches m) then return some true
  return some ((← closure ws.root pats).contains m)

end Ideil.Project.DefaultTarget
