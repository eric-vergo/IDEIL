/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.SmoothScroll

/-!
# The ease of smooth scroll

These are properties of `Ideil.UI.SmoothScroll.Ease.pos`, the position of an eased scroll at a
time. When the time of an ease is over, the ease is exactly at its target. Thus a smooth scroll
always stops where the wheel or the key sent it. An ease that is not composed starts at its start.
This module does not state the points of the curve between the two ends. It also does not state
the two parts of a composed ease (a jump).

## Main statements

* `IdeilProofs.UI.SmoothScroll.pos_done`: after its time is over, an ease is at its target.
* `IdeilProofs.UI.SmoothScroll.pos_start`: at its start time, an ease is at its start.
-/

namespace IdeilProofs.UI.SmoothScroll

open Ideil.UI.SmoothScroll

/-- After its time is over (`Ease.over`), an ease is exactly at its target. This is true for a
composed ease and for an ease that is not composed. -/
theorem pos_done (e : Ease) (now : Nat) (h : e.over now = true) : e.pos now = e.target := by
  simp only [Ease.pos, h, ↓reduceIte]

/-- Take an ease that is not composed (a distance of at most two and a half views), with a positive
duration. At its start time, this ease is at its start. -/
theorem pos_start (a b : Int) (t0 d : Nat) (hd : 0 < d) :
    ({ start := a, target := b, t0, dur := d } : Ease).pos t0 = a := by
  have : ¬ (t0 + d ≤ t0) := by omega
  simp [Ease.pos, Ease.over, Ease.part, lerp, outCubic, this]

example : ({ start := 0, target := 500, t0 := 10, dur := 125 } : Ease).pos 200 = 500 := by
  decide

end IdeilProofs.UI.SmoothScroll
