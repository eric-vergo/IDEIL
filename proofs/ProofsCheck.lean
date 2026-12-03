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
lake exe ideil-proofs-check --out DIR   check; write ProvedProperties.lean, proved.tsv and
                                        proved-subjects.tsv to DIR
lake exe ideil-proofs-check --selftest  the check on the planted faults (ProofsPlanted, built
                                        first by the script)
lake exe ideil-proofs-check --names M…  the constants the modules M… declare, one per line
                                        (the second checker's list: `ownNames`)
```

## What is checked

* The modules are every `.lean` file under `IdeilProofs/` (the library's glob, so a new file is
  checked without being listed), imported together from their `.olean` files. Before this check
  runs, the script exports every constant those modules declare (`ownNames`), with everything they
  use, with the toolchain's `leanexport`, and has con-leche check the export by the rule the
  editor's re-check uses (`ideil-engine --check-export`).
* Every declaration of those modules, auxiliary ones included, has its axioms collected as
  `#print axioms` does (`Lean.collectAxioms`). Only `allowedAxioms` may appear: `propext`,
  `Classical.choice`, `Quot.sound`. `sorryAx` is refused even if someone puts it on the list; an
  axiom declared in the package and the axiom `native_decide` declares for each use (it trusts
  the compiled code that evaluated the statement) are refused because they are not on it.
* Every source file is scanned (`scanSource`, comments and strings skipped) for what the package's
  rule bans, `example`s included, which are elaborated and dropped and so never reach the built
  environment: `sorry`, `native_decide`, `bv_decide`, the options that hide a `sorry` or skip the
  kernel, and metaprograms that add declarations past the elaborator (`refusal?`). IDEiL's own
  modules are scanned for `theorem` declarations, which belong here (`productRefusal?`).
* No theorem's statement reaches, through IDEiL's definitions, one that compiled code replaces
  (`implemented_by`, `extern`, `csimp`): the theorem would be about a value the app never runs.
* Every operation of a guarded type has its theorem (`guarded`, `coverFaults`). The modules of
  the shipped GUI (`productGuiRoot`) are imported with the theorems, and each definition there
  whose type, after its arguments, mentions the type of the caches' state
  (`IdeilGui.CacheState.State`), directly or through a type alias, must be the subject of the
  theorem named for it (`State.glyphs` ↦ `IdeilProofs.Gui.Caches.glyphs_view`), whose statement
  mentions it and the state's view; a starting value is exempt with its reason, which must not be
  blank. The type's constructor must be private, and so must each reference that holds a state
  (`IdeilGui.Caches.state`): outside their modules, the operations are then the only changes of
  the caches. What a theorem states is not checked beyond these mentions, and neither are the
  writes of a reference inside its own module.
* Every theorem written in the source has a docstring, and every module a module docstring
  opening with a `# Title`: the chapter is made of them. Which declarations are such theorems is
  decided by kind and origin (`isPublicTheorem`), not by name.

## What is written

* `ProvedProperties.lean`: the Verso source of the chapter, one section per module (its title, its
  source location, the rest of its module docstring), then per theorem its source location,
  Verso's `{docstring}` block (the statement with its docstring) and *About*: links to the API
  pages of the IDEiL modules whose definitions the statement mentions.
* `proved.tsv`: one row per theorem and IDEiL module it is about: the IDEiL module, the proofs
  module, that module's title, the theorem's last name component. `scripts/api-coverage.sh` adds
  a line from it to each such module's API page.
* `proved-subjects.tsv`: one row per theorem: its full name and the definitions its statement
  mentions, IDEiL's and this package's own (`subjectsOf`); `lake exe ideil-reach check` checks
  against the shipped programs' environments that each is run by one of them.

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
  /-- The IDEiL definitions its statement mentions (`subjectsOf`): what the reach gate checks a
  shipped program runs (`lake exe ideil-reach check`, `manual/proved-subjects.tsv`). -/
  subjects : Array Name := #[]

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

/-! ## Reading the source -/

/-- Why the source scan refuses a token, or `none`. The token is an identifier as Lean reads it
(its components joined by `.`) or a command word starting with `#`. Refused: the tactics the
package's rule bans (`sorry`, `native_decide` and `decide +native`, `bv_decide`), the compiler
trust that `native_decide` rests on (`ofReduceBool`, `trustCompiler`), the options that hide a
`sorry` or skip the kernel (`warn.sorry`, any `debug.` option), raw declarations that bypass the
elaborator (`addDecl` and its relatives), and the commands that run a metaprogram in the file
(`run_cmd`, `run_elab`, `run_meta`, `#eval`). The scan is what sees an `example`, which is
elaborated and then dropped, so its axioms never reach the built environment. -/
def refusal? (_sig : Char) (tok : String) : Option String :=
  let cs := tok.splitOn "."
  let last := cs.getLast!
  if tok == "sorry" then some "a sorry"
  else if last == "native_decide" || tok == "native" then
    some "native_decide (trusts compiled code)"
  else if last == "bv_decide" || last == "bv_check" then some "bv_decide (banned by the rule)"
  else if ["ofReduceBool", "ofReduceNat", "trustCompiler"].contains last then
    some s!"{last} (trusts compiled code)"
  else if tok == "warn.sorry" then some "the option warn.sorry (hides a sorry)"
  else if cs.length ≥ 2 && cs.head! == "debug" then some s!"the option {tok}"
  else if ["addDecl", "addDeclCore", "addDeclWithoutChecking", "addAndCompile"].contains last then
    some s!"{last} (a declaration added past the elaborator)"
  else if ["run_cmd", "run_elab", "run_meta", "#eval"].contains tok then
    some s!"{tok} (a metaprogram run in the file)"
  else none

/-- Why the scan of IDEiL's own modules refuses a token: a `theorem` declaration (not a
constructor named `theorem`, which follows a `|`; `sig` is the code character before the token).
Theorems about IDEiL's code live in the proofs package, where the axiom check, the kernel replay
and the chapter see them; a proof a product definition needs (a termination proof) is written
inside that definition. -/
def productRefusal? (sig : Char) (tok : String) : Option String :=
  if tok == "theorem" && sig != '|' then
    some "a theorem in a product module (theorems live in proofs/)"
  else none

/-- The rest of a nested block comment (`/- … -/`, docstrings included) after its opening, at
depth `d`, and the line reached. -/
partial def skipBlock (d : Nat) : List Char → Nat → List Char × Nat
  | [], ln => ([], ln)
  | '-' :: '/' :: r, ln => if d ≤ 1 then (r, ln) else skipBlock (d - 1) r ln
  | '/' :: '-' :: r, ln => skipBlock (d + 1) r ln
  | '\n' :: r, ln => skipBlock d r (ln + 1)
  | _ :: r, ln => skipBlock d r ln

/-- A token from the start of `cs`: an identifier (components joined by `.`, `«…»` kept) or a
`#` command word; the token and the rest. -/
partial def takeToken (cs : List Char) : String × List Char :=
  let rec go (acc : String) : List Char → String × List Char
    | '«' :: r =>
      let inner := r.takeWhile (· != '»')
      go (acc ++ String.ofList inner) ((r.dropWhile (· != '»')).drop 1)
    | '.' :: c :: r =>
      if isIdFirst c || c == '«' then go (acc.push '.') (c :: r) else (acc, '.' :: c :: r)
    | c :: r => if isIdRest c then go (acc.push c) r else (acc, c :: r)
    | [] => (acc, [])
  match cs with
  | '#' :: r => let (t, rest) := go "" r; ("#" ++ t, rest)
  | _ => go "" cs

mutual
/-- Scans code, recording refused tokens with their lines: to the end, or, inside an interpolated
string's hole (`hole = some depth`), to the `}` that closes it. `rule` says why a token is
refused, given the last character of code before it that is not white space (`sig`); `prev` is
the character just before. Comments, docstrings, string literals, character literals and name
literals (`` `n ``) are skipped, and so is an identifier's component after a dot. Returns the
rest, the line and the hits. -/
partial def scanCode (rule : Char → String → Option String) (hole : Option Nat)
    (prev sig : Char) :
    List Char → Nat → Array (Nat × String) → List Char × Nat × Array (Nat × String)
  | [], ln, acc => ([], ln, acc)
  | '\n' :: r, ln, acc => scanCode rule hole '\n' sig r (ln + 1) acc
  | '-' :: '-' :: r, ln, acc => scanCode rule hole ' ' sig (r.dropWhile (· != '\n')) ln acc
  | '/' :: '-' :: r, ln, acc =>
    let (r', ln') := skipBlock 1 r ln
    scanCode rule hole ' ' sig r' ln' acc
  | '"' :: r, ln, acc =>
    let (r', ln', acc') := scanString rule (prev == '!') r ln acc
    scanCode rule hole '"' '"' r' ln' acc'
  | '{' :: r, ln, acc => scanCode rule (hole.map (· + 1)) '{' '{' r ln acc
  | '}' :: r, ln, acc =>
    match hole with
    | some 0 => (r, ln, acc)
    | some (d + 1) => scanCode rule (some d) '}' '}' r ln acc
    | none => scanCode rule none '}' '}' r ln acc
  | '\'' :: r, ln, acc =>
    if isIdRest prev then scanCode rule hole '\'' '\'' r ln acc else
    match r with
    | '\\' :: _ :: '\'' :: r' => scanCode rule hole '\'' '\'' r' ln acc
    | _ :: '\'' :: r' => scanCode rule hole '\'' '\'' r' ln acc
    | _ => scanCode rule hole '\'' '\'' r ln acc
  | c :: r, ln, acc =>
    let word := isIdFirst c || c == '«' || (c == '#' && (r.head?.map isIdFirst).getD false)
    if word && !isIdRest prev then
      let (tok, rest) := takeToken (c :: r)
      -- a name literal or a component after a dot is skipped whole, not judged
      let judged := prev != '.' && prev != '`'
      let acc := match (if judged then rule sig tok else none) with
        | some why => acc.push (ln, why)
        | none => acc
      let last := tok.back
      scanCode rule hole last last rest ln acc
    else scanCode rule hole c (if c == ' ' || c == '\t' then sig else c) r ln acc
/-- Scans a string literal after its opening quote, to the closing quote; in an interpolated
string (`interp`), the code in each `{…}` hole is scanned. -/
partial def scanString (rule : Char → String → Option String) (interp : Bool) :
    List Char → Nat → Array (Nat × String) → List Char × Nat × Array (Nat × String)
  | [], ln, acc => ([], ln, acc)
  | '"' :: r, ln, acc => (r, ln, acc)
  | '\\' :: _ :: r, ln, acc => scanString rule interp r ln acc
  | '\n' :: r, ln, acc => scanString rule interp r (ln + 1) acc
  | '{' :: r, ln, acc =>
    if interp then
      let (r', ln', acc') := scanCode rule (some 0) '{' '{' r ln acc
      scanString rule interp r' ln' acc'
    else scanString rule interp r ln acc
  | _ :: r, ln, acc => scanString rule interp r ln acc
end

/-- The tokens of a Lean source text that `rule` refuses (`refusal?` for the proofs,
`productRefusal?` for IDEiL's own modules), as `line: why`. -/
def scanSource (rule : Char → String → Option String) (src : String) : Array String :=
  let (_, _, hits) := scanCode rule none '\n' '\n' src.toList 1 #[]
  hits.map fun (ln, why) => s!"line {ln}: {why}"

/-! ## Reading the environment -/

/-- Whether `n` is a declaration the chapter shows: a theorem written in the source, decided by its
kind and origin rather than by its name. It is a theorem (`thmInfo`), not private, not an instance
(the style guide asks no docstring of instances, Prop-valued ones included), not the projection
of a Prop-valued structure field (documented as the field), and it has
declaration ranges of its own, which the elaborator records only for a declaration written in the
source: a lemma Lean generates (an equation or a match lemma, a nested proof abstracted as
`proof_1`, a function's `induct` principle, a `congr_simp` lemma) has none. Lean's
`Name.isInternalDetail` and `isReservedName` are kept as a second filter; both match the generated
forms exactly (`eq_1`, `proof_2`), so a source theorem named `eq_two` or `proof_of_le` is still
listed. -/
def isPublicTheorem (env : Environment) (n : Name) : IO Bool := do
  match env.find? n with
  | some (.thmInfo _) =>
    if isPrivateName n || n.isInternalDetail || isReservedName env n ||
        Meta.isInstanceCore env n || env.isProjectionFn n then
      return false
    let ctx : Core.Context := { fileName := "<proofs>", fileMap := default }
    let (rng, _) ← (findDeclarationRangesCore? n : CoreM _).toIO ctx { env }
    return rng.isSome
  | _ => return false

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

/-- Whether module `m` belongs to this proofs package (`IdeilProofs`): a definition made there and
named in a statement is a copy or a specification, never what a shipped program runs. -/
def isProofsModule (m : Name) : Bool := m.getRoot == `IdeilProofs

/-- The definitions a statement mentions: the constants in it of IDEiL's modules, and of this
package's own (`isProofsModule`), that are neither type-like (`isTypeLike`) nor instances (an
instance in a statement decides its `=` or `if`, it is not what the statement is about), sorted.
A definition of this package is listed so that the reach gate (`lake exe ideil-reach check`)
finds it run by no shipped program: such a statement passes only when the definition is a
specification named with its reason (`LeanTests/Reach/Allow.lean`, `specificationDefs`), so a
theorem about a copy of a product function made here never passes silently. -/
def subjectsOf (env : Environment) (type : Expr) : Array Name :=
  let consts := type.getUsedConstants.filter fun c =>
    match env.getModuleIdxFor? c with
    | some i =>
      let m := env.header.moduleNames[i.toNat]!
      -- (a matcher Lean made for a `match` in a statement is the statement's own, not a subject)
      (isIdeilModule m || (isProofsModule m && !c.isInternalDetail)) && !isTypeLike env c &&
        !Meta.isInstanceCore env c
    | none => false
  (consts.foldl (fun acc c => if acc.contains c then acc else acc.push c) #[]).qsort Name.lt

/-- Whether `impl` is how the compiler runs `c` because `c` is the constructor index `T.ctorIdx`
Lean generates for an inductive type `T` (`Lean.mkCtorIdx`): its implementation `T.ctorIdx._impl`,
an unsafe definition that reads the tag of the value's object (`getObjTagNat`). That is the
compiler's own representation of constructors, trusted as its compilation of `T.casesOn` is, so a
theorem that reaches `T.ctorIdx` is about what runs. -/
def compilerCtorIdx (env : Environment) (c impl : Name) : Bool :=
  (isCtorIdxCore? env c).isSome && impl == c.str "_impl" &&
    (env.find? impl).any fun ci =>
      ci.isUnsafe && ci.value?.any (·.getUsedConstants.contains ``getObjTagNat)

/-- How compiled code replaces definition `c`, if it does: `@[implemented_by]`, `@[extern]` or a
`@[csimp]` lemma that rewrites it. A theorem about such a definition is about its logical value,
not about what runs. Only a definition with a body counts: an `opaque` (the IO primitives) cannot
be unfolded by the kernel, so what is proved about it holds whatever runs in its place. The
constructor index Lean generates is not replaced in this sense (`compilerCtorIdx`). -/
def replacedBy? (env : Environment) (c : Name) : Option String :=
  if !(env.find? c matches some (.defnInfo _)) then none
  else if let some i := Compiler.getImplementedBy? env c then
    if compilerCtorIdx env c i then none else some s!"implemented_by {i}"
  else if isExtern env c then some "extern"
  else if ((Compiler.CSimp.ext.getState env).map.find? c).isSome then some "csimp"
  else none

/-- The definitions of the own code (constants of modules under one of `own`, the roots `Ideil`
and `IdeilGui` in the gate) that the expression `e` reaches: those it mentions, then those their
values mention, transitively. -/
partial def reached (env : Environment) (own : Array Name) (e : Expr) : Array Name :=
  let isOwn (c : Name) : Bool := match env.getModuleIdxFor? c with
    | some i => own.contains (env.header.moduleNames[i.toNat]!).getRoot
    | none => false
  let rec go (todo : List Name) (seen : NameSet) (out : Array Name) : Array Name :=
    match todo with
    | [] => out
    | c :: rest =>
      if seen.contains c || !isOwn c then go rest seen out else
      let next := ((env.find? c).bind (·.value?)).map (·.getUsedConstants.toList) |>.getD []
      go (next ++ rest) (seen.insert c) (out.push c)
  go e.getUsedConstants.toList {} #[]

/-- Splits a module docstring into its title (the first line, which must be `# Title`) and the
rest. -/
def splitTitle (doc : String) : Option (String × String) :=
  match (doc.trimAscii.toString.splitOn "\n") with
  | l :: rest =>
    if l.startsWith "# " then
      some ((l.drop 2).trimAscii.toString, ("\n".intercalate rest).trimAscii.toString)
    else none
  | [] => none

/-- The modules the chapter and the index leave out, though they are checked like the others:
the lemmas the proofs share, which are not about IDEiL's code. -/
def unlisted : Array Name := #[`IdeilProofs.Support]

/-- The source file of module `m` under the library's source directory `root`. -/
def sourceFile (root : System.FilePath) (m : Name) : System.FilePath :=
  (m.components.foldl (fun p c => p / c.toString) root).addExtension "lean"

/-- Checks the modules `mods` of `env` against the allow-list `allowed`; their sources are read
from below `root` for the source scan, and `own` names the roots of the code whose definitions a
theorem may not reach when compiled code replaces them (`replacedBy?`). -/
def check (env : Environment) (allowed : Array Name) (mods : Array Name)
    (root : System.FilePath) (own : Array Name) : IO Report := do
  let ctx : Core.Context := { fileName := "<proofs>", fileMap := default }
  let mut r : Report := {}
  for m in mods do
    let file := sourceFile root m
    match ← (IO.FS.readFile file).toBaseIO with
    | .ok src =>
      for hit in scanSource refusal? src do
        r := { r with faults := r.faults.push s!"{file}: {hit}" }
    | .error e => r := { r with faults := r.faults.push s!"{file}: cannot read the source: {e}" }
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
      if let some (.thmInfo t) := env.find? n then
        for c in reached env own t.type do
          if let some how := replacedBy? env c then
            let why := s!"{n}: is about {c}, which compiled code replaces ({how})"
            r := { r with faults := r.faults.push why }
      if ← isPublicTheorem env n then
        let doc? ← findDocString? env n
        if doc?.isNone then
          r := { r with faults := r.faults.push s!"{n}: a theorem without a docstring" }
        let (rng, _) ← (findDeclarationRanges? n : CoreM _).toIO ctx { env }
        let line := rng.map (·.selectionRange.pos.line) |>.getD 1
        let type := (env.find? n).map (·.type) |>.getD (.sort .zero)
        r := { r with shown := mixHash r.shown (hash s!"{n}{type}{doc?.getD ""}") }
        let thm : Thm :=
          { name := n, line, about := aboutModules env type, subjects := subjectsOf env type }
        thms := thms.push thm
    let sorted := thms.qsort fun a b => a.line < b.line
    unless unlisted.contains m do
      r := { r with mods := r.mods.push { name := m, title, body, thms := sorted } }
  return r

/-! ## Operations and their theorems -/

/-- A type whose values only its own operations make, each operation with a theorem about it. -/
structure Guarded where
  /-- The type. Its constructors must be private: outside its module, a value of it is then made
  only by the definitions of that module. -/
  type : Name
  /-- The namespace of the theorems. -/
  thms : Name
  /-- The theorem of an operation `op` is `thms` with `op`'s last name component and this suffix
  appended: `State.glyphs` ↦ `IdeilProofs.Gui.Caches.glyphs_view`. -/
  suffix : String
  /-- A constant that each theorem's statement must mention besides its operation: what the
  theorems state of the operations. -/
  about : Name
  /-- The references that hold a value of the type. Each must be private, so that only the
  definitions of its own module write it. -/
  refs : Array Name := #[]
  /-- The other declarations that make a value of the type without a theorem, each with its
  reason. -/
  exempt : Array (Name × String) := #[]

/-- The types whose operations the check holds to their theorems. The texture caches of the window
(`IdeilGui.CacheState.State`): each operation leaves the view as it is or makes its generation
larger (`IdeilProofs.Gui.Caches`), so a frame lowered from an older view is lowered again. -/
def guarded : Array Guarded :=
  #[{ type := `IdeilGui.CacheState.State, thms := `IdeilProofs.Gui.Caches, suffix := "_view",
      about := `IdeilGui.CacheState.State.view, refs := #[`IdeilGui.Caches.state],
      exempt := #[
        (`IdeilGui.CacheState.instInhabitedState, "a starting state: no state comes before it"),
        (`IdeilGui.CacheState.instInhabitedState.default,
          "the value of that instance, a starting state"),
        (`IdeilGui.CacheState.instEmptyCollectionState,
          "the empty caches, a starting state: no state comes before it"),
        (`IdeilGui.CacheState.State._sizeOf_inst,
          "the size Lean derives for each structure: it gives a number, not a state")] }]

/-- The module whose environment holds every declaration a shipped GUI runs: the root of the
product `ideil-gui-product`. -/
def productGuiRoot : Name := `IdeilGui.ProductMain

/-- The constants of the type `e`, with those of the values of the definitions it names whose type
is a sort (a type alias, `abbrev Op := State → State`), and so on through their values. -/
partial def typeConsts (env : Environment) (e : Expr) : NameSet :=
  let rec go (todo : List Name) (seen : NameSet) : NameSet :=
    match todo with
    | [] => seen
    | c :: rest =>
      if seen.contains c then go rest seen else
      let next := match env.find? c with
        | some (.defnInfo d) =>
          if d.type.getForallBody.isSort then d.value.getUsedConstants.toList else []
        | _ => []
      go (next ++ rest) (seen.insert c)
  go e.getUsedConstants.toList {}

/-- The declarations of `env`, in modules under the roots `own`, that make or hold a value of type
`t`: the definitions and opaque constants whose type, after its arguments, mentions `t` (`t`,
`t × α`, `Option t`, `IO.Ref t`, an instance of a class on `t`), also through a type alias
(`typeConsts`: `def forget : Op` with `abbrev Op := State → State`). Left out: the names that a
macro made (the action of an `initialize`), and the private declarations that Lean generates
(an internal name: the flat form of a private constructor), which no other module can use, and
the eliminators Lean generates for a type (`casesOn`, `noConfusion`), which take a value apart. A
private declaration written in the source is kept. Sorted. -/
def makersOf (env : Environment) (own : Array Name) (t : Name) : Array Name :=
  let found := env.constants.fold (init := #[]) fun acc n ci =>
    let isOwn := match env.getModuleIdxFor? n with
      | some i => own.contains (env.header.moduleNames[i.toNat]!).getRoot
      | none => false
    let isDef := match ci with
      | .defnInfo _ | .opaqueInfo _ => true
      | _ => false
    let user := privateToUserName n
    let generated := user.hasMacroScopes || (isPrivateName n && user.isInternal) ||
      isAuxRecursor env n || isNoConfusion env n
    if isOwn && isDef && !generated && (typeConsts env ci.type.getForallBody).contains t then
      acc.push n
    else acc
  found.qsort Name.lt

/-- The exemptions of the types `gs` whose reason is blank: an exemption states why the
declaration needs no theorem. -/
def blankReasons (gs : Array Guarded) : Array String :=
  gs.flatMap fun g => (g.exempt.filter (·.2.trimAscii.isEmpty)).map fun (e, _) =>
    s!"{e}: exempt from a theorem without a reason"

/-- The faults of the types `gs` in `env` (declarations of the roots `own`): an exemption without a
reason (`blankReasons`); a public constructor;
a reference that is not private; a declaration that makes a value of the type (`makersOf`) and is
neither a reference, nor exempt, nor the subject of its theorem (named by `Guarded.suffix`, its
statement mentioning both the declaration and `Guarded.about`). With `required`, a type missing
from `env` is a fault, and so is a reference or an exemption that names nothing (stale). -/
def coverFaults (env : Environment) (own : Array Name) (gs : Array Guarded) (required : Bool) :
    Array String := Id.run do
  let mut out := blankReasons gs
  for g in gs do
    let some (.inductInfo ti) := env.find? g.type
      | if required then out := out.push s!"{g.type}: not found, so its operations are not checked"
        continue
    for c in ti.ctors do
      unless isPrivateName c do
        out := out.push s!"{g.type}: its constructor {c} is public, so code outside its module \
          can make a value that no operation made"
    let mut refsSeen : Array Name := #[]
    let mut exemptSeen : Array Name := #[]
    for n in makersOf env own g.type do
      let user := privateToUserName n
      if g.refs.contains user then
        refsSeen := refsSeen.push user
        unless isPrivateName n do
          out := out.push s!"{user}: a reference to a {g.type} that is not private, so code \
            outside its module can write it past the operations"
        continue
      if g.exempt.any (·.1 == user) then
        exemptSeen := exemptSeen.push user
        continue
      let thm := g.thms.str ((user.componentsRev.headD .anonymous).toString ++ g.suffix)
      match env.find? thm with
      | some (.thmInfo t) =>
        let used := t.type.getUsedConstants
        unless used.contains n && used.contains g.about do
          out := out.push s!"{thm}: its statement does not mention both {user} and {g.about}"
      | _ =>
        out := out.push s!"{user}: makes a {g.type} and has no theorem {thm} (nor a reason in \
          ProofsCheck.guarded)"
    if required then
      for r in g.refs do
        unless refsSeen.contains r do
          out := out.push s!"{r}: listed as a reference to a {g.type}, but no declaration of \
            that name holds one (stale)"
      for (e, _) in g.exempt do
        unless exemptSeen.contains e do
          out := out.push s!"{e}: exempt from a theorem, but no declaration of that name makes \
            a {g.type} (stale)"
  return out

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
  s!"IDEiL has theorems about its own code. They are properties of its definitions, stated and
proved in Lean about those definitions as the source of IDEiL defines them. The reach gate
(`lake exe ideil-reach check`) checks each statement against what the shipped programs run:

* Almost all theorems are about definitions that a shipped program runs.
* One theorem (`wheelRun_total`) is about a fold that is written in `proofs/`, which no shipped
  program runs. `LeanTests/Reach/Allow.lean` names it, with the reason.
* A few theorems are lemmas about the string, list and array operations of Lean itself that the
  code of IDEiL uses.

The theorems are in a separate Lake package, `proofs/`. This package requires IDEiL, and IDEiL
never imports it. Thus the build of the app does not include them, and the modules of IDEiL itself
hold no theorems. This chapter lists all {nThm} public theorems, in {nMod} groups. The lemmas that
the proofs share (`IdeilProofs.Support`) and private lemmas are checked in the same way, but are
not listed.

A theorem covers what its statement says about the logical value of the definition. The app runs
that definition compiled. In compiled code, native implementations replace parts of the library of
core Lean, and IDEiL trusts these implementations here. No theorem is about a definition of IDEiL
that compiled code replaces (`implemented_by`, `extern`, `csimp`), and the gate refuses such a
theorem. For code in C, the statement is about a Lean model of the C expression. Code can read
the disk or serve requests. For such code, the statement is about a model of the disk or of the
state of the server, as each group says.

The code of IDEiL calls the string and array operations of Lean itself. For these calls, a theorem
is about the definitions of Lean for the operations. The running app uses the C implementations of
the same operations in the runtime instead. For example, take the theorems about the cut of a line
at a column (`Text.splitAtCol`) and about `String.extract`. They are about the model of Lean for
those operations, not about the C code that runs. That the two agree is a promise of Lean, not a
theorem here. The check on the real path is the differential editor test
(`LeanTests/EditDiff.lean`). This test runs the editor through the compiled operations and
compares each step with a model that uses lists of characters.

The `proofs` stage of the test gate of IDEiL (`scripts/proofs-check.sh`) checks the theorems on
each run:

* The package is built with warnings as errors.
* Each declaration of the built modules is exported with all that it uses. Then con-leche, the
  second checker of the editor of IDEiL, checks it in its own process. Thus no proof stands only on
  the word of the process that elaborated it.
* The axioms of each declaration are read from the built environment, as `#print axioms` reads
  them. They are compared with an allow-list of the three standard axioms of Lean: `propext`,
  `Classical.choice` and `Quot.sound`. Thus this step fails on a `sorry`, which rests on the axiom
  `sorryAx`. It also fails on an axiom declared in the package. It also fails on a proof by
  `native_decide`, which declares an axiom that trusts the compiled code that evaluated the
  statement.
* The sources are also scanned, examples included. The stage fails on `sorry`, `native_decide`,
  `bv_decide`, the options that hide a `sorry` or skip the kernel, and metaprograms that add
  declarations. It also fails on a theorem without a docstring.
* Some types change only through their operations. The stage fails when an operation of the state
  of the texture caches of the GUI (`IdeilGui.CacheState.State`) has no theorem. The theorem of an
  operation `op` is `IdeilProofs.Gui.Caches.op_view`, and its statement must mention the operation
  and the view of the state. The stage also fails when the constructor of the state is not
  private, or the reference that holds the caches (`IdeilGui.Caches.state`) is not private.

Each entry shows the statement of the theorem, which is what it proves, and its docstring. The
docstring says the same in words, and tells where the property stops. Where the two are different,
the statement is what the kernel checked. *About* links the API pages of the modules whose
definitions the statement mentions, and those pages link back here. The chapter is generated from
the package (`bash scripts/proofs-check.sh --update`). New pure code is written so that properties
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

/-- The theorems and the IDEiL definitions each statement mentions, which the reach gate checks
a shipped program runs (`lake exe ideil-reach check`): a comment line, then one row per theorem,
`<theorem>\t<definition> <definition> …` (empty after the tab when it mentions none), sorted. -/
def subjectsIndex (r : Report) : String := Id.run do
  let mut rows : Array String := #[]
  for m in r.mods do
    for t in m.thms do
      rows := rows.push s!"{t.name}\t{" ".intercalate (t.subjects.toList.map toString)}"
  let head := "# theorem, the IDEiL definitions its statement mentions: written by \
    `bash scripts/proofs-check.sh --update`; lake exe ideil-reach check reads it.\n"
  return head ++ "".intercalate ((rows.qsort (· < ·)).toList.map (· ++ "\n"))

/-! ## Entry points -/

/-- `enableInitializersExecution`, which importing with the extensions loaded needs; unsafe
because an initializer can run anything (here only the toolchain's and IDEiL's own). -/
unsafe def enableInitsUnsafe : IO Unit := enableInitializersExecution

@[implemented_by enableInitsUnsafe, inherit_doc enableInitsUnsafe]
opaque enableInits : IO Unit

/-- The roots of IDEiL's own code. -/
def ownRoots : Array Name := #[`Ideil, `IdeilGui]

/-- Imports `mods` and checks them against `allowed`, their sources read from below `root`, with
`own` the roots of the code under proof (`ownRoots`, and the plants' own root in the self-test),
and the operations of the types `cover` that the imports hold (`coverFaults`, a missing type
skipped). -/
def load (mods : Array Name) (allowed : Array Name) (root : System.FilePath)
    (own : Array Name := ownRoots) (cover : Array Guarded := #[]) : IO Report := do
  enableInits  -- each import switches initializers off again when it ends
  let env ← importModules (mods.map fun m => { module := m }) {} (loadExts := true)
  let r ← check env allowed mods root own
  return { r with faults := r.faults ++ coverFaults env own cover false }

/-- The faults of the types `guarded` in the environment of the shipped GUI's root
(`productGuiRoot`) with the modules `mods` of theorems: every declaration a shipped GUI can run
that makes a value of such a type has its theorem (`coverFaults`, each type required). Every
module the root imports is walked, whatever its root (`Ideil`, `IdeilGui` or another library of
the build), except the theorems' own (`IdeilProofs`). The import runs no initializer. -/
def coverProduct (mods : Array Name) : IO (Array String) := do
  let env ← importModules ((#[productGuiRoot] ++ mods).map fun m => { module := m }) {}
  let roots := env.header.moduleNames.foldl (init := #[]) fun acc m =>
    if m.getRoot == `IdeilProofs || acc.contains m.getRoot then acc else acc.push m.getRoot
  return coverFaults env roots guarded true

/-- Where the planted faults' sources are, from `proofs/` (the library `ProofsPlanted`'s
`srcDir`). -/
def plantedRoot : System.FilePath := "../tests/fixtures/proofs"

/-- The planted faults and what the check must say about each (a word its fault lines must
contain; `none`: it must pass). -/
def planted : List (Name × Option String) :=
  [(`ProofsPlanted.Clean, none),
   (`ProofsPlanted.Generated, none),
   (`ProofsPlanted.Sorry, some "sorryAx"),
   (`ProofsPlanted.Axiom, some "ProofsPlanted.Axiom.oracle"),
   (`ProofsPlanted.NativeDecide, some "native_decide"),
   (`ProofsPlanted.Undocumented, some "without a docstring"),
   (`ProofsPlanted.Untitled, some "no module docstring"),
   (`ProofsPlanted.SkipKernel, some "debug.skipKernelTC"),
   (`ProofsPlanted.BvDecide, some "bv_decide"),
   (`ProofsPlanted.NativeExample, some "native_decide"),
   (`ProofsPlanted.QuietSorry, some "warn.sorry"),
   (`ProofsPlanted.EqName, some "eq_two: a theorem without a docstring"),
   (`ProofsPlanted.PropInstance, none),
   (`ProofsPlanted.Replaced, some "ProofsPlanted.Replaced.nice, which compiled code replaces"),
   (`ProofsPlanted.CtorIdx, none),
   (`ProofsPlanted.OpWithoutTheorem,
     some "IdeilGui.CacheState.State.forget: makes a IdeilGui.CacheState.State and has no theorem"),
   (`ProofsPlanted.OpThroughAlias,
     some "IdeilGui.CacheState.State.forgetAll: makes a IdeilGui.CacheState.State and has no"),
   (`ProofsPlanted.TheoremOffTopic, some "its statement does not mention both"),
   (`ProofsPlanted.PublicCtor, some "its constructor ProofsPlanted.PublicCtor.Box.mk is public")]

/-- The planted types the self-test adds to `guarded`: one whose constructor is public. -/
def plantedGuarded : Array Guarded :=
  #[{ type := `ProofsPlanted.PublicCtor.Box, thms := `ProofsPlanted.PublicCtor, suffix := "_box",
      about := `ProofsPlanted.PublicCtor.Box.n }]

/-- The theorems the chapter must list for some planted modules (last name components, in source
order): a source theorem is listed whatever its name; an instance and generated lemmas are not. -/
def plantedListed : List (Name × List String) :=
  [(`ProofsPlanted.Generated, ["count_le"]), (`ProofsPlanted.EqName, ["eq_two"]),
   (`ProofsPlanted.PropInstance, ["holds_true", "pick"])]

/-- Source texts and the lines the scan with `refusal?` (`true`) or `productRefusal?` (`false`)
must report for them: what is code is seen, what is a comment, a docstring, a string, a character
or a name literal is not. -/
def scanCases : List (Bool × String × List Nat) :=
  [(true, "/-- no `sorry` here -/\n-- nor native_decide\nexample : True := trivial", []),
   (true, "def s := \"sorry, bv_decide\"\ndef c := '\"'\nexample : 1 = 1 := by native_decide", [3]),
   (true, "def t := s!\"{(by native_decide : 2 = 2)}\"\n/- /- nested -/ sorry -/ def u := 1", [1]),
   (true, "example : 4 = 4 := by decide +native\nset_option debug.skipKernelTC true", [1, 2]),
   (true, "def n := `sorry\nexample : True := by\n  sorry", [3]),
   (true, "theorem em' (p : Prop) : p ∨ ¬p := Classical.em p\ndef x := g.admit", []),
   (false, "def sample := \"theorem comm : 1 = 1 := rfl\"\n/-- a theorem -/\n" ++
     "theorem t : True :=\n  trivial", [3]),
   (false, "inductive K where\n  | theorem\n  | other\ndef k := `Lean.Parser.Command.«theorem»\n" ++
     "@[simp] private theorem u : True := trivial", [5])]

/-- The self-test: every planted module gets the verdict `planted` gives it, lists the theorems
`plantedListed` names, the scan reports the lines `scanCases` gives, an exemption without a reason
is refused, and `sorryAx` is refused even when it is on the allow-list. -/
def selftest : IO Bool := do
  let mut ok := true
  for (m, want) in planted do
    let r ← load #[m] allowedAxioms plantedRoot (ownRoots.push `ProofsPlanted)
      (guarded ++ plantedGuarded)
    let got := "; ".intercalate r.faults.toList
    let pass := match want with
      | none => r.faults.isEmpty && r.mods.all (·.thms.size > 0)
      | some w => (r.faults.any fun f => (f.splitOn w).length > 1)
    IO.println s!"{if pass then "ok  " else "FAIL"} {m}: {if got.isEmpty then "passes" else got}"
    ok := ok && pass
  for (m, want) in plantedListed do
    let r ← load #[m] allowedAxioms plantedRoot
    let got := r.mods.toList.flatMap fun md =>
      md.thms.toList.map fun t => (t.name.componentsRev.headD .anonymous).toString
    let pass := got == want
    IO.println s!"{if pass then "ok  " else "FAIL"} {m} lists {got}"
    ok := ok && pass
  for (proofs, src, want) in scanCases do
    let hits := scanSource (if proofs then refusal? else productRefusal?) src
    let got := hits.toList.map fun h => ((h.drop 5).takeWhile (· != ':')).toString.toNat!
    let pass := got == want
    IO.println s!"{if pass then "ok  " else "FAIL"} scan reports lines {got} of {repr src}"
    ok := ok && pass
  let blank := blankReasons <| plantedGuarded.map ({ · with exempt := #[(`ProofsPlanted.x, " ")] })
  let pass := blank.size == 1 && (blankReasons guarded).isEmpty
  IO.println s!"{if pass then "ok  " else "FAIL"} an exemption without a reason is refused"
  ok := ok && pass
  let r ← load #[`ProofsPlanted.Sorry] (allowedAxioms.push ``sorryAx) plantedRoot
  let pass := r.faults.any fun f => (f.splitOn "sorryAx").length > 1
  IO.println s!"{if pass then "ok  " else "FAIL"} sorryAx on the allow-list is still refused"
  return ok && pass

/-- The constants the modules `mods` declare, imported together from their `.olean` files: every
constant whose module is one of them, auxiliary ones included, without the unsafe ones and the
`partial` definitions (which no theorem can rest on: Lean's kernel lets no safe declaration use
them), sorted by name. What the second checker is to judge of those modules. -/
def ownNames (mods : Array Name) : IO (Array Name) := do
  let env ← importModules (mods.map fun m => { module := m }) {}
  let own := env.constants.fold (init := #[]) fun acc n ci =>
    let inMods := match env.getModuleIdxFor? n with
      | some i => mods.contains env.header.moduleNames[i.toNat]!
      | none => false
    let skipped := ci.isUnsafe || match ci with
      | .defnInfo d => d.safety == .partial
      | _ => false
    if inMods && !skipped then acc.push n else acc
  return own.qsort Name.lt

/-- The usage text. -/
def usage : String :=
  "usage: lake exe ideil-proofs-check --out DIR | --selftest | --names MODULE...   (run from \
    proofs/)"

end ProofsCheck

open ProofsCheck in
/-- Parses the arguments, runs the check or the self-test, sets the exit code. -/
def main (args : List String) : IO UInt32 := do
  initSearchPath (← findSysroot)
  match args with
  | ["--selftest"] =>
    return if ← selftest then 0 else 1
  | "--names" :: mods@(_ :: _) =>
    for n in ← ownNames (mods.toArray.map String.toName) do IO.println n
    return 0
  | ["--out", dir] =>
    let mods ← modulesUnder "." "IdeilProofs"
    if mods.isEmpty then
      IO.eprintln "ideil-proofs-check: no modules under IdeilProofs/ (run it from proofs/)"
      return 2
    let r ← load mods allowedAxioms "."
    let mut faults := r.faults
    for d in ["Ideil", "IdeilGui"] do
      for m in ← modulesUnder ".." d do
        let file := sourceFile ".." m
        for hit in scanSource productRefusal? (← IO.FS.readFile file) do
          faults := faults.push s!"{file}: {hit}"
    let r := { r with faults := faults ++ (← coverProduct mods) }
    IO.FS.createDirAll dir
    IO.FS.writeFile (System.FilePath.mk dir / "ProvedProperties.lean") (chapter r)
    IO.FS.writeFile (System.FilePath.mk dir / "proved.tsv") (index r)
    IO.FS.writeFile (System.FilePath.mk dir / "proved-subjects.tsv") (subjectsIndex r)
    let nThm := r.mods.foldl (· + ·.thms.size) 0
    for f in r.faults do IO.println s!"FAIL {f}"
    let allowed := ", ".intercalate (allowedAxioms.toList.map toString)
    IO.println s!"proofs: {nThm} theorems in {r.mods.size} modules, {r.decls} declarations; \
      axioms allowed: {allowed}; {r.faults.size} faults"
    return if r.faults.isEmpty then 0 else 1
  | _ =>
    IO.eprintln usage
    return 2
