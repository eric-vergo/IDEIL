/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# The auto-blueprint extractor

The data of a generated blueprint, read from a project's compiled modules: every declaration of
the project's own modules with its kind, source range, signature, docstring, status (proved, a
`sorry` in it, depending on a `sorry`, an axiom, opaque, unverified), the axioms it depends on,
the dependency edges between the declarations, statement edges (from the type) apart from proof
edges (from the value), and the constants its source mentions with their positions (from the
module's `.ilean` file), with the signature and docstring of each such constant once per module,
so a generated page can show the source highlighted with hovers. Nothing is elaborated and
nothing is written into the project: the modules' `.olean` files are imported, read and dropped
with the process.

This file is used twice. `ideil-engine --serve` links it and answers the worker request
`Req.autoBlueprint` with `extract` (a project on IDEiL's own toolchain), and for a project on
another toolchain IDEiL runs this file's text, with a `main` appended (`scriptMain`), under that
toolchain's `lean --run` (`Ideil.Project.AutoBlueprint`). So it imports only `Lean` and uses no
IDEiL module.

## Main definitions

* `Request`: the modules to read and the file to write.
* `Node`, `ModuleOut`, `Result`: the data written, one `ModuleOut` per module. The schema is
  described in `docs/decisions/WP7-BP3-auto-blueprint.md`.
* `Occurrence`, `Hover`, `occurrencesOf`, `hoversOf`: the constants a declaration's source
  mentions and what a reader sees on them.
* `axiomClass`, `sortAxioms`: the classes and the display order of the axioms, the same as the
  verso-blueprint fork's `Informal.Data.AxiomClass` so that generated sites and blueprint sites
  agree.
* `extract`: imports the modules and computes the `Result`.
* `scriptMain`: the command line of the script route.

## Implementation notes

**Which constants are declarations.** A constant of an own module is a declaration (a node)
when its name, with a private prefix removed, is not an internal detail (`Name.isInternalDetail`:
`_proof_1`, `match_1`, `eq_1`, …), it has a source range of its own, and it is not a companion
Lean generates for an inductive type (constructor, recursor, `casesOn`, `noConfusion`, structure
projection) or a matcher. Private declarations are nodes, under their private name, with the
name the user wrote as `display`.

**Edges through helpers.** A declaration's type and value mention constants. A mentioned node is
an edge; a constant of another package is an external use; any other constant of an own module (a
`match_` or `_proof_` auxiliary, a companion of an inductive type, an equation lemma) is walked
through, once, to the nodes and external constants it mentions, so a proof that goes through an
auxiliary keeps its edges. A companion of an inductive type stands for the type itself.

**Status.** `axiom` and `opaque` by kind; `unverified` when a theorem's or definition's value is
not in the imported data, or its axioms cannot be collected; `sorry-here` when `sorryAx` occurs in
the declaration itself or in its own auxiliaries; `depends-on-sorry` when only its axioms
(`Lean.collectAxioms`) contain `sorryAx`; `proved` otherwise.

Positions are LSP positions, as in the `.ilean` files: 0-based lines, UTF-16 columns.
-/

namespace Ideil.Project.AutoBlueprintCore

open Lean Meta

/-- The format tag of `Result`; a reader refuses another. -/
def formatTag : String := "ideil-autobp-2"

/-- The class of an axiom, from its name: `sorry` (`sorryAx`), `standard` (`propext`,
`Classical.choice`, `Quot.sound`), `compiler-trusted` (a name with a `_native` component, as
`native_decide` adds) or `other`. -/
def axiomClass (n : Name) : String :=
  if n == ``sorryAx then "sorry"
  else if n == ``propext || n == ``Classical.choice || n == ``Quot.sound then "standard"
  else if n.components.contains `_native then "compiler-trusted"
  else "other"

/-- The display rank of an axiom class: what most limits trust first. -/
def axiomRank : String → Nat
  | "sorry" => 0
  | "other" => 1
  | "compiler-trusted" => 2
  | _ => 3

/-- Distinct axioms in display order: by class (`axiomRank`), then by name. -/
def sortAxioms (axioms : Array Name) : Array Name :=
  let distinct := axioms.foldl (init := #[]) fun acc a => if acc.contains a then acc else acc.push a
  distinct.qsort fun a b =>
    let ra := axiomRank (axiomClass a)
    let rb := axiomRank (axiomClass b)
    ra < rb || (ra == rb && a.toString < b.toString)

/-- What to extract: the modules to read, imported together, the project's own modules, and the
file the `Result` is written to. -/
structure Request where
  /-- The modules to read (imported together). -/
  modules : Array Name
  /-- Every module of the project: their declarations are the nodes an edge may reach, and their
  other constants are walked through. Those not imported by `modules` are ignored. -/
  own : Array Name
  /-- The file the `Result` is written to (JSON). -/
  out : String
  /-- Also count declarations and edges the way the first research experiment did
  (`Compat`). -/
  compat : Bool := false
  deriving ToJson, FromJson, Inhabited, Repr

/-- An edge from a declaration to another declaration of the project. -/
structure Use where
  /-- The declaration used. -/
  name : Name
  /-- `statement` (used in the type) or `proof` (used only in the value). -/
  kind : String
  deriving ToJson, FromJson, BEq, Inhabited, Repr

/-- An occurrence of a constant (of any package) in a declaration's source, as the module's
`.ilean` file records it. -/
structure Occurrence where
  /-- Where (LSP: 0-based lines, UTF-16 columns). -/
  range : Lsp.Range
  /-- The constant. -/
  name : Name
  /-- The occurrence is the constant's own declaration (its name where it is declared). -/
  isDef : Bool := false
  deriving ToJson, FromJson, BEq, Inhabited, Repr

/-- What a reader sees on pointing at a constant: its signature and its docstring. -/
structure Hover where
  /-- The constant. -/
  name : Name
  /-- Its pretty-printed signature (`signatureOf`). -/
  signature : String
  /-- Its docstring, if any (at most `maxHoverDoc` characters). -/
  doc : Option String := none
  deriving ToJson, FromJson, BEq, Inhabited, Repr

/-- An axiom a declaration depends on, with its class (`axiomClass`). -/
structure AxiomUse where
  /-- The axiom. -/
  name : Name
  /-- Its class. -/
  «class» : String
  deriving ToJson, FromJson, BEq, Inhabited, Repr

/-- One declaration of the project. -/
structure Node where
  /-- The constant's name (a private one with its `_private` prefix). -/
  name : Name
  /-- The name the user wrote (the private prefix removed). -/
  display : Name
  /-- `theorem`, `def`, `instance`, `structure`, `class`, `inductive`, `axiom` or `opaque`. -/
  kind : String
  /-- Declared `private`. -/
  isPrivate : Bool := false
  /-- The whole declaration in its source file. -/
  range : Option Lsp.Range := none
  /-- Its name in its source file. -/
  selection : Option Lsp.Range := none
  /-- The pretty-printed signature (`theorem foo (n : ℕ) : …`). -/
  signature : String := ""
  /-- The docstring, if any. -/
  doc : Option String := none
  /-- `proved`, `sorry-here`, `depends-on-sorry`, `axiom`, `opaque` or `unverified`. -/
  status : String
  /-- The axioms it depends on, in display order (`sortAxioms`). -/
  axioms : Array AxiomUse := #[]
  /-- Attributes of interest: `simp`, `instance`, `reducible`, `irreducible`, `noncomputable`,
  `deprecated`, `implemented_by`, `extern`. -/
  attrs : Array String := #[]
  /-- The project's declarations it uses, sorted by name. -/
  uses : Array Use := #[]
  /-- The constants of other packages it uses, sorted by name. -/
  external : Array Name := #[]
  /-- The constants its source mentions, where (from the `.ilean` file), by position. -/
  occurrences : Array Occurrence := #[]
  deriving ToJson, FromJson, Inhabited, Repr

/-- The first research experiment's view of a module, for comparison: every constant that is not an
internal detail, and its uses of such constants of any own module. -/
structure Compat where
  /-- Constants of the module that are not internal details. -/
  declarations : Array Name
  /-- Their uses of such constants of any own module, as (user, used); type and value together,
  each used constant once. -/
  edges : Array (Name × Name)
  deriving ToJson, FromJson, Inhabited, Repr

/-- The declarations of one module. -/
structure ModuleOut where
  /-- The module. -/
  module : Name
  /-- Its declarations, by source position. -/
  nodes : Array Node
  /-- The hover of each constant the declarations' sources mention (`Node.occurrences`). -/
  hovers : Array Hover := #[]
  /-- The research experiment's view, when asked for. -/
  compat : Option Compat := none
  deriving ToJson, FromJson, Inhabited, Repr

/-- The answer to a `Request`. -/
structure Result where
  /-- `formatTag`. -/
  format : String := formatTag
  /-- The Lean version that read the modules. -/
  toolchain : String
  /-- Constants in the imported environment. -/
  constants : Nat
  /-- Time to import the modules (ms). -/
  importMs : Nat
  /-- Time to extract the data (ms). -/
  extractMs : Nat
  /-- One entry per own module. -/
  modules : Array ModuleOut
  deriving ToJson, FromJson, Inhabited, Repr

/-! ### Declarations -/

/-- The inductive type a constructor, recursor, `casesOn`, `noConfusion` or structure projection
belongs to; `none` for any other constant. -/
def parentType? (env : Environment) (n : Name) : Option Name :=
  match env.find? n with
  | some (.ctorInfo c) => some c.induct
  | some (.recInfo _) => some n.getPrefix
  | _ =>
    if isAuxRecursor env n || isNoConfusion env n then some n.getPrefix
    else match env.getProjectionFnInfo? n with
      | some p => match env.find? p.ctorName with
        | some (.ctorInfo c) => some c.induct
        | _ => none
      | none => none

/-- `n` with a private prefix removed. -/
def userName (n : Name) : Name := (privateToUserName? n).getD n

/-- A declaration's kind (see `Node.kind`); `none` for the kinds that are never nodes. -/
def kindOf (env : Environment) (n : Name) : ConstantInfo → Option String
  | .thmInfo _ => some (if isInstanceCore env n then "instance" else "theorem")
  | .defnInfo _ => some (if isInstanceCore env n then "instance" else "def")
  | .axiomInfo _ => some "axiom"
  | .opaqueInfo _ => some (if isInstanceCore env n then "instance" else "opaque")
  | .inductInfo _ =>
    some (if isClass env n then "class" else if isStructure env n then "structure" else "inductive")
  | _ => none

/-- An LSP range from a declaration range (0-based lines, UTF-16 columns). -/
def lspRange (r : DeclarationRange) : Lsp.Range :=
  ⟨⟨r.pos.line - 1, r.charUtf16⟩, ⟨r.endPos.line - 1, r.endCharUtf16⟩⟩

/-- Whether constant `n` of an own module is a declaration (see the module docstring). -/
def isNodeName (n : Name) (ci : ConstantInfo) : CoreM Bool := do
  let env ← getEnv
  if (userName n).isInternalDetail then return false
  if (kindOf env n ci).isNone || (parentType? env n).isSome || isMatcherCore env n then
    return false
  return (← findDeclarationRanges? n).isSome

/-! ### Walking through helpers -/

/-- What a walk found: declarations, constants of other packages, and whether `sorryAx` was
met. -/
structure Walk where
  /-- Declarations reached. -/
  nodes : NameSet := {}
  /-- Constants of other packages reached. -/
  ext : NameSet := {}
  /-- `sorryAx` reached. -/
  hasSorry : Bool := false
  deriving Inhabited

/-- Both walks together. -/
def Walk.merge (a b : Walk) : Walk :=
  { nodes := b.nodes.foldl (·.insert ·) a.nodes, ext := b.ext.foldl (·.insert ·) a.ext,
    hasSorry := a.hasSorry || b.hasSorry }

/-- What a walk reads: the environment, the declarations and the own modules. -/
structure WalkCtx where
  /-- The imported environment. -/
  env : Environment
  /-- The declarations. -/
  nodes : NameSet
  /-- The indices of the own modules. -/
  own : Std.HashSet Nat

/-- The walks of helpers done so far, and the helpers being walked (a cycle stops there). -/
abbrev WalkM := StateM (NameMap Walk × NameSet)

mutual

/-- The walk of every constant `e` mentions. -/
partial def walkExpr (cx : WalkCtx) (e : Expr) : WalkM Walk :=
  e.getUsedConstants.foldlM (init := {}) fun w c => return w.merge (← walkUse cx c)

/-- The walk of one mentioned constant: a declaration, an external constant, or a helper walked
through (memoised). -/
partial def walkUse (cx : WalkCtx) (c : Name) : WalkM Walk := do
  if c == ``sorryAx then return { hasSorry := true }
  if cx.nodes.contains c then return { nodes := ({} : NameSet).insert c }
  let isOwn := match cx.env.getModuleIdxFor? c with
    | some i => cx.own.contains i.toNat
    | none => false
  if !isOwn then return { ext := ({} : NameSet).insert c }
  if let some p := parentType? cx.env c then
    if cx.nodes.contains p then return { nodes := ({} : NameSet).insert p }
  let (memo, visiting) ← get
  if let some w := memo.find? c then return w
  if visiting.contains c then return {}
  set (memo, visiting.insert c)
  let some ci := cx.env.find? c | return {}
  let tw ← walkExpr cx ci.type
  let vw ← match ci.value? (allowOpaque := true) with
    | some v => walkExpr cx v
    | none => pure {}
  let w := tw.merge vw
  modify fun (m, v) => (m.insert c w, v.erase c)
  return w

end

/-! ### Extraction -/

/-- The attributes of interest of `n` (see `Node.attrs`). -/
def attrsOf (env : Environment) (n : Name) : Array String := Id.run do
  let mut out := #[]
  if (simpExtension.getState env).lemmaNames.contains (.decl n) then out := out.push "simp"
  if isInstanceCore env n then out := out.push "instance"
  match getReducibilityStatusCore env n with
  | .reducible => out := out.push "reducible"
  | .irreducible => out := out.push "irreducible"
  | _ => pure ()
  if isNoncomputable env n then out := out.push "noncomputable"
  if Linter.isDeprecated env n then out := out.push "deprecated"
  if (Compiler.implementedByAttr.getParam? env n).isSome then out := out.push "implemented_by"
  if isExtern env n then out := out.push "extern"
  return out

/-- The module that declares `n` (`.anonymous` when none does). -/
def moduleOf (env : Environment) (n : Name) : Name :=
  match env.getModuleIdxFor? n with
  | some i => (env.header.moduleNames[i.toNat]?).getD .anonymous
  | none => .anonymous

/-- The pretty-printed signature of `n` at width 100 (printed as from `n`'s own module, so a
private name shows as written); the type alone when the signature cannot
be printed. -/
def signatureOf (n : Name) (ci : ConstantInfo) : MetaM String := do
  try
    return (← PrettyPrinter.ppSignature n).fmt.pretty 100
  catch _ =>
    try return (← ppExpr ci.type).pretty 100 catch _ => return toString ci.type

/-- The node of declaration `n` (memo: the helpers walked so far). -/
def nodeOf (cx : WalkCtx) (n : Name) (ci : ConstantInfo) (memo : NameMap Walk) :
    MetaM (Node × NameMap Walk) := do
  let env := cx.env
  let ((tw, vw), (memo, _)) := (do
      let tw ← walkExpr cx ci.type
      let vw ← match ci.value? (allowOpaque := true) with
        | some v => walkExpr cx v
        | none => pure {}
      return (tw, vw) : WalkM (Walk × Walk)).run (memo, {})
  let statement := tw.nodes.erase n
  let proof := (vw.nodes.erase n).foldl (init := ({} : NameSet)) fun s u =>
    if statement.contains u then s else s.insert u
  let uses := (statement.toArray.map fun u => ({ name := u, kind := "statement" } : Use)) ++
    proof.toArray.map fun u => { name := u, kind := "proof" }
  let uses := uses.qsort fun a b => a.name.toString < b.name.toString
  let external := (tw.merge vw).ext.toArray.qsort (·.toString < ·.toString)
  let axioms? ← try pure (some (← collectAxioms n)) catch _ => pure none
  let axioms := sortAxioms (axioms?.getD #[])
  let kind := (kindOf env n ci).getD "def"
  let hasValue := (ci.value? (allowOpaque := true)).isSome
  let status :=
    if kind == "axiom" then "axiom"
    else if ci matches .opaqueInfo _ then "opaque"
    else if axioms?.isNone || ((ci matches .thmInfo _ | .defnInfo _) && !hasValue) then
      "unverified"
    else if tw.hasSorry || vw.hasSorry then "sorry-here"
    else if axioms.contains ``sorryAx then "depends-on-sorry"
    else "proved"
  let rng ← findDeclarationRanges? n
  let doc ← findDocString? env n
  let node : Node := {
    name := n, display := userName n, kind, isPrivate := (privateToUserName? n).isSome
    range := rng.map (lspRange ·.range), selection := rng.map (lspRange ·.selectionRange)
    signature := ← tryCatchRuntimeEx
      (withCurrHeartbeats (withEnv (env.setMainModule (moduleOf env n)) (signatureOf n ci)))
      fun _ => pure (toString ci.type), doc, status
    axioms := axioms.map fun a => { name := a, «class» := axiomClass a }
    attrs := attrsOf env n, uses, external }
  return (node, memo)

/-! ### Occurrences and hovers -/

/-- The longest docstring a hover carries; a longer one is cut at a paragraph. -/
def maxHoverDoc : Nat := 4000

/-- `doc` cut to at most `maxHoverDoc` characters, at the last paragraph break before it. -/
def shortDoc (doc : String) : String :=
  if doc.length ≤ maxHoverDoc then doc else
  let head := (doc.take maxHoverDoc).toString
  let paras := head.splitOn "\n\n"
  let kept := if paras.length > 1 then "\n\n".intercalate paras.dropLast else head
  kept ++ " …"

/-- Whether position `a` comes before `b` or is `b` (both LSP). -/
def posLE (a b : Lsp.Position) : Bool :=
  a.line < b.line || (a.line == b.line && a.character ≤ b.character)

/-- Whether position `p` is inside `r` (both LSP). -/
def rangeContains (r : Lsp.Range) (p : Lsp.Position) : Bool :=
  posLE r.start p && posLE p r.end

/-- The constant occurrences module `m`'s `.ilean` file records (none when it cannot be read). -/
def occurrencesOf (m : Name) : IO (Array Occurrence) := do
  let ilean ← try
      let olean ← findOLean m
      some <$> Server.Ilean.load (olean.withExtension "ilean")
    catch _ => pure none
  let some ilean := ilean | return #[]
  let mut out := #[]
  for (id, info) in ilean.references do
    let .const _ n := id | continue
    let name := n.toName
    if name.isAnonymous then continue
    if let some d := info.definition? then
      out := out.push { range := d.range, name, isDef := true }
    for l in info.usages do
      out := out.push { range := l.range, name }
  let pos (o : Occurrence) : Nat × Nat := (o.range.start.line, o.range.start.character)
  return out.qsort fun a b =>
    (pos a).1 < (pos b).1 || ((pos a).1 == (pos b).1 && (pos a).2 < (pos b).2)

/-- The hover of each constant of `names` the environment has. Each signature is printed with a
heartbeat budget of its own; one that runs out (or fails) shows the type as `toString` gives
it. -/
def hoversOf (names : Array Name) : MetaM (Array Hover) := do
  let env ← getEnv
  let mut out := #[]
  for n in names do
    let some ci := env.find? n | continue
    let signature ← tryCatchRuntimeEx
      (withCurrHeartbeats (withEnv (env.setMainModule (moduleOf env n)) (signatureOf n ci)))
      fun _ => pure (toString ci.type)
    let doc := (← findDocString? env n).map shortDoc
    out := out.push { name := n, signature, doc }
  return out

/-- The research experiment's view of one module (`Compat`). -/
def compatOf (cx : WalkCtx) (names : Array Name) : Compat := Id.run do
  let isDecl (c : Name) : Bool :=
    !c.isInternalDetail && match cx.env.getModuleIdxFor? c with
      | some i => cx.own.contains i.toNat
      | none => false
  let decls := names.filter isDecl
  let mut edges := #[]
  for n in decls do
    let some ci := cx.env.find? n | continue
    let used := ci.type.getUsedConstantsAsSet
    let used := match ci.value? (allowOpaque := true) with
      | some v => v.getUsedConstants.foldl (fun (s : NameSet) c => s.insert c) used
      | none => used
    edges := edges ++ (used.toArray.filter isDecl).map (n, ·)
  return { declarations := decls, edges }

/-- The data of `modules` in `env` (imported already), `own` being the project's modules. -/
def extractFrom (env : Environment) (modules own : Array Name) (compat : Bool) :
    MetaM (Array ModuleOut) := do
  let ownIdx : Std.HashSet Nat := own.foldl (init := {}) fun s m =>
    match env.getModuleIdx? m with
    | some i => s.insert i.toNat
    | none => s
  -- the declarations of every own module first: an edge may point into any of them
  let mut perModule : Array (Name × Array Name) := #[]
  let mut nodes : NameSet := {}
  for m in own do
    let some i := env.getModuleIdx? m | continue
    let some md := env.header.moduleData[i.toNat]? | continue
    let mut ns := #[]
    for n in md.constNames do
      let some ci := env.find? n | continue
      if ← isNodeName n ci then
        ns := ns.push n
        nodes := nodes.insert n
    if modules.contains m then perModule := perModule.push (m, ns)
  let cx : WalkCtx := { env, nodes, own := ownIdx }
  let mut memo : NameMap Walk := {}
  let mut out := #[]
  for (m, ns) in perModule do
    let occs ← occurrencesOf m
    let mut ms := #[]
    let mut mentioned : NameSet := {}
    for n in ns do
      let some ci := env.find? n | continue
      let (node, memo') ← nodeOf cx n ci memo
      memo := memo'
      let mine := match node.range with
        | some r => occs.filter fun o => rangeContains r o.range.start
        | none => #[]
      mentioned := mine.foldl (·.insert ·.name) mentioned
      ms := ms.push { node with occurrences := mine }
    let pos (x : Node) : Nat × Nat :=
      match x.selection with
      | some r => (r.start.line, r.start.character)
      | none => (0, 0)
    let sorted := ms.qsort fun a b => (pos a).1 < (pos b).1 ||
      ((pos a).1 == (pos b).1 && (pos a).2 < (pos b).2)
    let c? := if compat then
        let names := match env.getModuleIdx? m with
          | some i => (env.header.moduleData[i.toNat]?.map (·.constNames)).getD #[]
          | none => #[]
        some (compatOf cx names)
      else none
    let hovers ← hoversOf (mentioned.toArray.qsort (·.toString < ·.toString))
    out := out.push { module := m, nodes := sorted, hovers, compat := c? }
  return out

/-- Imports `req.modules` (running their initialisers: only for a folder the user trusts) and
writes the `Result` to `req.out`. The search path must already name the project's `.olean`
directories. Returns the result. -/
unsafe def extract (req : Request) : IO Result := do
  enableInitializersExecution
  let t0 ← IO.monoMsNow
  let env ← importModules (req.modules.map fun m => { module := m }) {} (loadExts := true)
  let t1 ← IO.monoMsNow
  let x : MetaM (Array ModuleOut) := extractFrom env req.modules req.own req.compat
  let (mods, _) ← (x.run' {} {}).toIO { fileName := "", fileMap := default } { env }
  let t2 ← IO.monoMsNow
  let r : Result := { toolchain := Lean.versionString, constants := env.constants.map₁.size,
                      importMs := t1 - t0, extractMs := t2 - t1, modules := mods }
  IO.FS.writeFile req.out (toJson r).compress
  return r

/-- The script route: `lean --run <this file with a main> <request.json>`; the request as
`Request`'s JSON. Prints one summary line; exit 0 on success, 1 on a usage error, 2 when the
extraction failed. -/
unsafe def scriptMain (args : List String) : IO UInt32 := do
  let [reqFile] := args | IO.eprintln "usage: autobp <request.json>"; return 1
  try
    let j ← IO.ofExcept (Json.parse (← IO.FS.readFile reqFile))
    let req ← IO.ofExcept (fromJson? j : Except String Request)
    initSearchPath (← findSysroot)
    let r ← extract req
    let n := r.modules.foldl (· + ·.nodes.size) 0
    IO.println s!"autobp: {r.modules.size} modules, {n} declarations, import {r.importMs} ms"
    return 0
  catch e =>
    IO.eprintln s!"autobp: {e}"
    return 2

end Ideil.Project.AutoBlueprintCore
