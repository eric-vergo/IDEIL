/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Invisible

/-!
# Bidirectional and invisible characters

Properties of `Ideil.Core.Invisible`, the set of characters both editors show as markers (Trojan
Source): the set is exactly the listed code points, and a marker is never itself in the set, so
what is drawn in place of such a character cannot reorder or hide text.

## Main statements

* `IdeilProofs.Core.Invisible.isFlagged_iff`: the flagged characters, by code point.
* `IdeilProofs.Core.Invisible.markerOf_not_flagged`: what `markerOf` returns is never flagged.
-/

namespace IdeilProofs.Core.Invisible

open Ideil.Core.Invisible

/-- The flagged characters are exactly U+061C, U+200B–U+200F, U+202A–U+202E, U+2060–U+2064,
U+2066–U+2069 and U+FEFF. -/
theorem isFlagged_iff (c : Char) :
    isFlagged c = true ↔
      c.toNat = 0x061C ∨ (0x200B ≤ c.toNat ∧ c.toNat ≤ 0x200F) ∨
        (0x202A ≤ c.toNat ∧ c.toNat ≤ 0x202E) ∨ (0x2060 ≤ c.toNat ∧ c.toNat ≤ 0x2064) ∨
        (0x2066 ≤ c.toNat ∧ c.toNat ≤ 0x2069) ∨ c.toNat = 0xFEFF := by
  sorry

/-- The character drawn for any character is never flagged: a flagged one becomes its marker
(`⇄` or `▯`), any other stays itself. -/
theorem markerOf_not_flagged (c : Char) : isFlagged (markerOf c) = false := by
  sorry

/-- The right-to-left override is flagged and drawn as `⇄`. -/
example : isFlagged '‮' = true ∧ markerOf '‮' = '⇄' := by
  sorry

end IdeilProofs.Core.Invisible
