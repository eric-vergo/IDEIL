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
  the shipped GUI (`productGuiRoot`) are imported with the theorems, and each definition of a
  module there that can name the type of the caches' state (`IdeilGui.CacheState.State`), whose
  result can hold a state, must be the subject of the theorem named for it
  (`State.glyphs` ↦ `IdeilProofs.Gui.Caches.glyphs_view`), whose statement has one of two forms
  (`templateFault?`): for every state `s` and every value of the other arguments,
  `(op s …).view = s.view`, or that or `s.view.gen < (op s …).view.gen` (on the state of a pair
  the operation gives, when that pair holds no other state). Whether a type can hold a state is
  decided by what it reduces to, every definition and instance unfolded (`canHold`), not by the
  constants it names: a type alias, `fam.T` with `def fam : Fam := ⟨State⟩`, an instance's type
  field, a constructor's field with the parameters as given (a wrapper
  `inductive Kept | of (s : State)` holds one, and so `capture : IO Kept` makes one), a reference
  whose argument can hold one. What reduction cannot decide (a dependent `if` on a variable, a
  field whose type is an earlier field, an opaque constant of a module that can name the state,
  the search's bounds) counts as able to hold one. A starting value is exempt with its reason,
  which must not be blank. The type's constructor must be private, and so must each reference
  that holds a state (`IdeilGui.Caches.state`): outside their modules, the operations are then
  the only changes of the caches.
* Inside the module of such a reference, every declaration whose value names it is listed with
  its reason (`Guarded.users`), and uses it only to read it with `ST.Ref.get` or to write it with
  `ST.Ref.modify` or `modifyGet` and a function whose result is made from the state it is given
  by the operations, also through a projection, a `match`, an `if` or a left fold
  (`refFaults`, `notMadeFrom?`): not with `set` or `swap`, not passed to another function, not
  with a constant, a starting or an older state. Each variable that a pattern of a `match` binds,
  whose type reduces to the state, is decided by itself: it is made so only when it occurs in the
  pattern of at least one value the `match` takes apart, and each such value is the given state,
  a state made so, or an operation applied to states made so. Which value it comes from is read
  from the matcher's type; the types of the values taken apart play no part, and a state of any
  other origin (a wrapper kept from before, a pair built in place, a fold's element) is refused.
  No such declaration that is public takes an argument whose type can hold a state, and the
  starting values (`{}`, `default`) are named only by the reference's initializer. A composition
  is followed only as far as these forms: an operation counts by its head constant, and any
  other function between the reference and the operations is refused.
* Not established: three kinds of value are taken to hold no state, though one may: a value of
  a type of a module that cannot name the state, applied only to plain types that hold none (a
  `Dynamic`); the result of a declaration whose type is one of its own binders (a type variable,
  a projection of a dictionary it is given); a value that holds one only through `unsafe` code.
  They are not seen by the makers rule or the public-argument rule. A write still cannot take a
  state out of one, since a state a pattern binds counts only when it comes from the given state
  or an operation's result, and the function that would take one out is not an operation. A
  metaprogram or `unsafe` code that names a private declaration is not looked for, and the
  reasons of the listed users and the exemptions are read in review.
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

open Lean Meta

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
  /-- The view of a value (a function of one argument of the type): what the theorems state of
  the operations. -/
  about : Name
  /-- The generation of a view (a function from the result of `about` to `Nat`), which the
  second form of a theorem compares (`templateFault?`). -/
  gen : Name
  /-- The references that hold a value of the type. Each must be private, so that only the
  definitions of its own module write it. -/
  refs : Array Name := #[]
  /-- Every declaration whose value names one of `refs`, each with what it does with the
  reference (`refFaults`). The initializer of a reference is not listed: it is found by its
  `init` attribute. -/
  users : Array (Name × String) := #[]
  /-- The other declarations that make a value of the type without a theorem, each with its
  reason. -/
  exempt : Array (Name × String) := #[]
  /-- The starting values among `exempt` (the empty state, the default one): no definition but
  the initializer of a reference names them (`refFaults`). -/
  starts : Array Name := #[]
deriving Inhabited

/-- The declarations of `IdeilGui.Caches` that name the reference of the caches
(`IdeilGui.Caches.state`), each with what it does with it: reads the view, or writes the state
with the operations named (`refFaults` checks the writes). -/
def cachesUsers : Array (Name × String) :=
  #[(`IdeilGui.Caches.view, "reads the view, for the other modules"),
    (`IdeilGui.Caches.memStats, "reads the counts of the mask store"),
    (`IdeilGui.Caches.ensure, "reads the state, to supply again what the view lacks"),
    (`IdeilGui.Caches.ensureLoop, "reads the view, to find the glyphs still missing"),
    (`IdeilGui.Caches.runBytes, "reads the view, to lower a run of cells"),
    (`IdeilGui.Caches.warm, "reads the editor font's em"),
    (`IdeilGui.Caches.uiMeasure, "reads the view, to measure text"),
    (`IdeilGui.Caches.uiAdvances, "reads the view, to measure text"),
    (`IdeilGui.Caches.glyphAdvance, "reads the view, for a glyph's advance"),
    (`IdeilGui.Caches.pictureFilter, "reads the view, for a picture's texture id"),
    (`IdeilGui.Caches.ensureGlyphs, "reads the view; writes with State.glyphs"),
    (`IdeilGui.Caches.ensureMetrics, "reads the view; writes with State.metricsPut"),
    (`IdeilGui.Caches.ensurePictures, "reads the view; writes with State.picturePut"),
    (`IdeilGui.Caches.refreshMono, "writes with State.setMono"),
    (`IdeilGui.Caches.setIcons, "writes with State.setIcons"),
    (`IdeilGui.Caches.clearAtlas, "writes with State.clearAtlas"),
    (`IdeilGui.Caches.touchDrawn, "writes with a fold of State.touch"),
    (`IdeilGui.Caches.memPut, "writes with State.maskPut and State.maskNoBytes"),
    (`IdeilGui.Caches.memHas, "writes with State.maskHas"),
    (`IdeilGui.Caches.pictureHas, "writes with State.pictureHas"),
    (`IdeilGui.Caches.picturePutBytes, "writes with State.picturePut")]

/-- The types whose operations the check holds to their theorems. The texture caches of the window
(`IdeilGui.CacheState.State`): each operation leaves the view as it is or makes its generation
larger (`IdeilProofs.Gui.Caches`), so a frame lowered from an older view is lowered again. -/
def guarded : Array Guarded :=
  #[{ type := `IdeilGui.CacheState.State, thms := `IdeilProofs.Gui.Caches, suffix := "_view",
      about := `IdeilGui.CacheState.State.view, gen := `IdeilGui.CacheState.View.gen,
      refs := #[`IdeilGui.Caches.state],
      users := cachesUsers,
      starts := #[`IdeilGui.CacheState.instInhabitedState,
        `IdeilGui.CacheState.instInhabitedState.default,
        `IdeilGui.CacheState.instEmptyCollectionState],
      exempt := #[
        (`IdeilGui.CacheState.instInhabitedState, "a starting state: no state comes before it"),
        (`IdeilGui.CacheState.instInhabitedState.default,
          "the value of that instance, a starting state"),
        (`IdeilGui.CacheState.instEmptyCollectionState,
          "the empty caches, a starting state: no state comes before it")] }]

/-- The module whose environment holds every declaration a shipped GUI runs: the root of the
product `ideil-gui-product`. -/
def productGuiRoot : Name := `IdeilGui.ProductMain

/-! ### Types that can hold a state -/

/-- What `canHold` keeps between questions: the final answers for closed types, the steps left in
the current question, and whether the search below the current type cut a cycle (an answer
"cannot" found below a cut is not final, so it is not kept). -/
structure HoldState where
  /-- Per module of the environment (by its index), whether it is the module of the guarded type
  or imports it, directly or not (`seesType`): only such a module can name the type. -/
  sees : Array Bool := #[]
  /-- The final answers for closed types (no free or meta variables). -/
  cache : Std.HashMap Expr Bool := {}
  /-- Per inductive type, the indices of its parameters that the type of no field which is not a
  proof mentions (`unusedParams`): those of a pointer (`ST.Ref`) or a phantom. -/
  unused : Std.HashMap Name (Array Nat) := {}
  /-- The steps left in the current question. -/
  steps : Nat := 0
  /-- Whether the search below the current type cut a cycle. -/
  cut : Bool := false

/-- The monad of the check of a guarded type: `MetaM` with what `canHold` keeps. -/
abbrev HoldM := StateRefT HoldState MetaM

/-- The steps `canHold` may take for one question. When they run out, the answer is "can hold",
which refuses rather than passes. -/
def holdSteps : Nat := 20000

/-- How deep `holdCore` may go below a question's type. Below that depth the answer is "can
hold", which refuses rather than passes. -/
def holdDepth : Nat := 256

/-- `t` in weak head normal form with every definition unfolded (irreducible ones and instances
included): the head the kernel can reduce `t` to. -/
def whnfAll (t : Expr) : MetaM Expr := withTransparency .all (whnf t)

/-- Per module of `env` (by its index), whether it is the module of the constant `ty` or imports
it, directly or not. A module comes after its imports in `env.header.moduleNames`, so one pass in
that order is enough. Another module cannot name `ty`, in the type or in the value of any of its
constants. -/
def seesType (env : Environment) (ty : Name) : Array Bool := Id.run do
  let some t := env.getModuleIdxFor? ty | return env.header.moduleNames.map fun _ => true
  let mut out : Array Bool := #[]
  for h : i in [0:env.header.moduleData.size] do
    let sees := i == t.toNat || env.header.moduleData[i].imports.any fun im =>
      match env.getModuleIdx? im.module with
      | some j => out[j.toNat]?.getD true
      | none => true
    out := out.push sees
  return out

/-- The indices of the parameters of the inductive type `ii` that the type of no field which is
not a proof mentions, in any constructor: the parameter of a pointer (`ST.Ref σ α`, whose data is
opaque and whose `α` occurs only in a proof) or of a phantom. A failure gives every index. -/
def unusedParams (ii : InductiveVal) : MetaM (Array Nat) := do
  let all := (List.range ii.numParams).toArray
  try
    let mut used : Array Bool := all.map fun _ => false
    for ctor in ii.ctors do
      let ci ← getConstInfo ctor
      used ← forallTelescope ci.type fun xs _ => do
        let mut used := used
        for x in xs.extract ii.numParams xs.size do
          let ft ← inferType x
          if ← isProp ft then continue
          for i in [0:ii.numParams] do
            if ft.containsFVar xs[i]!.fvarId! then used := used.set! i true
        return used
    return all.filter (!used[·]!)
  catch _ => return all

/-- The search of `canHold` from the type `t`. `neutral` are the variables that stand for a type
or a value chosen where the declaration is used (its own binders, the binders of a function type
or a family); `visiting` are the types whose search is open (meeting one again answers "cannot"
and marks the search as cut); with `top`, the answer is final for `t` even after a cut.

After `t` is reduced (`whnfAll`): a proposition, a sort or a literal holds nothing; a function
type holds what its result holds; a family what its body holds; `g.type` holds one; a variable
holds one unless it is neutral; an inductive type holds one when a parameter that no field uses
(`unusedParams`: a pointer's, a phantom's) has an argument that holds one, or when a field of a
constructor holds one, its parameters as given, except that a type of a module that cannot name
`g.type` (`seesType`), applied only to plain types that hold none, holds none; a recursor that
is stuck holds one when one of its minor premises does; a projection of a neutral variable holds
nothing; an opaque constant, an axiom or a definition that does not reduce holds nothing only
when it comes from a module that cannot name `g.type` and no argument holds one. Everything
else, a failed reduction and running out of steps or of depth included, answers "can hold". -/
def holdCore (g : Guarded) (neutral visiting : Array Expr) (top : Bool) (t : Expr) :
    Nat → HoldM Bool
  | 0 => return true
  | depth + 1 => do
    let st ← get
    if st.steps == 0 then return true
    set { st with steps := st.steps - 1 }
    let t ← try whnfAll t catch _ => return true
    if ← (try isProp t catch _ => pure false) then return false
    let closed := !t.hasFVar && !t.hasMVar
    if closed then
      if let some b := (← get).cache[t]? then return b
    if visiting.contains t then
      modify fun s => { s with cut := true }
      return false
    let saved := (← get).cut
    modify fun s => { s with cut := false }
    let env ← getEnv
    let sees := (← get).sees
    -- a constant of a module that cannot name `g.type`
    let blind (c : Name) : Bool := match env.getModuleIdxFor? c with
      | some i => !(sees[i.toNat]?.getD true)
      | none => false
    let again (ns : Array Expr) (u : Expr) : HoldM Bool :=
      holdCore g (neutral ++ ns) (visiting.push t) false u depth
    let isNeutral (e : Expr) : Bool := neutral.contains e
    -- the arguments: a type or a family that holds one; with `values`, a value whose type does
    let argsHold (args : Array Expr) (values : Bool) : HoldM Bool := do
      for a in args do
        let ty ← try inferType a catch _ => return true
        if ← (try isProp ty catch _ => pure false) then continue
        if ← (try isTypeFormerType ty catch _ => pure true) then
          if ← again #[] a then return true
        else if values then
          if ← again #[] ty then return true
      return false
    -- whether one of the arguments is a family or a value (not a plain type, not a proof)
    let notPlain (args : Array Expr) : HoldM Bool := args.anyM fun a => do
      let ty ← try inferType a catch _ => return true
      if ← (try isProp ty catch _ => pure false) then return false
      return !(← try whnfAll ty catch _ => pure ty).isSort
    -- a projection out of the stuck value `b`
    let stuckBase (b : Expr) : HoldM Bool := do
      let b ← try whnfAll b catch _ => return true
      match b.getAppFn with
      | .fvar _ => return !isNeutral b.getAppFn
      | .const c _ =>
        let atom := (env.find? c).any fun ci => ci matches .opaqueInfo _ | .axiomInfo _
        if atom && blind c then argsHold b.getAppArgs true else return true
      | _ => return true
    let r ← match t with
      | .sort _ | .lit _ => pure false
      | .fvar _ => pure !isNeutral t
      | .forallE .. => forallTelescope t fun xs b => again xs b
      | .lam .. => lambdaTelescope t fun xs b => again xs b
      | .proj _ _ b => stuckBase b
      | .app .. | .const .. =>
        let f := t.getAppFn
        let args := t.getAppArgs
        match f with
        | .fvar _ => if isNeutral f then argsHold args false else pure true
        | .proj _ _ b => stuckBase b
        | .const c lvls =>
          if c == g.type then pure true
          else if let some pi := env.getProjectionFnInfo? c then
            match args[pi.numParams]? with
            | some b => stuckBase b
            | none => pure true
          else match env.find? c with
            | some (.inductInfo ii) =>
              let params := args.extract 0 ii.numParams
              let unused ← match (← get).unused[c]? with
                | some u => pure u
                | none => do
                  let u ← unusedParams ii
                  modify fun s => { s with unused := s.unused.insert c u }
                  pure u
              -- a parameter no field uses (a pointer's) holds what its argument holds
              let pointer ← unused.anyM fun i => argsHold ((params[i]?).toArray) true
              if pointer then pure true
              else if blind c && !(← argsHold args true) && !(← notPlain args) then pure false
              else
                ii.ctors.anyM fun ctor => do
                  let cty ← try inferType (mkAppN (.const ctor lvls) params)
                    catch _ => return true
                  forallTelescope cty fun xs _ => xs.anyM fun x => do again #[] (← inferType x)
            | some (.recInfo ri) =>
              let lo := ri.numParams + ri.numMotives
              match args[lo + ri.numMinors + ri.numIndices]? with
              | none => pure true
              | some major =>
                -- the minors' binders are neutral when the major is made of neutral variables
                -- and constants that cannot name the state
                let open_ := major.hasAnyFVar (fun x => !isNeutral (.fvar x)) ||
                  major.getUsedConstants.any (!blind ·)
                (args.extract lo (lo + ri.numMinors)).anyM fun m =>
                  lambdaTelescope m fun xs b => again (if open_ then #[] else xs) b
            | some (.opaqueInfo _) | some (.axiomInfo _) | some (.defnInfo _)
            | some (.quotInfo _) =>
              if ← argsHold args true then pure true else pure !blind c
            | _ => pure true
        | _ => pure true
      | _ => pure true
    let cut := (← get).cut
    if closed && (r || !cut || top) then
      modify fun s => { s with cache := s.cache.insert t r }
    modify fun s => { s with cut := saved || cut }
    return r

/-- Whether a value of the type `t` can hold a value of `g.type`, decided by what `t` reduces to
in the kernel's sense, not by the constants it names (`holdCore` has the rules): `fam.T` with
`def fam : Fam := ⟨State⟩`, `Store.Snap Unit` with `instance : Store Unit := ⟨State⟩`, a field
`x : fam.T` of a structure, `IO.Ref (Option fam.T)`, a pair `(α : Type) × α` and a dependent
`if` that gives `State` all can hold one. `neutral` are the variables that stand for what the
user of a declaration chooses (its own binders): such a variable holds nothing by itself. Where
reduction cannot decide (a stuck term on a variable that is not neutral, an opaque constant of a
module that can name `g.type`, a failure, the steps `holdSteps` used up), the answer is "can
hold". -/
def canHold (g : Guarded) (neutral : Array Expr) (t : Expr) : HoldM Bool := do
  if (← get).sees.isEmpty then
    let env ← getEnv
    modify fun s => { s with sees := seesType env g.type }
  modify fun s => { s with steps := holdSteps, cut := false }
  holdCore g neutral #[] true t holdDepth

/-- Whether the result of a declaration of type `type` can hold a value of `g.type` (`canHold`,
the declaration's own binders neutral, so `def id (x : α) : α` holds none: what it gives comes
from its arguments). A failure answers "can hold". -/
def resultHolds (g : Guarded) (type : Expr) : HoldM Bool := do
  try forallTelescopeReducing type fun xs b => canHold g xs b catch _ => pure true

/-- Whether a declaration of type `type` takes an argument whose type can hold a value of
`g.type` (`canHold`, nothing neutral, so an argument of a type variable can hold one). A failure
answers "it does". -/
def argHolds (g : Guarded) (type : Expr) : HoldM Bool := do
  try forallTelescopeReducing type fun xs _ => xs.anyM fun x => do canHold g #[] (← inferType x)
  catch _ => pure true

/-- Whether the result of a declaration of type `type` is a reference (`ST.Ref`, so `IO.Ref`). -/
def isRefType (type : Expr) : MetaM Bool :=
  forallTelescopeReducing type fun _ b => return (← whnf b).isAppOf ``ST.Ref

/-- The declarations of `env`, in modules under the roots `own`, whose result can hold a value of
`g.type` (`resultHolds`): the definitions and opaque constants that give `g.type`, `g.type × α`,
`Option g.type`, `IO.Ref g.type`, an instance of a class with a field that holds one, a type with
a field that holds one, `IO` of such a type, also where only reduction shows it (a type alias,
`fam.T` with `def fam : Fam := ⟨State⟩`, an instance's type field). Only the modules that
can name `g.type` are read (`seesType`): a declaration of any other module can give a value of
`g.type` only from its arguments, as a function whose result is a type variable can, and a write
through it is refused because it is not an operation. Left out: the names that a
macro made (the action of an `initialize`), and the private declarations that Lean generates
(an internal name: the flat form of a private constructor), which no other module can use, and
the eliminators Lean generates for a type (`casesOn`, `noConfusion`), which take a value apart. A
private declaration written in the source is kept. Sorted. -/
def makersOf (env : Environment) (own : Array Name) (g : Guarded) : HoldM (Array Name) := do
  let sees := seesType env g.type
  let cands := env.constants.fold (init := #[]) fun acc n ci =>
    let isOwn := match env.getModuleIdxFor? n with
      | some i => own.contains (env.header.moduleNames[i.toNat]!).getRoot &&
        sees[i.toNat]?.getD true
      | none => false
    let isDef := match ci with
      | .defnInfo _ | .opaqueInfo _ => true
      | _ => false
    let user := privateToUserName n
    let generated := user.hasMacroScopes || (isPrivateName n && user.isInternal) ||
      isAuxRecursor env n || isNoConfusion env n
    if isOwn && isDef && !generated then acc.push (n, ci.type) else acc
  let mut found := #[]
  for (n, ty) in cands do
    if ← resultHolds g ty then found := found.push n
  return found.qsort Name.lt

/-- The exemptions and the listed users of a reference of the types `gs` whose reason is blank:
an exemption states why the declaration needs no theorem, and a user what it does with the
reference. -/
def blankReasons (gs : Array Guarded) : Array String :=
  gs.flatMap fun g =>
    (g.exempt.filter (·.2.trimAscii.isEmpty)).map (fun (e, _) =>
      s!"{e}: exempt from a theorem without a reason") ++
    (g.users.filter (·.2.trimAscii.isEmpty)).map fun (e, _) =>
      s!"{e}: listed as a user of a reference without a reason"

/-! ### The form of a theorem -/

/-- `e` with the projections `Prod.fst`, `Prod.snd` (as functions or as `Expr.proj`) taken off
its outside. -/
partial def peelProd (e : Expr) : Expr :=
  let e := e.consumeMData
  match e with
  | .proj ``Prod _ p => peelProd p
  | _ =>
    if e.isAppOfArity ``Prod.fst 3 || e.isAppOfArity ``Prod.snd 3 then peelProd e.appArg!
    else e

/-- How many values of `g.type` the type `t` holds, `t` reduced (`whnfAll`): one for `g.type`
itself, the sum of the components for a pair (`State × Cmds` one, `State × State` two,
`State × Kept` two when a `Kept` holds a state), at least one for any other type that can hold
one (`canHold`, nothing neutral: a type variable counts as one), none otherwise. -/
partial def statesIn (g : Guarded) (t : Expr) : HoldM Nat := do
  let t ← whnfAll t
  if t.isConstOf g.type then return 1
  if t.isAppOfArity ``Prod 2 then
    return (← statesIn g t.appFn!.appArg!) + (← statesIn g t.appArg!)
  return if ← canHold g #[] t then 1 else 0

/-- Why the statement `type` of the theorem of the operation `op` of `g` does not have one of the
two forms that `g`'s theorems take, or `none`. With `view := g.about` and `gen := g.gen`, after
the binders `∀ x₁ … xₙ` of the statement, its conclusion is

* `view X = view s`, or
* `view X = view s ∨ gen (view s) < gen (view X)`, the `<` of `Nat`,

where `s` is one of the binders, of type `g.type`, and `X` is `op` applied to binders only, each
once, `s` among them, possibly followed by the projections of a pair (`(s.glyphs rs out).1`)
and of type `g.type`. Every binder is an argument of `op`: a statement with a hypothesis, or
about chosen values of the other arguments, does not hold for every call of the operation. The
result of `op` holds one value of `g.type` (`statesIn`): a theorem about one state of a pair
says nothing of the other, which a write may keep. -/
def templateFault? (g : Guarded) (op : Name) (type : Expr) : HoldM (Option String) :=
  forallTelescope type fun xs body => do
    let isState (e : Expr) : MetaM Bool := do
      return (← whnfAll (← inferType e)).isConstOf g.type
    let viewArg? (e : Expr) : Option Expr :=
      let e := e.consumeMData
      if e.isAppOfArity g.about 1 then some e.appArg!.consumeMData else none
    let body := body.consumeMData
    let (eqn, lt?) :=
      if body.isAppOfArity ``Or 2 then (body.appFn!.appArg!.consumeMData, some body.appArg!)
      else (body, none)
    let some (_, lhs, rhs) := eqn.eq?
      | return some s!"its conclusion is not `{g.about} X = {g.about} s` (or that or a larger \
          generation)"
    let some s := viewArg? rhs
      | return some s!"the right side of its `=` is not `{g.about} s`"
    unless s.isFVar && xs.contains s && (← isState s) do
      return some s!"the right side of its `=` is the view of `{← ppExpr s}`, not of a state \
        `s : {g.type}` that the statement binds with ∀"
    let some x := viewArg? lhs
      | return some s!"the left side of its `=` is not `{g.about} X`"
    if let some lt := lt? then
      let lt := lt.consumeMData
      let args := lt.getAppArgs
      let genOf? (e : Expr) : Option Expr :=
        let e := e.consumeMData
        if e.isAppOfArity g.gen 1 then some e.appArg!.consumeMData else none
      unless lt.isAppOfArity ``LT.lt 4 && args[0]!.isConstOf ``Nat &&
          args[1]!.isConstOf ``instLTNat && genOf? args[2]! == some rhs.consumeMData &&
          genOf? args[3]! == some lhs.consumeMData do
        return some s!"the right side of its `∨` is not `{g.gen} ({g.about} s) < {g.gen} \
          ({g.about} X)` with the `<` of Nat and the X of its left side"
    let core := peelProd x
    unless core.getAppFn.isConstOf op do
      return some s!"its `X` is `{← ppExpr x}`, not {op} applied to the statement's binders"
    let args := core.getAppArgs
    for a in args do
      unless a.isFVar && xs.contains a do
        return some s!"{op} is applied to `{← ppExpr a}`, which is not a binder of the statement"
    unless args.size == (args.foldl (fun acc a => if acc.contains a then acc else acc.push a)
        #[]).size do
      return some s!"{op} is applied to one binder twice"
    unless args.contains s do
      return some s!"{op} is not applied to the state `{← ppExpr s}` of the right side"
    for b in xs do
      unless args.contains b do
        return some s!"its binder `{← ppExpr b}` is not an argument of {op} (a hypothesis or an \
          extra variable)"
    unless ← isState x do
      return some s!"its `X`, `{← ppExpr x}`, is not a {g.type}"
    let n ← forallTelescopeReducing (← getConstInfo op).type fun _ r => statesIn g r
    unless n == 1 do
      return some s!"the result of {op} holds {n} values of {g.type}, and the statement is \
        about one of them"
    return none

/-! ### The writes of a reference -/

/-- What Lean recorded of the matcher at the head of `e` (a `match` compiled to an auxiliary
definition), with the arguments of `e`. Read from the entries that the matcher's module exported,
since the check imports without running the extensions' import functions. -/
def matcherApp? (env : Environment) (e : Expr) : Option (Match.MatcherInfo × Array Expr) := do
  let .const c _ := e.getAppFn | none
  let i ← env.getModuleIdxFor? c
  let entry ← (Match.Extension.extension.getModuleEntries env i).find? (·.name == c)
  return (entry.info, e.getAppArgs)

/-- Whether the type of `e` reduces to `g.type` (`whnfAll`: also through an irreducible
definition, `fam.T` or an instance's type field). -/
def isStateOf (g : Guarded) (e : Expr) : MetaM Bool := do
  return (← whnfAll (← inferType e)).isConstOf g.type

/-- The part of `e`, after the projections `proj` of pairs (`0` the first component, the first
projection to apply first), that is not a state made by the operations `ops` from the states
`goods`, or `none` when it is one. Such a state is one of `goods`; an operation applied to
arguments whose values of `g.type` are such states (at least one), or a component of the pair it
gives; a left fold (`Array.foldl`, `List.foldl`) whose start is one and whose step makes its
result from its accumulator so; an `if` whose branches are; a `match` whose alternatives are; a
`let` (its value put in). Anything else is the answer: a constant state (`{}`, `default`), a
state that the function did not get (an older state kept in a variable), a pair built of such a
state, a state taken out of a value by any other function.

A variable that a pattern of a `match` binds, whose type reduces to `g.type` (`isStateOf`), is
decided by itself, from the values the `match` takes apart: it counts as such a state only when
it occurs in the pattern of at least one of them, and each value in whose pattern it occurs is
itself such a state, or an operation applied as above (or a component of its pair). Which value a
variable comes from is read from the matcher's type, whose alternatives end in the motive applied
to the patterns. The types of the values taken apart play no part: a variable bound from any
other value (a wrapper kept from before, whatever its type looks like, a pair built in place, a
fold's element) is not such a state, and returning it is the answer. Every argument of an
alternative is opened, the equation of `match h : e with` included. -/
partial def notMadeFrom? (g : Guarded) (ops : NameSet) (goods : Array Expr)
    (proj : List Nat) (e : Expr) (fuel : Nat := 64) : MetaM (Option Expr) := do
  let e := e.consumeMData.headBeta
  if fuel == 0 then return some e
  let again (goods : Array Expr) (proj : List Nat) (e : Expr) :=
    notMadeFrom? g ops goods proj e (fuel - 1)
  let opHead (a : Expr) : Bool := match a.consumeMData.getAppFn with
    | .const c _ => ops.contains c
    | _ => false
  -- an operation's result: each argument of the type made so, at least one
  let viaOp (app : Expr) : MetaM (Option Expr) := do
    let mut any := false
    for a in app.getAppArgs do
      if ← isStateOf g a then
        any := true
        if let some bad ← again goods [] a then return some bad
    return if any then none else some app
  let fold (step init : Expr) : MetaM (Option Expr) := do
    unless proj.isEmpty do return some e
    if let some bad ← again goods [] init then return some bad
    let .forallE _ _ b1 _ ← whnf (← inferType step) | return some step
    withLocalDeclD `acc (.const g.type []) fun acc =>
      withLocalDeclD `x b1.bindingDomain! fun x =>
        again (goods.push acc) [] (mkApp2 step acc x).headBeta
  if proj.isEmpty && goods.contains e then return none
  if let some (info, args) := matcherApp? (← getEnv) e then
    let discrs := args.extract (info.numParams + 1) info.getFirstAltPos
    let alts := args.extract info.getFirstAltPos (info.getFirstAltPos + info.numAlts)
    unless args.size == info.arity do return some e
    -- each value taken apart: whether it is a state made so, or an operation's result on such
    let made ← discrs.mapM fun d => do
      if ← isStateOf g d then return (← again goods [] d).isNone
      return opHead d && (← viaOp d.consumeMData).isNone
    -- the alternatives' types, the motive a variable: each ends in the motive applied to the
    -- patterns, one per value taken apart
    let mt ← inferType (mkAppN e.getAppFn (args.extract 0 info.numParams))
    let .forallE _ motiveTy _ _ ← whnf mt | return some e
    let bad? : Option Expr ← withLocalDeclD `motive motiveTy fun motive => do
      let rest ← instantiateForall mt (#[motive] ++ discrs)
      forallBoundedTelescope rest info.numAlts fun hs _ => do
        if hs.size != info.numAlts then return some e
        for h : i in [0:alts.size] do
          let alt := alts[i]
          let altTy ← inferType hs[i]!
          let bad ← forallTelescope altTy fun ys res => do
            let pats := res.getAppArgs
            unless res.getAppFn == motive && pats.size == discrs.size do return some alt
            lambdaBoundedTelescope alt ys.size fun xs body => do
              if xs.size != ys.size then return some alt
              let mut gs := goods
              for k in [0:xs.size] do
                let x := xs[k]!
                unless ← isStateOf g x do continue
                let some y := ys[k]? | continue
                let from_ := (List.range pats.size).filter fun j =>
                  pats[j]!.containsFVar y.fvarId!
                if !from_.isEmpty && from_.all (made[·]!) then gs := gs.push x
              again gs proj body
          if bad.isSome then return bad
        return none
    return bad?
  match e with
  | .letE _ _ v b _ => again goods proj (b.instantiate1 v)
  | .proj ``Prod i p => again goods (i :: proj) p
  | _ =>
    let args := e.getAppArgs
    if e.isAppOfArity ``Prod.fst 3 then again goods (0 :: proj) args[2]!
    else if e.isAppOfArity ``Prod.snd 3 then again goods (1 :: proj) args[2]!
    else if e.isAppOfArity ``Prod.mk 4 then
      match proj with
      | i :: rest => again goods rest args[2 + min i 1]!
      | [] => return some e
    else if opHead e then viaOp e
    else if e.isAppOfArity ``ite 5 then
      if let some bad ← again goods proj args[3]! then return some bad
      again goods proj args[4]!
    else if e.isAppOfArity ``Array.foldl 7 then fold args[2]! args[3]!
    else if e.isAppOfArity ``List.foldl 5 then fold args[2]! args[3]!
    else return some e

/-- The faults of the write by `user` of the reference `ref` (a value of `g.type`) with the
function `f` of `ST.Ref.modify` (`get := false`, `f : α → α`) or `ST.Ref.modifyGet`
(`f : α → β × α`): the state it gives back must be made from the state it gets by the
operations `ops` (`notMadeFrom?`). -/
def writeFaults (g : Guarded) (ops : NameSet) (user ref : Name) (f : Expr) (get : Bool) :
    MetaM (Array String) :=
  withLocalDeclD `s (.const g.type []) fun s => do
    let body := (mkApp f s).headBeta
    match ← notMadeFrom? g ops #[s] (if get then [1] else []) body with
    | none => return #[]
    | some bad =>
      let one (e : Expr) : MetaM String := do
        let lines := (toString (← ppExpr e)).splitOn "\n"
        return " ".intercalate (lines.map (·.trimAscii.toString))
      return #[s!"{user}: writes {ref} with `{← one f}`, whose state `{← one bad}` is not \
        made from the state it is given by the operations of {g.type} (an older or a starting \
        state, or a write past them)"]

/-- The faults of the uses of the reference constant `ref` (user name `refName`) in the
expression `e` of the value of `user`: the reference may only be the reference argument of
`ST.Ref.get` (a read), `ST.Ref.modify` and `ST.Ref.modifyGet` (writes, `writeFaults`). Any other
use (`set`, `swap`, `take`, the reference passed to a function or bound to a name) is a
fault. -/
partial def useFaults (g : Guarded) (ops : NameSet) (user ref refName : Name) (e : Expr) :
    MetaM (Array String) := do
  let go := useFaults g ops user ref refName
  match e with
  | .const c _ =>
    return if c == ref then #[s!"{user}: uses {refName} other than as the reference of \
      ST.Ref.get, modify or modifyGet (bound or passed on), which the check does not follow"]
    else #[]
  | .mdata _ b | .proj _ _ b => go b
  | .lam n t b bi | .forallE n t b bi =>
    let ft ← go t
    withLocalDecl n bi t fun x => return ft ++ (← go (b.instantiate1 x))
  | .letE n t v b _ =>
    let fv := (← go t) ++ (← go v)
    withLetDecl n t v fun x => return fv ++ (← go (b.instantiate1 x))
  | .app .. =>
    let fn := e.getAppFn
    let args := e.getAppArgs
    let some i := args.findIdx? (·.consumeMData.isConstOf ref)
      | return (← go fn) ++ (← args.foldlM (fun acc a => return acc ++ (← go a)) #[])
    let mut out := #[]
    match fn with
    | .const ``ST.Ref.get _ => pure ()
    | .const ``ST.Ref.modify _ | .const ``ST.Ref.modifyGet _ =>
      match args[i + 1]? with
      | some f => out := out ++ (← writeFaults g ops user refName f
          (fn.isConstOf ``ST.Ref.modifyGet))
      | none => out := out.push s!"{user}: passes {refName}'s write on unapplied"
    | _ =>
      let what ← match fn with
        | .const c _ => pure (toString c)
        | _ => do pure (toString (← ppExpr fn))
      out := out.push s!"{user}: writes or passes {refName} with {what} (only ST.Ref.get, \
        modify and modifyGet with an operation are allowed)"
    for j in [0:args.size] do
      unless j == i do out := out ++ (← go args[j]!)
    return out
  | _ => return #[]

/-- The faults of the references `g.refs` in `env` (declarations of the roots `own`), with `ops`
the operations of `g.type`:

* every declaration whose value names a reference (other than the reference and its
  initializer, the action of its `init` attribute) is listed in `g.users` with its reason;
* each of them uses the reference only as `useFaults` allows: reads, and writes with
  `ST.Ref.modify` or `modifyGet` of a function whose result is made from its argument by the
  operations (`notMadeFrom?`);
* none of them that is public takes an argument whose type can hold a value of `g.type`
  (`argHolds`: by reduction, and an argument of a type variable can);
* the starting values `g.starts` appear in the value of no definition but the initializer of a
  reference and the starting values themselves.

With `required`, a listed user that names nothing is a fault (stale). -/
def refFaults (env : Environment) (own : Array Name) (g : Guarded) (ops : NameSet)
    (required : Bool) : HoldM (Array String) := do
  let refs := env.constants.fold (init := #[]) fun acc n _ =>
    if g.refs.contains (privateToUserName n) then acc.push n else acc
  let inits := refs.filterMap (getInitFnNameFor? env ·)
  let isOwn (n : Name) : Bool := match env.getModuleIdxFor? n with
    | some i => own.contains (env.header.moduleNames[i.toNat]!).getRoot
    | none => false
  let mut out := #[]
  let mut seen : Array Name := #[]
  for (n, ci) in env.constants.toList do
    if refs.contains n || inits.contains n then continue
    let some v := ci.value? (allowOpaque := true) | continue
    let used := v.getUsedConstants
    let user := privateToUserName n
    if isOwn n && !g.starts.contains user && !(ci matches .thmInfo _) then
      for c in g.starts do
        if used.any (privateToUserName · == c) then
          out := out.push s!"{user}: names the starting value {c}, which only the initializer \
            of a reference may name"
    for r in refs do
      unless used.contains r do continue
      let refName := privateToUserName r
      if g.users.any (·.1 == user) then seen := seen.push user
      else out := out.push s!"{user}: names the reference {refName} and is not listed with its \
        reason (ProofsCheck.guarded, users)"
      if !isPrivateName n && (← argHolds g ci.type) then
        out := out.push s!"{user}: is public, takes a value that can hold a {g.type} and names \
          the reference {refName}, so any state can reach it"
      out := out ++ (← useFaults g ops user r refName v)
  if required then
    for (u, _) in g.users do
      unless seen.contains u do
        out := out.push s!"{u}: listed as a user of a reference of {g.type}, but no declaration \
          of that name names one (stale)"
  return out

/-- The faults of the guarded type `g` in `env` (declarations of the roots `own`), for
`coverFaults`: a reference that is not private; a reference (`ST.Ref`) whose result can hold a
value of `g.type` and is not one of `g.refs`; a declaration whose result can hold one
(`makersOf`) and is neither a reference, nor exempt, nor the subject of its theorem (named by
`Guarded.suffix`, its statement mentioning both the declaration and `Guarded.about`, in one of
the two forms, `templateFault?`); the faults of the references (`refFaults`). With `required`, a
reference or an exemption that names nothing is a fault (stale). -/
def typeFaults (env : Environment) (own : Array Name) (g : Guarded) (required : Bool) :
    HoldM (Array String) := do
  let mut out := #[]
  let mut refsSeen : Array Name := #[]
  let mut exemptSeen : Array Name := #[]
  let makers ← makersOf env own g
  let ops := makers.foldl (init := ({} : NameSet)) fun acc n =>
    let user := privateToUserName n
    if g.refs.contains user || g.exempt.any (·.1 == user) then acc else acc.insert n
  out := out ++ (← refFaults env own g ops required)
  for n in makers do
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
      if !(used.contains n && used.contains g.about) then
        out := out.push s!"{thm}: its statement does not mention both {user} and {g.about}"
      else if let some why ← templateFault? g n t.type then
        out := out.push s!"{thm}: its statement is not of the form of the theorems of \
          {g.type}: {why}"
    | _ =>
      let ty := (env.find? n).map (·.type) |>.getD (.sort .zero)
      if ← (try isRefType ty catch _ => pure false) then
        out := out.push s!"{user}: a reference that can hold a {g.type} and is not one of its \
          guarded references (ProofsCheck.guarded, refs)"
      else
        out := out.push s!"{user}: its result can hold a {g.type}, and it has no theorem \
          {thm} (nor a reason in ProofsCheck.guarded)"
  if required then
    for r in g.refs do
      unless refsSeen.contains r do
        out := out.push s!"{r}: listed as a reference to a {g.type}, but no declaration of \
          that name holds one (stale)"
    for (e, _) in g.exempt do
      unless exemptSeen.contains e do
        out := out.push s!"{e}: exempt from a theorem, but no declaration of that name can \
          give a {g.type} (stale)"
  return out

/-- The faults of the types `gs` in `env` (declarations of the roots `own`): an exemption without a
reason (`blankReasons`); a public constructor; and the faults of each type's declarations and
references (`typeFaults`). With `required`, a type missing from `env` is a fault, and so is a
reference or an exemption that names nothing (stale). -/
def coverFaults (env : Environment) (own : Array Name) (gs : Array Guarded) (required : Bool) :
    IO (Array String) := do
  let ctx : Core.Context := { fileName := "<proofs>", fileMap := default, maxHeartbeats := 0 }
  let mut out := blankReasons gs
  for g in gs do
    let some (.inductInfo ti) := env.find? g.type
      | if required then out := out.push s!"{g.type}: not found, so its operations are not checked"
        continue
    for c in ti.ctors do
      unless isPrivateName c do
        out := out.push s!"{g.type}: its constructor {c} is public, so code outside its module \
          can make a value that no operation made"
    let (fs, _) ← (((typeFaults env own g required).run' {}).run' {} {}).toIO ctx { env }
    out := out ++ fs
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
  operation `op` is `IdeilProofs.Gui.Caches.op_view`. Its statement must be about each state `s`
  and each value of the other arguments. It must say that the view after `op` is the view of `s`,
  or that it is the view of `s` or has a larger generation. The stage also fails when the
  constructor of the state is not private, or the reference that holds the caches
  (`IdeilGui.Caches.state`) is not private.
* The stage also examines each use of that reference. Each definition that uses it must be on a
  list, with its reason. A definition can read the reference. It can write the reference only
  with a function that makes the new state from the state that it gets, with the operations. The
  stage fails on a write of a constant state, of the starting state or of an older state, and on
  a reference that is given to a different function. It also fails when a public definition that
  uses the reference takes a state, and when a definition other than the initializer of the
  reference uses the starting state.
* A value of a different type can hold a state, for example in a field of a wrapper type. The
  stage reduces each type as the kernel does. Thus it also finds a state behind a definition or
  an instance. When it cannot reduce a type, it counts the type as one that can hold a state. It
  fails when a definition makes such a value without a theorem. It also fails when a public
  definition that uses the reference takes such a value. In a `match`, each variable of the type
  of the state must come from the given state or from the result of an operation. The stage does
  not find a state in some values of types from modules that cannot name the state, for example
  a `Dynamic` value. But a write cannot take the state out of such a value, because the stage
  refuses the function that does it.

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
  return { r with faults := r.faults ++ (← coverFaults env own cover false) }

/-- The faults of the types `guarded` in the environment of the shipped GUI's root
(`productGuiRoot`) with the modules `mods` of theorems: every declaration a shipped GUI can run
whose result can hold a value of such a type has its theorem (`coverFaults`, each type
required). Every module the root imports is walked, whatever its root (`Ideil`, `IdeilGui` or
another library of the build), except the theorems' own (`IdeilProofs`), as far as it can name
the type (`makersOf`). The import runs no initializer. -/
def coverProduct (mods : Array Name) : IO (Array String) := do
  let env ← importModules ((#[productGuiRoot] ++ mods).map fun m => { module := m }) {}
  let roots := env.header.moduleNames.foldl (init := #[]) fun acc m =>
    if m.getRoot == `IdeilProofs || acc.contains m.getRoot then acc else acc.push m.getRoot
  coverFaults env roots guarded true

/-- Where the planted faults' sources are, from `proofs/` (the library `ProofsPlanted`'s
`srcDir`). -/
def plantedRoot : System.FilePath := "../tests/fixtures/proofs"

/-- The planted faults and what the check must say about each: words that its fault lines must
contain, each in one of them (none: it must pass). -/
def planted : List (Name × List String) :=
  [(`ProofsPlanted.Clean, []),
   (`ProofsPlanted.Generated, []),
   (`ProofsPlanted.Sorry, ["sorryAx"]),
   (`ProofsPlanted.Axiom, ["ProofsPlanted.Axiom.oracle"]),
   (`ProofsPlanted.NativeDecide, ["native_decide"]),
   (`ProofsPlanted.Undocumented, ["without a docstring"]),
   (`ProofsPlanted.Untitled, ["no module docstring"]),
   (`ProofsPlanted.SkipKernel, ["debug.skipKernelTC"]),
   (`ProofsPlanted.BvDecide, ["bv_decide"]),
   (`ProofsPlanted.NativeExample, ["native_decide"]),
   (`ProofsPlanted.QuietSorry, ["warn.sorry"]),
   (`ProofsPlanted.EqName, ["eq_two: a theorem without a docstring"]),
   (`ProofsPlanted.PropInstance, []),
   (`ProofsPlanted.Replaced, ["ProofsPlanted.Replaced.nice, which compiled code replaces"]),
   (`ProofsPlanted.CtorIdx, []),
   (`ProofsPlanted.OpWithoutTheorem,
     ["IdeilGui.CacheState.State.forget: its result can hold a IdeilGui.CacheState.State, and \
       it has no theorem"]),
   (`ProofsPlanted.OpThroughAlias,
     ["IdeilGui.CacheState.State.forgetAll: its result can hold a IdeilGui.CacheState.State"]),
   (`ProofsPlanted.TheoremOffTopic, ["its statement does not mention both"]),
   (`ProofsPlanted.TheoremTautology,
     ["forgetT_view: its statement is not of the form", "the right side of its `=` is the view \
       of `s.forgetT`"]),
   (`ProofsPlanted.TheoremAboutConstant,
     ["forgetK_view: its statement is not of the form", "the right side of its `=` is the view \
       of `∅`"]),
   (`ProofsPlanted.TheoremNarrowed,
     ["forgetF_view: its statement is not of the form", "is applied to `true`, which is not a \
       binder", "forgetH_view: its statement is not of the form", "is not an argument of"]),
   (`ProofsPlanted.TheoremShapes,
     ["forgetP_view: its statement is not of the form", "holds 2 values of",
      "forgetD_view: its statement is not of the form", "is applied to one binder twice"]),
   (`ProofsPlanted.PublicCtor, ["its constructor ProofsPlanted.PublicCtor.Box.mk is public"]),
   (`ProofsPlanted.Cell, []),
   (`ProofsPlanted.RefSet,
     ["RefSet.reset: writes or passes ProofsPlanted.RefSet.cell with ST.Ref.set",
      "RefSet.swapIn: writes or passes ProofsPlanted.RefSet.cell with ST.Ref.swap",
      "RefSet.reset: names the starting value ProofsPlanted.Cell.instEmptyCollectionCell"]),
   (`ProofsPlanted.RefRollback,
     ["RefRollback.rollback: writes ProofsPlanted.RefRollback.cell with `fun x => old`",
      "RefRollback.rollbackBumped: writes ProofsPlanted.RefRollback.cell with"]),
   (`ProofsPlanted.RefDefault,
     ["RefDefault.resetDefault: writes ProofsPlanted.RefDefault.cell with",
      "RefDefault.resetEmpty: writes ProofsPlanted.RefDefault.cell with",
      "RefDefault.resetDefault: names the starting value ProofsPlanted.Cell.instInhabitedCell"]),
   (`ProofsPlanted.RefSetRaw,
     ["RefSetRaw.setRaw: is public, takes a value that can hold a ProofsPlanted.Cell.Cell",
      "RefSetRaw.sendFrame: names the starting value"]),
   (`ProofsPlanted.RefUnlisted,
     ["RefUnlisted.bumpTwice: names the reference ProofsPlanted.RefUnlisted.cell and is not \
       listed"]),
   (`ProofsPlanted.RefPassed,
     ["RefPassed.leak: writes or passes ProofsPlanted.RefPassed.cell with \
       ProofsPlanted.RefPassed.put"]),
   (`ProofsPlanted.RefBranches,
     ["RefBranches.foldOld: writes ProofsPlanted.RefBranches.cell with",
      "RefBranches.elseOld: writes ProofsPlanted.RefBranches.cell with",
      "RefBranches.matchOld: writes ProofsPlanted.RefBranches.cell with"]),
   (`ProofsPlanted.RefStartValue,
     ["RefStartValue.hitFresh: names the starting value \
       ProofsPlanted.Cell.instEmptyCollectionCell"]),
   (`ProofsPlanted.RefWrapped,
     ["RefWrapped.rollbackWrapped: writes ProofsPlanted.RefWrapped.cell with",
      "RefWrapped.restore: writes ProofsPlanted.RefWrapped.cell with",
      "RefWrapped.restore: is public, takes a value that can hold a \
        ProofsPlanted.Cell.Cell"]),
   (`ProofsPlanted.RefWrappedNested,
     ["RefWrappedNested.rollbackShelved: writes ProofsPlanted.RefWrappedNested.cell with",
      "RefWrappedNested.rollbackFolded: writes ProofsPlanted.RefWrappedNested.cell with",
      "RefWrappedNested.restoreShelf: writes ProofsPlanted.RefWrappedNested.cell with",
      "RefWrappedNested.restoreShelf: is public, takes a value that can hold a \
        ProofsPlanted.Cell.Cell",
      "RefWrappedNested.shelve: its result can hold a ProofsPlanted.Cell.Cell, and it has no \
        theorem"]),
   (`ProofsPlanted.WrapperMaker,
     ["WrapperMaker.capture: its result can hold a ProofsPlanted.Cell.Cell, and it has no theorem",
      "WrapperMaker.keep: its result can hold a ProofsPlanted.Cell.Cell, and it has no theorem"]),
   (`ProofsPlanted.RefHiddenField,
     ["has no theorem ProofsPlanted.Cell.keepH_cell",
      "RefHiddenField.restoreH: writes ProofsPlanted.RefHiddenField.cell with",
      "RefHiddenField.restoreH: is public, takes a value that can hold a \
        ProofsPlanted.Cell.Cell"]),
   (`ProofsPlanted.RefHiddenClass,
     ["has no theorem ProofsPlanted.Cell.keepS_cell",
      "RefHiddenClass.restoreS: writes ProofsPlanted.RefHiddenClass.cell with"]),
   (`ProofsPlanted.RefHiddenSecondRef,
     ["RefHiddenSecondRef.backup: a reference that can hold a ProofsPlanted.Cell.Cell",
      "RefHiddenSecondRef.undo: writes ProofsPlanted.RefHiddenSecondRef.cell with"]),
   (`ProofsPlanted.RefHiddenFold,
     ["RefHiddenFold.restoreFold: writes ProofsPlanted.RefHiddenFold.cell with"]),
   (`ProofsPlanted.RefHiddenOnly,
     ["RefHiddenOnly.restoreOnly: writes ProofsPlanted.RefHiddenOnly.cell with"]),
   (`ProofsPlanted.MatchEquation, []),
   (`ProofsPlanted.MakerDependent,
     ["has no theorem ProofsPlanted.Cell.pickIf_cell",
      "has no theorem ProofsPlanted.Cell.keepSigma_cell",
      "has no theorem ProofsPlanted.Cell.keepSome_cell"])]

/-- The planted modules of the reference check (`ProofsPlanted.Cell` and those importing it),
each holding a reference `cell` of its own. -/
def plantedCellMods : Array Name :=
  #[`Cell, `RefSet, `RefRollback, `RefDefault, `RefSetRaw, `RefUnlisted, `RefPassed,
    `RefStartValue, `RefBranches, `RefWrapped, `RefWrappedNested, `WrapperMaker, `RefHiddenField,
    `RefHiddenClass, `RefHiddenSecondRef, `RefHiddenFold, `RefHiddenOnly, `MatchEquation]

/-- The planted types the self-test adds to `guarded`: one whose constructor is public, and
`ProofsPlanted.Cell.Cell`, whose references the planted modules write. Every planted user of a
reference is listed, but for the one that `RefUnlisted` plants: the other plants are refused for
what they do, not for being absent from the list. -/
def plantedGuarded : Array Guarded :=
  let cell (n : Name) : Name := `ProofsPlanted.Cell ++ n
  #[{ type := `ProofsPlanted.PublicCtor.Box, thms := `ProofsPlanted.PublicCtor, suffix := "_box",
      about := `ProofsPlanted.PublicCtor.Box.n, gen := `ProofsPlanted.PublicCtor.Box.n },
    { type := cell `Cell, thms := `ProofsPlanted.Cell, suffix := "_cell",
      about := cell `Cell.view, gen := cell `Tick.gen,
      refs := plantedCellMods.map fun m => `ProofsPlanted ++ m ++ `cell,
      users := #[(cell `peek, "reads"), (cell `bumpNow, "bump"), (cell `hitAll, "a fold of hit"),
        (cell `hitPairs, "a fold of hit through a pattern"), (cell `takeNow, "take"),
        (cell `takeMatched, "take, matched, then bump"), (cell `bumpIf, "bump or nothing"),
        (`ProofsPlanted.RefSet.reset, "planted"), (`ProofsPlanted.RefSet.swapIn, "planted"),
        (`ProofsPlanted.RefRollback.rollback, "planted"),
        (`ProofsPlanted.RefRollback.rollbackBumped, "planted"),
        (`ProofsPlanted.RefDefault.resetDefault, "planted"),
        (`ProofsPlanted.RefDefault.resetEmpty, "planted"),
        (`ProofsPlanted.RefSetRaw.setRaw, "planted"), (`ProofsPlanted.RefPassed.leak, "planted"),
        (`ProofsPlanted.RefStartValue.hitFresh, "planted"),
        (`ProofsPlanted.RefBranches.foldOld, "planted"),
        (`ProofsPlanted.RefBranches.elseOld, "planted"),
        (`ProofsPlanted.RefBranches.matchOld, "planted"),
        (`ProofsPlanted.RefWrapped.rollbackWrapped, "planted"),
        (`ProofsPlanted.RefWrapped.restore, "planted"),
        (`ProofsPlanted.RefWrappedNested.rollbackShelved, "planted"),
        (`ProofsPlanted.RefWrappedNested.rollbackFolded, "planted"),
        (`ProofsPlanted.RefWrappedNested.restoreShelf, "planted"),
        (`ProofsPlanted.RefWrappedNested.shelve, "reads, and keeps the cell on a shelf"),
        (`ProofsPlanted.WrapperMaker.capture, "reads, and keeps the cell aside"),
        (`ProofsPlanted.RefHiddenField.keepH, "reads, and keeps the cell in a Hidden"),
        (`ProofsPlanted.RefHiddenField.restoreH, "planted"),
        (`ProofsPlanted.RefHiddenClass.keepS, "reads, and gives the cell as a snapshot"),
        (`ProofsPlanted.RefHiddenClass.restoreS, "planted"),
        (`ProofsPlanted.RefHiddenSecondRef.save, "reads, and keeps the cell in a second reference"),
        (`ProofsPlanted.RefHiddenSecondRef.undo, "planted"),
        (`ProofsPlanted.RefHiddenFold.restoreFold, "planted"),
        (`ProofsPlanted.RefHiddenOnly.restoreOnly, "planted"),
        (`ProofsPlanted.MatchEquation.takeBumped, "take, matched with an equation, then bump"),
        (`ProofsPlanted.MatchEquation.bumpTaken, "take, matched with an equation, then bump")],
      starts := #[cell `instInhabitedCell, cell `instInhabitedCell.default,
        cell `instEmptyCollectionCell],
      exempt := #[(cell `instInhabitedCell, "a starting value"),
        (cell `instInhabitedCell.default, "the value of that instance"),
        (cell `instEmptyCollectionCell, "the empty cell")] }]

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
    let pass := if want.isEmpty then r.faults.isEmpty && r.mods.all (·.thms.size > 0)
      else want.all fun w => r.faults.any fun f => (f.splitOn w).length > 1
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
  let blank := blankReasons #[{ plantedGuarded[0]! with
    exempt := #[(`ProofsPlanted.x, " ")], users := #[(`ProofsPlanted.y, "")] }]
  let pass := blank.size == 2 && (blankReasons (guarded ++ plantedGuarded)).isEmpty
  IO.println s!"{if pass then "ok  " else "FAIL"} an exemption or a listed user without a \
    reason is refused"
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
