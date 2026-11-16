/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import Ideil.Engine.Embedded.Requests

/-!
# Embedded engine: message tags, declaration status and the audit

`tagOf` reads the tag IDEiL cares about straight from a `Lean.Message` (the LSP
conversion maps `hasSorry` to nothing and drops silent messages), and
`convertMessages` splits a log into visible diagnostics and tagged silent ones
(`goalsAccomplished`).

`declStatus` walks the command chain of the current snapshot (`firstCmdSnap` →
`nextCmdSnap?`) without ever blocking: a command counts as finished only when every task
of its subtree has (`treeFinished`; the `goalsAccomplished` task is a child that finishes
after the main one). Declarations come from the command syntax (`declsOfStx`, a port of
the declaration case of `handleDocumentSymbol` plus `mutual`); a finished command's
diagnostics, new constants and their axioms are computed once per `(gen, command index)`
(`State.statusCache`) and classified by `classify`.

`auditDecls` lists the file's own constants with their types and axioms once the version is
fully elaborated (the Comparator audit).

## References

* `docs/decisions/WP3-E1a-decl-status.md`: the design of the declaration status.
-/

namespace Ideil.Engine.Embedded

open Lean Lean.Language Lean.Server

/-! ### Tags -/

/-- goalsAccomplished > hasSorry > `Tactic.unsolvedGoals` > unused variable > deprecated. -/
def tagOf (m : Message) : Option DiagTag :=
  let has (t : Name) := m.data.hasTag (· == t)
  if has `goalsAccomplished then some .goalsAccomplished
  else if has `hasSorry then some .hasSorry
  else if has `Tactic.unsolvedGoals then some .unsolvedGoals
  else if m.data.isUnusedVariableWarning then some .unusedVariable
  else if m.data.isDeprecationWarning then some .deprecated
  else none

/-- Converts one snapshot's messages exactly like the server does for clients
without widgets: `(visible, silent)`; `silent` keeps only tagged silent messages. -/
def convertMessages (text : FileMap) (log : MessageLog) :
    BaseIO (Array Diagnostic × Array Diagnostic) := do
  let mut visible := #[]
  let mut silent := #[]
  for m in log.toArray do
    let tag? := tagOf m
    if m.isSilent then
      if tag?.isNone then continue
      let d ← Widget.msgToInteractiveDiagnostic text m false
      if let some d := Diagnostic.ofLsp? text d.toDiagnostic tag? (keepSilent := true) then
        silent := silent.push d
    else
      let d ← Widget.msgToInteractiveDiagnostic text m false
      if let some d := Diagnostic.ofLsp? text d.toDiagnostic tag? then
        visible := visible.push d
  return (visible, silent)

/-! ### Snapshot helpers -/

/-- Every task of the subtree has finished (never blocks). -/
partial def treeFinished (t : SnapshotTree) : BaseIO Bool := do
  for c in t.children do
    unless ← IO.hasFinished c.task do return false
    unless ← treeFinished c.task.get do return false
  return true

/-- All messages of a finished subtree, `(visible, silent)`. -/
partial def treeDiags (text : FileMap) (t : SnapshotTree) :
    BaseIO (Array Diagnostic × Array Diagnostic) := do
  let (v, s) ← convertMessages text t.element.diagnostics.msgLog
  let mut v := v
  let mut s := s
  for c in t.children do
    let (v', s') ← treeDiags text c.task.get
    v := v ++ v'
    s := s ++ s'
  return (v, s)

/-! ### Declarations of a command -/

/-- A declaration as written, before status. -/
structure RawDecl where
  /-- The name as written (`DeclStatus.name`). -/
  name : String
  /-- What kind of command it is. -/
  kind : DeclKind
  /-- The whole declaration command. -/
  range : Range
  /-- The name's syntax (or the instance's type, or the keyword of an `example`). -/
  selection : Range
  deriving BEq, Repr, Inhabited

/-- The declaration kind of a `Lean.Parser.Command` node kind (`classInductive` and
`coinductive` count as `inductive`). -/
def declKindOf (k : SyntaxNodeKind) : DeclKind :=
  if k == `Lean.Parser.Command.«theorem» then .theorem
  else if k == `Lean.Parser.Command.definition then .definition
  else if k == `Lean.Parser.Command.«abbrev» then .abbrev
  else if k == `Lean.Parser.Command.«example» then .example
  else if k == `Lean.Parser.Command.«instance» then .instance
  else if k == `Lean.Parser.Command.«inductive» || k == `Lean.Parser.Command.classInductive ||
    k == `Lean.Parser.Command.«coinductive» then .inductive
  else if k == `Lean.Parser.Command.«structure» then .structure
  else if k == `Lean.Parser.Command.«axiom» then .axiom
  else if k == `Lean.Parser.Command.«opaque» then .opaque
  else .other

/-- The kind's name (the constructor's), as `ideil-engine --decl-status` prints it. -/
def DeclKind.name : DeclKind → String
  | .theorem => "theorem" | .definition => "definition" | .abbrev => "abbrev"
  | .example => "example" | .instance => "instance" | .inductive => "inductive"
  | .structure => "structure" | .axiom => "axiom" | .opaque => "opaque" | .other => "other"

/-- The state's name (the constructor's). -/
def DeclState.name : DeclState → String
  | .pending => "pending" | .error => "error" | .sorry => "sorry" | .warning => "warning"
  | .accomplished => "accomplished" | .ok => "ok"

/-- The kernel state's name (the constructor's). -/
def KernelState.name : KernelState → String
  | .notRun => "notRun" | .pending => "pending" | .verified => "verified" | .failed => "failed"
  | .fileRejected => "fileRejected" | .replayed => "replayed"

/-- The codepoint range of `stx`; `none` for syntax without position. -/
def stxRange (text : FileMap) (stx : Syntax) : Option Range := do
  let r ← stx.getRange?
  return ⟨Pos.ofUtf8 text r.start, Pos.ofUtf8 text r.stop⟩

/-- The declarations of one command: the declaration case of the toolchain's
`handleDocumentSymbol.toDocumentSymbols` (`declId`, anonymous `instance` named
`instance : C α`, `isIdOrAtom?` fallback, e.g. `example`), plus `mutual` blocks, whose
members become separate entries. -/
partial def declsOfStx (text : FileMap) (stx : Syntax) : Array RawDecl :=
  if stx.isOfKind ``Lean.Parser.Command.«mutual» then
    stx[1].getArgs.foldl (fun acc c => acc ++ declsOfStx text c) #[]
  else if stx.isOfKind ``Lean.Parser.Command.declaration then
    match stxRange text stx with
    | none => #[]
    | some range =>
      let d := stx[1]
      let (name, sel) : String × Syntax :=
        if d.isOfKind ``Lean.Parser.Command.«instance» then
          -- attrKind "instance" optNamedPrio (optional declId) declSig declVal
          if d[3].getNumArgs > 0 then (d[3][0][0].getId.toString, d[3][0][0])
          else (s!"instance {(d[4].reprint.getD "").trimAscii}", d[4])
        else if d[1].isOfKind ``Lean.Parser.Command.declId then (d[1][0].getId.toString, d[1][0])
        else (d[0].isIdOrAtom?.getD "<unknown>", d[0])
      match stxRange text sel with
      | some selection => #[{ name, kind := declKindOf d.getKind, range, selection }]
      | none => #[]
  else #[]

/-! ### Classification -/

/-- `inside`: visible diagnostics starting within the declaration; `silent`: tagged silent
ones there; `axioms`: of its constants. Worst first, see `DeclState`. -/
def classify (finished : Bool) (inside : Array Diagnostic) (silent : Array Diagnostic)
    (axioms : Array Name) : DeclState :=
  if !finished then .pending
  else if inside.any (·.severity == .error) then .error
  else if inside.any (·.tag? == some .hasSorry) || axioms.contains ``sorryAx then .sorry
  else if inside.any (·.severity == .warning) then .warning
  else if silent.any (·.tag? == some .goalsAccomplished) then .accomplished
  else .ok

/-! ### Constants of a command -/

/-- Constants in `env` that are not in `prev` (the previous command's environment). -/
def newConstNames (prev env : Environment) : Array Name :=
  let prevK := prev.toKernelEnv
  env.toKernelEnv.constants.foldStage2 (fun acc n _ =>
    if prevK.constants.contains n then acc else acc.push n) #[]

/-- Not an implementation detail: internal names (`_proof_`, `match_`, `eq_`, …; private
names judged by their user name), auxiliary recursors, `noConfusion`, recursors. -/
def isUserConst (env : Environment) (n : Name) : Bool :=
  !(privateToUserName n).isInternalDetail && !isAuxRecursor env n && !isNoConfusion env n &&
    !isRecCore env n

/-- `ns` sorted by their string form, duplicates removed. -/
def sortNames (ns : Array Name) : Array Name :=
  (ns.qsort fun a b => a.toString < b.toString).toList.eraseDups.toArray

/-- The data of one finished command: its subtree's diagnostics and the user constants it added
(`env` against `prev`), with selection start and axioms. -/
def computeCmd (text : FileMap) (prev env : Environment)
    (elabSnap : Language.Lean.CommandElaboratingSnapshot) : IO CmdData := do
  let (visible, silent) ← treeDiags text (toSnapshotTree elabSnap)
  let names := sortNames ((newConstNames prev env).filter (isUserConst env))
  let ctx : Core.Context := { fileName := "<ideil-status>", fileMap := text }
  let act : CoreM (Array (Name × Option Pos × Array Name)) := names.mapM fun n => do
    let sel? := (← findDeclarationRanges? n).map fun r =>
      (⟨r.selectionRange.pos.line - 1, r.selectionRange.pos.column⟩ : Pos)
    return (n, sel?, sortNames (← collectAxioms n))
  let consts ← try (·.1) <$> act.toIO ctx { env } catch _ => pure #[]
  return { visible, silent, consts }

/-- Cached per `(gen, command index)`. -/
def cmdData (st : State) (gen idx : Nat) (compute : IO CmdData) : IO CmdData := do
  let c ← st.statusCache.get
  if c.gen == gen then
    if let some d := c.cmds[idx]? then return d
  let d ← compute
  st.statusCache.modify fun c =>
    if c.gen == gen then { c with cmds := c.cmds.insert idx d }
    else if c.gen < gen then { gen, cmds := ({} : Std.HashMap Nat CmdData).insert idx d }
    else c
  return d

/-- Statuses of the declarations of one command. -/
def statusesOf (raws : Array RawDecl) (data? : Option CmdData) : Array DeclStatus :=
  match data? with
  | none => raws.map fun r =>
    { name := r.name, kind := r.kind, range := r.range, selection := r.selection,
      status := .pending }
  | some data => Id.run do
    -- attach each constant: selection containment, else range containment (`where`
    -- helpers, generated instances), else the only declaration of the command
    let owner (sel? : Option Pos) : Option Nat :=
      match sel? with
      | some p =>
        raws.findIdx? (·.selection.containsPos p) <|> raws.findIdx? (·.range.containsPos p)
      | none => none
    let mut consts : Array (Array (Name × Array Name)) := raws.map fun _ => #[]
    for (n, sel?, ax) in data.consts do
      match owner sel? <|> (if raws.size == 1 then some 0 else none) with
      | some i => consts := consts.modify i (·.push (n, ax))
      | none => pure ()
    let mut out := #[]
    for r in raws, cs in consts do
      let inside := data.visible.filter (r.range.containsPos ·.range.start)
      let silent := data.silent.filter (r.range.containsPos ·.range.start)
      let axioms := sortNames (cs.flatMap (·.2))
      let status := classify true inside silent axioms
      let (constants, axioms) := if status == .error then (#[], #[]) else (cs.map (·.1), axioms)
      out := out.push { name := r.name, kind := r.kind, range := r.range, selection := r.selection,
                        status, constants, axioms }
    return out

/-- The declarations of `d` with status, `coveredThroughLine` (0-based line of the first
unfinished command) and `complete`. Never blocks on elaboration. -/
def declsOfDoc (st : State) (d : DocState) : IO (Array DeclStatus × Nat × Bool) := do
  let text := d.dmeta.text
  let endLine := (text.toPosition text.source.rawEndPos).line - 1
  let lineOf (stx : Syntax) : Nat :=
    match stx.getPos? with
    | some p => (text.toPosition p).line - 1
    | none => endLine
  let some parsed := d.snap.result? | return (#[], 0, false)
  unless ← IO.hasFinished parsed.processedSnap.task do return (#[], 0, false)
  let some hps := parsed.processedSnap.get.result? | return (#[], 0, false)
  unless ← IO.hasFinished hps.firstCmdSnap.task do return (#[], 0, false)
  let mut cur := hps.firstCmdSnap.get
  let mut prevEnv := hps.cmdState.env
  let mut idx := 0
  let mut out : Array DeclStatus := #[]
  let mut covered? : Option Nat := none
  let mut complete := false
  repeat
    let raws := declsOfStx text cur.stx
    let finished ← treeFinished (toSnapshotTree cur.elabSnap)
    if finished then
      let env := cur.elabSnap.resultSnap.get.cmdState.env
      let data ← cmdData st d.gen idx (computeCmd text prevEnv env cur.elabSnap)
      out := out ++ statusesOf raws (some data)
      prevEnv := env
    else
      if covered?.isNone then covered? := some (lineOf cur.stx)
      out := out ++ statusesOf raws none
      if ← IO.hasFinished cur.elabSnap.resultSnap.task then
        prevEnv := cur.elabSnap.resultSnap.get.cmdState.env
    match cur.nextCmdSnap? with
    | none =>
      complete := covered?.isNone
      break
    | some n =>
      unless ← IO.hasFinished n.task do
        if covered?.isNone then
          covered? := some (match cur.stx.getTailPos? with
            | some p => (text.toPosition p).line - 1
            | none => lineOf cur.stx)
        break
      cur := n.get
      idx := idx + 1
  let decls := out.qsort fun a b => compare a.range.start b.range.start == .lt
  return (decls, covered?.getD endLine, complete)

/-- `Engine.declStatus`: after the processor hand-off (up to the goal timeout), the statuses of
the latest version as far as it is elaborated; never waits for elaboration. -/
def declStatus (st : State) : IO (Option DeclStatuses) := do
  -- make sure the latest `update` has reached the processor
  let _ ← waitTimeout (← st.lastRun.get) st.goalTimeoutMs
  let some d ← st.doc.get | return none
  try
    let (decls, coveredThroughLine, complete) ← declsOfDoc st d
    return some { decls, version := d.dmeta.version, coveredThroughLine, complete }
  catch e =>
    st.lastError.set (some s!"declStatus: {e}")
    return none

/-! ### Audit -/

/-- Audit kind of a constant: from its `ConstantInfo`; instances via `isInstanceCore`,
`abbrev` via reducibility, structures via `isStructure`. -/
def auditKindOf (env : Environment) (n : Name) (ci : ConstantInfo) : DeclKind :=
  if Meta.isInstanceCore env n then .instance else
  match ci with
  | .thmInfo _ => .theorem
  | .defnInfo d =>
    if d.hints.isAbbrev then .abbrev else .definition
  | .axiomInfo _ => .axiom
  | .opaqueInfo _ => .opaque
  | .inductInfo _ => if isStructure env n then .structure else .inductive
  | _ => .other

/-- The final environment of `d` once its generation is fully reported, else `none`. -/
def finalEnvOf (st : State) (d : DocState) : IO (Option Environment) := do
  let r ← st.report.get
  unless r.done && r.gen == d.gen do return none
  let some parsed := d.snap.result? | return none
  let some hps := parsed.processedSnap.get.result? | return none
  let mut cur := hps.firstCmdSnap.get
  repeat
    match cur.nextCmdSnap? with
    | some n => cur := n.get
    | none => break
  return some cur.elabSnap.resultSnap.get.cmdState.env

/-- The file's own constants (non-internal, with a declaration range) of the fully elaborated
current version, sorted by line then name. Types print at width 120 with the default
`Core.Context` (root namespace, no `open`s: names fully qualified). Waits up to the goal
timeout for elaboration to finish; `none` when it does not. -/
def auditDecls (st : State) : IO (Option (Array AuditDecl)) := do
  let _ ← waitTimeout (← st.lastRun.get) st.goalTimeoutMs
  let deadline := (← IO.monoMsNow) + st.goalTimeoutMs
  let mut env? : Option Environment := none
  let mut d? : Option DocState := none
  repeat
    let some d ← st.doc.get | return none
    d? := some d
    env? ← finalEnvOf st d
    if env?.isSome || (← IO.monoMsNow) ≥ deadline then break
    IO.sleep 20
  let (some env, some d) := (env?, d?) | return none
  let text := d.dmeta.text
  let names := sortNames ((env.constants.foldStage2 (fun acc n _ => acc.push n) #[]).filter
    (isUserConst env))
  let ctx : Core.Context := { fileName := "<ideil-audit>", fileMap := text }
  let act : MetaM (Array AuditDecl) := do
    let mut out := #[]
    for n in names do
      let some ci := env.find? n | continue
      let some rs ← findDeclarationRanges? n | continue
      let typeText := (← PrettyPrinter.ppExpr ci.type).pretty 120
      let axioms := sortNames (← collectAxioms n)
      out := out.push { name := n, kind := auditKindOf env n ci, line := rs.range.pos.line - 1,
                        typeText, hasSorry := axioms.contains ``sorryAx, axioms }
    return out
  try
    let (ds, _, _) ← act.toIO ctx { env }
    return some (ds.qsort fun a b =>
      a.line < b.line || (a.line == b.line && a.name.toString < b.name.toString))
  catch e =>
    st.lastError.set (some s!"auditDecls: {e}")
    return none

end Ideil.Engine.Embedded
