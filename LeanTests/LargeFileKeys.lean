/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Loop
import LeanTests.V1Pixel
import LeanTests.Support

/-!
# Keystrokes in a very large file

The Lean side of a keystroke frame (the reducer, `prepareFrame`, the composed screen and the
named targets) in a file of `n` comment lines, at its end, its start and its middle, measured
phase by phase on the pixel GUI state with the VS Code chrome on (the parity runner's M6 file,
`scripts/parity.sh`).
-/

namespace LargeFileKeys

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The parity runner's file: `n` comment lines and a theorem. -/
def bigLines (n : Nat) : Array String :=
  (Array.range n).map (fun i => s!"-- line {i + 1}") ++ #["theorem t : 1 + 1 = 2 := rfl", ""]

/-- The pixel GUI state (1440 × 900 pt, chrome on) on one Lean tab of `n` lines, drawn once. -/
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

/-- One keystroke frame of the GUI loop on `s` at clock `now`: the phases' times. -/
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
  let worst := (ps.map Phases.total).foldl max 0 / 1000
  s!"{label}: total median {m Phases.total} µs, max {worst} µs (update {m (·.update)}, \
    prepare {m (·.prepare)}, screen {m (·.screen)}, targets {m (·.targets)})"

/-- Prints the phase table for the parity file and a small one. -/
def bench : IO Unit := do
  if let some f ← IO.getEnv "FX2_OPEN" then
    for _ in [0:((← IO.getEnv "FX2_N").bind String.toNat?).getD 3] do
      let t0 ← IO.monoNanosNow
      let raw ← Ideil.Rt.IO.readFile f
      let t1 ← IO.monoNanosNow
      let crlf ← IO.lazyPure fun _ => Document.detectCrlf raw
      let t2 ← IO.monoNanosNow
      let (b, nl) ← IO.lazyPure fun _ => Document.parse (Document.toLf crlf raw)
      let t3 ← IO.monoNanosNow
      let (doc, buf) ← Document.load f
      let t4 ← IO.monoNanosNow
      let s0 := V1Pixel.guiPx 1440 900 (m := { icons := true })
      let s0 := { (s0.withChrome (some "on")) with mathPreview := true, mathRender := true }
      let s ← IO.lazyPure fun _ => (s0.openDoc ({ buf, doc } : EditorDoc).withLang).ensureVisible
      let t5 ← IO.monoNanosNow
      let s ← IO.lazyPure fun _ => (update s (.tick 1000)).1
      let t6 ← IO.monoNanosNow
      let s ← IO.lazyPure fun _ => s.prepareFrame
      let t7 ← IO.monoNanosNow
      let h := VM.Hit.Map.of s
      let scr ← IO.lazyPure fun _ => screenOf s h.l
      let n := h.lines.size + scr.cells.size
      let t8 ← IO.monoNanosNow
      let scr2 ← IO.lazyPure fun _ => screenOf s h.l
      let t9 ← IO.monoNanosNow
      let s1 := { s with docs := #[s.cur], active := 0 }
      let h1 := VM.Hit.Map.of s1
      let scr3 ← IO.lazyPure fun _ => screenOf s1 h1.l
      let t10 ← IO.monoNanosNow
      IO.println s!"again {(t9 - t8) / 1000} µs, one tab {(t10 - t9) / 1000} µs {scr2.cells.size + scr3.cells.size}"
      IO.println s!"open: read {(t1 - t0) / 1000} µs, crlf {(t2 - t1) / 1000}, parse {(t3 - t2) / 1000}         ({b.lines.size} {nl}), load {(t4 - t3) / 1000}, openDoc {(t5 - t4) / 1000},         update {(t6 - t5) / 1000}, prepare {(t7 - t6) / 1000}, screen {(t8 - t7) / 1000} ({n % 1})"
    return
  if (← IO.getEnv "FX2_REC") == some "1" then
    let s := bigState 500000
    for _ in [0:3] do
      let t0 ← IO.monoNanosNow
      let txt ← IO.lazyPure fun _ => docDiskText s.cur
      let t1 ← IO.monoNanosNow
      Ideil.Project.Recovery.write "/tmp/fx2-prof/rec/copy.lean" txt
      let t2 ← IO.monoNanosNow
      IO.println s!"diskText {(t1 - t0) / 1000} µs ({txt.utf8ByteSize} bytes), write {(t2 - t1) / 1000} µs"
    return
  if let some k := (← IO.getEnv "FX2_KEYS").bind String.toNat? then
    let s := bigState 500000
    let at_ := if (← IO.getEnv "FX2_AT") == some "start" then ⟨0, 0⟩ else ⟨s.buf.lines.size - 2, 0⟩
    let ps ← keys s at_ k
    IO.println (report "500000 lines, end" ps)
    IO.println s!"{ps.map (·.total / 1000)}"
    return
  for n in [5000, 500000] do
    let s := bigState n
    let last := s.buf.lines.size - 1
    IO.println (report s!"{n} lines, end" (← keys s ⟨last - 1, 0⟩ 20))
    IO.println (report s!"{n} lines, start" (← keys s ⟨0, 0⟩ 20))
    IO.println (report s!"{n} lines, middle" (← keys s ⟨last / 2, 3⟩ 20))

/-- Runs the checks of this module, reporting each through `check`. -/
def run (_check : Check) : IO Unit := do
  if (← IO.getEnv "FX2_BENCH") == some "1" then bench

end LargeFileKeys
