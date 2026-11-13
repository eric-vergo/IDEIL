/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Loop
import Ideil.UI.EngineBridge.Config
import LeanTests.V1Pixel
import LeanTests.Support

/-!
# Keystrokes in a very large file

The Lean side of a keystroke in a file of 500,001 lines (the parity runner's M6 file,
`scripts/parity.sh`), at its end, its start and its middle, on the pixel GUI state with the VS Code
chrome and the math preview on: the reducer, `prepareFrame`, the composed screen and the named
targets, phase by phase. Every bound compares the large file with the same work on a file of
5,001 lines measured in the same run (interleaved), by a generous factor, so that a loaded machine
slows both alike; a check over its bound is measured once more before it fails.

1. The keystroke frame: its median at most 4 × the small file's; no frame over 8 × the small file's
   median (the syntactic outline of the whole file, every 250 ms, made a frame in five ten times
   slower); the screen and the targets at most 4 × the small file's (the scrollbar added up the
   math block rows of every line, four times a frame); `prepareFrame` under the small file's whole
   frame (the per-line caches compared and copied every line).
2. The shell after an edit: without a crash handler (the GUI) the buffer is not serialized for one;
   the recovery copy of a large tab and the terminal's crash-handler text come from tasks, with
   the right text, and a removal waits for a write in flight.
3. The open: `Document.load` at most 4 × reading the file, the engine guard at most 4 × reading it.
4. A large file's syntactic outline is computed in its task, not while the task is made.

`IDEIL_LARGE_FILE_BENCH=1 ideil-gui-test` prints the phase table only (`bench`).
-/

namespace LargeFileKeys

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The parity runner's file: `n` comment lines and a theorem. -/
def bigLines (n : Nat) : Array String :=
  (Array.range n).map (fun i => s!"-- line {i + 1}") ++ #["theorem t : 1 + 1 = 2 := rfl", ""]

/-- The pixel GUI state (1440 × 900 pt, chrome and math preview on) on one Lean tab of `n` lines,
drawn once. -/
def bigState (n : Nat) : State :=
  let s := V1Pixel.guiPx 1440 900 (m := { icons := true })
  let d : EditorDoc :=
    ({ buf := Buffer.ofLines (bigLines n), doc := { path := "/w/big.lean" } } : EditorDoc).withLang
  let s := { s with docs := #[d], active := 0, mathPreview := State.mathPreviewDefault,
                    mathRender := true }
  let s := s.withChrome (some "on")
  let (cols, rows) := PxFrame.gridFor s s.pxGeom.get!
  ({ s with cols, rows }.ensureVisible).prepareFrame

/-- Nanoseconds spent in each phase of one keystroke frame. -/
structure Phases where
  /-- The reducer (the tick and the key). -/
  update : Nat := 0
  /-- `State.prepareFrame`. -/
  prepare : Nat := 0
  /-- The hit map and the composed screen. -/
  screen : Nat := 0
  /-- The named targets. -/
  targets : Nat := 0
deriving Inhabited

/-- The sum of the phases. -/
def Phases.total (p : Phases) : Nat := p.update + p.prepare + p.screen + p.targets

/-- One keystroke frame of the GUI loop on `s` at clock `now` (its commands are not run: a task
the reducer asks for runs elsewhere): the new state and the phases' times. -/
def keyFrame (s : State) (now : Nat) (c : Char := 'x') : IO (State × Phases) := do
  let t0 ← IO.monoNanosNow
  let s ← IO.lazyPure fun _ => (update (update s (.tick now)).1 (.key (.char c) {})).1
  let t1 ← IO.monoNanosNow
  let s ← IO.lazyPure fun _ => s.prepareFrame
  let t2 ← IO.monoNanosNow
  let h := VM.Hit.Map.of s
  let scr ← IO.lazyPure fun _ => screenOf s h.l
  let k := scr.cells.size
  let t3 ← IO.monoNanosNow
  let n := h.lines.size + k % 1
  let t4 ← IO.monoNanosNow
  let ph : Phases :=
    { update := t1 - t0, prepare := t2 - t1, screen := t3 - t2, targets := t4 - t3 }
  return ({ s with nowMs := now + n % 1 }, ph)

/-- The median of `xs`. -/
def median (xs : Array Nat) : Nat :=
  let ys := xs.qsort (· < ·)
  ys.getD (ys.size / 2) 0

/-- The largest of `xs`. -/
def maxOf (xs : Array Nat) : Nat := xs.foldl max 0

/-- `k` keystrokes at `p`, 60 ms apart on the state's clock: each frame's phases. -/
def keys (s : State) (p : Pos) (k : Nat) : IO (Array Phases) := do
  let mut s := (s.setBuf (s.buf.setCursor p)).ensureVisible.prepareFrame
  let mut out := #[]
  let mut now := s.nowMs + 1000
  for _ in [0:k] do
    let (s', ph) ← keyFrame s now
    s := s'
    out := out.push ph
    now := now + 60
  return out

/-- A line of phase medians and the worst total (µs). -/
def report (label : String) (ps : Array Phases) : String :=
  let m (f : Phases → Nat) := median (ps.map f) / 1000
  s!"{label}: total median {m Phases.total} µs, max {maxOf (ps.map Phases.total) / 1000} µs \
    (update {m (·.update)}, prepare {m (·.prepare)}, screen {m (·.screen)}, \
    targets {m (·.targets)})"

/-- The positions of the checks: the line before the last, the first, the middle. -/
def places (s : State) : List (String × Pos) :=
  let last := s.buf.lines.size - 1
  [("end", ⟨last - 1, 0⟩), ("start", ⟨0, 0⟩), ("middle", ⟨last / 2, 3⟩)]

/-- Prints the phase table for the parity file and a small one. -/
def bench : IO Unit := do
  for n in [5000, 500000] do
    let s := bigState n
    for (w, p) in places s do
      IO.println (report s!"{n} lines, {w}" (← keys s p 20))

/-- `ok` of two tries of `measure` (the second only when the first is over its bound), with the
detail of the last. -/
def twice (measure : IO (Bool × String)) : IO (Bool × String) := do
  let (ok, d) ← measure
  if ok then return (ok, d)
  let (ok2, d2) ← measure
  return (ok2, s!"{d2} (first try: {d})")

/-- 1. The keystroke frames of the large file against the small file's, at each place. -/
def frameChecks (check : Check) : IO Unit := do
  let small := bigState 5000
  let big := bigState 500000
  for ((w, pb), (_, ps)) in (places big).zip (places small) do
    let (ok, d) ← twice do
      -- interleaved: the small file, the large file, the small file again
      let a ← keys small ps 12
      let b ← keys big pb 20
      let c ← keys small ps 12
      let sm := a ++ c
      let medS := median (sm.map Phases.total)
      let medB := median (b.map Phases.total)
      let maxB := maxOf (b.map Phases.total)
      let scrS := median (sm.map fun p => p.screen + p.targets)
      let scrB := median (b.map fun p => p.screen + p.targets)
      let prepB := median (b.map (·.prepare))
      let updS := maxOf (sm.map (·.update))
      let updB := maxOf (b.map (·.update))
      let d := s!"{report "500,001 lines" b}; {report "5,001 lines" sm}"
      return (medB ≤ 4 * medS && maxB ≤ 8 * medS && scrB ≤ 4 * scrS && prepB ≤ medS &&
        updB ≤ 8 * max updS 1000000, d)
    IO.println s!"large file keystrokes, {w}: {d}"
    check s!"large file: a keystroke at the {w} of 500,001 lines costs at most 4 × one in 5,001 \
      lines, no frame over 8 ×, the scrollbar and targets 4 ×, prepareFrame under one small \
      frame, the reducer's worst key 8 ×" ok d

/-- A shell on `st` after an edit (`changed`), dirty, with its recovery copy due at once. -/
def editedShell (st : State) : Shell :=
  { st := st.modifyDoc (fun d => { d with doc := { d.doc with dirty := true } }), changed := true }

/-- The median time (ns) of `act` over `n` runs. -/
def medianTime (n : Nat) (act : IO Unit) : IO Nat := do
  let mut ts := #[]
  for _ in [0:n] do
    let t0 ← IO.monoNanosNow
    act
    ts := ts.push ((← IO.monoNanosNow) - t0)
  return median ts

/-- 2. The shell's recovery work after an edit of a large tab. -/
def recoveryChecks (check : Check) : IO Unit := LeanTests.Support.withRtTempDir fun tmp => do
  let mk (n : Nat) : IO State := do
    let p := tmp / s!"big{n}.lean"
    IO.FS.writeFile p ""
    let s := bigState n
    return s.modifyDoc fun d => { d with doc := { d.doc with path := p } }
  let small ← mk 5000
  let big ← mk 500000
  -- the GUI's platform has no crash handler: nothing is serialized for one
  let (ok, d) ← twice do
    let tS ← medianTime 5 (discard <| afterTick {} {} (editedShell small))
    let tB ← medianTime 5 (discard <| afterTick {} {} (editedShell big))
    return (tB ≤ 4 * tS + 2000000, s!"after an edit: 500,001 lines {tB / 1000} µs, \
      5,001 lines {tS / 1000} µs")
  check "large file: after an edit the GUI shell does not serialize the buffer for a crash handler"
    ok d
  -- the recovery copy of a large tab is written by a task, with the tab's text
  let (ok, d) ← twice do
    let tS ← medianTime 3 (discard <| syncRecovery { editedShell small with recoverDue := some 0 } 1)
    waitRecoveryWrites
    -- (the second time: in the GUI the text is already shareable between threads, as the
    -- first task leaves it)
    discard <| syncRecovery { editedShell big with recoverDue := some 0 } 1
    waitRecoveryWrites
    let t0 ← IO.monoNanosNow
    discard <| syncRecovery { editedShell big with recoverDue := some 0 } 1
    let tB := (← IO.monoNanosNow) - t0
    waitRecoveryWrites
    return (tB ≤ 4 * tS + 2000000, s!"the copy due: 500,001 lines {tB / 1000} µs, \
      5,001 lines {tS / 1000} µs")
  let some rp ← Ideil.Project.Recovery.path? big.doc.path | check "recovery path" false ""; return
  let text ← Ideil.Rt.IO.readFile rp
  check "large file: its recovery copy is written by a task, with the tab's text"
    (ok && text == docDiskText big.cur) s!"{d}; copy {text.utf8ByteSize} bytes"
  -- a removal waits for a write in flight
  discard <| syncRecovery { editedShell big with recoverDue := some 0 } 1
  dropRecoveryOf big.doc.path
  let left ← Ideil.Rt.IO.fileExists rp
  check "large file: a removal of the copy waits for its write" (!left) ""
  -- the terminal: a large tab's crash-handler text from a task, a small one's at once
  let handed ← IO.mkRef (#[] : Array (String × Nat))
  let tui : Platform :=
    { keepsCrashText := true, setRecovery := fun p t => handed.modify (·.push (p, t.utf8ByteSize)) }
  let sh ← afterTick {} tui (editedShell big)
  let at0 ← handed.get
  let waited ← match sh.crashText with
    | some (t, _) => do discard <| IO.wait t; pure true
    | none => pure false
  let sh ← afterTick {} tui { sh with changed := false }
  let at1 ← handed.get
  let sh2 ← afterTick {} tui (editedShell small)
  let at2 ← handed.get
  check "large file: the terminal's crash-handler text of a large tab comes from a task"
    (at0.isEmpty && waited && at1.size == 1 &&
      at1[0]!.2 == (diskText big).utf8ByteSize && sh.crashText.isNone &&
      at2.size == 2 && at2[1]!.2 == (diskText small).utf8ByteSize && sh2.crashText.isNone)
    s!"{at0} {waited} {at1} {at2}"

/-- 3. Opening the large file: the load and the engine guard against reading the file. -/
def openChecks (check : Check) : IO Unit := LeanTests.Support.withRtTempDir fun tmp => do
  let p := tmp / "big500k.lean"
  IO.FS.writeFile p ("\n".intercalate (bigLines 500000).toList)
  let (ok, d) ← twice do
    let tR ← medianTime 3 (discard <| Ideil.Rt.IO.readFile p)
    let tL ← medianTime 3 (discard <| Document.load p)
    let tG ← medianTime 3 (discard <| EngineBridge.guardEngine "embedded" p)
    return (tL ≤ 4 * tR && tG ≤ 4 * tR, s!"read {tR / 1000} µs, load {tL / 1000} µs, \
      engine guard {tG / 1000} µs")
  IO.println s!"large file open: {d}"
  let (_, b) ← Document.load p
  check "large file: Document.load and the engine guard cost at most 4 × reading the file"
    (ok && b.lines.size == 500001) d

/-- 4. The outline task: `runJob` hands the scan to the task. -/
def outlineChecks (check : Check) : IO Unit := do
  let lines := bigLines 500000
  let (ok, d) ← twice do
    let t0 ← IO.monoNanosNow
    let syms ← IO.lazyPure fun _ => Outline.symbols .lean lines
    let t1 ← IO.monoNanosNow
    let sh ← runJob {} { st := State.ofDoc {} } (.leanOutline "/w/big.lean" 3 lines)
    let t2 ← IO.monoNanosNow
    let got ← match sh.jobs.back? with
      | some t => pure (match t.get with
          | .ok (.app (.leanOutline _ 3 ss)) => ss.size == syms.size
          | _ => false)
      | none => pure false
    return (got && 4 * (t2 - t1) ≤ t1 - t0, s!"scan {(t1 - t0) / 1000} µs, runJob \
      {(t2 - t1) / 1000} µs, {syms.size} symbols")
  check "large file: the outline task scans in the task, not while it is made" ok d

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  frameChecks check
  recoveryChecks check
  openChecks check
  outlineChecks check

end LargeFileKeys
