/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import LeanTests.PhysicalHistory
import LeanTests.LargeFileChrome
import LeanTests.LongLine
import LeanTests.Support.Events
import LeanTests.Support.SnapshotUndo

/-!
# Undo steps on very large documents

What an undo step costs where a whole-buffer snapshot would be dearest: the first key of a
step (a key after a cursor move) against the keys that continue it, on the file of 500,001
declarations (`LargeFileChrome.declState`) and on a line of 2,000,000 characters
(`LongLine.longState`).

`run`: the history of changes against the snapshot history it replaced
(`LeanTests.Support.SnapshotUndo`), over seeded random sequences of typing, Backspace, Delete,
line breaks, deleted ranges, cursor moves, undos and redos on small documents: every undo and redo
gives the same buffer (lines, cursor, goal column) or nothing in both; a planted fault (the change
recorded with one line too many kept at the start) is caught. And what the history holds: on a
document of 500,001 lines, 200 one-line steps are all kept and hold one line each (the snapshot
history kept three, each the whole file, within its line budget).

`IDEIL_UNDO_BENCH=1 ideil-gui-test` prints the table (`bench`).
-/

namespace UndoSteps

open Ideil.Core Ideil.UI
open LargeFileKeys (median Phases keyFrame)

/-- `rounds` undo steps of four typed characters each on `s`, each step opened by a cursor move
(Left, a frame of its own), 60 ms apart: the frames of the steps' first keys and of the other
keys. -/
def stepFrames (s : State) (rounds : Nat) :
    IO (Array LeanTests.Support.Span × Array LeanTests.Support.Span) := do
  let mut s := s
  let mut now := s.nowMs + 1000
  let mut first := #[]
  let mut rest := #[]
  for _ in [0:rounds] do
    let (s', _) ← LargeFileChrome.keyFrameOf s now .left
    s := s'
    now := now + 60
    for i in [0:4] do
      let (s', ph) ← keyFrame s now
      s := s'
      now := now + 60
      if i == 0 then first := first.push ph.total else rest := rest.push ph.total
  return (first, rest)

/-- An undo and a redo of a one-line step on a document of `n` lines, through the history only:
the time of each, as measured times (`LeanTests.Support.Stamp`), which the bench prints and never
compares, and whether the redo gave the edited lines back. -/
def undoRedoUs (n : Nat) :
    IO (LeanTests.Support.Span × LeanTests.Support.Span × Bool) := do
  let lines := (Array.range n).map fun i => s!"def f{i} : Nat := {i}"
  let b0 := (Buffer.ofLines lines).setCursor ⟨n / 2, 3⟩
  let b1 := b0.insertChar 'x'
  let u := ({} : Undo).recordGrouped b0 (LineDiff.of b0.lines b1.lines) b1.cur .typing 0
  let missing := (LeanTests.Support.Span.zero, LeanTests.Support.Span.zero, false)
  let t0 ← LeanTests.Support.Stamp.now
  let some (u, b) ← IO.lazyPure fun _ => u.undo b1 | return missing
  let _ := b.lines.size
  let t1 ← LeanTests.Support.Stamp.now
  let some (_, b2) ← IO.lazyPure fun _ => u.redo b | return missing
  let _ := b2.lines.size
  let t2 ← LeanTests.Support.Stamp.now
  return (t0.span t1, t1.span t2, sameLines b2.lines b1.lines)

/-- Prints the median and largest frame of a step's first key and of the other keys, on the
declarations file (line 250,000) and on the long line (its middle). -/
def bench : IO Unit := do
  let big := LargeFileKeys.at' (LargeFileChrome.declState 500000) ⟨250000, 5⟩
  let (f, r) ← stepFrames big 12
  LeanTests.Support.say
    note!"undo step, 500,001 lines: first key median {(median f).usText} µs (max \
    {(LargeFileKeys.maxOf f).usText}), other keys median {(median r).usText} µs (max \
    {(LargeFileKeys.maxOf r).usText})"
  let n := 2000000
  let long := LongLine.longState n ⟨0, n / 2⟩
  let (f, r) ← stepFrames long 12
  let (ud, rd, ok) ← undoRedoUs 500001
  LeanTests.Support.say note!"undo of a one-line step on 500,001 lines {ud.usText} µs, redo \
    {rd.usText} µs (redone: {ok})"
  LeanTests.Support.say
    note!"undo step, a 2,000,000-character line: first key median {(median f).usText} µs \
    (max {(LargeFileKeys.maxOf f).usText}), other keys median {(median r).usText} µs (max \
    {(LargeFileKeys.maxOf r).usText})"

/-- With `IDEIL_UNDO_BENCH=1`, prints `bench` and answers true (the test binary then stops). -/
def benchAsked : IO Bool := do
  if (← IO.getEnv "IDEIL_UNDO_BENCH") == some "1" then bench; return true
  return false

/-! ### Against the snapshot history -/

open LeanTests.Support (SnapshotUndo)

/-- A step of a linear congruential generator. -/
def next (x : UInt64) : UInt64 := x * 6364136223846793005 + 1442695040888963407

/-- A small number below `n` from the generator's state. -/
def pick (x : UInt64) (n : Nat) : Nat := ((x >>> 33) % (max n 1).toUInt64).toNat

/-- The state of a run: the buffer, both histories, the clock. -/
structure Run where
  /-- The buffer. -/
  buf : Buffer
  /-- The history of changes. -/
  new : Undo := {}
  /-- The snapshot history. -/
  old : SnapshotUndo := {}
  /-- The clock (ms). -/
  now : Nat := 0

/-- An edit as the editor makes one (`State.edit`): unchanged text records nothing; a change of
the line count is never grouped. `diff` is the change handed to the history of changes. -/
def editWith (diff : Array String → Array String → LineDiff) (r : Run) (f : Buffer → Buffer)
    (kind : EditKind) : Run :=
  let b := f r.buf
  let d := LineDiff.of r.buf.lines b.lines
  if d.pre == r.buf.lines.size && d.pre == b.lines.size then { r with buf := b } else
  let kind := if b.lineCount != r.buf.lineCount then .other else kind
  { r with buf := b, new := r.new.recordGrouped r.buf (diff r.buf.lines b.lines) b.cur kind r.now,
           old := r.old.recordGrouped r.buf b.cur kind r.now }

/-- The first difference between the two histories over a random sequence from `seed`, if any. -/
def runSeed (diff : Array String → Array String → LineDiff) (seed : Nat) : Option String :=
  Id.run do
  let mut x : UInt64 := seed.toUInt64 + 1
  let alpha := #["a", "b", " ", "\n", "é", "∀", "xy"]
  let mut text := ""
  for _ in [0:20] do
    x := next x
    text := text ++ alpha[pick x alpha.size]!
  let mut r : Run := { buf := Buffer.ofString text }
  for step in [0:120] do
    x := next x
    let op := pick x 10
    x := next x
    let a := pick x 1000
    r := { r with now := r.now + (if a % 7 == 0 then 1500 else 50) }
    match op with
    | 0 | 1 | 2 => r := editWith diff r (·.insertChar 'z') .typing
    | 3 => r := editWith diff r (·.backspace) .deleting
    | 4 => r := editWith diff r (·.delete) .deleting
    | 5 => r := editWith diff r (·.insertText "p\nq") .other
    | 6 =>
      let p : Pos := ⟨a % (r.buf.lineCount + 1), a % 5⟩
      r := editWith diff r (·.deleteRange p r.buf.cur) .other
    | 7 =>
      r := { r with buf := r.buf.setCursor ⟨a % (r.buf.lineCount + 1), a % 6⟩,
                    new := r.new.breakGroup, old := r.old.breakGroup }
    | 8 =>
      match r.new.undo r.buf, r.old.undo r.buf with
      | some (u, b), some (o, b') =>
        if b.lines != b'.lines || b.cursor != b'.cursor || b.goalCol != b'.goalCol then
          return some s!"seed {seed} step {step}: undo gave {repr b.lines} {repr b.cursor}, \
            the snapshots {repr b'.lines} {repr b'.cursor}"
        r := { r with buf := b, new := u, old := o }
      | none, none => pure ()
      | _, _ => return some s!"seed {seed} step {step}: undo in one history only"
    | _ =>
      match r.new.redo r.buf, r.old.redo r.buf with
      | some (u, b), some (o, b') =>
        if b.lines != b'.lines || b.cursor != b'.cursor || b.goalCol != b'.goalCol then
          return some s!"seed {seed} step {step}: redo gave {repr b.lines} {repr b.cursor}, \
            the snapshots {repr b'.lines} {repr b'.cursor}"
        r := { r with buf := b, new := u, old := o }
      | none, none => pure ()
      | _, _ => return some s!"seed {seed} step {step}: redo in one history only"
  return none

/-- A planted fault: the change recorded with one more line kept at the start than the edit
kept, when that still fits. -/
def faultyDiff (old new : Array String) : LineDiff :=
  let d := LineDiff.of old new
  if d.pre + 1 + d.suf ≤ min old.size new.size then { d with pre := d.pre + 1 } else d

/-- `steps` undo steps on a document of `n` lines, through the buffer and the history only (no
frame): a move, then a typed character, each step; the steps kept and the lines they hold. -/
def stepsOn (n steps : Nat) : Nat × Nat := Id.run do
  let lines := (Array.range n).map fun i => s!"def f{i} : Nat := {i}"
  let mut r : Run := { buf := (Buffer.ofLines lines).setCursor ⟨n / 2, 3⟩ }
  for i in [0:steps] do
    r := { r with buf := r.buf.setCursor ⟨n / 2 + i % 7, 3⟩, new := r.new.breakGroup,
                  now := r.now + 60 }
    let b := r.buf.insertChar 'x'
    r := { r with buf := b,
                  new := r.new.recordGrouped r.buf (LineDiff.of r.buf.lines b.lines) b.cur .typing
                    r.now }
  return (r.new.past.length, r.new.past.foldl (fun k st => k + st.lines) 0)

/-- `steps` steps as `stepsOn` makes them, recorded in the snapshot history instead: the snapshots
kept and the lines they hold. -/
def snapshotStepsOn (n steps : Nat) : Nat × Nat := Id.run do
  let lines := (Array.range n).map fun i => s!"def f{i} : Nat := {i}"
  let mut b := (Buffer.ofLines lines).setCursor ⟨n / 2, 3⟩
  let mut u : SnapshotUndo := {}
  for i in [0:steps] do
    b := b.setCursor ⟨n / 2 + i % 7, 3⟩
    u := u.breakGroup
    let b' := b.insertChar 'x'
    u := u.recordGrouped b b'.cur .typing (60 * i)
    b := b'
  return (u.past.length, u.past.foldl (fun k (x, _) => k + x.lineCount) 0)

/-- A multi-line paste, typing and two undos must trim the redo stack without a partial paste
or a change to the other tab. A save uses the tab's line endings. -/
private def historyBudget : Bool := Id.run do
  let doc : Document := { path := "a.txt", crlf := true, finalNewline := true }
  let a : EditorDoc := { undo := { lineBudget := 2 }, doc }
  let b : EditorDoc := { doc := { path := "b.txt" } }
  let s : State := { docs := #[a, b], cols := 100, rows := 30 }
  let keys := LeanTests.Support.keys
  let other := (keys (s.switchTab 1).1 [.paste "未保存"]).1
  let paste := (keys (other.switchTab 0).1 [.paste "α\nβ\n🎵", .char 'x']).1
  let back := (keys paste [.ctrl 'z', .ctrl 'z']).1
  let again := (keys back [.ctrl 'y', .ctrl 'y']).1
  let second := (again.switchTab 1).1
  return paste.undo.past.length == 2 && back.buf.lines == #[""] &&
    back.undo.future.map UndoStep.lines == [5] &&
    Document.encode again.buf again.doc.finalNewline again.doc.crlf == "α\r\nβ\r\n🎵\r\n" &&
    again.doc.dirty && second.doc.dirty && second.buf.lines == #["未保存"] &&
    (keys second [.ctrl 'z']).1.buf.lines == #[""]

/-- A change with a wider affected range extends the group. The group is indivisible even
when it costs more than the budget. Test exact fits and zero limits too. -/
private def historyLimits : Bool := Id.run do
  let b := Buffer.ofLines #["a", "b"]
  let d : LineDiff := ⟨0, 1⟩
  let first := ({ lineBudget := 2 } : Undo).record b d b.cur
  let typed := first.recordGrouped b d ⟨0, 1⟩ .typing 0
  let next := b.insertChar 'α'
  let extend := fun (u : Undo) => u.recordGrouped next d ⟨0, 2⟩ .typing 1
  let limited := extend { typed with limit := 1 }
  let light := extend { typed with lineBudget := 1 }
  let grouped := typed.recordGrouped next ⟨0, 0⟩ ⟨0, 2⟩ .typing 1
  let some (u, original) := grouped.undo (next.insertChar 'β') | return false
  let some (redo, restored) := u.redo original | return false
  let narrow := keepWithin 1000 1 typed.past
  let emptyStep := first.record b ⟨0, 2⟩ b.cur
  let large := ({ emptyStep with lineBudget := 1 } : Undo).record b ⟨0, 0⟩ b.cur
  return typed.past.map UndoStep.lines == [1, 1] && narrow.map UndoStep.lines == [1] &&
    (extend typed).past.map UndoStep.lines == [1, 1] &&
    limited.past.map UndoStep.lines == [1] && light.past.map UndoStep.lines == [1] &&
    (keepWithin 0 0 typed.past).map UndoStep.lines == [1] &&
    large.past.map UndoStep.lines == [2] && grouped.past.map UndoStep.lines == [3] &&
    original.lines == #["a", "b"] && restored.lines == #["αβa", "b"] &&
    redo.past.map UndoStep.lines == [3]

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : LeanTests.Support.Check) : IO Unit := do
  let failures := LeanTests.PhysicalHistory.faults ()
  check "paired text and physical line history" failures.isEmpty (reprStr failures)
  check "undo steps: paste and redo respect the line budget in each tab" historyBudget ""
  check "undo steps: a grouped edit stays whole within the line budget exception" historyLimits ""
  let bad := (List.range 300).filterMap (runSeed LineDiff.of)
  check "undo steps: every undo and redo gives the snapshot history's buffer (300 sequences)"
    bad.isEmpty s!"{bad.take 2}"
  let planted := (List.range 300).filterMap (runSeed faultyDiff)
  check "undo steps: a planted fault (a change kept one line too many) is caught"
    (!planted.isEmpty) s!"{planted.length}"
  -- what the history holds: 200 one-line steps on 500,001 lines
  let (k, held) := stepsOn 500001 200
  let (ks, heldS) := snapshotStepsOn 500001 200
  IO.println s!"undo steps: 200 steps on 500,001 lines: {k} steps holding {held} lines; the \
    snapshot history kept {ks} holding {heldS} lines"
  check "undo steps: 200 one-line steps on 500,001 lines are all kept, holding a line each \
    (the snapshot history kept 3, holding the whole file each)" (k == 200 && held == 200)
    s!"{k} steps, {held} lines; snapshots {ks}, {heldS} lines"
