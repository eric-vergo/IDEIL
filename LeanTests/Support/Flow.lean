/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# The text of a scripted GUI flow

What the stub modules check of a flow under `tests/gui/` (`IdeilGui.Script`): that it is
mouse-only, presses the named targets the module pins, and checks its steps with `expect`. A press
at a window cell is never pinned: cells of the cell GUI drifted from the pixel chrome's points
unnoticed, so the flows aim at named targets and `scripts/gui-flow-check.py` keeps them there.
-/

namespace LeanTests.Support.Flow

/-- The first word of each non-blank, non-comment line of `script`. -/
def words (script : String) : List String :=
  (script.splitOn "\n").filterMap fun ln =>
    let w := (ln.trimAscii.toString.splitOn " ").headD ""
    if w.isEmpty || w.startsWith "#" then none else some w

/-- Whether `script` uses only the mouse-only steps (no `key`, no `type`). -/
def mouseOnly (script : String) : Bool :=
  (words script).all
    (["wait", "idle", "move", "mouse", "menu", "resize", "shot", "quit", "expect", "probe",
      "web", "appearance"].contains ·)

/-- Whether `script` has the line `step` (trimmed lines compared). -/
def hasStep (script step : String) : Bool :=
  (script.splitOn "\n").any (·.trimAscii.toString == step)

/-- Whether `script` presses each of `targets` (`mouse press @<target>`, any button after it). -/
def presses (script : String) (targets : List String) : Bool :=
  targets.all fun t => (script.splitOn "\n").any fun ln =>
    let l := ln.trimAscii.toString
    l == s!"mouse press @{t}" || l.startsWith s!"mouse press @{t} "

/-- The number of `expect` steps of `script`. -/
def expects (script : String) : Nat := ((words script).filter (· == "expect")).length

end LeanTests.Support.Flow
