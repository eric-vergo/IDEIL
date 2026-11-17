/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Loop
import Ideil.UI.EngineBridge
import LeanTests.PixelChromeBase
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# Keystrokes in a very large file

The Lean side of a keystroke in a file of 500,001 lines (the parity runner's large file,
`scripts/parity.sh`), at its end, its start and its middle, on the pixel GUI state with the VS Code
chrome and the math preview on: the reducer, `prepareFrame`, the composed screen and the named
targets, phase by phase. Every bound compares the large file with the same work on a file of
5,001 lines measured in the same run (interleaved), by a generous factor, so that a loaded machine
slows both alike; a check over its bound is measured up to twice more before it fails.

1. The keystroke frame: its median at most 4 × the small file's; at most two more slow frames
   (over 10 × the small file's median) than the small file had (the syntactic outline of the
   whole file, every 250 ms, made a frame in five ten times slower; a stall of a loaded machine
   hits both files alike); the screen and the targets at most 4 × the small file's (the scrollbar
   added up the math block rows of every line, four times a frame); `prepareFrame` under the
   small file's whole frame (the per-line caches compared and copied every line).
2. The shell after an edit: without a crash handler (the GUI) the buffer is not serialized for one;
   the recovery copy of a large tab and the terminal's crash-handler text come from tasks, with
   the right text, and a removal waits for a write in flight.
3. The open: `Document.load` at most 4 × reading the file, the engine guard at most 4 × reading it;
   the guard of an opened tab, on its own lines, under a tenth of reading it (no second read);
   telling the engine bridge of an edit keeps the next edit from copying the tab's lines.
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
  let s := PixelChromeBase.guiPx 1440 900 (m := { icons := true })
  let d : EditorDoc :=
    ({ buf := Buffer.ofLines (bigLines n), doc := { path := "/w/big.lean" } } : EditorDoc).withLang
  let s := { s with docs := #[d], active := 0, mathPreview := State.mathPreviewDefault }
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

/-- The 90th percentile of `xs` (a frame in five slower shows; one stall of a loaded machine does
not). -/
def p90 (xs : Array Nat) : Nat :=
  let ys := xs.qsort (· < ·)
  ys.getD (ys.size * 9 / 10) 0

/-- `s` with the caret at `p`, scrolled to it and drawn once (the lines down to it lexed). -/
def at' (s : State) (p : Pos) : State := (s.setBuf (s.buf.setCursor p)).ensureVisible.prepareFrame

/-- `k` keystrokes on `s` (placed with `at'`), 60 ms apart on the state's clock: each frame's
phases. -/
def keysOn (s : State) (k : Nat) : IO (Array Phases) := do
  let mut s := s
  let mut out := #[]
  let mut now := s.nowMs + 1000
  for _ in [0:k] do
    let (s', ph) ← keyFrame s now
    s := s'
    out := out.push ph
    now := now + 60
  return out

/-- `k` keystrokes at `p`. -/
def keys (s : State) (p : Pos) (k : Nat) : IO (Array Phases) := keysOn (at' s p) k

/-- A line of phase medians and the worst total (µs). -/
def report (label : String) (ps : Array Phases) : String :=
  let m (f : Phases → Nat) := median (ps.map f) / 1000
  s!"{label}: total median {m Phases.total} µs, p90 {p90 (ps.map Phases.total) / 1000} µs, \
    max {maxOf (ps.map Phases.total) / 1000} µs \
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

/-- What one place's keystrokes give: whether each bound holds (the median frame, the worst
frame, the screen and targets, `prepareFrame`), and the numbers. -/
structure FrameResult where
  /-- The median frame at most 4 × the small file's. -/
  median : Bool
  /-- At most two more slow frames (over 10 × the small file's median) than the small file had. -/
  worst : Bool
  /-- The screen and the targets at most 4 × the small file's. -/
  screen : Bool
  /-- `prepareFrame` under the small file's median frame. -/
  prepare : Bool
  /-- The phase tables. -/
  detail : String

/-- The keystrokes of the large file `big` at `pb` against those of the small file at `ps`,
interleaved (the small file, the large file, the small file again). -/
def measureFrames (small big : State) : IO FrameResult := do
  let a ← keysOn small 12
  let b ← keysOn big 20
  let c ← keysOn small 12
  let sm := a ++ c
  let medS := median (sm.map Phases.total)
  let scrS := median (sm.map fun p => p.screen + p.targets)
  -- slow frames: the outline scanned in the frame made one in five (four of twenty) slow; a stall
  -- of a loaded machine hits both files alike
  let slow (ps : Array Phases) : Nat := (ps.filter (·.total > 10 * medS)).size
  return { median := median (b.map Phases.total) ≤ 4 * medS
           worst := slow b ≤ slow sm + 2
           screen := median (b.map fun p => p.screen + p.targets) ≤ 4 * scrS
           prepare := median (b.map (·.prepare)) ≤ medS
           detail := s!"{report "500,001 lines" b}; {report "5,001 lines" sm}" }

/-- 1. The keystroke frames of the large file against the small file's, at each place (a place
whose numbers miss a bound is measured up to twice more). -/
def frameChecks (check : Check) (small big : State) : IO Unit := do
  let mut rs : Array (String × FrameResult) := #[]
  for ((w, pb), (_, ps)) in (places big).zip (places small) do
    let ok (r : FrameResult) := r.median && r.worst && r.screen && r.prepare
    -- placed once (the lines down to the caret lexed), so a try costs only its keys
    let (sp, bp) := (at' small ps, at' big pb)
    let mut r ← measureFrames sp bp
    for _ in [0:2] do
      if ok r then break
      let r2 ← measureFrames sp bp
      r := { r2 with detail := s!"{r2.detail} (an earlier try: {r.detail})" }
    IO.println s!"large file keystrokes, {w}: {r.detail}"
    rs := rs.push (w, r)
  let misses (f : FrameResult → Bool) : String :=
    "; ".intercalate (rs.toList.filterMap fun (w, r) =>
      if f r then none else some s!"{w}: {r.detail}")
  check "large file: a keystroke frame in 500,001 lines (end, start, middle) at most 4 × one in \
    5,001 lines" (rs.all (·.2.median)) (misses (·.median))
  check "large file: no run of slow keystroke frames in 500,001 lines (over 10 × a 5,001-line \
    frame: the outline is not scanned in the frame)" (rs.all (·.2.worst)) (misses (·.worst))
  check "large file: the screen and targets (the scrollbar's block rows) at most 4 × the small \
    file's" (rs.all (·.2.screen)) (misses (·.screen))
  check "large file: prepareFrame (the per-line caches) under a whole 5,001-line frame"
    (rs.all (·.2.prepare)) (misses (·.prepare))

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
def recoveryChecks (check : Check) (small0 big0 : State) : IO Unit :=
    LeanTests.Support.withRtTempDir fun tmp => do
  let mk (n : Nat) (s : State) : IO State := do
    let p := tmp / s!"big{n}.lean"
    IO.FS.writeFile p ""
    return s.modifyDoc fun d => { d with doc := { d.doc with path := p } }
  let small ← mk 5000 small0
  let big ← mk 500000 big0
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
    let tS ← medianTime 3
      (discard <| syncRecovery { editedShell small with recoverDue := some 0 } 1)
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
  let text := ((Backup.decode (← Ideil.Rt.IO.readBytes rp)).toOption.map (·.text)).getD ""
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
    { keepsCrashText := true, setRecovery := fun p t =>
        -- the copy's text (the handler gets the whole copy, its header first)
        handed.modify (·.push (p, ((Backup.ofText t).toOption.map (·.text.utf8ByteSize)).getD 0)) }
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
  -- a tab's open guards its own lines: no second read of the file
  let (ok, d) ← twice do
    let tR ← medianTime 3 (discard <| Ideil.Rt.IO.readFile p)
    let tG ← medianTime 3 (discard <| EngineBridge.guardEngine "embedded" p (lines? := b.lines))
    return (10 * tG ≤ tR, s!"read {tR / 1000} µs, guard of the tab's lines {tG / 1000} µs")
  let (name, msg) ← EngineBridge.guardEngine "embedded" p (lines? := b.lines)
  let (name0, msg0) ← EngineBridge.guardEngine "embedded" p
  IO.println s!"large file guard: {d}"
  check "large file: the engine guard of an opened tab costs under a tenth of reading the file, \
    with the same verdict" (ok && name == name0 && msg == msg0) s!"{d}; {msg} / {msg0}"
  -- an edit is only marked for the engine, so the tab's lines are not shared with the bridge
  let br ← EngineBridge.new {} p
  let st := (bigState 500000).modifyDoc fun d => { d with doc := { d.doc with path := p } }
  let (ok, d) ← twice do
    let edits (s0 : State) (withBridge : Bool) : IO Nat := do
      let mut s := s0
      let t0 ← IO.monoNanosNow
      for _ in [0:20] do
        -- (in place, as the reducer edits: the tab's buffer taken out of the state)
        s := s.modifyDoc fun d => { d with buf := d.buf.insertChar 'x' }
        if withBridge then EngineBridge.onDocChanged br s
      let s' ← IO.lazyPure fun _ => s
      return (← IO.monoNanosNow) - t0 + s'.buf.lines.size % 1
    let tA ← edits st false
    let tB ← edits st true
    return (tB ≤ 2 * tA + 2000000, s!"20 edits {tA / 1000} µs alone, {tB / 1000} µs with the \
      bridge told of each")
  IO.println s!"large file edits and the bridge: {d}"
  check "large file: telling the engine bridge of an edit does not make the next edit copy the \
    tab's lines" (ok && (← br.loc.get).pending) d

/-- 4. The outline task: `runJob` hands the scan to the task. -/
def outlineChecks (check : Check) : IO Unit := do
  let lines := bigLines 500000
  let (ok, d) ← twice do
    let t0 ← IO.monoNanosNow
    let syms ← IO.lazyPure fun _ => Outline.symbols .lean lines
    let t1 ← IO.monoNanosNow
    let sh ← runJob {} { st := State.ofDoc {} } (.leanOutline "/w/big.lean" 3 1 lines)
    let t2 ← IO.monoNanosNow
    let got ← match sh.jobs.back? with
      | some t => pure (match t.get with
          | .ok (.app (.leanOutline _ 3 1 ss)) => ss.size == syms.size
          | _ => false)
      | none => pure false
    return (got && 4 * (t2 - t1) ≤ t1 - t0, s!"scan {(t1 - t0) / 1000} µs, runJob \
      {(t2 - t1) / 1000} µs, {syms.size} symbols")
  check "large file: the outline task scans in the task, not while it is made" ok d

/-- Runs the checks of this module, reporting each through `check`. Each bounds a measured time
against the small file's, so the module is one timing unit (the timing stage of `scripts/qa.sh`
runs it). -/
def timing (check : Check) : IO Unit := do
  let t0 ← IO.monoMsNow
  let (small, big) := (bigState 5000, bigState 500000)
  frameChecks check small big
  recoveryChecks check small big
  openChecks check
  outlineChecks check
  IO.println s!"large file checks: {(← IO.monoMsNow) - t0} ms"

end LargeFileKeys
