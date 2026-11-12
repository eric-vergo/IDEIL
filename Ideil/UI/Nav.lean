/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Navigation stack (WP2-P4)

Back / forward through the places a jump left: go to line, Problems / References jumps (P7
adds definition and outline). `push` records where the cursor was before a jump and clears the
forward list; `goBack` returns the last place and remembers the current one for `goForward`.
Both lists keep at most `NavStack.cap` entries. The reducer side (`Command.back` /
`Command.forward`, Alt-Left/Right, Ctrl-O) is in `Ideil/UI/RunPanel.lean`.
-/

namespace Ideil.UI

open Ideil.Core

/-- A place: file and cursor position. -/
structure NavLoc where
  path : System.FilePath
  pos : Pos
deriving Repr, BEq, Inhabited

structure NavStack where
  back : Array NavLoc := #[]
  fwd : Array NavLoc := #[]
deriving Repr, Inhabited

namespace NavStack

def cap : Nat := 100

private def trim (a : Array NavLoc) : Array NavLoc :=
  if a.size > cap then a.extract (a.size - cap) a.size else a

/-- Record `l` before a jump (a repeat of the last entry is not stored twice). -/
def push (n : NavStack) (l : NavLoc) : NavStack :=
  if n.back.back? == some l then { n with fwd := #[] } else { back := trim (n.back.push l), fwd := #[] }

/-- Go back from `cur`: the target and the new stack. -/
def goBack (n : NavStack) (cur : NavLoc) : Option (NavLoc × NavStack) :=
  n.back.back?.map fun l => (l, { back := n.back.pop, fwd := trim (n.fwd.push cur) })

/-- Go forward from `cur`. -/
def goForward (n : NavStack) (cur : NavLoc) : Option (NavLoc × NavStack) :=
  n.fwd.back?.map fun l => (l, { back := trim (n.back.push cur), fwd := n.fwd.pop })

end NavStack

-- P7 begin: UI-side mirrors of the engine's navigation answers (`Ideil.Engine.Location`,
-- `Symbol`, `TextEdit`); `EngineBridge` converts, so `Ideil/UI` stays free of `Lean.*`.

/-- A definition target. `path = ""`: the module's source was not found (`module?` names it). -/
structure UILocation where
  path : System.FilePath
  /-- The name itself: where the cursor lands. -/
  selection : Pos × Pos
  /-- The defining module, when it is not the current file. -/
  module? : Option String := none
  /-- Outside the workspace (toolchain, other projects): open read-only. -/
  readOnly : Bool := false
deriving Repr, BEq, Inhabited

/-- An outline entry (preorder, with nesting depth). -/
structure UISymbol where
  name : String
  /-- `namespace`, `section` or `declaration`. -/
  kind : String
  selection : Pos × Pos
  depth : Nat
  /-- WP3-U8: the whole declaration / namespace (breadcrumbs: the innermost one around the
  cursor). -/
  range : Pos × Pos := (⟨0, 0⟩, ⟨0, 0⟩)
deriving Repr, BEq, Inhabited

/-- One replacement of a rename. -/
structure UITextEdit where
  start : Pos
  stop : Pos
  newText : String
deriving Repr, BEq, Inhabited

/-- Apply non-overlapping `edits` to `lines` (any order: they are applied from the last to the
first, so earlier positions stay valid). -/
def applyTextEdits (b : Buffer) (edits : Array UITextEdit) : Buffer :=
  let sorted := edits.qsort fun x y => decide (y.start < x.start)
  sorted.foldl (fun b e => (b.deleteRange e.start e.stop).insertText e.newText) b
-- P7 end

end Ideil.UI
