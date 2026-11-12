/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import Lake.Build.Trace

/-!
# Docstring coverage check

`lake exe ideil-doc-check` lists every public declaration of IDEiL's Lean code that has no
docstring, module by module. It reads the environment that `lake build` wrote (the `.olean`
files), not the source text, so it sees the declarations exactly as Lean does. The rule it checks
is `docs/STYLE.md` "Docstrings"; `bash scripts/style-check.sh --explain doc` prints it.

```
lake exe ideil-doc-check                     counts per module; fails only for enforced paths
lake exe ideil-doc-check --list [PATH...]    every undocumented declaration as file:line
lake exe ideil-doc-check --enforce [PATH...] fail on any undocumented declaration under PATH
                                             (default: the entries of scripts/style-enforced.txt)
lake exe ideil-doc-check --tsv [PATH...]     every public declaration, documented or not
lake exe ideil-doc-check --naming [PATH...]  names off the naming convention (never fails)
lake exe ideil-doc-check --selftest          the rules on a built-in fixture module
```

A PATH is a file (`Ideil/UI/State.lean`), a directory ending in `/` (`Ideil/Core/`, everything
below it) or a glob (`Ideil/UI/Run*.lean`; `*` stays within one path segment, `**` crosses
them), the same three forms `scripts/style-enforced.txt` lists. The modules checked are the
tracked `.lean` files of `Ideil.lean`, `Ideil/`, `IdeilGui.lean`, `IdeilGui/`, `Main.lean`,
`EngineMain.lean` and `LeanTests/`; the manual (`manual/`, its own Lake package) and the test
inputs under `tests/` are not.

## What counts as public

A declaration is checked when it was written in the module's source and is not private: Lean
recorded a declaration range for it, and its name is neither private, nor hygienic, nor an
internal detail (a component starting with `_`, `match_`, `proof_`, `eq_`). Of those, these are
exempt, the same set Lean's own `linter.missingDocs` leaves alone, so that switching that linter
on later reports nothing new:

* theorems, instances (named or not), and everything `deriving` generates;
* recursors, `casesOn` / `recOn` / `below` / `brecOn`, `noConfusion` and other generated
  declarations (they have no declaration range of their own);
* a structure's constructor (`mk`) and its `extends` parent projections (`toParent`);
* `where` and `let rec` helpers (a declaration lying inside its parent's declaration range).

Everything else is checked: `def`, `abbrev`, `opaque` (and `partial def`), `axiom`,
`initialize` / `builtin_initialize` refs, `inductive`, `structure`, `class`, an inductive's
constructors, and every structure or class field. A declaration is documented when it has a
non-empty docstring of its own or one named by `@[inherit_doc]`.

## Naming report

`--naming` lists declarations whose names break Lean's convention (`docs/STYLE.md` "Naming"):
a type (`inductive`, `structure`, `class`, or a `def` whose value is a type) not in
`UpperCamelCase`; any other `def`, constructor or field not in `lowerCamelCase` (an underscore,
or a leading capital). It is a report for the style pass to read, never a failure: a rename
moves every call site, and the style pass renames only what the review asked for.

## Implementation notes

The tracked files come from `git ls-files`; a module whose `.olean` is missing is listed as not
built, and one whose `.olean` was built from another text than the file has now is listed as
stale (the hash Lake recorded for the source in the module's `.trace` differs from the file's):
the report goes on, every mode names them, and `--enforce` and the report's enforced count fail
for them. A module outside the default targets (`IdeilGui`, the test modules, the feature dump)
is only rebuilt by building a target that imports it, so without this check an old `.olean`
would be read as if it were the source. The modules are imported in groups: every
module that does not define `main` in one `importModules` call, and each executable root
(`Main`, `EngineMain`, the test drivers) on its own, because two roots both declare `main`.
D4's API-coverage gate reads the same entries through `--tsv`.
-/

open Lean

namespace LeanTests.DocCheck

/-- What a checked declaration is, as the report names it. -/
inductive Kind where
  /-- A `def`, `abbrev`, `opaque`, `axiom`, an `initialize` ref, or a syntax declaration. -/
  | definition
  /-- An `inductive` type. -/
  | inductiveType
  /-- A `structure`. -/
  | structureType
  /-- A `class`. -/
  | classType
  /-- A constructor of an `inductive` (a structure's `mk` is exempt). -/
  | constructor
  /-- A field of a structure or class (an `extends` parent projection is exempt). -/
  | field
  deriving BEq, Inhabited

/-- The kind's word in the report. -/
def Kind.word : Kind → String
  | .definition => "def"
  | .inductiveType => "inductive"
  | .structureType => "structure"
  | .classType => "class"
  | .constructor => "constructor"
  | .field => "field"

/-- The kind a report word names (the inverse of `Kind.word`). -/
def Kind.ofWord? : String → Option Kind
  | "def" => some .definition
  | "inductive" => some .inductiveType
  | "structure" => some .structureType
  | "class" => some .classType
  | "constructor" => some .constructor
  | "field" => some .field
  | _ => none

/-- One checked declaration: where it is, what it is, and whether it has a docstring. -/
structure Entry where
  /-- The module the declaration belongs to. -/
  module : String
  /-- The declaration's full name, as Lean prints it. -/
  name : String
  /-- Its kind. -/
  kind : Kind
  /-- The 1-based line of the declaration's name in the module's file (not of its docstring). -/
  line : Nat
  /-- Whether it has a non-empty docstring (its own or the one `@[inherit_doc]` names). -/
  documented : Bool
  /-- Why the name breaks the naming convention (`namingProblem?`), if it does. -/
  naming? : Option String
  deriving Inhabited

/-- The declaration ranges Lean recorded for `n`; `none` for a generated declaration. -/
def rangesOf? (env : Environment) (n : Name) : Option DeclarationRanges :=
  declRangeExt.find? (level := .server) env n <|> declRangeExt.find? env n

/-- Whether position `a` comes before or at position `b`. -/
def Position.le (a b : Position) : Bool :=
  a.line < b.line || (a.line == b.line && a.column ≤ b.column)

/-- Whether the declaration range `inner` lies within `outer`. -/
def inside (inner outer : DeclarationRanges) : Bool :=
  Position.le outer.range.pos inner.range.pos && Position.le inner.range.endPos outer.range.endPos

/-- The last component of `n` as a string (`""` for a numeric or anonymous name). -/
def lastString (n : Name) : String :=
  match n with
  | .str _ s => s
  | _ => ""

/-- The kind under which `n` is checked, or `none` when the rule exempts it (the module
docstring, "What counts as public", lists the exemptions in this order). -/
def kindOf? (env : Environment) (n : Name) : Option Kind := Id.run do
  if isPrivateName n || n.isInternalDetail || n.hasMacroScopes then return none
  if Meta.isInstanceCore env n || isAuxRecursor env n || isNoConfusion env n then return none
  let some ci := env.find? n | return none
  let some r := rangesOf? env n | return none
  match ci with
  | .thmInfo _ | .recInfo _ | .quotInfo _ => return none
  | .inductInfo _ =>
    if isClass env n then return some .classType
    if isStructure env n then return some .structureType
    return some .inductiveType
  | .ctorInfo c => return if isStructure env c.induct then none else some .constructor
  | _ =>
    if let some p := env.getProjectionFnInfo? n then
      let some (.ctorInfo c) := env.find? p.ctorName | return none
      let parent := isSubobjectField? env c.induct (.mkSimple (lastString n))
      return if parent.isSome then none else some .field
    -- a helper lies inside its parent's range in the parent's own module (positions in another
    -- file say nothing: `State.nextTab` in `Reduce.lean` is not inside `State` in `Record.lean`)
    if let some outer := rangesOf? env n.getPrefix then
      if inside r outer && env.getModuleIdxFor? n == env.getModuleIdxFor? n.getPrefix then
        return none
    return some .definition

/-- Whether `n` has a non-empty docstring, its own or the one `@[inherit_doc]` points to. -/
def hasDoc (env : Environment) (n : Name) : IO Bool := do
  match ← findInternalDocString? env n (includeBuiltin := false) with
  | some (.inl s) => return !s.trimAscii.isEmpty
  | some (.inr _) => return true
  | none => return false

/-- The names of the constants module `mod` declares: from its module data when imported, from
the environment's own constants when it is the main module (the self-test's fixture). -/
def constNamesOf (env : Environment) (mod : Name) : Array Name :=
  match env.getModuleIdx? mod with
  | some idx => (env.header.moduleData[idx.toNat]?.map (·.constNames)).getD #[]
  | none =>
    if mod == env.mainModule then
      env.constants.map₂.foldl (fun acc n _ => acc.push n) #[]
    else #[]

/-! ### Naming -/

/-- Whether every character of `s` is a letter or a digit (names with symbols are skipped). -/
def alnum (s : String) : Bool := !s.isEmpty && s.all Char.isAlphanum

/-- Why the name whose last component is `last` breaks the naming convention for a declaration
of kind `k` (`typeValued`: a `def` whose value is a type), or `none` (see "Naming report"). -/
def namingProblem? (k : Kind) (typeValued : Bool) (last : String) : Option String := Id.run do
  -- a leading or trailing underscore (`theorem_`, a keyword avoided) is not a word separator
  let s := ((last.dropWhile (· == '_')).dropEndWhile (· == '_')).toString
  if s.isEmpty then return none
  let isType := k == .inductiveType || k == .structureType || k == .classType
    || (k == .definition && typeValued)
  let core := s.replace "_" ""
  if !alnum core then return none
  if isType then
    if !(s.front.isUpper) || s.contains '_' then return some "a type: UpperCamelCase"
  else if s.front.isUpper || s.contains '_' then return some "lowerCamelCase"
  return none

/-- Every checked declaration of module `mod` in `env`, in file order. -/
def entriesOf (env : Environment) (mod : Name) : IO (Array Entry) := do
  let mut out := #[]
  for n in constNamesOf env mod do
    let some k := kindOf? env n | continue
    let line := ((rangesOf? env n).map (·.selectionRange.pos.line)).getD 0
    let typeValued := match env.find? n with
      | some ci => ci.type.getForallBody.isSort
      | none => false
    out := out.push { module := mod.toString, name := n.toString, kind := k, line,
                      documented := ← hasDoc env n,
                      naming? := namingProblem? k typeValued (lastString n) }
  return out.qsort fun a b => a.line < b.line || (a.line == b.line && a.name < b.name)

/-! ### Files, modules, paths -/

/-- Whether a tracked file is in doc-check's scope (the module docstring lists the roots). -/
def inScope (f : String) : Bool :=
  f.endsWith ".lean" &&
    (f == "Ideil.lean" || f == "IdeilGui.lean" || f == "Main.lean" || f == "EngineMain.lean" ||
      f.startsWith "Ideil/" || f.startsWith "IdeilGui/" || f.startsWith "LeanTests/")

/-- The module a file declares: `Ideil/UI/State.lean` is `Ideil.UI.State`. -/
def moduleOfFile (f : String) : Name :=
  ((f.dropEnd 5).toString.splitOn "/").foldl (fun n c => .str n c) .anonymous

/-- The `.olean` Lake writes for a file. -/
def oleanOf (f : String) : System.FilePath :=
  ".lake/build/lib/lean" / ((f.dropEnd 5).toString ++ ".olean")

/-- The source hash recorded in a Lake `.trace`'s `inputs`: the pair `[path, hash]` whose path
ends with `suffix`. -/
partial def traceSourceHash (j : Lean.Json) (suffix : String) : Option String :=
  match j with
  | .arr #[.str p, .str h] => if p.endsWith suffix then some h else none
  | .arr xs => xs.findSome? (traceSourceHash · suffix)
  | _ => none

/-- Whether file `f`'s `.olean` was built from another text than the file has now: the source
hash in the module's `.trace` differs from `Lake.Hash.ofText` of the file (Lake's own hash). A
trace that is missing, unreadable or without the source counts as fresh. -/
def staleOlean (f : String) : IO Bool := do
  let trace := (oleanOf f).withExtension "trace"
  let some t ← (try some <$> IO.FS.readFile trace catch _ => pure none) | return false
  let some j := (Lean.Json.parse t).toOption | return false
  let some h := traceSourceHash (j.getObjValD "inputs") ("/" ++ f) | return false
  return h != (Lake.Hash.ofText (← IO.FS.readFile f)).hex

/-- Whether the file's text defines `main` at the top level (an executable root). -/
def definesMain (text : String) : Bool :=
  (text.splitOn "\n").any fun l =>
    l.startsWith "def main " || l.startsWith "unsafe def main " || l.startsWith "partial def main "

/-- Whether `s` matches the glob `p` (`*` within one segment, `**` across segments). -/
partial def globMatch : List Char → List Char → Bool
  | [], s => s.isEmpty
  | '*' :: '*' :: p, s => (List.range (s.length + 1)).any fun i => globMatch p (s.drop i)
  | '*' :: p, s =>
    let seg := (s.takeWhile (· != '/')).length
    (List.range (seg + 1)).any fun i => globMatch p (s.drop i)
  | c :: p, d :: s => c == d && globMatch p s
  | _ :: _, [] => false

/-- Whether the repository path `file` falls under `entry`: a directory ending in `/`
(everything below it), a glob, or a file. -/
def underEntry (entry file : String) : Bool :=
  if entry.endsWith "/" then file.startsWith entry else globMatch entry.toList file.toList

/-- The entries of `scripts/style-enforced.txt` (`#` starts a comment; blank lines skipped). -/
def enforcedEntries : IO (Array String) := do
  let path : System.FilePath := "scripts/style-enforced.txt"
  unless ← path.pathExists do return #[]
  let lines := (← IO.FS.readFile path).splitOn "\n"
  return lines.foldl (init := #[]) fun acc l =>
    let l := ((l.splitOn "#").headD "").trimAscii.toString
    if l.isEmpty then acc else acc.push l

/-- The tracked `.lean` files in scope, from `git ls-files`. -/
def trackedFiles : IO (Array String) := do
  let out ← IO.Process.output { cmd := "git", args := #["ls-files", "--", "*.lean"] }
  if out.exitCode != 0 then throw <| IO.userError s!"git ls-files failed: {out.stderr}"
  return ((out.stdout.splitOn "\n").filter inScope).toArray

/-! ### Loading -/

/-- The result of loading the files: every entry, and the files without a `.olean`. -/
structure Loaded where
  /-- Every checked declaration, by file. -/
  entries : Array (String × Array Entry) := #[]
  /-- Files whose module has not been built, or whose `.olean` is stale (`stale`). -/
  unbuilt : Array String := #[]
  /-- The files of `unbuilt` that have an `.olean` built from an older text. -/
  stale : Array String := #[]

/-- The line naming a file that cannot be checked: stale or not built. -/
def unbuiltLine (l : Loaded) (f : String) : String :=
  if l.stale.contains f then
    s!"{f}: doc: stale .olean (the file changed after its last build; build a target that \
      imports it: `lake build`, `lake build ideil-gui-test`, …)"
  else s!"{f}: doc: not built, cannot be checked (lake build)"

/-- `enableInitializersExecution`, which importing with the extensions loaded needs (the
instance attribute's state is one of them); unsafe because an initializer can run anything. -/
unsafe def enableInitsUnsafe : IO Unit := enableInitializersExecution

@[implemented_by enableInitsUnsafe, inherit_doc enableInitsUnsafe]
opaque enableInits : IO Unit

/-- One entry as a line of `--tsv` output (tab-separated; `-` for no naming problem). -/
def Entry.row (f : String) (e : Entry) : String :=
  "\t".intercalate [f, toString e.line, e.module, e.name, e.kind.word,
    if e.documented then "yes" else "no", e.naming?.getD "-"]

/-- Parses a line `Entry.row` wrote back into its file and entry. -/
def Entry.parse? (l : String) : Option (String × Entry) :=
  match l.splitOn "\t" with
  | [f, line, module, name, kind, doc, naming] => do
    let kind ← Kind.ofWord? kind
    let line ← line.toNat?
    let naming? := if naming == "-" then none else some naming
    return (f, { module, name, kind, line, documented := doc == "yes", naming? })
  | _ => none

/-- The child process's work (`--entries FILE...`): imports the files' modules together and
prints every entry as a row. -/
def printEntries (files : Array String) : IO Unit := do
  enableInits
  let env ← importModules (files.map fun f => { module := moduleOfFile f }) {} (loadExts := true)
  for f in files do
    for e in ← entriesOf env (moduleOfFile f) do
      IO.println (e.row f)

/-- Runs this executable as a child on one group of files and reads back its rows. Each group
gets its own process: an imported environment stays mapped until the process ends, and IDEiL's
modules import all of `Lean`, so importing eleven groups in one process would hold eleven copies
(13 GB, measured) where one at a time holds one. -/
def loadGroup (files : Array String) : IO (Array (String × Entry) × Option String) := do
  if files.isEmpty then return (#[], none)
  let out ← IO.Process.output { cmd := (← IO.appPath).toString, args := #["--entries"] ++ files }
  if out.exitCode != 0 then
    let more := if files.size > 1 then " ..." else ""
    return (#[], some s!"{files[0]!}{more}: {out.stderr.trimAscii}")
  return ((out.stdout.splitOn "\n").filterMap Entry.parse? |>.toArray, none)

/-- Loads `files`: the modules without `main` in one group, each executable root on its own;
the files without a `.olean`, with a stale one, or whose group failed to import, are
`unbuilt`. -/
def load (files : Array String) : IO Loaded := do
  let mut built := #[]
  let mut unbuilt := #[]
  let mut stale := #[]
  for f in files do
    if !(← (oleanOf f).pathExists) then unbuilt := unbuilt.push f
    else if ← staleOlean f then
      unbuilt := unbuilt.push f
      stale := stale.push f
    else built := built.push f
  let mut groups := #[#[]]
  for f in built do
    if definesMain (← IO.FS.readFile f) then groups := groups.push #[f]
    else groups := groups.modify 0 (·.push f)
  let mut rows := #[]
  for g in groups do
    let (rs, err?) ← loadGroup g
    if let some err := err? then
      IO.eprintln s!"ideil-doc-check: could not import {err}"
      unbuilt := unbuilt ++ g
    rows := rows ++ rs
  let entries := built.filterMap fun f =>
    if unbuilt.contains f then none
    else some (f, (rows.filter (·.1 == f)).map (·.2))
  return { entries, unbuilt, stale }

/-! ### Self-test -/

/-- The self-test's fixture module: one declaration per rule, checked or exempt. -/
def fixture : String := "
/-- Documented. -/
def documented : Nat := 1
def undocumented : Nat := 2
private def hidden : Nat := 3
theorem aTheorem : True := trivial
/-- A structure. -/
structure Point where
  /-- A documented field. -/
  x : Nat
  y : Nat
  deriving Repr, BEq, Hashable, Inhabited
structure Bare where
  a : Nat
/-- A structure with a parent. -/
structure Point3 extends Point where
  /-- A documented field. -/
  z : Nat
/-- An enumeration. -/
inductive Color where
  /-- A documented constructor. -/
  | red
  | green
  deriving DecidableEq, Repr, Inhabited, Hashable, Ord
instance : ToString Point := ⟨fun _ => \"p\"⟩
instance namedInstance : ToString Bare := ⟨fun _ => \"b\"⟩
/-- A definition with a `where` helper. -/
def withHelper (n : Nat) : Nat := go n
where
  go (k : Nat) : Nat := k + 1
/-- A partial definition. -/
partial def loop (n : Nat) : Nat := if n > 100 then n else loop (n + 1)
opaque anOpaque : Nat
abbrev anAbbrev : Nat := 4
/-- A class. -/
class Shape (α : Type) where
  area : α → Nat
/-- Inherits nothing; the next one inherits this. -/
def source : Nat := 5
@[inherit_doc source] def inherits : Nat := 5
/-- An underscore name. -/
def snake_name : Nat := 6
/-- A lower-case type name. -/
structure lowerType where
  /-- A documented field. -/
  q : Nat
/-- A type-valued definition. -/
def MyType : Type := Nat
initialize counter : IO.Ref Nat ← IO.mkRef 0
"

/-- The declarations of `fixture` the check must report as undocumented, in file order. -/
def expectedMissing : List String :=
  ["undocumented", "Point.y", "Bare", "Bare.a", "Color.green", "anOpaque", "anAbbrev",
   "Shape.area", "counter"]

/-- The declarations of `fixture` the naming report must list. -/
def expectedNaming : List String := ["snake_name", "lowerType"]

/-- Elaborates `fixture` and compares the check's answers with the expected lists; also checks
the path matching. Prints every difference; returns whether there was none. -/
def selftest : IO Bool := do
  enableInits
  let some env ← Elab.runFrontend fixture {} "DocCheckFixture.lean" `DocCheckFixture
    | IO.println "selftest: FAIL (the fixture does not elaborate)"; return false
  let es ← entriesOf env `DocCheckFixture
  let missing := (es.filter (!·.documented)).toList.map (·.name)
  let naming := (es.filter (·.naming?.isSome)).toList.map (·.name)
  let mut pass := true
  if missing != expectedMissing then
    IO.println s!"selftest: undocumented {missing}, expected {expectedMissing}"
    pass := false
  if naming != expectedNaming then
    IO.println s!"selftest: naming {naming}, expected {expectedNaming}"
    pass := false
  -- a declaration in an imported structure's namespace whose lines fall inside that structure's
  -- range in its own file is not its helper: it is checked (the fixture puts one there)
  if let some r := rangesOf? env `Prod then
    let line := r.range.pos.line + 1
    if line < r.range.endPos.line then
      let src := String.ofList (List.replicate (line - 1) '\n') ++ "def Prod.crossFile : Nat := 0\n"
      enableInits  -- the first import cleared Lean's process-global initializer flag
      let some env2 ← Elab.runFrontend src {} "DocCheckCross.lean" `DocCheckCross
        | IO.println "selftest: FAIL (the cross-file fixture does not elaborate)"; return false
      if kindOf? env2 `Prod.crossFile != some .definition then
        IO.println "selftest: a declaration inside another file's structure range was exempted"
        pass := false
  let paths : List (String × String × Bool) :=
    [("Ideil/Core/", "Ideil/Core/Buffer.lean", true), ("Ideil/Core/", "Ideil/CoreX.lean", false),
     ("Ideil/UI/Run*.lean", "Ideil/UI/RunGit.lean", true),
     ("Ideil/UI/Run*.lean", "Ideil/UI/VM/RunX.lean", false),
     ("Ideil/**/Run*.lean", "Ideil/UI/VM/RunX.lean", true),
     ("Main.lean", "Main.lean", true), ("Main.lean", "EngineMain.lean", false)]
  for (entry, file, want) in paths do
    if underEntry entry file != want then
      IO.println s!"selftest: {entry} vs {file}: expected {want}"
      pass := false
  -- stale inputs: a trace in Lake's shape, and this tool's own module, which `lake exe` has just
  -- built (when run from the repository root)
  let tr := Lean.Json.parse "{\"inputs\": [[\"deps\", [[\"x\", \"00\"]]], \
    [\"/r/Ideil/A.lean\", \"0123456789abcdef\"], [\"options\", []]]}"
  let found := tr.toOption.bind fun j => traceSourceHash (j.getObjValD "inputs") "/Ideil/A.lean"
  if found != some "0123456789abcdef" then
    IO.println s!"selftest: the trace's source hash: {found}"
    pass := false
  let me := "LeanTests/DocCheck.lean"
  if ← (oleanOf me).pathExists then
    if ← staleOlean me then
      IO.println s!"selftest: {me} reads as stale right after its build"
      pass := false
    let t ← IO.FS.readFile me
    if (Lake.Hash.ofText t).hex == (Lake.Hash.ofText (t ++ "\n")).hex then
      IO.println "selftest: an edit does not change the source hash"
      pass := false
  IO.println s!"selftest: {es.size} fixture declarations; {if pass then "PASS" else "FAIL"}"
  return pass

/-! ### Main -/

/-- The usage text (`--help`). -/
def usage : String :=
  "usage: lake exe ideil-doc-check [--list | --enforce | --tsv | --naming] [PATH...]\n" ++
  "       lake exe ideil-doc-check --selftest\n" ++
  "PATH: a file, a directory ending in /, or a glob; see docs/STYLE.md \"Docstrings\"."

/-- The directory a file's counts are summed under: `Ideil/<Dir>` for `Ideil/`, else the top
level (`IdeilGui`, `LeanTests`, or the root file itself). -/
def groupOf (f : String) : String :=
  match f.splitOn "/" with
  | "Ideil" :: d :: _ :: _ => s!"Ideil/{d}"
  | "Ideil" :: _ :: [] => f
  | top :: _ :: _ => top
  | _ => f

/-- Prints the report: undocumented declarations per module (most first), totals per
directory, the unbuilt files, and the naming count. -/
def report (l : Loaded) : IO Unit := do
  let rows := l.entries.filterMap fun (f, es) =>
    let n := (es.filter (!·.documented)).size
    if n == 0 then none else some (f, n, es.size)
  IO.println "== undocumented public declarations per module (undocumented / checked)"
  for (f, n, t) in rows.qsort (fun a b => a.2.1 > b.2.1 || (a.2.1 == b.2.1 && a.1 < b.1)) do
    IO.println s!"{n} / {t}  {f}"
  IO.println "== per directory (undocumented / checked, files with any / files)"
  let groups := (l.entries.map (groupOf ·.1)).toList.eraseDups
  for g in groups do
    let fs := l.entries.filter (groupOf ·.1 == g)
    let n := fs.foldl (fun a (_, es) => a + (es.filter (!·.documented)).size) 0
    let t := fs.foldl (fun a (_, es) => a + es.size) 0
    let withAny := (fs.filter fun (_, es) => es.any (!·.documented)).size
    IO.println s!"{g}: {n} / {t}, {withAny} / {fs.size} files"
  for f in l.unbuilt do IO.println (unbuiltLine l f)
  let all := l.entries.foldl (fun a (_, es) => a ++ es) #[]
  let missing := (all.filter (!·.documented)).size
  let naming := (all.filter (·.naming?.isSome)).size
  IO.println s!"doc-check: {missing} undocumented of {all.size} public declarations in \
        {l.entries.size} modules; {l.unbuilt.size} not built or stale; {naming} naming reports"

/-- Prints every undocumented declaration of `l` as `file:line: <kind> <name>`; returns the
count. -/
def listMissing (l : Loaded) : IO Nat := do
  let mut n := 0
  for (f, es) in l.entries do
    for e in es do
      unless e.documented do
        IO.println s!"{f}:{e.line}: doc: undocumented public {e.kind.word} `{e.name}`"
        n := n + 1
  return n

/-- The tool's entry point: parses the mode and the paths, loads, prints, sets the exit code. -/
def run (args : List String) : IO UInt32 := do
  let modes := ["--list", "--enforce", "--tsv", "--naming", "--selftest", "--report"]
  if args.contains "-h" || args.contains "--help" then
    IO.println usage
    return 0
  if args.head? == some "--entries" then
    initSearchPath (← findSysroot) [".lake/build/lib/lean"]
    printEntries args.tail.toArray
    return 0
  let mode := (args.find? (modes.contains ·)).getD "--report"
  let paths := args.filter (!modes.contains ·)
  if let some bad := paths.find? (·.startsWith "-") then
    IO.eprintln s!"ideil-doc-check: unknown option {bad}\n{usage}"
    return 2
  initSearchPath (← findSysroot) [".lake/build/lib/lean"]
  if mode == "--selftest" then return if ← selftest then 0 else 1
  unless ← System.FilePath.pathExists "lakefile.lean" do
    IO.eprintln "ideil-doc-check: run it from the repository root (lake exe ideil-doc-check)"
    return 2
  let enforced ← enforcedEntries
  let entries := if paths.isEmpty && mode == "--enforce" then enforced.toList else paths
  let files := (← trackedFiles).filter fun f =>
    entries.isEmpty || entries.any (underEntry · f)
  if mode == "--enforce" && entries.isEmpty then
    IO.println "doc-check --enforce: nothing enforced (scripts/style-enforced.txt is empty); PASS"
    return 0
  let l ← load files
  match mode with
  | "--list" =>
    discard <| listMissing l
    for f in l.unbuilt do IO.println (unbuiltLine l f)
    return 0
  | "--tsv" =>
    for f in l.unbuilt do IO.eprintln (unbuiltLine l f)
    IO.println "file\tline\tmodule\tname\tkind\tdocumented\tnaming"
    for (f, es) in l.entries do
      for e in es do IO.println (e.row f)
    return 0
  | "--naming" =>
    for (f, es) in l.entries do
      for e in es do
        if let some why := e.naming? then
          IO.println s!"{f}:{e.line}: naming: `{e.name}` ({e.kind.word}) should be {why}"
    return 0
  | "--enforce" =>
    let n ← listMissing l
    for f in l.unbuilt do IO.println (unbuiltLine l f)
    let bad := n + l.unbuilt.size
    IO.println s!"doc-check --enforce {" ".intercalate entries}: {n} undocumented in \
          {l.entries.size} modules, {l.unbuilt.size} not built or stale; \
          {if bad == 0 then "PASS" else "FAIL"}"
    return if bad == 0 then 0 else 1
  | _ =>
    report l
    if enforced.isEmpty then
      IO.println "doc-check: no enforced paths (scripts/style-enforced.txt is empty); PASS"
      return 0
    let inEnforced := l.entries.filter fun (f, _) => enforced.any (underEntry · f)
    let unbuiltEnforced := l.unbuilt.filter fun f => enforced.any (underEntry · f)
    let n ← listMissing { entries := inEnforced }
    for f in unbuiltEnforced do IO.println (unbuiltLine l f)
    let bad := n + unbuiltEnforced.size
    IO.println s!"doc-check: enforced {enforced.size} entries, {n} undocumented there, \
          {unbuiltEnforced.size} not built or stale; {if bad == 0 then "PASS" else "FAIL"}"
    return if bad == 0 then 0 else 1

end LeanTests.DocCheck

/-- `ideil-doc-check`: see the module docstring. -/
def main (args : List String) : IO UInt32 :=
  LeanTests.DocCheck.run args
