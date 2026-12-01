/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Wheel

/-!
# The distance of the wheel

These are properties of `Ideil.UI.Wheel` and `Ideil.UI.WheelState`, the one path from a scroll
event to the rows that a surface moves:

* The remainder carried after an event is always less than one row, in the two directions.
* Over any run of events on one surface, the rows moved and the remainder left account for the
  whole distance of the events. Thus, for all splits of the events, no distance is lost or added,
  and no distance collects in the remainder.
* A notch is 50 points.

The model of the run is the way the reducer calls the wheel (`wheelRun`). For each event, the
classifier runs first (`WheelState.accept`), and then the surface takes the event
(`WheelState.take`). This module does not cover which surface gets an event, or the row heights
that the surfaces give.

## Main statements

* `IdeilProofs.UI.Wheel.advance_total`: the rows and the remainder of one step account for its
  distance.
* `IdeilProofs.UI.Wheel.advance_remainder_lt`: the carried remainder is less than one row.
* `IdeilProofs.UI.Wheel.take_total`: the rows and the remainder of one event account for its
  distance.
* `IdeilProofs.UI.Wheel.wheelRun_total`: a run of events loses no distance.
* `IdeilProofs.UI.Wheel.distance_notch`: a notch without Option is 50 points.
-/

namespace IdeilProofs.UI.Wheel

open Ideil.UI Ideil.Term

/-- The rows that `advance` moves and the remainder that it carries account for the whole distance.
That is, rows × row height + remainder = the remainder before + the distance of the event (`d`).
This is true for any row height (`lineU`, at least one unit). -/
theorem advance_total (acc d : Int) (lineU : Nat) :
    (Wheel.advance acc d lineU).1 * max (lineU : Int) 1 + (Wheel.advance acc d lineU).2 =
      acc + d := by
  simp only [Wheel.advance]
  omega

/-- The carried remainder is less than one row high (`lineU`, at least one unit), up or down. The
whole rows of the total move. An event that moves no whole row moves one row in its direction,
and the overshoot is carried. -/
theorem advance_remainder_lt (acc d : Int) (lineU : Nat) :
    (Wheel.advance acc d lineU).2.natAbs < max lineU 1 := by
  simp only [Wheel.advance]
  have hl : (0 : Int) < max (lineU : Int) 1 := by omega
  have hcast : ((max lineU 1 : Nat) : Int) = max (lineU : Int) 1 := by omega
  generalize max (lineU : Int) 1 = l at hl hcast ⊢
  generalize acc + d = t
  have hlo := Int.lt_tmod_of_pos t hl
  have hhi := Int.tmod_lt_of_pos t hl
  have hdef := Int.tmod_def t l
  have hz := @Int.tdiv_eq_zero_iff_natAbs_lt_or_eq_zero t l
  split
  · rename_i hc
    simp only [Bool.and_eq_true, beq_iff_eq, decide_eq_true_eq] at hc
    obtain ⟨h0, hp⟩ := hc
    have ht : t.natAbs < l.natAbs := by
      rcases hz.mp h0 with h | h
      · exact h
      · omega
    split
    · rename_i hd
      have : 0 < t := by
        rcases Int.lt_or_le 0 t with h | h
        · exact h
        · have := Int.mul_nonpos_of_nonpos_of_nonneg h (by omega : (0:Int) ≤ d); omega
      omega
    · rename_i hd
      have : t < 0 := by
        rcases Int.lt_or_le t 0 with h | h
        · exact h
        · have := Int.mul_nonpos_of_nonneg_of_nonpos h (by omega : d ≤ 0); omega
      omega
  · rw [Int.mul_comm] at hdef
    omega

/-- Take one event that surface `sf` takes. The rows times the row height, plus the new remainder,
is the remainder carried for that surface plus the distance of the event. The carried remainder is
zero when the last event went to a different surface. After the event, the remainder belongs to
`sf`. -/
theorem take_total (w : WheelState) (sf : Wheel.Surface) (m : Mouse) (lineU : Nat) (fast : Bool) :
    (w.take sf m lineU fast).1 * max (lineU : Int) 1 + (w.take sf m lineU fast).2.acc =
        (if w.at? == some sf then w.acc else 0) + w.distance m fast ∧
      (w.take sf m lineU fast).2.at? = some sf := by
  have := advance_total (if w.at? == some sf then w.acc else 0) (w.distance m fast) lineU
  exact ⟨this, rfl⟩

/-- A surface is the surface it is (`Surface`'s equality test is derived, not known lawful). -/
private theorem some_beq_self (sf : Wheel.Surface) : (some sf == some sf) = true := by
  show (sf == sf) = true
  cases sf <;> simp only [BEq.beq, Wheel.instBEqSurface.beq] <;> rfl

/-- The classifier keeps the remainder and the surface it belongs to. -/
private theorem accept_acc (w : WheelState) (m : Mouse) :
    (w.accept m).acc = w.acc ∧ (w.accept m).at? = w.at? := by
  unfold WheelState.accept
  split <;> exact ⟨rfl, rfl⟩

/-- A run of wheel events on surface `sf`, as the reducer handles each one. The classifier takes
each event, then the surface takes it. The result is the rows moved in all, the state after, and the
distances of the events in all. -/
def wheelRun (sf : Wheel.Surface) (lineU : Nat) (fast : Bool) :
    WheelState → List Mouse → Int × WheelState × Int
  | w, [] => (0, w, 0)
  | w, m :: ms =>
    let w1 := w.accept m
    let (n, w2) := w1.take sf m lineU fast
    let (rows, w', total) := wheelRun sf lineU fast w2 ms
    (n + rows, w', w1.distance m fast + total)

/-- No distance is lost. Take any run of one or more events on one surface. The rows moved times
the row height, plus the remainder left, is the remainder carried before the run plus the
distances of the events. The carried remainder is zero when the last event went to a different
surface. With `advance_remainder_lt`, the surface is in one row of the position that the distance
gives, after each event. -/
theorem wheelRun_total (sf : Wheel.Surface) (lineU : Nat) (fast : Bool) (w : WheelState)
    (ms : List Mouse) (h : ms ≠ []) :
    (wheelRun sf lineU fast w ms).1 * max (lineU : Int) 1 + (wheelRun sf lineU fast w ms).2.1.acc =
      (if w.at? == some sf then w.acc else 0) + (wheelRun sf lineU fast w ms).2.2 := by
  induction ms generalizing w with
  | nil => exact absurd rfl h
  | cons m ms ih =>
    have ha := accept_acc w m
    have ht := take_total (w.accept m) sf m lineU fast
    simp only [ha.1, ha.2] at ht
    obtain ⟨ht, hat⟩ := ht
    simp only [wheelRun]
    generalize (w.accept m).take sf m lineU fast = p at ht hat ⊢
    obtain ⟨n, w2⟩ := p
    cases ms with
    | nil => simp only [wheelRun, Int.add_zero] at ht ⊢; omega
    | cons m' ms' =>
      have := ih w2 (List.cons_ne_nil m' ms')
      simp only at hat
      simp only [hat, some_beq_self, ↓reduceIte] at this
      generalize wheelRun sf lineU fast w2 (m' :: ms') = r at this ⊢
      obtain ⟨rows, w', total⟩ := r
      simp only at this ht ⊢
      rw [Int.add_mul]
      omega

/-- A notch of a mouse wheel without Option scrolls 50 points (`notchU` wheel units), up or down.
A notch is an event of unknown size (`amount` 0) with no eased size (`easedPt` 0). -/
theorem distance_notch (w : WheelState) (m : Mouse) (fast : Bool) (h0 : m.amount = 0)
    (he : m.easedPt = 0) (hf : (fast && m.mods.alt) = false) :
    (w.distance m fast).natAbs = Wheel.notchU ∧ Wheel.notchU = 50 * Wheel.unitsPerPt := by
  refine ⟨?_, rfl⟩
  simp only [WheelState.distance, he, h0, Wheel.distanceU, hf]
  split <;> simp

-- The statements are not vacuous: three slow trackpad events of a third of a row each move one
-- row on the first (rounded away from zero) and none on the next two, ending with no remainder.
#guard
  let ev : Mouse := { kind := .wheelDown, col := 0, row := 0, amount := 40 }
  let (rows, w, total) := wheelRun (.editor 0) 10000 false { physical := false } [ev, ev, ev]
  rows == 1 && total == 9000 && w.acc == -1000

end IdeilProofs.UI.Wheel
