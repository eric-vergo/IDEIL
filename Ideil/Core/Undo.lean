/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Core.LineDiff

/-!
# Undo/redo

A stack of steps, each the change that takes the lines after an edit back to the lines before it
(`LineChange`: the lines kept at the start and at the end, and the lines between), with the cursor
to give back. The change holds only the lines the edit replaced, so recording a step costs what
the edit costs, and the buffer's line array is not shared with the history, so the next edit
updates it in place (see `docs/decisions/WP8-R8-I5b-undo-changes.md`; the history kept whole
snapshots before).

Each step also keeps the cursor right after the edit it undoes, so a redo puts the cursor after the
redone edit, not where it was when undo was pressed.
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

/-- The lines `c` keeps at the start and at the end of `ls`: `pre`, then `suf`, each cut to what
`ls` still has. -/
def kept (c : LineChange) (ls : Array String) : Nat × Nat :=
  let p := min c.pre ls.size
  (p, min c.suf (ls.size - p))

/-- `ls` with the change made: its kept lines at both ends, `mid` between. A change of one line
by one line (a typed character's step) is one `set!` of the array (one copy when the array is
shared, none when not), not a rebuild. -/
def apply (c : LineChange) (ls : Array String) : Array String :=
  let (p, s) := c.kept ls
  if c.mid.size == 1 && ls.size - s == p + 1 then ls.set! p c.mid[0]!
  else ls.extract 0 p ++ c.mid ++ ls.extract (ls.size - s) ls.size

/-- The change that takes `c.apply ls` back to `ls`: the same kept lines, the lines of `ls` that
`c` replaced between them. -/
def inverse (c : LineChange) (ls : Array String) : LineChange :=
  let (p, s) := c.kept ls
  ⟨p, s, ls.extract p (ls.size - s)⟩

/-- The change that takes the lines after an edit back to `old`, the lines before it, given the
lines the edit kept at both ends (`d`, `LineDiff.of old new`): `old`'s lines between them. -/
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

/-- One undo step: the changes that take the lines after it back to the lines before it (the
newest first, made in order), the cursor and goal column to give back, and the cursor right after
the step's edits. -/
structure UndoStep where
  /-- The changes, made in order (`LineChange.applyAll`). -/
  changes : List LineChange
  /-- The cursor of the buffer the step gives back. -/
  cursor : Pos
  /-- The goal column of the buffer the step gives back. -/
  goalCol : Nat
  /-- The cursor right after the step's edits. -/
  after : Pos
deriving Inhabited

namespace UndoStep

/-- The lines the step holds (its weight against the history's line budget). -/
def lines (st : UndoStep) : Nat := st.changes.foldl (fun n c => n + c.mid.size) 0

/-- The buffer the step gives back from `cur`, the buffer after it. -/
def restore (st : UndoStep) (cur : Buffer) : Buffer :=
  { lines := LineChange.applyAll st.changes cur.lines, cursor := st.cursor, goalCol := st.goalCol }

/-- The step that takes `st.restore cur` back to `cur`, giving back `cur`'s lines with the cursor
at `cursor` (clamped into `cur`, as `Buffer.setCursor` does); `after` is the cursor after it. -/
def reverse (st : UndoStep) (cur : Buffer) (cursor : Pos) (goalCol : Nat) (after : Pos) :
    UndoStep :=
  { changes := LineChange.invertAll st.changes cur.lines [], cursor, goalCol, after }

end UndoStep

/-- The undo history of a buffer: the steps to undo (`past`), the steps undone (`future`), the
size limits and the open edit group. -/
structure Undo where
  /-- The steps to undo, newest first. -/
  past : List UndoStep := []
  /-- The steps undone, newest first; `redo` pops from here. Cleared by `record`. -/
  future : List UndoStep := []
  /-- Maximum number of steps kept in `past`. -/
  limit : Nat := 1000
  /-- Maximum number of lines the steps in `past` hold together (`UndoStep.lines`: the lines an
  edit replaced, a typed character's step one line). The newest step is always kept. -/
  lineBudget : Nat := 2000000
  /-- Open group: kind, time of the last edit (ms), cursor after it. -/
  group : Option (EditKind × Nat × Pos) := none
deriving Inhabited

/-- The longest prefix of `xs` (at most `limit` entries, at least one) whose lines
(`UndoStep.lines`) sum to at most `budget`. -/
def keepWithin (limit budget : Nat) : List UndoStep → List UndoStep
  | [] => []
  | x :: rest => x :: go (limit - 1) (budget - min budget x.lines) rest
where
  /-- The rest: at most `n` more steps within `b` lines. -/
  go : Nat → Nat → List UndoStep → List UndoStep
    | 0, _, _ => []
    | _, _, [] => []
    | n + 1, b, y :: ys => if y.lines ≤ b then y :: go n (b - y.lines) ys else []

namespace Undo

/-- Record an edit from `before` that kept the lines `d` says at both ends (`LineDiff.of
before.lines new`, `new` the lines after it) and left the cursor at `after`; clears redo. -/
def record (u : Undo) (before : Buffer) (d : LineDiff) (after : Pos) : Undo :=
  let st : UndoStep :=
    { changes := [LineChange.back before.lines d], cursor := before.cursor,
      goalCol := before.goalCol, after }
  { u with past := keepWithin u.limit u.lineBudget (st :: u.past), future := [] }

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

/-- `record` with grouping: an edit that continues the open group (`continues`) joins the
group's step. When it kept the same lines at both ends as the step's newest change (a key typed or
deleted on the line the group is on), that change already takes the new lines back to the group's
start and nothing is added; otherwise its own change goes in front. The step's "cursor after"
moves to `after` so a redo lands after the whole group. -/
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
      { u with past := { st with changes, after } :: rest, future := [], group := g }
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
    some ({ u with past := rest, future := back :: u.future, group := none }, st.restore current)

/-- Redo: returns the restored buffer, given the current one, or `none` when nothing was undone. -/
def redo (u : Undo) (current : Buffer) : Option (Undo × Buffer) :=
  match u.future with
  | [] => none
  | st :: rest =>
    let b := st.restore current
    let back := st.reverse current current.cursor current.goalCol b.cur
    some ({ u with past := back :: u.past, future := rest, group := none }, b)

end Undo

end Ideil.Core
