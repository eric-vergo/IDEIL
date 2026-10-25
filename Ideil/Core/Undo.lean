import Ideil.Core.Buffer

/-!
# Undo/redo

A stack of whole-buffer snapshots. Snapshots share their line strings, so a
snapshot costs one pointer array copy on the next edit (see
`docs/decisions/WP-01-undo-snapshots.md`).
-/

namespace Ideil.Core

structure Undo where
  past : List Buffer := []
  future : List Buffer := []
  /-- Maximum number of snapshots kept in `past`. -/
  limit : Nat := 1000
deriving Inhabited

namespace Undo

/-- Record `before` as the state preceding a new edit; clears redo. -/
def record (u : Undo) (before : Buffer) : Undo :=
  { u with past := (before :: u.past).take u.limit, future := [] }

/-- Undo: returns the restored buffer, given the current one. -/
def undo (u : Undo) (current : Buffer) : Option (Undo × Buffer) :=
  match u.past with
  | [] => none
  | b :: rest => some ({ u with past := rest, future := current :: u.future }, b)

def redo (u : Undo) (current : Buffer) : Option (Undo × Buffer) :=
  match u.future with
  | [] => none
  | b :: rest => some ({ u with past := current :: u.past, future := rest }, b)

end Undo

end Ideil.Core
