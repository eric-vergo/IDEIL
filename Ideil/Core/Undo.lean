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
deriving Inhabited

namespace Undo

/-- Record `before` as the state preceding a new edit that leaves the cursor at
`after`; clears redo. -/
def record (u : Undo) (before : Buffer) (after : Pos := before.cur) : Undo :=
  { u with past := ((before, after) :: u.past).take u.limit, future := [] }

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
