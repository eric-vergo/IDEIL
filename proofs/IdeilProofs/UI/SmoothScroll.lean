/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.SmoothScroll

/-!
# Smooth scrolling's ease

Properties of `Ideil.UI.SmoothScroll.Ease.pos`, the position of an eased scroll at a time: an ease
whose time is over is at its target exactly, so a smooth scroll always ends where the wheel or the
key sent it, and an ease that is not composed starts where it starts. The curve's points in between
and the two parts of a composed ease (a jump) are not stated here.

## Main statements

* `IdeilProofs.UI.SmoothScroll.pos_done`: once its time is over, an ease is at its target.
* `IdeilProofs.UI.SmoothScroll.pos_start`: at its start time an ease is at its start.
-/

namespace IdeilProofs.UI.SmoothScroll

open Ideil.UI.SmoothScroll

/-- Once its time is over (`Ease.over`), an ease is at its target exactly, composed or not. -/
theorem pos_done (e : Ease) (now : Nat) (h : e.over now = true) : e.pos now = e.target := by
  simp only [Ease.pos, h, ↓reduceIte]

/-- At its start time an ease that is not composed (a distance within two and a half views) and
lasts a positive time is at its start. -/
theorem pos_start (a b : Int) (t0 d : Nat) (hd : 0 < d) :
    ({ start := a, target := b, t0, dur := d } : Ease).pos t0 = a := by
  have : ¬ (t0 + d ≤ t0) := by omega
  simp [Ease.pos, Ease.over, Ease.part, lerp, outCubic, this]

example : ({ start := 0, target := 500, t0 := 10, dur := 125 } : Ease).pos 200 = 500 := by
  decide

end IdeilProofs.UI.SmoothScroll
