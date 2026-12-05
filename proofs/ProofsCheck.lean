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
* The state of the texture caches is guarded by construction (`guarded`, `guardFaults`). Every
  change is a value of a closed type of operations (`IdeilGui.CacheState.Op`, `OpGet`) carried
  out by an interpreter (`run`, `runGet`), and each interpreter has one theorem whose statement
  must be exactly that the view after it is the view before it or has a larger generation. The
  modules of the shipped GUI (`productGuiRoot`) are imported with the theorems, and the check
  decides exactly, on the elaborated declarations, these rules: the state's constructor and the
  reference (`IdeilGui.Caches.state`) are private; the reference's initializer is exactly
  `IO.mkRef {}`; every declaration that names the reference is in its module and uses it only as
  a read bound to a name that only the listed projections take, `modify` with `run op` or
  `modifyGet` with `runGet op`; no declaration outside the state's module names one of that
  module's declarations that mention the state, except the type, the interpreters and the
  projections, and the starting value only in the initializer; the declarations there that return
  a state are exactly a list; the operations' fields are plain data (no state, no function, read
  from the constructors' types); the interpreters and the three `ST.Ref` functions have no
  compiled replacement. The C sources are scanned for the reference's compiled symbol.
* Not established: code that the compiler is given without a declaration that names the
  reference (an IR declaration a metaprogram adds straight to the compiler) is not read, and C
  code is read only for the reference's symbol.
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

/-! ## The guarded state -/

/-- A state guarded by construction: a type whose constructor is private, changed only by the
interpreters `run` and `runGet` of two closed types of operations whose fields are plain data,
each interpreter with one theorem of a fixed statement, held by one private reference that starts
as the empty state and whose every use is a read or a write by an interpreter (`guardFaults`). -/
structure Guarded where
  /-- The type of the state. Its constructor must be private. -/
  type : Name
  /-- The operations that give no value (`IdeilGui.CacheState.Op`): no parameter, no index. -/
  op : Name
  /-- The operations that give a value, indexed by its type (`IdeilGui.CacheState.OpGet`). -/
  opGet : Name
  /-- The interpreter of `op`, of type `op → type → type`. -/
  run : Name
  /-- The interpreter of `opGet`, of type `{α : Type} → opGet α → type → α × type`. -/
  runGet : Name
  /-- The view of a state (`type → V`), what the theorems are about. -/
  view : Name
  /-- The generation of a view (`V → Nat`), which the theorems compare. -/
  gen : Name
  /-- The theorem of `run` (`runStatement`). -/
  runThm : Name
  /-- The theorem of `runGet` (`runGetStatement`). -/
  runGetThm : Name
  /-- The reference that holds the state, by its name without the private prefix. -/
  ref : Name
  /-- The starting value: the `EmptyCollection` instance of `type`. The reference's initializer
  is exactly `IO.mkRef` of it (`initValue`). -/
  start : Name
  /-- The projections of `type` that a read may apply to the state it reads (`onlyUnder`). -/
  readers : Array Name
  /-- Every declaration of the module of `type` whose type mentions `type` after its leading
  binders (`returnersOf`), so that a new one needs a deliberate edit here. -/
  returners : Array Name
deriving Inhabited

/-- The guarded states of the shipped GUI: the texture caches of the window
(`IdeilGui.CacheState.State`, the reference `IdeilGui.Caches.state`). Every change is an
operation, which keeps the view or makes its generation larger (`IdeilProofs.Gui.Caches`), so a
frame lowered from an older view is lowered again. -/
def guarded : Array Guarded :=
  let c (n : Name) : Name := `IdeilGui.CacheState ++ n
  #[{ type := c `State, op := c `Op, opGet := c `OpGet, run := c `run, runGet := c `runGet,
      view := c `State.view, gen := c `View.gen,
      runThm := `IdeilProofs.Gui.Caches.run_view, runGetThm := `IdeilProofs.Gui.Caches.runGet_view,
      ref := `IdeilGui.Caches.state, start := c `instEmptyCollectionState,
      readers := #[c `State.view, c `State.atlas, c `State.masks],
      returners := #[c `State.clearAtlas, c `State.freeDropped, c `State.glyphs,
        c `State.maskHas, c `State.maskNoBytes, c `State.maskPut, c `State.metricsPut,
        c `State.pictureHas, c `State.picturePut, c `State.setIcons, c `State.setMono,
        c `State.touch, c `State.touchAll, c `instEmptyCollectionState, c `instInhabitedState,
        c `instInhabitedState.default, c `run, c `runGet] }]

/-- The module whose environment holds every declaration a shipped GUI runs: the root of the
product `ideil-gui-product`. -/
def productGuiRoot : Name := `IdeilGui.ProductMain

/-! ### The statements and values the check compares with -/

/-- `t` without its leading `∀` binders, read syntactically (no reduction). -/
def conclusion : Expr → Expr
  | .forallE _ _ b _ => conclusion b
  | .mdata _ e => conclusion e
  | e => e

/-- The types of the leading binders of `t`, read syntactically: the fields of a constructor's
type after its parameters. -/
def binderTypes : Expr → Array Expr
  | .forallE _ d b _ => #[d] ++ binderTypes b
  | .mdata _ e => binderTypes e
  | _ => #[]

/-- `view after = view s ∨ gen (view s) < gen (view after)`, with `V` the type of a view: the
conclusion of the theorems of `g`. -/
def keepsOrGrows (g : Guarded) (v : Expr) (after s : Expr) : Expr :=
  let view (e : Expr) : Expr := mkApp (mkConst g.view) e
  let gen (e : Expr) : Expr := mkApp (mkConst g.gen) e
  mkApp2 (mkConst ``Or)
    (mkApp3 (mkConst ``Eq [1]) v (view after) (view s))
    (mkApp4 (mkConst ``LT.lt [0]) (mkConst ``Nat) (mkConst ``instLTNat) (gen (view s))
      (gen (view after)))

/-- The exact statement of `g.runThm`, with `v` the type of a view:
`∀ (op : Op) (s : State), (run op s).view = s.view ∨ s.view.gen < (run op s).view.gen`. -/
def runStatement (g : Guarded) (v : Expr) : Expr :=
  .forallE `op (mkConst g.op) (.forallE `s (mkConst g.type)
    (keepsOrGrows g v (mkApp2 (mkConst g.run) (.bvar 1) (.bvar 0)) (.bvar 0)) .default) .default

/-- The exact statement of `g.runGetThm`, with `v` the type of a view: `∀ {α : Type}
(op : OpGet α) (s : State), (runGet op s).2.view = s.view ∨
s.view.gen < (runGet op s).2.view.gen`. -/
def runGetStatement (g : Guarded) (v : Expr) : Expr :=
  let after := mkApp3 (mkConst ``Prod.snd [0, 0]) (.bvar 2) (mkConst g.type)
    (mkApp3 (mkConst g.runGet) (.bvar 2) (.bvar 1) (.bvar 0))
  .forallE `α (.sort 1) (.forallE `op (mkApp (mkConst g.opGet) (.bvar 0))
    (.forallE `s (mkConst g.type) (keepsOrGrows g v after (.bvar 0)) .default) .default)
    .implicit

/-- The exact type of `g.run`: `Op → State → State`. -/
def runType (g : Guarded) : Expr :=
  .forallE `op (mkConst g.op) (.forallE `s (mkConst g.type) (mkConst g.type) .default) .default

/-- The exact type of `g.runGet`: `{α : Type} → OpGet α → State → α × State`. -/
def runGetType (g : Guarded) : Expr :=
  .forallE `α (.sort 1) (.forallE `op (mkApp (mkConst g.opGet) (.bvar 0))
    (.forallE `s (mkConst g.type) (mkApp2 (mkConst ``Prod [0, 0]) (.bvar 2) (mkConst g.type))
      .default) .default) .implicit

/-- The exact value of the reference's initializer, as `initialize r : IO.Ref State ←
IO.mkRef {}` elaborates it: `IO.mkRef` of the starting value, lifted from `BaseIO` to `IO` by the
standard instances. -/
def initValue (g : Guarded) : Expr :=
  let t := mkConst g.type
  let eio := mkApp (mkConst ``EIO) (mkConst ``IO.Error)
  let lift := mkApp5 (mkConst ``instMonadLiftTOfMonadLift [0, 0, 0, 0]) (mkConst ``BaseIO)
    (mkConst ``BaseIO) eio (mkApp (mkConst ``instMonadLiftBaseIOEIO) (mkConst ``IO.Error))
    (mkApp (mkConst ``instMonadLiftT [0, 0]) (mkConst ``BaseIO))
  mkApp5 (mkConst ``liftM [0, 0, 0]) (mkConst ``BaseIO) eio lift (mkApp (mkConst ``IO.Ref) t)
    (mkApp2 (mkConst ``IO.mkRef) t
      (mkApp2 (mkConst ``EmptyCollection.emptyCollection [0]) t (mkConst g.start)))

/-! ### The operations are plain data -/

/-- The types a field of an operation may have as they are: they hold no state and no function. -/
def dataAtoms : Array Name :=
  #[``Nat, ``Int, ``Bool, ``Char, ``String, ``ByteArray, ``UInt8, ``UInt16, ``UInt32, ``UInt64,
    ``Float, ``Float32]

/-- The type formers a field of an operation may apply to such types: what they hold is their
arguments. -/
def dataFormers : Array Name := #[``Array, ``List, ``Option, ``Prod]

/-- Whether constant `c` is declared in a module under one of the roots `own`. -/
def isOwnConst (env : Environment) (own : Array Name) (c : Name) : Bool :=
  match env.getModuleIdxFor? c with
  | some i => own.contains (env.header.moduleNames[i.toNat]!).getRoot
  | none => false

/-- Why the type `t` of a field of an operation of the state type `ty` is not plain data, or
`none`. Plain data, read syntactically from the constructors' types with nothing reduced: a type of
`dataAtoms`; a type of `dataFormers` applied to plain data; or an inductive type of the own code
(`own`) other than `ty`, with no parameter and no index, whose constructors' fields are all plain
data (a type met again inside itself counts as plain). Anything else is refused: `ty` itself, a
function type, a variable, a sort, a definition (an alias), an opaque type, a type of another
library. So no field can hold a state or a function into one. -/
partial def dataFault? (env : Environment) (own : Array Name) (ty : Name) (seen : Array Name)
    (t : Expr) : Option String :=
  let t := t.consumeMData
  match t.getAppFn.consumeMData with
  | .const c _ =>
    let args := t.getAppArgs
    if c == ty then some s!"holds a {ty}"
    else if dataAtoms.contains c then
      if args.isEmpty then none else some s!"applies {c} to arguments"
    else if dataFormers.contains c then args.findSome? (dataFault? env own ty seen)
    else if seen.contains c then none
    else match env.find? c with
      | some (.inductInfo ii) =>
        if !args.isEmpty || ii.numParams != 0 || ii.numIndices != 0 || !isOwnConst env own c then
          some s!"is {c}, neither a listed data type nor a plain inductive type of the own code"
        else ii.ctors.toArray.findSome? fun ctor => match env.find? ctor with
          | some ci => (binderTypes ci.type).findSome? (dataFault? env own ty (seen.push c))
          | none => some s!"is {c}, whose constructor {ctor} is missing"
      | _ => some s!"is {c}, which is not an inductive type (an alias, a definition or an opaque)"
  | _ => some "is not a named data type (a function type, a variable or a sort)"

/-- The faults of the types of operations of `g`: `g.op` has no parameter and no index and is a
`Type`; `g.opGet` has one index and no parameter and is a `Type → Type`; every field of every
constructor of both, and the index each constructor of `g.opGet` gives, is plain data
(`dataFault?`). -/
def opFaults (env : Environment) (own : Array Name) (g : Guarded) : Array String := Id.run do
  let mut out := #[]
  for (n, indices, want) in [(g.op, 0, Expr.sort 1),
      (g.opGet, 1, Expr.forallE `α (.sort 1) (.sort 1) .default)] do
    let some (.inductInfo ii) := env.find? n
      | out := out.push s!"{n}: not an inductive type, so the operations are not closed"
        continue
    unless ii.numParams == 0 && ii.numIndices == indices && ii.type == want do
      out := out.push s!"{n}: its type is not {want} without parameters"
    for ctor in ii.ctors do
      let some ci := env.find? ctor | continue
      for f in binderTypes ci.type do
        if let some why := dataFault? env own g.type #[] f then
          out := out.push s!"{ctor}: a field of type `{f}` {why}, so the operation is not \
            plain data"
      if indices == 1 then
        for a in (conclusion ci.type).getAppArgs do
          if let some why := dataFault? env own g.type #[] a then
            out := out.push s!"{ctor}: it gives a value of type `{a}` that {why}, so the value \
              is not plain data"
  return out

/-! ### The uses of the reference -/

/-- Whether the loose variable `depth` (the bound variable of a read, under `depth` binders)
occurs in `e` only as the one argument of one of the projections `readers`. -/
partial def onlyUnder (readers : Array Name) (e : Expr) (depth : Nat) : Bool :=
  let isVar (a : Expr) : Bool := a.consumeMData == .bvar depth
  match e with
  | .bvar i => i != depth
  | .mdata _ b => onlyUnder readers b depth
  | .proj _ _ b => onlyUnder readers b depth
  | .lam _ t b _ | .forallE _ t b _ => onlyUnder readers t depth && onlyUnder readers b (depth + 1)
  | .letE _ t v b _ =>
    onlyUnder readers t depth && onlyUnder readers v depth && onlyUnder readers b (depth + 1)
  | .app .. =>
    let fn := e.getAppFn.consumeMData
    let args := e.getAppArgs
    let reader := match fn with
      | .const c _ => readers.contains c && args.size == 1 && isVar args[0]!
      | _ => false
    reader || (onlyUnder readers fn depth && args.all (onlyUnder readers · depth))
  | _ => true

/-- The faults of the uses of the reference constant `ref` (the private name of `g.ref`) in the
expression `e`, the value of a declaration. The reference may occur only in these three forms:

* `ST.Ref.modify ref (run op)`, `run` being `g.run` applied to one argument;
* `ST.Ref.modifyGet ref (runGet op)`, `runGet` being `g.runGet` applied to a type and one
  argument;
* `bind (ST.Ref.get ref) (fun s => b)`, the bound variable `s` occurring in `b` only as the
  argument of a projection of `g.readers` (`onlyUnder`), so a read gives only what they project.

Each form is matched on the elaborated value exactly (all arguments present, nothing between),
and its other arguments (`op`, the instances, `b`) are walked for further uses. Any other
occurrence (`set`, `swap`, `take`, a `get` that is not bound so, a write with any other function,
the reference passed to a function, bound to a name or put in a value) is a fault. -/
partial def useFaults (g : Guarded) (ref : Name) (e : Expr) : Array String :=
  let go := useFaults g ref
  let isRef (a : Expr) : Bool := a.consumeMData.isConstOf ref
  let others (args : Array Expr) (skip : List Nat) : Array String :=
    (List.range args.size).foldl (init := #[]) fun acc i =>
      if skip.contains i then acc else acc ++ go args[i]!
  match e with
  | .const c _ =>
    if c == ref then #[s!"uses {g.ref} other than in `ST.Ref.get` bound to a read of its \
      projections, `ST.Ref.modify` with `run op` or `ST.Ref.modifyGet` with `runGet op`"]
    else #[]
  | .mdata _ b | .proj _ _ b => go b
  | .lam _ t b _ | .forallE _ t b _ => go t ++ go b
  | .letE _ t v b _ => go t ++ go v ++ go b
  | .app .. =>
    let fn := e.getAppFn.consumeMData
    let args := e.getAppArgs
    match fn with
    | .const ``ST.Ref.modify _ =>
      if args.size == 6 && isRef args[4]! then
        let f := args[5]!.consumeMData
        if f.isAppOfArity g.run 1 then others args [4, 5] ++ go f.appArg!
        else #[s!"writes {g.ref} with `ST.Ref.modify` and a function that is not `{g.run} op`"] ++
          others args [4, 5] ++ go f
      else others args [] ++ go fn
    | .const ``ST.Ref.modifyGet _ =>
      if args.size == 7 && isRef args[5]! then
        let f := args[6]!.consumeMData
        if f.isAppOfArity g.runGet 2 then others args [5, 6] ++ go f.appArg!
        else #[s!"writes {g.ref} with `ST.Ref.modifyGet` and a function that is not \
          `{g.runGet} op`"] ++ others args [5, 6] ++ go f
      else others args [] ++ go fn
    | .const ``Bind.bind _ =>
      let x := (args[4]?.map (·.consumeMData)).getD e
      if args.size == 6 && x.isAppOfArity ``ST.Ref.get 5 && isRef x.appArg! then
        match args[5]!.consumeMData with
        | .lam _ t b _ =>
          let bad := if onlyUnder g.readers b 0 then #[] else
            #[s!"reads {g.ref} into a state that is used other than as the argument of \
              {g.readers.toList}"]
          bad ++ others args [4, 5] ++ others x.getAppArgs [4] ++ go t ++ go b
        | k => #[s!"reads {g.ref} with a continuation that is not a function of the state"] ++
          others args [4, 5] ++ others x.getAppArgs [4] ++ go k
      else others args [] ++ go fn
    | _ => others args [] ++ go fn
  | _ => #[]

/-! ### Which declarations can give a state -/

/-- Whether `n` is a declaration Lean generates for an inductive type, or a constructor, a
recursor or a type: not a function written in the source. -/
def isTypeMachinery (env : Environment) (n : Name) : Bool :=
  isAuxRecursor env n || isNoConfusion env n || (privateToUserName n).isInternalDetail ||
    match env.find? n with
    | some (.inductInfo _) | some (.ctorInfo _) | some (.recInfo _) | some (.quotInfo _)
    | some (.thmInfo _) => true
    | _ => false

/-- The constants of module `m` (by its index). -/
def moduleConsts (env : Environment) (m : Name) : Array Name :=
  match env.getModuleIdx? m with
  | some i => env.header.moduleData[i.toNat]!.constNames
  | none => #[]

/-- The declarations of the module of `g.type`, other than theorems, what Lean generates for a type
(`isTypeMachinery`) and the reference `g.ref` (checked by its own rules), whose type mentions
`g.type` after its leading binders (`conclusion`, read syntactically), sorted: the functions that
return a state there. -/
def returnersOf (env : Environment) (g : Guarded) (home : Name) : Array Name :=
  ((moduleConsts env home).filter fun n =>
    !isTypeMachinery env n && privateToUserName n != g.ref &&
      ((env.find? n).map fun ci => (conclusion ci.type).getUsedConstants.contains g.type).getD
        false).qsort Name.lt

/-- The declarations of the module `home` of `g.type` that mention it, directly or through
another such declaration, in their type or value (theorems left out), with `g.type` itself: the
least set closed under that, read syntactically. An alias, a family, an instance or a structure
value that names the state, and every function that makes, takes or holds one, is in it. -/
def taintOf (env : Environment) (g : Guarded) (home : Name) : NameSet := Id.run do
  let consts := (moduleConsts env home).filterMap fun n => match env.find? n with
    | some (.thmInfo _) | none => none
    | some ci =>
      let used := ci.type.getUsedConstants ++
        ((ci.value? (allowOpaque := true)).map (·.getUsedConstants)).getD #[]
      some (n, used)
  let mut taint : NameSet := ({} : NameSet).insert g.type
  let mut grew := true
  while grew do
    grew := false
    for (n, used) in consts do
      if !taint.contains n && used.any taint.contains then
        taint := taint.insert n
        grew := true
  return taint

/-! ### The check -/

/-- The faults of the guarded state `g` in `env`, whose own code is the modules under the roots
`own` (and whose plain data types are those of the modules under `data`, `dataFault?`). The
rules, each decided exactly on the elaborated declarations:

1. The constructor of `g.type` is private, and so is the reference `g.ref`, whose type is exactly
   `IO.Ref g.type`.
2. The initializer of the reference is exactly `IO.mkRef` of the starting value (`initValue`):
   no `do` block, no hook, no call that could hand the fresh reference out.
3. Every declaration of the own code whose value or type names the reference is in its module,
   and uses it only in the three forms of `useFaults`. Every declaration counts: unsafe,
   partial and private ones, a target of `implemented_by`, a declaration that a macro, a
   metaprogram or `open private` made.
4. No declaration of the own code outside the module of `g.type` names a declaration of that
   module that mentions the state (`taintOf`: the constructor, the operations of the state,
   aliases, instances), except `g.type`, `g.run`, `g.runGet` and `g.readers`; the starting value
   `g.start` only in the reference's initializer. The declarations of that module that return a
   state (`returnersOf`) are exactly `g.returners`.
5. The operations are plain data (`opFaults`), and `g.run` and `g.runGet` have exactly the types
   `runType` and `runGetType`.
6. `g.runThm` and `g.runGetThm` are theorems whose statements are exactly `runStatement` and
   `runGetStatement`.
7. Compiled code replaces neither interpreter, nor `ST.Ref.get`, `modify` or `modifyGet`
   (`replacedBy?`).

With `required`, a guarded type missing from `env` is a fault; otherwise it is skipped. -/
def guardFaults (env : Environment) (own data : Array Name) (g : Guarded) (required : Bool) :
    Array String := Id.run do
  let some (.inductInfo ti) := env.find? g.type
    | return if required then #[s!"{g.type}: not found, so its writes are not checked"] else #[]
  let some home := (env.getModuleIdxFor? g.type).map (env.header.moduleNames[·.toNat]!)
    | return #[s!"{g.type}: no module"]
  let mut out := #[]
  for c in ti.ctors do
    unless isPrivateName c do
      out := out.push s!"{g.type}: its constructor {c} is public, so code outside its module can \
        make a state that no operation made"
  -- the reference and its initializer
  let refs := env.constants.fold (init := #[]) fun acc n _ =>
    if privateToUserName n == g.ref then acc.push n else acc
  let some ref := refs[0]? | return out.push s!"{g.ref}: not found, so its uses are not checked"
  let refMod := (env.getModuleIdxFor? ref).map (env.header.moduleNames[·.toNat]!)
  unless isPrivateName ref do
    out := out.push s!"{g.ref}: the reference is not private"
  if let some ci := env.find? ref then
    unless ci.type == mkApp (mkConst ``IO.Ref) (mkConst g.type) do
      out := out.push s!"{g.ref}: its type `{ci.type}` is not exactly IO.Ref {g.type}"
  let init? := getInitFnNameFor? env ref
  match init? >>= env.find? with
  | some ci =>
    unless ci.value? == some (initValue g) do
      out := out.push s!"{g.ref}: its initializer is not exactly `IO.mkRef` of the starting \
        value {g.start} (a `do` block, a hook or a call could hand the fresh reference out)"
  | none => out := out.push s!"{g.ref}: no initializer found"
  -- every declaration of the own code: its uses of the reference, and what it names of the
  -- module of the state
  let taint := taintOf env g home
  let allowed : Array Name := #[g.type, g.run, g.runGet] ++ g.readers
  for (n, ci) in env.constants.toList do
    if n == ref || !isOwnConst env own n then continue
    let user := privateToUserName n
    let some m := (env.getModuleIdxFor? n).map (env.header.moduleNames[·.toNat]!) | continue
    let value? := ci.value? (allowOpaque := true)
    let used := ci.type.getUsedConstants ++ (value?.map (·.getUsedConstants)).getD #[]
    if used.contains ref then
      if some m != refMod then
        out := out.push s!"{user}: names {g.ref} outside its module ({m})"
      if ci.type.getUsedConstants.contains ref then
        out := out.push s!"{user}: names {g.ref} in its type"
      if let some v := value? then
        out := out ++ (useFaults g ref v).map (s!"{user}: " ++ ·)
    if m == home || (ci matches .thmInfo _) then continue
    let mut named : Array Name := #[]
    for u in used do
      if taint.contains u && !allowed.contains u && !named.contains u then
        named := named.push u
        if u == g.start then
          unless init? == some n do
            out := out.push s!"{user}: names the starting value {g.start}, which only the \
              initializer of {g.ref} may name"
        else
          out := out.push s!"{user}: names {privateToUserName u}, which can make or hold a \
            {g.type}, outside {home} (only {allowed.toList} may be named there)"
  -- the declarations of the module of the state that return a state
  let found := returnersOf env g home
  for n in found do
    unless g.returners.contains (privateToUserName n) do
      out := out.push s!"{privateToUserName n}: returns a {g.type} and is not listed \
        (ProofsCheck.guarded, returners)"
  for n in g.returners do
    unless found.any (privateToUserName · == n) do
      out := out.push s!"{n}: listed as returning a {g.type}, but no such declaration of \
        {home} does (stale)"
  -- the operations and the interpreters
  out := out ++ opFaults env data g
  for (n, want) in [(g.run, runType g), (g.runGet, runGetType g)] do
    match env.find? n with
    | some (.defnInfo d) =>
      unless d.type == want do
        out := out.push s!"{n}: its type is not exactly `{want}`"
    | _ => out := out.push s!"{n}: not a definition"
  for c in [g.run, g.runGet, ``ST.Ref.get, ``ST.Ref.modify, ``ST.Ref.modifyGet] do
    if let some how := replacedBy? env c then
      out := out.push s!"{c}: compiled code replaces it ({how})"
  -- the theorems
  let v? := (env.find? g.view).bind fun ci => match ci.type with
    | .forallE _ _ b _ => if b.hasLooseBVars then none else some b
    | _ => none
  match v? with
  | none => out := out.push s!"{g.view}: not a function of one {g.type}"
  | some v =>
    for (n, want) in [(g.runThm, runStatement g v), (g.runGetThm, runGetStatement g v)] do
      match env.find? n with
      | some (.thmInfo t) =>
        unless t.type == want do
          out := out.push s!"{n}: its statement is not exactly `{want}`"
      | _ => out := out.push s!"{n}: no such theorem"
  return out

/-- The faults of the guarded states `gs` in `env` (`guardFaults`, own code under the roots
`own`, plain data types under `data`). With `required`, a guarded type missing from `env` is a
fault. -/
def coverFaults (env : Environment) (own data : Array Name) (gs : Array Guarded)
    (required : Bool) : Array String :=
  gs.flatMap (guardFaults env own data · required)

/-- The reference of one of the guarded states `gs` that the C source `src` names by its compiled
symbol (its name mangled as the compiler names its global, `Name.mangle`), or `none`. C code that
names it could write the reference past the rules, which read only Lean declarations. -/
def cNamesRef (src : String) (gs : Array Guarded) : Option Name :=
  gs.findSome? fun g => if (src.splitOn (g.ref.mangle "")).length > 1 then some g.ref else none

/-- The C sources under `dir` (`.c`, `.m`, `.h`) that name the compiled symbol of the reference of
one of the guarded states `gs` (`cNamesRef`). -/
def cFaults (dir : System.FilePath) (gs : Array Guarded) : IO (Array String) := do
  unless ← dir.isDir do return #[s!"{dir}: not found, so the C sources are not read"]
  let mut out := #[]
  for e in ← dir.readDir do
    unless [".c", ".m", ".h"].any (e.fileName.endsWith ·) do continue
    if let some r := cNamesRef (← IO.FS.readFile e.path) gs then
      out := out.push s!"{e.path}: names the compiled symbol of the reference {r}"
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
* The texture caches of the GUI change only through operations. Each change is a value of a
  closed type of operations (`IdeilGui.CacheState.Op` and `IdeilGui.CacheState.OpGet`). The
  function `run` or `runGet` carries out the operation. The stage fails when the theorem of `run`
  or of `runGet` does not have exactly this statement: for each operation and each state, the
  view after the operation is the view before it, or it has a larger generation.
* The stage reads each declaration of the shipped GUI. It fails when a declaration breaks a rule
  of the caches. The constructor of the state and the reference that holds the caches
  (`IdeilGui.Caches.state`) must be private. The reference must start as `IO.mkRef \{}` exactly.
  Each use of the reference must be in its module, and in one of three forms. A read gives the
  state to a function that only applies the listed projections to it. A write is `modify` with
  `run op`, or `modifyGet` with `runGet op`. The fields of an operation must be plain data, so an
  operation cannot hold a state or a function. Outside the module of the state, a declaration can
  use only the type, `run`, `runGet` and the projections. Only the initializer of the reference
  can use the starting state. The stage also scans the C files for the name of the reference.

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
and the guarded states `cover` that the imports hold (`coverFaults`, a missing type skipped). -/
def load (mods : Array Name) (allowed : Array Name) (root : System.FilePath)
    (own : Array Name := ownRoots) (cover : Array Guarded := #[]) : IO Report := do
  enableInits  -- each import switches initializers off again when it ends
  let env ← importModules (mods.map fun m => { module := m }) {} (loadExts := true)
  let r ← check env allowed mods root own
  return { r with faults := r.faults ++ coverFaults env own own cover false }

/-- The faults of the states `guarded` in the environment of the shipped GUI's root
(`productGuiRoot`) with the modules `mods` of theorems (`coverFaults`, each state required).
Every declaration of every module the root imports is walked, whatever its root (`Ideil`,
`IdeilGui` or another library of the build), except the theorems' own (`IdeilProofs`); the plain
data types of the operations are those of `ownRoots`. The import runs no initializer. -/
def coverProduct (mods : Array Name) : IO (Array String) := do
  let env ← importModules ((#[productGuiRoot] ++ mods).map fun m => { module := m }) {}
  let roots := env.header.moduleNames.foldl (init := #[]) fun acc m =>
    if m.getRoot == `IdeilProofs || acc.contains m.getRoot then acc else acc.push m.getRoot
  return coverFaults env roots ownRoots guarded true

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
   (`ProofsPlanted.Cell, []),
   (`ProofsPlanted.CellRef, []),
   (`ProofsPlanted.RefForms,
     ["RefForms.reset: uses ProofsPlanted.RefForms.cell other than",
      "RefForms.reset: names the starting value",
      "RefForms.swapIn: uses ProofsPlanted.RefForms.cell other than",
      "RefForms.rollback: reads ProofsPlanted.RefForms.cell into a state that is used other than",
      "RefForms.rollback: writes ProofsPlanted.RefForms.cell with `ST.Ref.modify` and a function \
        that is not",
      "RefForms.bumpDirect: writes ProofsPlanted.RefForms.cell with `ST.Ref.modify`",
      "RefForms.bumpDirect: names ProofsPlanted.Cell.Cell.bump, which can make or hold",
      "RefForms.bumpExpanded: writes ProofsPlanted.RefForms.cell with `ST.Ref.modify`",
      "RefForms.takeExpanded: writes ProofsPlanted.RefForms.cell with `ST.Ref.modifyGet`",
      "RefForms.bumpShadowed: writes ProofsPlanted.RefForms.cell with `ST.Ref.modify`",
      "RefForms.leak: uses ProofsPlanted.RefForms.cell other than",
      "RefForms.leakBound: uses ProofsPlanted.RefForms.cell other than",
      "RefForms.passOn: uses ProofsPlanted.RefForms.cell other than",
      "RefForms.pinned: names ProofsPlanted.RefForms.cell in its type"]),
   (`ProofsPlanted.RefSaved,
     ["a second constant named ProofsPlanted.RefSaved.cell (in ProofsPlanted.RefNamesake)",
      "RefSaved.save: reads ProofsPlanted.RefSaved.cell into a state that is used other than",
      "RefSaved.restore: uses ProofsPlanted.RefSaved.cell other than",
      "RefSaved.saved: its type"]),
   (`ProofsPlanted.RefDeclared,
     ["ProofsPlanted.RefDeclared.cell: the reference is not private",
      "ProofsPlanted.RefDeclared.cell: its type `ST.Ref IO.RealWorld ProofsPlanted.Cell.Cell` is \
        not exactly"]),
   (`ProofsPlanted.RefLeak,
     ["RefLeak.peek: reads ProofsPlanted.RefLeak.cell through instances",
      "RefLeak.stolen: casts", "RefLeak.stolen: its type"]),
   (`ProofsPlanted.Holders,
     ["Holders.later: its type", "Holders.several: its type", "Holders.saved: its type",
      "Holders.Box.mk: its type", "Holders.Box: a type that holds", "Holders.boxed: its type",
      "Holders.Same: a type that holds", "Holders.viaAlias: its type"]),
   (`ProofsPlanted.CompiledRewrite,
     ["a csimp rewrite of instAddNat", "CompiledRewrite.add_wraps: of the form `@f = @g`",
      "CompiledRewrite.mul_wraps: of the form `@f = @g`", "a csimp rewrite of Bool.true",
      "CompiledRewrite.answer: exported as planted_compiled_answer"]),
   (`ProofsPlanted.RefInit,
     ["ProofsPlanted.RefInit.cell: its initializer is not exactly `IO.mkRef`"]),
   (`ProofsPlanted.RefInitStart,
     ["ProofsPlanted.RefInitStart.cell: its initializer is not exactly `IO.mkRef`"]),
   (`ProofsPlanted.RefElsewhere,
     ["RefElsewhere.bumpThere: names ProofsPlanted.CellRef.cell outside its module",
      "RefElsewhere.bumped: names ProofsPlanted.Cell.Cell.bump, which can make or hold",
      "RefElsewhere.made: names ProofsPlanted.Cell.Cell.mk, which can make or hold",
      "names the starting value ProofsPlanted.Cell.instEmptyCollectionCell, which only",
      "RefElsewhere.cellNonempty: names the starting value",
      "RefElsewhere.emptyNamed: names the starting value",
      "RefElsewhere.seedImpl: casts", "RefElsewhere.seed: its type"]),
   (`ProofsPlanted.RefMeta,
     ["RefMeta.viaMacro: uses ProofsPlanted.RefMeta.cell other than",
      "RefMeta.evil: uses ProofsPlanted.RefMeta.cell other than",
      "RefMeta.initFn", "uses ProofsPlanted.RefMeta.cell other than"]),
   (`ProofsPlanted.RecState,
     ["RecState.undo: writes ProofsPlanted.RecState.hist with `ST.Ref.modify` and a function \
       that is not"]),
   (`ProofsPlanted.OpFields,
     ["OpFields.Op.restore: a field of type `ProofsPlanted.OpFields.Cell` holds a",
      "OpFields.Op.compute: a field of type",
      "OpFields.Op.alias: a field of type `ProofsPlanted.OpFields.Same` is \
        ProofsPlanted.OpFields.Same, which is not an inductive type",
      "OpFields.Op.wrapped: a field of type `ProofsPlanted.OpFields.Kept` holds a",
      "OpFields.OpGet.peek: it gives a value of type `ProofsPlanted.OpFields.Cell`"]),
   (`ProofsPlanted.OwnerForms,
     ["OwnerForms.Cell: its constructor ProofsPlanted.OwnerForms.Cell.mk is public",
      "OwnerForms.Cell.seven: returns a ProofsPlanted.OwnerForms.Cell and is not listed",
      "OwnerForms.Cell.zero: listed as returning a ProofsPlanted.OwnerForms.Cell, but no such",
      "ProofsPlanted.OwnerForms.run: compiled code replaces it (implemented_by",
      "ProofsPlanted.OwnerForms.runGet: its type is not exactly",
      "ProofsPlanted.OwnerForms.run_view: its statement is not exactly",
      "ProofsPlanted.OwnerForms.runGet_view: no such theorem"])]

/-- The guarded state of a planted module `home` (its type `home.ty`, the operations `Op`,
`OpGet`, the interpreters `run`, `runGet` and their theorems `run_view`, `runGet_view`, the view
`ty.view` of generation `Tick.gen`, the starting value `instEmptyCollection<ty>`), held by the
reference `ref`, with the declarations that return a state `returners` (each under `home`). -/
def plantGuard (home ty ref : Name) (readers returners : Array Name) : Guarded :=
  let o (n : Name) : Name := home ++ n
  { type := o ty, op := o `Op, opGet := o `OpGet, run := o `run, runGet := o `runGet,
    view := o (ty ++ `view), gen := o `Tick.gen, runThm := o `run_view,
    runGetThm := o `runGet_view, ref,
    start := o (Name.mkSimple s!"instEmptyCollection{ty}"), readers := readers.map o,
    returners := returners.map o }

/-- The guarded state of `ProofsPlanted.Cell` held by the reference `cell` of module `m`. -/
def cellGuard (m : Name) : Guarded :=
  plantGuard `ProofsPlanted.Cell `Cell (`ProofsPlanted ++ m ++ `cell) #[`Cell.view, `Cell.hits]
    #[`Cell.bump, `Cell.hit, `Cell.take, `instEmptyCollectionCell, `instInhabitedCell,
      `instInhabitedCell.default, `run, `runGet]

/-- The guarded states the self-test checks a planted module `m` with. -/
def plantedGuarded (m : Name) : Array Guarded :=
  match m with
  | `ProofsPlanted.CellRef | `ProofsPlanted.RefForms | `ProofsPlanted.RefInit
  | `ProofsPlanted.RefInitStart | `ProofsPlanted.RefMeta | `ProofsPlanted.RefSaved
  | `ProofsPlanted.RefDeclared | `ProofsPlanted.RefLeak => #[cellGuard (m.componentsRev.head!)]
  | `ProofsPlanted.RefElsewhere | `ProofsPlanted.Holders => #[cellGuard `CellRef]
  | `ProofsPlanted.RecState =>
    #[plantGuard m `Hist (m ++ `hist) #[`Hist.view]
      #[`Hist.bump, `instEmptyCollectionHist, `instInhabitedHist, `run, `runGet]]
  | `ProofsPlanted.OpFields =>
    #[plantGuard m `Cell (m ++ `cell) #[`Cell.view]
      #[`Cell.bump, `instEmptyCollectionCell, `instInhabitedCell, `instInhabitedCell.default,
        `run, `runGet]]
  | `ProofsPlanted.OwnerForms =>
    #[plantGuard m `Cell (m ++ `cell) #[`Cell.view]
      #[`Cell.bump, `Cell.zero, `instEmptyCollectionCell, `instInhabitedCell,
        `instInhabitedCell.default, `run, `runGet, `runImpl]]
  | _ => #[]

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

/-- C sources and whether `cNamesRef` must find the reference of the caches in them. -/
def cCases : List (String × Bool) :=
  [("extern lean_object* l___private_IdeilGui_Caches_0__IdeilGui_Caches_state;", true),
   ("lean_object* ideil_gui_tex_run(b_lean_obj_arg cmds);", false)]

/-- The self-test: every planted module gets the verdict `planted` gives it, lists the theorems
`plantedListed` names, the scan reports the lines `scanCases` gives, the C scan finds the
reference's symbol as `cCases` says, and `sorryAx` is refused even when it is on the allow-list. -/
def selftest : IO Bool := do
  let mut ok := true
  for (m, want) in planted do
    let r ← load #[m] allowedAxioms plantedRoot (ownRoots.push `ProofsPlanted)
      (plantedGuarded m)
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
  for (src, want) in cCases do
    let got := (cNamesRef src guarded).isSome
    let pass := got == want
    IO.println s!"{if pass then "ok  " else "FAIL"} C source naming the reference: {got} for \
      {repr src}"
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
    let r := { r with faults := faults ++ (← coverProduct mods) ++ (← cFaults "../c" guarded) }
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
