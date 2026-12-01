/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Navigation stack and navigation answers

Back / forward through the places a jump left: go to line, go to definition, the outline, the
Problems and References jumps. `push` records where the cursor was before a jump and clears the
forward list; `goBack` returns the last place and remembers the current one for `goForward`.
Both lists keep at most `NavStack.cap` entries. The reducer side (`Command.back` /
`Command.forward`: Alt-Left / Right, Control-minus / Control-Shift-minus in the macOS GUI, Ctrl-O)
is in `Ideil/UI/RunPanel.lean`.

The module also holds the UI-side mirrors of the engine's navigation answers
(`Ideil.Engine.Location`, `Symbol`, `TextEdit`): `UILocation`, `UISymbol`, `UITextEdit`, and
the references found in other files' `.ilean` data (`UIRefRow`, `UIProjectRefs`).
`EngineBridge` converts, so the UI core stays free of `Lean.*`.
-/

namespace Ideil.UI

open Ideil.Core

/-- A place: file and cursor position. -/
structure NavLoc where
  /-- The file. -/
  path : System.FilePath
  /-- The cursor: 0-based line, 0-based codepoint column. -/
  pos : Pos
deriving Repr, BEq, Inhabited

/-- The back and forward lists of the navigation history. -/
structure NavStack where
  /-- The places Go Back returns to, oldest first (the last is the next target). -/
  back : Array NavLoc := #[]
  /-- The places Go Forward returns to, oldest first (the last is the next target). -/
  fwd : Array NavLoc := #[]
deriving Repr, Inhabited

namespace NavStack

/-- The most entries each list keeps (the oldest are dropped). -/
def cap : Nat := 100

private def trim (a : Array NavLoc) : Array NavLoc :=
  if a.size > cap then a.extract (a.size - cap) a.size else a

/-- Record `l` before a jump (a repeat of the last entry is not stored twice). -/
def push (n : NavStack) (l : NavLoc) : NavStack :=
  if n.back.back? == some l then { n with fwd := #[] }
  else { back := trim (n.back.push l), fwd := #[] }

/-- Go back from `cur`: the target and the new stack. -/
def goBack (n : NavStack) (cur : NavLoc) : Option (NavLoc × NavStack) :=
  n.back.back?.map fun l => (l, { back := n.back.pop, fwd := trim (n.fwd.push cur) })

/-- Go forward from `cur`. -/
def goForward (n : NavStack) (cur : NavLoc) : Option (NavLoc × NavStack) :=
  n.fwd.back?.map fun l => (l, { back := trim (n.back.push cur), fwd := n.fwd.pop })

end NavStack

/-! ### Navigation answers -/

/-- A definition target. `path = ""`: the module's source was not found (`module?` names it). -/
structure UILocation where
  /-- The source file (`""`: not found). -/
  path : System.FilePath
  /-- The name itself: where the cursor lands. -/
  selection : Pos × Pos
  /-- The defining module, when it is not the current file. -/
  module? : Option String := none
  /-- Outside the workspace (toolchain, other projects): open read-only. -/
  readOnly : Bool := false
deriving Repr, BEq, Inhabited

/-- A reference in another file, read from that module's `.ilean` file. -/
structure UIRefRow where
  /-- The file. -/
  path : System.FilePath
  /-- Where the reference starts (0-based line, codepoint column). -/
  pos : Pos
  /-- The line's text. -/
  text : String
  /-- The file changed after its build: the position may have moved. -/
  stale : Bool := false
  /-- Outside the workspace's own sources (a package): open read-only. -/
  readOnly : Bool := false
deriving Repr, BEq, Inhabited

/-- What Find All References found outside the current file, from the built modules' `.ilean`
files. `indexed = false`: the identifier could not be looked up there (no built module, a
local variable, a constant of the toolchain), and the other files are only counted by text. -/
structure UIProjectRefs where
  /-- The identifier was looked up in the built modules; `rows` are all its uses there. -/
  indexed : Bool := false
  /-- The identifier's full name. -/
  name : String := ""
  /-- The other files' references, grouped by file (files sorted by path), each by position. -/
  rows : Array UIRefRow := #[]
  /-- The workspace's own modules that are not built (their uses are not known). -/
  unbuilt : Nat := 0
deriving Repr, BEq, Inhabited

/-- An outline entry (preorder, with nesting depth). -/
structure UISymbol where
  /-- The displayed name. -/
  name : String
  /-- `namespace`, `section` or `declaration`. -/
  kind : String
  /-- The name itself: start and end. -/
  selection : Pos × Pos
  /-- The nesting depth (0: top level). -/
  depth : Nat
  /-- The whole declaration or namespace (the breadcrumbs show the innermost one around the
  cursor). -/
  range : Pos × Pos := (⟨0, 0⟩, ⟨0, 0⟩)
deriving Repr, BEq, Inhabited

/-- One replacement of a rename. -/
structure UITextEdit where
  /-- The start of the replaced range. -/
  start : Pos
  /-- The end of the replaced range (exclusive). -/
  stop : Pos
  /-- The replacement text. -/
  newText : String
deriving Repr, BEq, Inhabited

/-- Apply non-overlapping `edits` to the buffer `b` (any order: they are applied from the last to
the first, so earlier positions stay valid). -/
def applyTextEdits (b : Buffer) (edits : Array UITextEdit) : Buffer :=
  let sorted := edits.qsort fun x y => decide (y.start < x.start)
  sorted.foldl (fun b e => (b.deleteRange e.start e.stop).insertText e.newText) b

end Ideil.UI
