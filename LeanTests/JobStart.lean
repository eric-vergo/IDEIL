/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge
import LeanTests.LargeFileKeys
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# The frame that starts a background job

A job started as a task must do its work in the task: a pure value written into the task's action
(`IO.asTask do return f x`, or `let y := f x` before the task is made) is computed by the frame that
starts it, on the main thread. The three heaviest jobs the app starts on a large tab, each started
on a tab of 5,001 and of 500,001 lines, compiled:

* `engineSend`: the engine's update after an edit (`EngineBridge.poll` once the edits paused), which
  sends the document's whole text (`EngineBridge.stateTextLater`, made in the op's task).
* `lexAheadStart`: the lexer's catch-up of a large file (`runJob` of `AppJob.lexAhead`).
* `recoveryStart`: the recovery copy of an edited tab (`writeRecoveryLater`).

`timing` (a timing unit) checks that each starting frame stays within the frame budget and costs a
small part of the job's own work, and that each job's answer is the whole one.
-/

namespace JobStart

open Ideil.Core Ideil.UI
open LeanTests.Support (Check)
open LargeFileKeys (bigLines medianTime median)

/-- The frame budget a starting frame keeps (ns): 8 ms. -/
def budgetNs : Nat := 8000000

/-- An engine that records the length of every text it is sent; idle, no messages. -/
def recorder (sent : IO.Ref (Array Nat)) : Ideil.Engine.Engine where
  openDoc _ t := sent.modify (·.push t.length)
  update _ t := sent.modify (·.push t.length)
  status := pure { busy := false, progressLine := none, lastError := none, label := "stub",
                   finished := some 0 }
  diagnostics := pure #[]
  goalsAt _ := pure none
  waitIdle _ := pure true
  restart := pure ()
  shutdown := pure ()

/-- The path of the tabs of this module. -/
def path : System.FilePath := "/w/job-start.lean"

/-- A Lean tab of `n` lines (`LargeFileKeys.bigLines`) on `path`, in a 160 × 40 terminal. -/
def tabOf (n : Nat) : State :=
  let d : EditorDoc :=
    ({ buf := Buffer.ofLines (bigLines n), doc := { path } } : EditorDoc).withLang
  State.ofDoc d 160 40

/-- Waits (real time, 5 s at most) until the bridge has no op in flight. -/
def settle (br : EngineBridge.Bridge) : IO Unit := do
  for _ in [0:5000] do
    if !(← br.sh.opBusy.get) then return
    IO.sleep 1

/-- The time (ns) of `EngineBridge.poll` on the tab of `n` lines with an edit waiting to be sent
(`pending`, its debounce over) less that of the same poll with nothing to send, the median of 5;
and whether every send gave the engine the whole text. -/
def sendCost (n : Nat) : IO (Nat × Bool) := do
  let s := tabOf n
  let want := (EngineBridge.stateText s).length
  let sent ← IO.mkRef #[]
  let br ← EngineBridge.new { kind := .supervised } path
  br.sh.engine.set (some (recorder sent))
  br.loc.modify fun l => { l with noEngine := false, wasBusy := false, autoShow? := some false }
  let mut withSend := #[]
  let mut idle := #[]
  for _ in [0:5] do
    br.loc.modify fun l => { l with pending := true, lastEditMs := 0 }
    let t0 ← IO.monoNanosNow
    let _ ← EngineBridge.poll br s
    let t1 ← IO.monoNanosNow
    settle br
    let t2 ← IO.monoNanosNow
    let _ ← EngineBridge.poll br s
    let t3 ← IO.monoNanosNow
    settle br
    withSend := withSend.push (t1 - t0)
    idle := idle.push (t3 - t2)
  let got ← sent.get
  return (median withSend - min (median withSend) (median idle),
    got.size == 5 && got.all (· == want))

/-- 1. The engine's update after an edit: the frame that starts it does not make the text. -/
def engineSend (check : Check) : IO Unit := do
  -- what the starting frame made before the text moved into the task (`n` read at run time, so
  -- the tab is not a constant made once)
  let n ← IO.lazyPure fun _ => 500001 + (bigLines 0).size % 1
  let tab ← IO.lazyPure fun _ => tabOf n
  let m ← LeanTests.Support.measureTwice do
    let text ← medianTime 3 (discard <| IO.lazyPure fun _ => EngineBridge.stateText tab)
    let (small, okS) ← sendCost 5001
    let (big, okB) ← sendCost 500001
    return { bounds := #[
               ("job start: the engine's update after an edit starts within the frame budget on \
                 500,001 lines (the text is made in the task)", big, budgetNs),
               ("job start: the engine's update on 500,001 lines starts in at most 4 × the time \
                 on 5,001 lines", big, 4 * small + 2000000)]
             states := #[("job start: the engine's update after an edit sends the whole text",
               okS && okB)]
             detail := s!"the send's start: {small / 1000} µs (5,001 lines), {big / 1000} µs \
               (500,001 lines); the text it sends, made by the task (the starting frame's work \
               before): {text / 1000} µs; whole texts sent: {okS && okB}" }
  IO.println s!"job start, the engine's update: {m.detail}"
  m.report check

/-- 2. The lexer's catch-up: `runJob` hands the lexing to the task. -/
def lexAheadStart (check : Check) : IO Unit := do
  let lines := bigLines 500000
  let seed : LexAhead.Seed :=
    { hl := Ideil.UI.HighlightCache.forLang .lean, math := {}, kind := .none, lines, gen := 1,
      job := 1 }
  let m ← LeanTests.Support.measureTwice do
    let t0 ← IO.monoNanosNow
    let a ← IO.lazyPure fun _ => LexAhead.run seed
    let t1 ← IO.monoNanosNow
    let sh ← runJob {} { st := State.ofDoc {} } (.lexAhead path seed)
    let t2 ← IO.monoNanosNow
    let got ← match sh.jobs.back? with
      | some t => pure (match t.get with
          | .ok (.app (.lexAhead _ b)) => b.gen == a.gen && b.work == a.work
          | _ => false)
      | none => pure false
    return { bounds := #[
               ("job start: the lexer's catch-up of 500,001 lines lexes in its task, not while it \
                 is made", 4 * (t2 - t1), t1 - t0),
               ("job start: the lexer's catch-up of 500,001 lines starts within the frame budget",
                 t2 - t1, budgetNs)]
             states := #[("job start: the lexer's catch-up task gives the lexing's result", got)]
             detail := s!"the catch-up {(t1 - t0) / 1000} µs, runJob {(t2 - t1) / 1000} µs" }
  IO.println s!"job start, the lexer's catch-up: {m.detail}"
  m.report check

/-- 3. The recovery copy: `writeRecoveryLater` serializes the tab in the task. -/
def recoveryStart (check : Check) : IO Unit :=
  LeanTests.Support.withRtTempDir fun dir => do
    let d : EditorDoc := (tabOf 500001).cur
    let m ← LeanTests.Support.measureTwice do
      let t0 ← IO.monoNanosNow
      let text ← IO.lazyPure fun _ => docDiskText d
      let t1 ← IO.monoNanosNow
      let p := dir / s!"copy-{t1}.ideil-recovery"
      writeRecoveryLater p d
      let t2 ← IO.monoNanosNow
      waitRecoveryWrites
      -- written, or too large to keep: either way the task did the work
      let written := ((← copyOutcomes.get)[p.toString]?).isSome
      return { bounds := #[
                 ("job start: the recovery copy of 500,001 lines is serialized in its task",
                   4 * (t2 - t1), t1 - t0 + text.length % 1),
                 ("job start: the recovery copy of 500,001 lines starts within the frame budget",
                   t2 - t1, budgetNs)]
               states := #[("job start: the recovery copy's task ends with an outcome", written)]
               detail := s!"the serialization {(t1 - t0) / 1000} µs, writeRecoveryLater \
                 {(t2 - t1) / 1000} µs" }
    IO.println s!"job start, the recovery copy: {m.detail}"
    m.report check

/-- The three starting frames (a timing unit: each bounds a measured time). -/
def timing (check : Check) : IO Unit := do
  engineSend check
  lexAheadStart check
  recoveryStart check

end JobStart
