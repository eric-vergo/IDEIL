/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Undo

/-!
# The undo history of whole-buffer snapshots

The history the editor kept before it kept changes (`Ideil.Core.Undo`): each step a whole-buffer
snapshot. Kept here as the reference the change history is checked against
(`LeanTests/UndoSteps.lean`): the same edits, undos and redos must give the same buffers.
-/

namespace LeanTests.Support

open Ideil.Core

/-- The undo history of a buffer: snapshots of earlier states (`past`), the states undone
(`future`), the size limits and the open edit group. -/
structure SnapshotUndo where
  /-- (buffer before an edit, cursor right after that edit), newest first. -/
  past : List (Buffer × Pos) := []
  /-- Snapshots undone, newest first; `redo` pops from here. Cleared by `record`. -/
  future : List Buffer := []
  /-- Maximum number of snapshots kept in `past`. -/
  limit : Nat := 1000
  /-- Maximum total line count over the snapshots in `past`: each snapshot holds its own
  array of line pointers (8 bytes a line), so 1000 snapshots of a 50k-line file would take
  400 MB. 2M lines is about 16 MB of arrays; a 5k-line file keeps 400 steps. The newest snapshot
  is always kept. -/
  lineBudget : Nat := 2000000
  /-- Open group: kind, time of the last edit (ms), cursor after it. -/
  group : Option (EditKind × Nat × Pos) := none
deriving Inhabited

/-- The longest prefix of `xs` (at most `limit` entries, at least one) whose line counts
sum to at most `budget`. -/
def keepSnapshots (limit budget : Nat) : List (Buffer × Pos) → List (Buffer × Pos)
  | [] => []
  | x :: rest => x :: go (limit - 1) (budget - min budget x.1.lineCount) rest
where
  go : Nat → Nat → List (Buffer × Pos) → List (Buffer × Pos)
    | 0, _, _ => []
    | _, _, [] => []
    | n + 1, b, y :: ys => if y.1.lineCount ≤ b then y :: go n (b - y.1.lineCount) ys else []

namespace SnapshotUndo

/-- Record `before` as the state preceding a new edit that leaves the cursor at
`after`; clears redo. -/
def record (u : SnapshotUndo) (before : Buffer) (after : Pos := before.cur) : SnapshotUndo :=
  { u with past := keepSnapshots u.limit u.lineBudget ((before, after) :: u.past), future := [] }

/-- Close the open group: the next edit gets its own step. -/
def breakGroup (u : SnapshotUndo) : SnapshotUndo := { u with group := none }

/-- `record` with grouping: the snapshot is skipped when the edit continues the open group
(`continues`); the group's "cursor after" moves to `after` so a redo lands after the whole
group. -/
def recordGrouped (u : SnapshotUndo) (before : Buffer) (after : Pos) (kind : EditKind)
    (nowMs : Nat) (gapMs : Nat := 1000) : SnapshotUndo :=
  let g := some (kind, nowMs, after)
  if Undo.continues u.group before.cur after kind nowMs gapMs then
    match u.past with
    | (b, _) :: rest => { u with past := (b, after) :: rest, future := [], group := g }
    | [] => { u.record before after with group := g }
  else
    { u.record before after with group := if kind == .other then none else g }

/-- Undo: returns the restored buffer, given the current one. -/
def undo (u : SnapshotUndo) (current : Buffer) : Option (SnapshotUndo × Buffer) :=
  match u.past with
  | [] => none
  | (b, after) :: rest =>
    some ({ u with past := rest, future := current.setCursor after :: u.future, group := none }, b)

/-- Redo: returns the restored buffer, given the current one, or `none` when nothing was undone. -/
def redo (u : SnapshotUndo) (current : Buffer) : Option (SnapshotUndo × Buffer) :=
  match u.future with
  | [] => none
  | b :: rest =>
    some ({ u with past := (current, b.cur) :: u.past, future := rest, group := none }, b)

end SnapshotUndo


end LeanTests.Support
