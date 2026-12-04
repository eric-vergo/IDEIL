/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Navigation stack and navigation answers

Back and forward through the places that a jump left. The jumps are go to line, go to definition,
the outline, and the Problems and References jumps.

* `push` records where the cursor was before a jump, and clears the forward list.
* `goBack` returns the last place, and keeps the current place for `goForward`.

Both lists keep at most `NavStack.cap` entries. The reducer side is in `Ideil/UI/RunPanel.lean`
(`Command.back` and `Command.forward`: Alt-Left and Alt-Right, Control-minus and Control-Shift-minus
in the macOS GUI, Ctrl-O).

The module also holds the UI copies of the navigation answers of the engine
(`Ideil.Engine.Location`, `Symbol`, `TextEdit`):

* `UILocation`, `UISymbol` and `UITextEdit`;
* the references found in the `.ilean` data of other files (`UIRefRow`, `UIProjectRefs`).

`EngineBridge` converts the values, so the UI core does not import `Lean.*`.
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

/-- Records `l` before a jump. A repeat of the last entry is not stored two times. -/
def push (n : NavStack) (l : NavLoc) : NavStack :=
  if n.back.back? == some l then { n with fwd := #[] }
  else { back := trim (n.back.push l), fwd := #[] }

/-- Goes back from `cur`: the target and the new stack. -/
def goBack (n : NavStack) (cur : NavLoc) : Option (NavLoc × NavStack) :=
  n.back.back?.map fun l => (l, { back := n.back.pop, fwd := trim (n.fwd.push cur) })

/-- Goes forward from `cur`. -/
def goForward (n : NavStack) (cur : NavLoc) : Option (NavLoc × NavStack) :=
  n.fwd.back?.map fun l => (l, { back := trim (n.back.push cur), fwd := n.fwd.pop })

end NavStack

/-! ### Navigation answers -/

/-- A definition target. `path = ""` means that the source of the module was not found (`module?`
names the module). -/
structure UILocation where
  /-- The source file (`""`: not found). -/
  path : System.FilePath
  /-- The name itself: where the cursor lands. -/
  selection : Pos × Pos
  /-- The module that defines the name, when it is not the current file. -/
  module? : Option String := none
  /-- True if the file is outside the workspace (the toolchain, other projects). Then IDEiL opens it
  as read-only. -/
  readOnly : Bool := false
  /-- When the source was not found: the module's `.olean` file as the engine found it (`""`:
  unknown). `DocsUrl.moduleOfBuildProduct?` reads where the module comes from by its folder. -/
  buildProduct : String := ""
deriving Repr, BEq, Inhabited

/-- A reference in another file, read from the `.ilean` file of that module. -/
structure UIRefRow where
  /-- The file. -/
  path : System.FilePath
  /-- Where the reference starts (0-based line, codepoint column). -/
  pos : Pos
  /-- The text of the line. -/
  text : String
  /-- True if the file changed after its build. Then it is possible that the position moved. -/
  stale : Bool := false
  /-- True if the file is outside the own sources of the workspace (a package). Then IDEiL opens it
  as read-only. -/
  readOnly : Bool := false
deriving Repr, BEq, Inhabited

/-- What Find All References found outside the current file, from the `.ilean` files of the built
modules. `indexed = false` means that the identifier was not found there. The cause is no built
module, a local variable or a constant of the toolchain. Then the other files are only counted by
text. -/
structure UIProjectRefs where
  /-- True if IDEiL found the identifier in the built modules, and `rows` are all its uses there.
  -/
  indexed : Bool := false
  /-- The full name of the identifier. -/
  name : String := ""
  /-- The references of the other files, grouped by file (files sorted by path), and each file by
  position. -/
  rows : Array UIRefRow := #[]
  /-- The own modules of the workspace that are not built (their uses are not known). -/
  unbuilt : Nat := 0
deriving Repr, BEq, Inhabited

/-- An outline entry (in preorder, with its nesting depth). -/
structure UISymbol where
  /-- The name that IDEiL shows. -/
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

/-- Applies the `edits` to the buffer `b`. The edits must not overlap, and they can come in any
order. They are applied from the last to the first, so the earlier positions stay valid. -/
def applyTextEdits (b : Buffer) (edits : Array UITextEdit) : Buffer :=
  let sorted := edits.qsort fun x y => decide (y.start < x.start)
  sorted.foldl (fun b e => (b.deleteRange e.start e.stop).insertText e.newText) b

end Ideil.UI
