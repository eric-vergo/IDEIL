/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.TabCheckStates
import LeanTests.Support.Said
import Ideil.UI.EngineBridge
import Ideil.Engine.Pool

/-!
# A positive mark only for a current verdict of that same document

A tab says "checked" (`TabCheck.passed`: the success colour, the `check-all` codicon, the hover
"Checked: no errors or warnings; this saved version was re-checked and accepted by …") only when
the engine reported, of that document and of the text as it is now (the report names the
generation it is about), a finished check with no errors or warnings, the buffer saved, and an
independent acceptance of that same text (the re-check's, or a passed lean4lean replay), and no
re-check that rejected, declined or failed; Lean's own kernel inline alone is the weaker
`TabCheck.elaborated`. This module checks that rule:

1. The reproduction: a file the verified re-check rejected, then another tab shown,
   through the reducer (`State.reported`) as the engine bridge sends the items; the left
   tab keeps its own rejection, in its mark and its hover.
2. A tab whose text changed after its report (Replace in Files, a reload from disk, an edit) shows
   that it is out of date (`checking` on the active tab, `outdated` on another), never `passed`;
   a replay's pass of an earlier text counts as pending; a re-check's rejection of an earlier text
   says so.
3. A property over generated engine states: random sequences of engine reports for random
   documents, edits of random documents and tab switches; after every step, every tab that shows
   `passed` has, in an independent model of what was reported, a report of that same document at
   its current text generation saying `ready`, an independent acceptance of that generation (the
   re-check's `accepted`, or a replay pass) and no negative re-check, and its diagnostics are
   clean; every tab that shows `elaborated` has the same without an acceptance, on Lean's inline
   kernel.
4. The bridge keeps a replay's or re-check's verdict label for a return only with the result it
   names (`EngineBridge.restoreKernel`).
5. The gutter's declaration marks: no tick and no ring for a document of which no engine item
   was reported, whatever its statuses say; a declaration below an edit loses its mark until the
   next statuses (`EditorDoc.declFresh`); one above keeps it.
-/

namespace LeanTests.VerdictCurrency

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)
open LeanTests.TabCheckStates (base withDoc declsOf)

/-- An engine report for `path` with the given items, about the text generation `gen?` (the
reducer records a `ready`, a replay's verdict and a re-check's verdict only with one). -/
def report (path : System.FilePath) (gen? : Option Nat := none) (e? : Option EngineRun := none)
    (k? : Option KernelRun := none) (c? : Option CheckRun := none)
    (ds? : Option (Array Diag) := none) : EngineUpdate :=
  { path := some path, gen := gen?, engineRun := e?, kernelRun := k?, checkRun := c?,
    diagnostics := ds?, run := some 0 }

/-- Whether `c` is the state of an independent acceptance. -/
def isPassed : Option TabCheck → Bool
  | some (.passed _) => true
  | _ => false

/-- Whether `c` is the weaker positive state (Lean's own kernel only). -/
def isElaborated : Option TabCheck → Bool
  | some (.elaborated _) => true
  | _ => false

/-- `s` with tab `i` active (as a tab switch leaves it). -/
def showTab (s : State) (i : Nat) : State := { s with active := i }

/-- 1. The reproduction, through the reducer. -/
def qaCase (check : Check) : IO Unit := do
  let a := base.docs[0]!.doc.path
  let b := base.docs[1]!.doc.path
  -- `a.lean` active: checked, Lean's kernel inline, then the re-check rejects it
  let ga := base.docs[0]!.editGen
  let gb := base.docs[1]!.editGen
  let s := base.reported
    (report a (some ga) (some .ready) (some .inline) (some .none) (some #[]))
  let s := s.reported
    (report a (some ga) (c? := some (.rejected "sneaky: not type correct")))
  -- its declarations elaborated, each one merged as verified (the re-check's failing constant,
  -- added by a command, is no declaration's), as in the reproduction's file
  let s := s.reported { path := some a, declStatus := some (declsOf [.verified]) }
  check "verdicts: the active rejected file shows the rejection"
    (TabCheckStates.tag (s.tabCheck? 0) == "kernelRejected") s!"{repr (s.tabCheck? 0)}"
  -- `b.lean` shown: the bridge reports it (busy, then ready, its kernel and an accepted check)
  let s := showTab s 1
  let s := s.reported (report b none (some .busy) (some .inline) (some .none))
  let s := s.reported (report b (some gb) (some .ready) (ds? := some #[]))
  -- Lean's inline kernel alone: the weaker state
  check "verdicts: the shown tab with only Lean's own kernel is elaborated, not passed"
    (isElaborated (s.tabCheck? 1)) s!"{repr (s.tabCheck? 1)}"
  let s := s.reported (report b (some gb) (c? := some .accepted))
  let r := s.tabCheck? 0
  check "verdicts: the rejected file keeps its rejection once another tab is active"
    (TabCheckStates.tag r == "kernelRejected" && !isPassed r) s!"{repr r}"
  let tip := (s.tabCheck? 0).map TabCheck.describe
  check "verdicts: its hover names the rejection, never \"accepted by the kernel\""
    (tip.any (fun t => (t.splitOn "Rejected by the kernel").length > 1 &&
      (t.splitOn "accepted").length == 1)) s!"{tip}"
  check "verdicts: the shown tab is its own: passed once the re-check accepted this text"
    (isPassed (s.tabCheck? 1)) s!"{repr (s.tabCheck? 1)}"
  -- the terminal UI's mark: `K✗`, not `✓`
  check "verdicts: the terminal mark of the left tab is K✗"
    ((s.tabCheck? 0).map TabCheck.mark == some "K✗") ""
  -- an inactive tab nothing was reported for has no mark (never passed on its declarations alone)
  let t := withDoc (showTab base 1) 0 #[] (some (declsOf [.verified]))
  check "verdicts: a tab no report was kept for shows nothing, not passed"
    (t.tabCheck? 0 == none) s!"{repr (t.tabCheck? 0)}"

/-- 2. Out-of-date reports. -/
def staleCases (check : Check) : IO Unit := do
  let a := base.docs[0]!.doc.path
  let g := base.docs[0]!.editGen
  let s := base.reported
    (report a (some g) (some .ready) (some .inline) (some .accepted) (some #[]))
  check "verdicts: a clean, saved file the re-check accepted passes" (isPassed (s.tabCheck? 0)) ""
  let w := base.reported
    (report a (some g) (some .ready) (some .inline) (some .none) (some #[]))
  check "verdicts: a clean file with Lean's own kernel only is elaborated, not passed"
    (isElaborated (w.tabCheck? 0)) s!"{repr (w.tabCheck? 0)}"
  -- an update that does not name the generation records no `ready` and no verdict
  let u := base.reported
    (report a none (some .ready) (some (.replayPassed 3)) (some .accepted) (some #[]))
  check "verdicts: a report that names no generation records no ready and no verdict"
    ((u.verdictOf u.docs[0]!).engine.isNone && (u.verdictOf u.docs[0]!).kernel.isNone &&
      (u.verdictOf u.docs[0]!).check.isNone) s!"{repr (u.verdictOf u.docs[0]!).engine}"
  -- an unsaved buffer is never passed, whatever was accepted of its text
  let dirty := { s with docs := s.docs.modify 0 fun d =>
    { d with doc := { d.doc with dirty := true } } }
  check "verdicts: an unsaved buffer is elaborated, never passed"
    (isElaborated (dirty.tabCheck? 0)) s!"{repr (dirty.tabCheck? 0)}"
  -- the active tab edited: the report is of the text before
  let e := s.modifyDoc fun d => { d with editGen := d.editGen + 1 }
  check "verdicts: an edited active tab is checking, not passed"
    (e.tabCheck? 0 == some (.checking none)) s!"{repr (e.tabCheck? 0)}"
  -- the same tab left, then changed (Replace in Files, a reload): outdated
  let o := (showTab s 1).modifyDoc fun d => d
  let o := { o with docs := o.docs.modify 0 fun d => { d with editGen := d.editGen + 1 } }
  check "verdicts: another tab whose text changed after its report is outdated"
    (o.tabCheck? 0 == some .outdated) s!"{repr (o.tabCheck? 0)}"
  check "verdicts: outdated has its own mark, hover and icon"
    (TabCheck.outdated.mark == "Δ" &&
      (TabCheck.outdated.describe.splitOn "not checked").length > 1 &&
      (PxTabs.checkIcon? .outdated).isSome) ""
  -- Replace in Files on a tab that is not shown moves its text generation on
  let r := (showTab s 1)
  let g0 := r.docs[0]!.editGen
  let r := { r with docs := r.docs.modify 0 fun d => { d with buf := Buffer.ofString "x y\n" } }
  let r := r.setSearch fun st => { st with query := "x", replacement := "z" }
  let hit : SearchHit := { path := a, pos := ⟨0, 0⟩, len := 1, text := "x y" }
  let (r2, _, _, _) := r.replaceInBufs #[(0, #[hit])] "z"
  check "verdicts: Replace in Files in a tab that is not shown makes its report out of date"
    (r2.docs[0]!.editGen > g0 && r2.tabCheck? 0 == some .outdated)
    s!"{r2.docs[0]!.editGen} {repr (r2.tabCheck? 0)} {r2.docs[0]!.buf.lines}"
  -- a reload from disk likewise
  let s1 := showTab s 1
  let rl := { s1 with docs := s1.docs.modify 0 (fun d =>
    RunDisk.reloadDoc d d.doc (Buffer.ofString "new\n")) }
  check "verdicts: a tab reloaded from disk is outdated"
    (rl.tabCheck? 0 == some .outdated) s!"{repr (rl.tabCheck? 0)}"
  -- a replay pass of an earlier text is pending; the replay of this one is to come
  let k := s.reported (report a (some g) (k? := some (.replayPassed 3)))
  let k := LeanTests.Support.saidAt
    { k with docs := k.docs.modify 0 fun d => { d with editGen := d.editGen + 1 } } 0
    fun d v => { v with engine := some (.ready, d.editGen) }
  check "verdicts: a replay's pass of an earlier text is pending, not passed"
    (k.tabCheck? 0 == some .kernelPending) s!"{repr (k.tabCheck? 0)}"
  -- a re-check rejection of an earlier text says so
  let c := s.reported (report a (some g) (c? := some (.rejected "x")))
  let c := LeanTests.Support.saidAt
    { c with docs := c.docs.modify 0 fun d => { d with editGen := d.editGen + 1 } } 0
    fun d v => { v with engine := some (.ready, d.editGen) }
  let cr := c.tabCheck? 0
  check "verdicts: a re-check's rejection of an earlier text is shown as of an earlier version"
    (match cr with
      | some (.kernelRejected why) => (why.splitOn "earlier version").length > 1
      | _ => false) s!"{repr cr}"

/-- A small linear congruential generator. -/
def nextRand (x : Nat) : Nat := (x * 1103515245 + 12345) % 2147483648

/-- What the independent model knows of one document: per item, the last value reported for it
with the text generation it was reported at, and whether its diagnostics are clean. -/
structure Known where
  /-- The engine item. -/
  engine : Option (EngineRun × Nat) := none
  /-- The kernel item. -/
  kernel : Option (KernelRun × Nat) := none
  /-- The re-check item. -/
  check : Option (CheckRun × Nat) := none
deriving Inhabited

/-- The model's record of an engine report for a document at text generation `gen`, the report
naming `g?`: an item that asserts something of one version (`ready`, a replay's or a re-check's
verdict) is kept only at the named generation (without one the report's item is dropped); the
others at `gen`. -/
def Known.record (m : Known) (gen : Nat) (g? : Option Nat) (e? : Option EngineRun)
    (k? : Option KernelRun) (c? : Option CheckRun) : Known :=
  let upd {α : Type} (versioned : α → Bool) (x? : Option α) (old : Option (α × Nat)) :
      Option (α × Nat) :=
    match x?, g? with
    | some x, some g => some (x, g)
    | some x, none => if versioned x then old else some (x, gen)
    | none, _ => old
  { engine := upd (fun e => match e with | .ready => true | _ => false) e? m.engine
    kernel := upd (fun k => match k with | .replayPassed _ | .replayRejected _ => true | _ => false)
      k? m.kernel
    check := upd (fun c => match c with
      | .accepted | .declined _ | .rejected _ | .failed _ => true | _ => false) c? m.check }

/-- Whether the model's record has a re-check or kernel verdict that qualifies the file at `gen`
(a rejection, refusal or failure of the re-check of any generation, a replay's rejection or run,
the kernel check switched off, a replay pass of another generation) or something pending. -/
def Known.qualified (k : Known) (gen : Nat) : Bool :=
  (match k.check with
    | some (.rejected _, _) | some (.declined _, _) | some (.failed _, _) => true
    | some (.pending, _) | some (.running, _) => true
    | _ => false) ||
  (match k.kernel with
    | some (.skipped, _) =>
      -- the inline kernel switched off qualifies only what the re-check has not accepted
      !(match k.check with | some (.accepted, g) => g == gen | _ => false)
    | some (.replayRunning, _) | some (.replayRejected _, _) => true
    | some (.replayPassed _, g) => g != gen
    | _ => false)

/-- Whether the model has an independent acceptance of generation `gen`: the re-check's
`accepted` or a replay pass, each at `gen`. -/
def Known.accepted (k : Known) (gen : Nat) : Bool :=
  (match k.check with | some (.accepted, g) => g == gen | _ => false) ||
  (match k.kernel with | some (.replayPassed _, g) => g == gen | _ => false)

/-- Whether the model allows `passed` for a saved document at generation `gen` with clean
diagnostics `clean`: ready at `gen`, an independent acceptance of `gen`, nothing qualifying it. -/
def allows (k : Known) (gen : Nat) (clean : Bool) : Bool :=
  clean &&
  (match k.engine with | some (.ready, g) => g == gen | _ => false) &&
  k.accepted gen && !k.qualified gen

/-- Whether the model allows `elaborated` for a saved document at generation `gen`: ready at
`gen` with clean diagnostics, Lean's own kernel inline, nothing qualifying it, and no independent
acceptance of `gen`. -/
def allowsElaborated (k : Known) (gen : Nat) (clean : Bool) : Bool :=
  clean &&
  (match k.engine with | some (.ready, g) => g == gen | _ => false) &&
  (match k.kernel with | some (.inline, _) => true | _ => false) &&
  !k.accepted gen && !k.qualified gen

/-- 3. The property over generated engine states. -/
def property (check : Check) : IO Unit := do
  let engines : Array EngineRun := #[.none, .restricted, .busy, .ready, .ready, .ready, .stopped]
  let kernels : Array KernelRun :=
    #[.unknown, .inline, .inline, .skipped, .replayRunning, .replayPassed 2, .replayRejected 1]
  let checks : Array CheckRun := #[.none, .off, .pending, .running, .accepted, .accepted,
    .declined "d", .rejected "r", .failed "f", .unavailable "u"]
  let mut seed := 2026
  let mut bad : Array String := #[]
  let mut passedSeen := 0
  let mut elaboratedSeen := 0
  let mut steps := 0
  for _run in [0:200] do
    let mut s := base
    let mut model : Array Known := #[{}, {}, {}]
    let mut clean : Array Bool := #[true, true, true]
    for _ in [0:40] do
      steps := steps + 1
      seed := nextRand seed
      let op := (seed / 65536) % 10
      seed := nextRand seed
      let i := (seed / 65536) % 2  -- the two Lean documents
      let path := s.docs[i]!.doc.path
      let gen := s.docs[i]!.editGen
      if op < 5 then
        -- an engine report for document `i`, items chosen at random (some left out)
        seed := nextRand seed
        let e? := if seed % 3 == 0 then none else some engines[(seed / 7) % engines.size]!
        seed := nextRand seed
        let k? := if seed % 3 == 0 then none else some kernels[(seed / 7) % kernels.size]!
        seed := nextRand seed
        let c? := if seed % 3 == 0 then none else some checks[(seed / 7) % checks.size]!
        -- the generation the report names: the text's now, an earlier one, or none
        seed := nextRand seed
        let g? : Option Nat :=
          match (seed / 11) % 5 with
          | 0 => none
          | 1 => some (gen - 1)
          | _ => some gen
        seed := nextRand seed
        let ds? : Option (Array Diag) :=
          if seed % 4 == 0 then some #[LeanTests.TabCheckStates.warnDiag]
          else if seed % 4 == 1 then some #[] else none
        -- the bridge reports the active document; a report about another is what a late poll of
        -- a tab just left carries
        s := s.reported (report path g? e? k? c? ds?)
        model := model.set! i (model[i]!.record gen g? e? k? c?)
        -- diagnostics land only for the active document
        if i == s.active then
          if let some ds := ds? then clean := clean.set! i ds.isEmpty
      else if op < 7 then
        -- the text of document `i` changes (an edit, Replace in Files, a reload)
        s := { s with docs := s.docs.modify i fun d => { d with editGen := d.editGen + 1 } }
      else
        -- a tab switch
        s := showTab s i
      for j in [0:2] do
        let d := s.docs[j]!
        let cl := clean[j]! && d.diagnostics.isEmpty
        if isPassed (s.tabCheck? j) then
          passedSeen := passedSeen + 1
          if !allows model[j]! d.editGen cl then
            bad := bad.push s!"tab {j} gen {d.editGen} {repr model[j]!.engine} \
              {repr model[j]!.kernel} {repr model[j]!.check}"
        if isElaborated (s.tabCheck? j) then
          elaboratedSeen := elaboratedSeen + 1
          if !allowsElaborated model[j]! d.editGen cl then
            bad := bad.push s!"elaborated: tab {j} gen {d.editGen} {repr model[j]!.engine} \
              {repr model[j]!.kernel} {repr model[j]!.check}"
  check s!"verdicts: property: a passed mark implies an independent acceptance of that document's \
      current text, an elaborated mark Lean's own kernel only ({steps} steps, {passedSeen} passed \
      and {elaboratedSeen} elaborated marks)"
    (bad.isEmpty && passedSeen > 50 && elaboratedSeen > 50) s!"{bad.toList.take 3}"

/-- 4. The bridge's labels on a return. -/
def bridge (check : Check) : IO Unit := do
  let snap : EngineBridge.Local :=
    { path := "/w/a.lean", lastKernelLabel := some "kernel: lean4lean ✓ 3",
      lastKernelRun := some (.replayPassed 3), lastCheckLabel := some "check: con-leche ✓ 3",
      lastCheckRun := some .accepted }
  let cur := EngineBridge.restoreDoc { path := "/w/a.lean" } snap
  let r := EngineBridge.restoreKernel cur snap 7 true
  check "verdicts: bridge: a pass label without the result it names is not brought back"
    (r.lastKernelRun.isNone && r.lastCheckRun.isNone && r.lastKernelLabel.isNone) ""
  let r2 := EngineBridge.restoreKernel cur snap 7 false
  check "verdicts: bridge: nor for another text" (r2.lastKernelRun.isNone && r2.lastCheckRun.isNone)
    ""
  let pend := EngineBridge.restoreDoc { path := "/w/a.lean" }
    { snap with lastKernelRun := some .inline, lastCheckRun := some .pending,
                lastKernelLabel := some "kernel: cpp", lastCheckLabel := some "check: pending" }
  let r3 := EngineBridge.restoreKernel pend snap 7 false
  check "verdicts: bridge: a mode and a pending check come back as they were"
    (r3.lastKernelRun == some .inline && r3.lastCheckRun == some .pending) ""

/-- 5. The gutter's marks after an edit above or below a declaration. -/
def gutter (check : Check) : IO Unit := do
  let text := "theorem a : True := trivial\n\ntheorem b : True := trivial\n"
  let lines := (text.splitOn "\n").toArray
  let decl (n : String) (l : Nat) : UIDeclStatus :=
    { name := n, kind := "theorem", start := ⟨l, 0⟩, stop := ⟨l, 27⟩, sel := ⟨l, 8⟩,
      status := .accomplished, kernel := .verified, constants := #[n] }
  let ds : UIDeclStatuses :=
    { decls := #[decl "a" 0, decl "b" 2], text := lines, complete := true,
      gen? := some base.docs[0]!.editGen, run? := some 0 }
  let s := { base with docs := base.docs.modify 0 fun d => { d with buf := Buffer.ofString text } }
  let s := s.reported { path := some s.docs[0]!.doc.path, declStatus := some ds }
  -- statuses alone are no statement that the engine finished this text: no engine item was
  -- reported of the document, so neither the tick nor the ring is shown
  let ring := { ds with decls := ds.decls.map fun d => { d with kernel := .replayed } }
  let sRing := s.reported { path := some s.docs[0]!.doc.path, declStatus := some ring }
  let dash := { ds with decls := ds.decls.map fun d => { d with kernel := .notRun } }
  let sDash := s.reported { path := some s.docs[0]!.doc.path, declStatus := some dash }
  check "verdicts: gutter: while no engine says anything of the document a verified, replayed or \
      elaborated declaration shows no tick, no ring and no dash"
    ((s.verdictOf s.docs[0]!).engine.isNone && (Chrome.declMark s 0).isNone &&
      (Chrome.declMark s 2).isNone && (Chrome.declMark sRing 0).isNone &&
      (Chrome.declMark sDash 0).isNone)
    s!"{(Chrome.declMark s 0).map (·.1)} {(Chrome.declMark sRing 0).map (·.1)} \
      {(Chrome.declMark sDash 0).map (·.1)}"
  -- a `ready` that names no generation is dropped by the reducer: still no tick
  let sDrop := s.reported (report s.docs[0]!.doc.path none (some .ready))
  check "verdicts: gutter: a ready report that names no generation brings no tick"
    ((sDrop.verdictOf sDrop.docs[0]!).engine.isNone && (Chrome.declMark sDrop 0).isNone) ""
  let s := s.reported
    (report s.docs[0]!.doc.path (some s.docs[0]!.editGen) (some .ready))
  check "verdicts: gutter: the engine's finished check alone brings no tick: the statuses' own \
      verified state is not the document's acceptance"
    ((Chrome.declMark s 0).map (·.2) == some .elaborated) ""
  let s := s.reported
    (report s.docs[0]!.doc.path (some s.docs[0]!.editGen) none none (some .accepted))
  check "verdicts: gutter: both declarations are marked once the engine stated this text finished \
      and the re-check accepted it"
    ((Chrome.declMark s 0).map (·.2) == some .proved &&
      (Chrome.declMark s 2).map (·.2) == some .proved) ""
  -- one rule for the tab, the gutter, the bar and the press: each loses the acceptance with it
  let agree (t : State) : Bool :=
    let d := t.docs[0]!
    let tab := isPassed (t.tabCheck? 0)
    let tick := (Chrome.declMark t 0).map (·.2) == some .proved
    let words := ((Chrome.declShown t 0).map State.declStatusText).any
      (·.endsWith ", accepted by a second checker")
    let bar := ((checkShown { t with checkLabel := "check: con-leche ✓ 2" }).splitOn "✓").length > 1
    let acc := d.recheckAccepted (t.verdictOf d)
    tab == acc && tick == acc && words == acc && bar == acc
  let path := s.docs[0]!.doc.path
  let gen := s.docs[0]!.editGen
  let s := s.reported (report path (some gen) none (some .inline))
  let variants : List (String × State) :=
    [("accepted", s),
     ("a re-check asked for", s.reported (report path none none none (some .pending))),
     ("a re-check running", s.reported (report path none none none (some .running))),
     ("the engine checking again", s.reported (report path none (some .busy))),
     ("the engine stopped", s.reported (report path none (some .stopped))),
     ("no longer confirmed", s.reported (report path none (some (.unconfirmed "w")))),
     ("restricted", s.reported (report path none (some .restricted))),
     ("its file renamed", s.modifyDoc fun d => d.withPath "/w/renamed.lean" "renamed.lean"),
     ("its tab closed and opened again", s.modifyDoc fun d => { d with uid := d.uid + 100 }),
     ("no project settings", s.reported (report path (some gen) (some (.noProject "p")))),
     ("an acceptance of another version",
       s.reported (report path (some (gen + 1)) none none (some .accepted))),
     ("unsaved changes", s.modifyDoc fun d => { d with doc := { d.doc with dirty := true } }),
     ("a check in progress", s.modifyDoc fun d => { d with progressLine := some 0 })]
  let off := variants.filter fun (_, t) => !agree t
  check "verdicts: one rule: the tab's double tick, the gutter's tick, the words of a press on it \
      and the bar's check item show the acceptance in exactly the same states"
    (off.isEmpty && s.docs[0]!.recheckAccepted (s.verdictOf s.docs[0]!) &&
      (variants.drop 1).all fun (_, t) => !t.docs[0]!.recheckAccepted (t.verdictOf t.docs[0]!))
    s!"{off.map (·.1)}"
  -- a tab re-pointed at another file has nothing an engine said of the old name: nothing is said
  -- of it, its tab says no engine is kept for it, and no declaration keeps a mark
  let moved := s.modifyDoc fun d => d.withPath "/w/renamed.lean" "renamed.lean"
  check "verdicts: a tab given another path has no verdict (its tab says it is not confirmed), \
      keeps its text and its version tag, and shows no mark beside a declaration"
    ((moved.verdictOf moved.docs[0]!).engine.isNone &&
      moved.tabCheck? 0 == some (.unconfirmed State.notKeptWhy) && moved.docs[0]!.editGen == gen &&
      moved.docs[0]!.buf.lines == s.docs[0]!.buf.lines && (Chrome.declMark moved 0).isNone &&
      (Chrome.declMark moved 2).isNone)
    s!"{repr (moved.tabCheck? 0)}"
  -- the dash is the word of an engine that runs: none beside a declaration of a document whose
  -- engine is stopped, gone, no longer confirmed or refused; what was found wrong stays. While
  -- the engine checks again, the dash stays only when the engine confirmed this visit in the run
  -- its statuses were asked in (or an earlier one): never from an engine that confirmed nothing
  let confirmedDash := sDash.reported (report path (some gen) (some .ready))
  let dashOf (e : EngineRun) :=
    (Chrome.declMark (confirmedDash.reported (report path none (some e))) 0).map (·.2)
  let unconfirmedBusy :=
    (Chrome.declMark (sDash.reported (report path none (some .busy))) 0).map (·.2)
  let againBusy :=
    (Chrome.declMark (((confirmedDash.reported (report path none (some .stopped))).reported
      (report path none (some .busy)))) 0).map (·.2)
  let bad := { ds with
    decls := ds.decls.map fun d => { d with status := .error, kernel := .notRun } }
  let sBad := (s.reported { path := some path, declStatus := some bad }).reported
    (report path none (some .stopped))
  check "verdicts: gutter: no dash beside a declaration while the document's engine is stopped, no \
      longer confirmed, restricted or none; a busy engine's dash stays only after it confirmed \
      the visit, and a stopped engine's error stays"
    (dashOf .stopped == none && dashOf (.unconfirmed "w") == none && dashOf .restricted == none &&
      dashOf .none == none && dashOf .busy == some .elaborated && unconfirmedBusy == none &&
      againBusy == none && (Chrome.declMark sBad 0).map (·.2) == some .failed)
    s!"{repr (dashOf .stopped)} {repr (dashOf .busy)} {repr unconfirmedBusy} {repr againBusy} \
      {repr ((Chrome.declMark sBad 0).map (·.2))}"
  -- statuses whose count of leading current lines is not known (after a reload) mark nothing
  let sDash := sDash.reported (report path (some gen) (some .ready))
  let stale := sDash.modifyDoc fun d => { d with declFresh := none }
  check "verdicts: gutter: statuses with no count of the lines they still describe mark nothing"
    ((Chrome.declMark sDash 0).isSome && (Chrome.declMark stale 0).isNone) ""
  -- the statuses are of one run of the engine: a finished check reported in a later run draws no
  -- tick from them, also when a report carried them together with a busy item
  let later := s.reported { report path (some gen) (some .ready) with run := some 1 }
  let both := (s.reported { report path none (some .busy) with declStatus := some ds }
    ).reported { report path (some gen) (some .ready) with run := some 1 }
  let fresh := later.reported
    { path := some path, gen := some gen, run := some 1,
      declStatus := some { ds with run? := some 1 } }
  check "verdicts: one rule: statuses of a run before draw no tick beside the finished check of a \
      later run, in whatever order their reports came; the later run's statuses do"
    ((Chrome.declMark later 0).map (·.2) == some .elaborated &&
      (Chrome.declMark both 0).map (·.2) == some .elaborated &&
      (Chrome.declMark fresh 0).map (·.2) == some .proved)
    s!"{(Chrome.declMark later 0).map (·.1)} {(Chrome.declMark both 0).map (·.1)} \
      {(Chrome.declMark fresh 0).map (·.1)}"
  -- an edit on the blank line between them (the dash: a tick is of the text before any edit)
  let (e, _) := (sDash.modifyDoc fun d => { d with buf := d.buf.setCursor ⟨1, 0⟩ }).edit
    (fun b => b.insertText "-- x")
  check "verdicts: gutter: an edit above keeps the mark of a declaration above it, not below"
    ((Chrome.declMark e 0).isSome && (Chrome.declMark e 2).isNone)
    s!"{e.cur.declFresh} {(Chrome.declMark e 2).isSome}"

/-- 6. The empty Problems tab never reads as "checked and clean" while open Lean files are not. -/
def problemsText (check : Check) : IO Unit := do
  -- the Markdown file as opening it makes it (its language from its name)
  let b := { base with docs := base.docs.modify 2 (·.withLang) }
  check "verdicts: the empty Problems tab counts the open Lean files without a finished check"
    (b.problemsEmptyText ==
      "No problems found in the open files or the last build; 2 open Lean files are not checked")
    b.problemsEmptyText
  let s := b.reported
    (report base.docs[0]!.doc.path (some base.docs[0]!.editGen) (some .ready) (some .inline))
  let s := s.reported
    (report base.docs[1]!.doc.path (some base.docs[1]!.editGen) (some .ready) (some .inline))
  check "verdicts: with every open Lean file checked it says no problems, plainly"
    (s.problemsEmptyText == "No problems in the open files or the last build") s.problemsEmptyText

/-- The rules the board itself holds, without a bridge: a row is read only by the tab it is of, a
published board replaces the one held, and a finished check reads as one only for the followed
tab. -/
def boardRules (check : Check) : IO Unit := do
  let v : DocVerdict :=
    { engine := some (.ready, 0), kernel := some (.inline, 0), check := some (.accepted, 0) }
  let b := Board.ofRows #[{ path := "/w/a.lean", uid := 5, verdict := v }]
  check "verdicts: the board's row of a path is read only by the tab it is of: the same path with \
      another tab's identity, with no identity, and another path with that identity read nothing"
    (b.find? "/w/a.lean" 5 == some v && (b.find? "/w/a.lean" 6).isNone &&
      (b.find? "/w/a.lean" 0).isNone && (b.find? "/w/b.lean" 5).isNone) ""
  let s : State := { base with board := b }
  let s1 := s.applyEngineUpdate
    { board := some (Board.ofRows #[{ path := "/w/c.lean", uid := 7, verdict := v }]) }
  check "verdicts: a published board replaces the one held as a whole: a row the new board does \
      not have is gone"
    ((s1.board.find? "/w/a.lean" 5).isNone && s1.board.find? "/w/c.lean" 7 == some v &&
      s1.board.toRows.size == 1) s!"{s1.board.toRows.size} rows"
  check "verdicts: a finished check read for a tab that is not the followed one is no finished \
      check: the engine item reads seen, and the rule of the tick and of the ring fail"
    (v.notFollowed.engine == some (.seen, 0) && v.finishedAt 0 && v.recheckAccepted 0 false &&
      !v.notFollowed.finishedAt 0 && !v.notFollowed.recheckAccepted 0 false &&
      (v.notFollowed.replayPassedAt? 0).isNone)
    s!"{repr v.notFollowed.engine}"
  -- two tabs at two paths, each with a row that says `ready`: only the followed one reads it
  let two := LeanTests.Support.saidAt (LeanTests.Support.saidAt base 0 fun _ _ => v) 1 fun _ _ => v
  let two := { two with active := 0 }
  check "verdicts: of two tabs whose rows both say ready, only the followed tab reads ready; the \
      other reads seen, whatever the board holds"
    (two.docs.size ≥ 2 && (two.verdictOf two.docs[0]!).engine == some (.ready, 0) &&
      (two.verdictOf two.docs[1]!).engine == some (.seen, 0) &&
      (({ two with active := 1 }).verdictOf two.docs[0]!).engine == some (.seen, 0))
    s!"{repr (two.verdictOf two.docs[0]!).engine} {repr (two.verdictOf two.docs[1]!).engine}"

/-- All checks of the unit. -/
def run (check : Check) : IO Unit := do
  boardRules check
  qaCase check
  staleCases check
  property check
  bridge check
  gutter check
  problemsText check

end LeanTests.VerdictCurrency
