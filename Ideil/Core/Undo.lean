import Ideil.Core.Buffer

/-!
# Undo/redo

A stack of whole-buffer snapshots. Snapshots share their line strings, so a
snapshot costs one pointer array copy on the next edit (see
`docs/decisions/WP-01-undo-snapshots.md`).

Each `past` entry also keeps the cursor right after the edit it precedes, so a
redo puts the cursor after the redone edit, not where it was when undo was
pressed (QA1-16, WP-08).
-/

namespace Ideil.Core

structure Undo where
  /-- (buffer before an edit, cursor right after that edit), newest first. -/
  past : List (Buffer × Pos) := []
  future : List Buffer := []
  /-- Maximum number of snapshots kept in `past`. -/
  limit : Nat := 1000
  /-- Maximum total line count over the snapshots in `past`: each snapshot holds its own
  array of line pointers (8 bytes a line), so 1000 snapshots of a 50k-line file were
  400 MB (QA2-06). 2M lines is about 16 MB of arrays; a 5k-line file keeps 400 steps. The
  newest snapshot is always kept. -/
  lineBudget : Nat := 2000000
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

/-- Undo: returns the restored buffer, given the current one. -/
def undo (u : Undo) (current : Buffer) : Option (Undo × Buffer) :=
  match u.past with
  | [] => none
  | (b, after) :: rest =>
    some ({ u with past := rest, future := current.setCursor after :: u.future }, b)

def redo (u : Undo) (current : Buffer) : Option (Undo × Buffer) :=
  match u.future with
  | [] => none
  | b :: rest => some ({ u with past := (current, b.cur) :: u.past, future := rest }, b)

end Undo

end Ideil.Core
