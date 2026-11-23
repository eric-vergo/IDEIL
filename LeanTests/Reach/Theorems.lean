/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Reach.Graph

/-!
# What the theorems are about, against what the shipped programs run

The README says each theorem in `proofs/` is about functions the product calls. This check keeps
that sentence true. `bash scripts/proofs-check.sh` writes, for every theorem of the chapter
*Proved Properties*, the IDEiL definitions its statement mentions (`manual/proved-subjects.tsv`,
`ProofsCheck.subjectsOf`). Here each shipped program's root (`productRoots`) is imported in a
process of its own and the constants its code can run are computed: everything `main` and the
module initializers refer to, followed through `World.uses` (values, `@[implemented_by]`
targets, unsafe twins) and `@[csimp]` replacements. A theorem is about *functions the product
runs* when its statement mentions a definition among them and every other IDEiL definition it
mentions is one written only to state the property (a reference matcher, a well-formedness
predicate, an inverse: `specificationDefs` in `LeanTests/Reach/Allow.lean`, each with its
reason); one that is not must be named, with its reason, in `theoremsNotRun` there, and an entry
of either list that nothing needs fails as stale.

## Main definitions

* `productRoots`: the root files of the programs the app ships.
* `runConstants`: what a root's code can run.
* `check`: the comparison, its table and its problems.

## Implementation notes

The reference graph is the one the reach gate itself uses (`LeanTests.Reach.World`), so "runs"
means what the compiler is given: a definition a program mentions only in a proof, or only in
the type of something it runs, counts as run; dead code that the compiler drops later counts too.
It is a statement about references in the built environments, not about which branches execute.
-/

open Lean

namespace LeanTests.Reach.Theorems

/-- The root files of the programs the app ships: the terminal UI's and the GUI's product roots
and the engine (`ideil-product`, `ideil-gui-product`, `ideil-engine`). -/
def productRoots : Array String :=
  #["ProductMain.lean", "IdeilGui/ProductMain.lean", "EngineProductMain.lean"]

/-- The file `bash scripts/proofs-check.sh` writes the theorems' definitions to. -/
def subjectsFile : System.FilePath := "manual/proved-subjects.tsv"

/-- One theorem and the IDEiL definitions its statement mentions. -/
structure Row where
  /-- The theorem's full name. -/
  thm : String
  /-- The definitions, full names. -/
  subjects : Array String

/-- The rows of `subjectsFile` (comment lines skipped). -/
def readRows : IO (Array Row) := do
  let text ← IO.FS.readFile subjectsFile
  return (text.splitOn "\n").toArray.filterMap fun l =>
    if l.isEmpty || l.startsWith "#" then none else
    match l.splitOn "\t" with
    | [t, ss] => some { thm := t, subjects := (ss.splitOn " ").toArray.filter (· != "") }
    | _ => none

/-- The constants the code of the environment `w` can run, starting from `main` and every
module initializer (`initialize` and `builtin_initialize` declarations and their actions), along
`World.uses` and the `@[csimp]` replacements. Only constants outside the toolchain are followed
(the toolchain's code cannot refer back to IDEiL's). -/
def runConstants (w : World) : Std.HashSet Name := Id.run do
  let inits : Array (Name × Name) := (World.paramsOf w.env regularInitAttr).toArray ++
    (World.paramsOf w.env builtinInitAttr).toArray
  let mut roots : Array Name := #[`main]
  for (n, f) in inits do
    roots := roots.push n
    if f != Name.anonymous then roots := roots.push f
  let csimp := w.csimpPairs
  let mut seen : Std.HashSet Name := {}
  let mut queue : Array Name := #[]
  for r in roots do
    unless seen.contains r do
      seen := seen.insert r
      queue := queue.push r
  let mut i := 0
  while h : i < queue.size do
    let n := queue[i]
    i := i + 1
    let next := ((w.env.find? n).map w.uses).getD #[] ++
      (csimp.filter (·.1 == n)).map (·.2)
    for u in next do
      if !seen.contains u && w.isSubject u then
        seen := seen.insert u
        queue := queue.push u
  return seen

/-- The child's part: of the definitions `subjectsFile` names, those the program of root module
`m` can run, one per line. -/
def reachedLines (sysroot : System.FilePath) (m : Name) : IO (Array String) := do
  let w ← World.load sysroot #[m]
  let run := runConstants w
  let rows ← readRows
  let mut out : Std.HashSet String := {}
  for r in rows do
    for sub in r.subjects do
      if run.contains sub.toName then out := out.insert sub
  return out.toArray.qsort (· < ·)

/-- What the comparison found: the table's lines and the problems. -/
structure Outcome where
  /-- One line per theorem not run, and the counts. -/
  table : Array String := #[]
  /-- What fails the check. -/
  problems : Array String := #[]

/-- Compares `rows` with the definitions the shipped programs run (`run`), the definitions
written only to state properties (`specs`: definition, reason) and the theorems allowed not to be
about what runs (`allowed`: theorem, reason). A theorem passes when its statement mentions a
definition a shipped program runs and every other definition it mentions is in `specs`; one that
mentions IDEiL definitions and does not pass must be in `allowed`. An entry of either list that
nothing needs is stale. -/
def compare (rows : Array Row) (run : Std.HashSet String)
    (specs allowed : Array (String × String)) : Outcome := Id.run do
  let mut o : Outcome := {}
  let mut product := 0
  let mut none_ := 0
  let mut specUsed : Std.HashSet String := {}
  for r in rows do
    if r.subjects.isEmpty then
      none_ := none_ + 1
      o := { o with table := o.table.push s!"about no IDEiL definition: {r.thm}" }
      continue
    let notRun := r.subjects.filter (!run.contains ·)
    for d in notRun do if specs.any (·.1 == d) then specUsed := specUsed.insert d
    let essential := notRun.filter fun d => !specs.any (·.1 == d)
    let passes := notRun.size < r.subjects.size && essential.isEmpty
    let listed := allowed.find? (·.1 == r.thm)
    if passes then
      product := product + 1
      if listed.isSome then
        let p := s!"theorems: {r.thm} is listed in LeanTests/Reach/Allow.lean (theoremsNotRun), \
          but a shipped program runs what it is about (stale)"
        o := { o with problems := o.problems.push p }
    else
      let what := if essential.isEmpty then notRun else essential
      let line := s!"not run by the product: {r.thm} ({", ".intercalate what.toList})"
      o := { o with table := o.table.push line }
      if listed.isNone then
        let p := s!"theorems: {r.thm} is about {", ".intercalate what.toList}, which no shipped \
          program runs, and LeanTests/Reach/Allow.lean (theoremsNotRun) does not name it"
        o := { o with problems := o.problems.push p }
  for (t, _) in allowed do
    unless rows.any (·.thm == t) do
      let p := s!"theorems: {t} is listed in LeanTests/Reach/Allow.lean but is no theorem of \
        the chapter (stale)"
      o := { o with problems := o.problems.push p }
  for (d, _) in specs do
    unless specUsed.contains d do
      let p := s!"theorems: {d} is listed in LeanTests/Reach/Allow.lean (specificationDefs) but \
        no theorem needs it there: a shipped program runs it, or no statement mentions it (stale)"
      o := { o with problems := o.problems.push p }
  let line := s!"theorems: {rows.size} in all; {product} about definitions a shipped program \
    runs, {rows.size - product - none_} not, {none_} about no IDEiL definition (lemmas about \
    Lean's own operations or types)"
  return { o with table := o.table.push line }

end LeanTests.Reach.Theorems
