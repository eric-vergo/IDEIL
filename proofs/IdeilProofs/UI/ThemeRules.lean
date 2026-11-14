/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeRules

/-!
# Theme modes and mode-dependent rules

Properties of `Ideil.UI.ThemeRules`: the other mode of the other mode is the mode itself (the
light and dark pair is a pair), and resolving a slot's rule for a mode (`Rule.inMode`) leaves no
mode-dependent rule behind, so resolving it again changes nothing.

## Main statements

* `IdeilProofs.UI.ThemeRules.other_other`: `ThemeMode.other` is an involution.
* `IdeilProofs.UI.ThemeRules.inMode_ne_dual`: a resolved rule is never `dual`.
* `IdeilProofs.UI.ThemeRules.inMode_inMode`: resolving twice is resolving once.
-/

namespace IdeilProofs.UI.ThemeRules

open Ideil.UI.ThemeRules

/-- The other mode of the other mode is the mode itself. -/
theorem other_other (m : ThemeMode) : m.other.other = m := by
  cases m <;> rfl

/-- A rule resolved for a mode has no mode-dependent part left: it is never a `dual`, however
deeply the duals were nested. -/
theorem inMode_ne_dual (m : ThemeMode) (r d l : Rule) : r.inMode m ≠ .dual d l := by
  induction r with
  | dual d' l' ihd ihl =>
    simp only [Rule.inMode]
    split
    · exact ihd
    · exact ihl
  | _ => simp [Rule.inMode]

/-- Resolving a rule for a mode twice is resolving it once. -/
theorem inMode_inMode (m : ThemeMode) (r : Rule) : (r.inMode m).inMode m = r.inMode m := by
  induction r with
  | dual d l ihd ihl =>
    simp only [Rule.inMode]
    split
    · exact ihd
    · exact ihl
  | _ => rfl

-- The statements are not vacuous: a nested dual resolves to its dark part's dark part.
example : (Rule.dual (.dual (.step .s0) .none) .none).inMode .dark = .step .s0 := rfl

end IdeilProofs.UI.ThemeRules
