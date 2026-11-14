/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.SmoothScroll

/-!
# What is drawn, what a press hits and what is kept stay one view

Checks, through the reducer and the GUI shell's point events as a user drives them, that a view
changed under the user (a list that shrinks or is replaced, an ease in progress, a zoom) is drawn
in its normal form and that a press lands on what is drawn:

* `panelShrink`: the panel's lists (Problems, Search, References) after a wheel notch, when the list
  shrinks or a new one replaces it: the first row is drawn whole at the body's top, and a press on
  each drawn row selects and jumps to that row's item.
* `sameFileJobs`: a background answer (the lexer's catch-up of a large file, its outline tasks) is
  taken only by the tab that asked for it: a tab closed without saving and opened again under the
  same path, at the same text version, keeps its own colours and outline until its own answer
  comes; a tab saved under a name while its catch-up runs asks for the next one at once.
-/

namespace ViewConsistency

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The first text op of a painter's output: its top and its text. -/
def firstText (ops : Array ChromeOp) : Option (Nat × String) :=
  ops.findSome? fun | .text _ y t .. => some (y, t) | _ => none

/-- `n` problems, problem `i` on line `7 i`. -/
def diagsOf (n : Nat) : Array Diag := (Array.range n).map fun i =>
  { start := ⟨i * 7, 0⟩, stop := ⟨i * 7, 3⟩, severity := .error, message := s!"problem {i}" }

/-- The panel's lists after a notch, when the list under the view changes. -/
def panelShrink (check : Check) : IO Unit := do
  let s0 := PaneScroll.panelScene .problems
  let some p := (layout s0).px | check "view consistency: panel geometry" false ""; return
  let b := PxPanel.bodyRect p
  let x := b.x + 120
  -- Problems: a notch over 80 problems (2 rows and 6 points), then the problems shrink to 3
  let s1 := PaneScroll.wheel s0 x (b.y + 30)
  check "view consistency problems: a notch leaves a view part of a row down"
    ((PxPanelList.view? s1).any fun (_, sub) => sub > 0) s!"{PxPanelList.view? s1}"
  let s2 := R6B5aHit.settle (s1.modifyDoc fun d => { d with diagnostics := diagsOf 3 })
  let ops := PxPanel.problemOps s2 p
  check "view consistency problems: shrunk to 3, the first row is drawn whole at the body's top"
    (PxPanelList.viewSub s2 == 0 && PxPanelList.problemStart s2 (b.h / VsM.rowH) == 0 &&
      (firstText ops).any (·.1 ≥ b.y))
    s!"view {PxPanelList.view? s2}, first text {firstText ops}, body top {b.y}"
  let mut bad : Array String := #[]
  for k in [0:3] do
    let s3 := PaneScroll.press s2 x (b.y + k * VsM.rowH + VsM.rowH / 2)
    if s3.panel.probSel != k || s3.buf.cursor.line != k * 7 then
      bad := bad.push s!"row {k}: problem {s3.panel.probSel}, line {s3.buf.cursor.line}"
  check "view consistency problems: a press on each drawn row selects it and jumps to its line"
    bad.isEmpty s!"{bad}"
  -- scrolled to the end, the list shrinks by ten: drawn at the deepest position, no empty strip
  let s4 := PaneScroll.wheels s0 x (b.y + 30) 40
  let s5 := R6B5aHit.settle (s4.modifyDoc fun d => { d with diagnostics := diagsOf 70 })
  let (mx, mxSub) := RowScroll.maxOf (fun _ => VsM.rowH) 70 b.h
  check "view consistency problems: at the end, 80 shrunk to 70: the last row at the bottom"
    (PxPanelList.view? s5 == some (mx, mxSub) && s5.panel.probScroll == mx)
    s!"{PxPanelList.view? s5} want {(mx, mxSub)}, cell scroll {s5.panel.probScroll}"
  -- Search: two notches, then a new search (one hit, then many): shown from its top, whole
  let t0 := PaneScroll.panelScene .search
  let t1 := PaneScroll.wheels t0 x (b.y + 30) 2
  for q in ["v299 ", "v1"] do
    let id := t1.search.nextId
    let (t2, _) := t1.startSearch q
    let t3 := R6B5aHit.settle (update t2 (.app (.searchDone id #[] false))).1
    let ds := PxPanelList.drows t3
    let ops := PxPanelList.ops t3
    check s!"view consistency search: a new search ({q}) is drawn from its first row, whole"
      (PxPanelList.viewSub t3 == 0 && PxPanelList.windowStart t3 (b.h / VsM.rowH) ds == 0 &&
        ds.size > 0 && (firstText ops).any (·.1 ≥ b.y))
      s!"{ds.size} rows, view {PxPanelList.view? t3}, first text {firstText ops}"
  -- References: a scrolled list answered again is shown from its top
  let refs := (Array.range 40).map fun i => ((System.FilePath.mk "/w/a.lean"), (⟨i, 0⟩ : Pos), "r")
  let r0 := R6B5aHit.settle { t0 with panel := t0.panel.setReferences refs }
  let r1 := PaneScroll.wheels r0 x (b.y + 30) 2
  let r2 := R6B5aHit.settle { r1 with panel := r1.panel.setReferences (refs.extract 0 30) }
  check "view consistency references: answered again, the list is shown from its top"
    ((PxPanelList.view? r1).isSome && PxPanelList.viewSub r2 == 0 &&
      PxPanelList.windowStart r2 (b.h / VsM.rowH) (PxPanelList.drows r2) == 0)
    s!"{PxPanelList.view? r1} then {PxPanelList.view? r2}"

/-- 3,000 lines; every tenth a string holding dollars (formulas only inside a comment). -/
def bigBody : String := "\n".intercalate ((List.range 3000).map fun i =>
  if i % 10 == 5 then s!"def s{i} : String := \"$x^\{{i}}$ and $y_\{{i}}$\""
  else s!"def v{i} : Nat := {i}")

/-- The tab the shell opens for `path` with `body`. -/
def fileDoc (path : System.FilePath) (body : String := bigBody) : EditorDoc :=
  ({ doc := { path, existed := true }, buf := Buffer.ofString body } : EditorDoc).withLang

/-- The shell's step after a tick's events: the frame, then the catch-up it wants. -/
def frame (s : State) : State × Array AppJob := RunLexAhead.kick s.prepareFrame

/-- The catch-up job among `js`. -/
def seedOf (js : Array AppJob) : Option (System.FilePath × LexAhead.Seed) :=
  js.findSome? fun | .lexAhead p sd => some (p, sd) | _ => none

/-- The first line the tab's highlight cache calls exact whose start state differs from a scan of
its text from nothing. -/
def firstWrong (d : EditorDoc) : Option Nat := Id.run do
  let built := Ideil.Lang.Scan.Cache.build d.lang d.buf.lines
  for l in [0:min (d.hl.valid + 1) built.starts.size] do
    if d.hl.lex.starts[l]? != built.starts[l]? then return some l
  return none

/-- The lines in `[lo, hi)` with formulas in the tab's math cache, against a fresh scan's. -/
def mathDiffers (d : EditorDoc) (lo hi : Nat) : Bool :=
  let built := Ideil.Lang.Scan.Cache.build d.lang d.buf.lines
  let fresh := Ideil.Lang.MathScan.Cache.ensure {} d.math.kind d.hl.gen d.buf.lines
    (fun l => built.starts.getD l default) hi
  (List.range (hi - lo)).any fun k =>
    d.math.valid > lo + k && d.math.on (lo + k) != fresh.on (lo + k)

/-- Two tabs of one path: background answers go to the tab that asked. -/
def sameFileJobs (check : Check) : IO Unit := do
  let P : System.FilePath := "/w/big.lean"
  for math in [false, true] do
    let other := (fileDoc "/w/other.lean" "def x := 1")
    let s := { State.ofDoc other 100 30 with mathPreview := math }
    let (s, _) := frame s
    -- tab A: the file opened, an unclosed comment typed at its top, C-End
    let (s, _) := frame (s.openDoc (fileDoc P))
    let s := (s.edit (·.insertText "/-")).1
    let (s, _) := frame s
    let (s, jA) := frame (update s (.key .endKey { ctrl := true })).1
    -- closed without saving (Ctrl-W asks, Ctrl-W again discards)
    let s := (LeanTests.Support.cmd s .closeTab).1
    let s := (update s (.key (.ctrl 'w') {})).1
    let (s, _) := frame s
    -- tab B: the file opened again, two characters typed (the same text version), C-End
    let (s, _) := frame (s.openDoc (fileDoc P))
    let s := (s.edit (·.insertText "xx")).1
    let (s, _) := frame s
    let (s, jB) := frame (update s (.key .endKey { ctrl := true })).1
    match seedOf jA, seedOf jB with
    | some (pA, seedA), some (pB, seedB) =>
      let sameGen := seedA.gen == seedB.gen && s.docs.size == 2
      -- A's task answers first
      let (s1, _) := frame (update s (.app (.lexAhead pA (LexAhead.run seedA)))).1
      let d1 := s1.cur
      check s!"view consistency jobs (math {math}): the closed tab's catch-up is not taken by the \
          tab opened again under its path at the same version"
        (sameGen && d1.hl.wants && d1.lexAhead? == s.cur.lexAhead? && firstWrong d1 == none &&
          !mathDiffers d1 2900 3000)
        s!"same version {sameGen}, wants {d1.hl.wants}, valid {d1.hl.valid}, waiting \
          {d1.lexAhead?}, first wrong line {firstWrong d1}"
      -- B's own answer
      let (s2, _) := frame (update s1 (.app (.lexAhead pB (LexAhead.run seedB)))).1
      let d2 := s2.cur
      check s!"view consistency jobs (math {math}): its own catch-up is taken, every line exact"
        (d2.hl.valid + 1 ≥ d2.buf.lines.size && !d2.hl.wants && d2.lexAhead?.isNone &&
          firstWrong d2 == none && !mathDiffers d2 2900 3000)
        s!"valid {d2.hl.valid} of {d2.buf.lines.size}, first wrong line {firstWrong d2}"
    | _, _ =>
      check s!"view consistency jobs (math {math}): both tabs ask for a catch-up" false
        s!"{jA.size} {jB.size}"
  -- the outline tasks of a file over `Outline.bigLines` lines: the same for both kinds of answer
  let bigText := "\n".intercalate ((List.range (Outline.bigLines + 2000)).map fun i =>
    s!"def v{i} : Nat := {i}")
  let a := State.ofDoc (fileDoc P bigText) 100 30
  let (a, ca) := RunChrome.synJob a a.cur.editGen
  -- B: the same path at the same version, after A was closed (the job counter goes on)
  let b := { State.ofDoc (fileDoc P bigText) 100 30 with jobSeq := a.jobSeq }
  let (b, cb) := RunChrome.synJob b b.cur.editGen
  let jobOf (cs : Array Cmd) : Option (System.FilePath × Nat × Nat) :=
    cs.findSome? fun | .io (.leanOutline p g j _) => some (p, g, j) | _ => none
  match jobOf ca, jobOf cb with
  | some (pa, ga, ja), some (pb, gb, jb) =>
    let rows := #[({ name := "closed", kind := "def", depth := 0, range := (⟨0, 0⟩, ⟨0, 1⟩),
                     selection := (⟨0, 0⟩, ⟨0, 1⟩) } : UISymbol)]
    let b1 := (update b (.app (.leanOutline pa ga ja rows))).1
    let b2 := (update b1 (.app (.leanOutline pb gb jb #[]))).1
    check "view consistency jobs: a big file's outline task answers only the tab that asked"
      (ga == gb && ja != jb && b1.cur.symbolsSynJob == b.cur.symbolsSynJob &&
        b1.cur.symbols.isEmpty && b2.cur.symbolsSynJob.isNone)
      s!"versions {ga} {gb}, jobs {ja} {jb}, after A's answer {b1.cur.symbols.size} rows"
    -- the engine outline's merge task, the same
    let (b3, m) := b.nextJob
    let b3 := b3.modifyDoc fun d => { d with outlineMerge? := some m }
    let b4 := (update b3 (.app (.outlineMerge P gb (m - 1) rows))).1
    let b5 := (update b4 (.app (.outlineMerge P gb m rows))).1
    check "view consistency jobs: a big file's outline merge answers only the tab that asked"
      (b4.cur.outlineMerge? == some m && b4.cur.symbols.isEmpty && b5.cur.outlineMerge?.isNone &&
        b5.cur.symbols.size == 1) s!"{b4.cur.outlineMerge?} {b5.cur.symbols.size}"
  | _, _ => check "view consistency jobs: both tabs ask for the outline in a task" false ""
  -- Save As of an untitled tab while its catch-up runs: the next one is asked for at once
  let u := State.ofDoc other0 100 30
  let (u, _) := RunDisk.newFile u
  let u := u.setBuf (Buffer.ofString bigBody)
  let u := (u.edit (·.insertText "/-")).1
  let (u, _) := frame u
  let (u, ju) := frame (update u (.key .endKey { ctrl := true })).1
  let u := { u with pickAccepted? := some "/tmp/fx-fe2-never-written/saved.lean" }
  let (u, _) := RunDisk.saveUntitled u
  match seedOf ju with
  | some (pu, sd) =>
    let (u, _) := update u (.app (.lexAhead pu (LexAhead.run sd)))
    let u := { u with nowMs := u.nowMs + 100 }
    let (u, again) := frame (update u (.key .endKey { ctrl := true })).1
    check "view consistency jobs: Save As while the catch-up runs; the next one starts at once"
      (u.doc.path.toString.endsWith "saved.lean" && (seedOf again).isSome)
      s!"{u.doc.path} waiting {u.cur.lexAhead?}, asked again {again.size}"
  | none => check "view consistency jobs: the untitled tab asks for a catch-up" false ""
where
  /-- A small tab to start from. -/
  other0 : EditorDoc := fileDoc "/w/other.lean" "def x := 1"

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  panelShrink check
  sameFileJobs check

end ViewConsistency
