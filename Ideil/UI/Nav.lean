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

end Ideil.UI
