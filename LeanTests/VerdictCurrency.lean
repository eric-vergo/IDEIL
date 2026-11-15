/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.TabCheckStates
import Ideil.UI.EngineBridge

/-!
# A positive mark only for a current verdict of that same document

A tab says "checked" (`TabCheck.passed`: the success colour, the `check` codicon, the hover
"Checked: no errors or warnings, accepted by the kernel") only when the engine reported, of that
document and of its text as it is now, a finished check with no errors or warnings, a kernel that
accepted it and no re-check that rejected, declined or failed. This module checks that rule:

1. The reproduction of the QA pass: a file the verified re-check rejected, then another tab shown,
   through the reducer (`State.applyEngineUpdate`) as the engine bridge sends the items; the left
   tab keeps its own rejection, in its mark and its hover.
2. A tab whose text changed after its report (Replace in Files, a reload from disk, an edit) shows
   that it is out of date (`checking` on the active tab, `outdated` on another), never `passed`;
   a replay's pass of an earlier text counts as pending; a re-check's rejection of an earlier text
   says so.
3. A property over generated engine states: random sequences of engine reports for random
   documents, edits of random documents and tab switches; after every step, every tab that shows
   `passed` has, in an independent model of what was reported, a report of that same document at
   its current text generation saying `ready`, a kernel that accepted (`inline`, or a replay pass of
   that generation) and no negative re-check, and its diagnostics are clean.
4. The bridge keeps a replay's or re-check's verdict label for a return only with the result it
   names (`EngineBridge.restoreKernel`).
5. The gutter's declaration marks: a declaration below an edit loses its mark until the next
   statuses (`EditorDoc.declFresh`); one above keeps it.
-/

namespace LeanTests.VerdictCurrency

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)
open LeanTests.TabCheckStates (base withDoc declsOf)

/-- An engine report for `path` with the given items. -/
def report (path : System.FilePath) (e? : Option EngineRun := none) (k? : Option KernelRun := none)
    (c? : Option CheckRun := none) (ds? : Option (Array Diag) := none) : EngineUpdate :=
  { path := some path, engineRun := e?, kernelRun := k?, checkRun := c?, diagnostics := ds? }

/-- `s` with tab `i` active (as a tab switch leaves it). -/
def showTab (s : State) (i : Nat) : State := { s with active := i }

/-- 1. The QA pass's reproduction, through the reducer. -/
def qaCase (check : Check) : IO Unit := do
  let a := base.docs[0]!.doc.path
  let b := base.docs[1]!.doc.path
  -- `a.lean` active: checked, Lean's kernel inline, then the re-check rejects it
  let s := base.applyEngineUpdate (report a (some .ready) (some .inline) (some .none) (some #[]))
  let s := s.applyEngineUpdate (report a (c? := some (.rejected "sneaky: not type correct")))
  -- its declarations elaborated, each one merged as verified (the re-check's failing constant,
  -- added by a command, is no declaration's), as in the QA pass's file
  let s := s.applyEngineUpdate { path := some a, declStatus := some (declsOf [.verified]) }
  check "verdicts: the active rejected file shows the rejection"
    (TabCheckStates.tag (s.tabCheck? 0) == "kernelRejected") s!"{repr (s.tabCheck? 0)}"
  -- `b.lean` shown: the bridge reports it (busy, then ready, its kernel and an accepted check)
  let s := showTab s 1
  let s := s.applyEngineUpdate (report b (some .busy) (some .inline) (some .none))
  let s := s.applyEngineUpdate (report b (some .ready) (ds? := some #[]))
  let s := s.applyEngineUpdate (report b (c? := some .accepted))
  let r := s.tabCheck? 0
  check "verdicts: the rejected file keeps its rejection once another tab is active (QA-R8 01)"
    (TabCheckStates.tag r == "kernelRejected" && r != some .passed) s!"{repr r}"
  let tip := (s.tabCheck? 0).map TabCheck.describe
  check "verdicts: its hover names the rejection, never \"accepted by the kernel\""
    (tip.any (fun t => (t.splitOn "Rejected by the kernel").length > 1 &&
      (t.splitOn "accepted").length == 1)) s!"{tip}"
  check "verdicts: the shown tab is its own: passed"
    (s.tabCheck? 1 == some .passed) s!"{repr (s.tabCheck? 1)}"
  -- the terminal UI's mark: `K✗`, not `✓`
  check "verdicts: the terminal mark of the left tab is K✗"
    ((s.tabCheck? 0).map TabCheck.mark == some "K✗") ""
  -- an inactive tab nothing was reported for has no mark (it used to pass on its declarations)
  let t := withDoc (showTab base 1) 0 #[] (some (declsOf [.verified]))
  check "verdicts: a tab no report was kept for shows nothing, not passed"
    (t.tabCheck? 0 == none) s!"{repr (t.tabCheck? 0)}"

/-- 2. Out-of-date reports. -/
def staleCases (check : Check) : IO Unit := do
  let a := base.docs[0]!.doc.path
  let s := base.applyEngineUpdate
    (report a (some .ready) (some .inline) (some .accepted) (some #[]))
  check "verdicts: a clean, accepted file passes" (s.tabCheck? 0 == some .passed) ""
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
    (TabCheck.outdated.mark == "?" &&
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
  let k := s.applyEngineUpdate (report a (k? := some (.replayPassed 3)))
  let k := { k with docs := k.docs.modify 0 fun d =>
    { d with editGen := d.editGen + 1,
             verdict := { d.verdict with engine := some (.ready, d.editGen + 1) } } }
  check "verdicts: a replay's pass of an earlier text is pending, not passed"
    (k.tabCheck? 0 == some .kernelPending) s!"{repr (k.tabCheck? 0)}"
  -- a re-check rejection of an earlier text says so
  let c := s.applyEngineUpdate (report a (c? := some (.rejected "x")))
  let c := { c with docs := c.docs.modify 0 fun d =>
    { d with editGen := d.editGen + 1,
             verdict := { d.verdict with engine := some (.ready, d.editGen + 1) } } }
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

/-- Whether the model allows `passed` for a document at generation `gen` with clean diagnostics
`clean`: ready at `gen`, a kernel that accepts (Lean's inline at any generation, a replay pass at
`gen`), no rejection, refusal or failure of the re-check of any generation, nothing pending. -/
def allows (k : Known) (gen : Nat) (clean : Bool) : Bool :=
  clean &&
  (match k.engine with | some (.ready, g) => g == gen | _ => false) &&
  (match k.kernel with
    | some (.inline, _) => true
    | some (.replayPassed _, g) => g == gen
    | _ => false) &&
  (match k.check with
    | some (.rejected _, _) | some (.declined _, _) | some (.failed _, _) => false
    | some (.pending, _) | some (.running, _) => false
    | _ => true)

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
        seed := nextRand seed
        let ds? : Option (Array Diag) :=
          if seed % 4 == 0 then some #[LeanTests.TabCheckStates.warnDiag]
          else if seed % 4 == 1 then some #[] else none
        -- the bridge reports the active document; a report about another is what a late poll of
        -- a tab just left carries
        s := s.applyEngineUpdate (report path e? k? c? ds?)
        let m := model[i]!
        model := model.set! i
          { engine := (e?.map (·, gen)).orElse fun _ => m.engine
            kernel := (k?.map (·, gen)).orElse fun _ => m.kernel
            check := (c?.map (·, gen)).orElse fun _ => m.check }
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
        if s.tabCheck? j == some .passed then
          passedSeen := passedSeen + 1
          let d := s.docs[j]!
          let ok := allows model[j]! d.editGen (clean[j]! && d.diagnostics.isEmpty)
          if !ok then
            bad := bad.push s!"tab {j} gen {d.editGen} {repr model[j]!.engine} \
              {repr model[j]!.kernel} {repr model[j]!.check}"
  check s!"verdicts: property: a passed mark implies a current positive verdict for that \
      document and text ({steps} steps, {passedSeen} passed marks)"
    (bad.isEmpty && passedSeen > 50) s!"{bad.toList.take 3}"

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
      status := .accomplished, kernel := .verified }
  let ds : UIDeclStatuses := { decls := #[decl "a" 0, decl "b" 2], text := lines, complete := true }
  let s := { base with docs := base.docs.modify 0 fun d => { d with buf := Buffer.ofString text } }
  let s := s.applyEngineUpdate { path := some s.docs[0]!.doc.path, declStatus := some ds }
  check "verdicts: gutter: both declarations are marked once their statuses arrive"
    ((Chrome.declMark s 0).isSome && (Chrome.declMark s 2).isSome) ""
  -- an edit on the blank line between them
  let (e, _) := (s.modifyDoc fun d => { d with buf := d.buf.setCursor ⟨1, 0⟩ }).edit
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
  let s := b.applyEngineUpdate (report base.docs[0]!.doc.path (some .ready) (some .inline))
  let s := s.applyEngineUpdate (report base.docs[1]!.doc.path (some .ready) (some .inline))
  check "verdicts: with every open Lean file checked it says no problems, plainly"
    (s.problemsEmptyText == "No problems in the open files or the last build") s.problemsEmptyText

/-- All checks of the unit. -/
def run (check : Check) : IO Unit := do
  qaCase check
  staleCases check
  property check
  bridge check
  gutter check
  problemsText check

end LeanTests.VerdictCurrency
