/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.WebPolicy

/-!
# The web tabs' gate

Properties of `Ideil.UI.WebGate`, the decision about what a page in a web tab may make IDEiL do:
a `lean:` / `ideil:` jump or an external open is allowed only after a press in the page that IDEiL
recorded, at most `pressWindowMs` before; one press allows one action; and the external opens of
a tab never number more than `openLimit` in any window of `openWindowMs`.

That every jump and open of a web tab goes through `admit` is a property of the run loop
(`Ideil.UI.RunWebTab`, `Ideil.UI.RunWebJump`), which is not proved here. The display rule for a
site's location (`WebLocation.shown`, `decodePart`) is not proved either: its scanner is a `while`
loop, which a proof cannot unfold.

## Main statements

* `IdeilProofs.UI.WebPolicy.admit_allow_recent`: an allowed action had an unused press at most
  `pressWindowMs` before.
* `IdeilProofs.UI.WebPolicy.admit_uses_press`: after an action is allowed (or refused for the
  limit), the next request is refused until the page is pressed again.
* `IdeilProofs.UI.WebPolicy.admit_opens_bounded`: the record never counts more than `openLimit`
  external opens in any window, from the empty record on, whatever the requests and the clock.
-/

namespace IdeilProofs.UI.WebPolicy

open Ideil.UI

/-- An action is allowed only when the record holds a press, unused, at most `pressWindowMs`
before `now` and not after it. -/
theorem admit_allow_recent (g : WebGate) (a : WebAct) (now : Nat)
    (h : (g.admit a now).1 = .allow) :
    ∃ t, g.pressAt? = some t ∧ t ≤ now ∧ now ≤ t + WebGate.pressWindowMs := by
  sorry

/-- A press allows one action: once a request was allowed (or refused for the open limit, which
uses the press up too), every following request is refused for want of a press, until the page
is pressed again. -/
theorem admit_uses_press (g : WebGate) (a : WebAct) (now : Nat)
    (h : (g.admit a now).1 ≠ .noPress) (a' : WebAct) (later : Nat) :
    ((g.admit a now).2.admit a' later).1 = .noPress := by
  sorry

/-- The external opens counted at every time are at most `openLimit` (the invariant of
`admit_opens_bounded`). -/
def Bounded (g : WebGate) : Prop := ∀ t, (g.recentOpens t).length ≤ WebGate.openLimit

/-- The empty record and a press keep `Bounded`. -/
theorem bounded_empty : Bounded {} := by
  sorry

/-- A press keeps `Bounded`. -/
theorem bounded_press (g : WebGate) (now : Nat) (h : Bounded g) : Bounded (g.press now) := by
  sorry

/-- `admit` keeps `Bounded`: at no time do more than `openLimit` allowed external opens lie in one
window of `openWindowMs`, whatever the requests and in whatever order the clock gives their
times. With `bounded_empty` and `bounded_press`, every record a tab reaches is bounded. -/
theorem admit_opens_bounded (g : WebGate) (a : WebAct) (now : Nat) (h : Bounded g) :
    Bounded (g.admit a now).2 := by
  sorry

/-- A press 1 ms before allows a jump, and the second jump on that press is refused. -/
example : (((({} : WebGate).press 5).admit .jump 6).1 = .allow) ∧
    (((({} : WebGate).press 5).admit .jump 6).2.admit .jump 7).1 = .noPress := by
  sorry

/-- A fourth pressed external open within the window is refused for the limit. -/
example : ((({ opens := [1, 2, 3] } : WebGate).press 4).admit .openExternal 5).1 = .tooMany := by
  sorry

end IdeilProofs.UI.WebPolicy
