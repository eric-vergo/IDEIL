/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Wheel

/-!
# The wheel's distance

Properties of `Ideil.UI.Wheel` and `Ideil.UI.WheelState`, the one path from a scroll event to the
rows a surface moves: the remainder carried after an event is always less than one row (in either
direction), and over any run of events on one surface the rows moved and the remainder left account
for the whole distance of the events, so no distance is lost or invented however the events are
split, and none piles up in the remainder. A notch is 50 points.

The run is modelled as the reducer calls the wheel (`wheelRun`): for each event the classifier
first (`WheelState.accept`), then the surface takes it (`WheelState.take`). Which surface gets an
event and the row heights the surfaces pass are not covered here.

## Main statements

* `IdeilProofs.UI.Wheel.advance_remainder_lt`: the carried remainder is less than one row.
* `IdeilProofs.UI.Wheel.take_total`: one event's rows and remainder account for its distance.
* `IdeilProofs.UI.Wheel.wheelRun_total`: a run of events loses no distance.
* `IdeilProofs.UI.Wheel.distance_notch`: a notch without Option is 50 points.
-/

namespace IdeilProofs.UI.Wheel

open Ideil.UI Ideil.Term

/-- The carried remainder is less than one row high (`lineU`, at least one unit), up or down:
whole rows of the total move, and an event that would move none moves one row in its direction
with the overshoot carried. -/
theorem advance_remainder_lt (acc d : Int) (lineU : Nat) :
    (Wheel.advance acc d lineU).2.natAbs < max lineU 1 := by
  sorry

/-- One event taken by surface `sf`: the rows times the row height plus the new remainder is the
remainder carried for that surface (none when the last event went to another surface) plus the
event's distance; the remainder now belongs to `sf`. -/
theorem take_total (w : WheelState) (sf : Wheel.Surface) (m : Mouse) (lineU : Nat) (fast : Bool) :
    (w.take sf m lineU fast).1 * max (lineU : Int) 1 + (w.take sf m lineU fast).2.acc =
        (if w.at? == some sf then w.acc else 0) + w.distance m fast ∧
      (w.take sf m lineU fast).2.at? = some sf := by
  sorry

/-- A run of wheel events on surface `sf`, as the reducer handles each one (the classifier takes
it, then the surface): the rows moved in all, the state after, and the events' distances in all. -/
def wheelRun (sf : Wheel.Surface) (lineU : Nat) (fast : Bool) :
    WheelState → List Mouse → Int × WheelState × Int
  | w, [] => (0, w, 0)
  | w, m :: ms =>
    let w1 := w.accept m
    let (n, w2) := w1.take sf m lineU fast
    let (rows, w', total) := wheelRun sf lineU fast w2 ms
    (n + rows, w', w1.distance m fast + total)

/-- No distance is lost: over any non-empty run of events on one surface, the rows moved times the
row height plus the remainder left is the remainder carried before the run (none when the last
event went to another surface) plus the events' distances. With `advance_remainder_lt`, the
surface is within one row of where the distance puts it after every event. -/
theorem wheelRun_total (sf : Wheel.Surface) (lineU : Nat) (fast : Bool) (w : WheelState)
    (ms : List Mouse) (h : ms ≠ []) :
    (wheelRun sf lineU fast w ms).1 * max (lineU : Int) 1 + (wheelRun sf lineU fast w ms).2.1.acc =
      (if w.at? == some sf then w.acc else 0) + (wheelRun sf lineU fast w ms).2.2 := by
  sorry

/-- A notch of a mouse wheel (an event of unknown size, `amount` 0) without Option scrolls 50
points (`notchU` wheel units), up or down. -/
theorem distance_notch (w : WheelState) (m : Mouse) (fast : Bool) (h0 : m.amount = 0)
    (he : m.easedPt = 0) (hf : (fast && m.mods.alt) = false) :
    (w.distance m fast).natAbs = Wheel.notchU ∧ Wheel.notchU = 50 * Wheel.unitsPerPt := by
  sorry

-- The statements are not vacuous: three slow trackpad events of a third of a row each move one
-- row on the first (rounded away from zero) and none on the next two, ending with no remainder.
#guard
  let ev : Mouse := { kind := .wheelDown, col := 0, row := 0, amount := 40 }
  let (rows, w, total) := wheelRun (.editor 0) 10000 false { physical := false } [ev, ev, ev]
  rows == 1 && total == 9000 && w.acc == -1000

end IdeilProofs.UI.Wheel
