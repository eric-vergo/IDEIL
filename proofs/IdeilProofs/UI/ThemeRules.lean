/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeRules

/-!
# Theme modes and mode-dependent rules

These are properties of `Ideil.UI.ThemeRules`. The other mode of the other mode is the mode
itself, thus the light and dark modes are a pair. When the rule of a slot is resolved for a mode
(`Rule.inMode`), no mode-dependent rule stays. Thus a second resolution changes nothing.

## Main statements

* `IdeilProofs.UI.ThemeRules.other_other`: `ThemeMode.other` is an involution.
* `IdeilProofs.UI.ThemeRules.inMode_ne_dual`: a resolved rule is never `dual`.
* `IdeilProofs.UI.ThemeRules.inMode_inMode`: a resolution two times is the same as a resolution
  one time.
-/

namespace IdeilProofs.UI.ThemeRules

open Ideil.UI.ThemeRules

/-- The other mode of the other mode is the mode itself. -/
theorem other_other (m : ThemeMode) : m.other.other = m := by
  cases m <;> rfl

/-- A rule resolved for a mode has no mode-dependent part. It is never a `dual`, at all depths of
nested duals. -/
theorem inMode_ne_dual (m : ThemeMode) (r d l : Rule) : r.inMode m ≠ .dual d l := by
  induction r with
  | dual d' l' ihd ihl =>
    simp only [Rule.inMode]
    split
    · exact ihd
    · exact ihl
  | _ => simp [Rule.inMode]

/-- The resolution of a rule for a mode two times is the same as the resolution one time. -/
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
