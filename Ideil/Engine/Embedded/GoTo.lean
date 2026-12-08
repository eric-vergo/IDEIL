/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import Lean.Server.FileWorker.RequestHandling
import Ideil.Engine.Embedded.Requests
import Ideil.Engine.SrcPath

/-!
# Embedded engine: navigation (definition, references, rename, outline)

`definitionAt` is a copy of `Lean.Server.locationLinksOfInfo` (term, field, option, doc-elab, delab
and error-name info, `import` commands, and the elaborator fallback). But it makes "module + ranges"
targets, and resolves the module to a source file with `Ideil.Engine.SrcPath`. It never uses
`documentUriFromModule?`, which searches `IO.appDir/../src/lean` (the own `bin` of IDEiL) and drops
each toolchain target silently. The function still returns a module whose source it cannot find,
with `path := ""`.

`referencesAt` and `renameAt` use `findModuleRefs` on the elaborated commands, of this file only.
`symbols` runs the `handleDocumentSymbol` of the toolchain on the finished commands, and flattens
the result.

All four use only the finished snapshots. That is the whole file after the current version is fully
reported, or the finished prefix during the elaboration.

## References

* `docs/design/lean-features.md`: the design of navigation.
-/

namespace Ideil.Engine.Embedded

open Lean Lean.Server Lean.Elab RequestM

/-! ### Definition -/

/-- A definition target before module → path resolution. -/
structure RawTarget where
  /-- `none`: the current file. -/
  module? : Option Name
  /-- The whole declaration. -/
  range : Range
  /-- The name. -/
  selection : Range
  /-- From the elaborator fallback, not from the term (`Location.isFallback`). -/
  isFallback : Bool := false
  deriving Inhabited

/-- `Lean.Position` is 1-based line, codepoint column. -/
def ofLeanPos (p : Lean.Position) : Pos := ⟨p.line - 1, p.column⟩

/-- A declaration range as a codepoint `Range`. -/
def ofDeclRange (r : DeclarationRange) : Range := ⟨ofLeanPos r.pos, ofLeanPos r.endPos⟩

/-- Declaration `n`: its module (`none` = this file) and declaration ranges. -/
def declTargets (n : Name) (isFallback := false) : MetaM (Array RawTarget) := do
  -- possibly a builtin that is not imported
  unless (← getEnv).contains n do return #[]
  let some ranges ← findDeclarationRanges? n | return #[]
  let module? ← findModuleOf? n
  return #[{ module?, range := ofDeclRange ranges.range,
             selection := ofDeclRange ranges.selectionRange, isFallback }]

/-- A target given by module and range directly (delab locations, error explanations). -/
def locTarget (loc : DeclarationLocation) : RawTarget :=
  { module? := some loc.module, range := ofDeclRange loc.range, selection := ofDeclRange loc.range }

/-- `Lean.Server.locationLinksFromInstanceProjection.extractInstances`. -/
partial def extractInstances : Expr → MetaM (Array Name)
  | .const n _ => do return if ← Meta.isInstance n then #[n] else #[]
  | .app f a => return (← extractInstances a) ++ (← extractInstances f)
  | .mdata _ e => extractInstances e
  | _ => return #[]

/-- The binder of `fvar id` in `tree`, as a range of this file. -/
def binderTarget (text : FileMap) (tree : InfoTree) (id : FVarId) : Array RawTarget := Id.run do
  let some info := tree.findInfo? fun
      | .ofTermInfo { isBinder := true, expr := .fvar id' .., .. } => id' == id
      | _ => false
    | return #[]
  let some r := info.range? | return #[]
  let rng : Range := ⟨Pos.ofUtf8 text r.start, Pos.ofUtf8 text r.stop⟩
  return #[{ module? := none, range := rng, selection := rng }]

/-- The targets of a term: constants, the binders of free variables, and for a typeclass
projection the instances found and then the projection. -/
def termTargets (text : FileMap) (tree : InfoTree) (ti : TermInfo) : MetaM (Array RawTarget) := do
  let mut out := #[]
  for e in ← GoToKind.definition.determineTargetExprs ti do
    match e.consumeMData with
    | .const n _ => out := out ++ (← declTargets n)
    | .fvar id => out := out ++ binderTarget text tree id
    | e =>
      -- typeclass projection: the instances TC found, then the projection
      let .const n _ := e.getAppFn.consumeMData | continue
      let some instArg ← getInstanceProjectionArg? e | continue
      for inst in ← extractInstances instArg do out := out ++ (← declTargets inst)
      out := out ++ (← declTargets n)
  return out

/-- `import M` (header command info) → module `M`, range 0:0. The node is read by its kind and by
the module name's place as `Lean.Parser.Module.import` defines it: the optional `public` and
`meta`, the atom `import`, the optional `all`, then the name (with Lean 4.36's optional trailing
dot after it). So the name is the part two places after the atom `import`, whatever the node's
length. No syntax quotation is used, so the source scan before the build reads this file with the
toolchain's parser alone. -/
def importTarget (ci : CommandInfo) : Array RawTarget :=
  if !(ci matches ⟨`import, _⟩) then #[] else
  let stx := ci.stx
  let atom? := stx.getArgs.findIdx? fun a => a.isAtom && a.getAtomVal.trimAscii.toString == "import"
  match atom? with
  | some i =>
    if stx.isOfKind ``Parser.Module.import && stx[i + 2].isIdent then
      #[{ module? := some stx[i + 2].getId, range := ⟨⟨0, 0⟩, ⟨0, 0⟩⟩,
          selection := ⟨⟨0, 0⟩, ⟨0, 0⟩⟩ }]
    else #[]
  | none => #[]

/-- `Lean.Server.locationLinksDefault`: the elaborator of the hovered syntax. -/
def fallbackTargets (info : Info) : MetaM (Array RawTarget) := do
  let some ei := info.toElabInfo? | return #[]
  let e := ei.elaborator
  if e == `Delab || e == ``Lean.Elab.Term.elabApp || e == ``Lean.Elab.Term.elabIdent then
    return #[]
  declTargets e (isFallback := true)

/-- Dispatch of `Lean.Server.locationLinksOfInfo` for `GoToKind.definition`. -/
def targetsOfInfo (text : FileMap) (tree : InfoTree) (ictx : InfoWithCtx) :
    IO (Array RawTarget) :=
  ictx.ctx.runMetaM ictx.info.lctx do
    let ts ← match ictx.info with
      | .ofTermInfo ti => termTargets text tree ti
      | .ofDelabTermInfo dti =>
        match dti.location? with
        | some loc => pure #[locTarget loc]
        | none => termTargets text tree dti.toTermInfo
      | .ofFieldInfo fi => declTargets fi.projName
      | .ofOptionInfo oi => declTargets oi.declName
      | .ofDocElabInfo dei => declTargets dei.name
      | .ofCommandInfo ci => pure (importTarget ci)
      | .ofErrorNameInfo eni => do
        match ← getErrorExplanation? eni.errorName with
        | some { declLoc? := some loc, .. } => pure #[locTarget loc]
        | _ => pure #[]
      | _ => pure #[]
    if ts.isEmpty then fallbackTargets ictx.info else return ts

/-- The targets at `pos` (`RequestM` part of `definitionAt`). -/
def definitionTargets (pos : Pos) : RequestM (RequestTask (Array RawTarget)) := do
  let doc ← readDoc
  let text := doc.meta.text
  let hoverPos := pos.toUtf8 text
  withWaitFindSnap doc (·.endPos >= hoverPos) (notFoundX := pure #[]) fun snap => do
    -- same filter as `handleDefinition`: an instance projection hides the term below it
    let filter ctx info _ results := do
      let .ofTermInfo ti := info | return results
      ctx.runMetaM info.lctx do
        results.filterM fun (_, r) => do
          let .ofTermInfo childTi := r.info | return true
          return !(← isInstanceProjectionInfoFor .definition ti childTi)
    let some info ← snap.infoTree.hoverableInfoAtM? (m := IO) hoverPos (includeStop := true)
        (filter := filter)
      | return #[]
    targetsOfInfo text snap.infoTree info

/-- Raw targets → `Location`s (with duplicates removed). The targets in this file get `d.path`.
Other targets get the source of the module, through `SrcPath.resolve? st.srcRoots` (`""` when not
found, with the module's `.olean` as the search path finds it: `Location.buildProduct?`).
`definitionAt` and `hoverGoalTerm` share this function. -/
def resolveTargets (st : State) (d : DocState) (ts : Array RawTarget) : IO (Array Location) := do
  let mut out : Array Location := #[]
  for t in ts do
    let path ← match t.module? with
      | none => pure d.path
      | some m =>
        if m == d.dmeta.mod then pure d.path
        else pure ((← Ideil.Engine.SrcPath.resolve? st.srcRoots m).getD "")
    let module? := if path == d.path then none else t.module?
    let buildProduct? ← match module? with
      | some m => if path.toString.isEmpty then
          (try some <$> Lean.findOLean m catch _ => pure none) else pure none
      | none => pure none
    let loc : Location := { path, range := t.range, selection := t.selection, module?,
                            isFallback := t.isFallback, buildProduct? }
    unless out.contains loc do out := out.push loc
  return out

/-- The definition targets at `pos`. The function resolves targets in a different module to its
source with `SrcPath.resolve? st.srcRoots`. When that fails, the `Location` has `path := ""` and
`module? := some M`. -/
def definitionAt (st : State) (pos : Pos) : IO (Array Location) := do
  let some ts ← runRequest st (fun _ => definitionTargets pos) (timeoutMs := st.goalTimeoutMs)
    | return #[]
  let some d ← st.doc.get | return #[]
  resolveTargets st d ts

/-! ### Finished snapshots -/

/-- The elaborated commands of `d`. That is all of them after the version is fully reported, or else
the finished prefix. (After the report, their tasks are finished, so this does not wait for the
elaboration.) -/
def finishedSnaps (st : State) (d : DocState) : RequestM (List Snapshots.Snapshot) := do
  let doc ← readDoc
  let r ← st.report.get
  if r.done && r.gen == d.gen then
    return (← IO.wait doc.cmdSnaps.waitAll.task).1
  else
    return (← doc.cmdSnaps.getFinishedPrefix).1

/-! ### References and rename -/

/-- `rs` sorted in increasing order. -/
def sortRanges (rs : Array Range) : Array Range :=
  rs.qsort (compare · · == .lt)

/-- Definition and usages of every identifier at `pos`, as LSP ranges. -/
def refRanges (text : FileMap) (snaps : List Snapshots.Snapshot) (pos : Pos) :
    RequestM (Array Range × Bool) := do
  let trees := snaps.toArray.map (·.infoTree)
  let (refs, _) ← (findModuleRefs text trees).toLspModuleRefs
  let mut out : Array Range := #[]
  let mut defined := false
  for ident in refs.findAt (pos.toLsp text) (includeStop := true) do
    if let some info := refs.get? ident then
      if let some loc := info.definition? then
        defined := true
        out := out.push (Range.ofLsp text loc.range)
      out := out ++ info.usages.map (Range.ofLsp text ·.range)
  let mut dedup : Array Range := #[]
  for r in sortRanges out do
    unless dedup.contains r do dedup := dedup.push r
  return (dedup, defined)

/-- Definition + usages of the identifier at `pos` in this file, sorted. -/
def referencesAt (st : State) (pos : Pos) : IO (Array Range) := do
  let r ← runRequest st (timeoutMs := st.goalTimeoutMs) fun d => RequestM.asTask do
    refRanges d.dmeta.text (← finishedSnaps st d) pos
  return (r.map (·.1)).getD #[]

/-- True if `s` is a single identifier component (`foo`, `h₁`, `x'`), not a dotted name. -/
def isIdentComponent (s : String) : Bool :=
  match s.toList with
  | c :: cs => isIdFirst c && cs.all isIdRest
  | [] => false

/-- The source text of a one-line range. -/
def rangeText (text : FileMap) (r : Range) : String :=
  String.Pos.Raw.extract text.source (r.start.toUtf8 text) (r.stop.toUtf8 text)

/-- A rename in the file. It replaces the last dotted component of the definition and of each usage.
The edits are sorted in decreasing order (apply them in order). The result is `none` when nothing is
under the cursor or the identifier is not defined in this file. It is also `none` when `newName` is
not a single identifier component. -/
def renameAt (st : State) (pos : Pos) (newName : String) : IO (Option (Array TextEdit)) := do
  unless isIdentComponent newName do return none
  let some (ranges, true) ← runRequest st (timeoutMs := st.goalTimeoutMs) fun d =>
      RequestM.asTask do refRanges d.dmeta.text (← finishedSnaps st d) pos
    | return none
  let some d ← st.doc.get | return none
  let text := d.dmeta.text
  if ranges.isEmpty then return none
  -- the component under the cursor: the last component of the range containing `pos`
  let lastComp (s : String) : String := ((s.splitOn ".").getLastD s)
  let some cur := ranges.find? (fun r => compare r.start pos != .gt && compare pos r.stop != .gt)
    | return none
  let comp := lastComp (rangeText text cur)
  if comp.isEmpty then return none
  let mut edits : Array TextEdit := #[]
  for r in ranges do
    let t := rangeText text r
    unless r.start.line == r.stop.line && lastComp t == comp do continue
    let start : Pos := ⟨r.stop.line, r.stop.col - comp.length⟩
    edits := edits.push { range := ⟨start, r.stop⟩, newText := newName }
  return some (edits.qsort fun a b => compare a.range b.range == .gt)

/-! ### Outline -/

/-- `syms` and their children, appended to `acc` in preorder with their depth. A `namespace` named
`<section>` is a section, and each other kind is a declaration. -/
partial def flattenSymbols (text : FileMap) (depth : Nat) (syms : Array Lsp.DocumentSymbol)
    (acc : Array Symbol) : Array Symbol :=
  syms.foldl (init := acc) fun acc (.mk s) =>
    let kind : SymbolKind := match s.kind with
      | .namespace => if s.name == "<section>" then .section else .namespace
      | _ => .declaration
    let acc := acc.push { name := s.name, kind, range := Range.ofLsp text s.range,
                          selection := Range.ofLsp text s.selectionRange, depth }
    flattenSymbols text (depth + 1) (s.children?.getD #[]) acc

/-- The outline of the elaborated commands, in preorder with depth. The function runs the
`handleDocumentSymbol` of the toolchain on a document whose `cmdSnaps` is the finished list. Thus,
its `waitAll` does not wait for the elaboration. (The worker `toDocumentSymbols` of the toolchain is
not exported.) -/
def symbols (st : State) : IO (Array Symbol) := do
  let r ← runRequest st (timeoutMs := st.goalTimeoutMs) fun d => do
    let snaps ← finishedSnaps st d
    withReader (fun rc => { rc with doc := { rc.doc with cmdSnaps := .ofList snaps } }) do
      FileWorker.handleDocumentSymbol { textDocument := ⟨d.dmeta.uri⟩ }
  let some res := r | return #[]
  let some d ← st.doc.get | return #[]
  return flattenSymbols d.dmeta.text 0 res.syms #[]

end Ideil.Engine.Embedded
