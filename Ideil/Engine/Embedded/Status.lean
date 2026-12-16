/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import Ideil.Engine.Embedded.Requests
import Ideil.Kernel.Verify

/-!
# Embedded engine: message tags, declaration status and the audit

`tagOf` reads the tag that IDEiL uses directly from a `Lean.Message`, because the LSP conversion
maps `hasSorry` to nothing and drops silent messages. `convertMessages` splits a log into visible
diagnostics and tagged silent diagnostics (`goalsAccomplished`).

`declStatus` walks the command chain of the current snapshot (`firstCmdSnap` → `nextCmdSnap?`) and
never blocks. A command counts as finished only when each task of its subtree is finished
(`treeFinished`). The `goalsAccomplished` task is a child that finishes after the main task.

* The declarations come from the command syntax (`declsOfStx`, a port of the declaration case of
  `handleDocumentSymbol` plus `mutual`).
* What Lean elaborated (its information tree, `foundOf`) gives the `example`s and the constants that
  were not kept. It also gives the flag that the command was seen.
* The diagnostics, the new constants and their axioms of a finished command are calculated one time
  for each `(gen, command index)` (`State.statusCache`). `classify` classifies them.

`auditDecls` lists the file's own constants with their types and axioms, after the version is
fully elaborated (the Comparator audit).

## References

* `docs/design/proved-and-marks.md`: the design of the declaration status.
-/

namespace Ideil.Engine.Embedded

open Lean Lean.Elab Lean.Language Lean.Server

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

/-- Converts the messages of one snapshot exactly as the server does for clients without widgets,
into `(visible, silent)`. `silent` keeps only tagged silent messages. -/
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

/-- Each task of the subtree is finished (the function never blocks). -/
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
  | .fileRejected => "fileRejected"

/-- The codepoint range of `stx`. The result is `none` for syntax without a position. -/
def stxRange (text : FileMap) (stx : Syntax) : Option Range := do
  let r ← stx.getRange?
  return ⟨Pos.ofUtf8 text r.start, Pos.ofUtf8 text r.stop⟩

/-- The position of the first token of `stx` that has one. `Syntax.getPos?` reads only the first
token. This function also looks past tokens without a position. A parser can start a command with an
atom that it made (the lists of Verso start with one). The function stops at the first token found.
-/
partial def firstTokenPos? : Syntax → Option String.Pos.Raw
  | .node _ _ args => args.findSome? firstTokenPos?
  | stx => stx.getPos?

/-- The end of the last token of `stx` that has a position (`firstTokenPos?` from the end). -/
partial def lastTokenTailPos? : Syntax → Option String.Pos.Raw
  | .node _ _ args => args.findSomeRev? lastTokenTailPos?
  | stx => stx.getTailPos?

/-- The codepoint range of `stx`, from its first to its last token that has a position
(`firstTokenPos?`). The result is `none` when no token has one. -/
def tokenRange (text : FileMap) (stx : Syntax) : Option Range := do
  return ⟨Pos.ofUtf8 text (← firstTokenPos? stx), Pos.ofUtf8 text (← lastTokenTailPos? stx)⟩

/-- The declarations of one command. This is the declaration case of
`handleDocumentSymbol.toDocumentSymbols` of the toolchain. It has `declId`, an anonymous `instance`
named `instance : C α`, and the `isIdOrAtom?` fallback (for example `example`). It also includes
`mutual` blocks, whose members become separate entries. Names are shown with macro scopes erased.
Syntax without a position takes `at?` as its range and selection (`none` gives no entry). -/
partial def declsOfStx (text : FileMap) (stx : Syntax) (at? : Option Range := none) :
    Array RawDecl :=
  if stx.isOfKind ``Lean.Parser.Command.«mutual» then
    stx[1].getArgs.foldl (fun acc c => acc ++ declsOfStx text c (stxRange text stx <|> at?)) #[]
  else if stx.isOfKind ``Lean.Parser.Command.declaration then
    match stxRange text stx <|> at? with
    | none => #[]
    | some range =>
      let d := stx[1]
      let (name, sel) : String × Syntax :=
        if d.isOfKind ``Lean.Parser.Command.«instance» then
          -- attrKind "instance" optNamedPrio (optional declId) declSig declVal
          if d[3].getNumArgs > 0 then (d[3][0][0].getId.eraseMacroScopes.toString, d[3][0][0])
          else (s!"instance {(d[4].reprint.getD "").trimAscii}", d[4])
        else if d[1].isOfKind ``Lean.Parser.Command.declId then
          (d[1][0].getId.eraseMacroScopes.toString, d[1][0])
        else (d[0].isIdOrAtom?.getD "<unknown>", d[0])
      let selection := (stxRange text sel).getD range
      let id? := if sel.isIdent then some sel.getId else none
      #[{ name, id?, kind := declKindOf d.getKind, range, selection }]
  else #[]

/-! ### Classification -/

/-- `inside`: the visible diagnostics that start in the declaration. `silent`: the tagged silent
diagnostics there. `axioms`: the axioms of its constants. The worst comes first (see `DeclState`).
-/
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

/-- True if the constant `n` is not an implementation detail. Implementation details are internal
names, auxiliary recursors, `noConfusion` and recursors. Internal names are `_proof_`, `match_`,
`eq_`, …, with private names judged by their user name. -/
def isUserConst (env : Environment) (n : Name) : Bool :=
  !(privateToUserName n).isInternalDetail && !isAuxRecursor env n && !isNoConfusion env n &&
    !isRecCore env n

/-- `ns` sorted by their string form, duplicates removed. -/
def sortNames (ns : Array Name) : Array Name :=
  (ns.qsort fun a b => a.toString < b.toString).toList.eraseDups.toArray

/-! ### What Lean elaborated for a command

An `example` adds no constant. `Lean.Elab.Term.elabMutualDef` elaborates each def-like view of kind
`.example` in `withoutModifyingEnv`. `Lean.Elab.Command.mkDefView` gives that kind to exactly the
syntax `Lean.Parser.Command.example`. Such syntax gets to `elabMutualDef` only through the
elaborators of `declaration` and `mutual`.

`Lean.Elab.Command.elabCommand` runs each command elaborator, and each macro step, in
`withInfoTreeContext`, with a `CommandInfo` node that holds the syntax that it was given. The node
is recorded for all origins of the command:

* the file;
* a command combinator (`open … in`) or `#guard_msgs in`;
* a macro or a `macro_rules` expansion;
* `elabCommand` called by `run_cmd`, by an `elab` command or by a tactic (`liftCommandElabM` keeps
  the information trees).

Thus, the module reads the examples of a command from its information tree, not from what was
written. The tree is `CommandElaboratingSnapshot.infoTreeSnap`, which is complete after the tasks of
the command are finished.

`Lean.Elab.addPreDefInfo` names the constant of a declaration in the tree (a binder `TermInfo` of
the constant), after `addDecl`. A constant that is not in the result environment of the command was
elaborated and put back. Examples are `recall`, and a command elaborator that runs
`withoutModifyingEnv`.

The tree cannot show what a command elaborator does when it does one of these:

* it switches information trees off around the elaboration (`withEnableInfoTree false`);
* it empties, replaces or puts back the information state;
* it puts back its whole saved state (`set s`, which takes back the trees with the environment);
* it calls `elabCommandTopLevel` after it (which empties the trees gathered up to then);
* it adds a declaration with `addDecl` and no syntax at all.

A command with no tree, or whose tree does not record the command itself, is not seen
(`CmdData.seen`). (Information trees can be switched off for the commands after a command, with
`internal.cmdlineSnapshots`.) -/

/-- True if `stx` is a declaration command whose declaration is an `example`. -/
def isExampleDecl (stx : Syntax) : Bool :=
  stx.isOfKind ``Lean.Parser.Command.declaration && stx[1].isOfKind ``Lean.Parser.Command.«example»

/-- True if `stx` is a command that Lean elaborates as `example`s (the `isExample` of
`elabMutualDef`). That is an `example` declaration, or a `mutual` block that holds one. -/
def holdsExample (stx : Syntax) : Bool :=
  isExampleDecl stx ||
    (stx.isOfKind ``Lean.Parser.Command.«mutual» && stx[1].getArgs.any isExampleDecl)

/-- True if `stx` is a declaration command or a `mutual` block. -/
def isDeclCmd (stx : Syntax) : Bool :=
  stx.isOfKind ``Lean.Parser.Command.declaration || stx.isOfKind ``Lean.Parser.Command.«mutual»

/-- What a walk of one command's information tree found (`foundOf`). -/
structure Found where
  /-- The commands that hold examples that Lean elaborated, outermost first, and not in a different
  such command. -/
  examples : Array Syntax := #[]
  /-- Constants a declaration (not an example) named as its own that are not in the command's
  environment, with the syntax that named them. -/
  discarded : Array (Name × Syntax) := #[]
  /-- Existing constants named at declaration identifiers by Lean's duplicate check. -/
  conflicts : Array Name := #[]
  deriving Inhabited

/-- The walk of `t` below a command (`foundOf`). `inDecl` is true in a declaration command, and
`inExample` is true in a declaration command that holds examples. `env` is the result environment of
the command. -/
partial def walkInfo (env : Environment) (t : InfoTree) (inDecl inExample : Bool)
    (acc : Found) : Found :=
  match t with
  | .context _ t => walkInfo env t inDecl inExample acc
  | .hole _ => acc
  | .node i cs =>
    let (acc, inDecl, inExample) : Found × Bool × Bool := match i with
      | .ofCommandInfo ci =>
        if holdsExample ci.stx then
          (if inExample then acc else { acc with examples := acc.examples.push ci.stx },
            true, true)
        else if isDeclCmd ci.stx then (acc, true, inExample)
        else (acc, inDecl, inExample)
      | .ofTermInfo ti =>
        match ti.expr.constName? with
        | some n =>
          -- `Lean.Elab.checkNotAlreadyDeclared` attaches the conflicting constant to the
          -- declaration identifier, including on declarations made by a command elaborator.
          if !ti.isBinder && ti.elaborator.isAnonymous && inDecl &&
              ti.stx.isOfKind ``Lean.Parser.Command.declId && env.contains n then
            ({ acc with conflicts := acc.conflicts.push n }, inDecl, inExample)
          else if ti.isBinder && inDecl && !inExample && !env.contains n then
            ({ acc with discarded := acc.discarded.push (n, ti.stx) }, inDecl, inExample)
          else (acc, inDecl, inExample)
        | none => (acc, inDecl, inExample)
      | _ => (acc, inDecl, inExample)
    cs.foldl (fun acc c => walkInfo env c inDecl inExample acc) acc

/-- The node of `t` below its context wrappers. -/
partial def infoRoot : InfoTree → InfoTree
  | .context _ t => infoRoot t
  | t => t

/-- What the information tree `tree?` of the command `cmd` says that Lean elaborated other than the
command itself (`Found`). Also a flag that is true if the tree records `cmd`.

* The tree records `cmd` when its root is the `CommandInfo` of syntax of the kind of `cmd`. Also,
  the first token with a position must be that of `cmd` (`firstTokenPos?`). A command whose tokens
  have no position is never recorded.
* The command's own declarations (`declsOfStx`) are not in `Found.examples`.
* A tree that does not record `cmd` is walked whole.
* A hole of the tree (information that Lean never filled in, such as that of a `decreasing_by`
  proof) holds nothing to read. -/
def foundOf (env : Environment) (cmd : Syntax) (tree? : Option InfoTree) : Found × Bool :=
  match tree? with
  | none => ({}, false)
  | some tree =>
    match infoRoot tree with
    | .node (.ofCommandInfo ci) cs =>
      let at? := firstTokenPos? cmd
      if ci.stx.getKind == cmd.getKind && firstTokenPos? ci.stx == at? && at?.isSome then
        (cs.foldl (fun acc c => walkInfo env c (isDeclCmd ci.stx) (holdsExample ci.stx) acc) {},
          true)
      else (walkInfo env tree false false {}, false)
    | _ => (walkInfo env tree false false {}, false)

/-- The data of one finished command `cmd`. It holds the diagnostics of its subtree. It also holds
the user constants that it added (`env` against `prev`), with the selection start and the axioms. It
also holds what its information tree says that Lean elaborated (`foundOf`). -/
def computeCmd (text : FileMap) (prev env : Environment) (cmd : Syntax)
    (elabSnap : Language.Lean.CommandElaboratingSnapshot) : IO CmdData := do
  let (visible, silent) ← treeDiags text (toSnapshotTree elabSnap)
  let tree? := elabSnap.infoTreeSnap.get.infoTree?
  -- a snapshot that dropped the command's syntax (`internal.cmdlineSnapshots`): the range of the
  -- syntax its tree records
  let rootStx? : Option Syntax := tree?.bind fun t => match infoRoot t with
    | .node (.ofCommandInfo ci) _ => some ci.stx
    | _ => none
  let at? := tokenRange text cmd <|> rootStx?.bind (tokenRange text)
  let (found, seen) := foundOf env cmd tree?
  -- the end of the input elaborates nothing (`elabEoi`)
  let seen := cmd.isOfKind ``Lean.Parser.Command.eoi ||
    (seen && elabSnap.resultSnap.get.cmdState.infoState.enabled)
  let found' := found.examples.flatMap (declsOfStx text · at?)
  let posOf (stx : Syntax) : Option Pos := do
    let p ← stx.getPos?
    return Pos.ofUtf8 text p
  let discarded := found.discarded.map fun (n, stx) => (n, posOf stx)
  let added := newConstNames prev env
  let names := sortNames (added.filter (isUserConst env))
  let ctx : Core.Context := { fileName := "<ideil-status>", fileMap := text }
  let selOf (n : Name) : CoreM (Option Pos) := do
    return (← findDeclarationRanges? n).map fun r =>
      (⟨r.selectionRange.pos.line - 1, r.selectionRange.pos.column⟩ : Pos)
  let act : CoreM (Array (Name × Option Pos × Array Name)) := names.mapM fun n => do
    return (n, ← selOf n, sortNames (← collectAxioms n))
  let consts ← try (·.1) <$> act.toIO ctx { env } catch _ => pure #[]
  -- every constant the command added, internal ones too (a `partial` body is one)
  let left := Ideil.Kernel.Verify.unjudgedOf env added names
  let actU : CoreM (Array (Name × Option Pos × Kernel.Verify.UnjudgedKind)) :=
    left.mapM fun (n, k) => return (n, ← selOf n, k)
  -- (a constant whose range cannot be read is still left out: it is kept without a position)
  let unjudged ← try (·.1) <$> actU.toIO ctx { env }
    catch _ => pure (left.map fun (n, k) => (n, none, k))
  return { visible, silent, consts, unjudged, at?, found := found', discarded,
           conflicts := found.conflicts, seen }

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

/-- The declaration of `raws` (the declarations of one command) that a constant `n` belongs to,
where the selection range of `n` starts at `sel?`. The rules, in order:

* selection containment;
* range containment (`where` helpers, generated instances);
* the only declaration of the command that can own a constant.

The selection of more than one declaration can contain `sel?`, because the declarations that one
macro call made share its range. Then the result is the first one whose name `n` ends in. An
`example` owns no constant. -/
def ownerIn (raws : Array RawDecl) (sel? : Option Pos) (n? : Option Name := none) :
    Option Nat :=
  let owns (i : Nat) : Bool := (raws[i]?.map (·.kind != .example)).getD false
  let idxs := (List.range raws.size).filter owns
  let named (i : Nat) : Bool := match n?, raws[i]? with
    | some n, some r =>
      let u := (privateToUserName n).eraseMacroScopes.toString
      u == r.name || u.endsWith ("." ++ r.name)
    | _, _ => false
  let found := match sel? with
    | some p =>
      let bySel := idxs.filter fun i => (raws[i]?.map (·.selection.containsPos p)).getD false
      (bySel.find? named <|> bySel.head?) <|>
        idxs.find? fun i => (raws[i]?.map (·.range.containsPos p)).getD false
    | none => idxs.find? named
  found <|> (if idxs.length == 1 then idxs.head? else none)

/-- The kind that names an item with the excluded parts `ks`. In order: a command that was not seen,
a declaration whose constant was not kept, `unsafe`, `partial`, and an `example`. -/
def worstUnjudged (ks : Array Kernel.Verify.UnjudgedKind) : Kernel.Verify.UnjudgedKind :=
  if ks.contains .unseenCmd then .unseenCmd
  else if ks.contains .discardedDecl then .discardedDecl
  else if ks.contains .unsafeDecl then .unsafeDecl
  else if ks.contains .partialImpl then .partialImpl else .exampleCmd

/-- The statuses of the declarations of one command. The inputs are `raws` (the command's own
declarations, `declsOfStx`) and the examples that Lean elaborated for it (`CmdData.found`).

The `unjudged` of a declaration lists why the re-check does not judge all of it. The reasons are the
excluded constants of the command that it owns (`ownerIn`), and the constants that it named that
were not kept. For an `example`, the reason is `exampleCmd`.

What no declaration owns gets its own entry at the command (kind `other`). This is an excluded
constant or a constant that was not kept (named with macro scopes erased). When the command was not
seen (`CmdData.seen`), the command itself also gets an entry. -/
def statusesOf (raws : Array RawDecl) (data? : Option CmdData) : Array DeclStatus :=
  match data? with
  | none => raws.map fun r =>
    { name := r.name, kind := r.kind, range := r.range, selection := r.selection,
      status := .pending }
  | some data => Id.run do
    let raws := raws ++ data.found
    let mut consts : Array (Array (Name × Array Name)) := raws.map fun _ => #[]
    for (n, sel?, ax) in data.consts do
      match ownerIn raws sel? n with
      | some i => consts := consts.modify i (·.push (n, ax))
      | none => pure ()
    let mut left : Array (Array Kernel.Verify.UnjudgedKind) := raws.map fun r =>
      if r.kind == .example then #[.exampleCmd] else #[]
    let mut extra : Array (String × Option Pos × Kernel.Verify.UnjudgedKind) := #[]
    let parts := data.unjudged ++ data.discarded.map fun (n, p?) => (n, p?, .discardedDecl)
    for (n, sel?, k) in parts do
      match ownerIn raws sel? n with
      | some i => left := left.modify i fun ks => if ks.contains k then ks else ks.push k
      | none =>
        -- an internal name (a `recall`'s `_recall_…`) is not shown
        let u := (privateToUserName n).eraseMacroScopes
        extra := extra.push (if u.isInternal then "" else u.toString (escape := false), sel?, k)
    if !data.seen then extra := extra.push ("command", none, .unseenCmd)
    let mut out := #[]
    let statusIn (range : Range) : DeclState :=
      classify true (data.visible.filter (range.containsPos ·.range.start))
        (data.silent.filter (range.containsPos ·.range.start)) #[]
    for r in raws, cs in consts, unjudged in left do
      let inside := data.visible.filter (r.range.containsPos ·.range.start)
      let silent := data.silent.filter (r.range.containsPos ·.range.start)
      let axioms := sortNames (cs.flatMap (·.2))
      let status := classify true inside silent axioms
      let (constants, axioms) := if status == .error then (#[], #[]) else (cs.map (·.1), axioms)
      out := out.push { name := r.name, kind := r.kind, range := r.range, selection := r.selection,
                        status, constants, axioms, unjudged }
    let start : Pos := (data.at?.map (·.start)).getD ⟨0, 0⟩
    for (name, p?, k) in extra do
      let p := p?.getD start
      let range := data.at?.getD ⟨p, p⟩
      out := out.push { name, kind := .other, range, selection := ⟨p, p⟩,
                        status := statusIn range, unjudged := #[k] }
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
      let data ← cmdData st d.gen idx (computeCmd text prevEnv env cur.stx cur.elabSnap)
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

/-- `Engine.declStatus`: after the processor hand-off (up to the goal timeout), the statuses of the
latest version as far as it is elaborated. The function never waits for the elaboration. -/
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

/-- The user name before visibility is applied, as in `Lean.Elab.mkDeclName`. A leading
`_root_` cancels the namespace. Open declarations and aliases do not affect a new name.
This is only an exclusion key when Lean kept no constant. -/
def intendedName (ns id : Name) : Name :=
  let view := extractMacroScopes id
  if (`_root_).isPrefixOf view.name then
    { view with name := view.name.replacePrefix `_root_ .anonymous }.review
  else ns ++ id

/-- What the re-check of the fully elaborated version of `d` judges, as three parts
(`Verdict.judgedDecls`, `Verdict.unjudged`). These are the declarations whose constants all go into
the export, and the items that the re-check does not include. Both are in the order of the file.
The third part excludes names claimed by unsuccessful declarations from a separate export.
It does not supply any constant for export.

An item is an entry of `statusesOf` with an excluded part (the most severe kind gives the name,
`worstUnjudged`). The items are these:

* a declaration with an excluded constant (`unsafe`, the body of a `partial`), or with a named
  constant that was not kept;
* an `example`, written or elaborated;
* an excluded constant, or a constant that was not kept, that no declaration owns;
* a command that was not seen.

The result is `none` when a command is not finished. -/
def scopeOf (st : State) (d : DocState) :
    IO (Option (Nat × Array Kernel.Verify.Unjudged × NameSet)) := do
  let text := d.dmeta.text
  let some parsed := d.snap.result? | return none
  unless ← IO.hasFinished parsed.processedSnap.task do return none
  let some hps := parsed.processedSnap.get.result? | return none
  unless ← IO.hasFinished hps.firstCmdSnap.task do return none
  let mut cur := hps.firstCmdSnap.get
  let mut prevEnv := hps.cmdState.env
  let mut idx := 0
  let mut ns := hps.cmdState.scopes.head!.currNamespace
  let mut conflicts : NameSet := {}
  let mut judged := 0
  let mut items : Array Kernel.Verify.Unjudged := #[]
  repeat
    unless ← treeFinished (toSnapshotTree cur.elabSnap) do return none
    let raws := declsOfStx text cur.stx
    let env := cur.elabSnap.resultSnap.get.cmdState.env
    let data ← cmdData st d.gen idx (computeCmd text prevEnv env cur.stx cur.elabSnap)
    let xs := statusesOf raws (some data)
    for n in data.conflicts do conflicts := conflicts.insert (privateToUserName n)
    -- The source declarations precede any extra items in the unsorted table.
    for r in raws, x in xs do
      if x.status == .error || x.constants.isEmpty then
        if let some id := r.id? then conflicts := conflicts.insert (intendedName ns id)
    ns := cur.elabSnap.resultSnap.get.cmdState.scopes.head!.currNamespace
    -- one command's entries, few: in the order of their lines
    let xs := xs.insertionSort (·.selection.start.line < ·.selection.start.line)
    for x in xs do
      if !x.unjudged.isEmpty then
        items := items.push { kind := worstUnjudged x.unjudged, name := x.name,
                              line := x.selection.start.line }
      else if !x.constants.isEmpty then judged := judged + 1
    prevEnv := env
    match cur.nextCmdSnap? with
    | none => break
    | some n =>
      unless ← IO.hasFinished n.task do return none
      cur := n.get
      idx := idx + 1
  return some (judged, items, conflicts)

/-! ### Audit -/

/-- The audit kind of a constant, from its `ConstantInfo`. Instances come from `isInstanceCore`,
`abbrev` from the reducibility, and structures from `isStructure`. -/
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

/-- The final environment of the run `d` whose snapshot tasks are all finished, or else `none` (no
header). -/
def finalEnvOfDoc (d : DocState) : IO (Option Environment) := do
  let some parsed := d.snap.result? | return none
  let some hps := parsed.processedSnap.get.result? | return none
  let mut cur := hps.firstCmdSnap.get
  repeat
    match cur.nextCmdSnap? with
    | some n => cur := n.get
    | none => break
  return some cur.elabSnap.resultSnap.get.cmdState.env

/-- The final environment of `d` after its generation is fully reported, or else `none`. -/
def finalEnvOf (st : State) (d : DocState) : IO (Option Environment) := do
  let r ← st.report.get
  unless r.done && r.gen == d.gen do return none
  finalEnvOfDoc d

/-- The file's own constants (not internal, with a declaration range) of environment `env`, the
final environment of a run of `text`, sorted by line and then by name (`auditDecls`). -/
def auditOfEnv (st : State) (env : Environment) (text : FileMap) :
    IO (Option (Array AuditDecl)) := do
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

/-- `auditOfEnv` of the finished run `d` (every snapshot task finished). -/
def auditOf (st : State) (d : DocState) : IO (Option (Array AuditDecl)) := do
  let some env ← finalEnvOfDoc d | return none
  auditOfEnv st env d.dmeta.text

/-- The file's own constants (not internal, with a declaration range) of the fully elaborated
current version, sorted by line and then by name, with the error count. Types print at width 120
with the default `Core.Context` (root namespace, no `open`s, so names are fully qualified). The
function waits up to the goal timeout for the elaboration. On timeout it gives `none`. -/
def auditDecls (st : State) : IO (Option (Array AuditDecl × Nat)) := do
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
  let r ← st.report.get
  unless r.done && r.gen == d.gen do return none
  let errors := (r.diags.filter (·.severity == .error)).size
  return (← auditOfEnv st env d.dmeta.text).map (·, errors)

end Ideil.Engine.Embedded
