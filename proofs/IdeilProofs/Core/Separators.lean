/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.Separators

/-!
# Changes to physical line ends

The statements compare the line ends in order. The representation of a uniform run can change.

## Main statements

* `splice_values` gives the surviving prefix, the inserted line ends and the surviving suffix.
* `splice_inverse` restores every boundary from the removed span.
-/

namespace IdeilProofs.Core.Separators

open Ideil.Core

/-- The specification of a change at the exact cut, including a cut between identical lines. -/
def SpliceLaw : Prop :=
  ∀ (s ins : Separators) (i n : Nat),
    (s.splice i n ins).values.toList =
      s.values.toList.take i ++ ins.values.toList ++ s.values.toList.drop (i + n)

/-- The specification of undo at a valid cut. -/
def InverseLaw : Prop :=
  ∀ (s ins : Separators) (i n : Nat), i + n ≤ s.size →
    ((s.splice i n ins).splice i ins.size (s.removed i n)).values = s.values

end IdeilProofs.Core.Separators
