/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# The reference graph of a built environment

What the reach gate (`LeanTests/Reach.lean`) computes on: the environment that `lake build` wrote
for a set of modules, the declaration each constant belongs to, and which constants can reach a
given set of primitives through the references the compiler follows.

## Main definitions

* `World`: an imported environment with, per module, whether it is the toolchain's.
* `World.uses`: the constants a constant refers to: those of its value and type, the function
  an `@[implemented_by]` names, and the target of a `@[csimp]` replacement.
* `World.owners`: the declaration a constant belongs to (`Owner`): the outermost declaration of
  its module whose source range holds it, so a `where` helper, a matcher and the unsafe twin of
  a `partial def` count as the declaration they were written in.
* `World.reach`: the constants from which a primitive is reachable without passing a barrier,
  each with the next step of one path.

## Implementation notes

The environment is imported without running any initializer and without loading the extensions'
states (`loadExts := false`): attribute values are read from the modules' entries, at every level
a module keeps them (`World.paramsOf`), so the `@[implemented_by]` of a private function of the
toolchain is seen too. Theorems are no nodes of the
graph: a proof is never run.

A constant written in the source always has a declaration range, so the fold by name prefix,
which only a constant without a range gets, cannot hide a hand-written declaration under the name
of another.
-/

open Lean

namespace LeanTests.Reach

/-- The module of a source file (`Ideil/Rt/IO.lean` is `Ideil.Rt.IO`). -/
def moduleOfFile (f : String) : Name :=
  (((f.dropEnd ".lean".length).toString.splitOn "/").foldl Name.str .anonymous)

/-- The `.lean` files below `dir` (relative paths), sorted. -/
partial def leanFilesIn (dir : System.FilePath) : IO (Array String) := do
  let mut out := #[]
  for e in ← dir.readDir do
    if ← e.path.isDir then
      unless e.fileName.startsWith "." do out := out ++ (← leanFilesIn e.path)
    else if e.fileName.endsWith ".lean" then out := out.push e.path.toString
  return out.qsort (· < ·)

/-- An imported environment and which of its modules are not the toolchain's. -/
structure World where
  /-- The environment of the imported modules. -/
  env : Environment
  /-- Per module index: whether the module's `.olean` lies outside the toolchain's library. -/
  subject : Array Bool
  /-- The function each `@[implemented_by]` constant is compiled as. -/
  implBy : Std.HashMap Name Name
  /-- The `@[extern]` data of each constant that has one. -/
  externs : Std.HashMap Name ExternAttrData
  /-- The C name of each `@[export]` constant. -/
  exports : Std.HashMap Name Name

namespace World

/-- Every value a parametric attribute holds in the imported modules: the entries a module
exports, those it keeps for the language server and those it keeps for the interpreter (where a
private declaration's are). -/
def paramsOf {α : Type} [Inhabited α] (env : Environment) (attr : ParametricAttribute α) :
    Std.HashMap Name α := Id.run do
  let mut out : Std.HashMap Name α := {}
  for i in [0:env.header.moduleNames.size] do
    for (n, v) in attr.ext.getModuleEntries env i ++
        attr.ext.getModuleEntries (level := .server) env i ++ attr.ext.getModuleIREntries env i do
      out := out.insert n v
  return out

/-- Imports `mods` (their `.olean` files, found on the search path) as one environment, and marks
each module whose file lies outside `sysroot`'s library. Runs no initializer. -/
def load (sysroot : System.FilePath) (mods : Array Name) : IO World := do
  let env ← importModules (mods.map fun m => { module := m }) {} (loadExts := false)
  let lib := (← IO.FS.realPath (sysroot / "lib" / "lean")).toString ++ "/"
  let subject ← env.header.moduleNames.mapM fun m => do
    return !(← IO.FS.realPath (← findOLean m)).toString.startsWith lib
  return { env, subject, implBy := paramsOf env Compiler.implementedByAttr,
           externs := paramsOf env externAttr, exports := paramsOf env exportAttr }

/-- The module that declares `n` (anonymous for a name the environment does not hold). -/
def moduleOf (w : World) (n : Name) : Name :=
  match w.env.getModuleIdxFor? n with
  | some i => w.env.header.moduleNames.getD i.toNat .anonymous
  | none => .anonymous

/-- Whether `n` is declared outside the toolchain's library. -/
def isSubject (w : World) (n : Name) : Bool :=
  match w.env.getModuleIdxFor? n with
  | some i => w.subject.getD i.toNat false
  | none => false

/-- The C side of an `@[extern]` constant: the symbol it binds, or the inline C text. -/
def externOf (w : World) (n : Name) : Option String :=
  w.externs[n]?.bind fun d => d.entries.findSome? fun
    | .standard _ fn => some fn
    | .inline _ pattern => some s!"inline:{pattern}"
    | .adhoc _ => some "adhoc"
    | .opaque => none

/-- The `@[csimp]` replacements of every module: the constant replaced and its replacement. -/
def csimpPairs (w : World) : Array (Name × Name) := Id.run do
  let mut out := #[]
  for i in [0:w.env.header.moduleNames.size] do
    for e in Compiler.CSimp.ext.ext.getModuleEntries w.env i do
      match e with
      | .global e | .scoped _ e => out := out.push (e.fromDeclName, e.toDeclName)
  return out

/-- The constants `ci` refers to when it runs: none for a theorem; else those of its value and
type, the function an `@[implemented_by]` names, and its unsafe twin (`_unsafe_rec`), which the
compiler takes in its place (a `partial def`, a recursion by well-founded order). -/
def uses (w : World) (ci : ConstantInfo) : Array Name :=
  let twin := Compiler.mkUnsafeRecName ci.name
  let impl := w.implBy[ci.name]?.toArray ++ (if w.env.contains twin then #[twin] else #[])
  match ci with
  | .thmInfo _ => #[]
  | .defnInfo v => v.value.getUsedConstants ++ v.type.getUsedConstants ++ impl
  | .opaqueInfo v => v.value.getUsedConstants ++ v.type.getUsedConstants ++ impl
  | _ => ci.type.getUsedConstants ++ impl

/-- For every constant, the constants that refer to it (`uses`, and `@[csimp]` replacements). -/
def users (w : World) : Std.HashMap Name (Array Name) := Id.run do
  let mut rev : Std.HashMap Name (Array Name) := {}
  for (n, ci) in w.env.constants.map₁ do
    for u in w.uses ci do
      rev := rev.alter u fun a => some ((a.getD #[]).push n)
  for (a, b) in w.csimpPairs do
    rev := rev.alter b fun x => some ((x.getD #[]).push a)
  return rev

/-- The source lines of `n`'s declaration, when Lean recorded them. -/
def rangeOf (w : World) (n : Name) : Option (Nat × Nat) :=
  let r := declRangeExt.find? (level := .exported) w.env n <|>
    declRangeExt.find? (level := .server) w.env n
  r.map fun r => (r.range.pos.line * 4096 + r.range.pos.column,
    r.range.endPos.line * 4096 + r.range.endPos.column)

/-- The declaration every constant outside the toolchain belongs to. A constant with a source
range belongs to the outermost declaration of its module whose range holds it (itself when none
does); one without a range to the declaration of the nearest name prefix that has one in the
same module (itself when none has). -/
def owners (w : World) : Std.HashMap Name Name := Id.run do
  let mut byMod : Std.HashMap Name (Array (Nat × Nat × Name)) := {}
  let mut bare : Array Name := #[]
  for (n, _) in w.env.constants.map₁ do
    unless w.isSubject n do continue
    match w.rangeOf n with
    | some (a, b) => byMod := byMod.alter (w.moduleOf n) fun x => some ((x.getD #[]).push (a, b, n))
    | none => bare := bare.push n
  let mut own : Std.HashMap Name Name := {}
  for (_, ds) in byMod do
    let ds := ds.qsort fun (a, b, n) (a', b', n') =>
      a < a' || (a == a' && (b > b' || (b == b' && n.toString < n'.toString)))
    let mut top : Nat × Nat × Name := (0, 0, .anonymous)
    for (a, b, n) in ds do
      if top.2.2 != .anonymous && top.1 ≤ a && b ≤ top.2.1 then
        own := own.insert n top.2.2
      else
        top := (a, b, n)
        own := own.insert n n
  for n in bare do
    let m := w.moduleOf n
    let mut p := n.getPrefix
    let mut found := n
    while p != .anonymous do
      let hit := #[p, privateToUserName p].findSome? fun q =>
        if w.moduleOf q == m then own[q]? else none
      if let some o := hit then
        found := o
        break
      p := p.getPrefix
    own := own.insert n found
  return own

/-- The constants from which a constant of `prims` is reachable along `users` without passing
through a constant `barrier` holds for, each with the constant it reaches a primitive through
(a primitive: itself). A barrier that refers to a reaching constant is in the result, and
nothing is followed beyond it. -/
def reach (users : Std.HashMap Name (Array Name)) (prims : Array Name) (barrier : Name → Bool) :
    Std.HashMap Name Name := Id.run do
  let mut via : Std.HashMap Name Name := {}
  let mut queue := #[]
  for p in prims do
    unless via.contains p do
      via := via.insert p p
      queue := queue.push p
  let mut i := 0
  while h : i < queue.size do
    let n := queue[i]
    i := i + 1
    for u in users.getD n #[] do
      unless via.contains u do
        via := via.insert u n
        unless barrier u do queue := queue.push u
  return via

/-- One path from `n` to a primitive, as `reach` recorded it (at most `limit` steps shown). -/
def pathOf (via : Std.HashMap Name Name) (n : Name) (limit : Nat := 8) : List Name := Id.run do
  let mut out := [n]
  let mut cur := n
  for _ in [0:limit] do
    match via[cur]? with
    | some next => if next == cur then break else out := next :: out; cur := next
    | none => break
  return out.reverse

end World

end LeanTests.Reach
