/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.Buffer
import Ideil.Core.LineDiff
import Ideil.Core.Separators

/-!
# Undo and redo

The history is a stack of steps. Each step is the change that takes the lines after an edit back to
the lines before it, with the cursor to give back. The change (`LineChange`) holds the lines kept at
the start and at the end, and the lines between them. It holds only the lines that the edit
replaced. Thus, a step costs the same as the edit to record. The line array of the buffer is not
shared with the history, so the next edit updates it in place (see `docs/design/editor-buffer.md`).

Each step also keeps the cursor directly after the edit that it undoes. Thus, a redo puts the cursor
after the edit that it does again, not where the cursor was when undo was pressed.
-/

namespace Ideil.Core

/-- What an edit did. The history uses this to put consecutive edits into one undo step. -/
inductive EditKind
  /-- Characters were inserted. Consecutive typed characters at adjacent columns make one step. -/
  | typing
  /-- Characters were deleted. Consecutive deletes at the same or adjacent columns make one step. -/
  | deleting
  /-- A different edit. It is never put in a group. -/
  | other
deriving Repr, BEq, Inhabited

/-- A change of a document's lines: the first `pre` and the last `suf` lines are kept and `mid`
is put between them. -/
structure LineChange where
  /-- The lines kept at the start. -/
  pre : Nat
  /-- The lines kept at the end. -/
  suf : Nat
  /-- The lines put between them. -/
  mid : Array String
deriving Inhabited

namespace LineChange

/-- The lines that `c` keeps at the start and at the end of `ls`. These are `pre`, then `suf`, each
cut to what `ls` still has. -/
def kept (c : LineChange) (ls : Array String) : Nat × Nat :=
  let p := min c.pre ls.size
  (p, min c.suf (ls.size - p))

/-- `ls` with the change made: its kept lines at the two ends, and `mid` between them. A change of
one line by one line (the step of a typed character) is one `set!` of the array, not a new build.
This is one copy when the array is shared, and no copy when it is not. -/
def apply (c : LineChange) (ls : Array String) : Array String :=
  let (p, s) := c.kept ls
  if c.mid.size == 1 && ls.size - s == p + 1 then ls.set! p c.mid[0]!
  else ls.extract 0 p ++ c.mid ++ ls.extract (ls.size - s) ls.size

/-- The change that takes `c.apply ls` back to `ls`: the same kept lines, the lines of `ls` that
`c` replaced between them. -/
def inverse (c : LineChange) (ls : Array String) : LineChange :=
  let (p, s) := c.kept ls
  ⟨p, s, ls.extract p (ls.size - s)⟩

/-- The change that takes the lines after an edit back to `old`, the lines before the edit. The
input `d` (`LineDiff.of old new`) gives the lines that the edit kept at the two ends. The change
holds the lines of `old` between them. -/
def back (old : Array String) (d : LineDiff) : LineChange :=
  ⟨d.pre, d.suf, old.extract d.pre (old.size - d.suf)⟩

/-- The changes made in order, the first one first. -/
def applyAll : List LineChange → Array String → Array String
  | [], ls => ls
  | c :: cs, ls => applyAll cs (c.apply ls)

/-- The changes that undo `cs` made in order on `ls`, in the order to make them, put before
`acc`. -/
def invertAll : List LineChange → Array String → List LineChange → List LineChange
  | [], _, acc => acc
  | c :: cs, ls, acc => invertAll cs (c.apply ls) (c.inverse ls :: acc)

end LineChange

/-- One undo step. It holds the changes that take the lines after the step back to the lines before
it (the newest first, made in order). It also holds the cursor and goal column to give back, and the
cursor directly after the edits of the step. -/
structure UndoStep where
  /-- The changes, made in order (`LineChange.applyAll`). -/
  changes : List LineChange
  /-- The cursor of the buffer the step gives back. -/
  cursor : Pos
  /-- The goal column of the buffer the step gives back. -/
  goalCol : Nat
  /-- The cursor right after the step's edits. -/
  after : Pos
  /-- Inverse physical boundary edits paired with this text group, newest first. -/
  ends : List EndChange := []
deriving Inhabited

namespace UndoStep

/-- The lines the step holds (its weight against the history's line budget). -/
def lines (st : UndoStep) : Nat :=
  let text := st.changes.foldl (fun n c => n + c.mid.size) 0
  st.ends.foldl (fun n c => n + c.ins.size) text

/-- The buffer the step gives back from `cur`, the buffer after it. -/
def restore (st : UndoStep) (cur : Buffer) : Buffer :=
  { lines := LineChange.applyAll st.changes cur.lines, cursor := st.cursor, goalCol := st.goalCol }

/-- The step that takes `st.restore cur` back to `cur`. It gives back the lines of `cur` with the
cursor at `cursor` (clamped into `cur`, as `Buffer.setCursor` does). `after` is the cursor after it.
-/
def reverse (st : UndoStep) (cur : Buffer) (cursor : Pos) (goalCol : Nat) (after : Pos) :
    UndoStep :=
  { changes := LineChange.invertAll st.changes cur.lines [], cursor, goalCol, after }

end UndoStep

/-- The undo history of a buffer. It holds the steps to undo (`past`), the steps that were undone
(`future`), the size limits and the open edit group. -/
structure Undo where
  /-- The steps to undo, newest first. -/
  past : List UndoStep := []
  /-- The steps that were undone, the newest first. `redo` pops from here. `record` clears it. -/
  future : List UndoStep := []
  /-- Step limit for both stacks together. At least one step is permitted. -/
  limit : Nat := 1000
  /-- Line budget for each stack separately. If the newest step alone exceeds the budget,
  the stack keeps only that step. -/
  lineBudget : Nat := 2000000
  /-- Open group: kind, time of the last edit (ms), cursor after it. -/
  group : Option (EditKind × Nat × Pos) := none
deriving Inhabited

/-- The longest prefix of `xs` within both limits. Always keep the first step if present. -/
def keepWithin (limit budget : Nat) : List UndoStep → List UndoStep
  | [] => []
  | x :: rest =>
    let w := x.lines
    x :: if w > budget then []
         else if fits (limit - 1) (budget - w) rest then rest
         else go (limit - 1) (budget - w) rest
where
  /-- Check both limits in one pass. A group extension normally shares the complete tail. -/
  fits : Nat → Nat → List UndoStep → Bool
    | _, _, [] => true
    | 0, _, _ :: _ => false
    | n + 1, b, y :: ys =>
      let w := y.lines
      if w ≤ b then fits n (b - w) ys else false
  /-- The rest: at most `n` more steps in `b` lines. -/
  go : Nat → Nat → List UndoStep → List UndoStep
    | 0, _, _ => []
    | _, _, [] => []
    | n + 1, b, y :: ys => if y.lines ≤ b then y :: go n (b - y.lines) ys else []

namespace Undo

/-- Records an edit from `before` that left the cursor at `after`. The edit kept the lines at the
two ends that `d` gives (`LineDiff.of before.lines new`, where `new` is the lines after it). Clears
the redo steps. -/
def record (u : Undo) (before : Buffer) (d : LineDiff) (after : Pos) : Undo :=
  let st : UndoStep :=
    { changes := [LineChange.back before.lines d], cursor := before.cursor,
      goalCol := before.goalCol, after }
  { u with past := keepWithin u.limit u.lineBudget (st :: u.past), future := [] }

/-- Close the open group: the next edit gets its own undo step. -/
def breakGroup (u : Undo) : Undo := { u with group := none }

/-- The open group of deletes continues with typed text: an input method's replacement (the deletes
of the text before the caret, then the text that it commits in their place) is one undo step. The
group keeps its time and its cursor. Another group, or none, does not change. -/
def replacing (u : Undo) : Undo :=
  match u.group with
  | some (.deleting, t, p) => { u with group := some (.typing, t, p) }
  | _ => u

/-- True if an edit of `kind` that moved the cursor from `prev` to `after` continues the open group.
The conditions are:

* the kind is the same;
* the edit is in `gapMs` of the last edit;
* the edit is contiguous on one line. For typed text, the cursor moved one column right. For
  deletes, it moved one column left or did not move.

`other` edits are never put in a group. -/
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

/-- `record` with groups. An edit that continues the open group (`continues`) joins the step of the
group.

* The edit can keep the same lines at the two ends as the newest change of the step. Then that
  change already takes the new lines back to the start of the group, and the function adds nothing.
  (This occurs when a key is typed or deleted on the line of the group.)
* If not, the function puts the edit's own change in front.

The "cursor after" of the step moves to `after`. Thus, a redo puts the cursor after the whole group.
-/
def recordGrouped (u : Undo) (before : Buffer) (d : LineDiff) (after : Pos) (kind : EditKind)
    (nowMs : Nat) (gapMs : Nat := 1000) : Undo :=
  let g := some (kind, nowMs, after)
  if continues u.group before.cur after kind nowMs gapMs then
    match u.past with
    | st :: rest =>
      let changes := match st.changes with
        | c :: _ => if c.pre == d.pre && c.suf == d.suf then st.changes
          else LineChange.back before.lines d :: st.changes
        | [] => [LineChange.back before.lines d]
      { u with past := keepWithin u.limit u.lineBudget ({ st with changes, after } :: rest),
               future := [], group := g }
    | [] => { u.record before d after with group := g }
  else
    { u.record before d after with group := if kind == .other then none else g }

/-- Undo: returns the restored buffer, given the current one. -/
def undo (u : Undo) (current : Buffer) : Option (Undo × Buffer) :=
  match u.past with
  | [] => none
  | st :: rest =>
    let c := current.setCursor st.after
    let back := st.reverse current c.cursor c.goalCol st.after
    some ({ u with past := rest, future := keepWithin u.limit u.lineBudget (back :: u.future),
                   group := none }, st.restore current)

/-- Redo: returns the restored buffer, given the current one, or `none` when nothing was undone. -/
def redo (u : Undo) (current : Buffer) : Option (Undo × Buffer) :=
  match u.future with
  | [] => none
  | st :: rest =>
    let b := st.restore current
    let back := st.reverse current current.cursor current.goalCol b.cur
    some ({ u with past := keepWithin u.limit u.lineBudget (back :: u.past),
                   future := rest, group := none }, b)

/-- Attach the physical inverse to the newest complete group and charge its retained slices
to the same budget. Undo records the inverse on the future stack. -/
def pair (u : Undo) (changes : List EndChange) (future : Bool := false) : Undo :=
  if changes.isEmpty then u else
  let stack := if future then u.future else u.past
  match stack with
  | [] => u
  | st :: rest =>
    let st := { st with ends := changes ++ st.ends }
    let kept := keepWithin u.limit u.lineBudget (st :: rest)
    if future then { u with future := kept } else { u with past := kept }

end Undo

end Ideil.Core
