/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Undo/redo

A stack of whole-buffer snapshots. Snapshots share their line strings, so a snapshot costs one
pointer array copy on the next edit (see `docs/decisions/WP-01-undo-snapshots.md`).

Each `past` entry also keeps the cursor right after the edit it precedes, so a redo puts the cursor
after the redone edit, not where it was when undo was pressed.
-/

namespace Ideil.Core

/-- What an edit did, for grouping consecutive edits into one undo step. -/
inductive EditKind
  /-- Inserting characters; consecutive typing at adjacent columns forms one step. -/
  | typing
  /-- Deleting characters; consecutive deletes at the same or adjacent columns form one step. -/
  | deleting
  /-- Any other edit; never grouped. -/
  | other
deriving Repr, BEq, Inhabited

/-- The undo history of a buffer: snapshots of earlier states (`past`), the states undone
(`future`), the size limits and the open edit group. -/
structure Undo where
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
def keepWithin (limit budget : Nat) : List (Buffer × Pos) → List (Buffer × Pos)
  | [] => []
  | x :: rest => x :: go (limit - 1) (budget - min budget x.1.lineCount) rest
where
  go : Nat → Nat → List (Buffer × Pos) → List (Buffer × Pos)
    | 0, _, _ => []
    | _, _, [] => []
    | n + 1, b, y :: ys => if y.1.lineCount ≤ b then y :: go n (b - y.1.lineCount) ys else []

namespace Undo

/-- Record `before` as the state preceding a new edit that leaves the cursor at
`after`; clears redo. -/
def record (u : Undo) (before : Buffer) (after : Pos := before.cur) : Undo :=
  { u with past := keepWithin u.limit u.lineBudget ((before, after) :: u.past), future := [] }

/-- Close the open group: the next edit gets its own undo step. -/
def breakGroup (u : Undo) : Undo := { u with group := none }

/-- Whether an edit of `kind` that moved the cursor from `prev` to `after` continues the open
group: same kind, within `gapMs` of the last edit, contiguous on one line (typing: one column
right; deleting: one column left or unchanged). `other` edits never group. -/
def continues (g : Option (EditKind × Nat × Pos)) (before : Pos) (after : Pos) (kind : EditKind)
    (nowMs gapMs : Nat) : Bool :=
  match g with
  | some (k, t, prev) =>
    k == kind && kind != .other && nowMs < t + gapMs && prev == before &&
    after.line == before.line &&
    (match kind with
     | .typing => after.col == before.col + 1
     | .deleting => after.col + 1 == before.col || after.col == before.col
     | .other => false)
  | none => false

/-- `record` with grouping: the snapshot is skipped when the edit continues the open group
(`continues`); the group's "cursor after" moves to `after` so a redo lands after the whole
group. -/
def recordGrouped (u : Undo) (before : Buffer) (after : Pos) (kind : EditKind)
    (nowMs : Nat) (gapMs : Nat := 1000) : Undo :=
  let g := some (kind, nowMs, after)
  if continues u.group before.cur after kind nowMs gapMs then
    match u.past with
    | (b, _) :: rest => { u with past := (b, after) :: rest, future := [], group := g }
    | [] => { u.record before after with group := g }
  else
    { u.record before after with group := if kind == .other then none else g }

/-- Undo: returns the restored buffer, given the current one. -/
def undo (u : Undo) (current : Buffer) : Option (Undo × Buffer) :=
  match u.past with
  | [] => none
  | (b, after) :: rest =>
    some ({ u with past := rest, future := current.setCursor after :: u.future, group := none }, b)

/-- Redo: returns the restored buffer, given the current one, or `none` when nothing was undone. -/
def redo (u : Undo) (current : Buffer) : Option (Undo × Buffer) :=
  match u.future with
  | [] => none
  | b :: rest =>
    some ({ u with past := (current, b.cur) :: u.past, future := rest, group := none }, b)

end Undo

end Ideil.Core
