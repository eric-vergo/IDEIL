/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# The proofs check

`lake exe ideil-proofs-check` (run from `proofs/`) reads the built theorems about IDEiL's code
and fails unless every one of them rests only on Lean's standard axioms and says in a docstring
what it proves. It also writes the manual's chapter "Proved properties" and the index the API
reference's pages link from. `bash scripts/proofs-check.sh` runs it after building the package;
that script is the `proofs` stage of `scripts/qa.sh`.

```
lake exe ideil-proofs-check --out DIR   check; write ProvedProperties.lean and proved.tsv to DIR
lake exe ideil-proofs-check --selftest  the check on the planted faults (ProofsPlanted, built
                                        first by the script)
```

## What is checked

* The modules are every `.lean` file under `IdeilProofs/` (the library's glob, so a new file is
  checked without being listed), imported together from their `.olean` files.
* Every declaration of those modules, auxiliary ones included, has its axioms collected as
  `#print axioms` does (`Lean.collectAxioms`). Only `allowedAxioms` may appear: `propext`,
  `Classical.choice`, `Quot.sound`. `sorryAx` is refused even if someone puts it on the list; an
  axiom declared in the package, the axiom `native_decide` declares for each use (it trusts the
  compiled code that evaluated the statement), `Lean.ofReduceBool` and `Lean.trustCompiler` are
  refused because they are not on it.
* Every public theorem has a docstring, and every module a module docstring opening with a
  `# Title`: the chapter is made of them.

## What is written

* `ProvedProperties.lean`: the Verso source of the chapter, one section per module (its title, its
  source location, the rest of its module docstring), then per theorem its source location,
  Verso's `{docstring}` block (the statement with its docstring) and *About*: links to the API
  pages of the IDEiL modules whose definitions the statement mentions.
* `proved.tsv`: one row per theorem and IDEiL module it is about: the IDEiL module, the proofs
  module, that module's title, the theorem's last name component. `scripts/api-coverage.sh` adds
  a line from it to each such module's API page.

## Implementation notes

A theorem is *about* the IDEiL modules (under `Ideil` or `IdeilGui`) of the constants in its
statement, counting definitions only (not types, constructors or structure projections) when it
mentions any: `Buffer × Pos` in a statement about `Undo.record` does not make it a theorem about
the buffer.
-/

open Lean

namespace ProofsCheck

/-- The axioms a proof may use: Lean's three standard ones. -/
def allowedAxioms : Array Name := #[``propext, ``Classical.choice, ``Quot.sound]

/-- Whether axiom `ax` is allowed by the list `allowed`; `sorryAx` never is. -/
def axiomAllowed (allowed : Array Name) (ax : Name) : Bool :=
  ax != ``sorryAx && allowed.contains ax

/-- One public theorem, as the chapter shows it. -/
structure Thm where
  /-- Its full name. -/
  name : Name
  /-- The line of its name in its module's file. -/
  line : Nat
  /-- The IDEiL modules its statement is about (see the module docstring). -/
  about : Array Name

/-- One module of theorems. -/
structure Mod where
  /-- Its name. -/
  name : Name
  /-- The title of its module docstring (its `# ` line, without the marker). -/
  title : String
  /-- The rest of its module docstring. -/
  body : String
  /-- Its public theorems, in source order. -/
  thms : Array Thm

/-- The result of checking modules: what is wrong (empty when the check passes) and the modules
as the chapter shows them. -/
structure Report where
  /-- One line per fault. -/
  faults : Array String := #[]
  /-- The checked modules. -/
  mods : Array Mod := #[]
  /-- How many declarations had their axioms collected. -/
  decls : Nat := 0
  /-- A hash of what the chapter shows (module docstrings, statements, theorem docstrings). -/
  shown : UInt64 := 7

/-! ## Finding the modules -/

/-- The module names of the `.lean` files below `dir`, named from `root` (the library's source
directory): `IdeilProofs/Core/Undo.lean` → `IdeilProofs.Core.Undo`. Sorted. -/
partial def modulesUnder (root : System.FilePath) (dir : String) : IO (Array Name) := do
  let rec walk (rel : List String) : IO (Array Name) := do
    let p := rel.foldl (· / ·) root
    let mut out := #[]
    for e in ← p.readDir do
      let md ← e.path.metadata
      if md.type == .dir then
        out := out ++ (← walk (rel ++ [e.fileName]))
      else if e.fileName.endsWith ".lean" then
        let stem := (e.fileName.dropEnd 5).toString
        out := out.push ((rel ++ [stem]).foldl Name.str .anonymous)
    return out
  unless ← (root / dir).isDir do return #[]
  return (← walk [dir]).qsort Name.lt

/-! ## Reading the environment -/

/-- Whether `n` is a declaration the chapter shows: a theorem written in the source, not private
and not generated (an equation or a match lemma, or a lemma Lean makes on first use under a
reserved name, such as a function's `induct` principle or a `congr_simp` lemma). -/
def isPublicTheorem (env : Environment) (n : Name) : Bool :=
  match env.find? n with
  | some (.thmInfo _) =>
    !isPrivateName n && !n.isInternalDetail && !isReservedName env n &&
      !n.components.any fun c =>
        let s := c.toString
        s.startsWith "match_" || s.startsWith "proof_" || s.startsWith "eq_"
  | _ => false

/-- Whether module `m` is IDEiL's own and has an API page (the GUI's executable root has none). -/
def isIdeilModule (m : Name) : Bool :=
  (m.getRoot == `Ideil || m.getRoot == `IdeilGui) && m != `IdeilGui.Main

/-- Whether constant `c` counts as a type when deciding what a statement is about: a type, a
constructor, a recursor or a structure projection. -/
def isTypeLike (env : Environment) (c : Name) : Bool :=
  match env.find? c with
  | some (.inductInfo _) | some (.ctorInfo _) | some (.recInfo _) => true
  | some _ => env.isProjectionFn c
  | none => false

/-- The IDEiL modules a statement is about (see the module docstring). -/
def aboutModules (env : Environment) (type : Expr) : Array Name :=
  let consts := type.getUsedConstants.filter fun c =>
    match env.getModuleIdxFor? c with
    | some i => isIdeilModule (env.header.moduleNames[i.toNat]!)
    | none => false
  let defs := consts.filter (!isTypeLike env ·)
  let pick := if defs.isEmpty then consts else defs
  let mods := pick.filterMap fun c =>
    (env.getModuleIdxFor? c).map fun i => env.header.moduleNames[i.toNat]!
  (mods.foldl (fun acc m => if acc.contains m then acc else acc.push m) #[]).qsort Name.lt

/-- Splits a module docstring into its title (the first line, which must be `# Title`) and the
rest. -/
def splitTitle (doc : String) : Option (String × String) :=
  match (doc.trimAscii.toString.splitOn "\n") with
  | l :: rest =>
    if l.startsWith "# " then
      some ((l.drop 2).trimAscii.toString, ("\n".intercalate rest).trimAscii.toString)
    else none
  | [] => none

/-- Checks the modules `mods` of `env` against the allow-list `allowed`. -/
def check (env : Environment) (allowed : Array Name) (mods : Array Name) : IO Report := do
  let ctx : Core.Context := { fileName := "<proofs>", fileMap := default }
  let mut r : Report := {}
  for m in mods do
    let some idx := env.getModuleIdx? m
      | r := { r with faults := r.faults.push s!"{m}: not imported" }; continue
    let titled := (getModuleDoc? env m).bind (·[0]?) |>.bind (splitTitle ·.doc)
    if titled.isNone then
      r := { r with
        faults := r.faults.push s!"{m}: no module docstring opening with a `# Title` line" }
    let (title, body) := titled.getD (m.toString, "")
    r := { r with shown := mixHash r.shown (hash (title ++ body)) }
    let names := env.header.moduleData[idx.toNat]!.constNames
    let mut thms := #[]
    for n in names do
      r := { r with decls := r.decls + 1 }
      let (axs, _) ← (collectAxioms n : CoreM _).toIO ctx { env }
      let bad := axs.filter (!axiomAllowed allowed ·)
      unless bad.isEmpty do
        let what := ", ".intercalate (bad.toList.map fun a =>
          if a == ``sorryAx then "sorryAx (a sorry)" else toString a)
        r := { r with faults := r.faults.push s!"{n}: depends on {what}" }
      if isPublicTheorem env n then
        let doc? ← findDocString? env n
        if doc?.isNone then
          r := { r with faults := r.faults.push s!"{n}: a theorem without a docstring" }
        let (rng, _) ← (findDeclarationRanges? n : CoreM _).toIO ctx { env }
        let line := rng.map (·.selectionRange.pos.line) |>.getD 1
        let type := (env.find? n).map (·.type) |>.getD (.sort .zero)
        r := { r with shown := mixHash r.shown (hash s!"{n}{type}{doc?.getD ""}") }
        thms := thms.push ({ name := n, line, about := aboutModules env type } : Thm)
    let sorted := thms.qsort fun a b => a.line < b.line
    r := { r with mods := r.mods.push { name := m, title, body, thms := sorted } }
  return r

/-! ## Writing the chapter and the index -/

/-- The repository path of a module of the package: `proofs/IdeilProofs/Core/Undo.lean`. -/
def sourcePath (m : Name) : String :=
  "proofs/" ++ "/".intercalate (m.components.map (·.toString)) ++ ".lean"

/-- A code fence longer than every run of backticks in `s` (at least three). -/
def fenceFor (s : String) : String := Id.run do
  let mut best := 0
  let mut run := 0
  for c in s.toList do
    if c == '`' then run := run + 1; best := max best run else run := 0
  return "".pushn '`' (max 3 (best + 1))

/-- The chapter's opening text (Verso markup), given the counts it states. -/
def intro (nThm nMod : Nat) : String :=
  s!"IDEiL carries theorems about its own code: properties of the definitions the app runs, stated
and proved in Lean against those definitions exactly as they are compiled. They live in a separate
Lake package, `proofs/`, which requires IDEiL and which IDEiL never imports, so the app is built
without them. This chapter lists all {nThm} of them, in {nMod} groups.

The `proofs` stage of IDEiL's test gate (`scripts/proofs-check.sh`) checks them on every run. The
package is built with warnings as errors, so no proof can be left as `sorry`; then the axioms of
every declaration are read from the built environment, as `#print axioms` reads them, and compared
with an allow-list of Lean's three standard axioms: `propext`, `Classical.choice` and
`Quot.sound`. A `sorry`, an axiom declared in the package and a proof by `native_decide` (which
trusts the compiled code that evaluated the statement) all fail the stage, as does a theorem
without a docstring.

Each entry shows the theorem's statement, which is what it proves, and its docstring, which says
the same in words and where the property stops. *About* links the API pages of the modules whose
definitions the statement mentions; those pages link back here. The chapter is generated from the
package (`bash scripts/proofs-check.sh --update`); new pure code is written so that properties
like these can be proved about it (`docs/STYLE.md`, \"Pure code\")."

/-- `n` in hexadecimal, sixteen digits. -/
def hex (n : UInt64) : String :=
  let d := Nat.toDigits 16 n.toNat
  String.ofList (List.replicate (16 - d.length) '0' ++ d)

/-- The Verso source of the chapter. -/
def chapter (r : Report) : String := Id.run do
  let nThm := r.mods.foldl (· + ·.thms.size) 0
  let mut s := "/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Manual.ApiMeta
"
  for m in r.mods do
    s := s ++ s!"import {m.name}\n"
  s := s ++ "
-- GENERATED by `bash scripts/proofs-check.sh --update` from the modules under
-- proofs/IdeilProofs/. Do not edit: regenerate.
-- Hash of the statements and docstrings shown: " ++ hex r.shown ++ " (a change to one changes
-- this file, which the manual's build fingerprint covers).

open Verso.Genre Manual
open IdeilManual

#doc (Manual) \"Proved Properties\" =>
%%%
tag := \"proved-properties\"
%%%

" ++ intro nThm r.mods.size ++ "\n"
  for m in r.mods do
    s := s ++ s!"
# {m.title}
%%%
tag := \"proved-{m.name}\"
%%%

\{apiSource \"{sourcePath m.name}\" 1}
"
    unless m.body.isEmpty do
      let f := fenceFor m.body
      s := s ++ s!"\n{f}apiMarkdown\n{m.body}\n{f}\n"
    for t in m.thms do
      s := s ++ s!"\n\{apiSource \"{sourcePath m.name}\" {t.line}}\n\n\{docstring {t.name}}\n"
      unless t.about.isEmpty do
        let refs := t.about.toList.map fun a => s!"\{ref \"api-{a}\"}[`{a}`]"
        s := s ++ "\n*About:* " ++ ",\n".intercalate refs ++ "\n"
  return s

/-- The index `scripts/api-coverage.sh` reads: a comment line, then one row per theorem and
IDEiL module it is about, sorted. -/
def index (r : Report) : String := Id.run do
  let mut rows : Array String := #[]
  for m in r.mods do
    for t in m.thms do
      for a in t.about do
        let short := t.name.componentsRev.headD .anonymous
        rows := rows.push s!"{a}\t{m.name}\t{m.title}\t{short}"
  let head := "# IDEiL module, proofs module, its title, theorem: written by \
    `bash scripts/proofs-check.sh --update`; scripts/api-coverage.sh reads it.\n"
  return head ++ "".intercalate ((rows.qsort (· < ·)).toList.map (· ++ "\n"))

/-! ## Entry points -/

/-- `enableInitializersExecution`, which importing with the extensions loaded needs; unsafe
because an initializer can run anything (here only the toolchain's and IDEiL's own). -/
unsafe def enableInitsUnsafe : IO Unit := enableInitializersExecution

@[implemented_by enableInitsUnsafe, inherit_doc enableInitsUnsafe]
opaque enableInits : IO Unit

/-- Imports `mods` and checks them against `allowed`. -/
def load (mods : Array Name) (allowed : Array Name) : IO Report := do
  enableInits  -- each import switches initializers off again when it ends
  let env ← importModules (mods.map fun m => { module := m }) {} (loadExts := true)
  check env allowed mods

/-- The planted faults and what the check must say about each (a word its fault lines must
contain; `none`: it must pass). -/
def planted : List (Name × Option String) :=
  [(`ProofsPlanted.Clean, none),
   (`ProofsPlanted.Generated, none),
   (`ProofsPlanted.Sorry, some "sorryAx"),
   (`ProofsPlanted.Axiom, some "ProofsPlanted.Axiom.oracle"),
   (`ProofsPlanted.NativeDecide, some "native_decide"),
   (`ProofsPlanted.Undocumented, some "without a docstring"),
   (`ProofsPlanted.Untitled, some "no module docstring")]

/-- The self-test: every planted module gets the verdict `planted` gives it, and `sorryAx` is
refused even when it is on the allow-list. -/
def selftest : IO Bool := do
  let mut ok := true
  for (m, want) in planted do
    let r ← load #[m] allowedAxioms
    let got := "; ".intercalate r.faults.toList
    let pass := match want with
      | none => r.faults.isEmpty && r.mods.all (·.thms.size > 0)
      | some w => (r.faults.any fun f => (f.splitOn w).length > 1)
    IO.println s!"{if pass then "ok  " else "FAIL"} {m}: {if got.isEmpty then "passes" else got}"
    ok := ok && pass
  let r ← load #[`ProofsPlanted.Sorry] (allowedAxioms.push ``sorryAx)
  let pass := r.faults.any fun f => (f.splitOn "sorryAx").length > 1
  IO.println s!"{if pass then "ok  " else "FAIL"} sorryAx on the allow-list is still refused"
  return ok && pass

/-- The usage text. -/
def usage : String :=
  "usage: lake exe ideil-proofs-check --out DIR | --selftest   (run from proofs/)"

end ProofsCheck

open ProofsCheck in
/-- Parses the arguments, runs the check or the self-test, sets the exit code. -/
def main (args : List String) : IO UInt32 := do
  initSearchPath (← findSysroot)
  match args with
  | ["--selftest"] =>
    return if ← selftest then 0 else 1
  | ["--out", dir] =>
    let mods ← modulesUnder "." "IdeilProofs"
    if mods.isEmpty then
      IO.eprintln "ideil-proofs-check: no modules under IdeilProofs/ (run it from proofs/)"
      return 2
    let r ← load mods allowedAxioms
    IO.FS.createDirAll dir
    IO.FS.writeFile (System.FilePath.mk dir / "ProvedProperties.lean") (chapter r)
    IO.FS.writeFile (System.FilePath.mk dir / "proved.tsv") (index r)
    let nThm := r.mods.foldl (· + ·.thms.size) 0
    for f in r.faults do IO.println s!"FAIL {f}"
    let allowed := ", ".intercalate (allowedAxioms.toList.map toString)
    IO.println s!"proofs: {nThm} theorems in {r.mods.size} modules, {r.decls} declarations; \
      axioms allowed: {allowed}; {r.faults.size} faults"
    return if r.faults.isEmpty then 0 else 1
  | _ =>
    IO.eprintln usage
    return 2
