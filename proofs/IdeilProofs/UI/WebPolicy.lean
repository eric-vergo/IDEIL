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
(`Ideil.UI.RunWebTab`, `Ideil.UI.RunWebJump`), which is not proved here, nor is the display rule
for a site's location (`WebLocation.shown`, `decodePart`). What a page's link may do by where the
page comes from is: `lean:scratch/` only from a bundled book, nothing from elsewhere.

## Main statements

* `IdeilProofs.UI.WebPolicy.admit_allow_recent`: an allowed action had an unused press at most
  `pressWindowMs` before.
* `IdeilProofs.UI.WebPolicy.admit_uses_press`: after an action is allowed (or refused for the
  limit), the next request is refused until the page is pressed again.
* `IdeilProofs.UI.WebPolicy.admit_opens_bounded`: the record never counts more than `openLimit`
  external opens in a window, from the empty record on, whatever the requests.
* `IdeilProofs.UI.WebPolicy.allows_scratch_book`: only a bundled book's page may put code into the
  Scratchpad.
* `IdeilProofs.UI.WebPolicy.allows_elsewhere`: no link of an internet page or a file acts.
-/

namespace IdeilProofs.UI.WebPolicy

open Ideil.UI

/-- An action is allowed only when the record holds a press, unused, at most `pressWindowMs`
before `now` and not after it. -/
theorem admit_allow_recent (g : WebGate) (a : WebAct) (now : Nat)
    (h : (g.admit a now).1 = .allow) :
    ∃ t, g.pressAt? = some t ∧ t ≤ now ∧ now ≤ t + WebGate.pressWindowMs := by
  have hr : g.recent now = true := by
    cases hr : g.recent now
    · simp [WebGate.admit, WebGate.verdict, hr] at h
    · rfl
  unfold WebGate.recent at hr
  split at hr
  · rename_i t ht
    exact ⟨t, ht, by simpa using hr⟩
  · simp at hr

/-- A press allows one action: once a request was allowed (or refused for the open limit, which
uses the press up too), every following request is refused for want of a press, until the page
is pressed again. -/
theorem admit_uses_press (g : WebGate) (a : WebAct) (now : Nat)
    (h : (g.admit a now).1 ≠ .noPress) (a' : WebAct) (later : Nat) :
    ((g.admit a now).2.admit a' later).1 = .noPress := by
  unfold WebGate.admit at h ⊢
  split at h <;> rename_i hv
  · simp [WebGate.verdict, WebGate.recent]
  · simp [WebGate.verdict, WebGate.recent]
  · simp at h

/-- The external opens counted at every time are at most `openLimit` (the invariant of
`admit_opens_bounded`). -/
def Bounded (g : WebGate) : Prop := ∀ t, (g.recentOpens t).length ≤ WebGate.openLimit

/-- A new tab's record (no opens yet) is `Bounded`. -/
theorem bounded_empty : Bounded {} := by
  intro t
  simp [WebGate.recentOpens, WebGate.openLimit]

/-- A press keeps `Bounded`. -/
theorem bounded_press (g : WebGate) (now : Nat) (h : Bounded g) : Bounded (g.press now) :=
  h

/-- `admit` keeps `Bounded`, whatever the request and the time: with `bounded_empty` and
`bounded_press`, the record of every tab, after any sequence of presses and requests, never counts
more than `openLimit` opens in a window of `openWindowMs`. The record forgets an open once it has
left the window at the time of a later request, so with the shell's clock never going back this
bounds the opens allowed in every window; a clock that went back is not covered. -/
theorem admit_opens_bounded (g : WebGate) (a : WebAct) (now : Nat) (h : Bounded g) :
    Bounded (g.admit a now).2 := by
  intro t
  unfold WebGate.admit
  split
  · rename_i hv
    cases a with
    | jump => exact h t
    | openExternal =>
      have hlt : (g.recentOpens now).length < WebGate.openLimit := by
        simp only [WebGate.verdict] at hv
        split at hv
        · simp at hv
        · split at hv
          · assumption
          · simp at hv
      have hsub : ((g.recentOpens now).filter
          fun t' => t' ≤ t && t < t' + WebGate.openWindowMs).length ≤
          (g.recentOpens now).length := List.length_filter_le _ _
      show (List.filter _ (now :: g.recentOpens now)).length ≤ _
      rw [List.filter_cons]
      split <;> (try simp only [List.length_cons]) <;> omega
  · exact h t
  · exact h t

/-- A press 1 ms before allows a jump, and the second jump on that press is refused. -/
example : (((({} : WebGate).press 5).admit .jump 6).1 = .allow) ∧
    (((({} : WebGate).press 5).admit .jump 6).2.admit .jump 7).1 = .noPress := by
  decide

/-- A fourth pressed external open within the window is refused for the limit. -/
example : ((({ opens := [1, 2, 3] } : WebGate).press 4).admit .openExternal 5).1 = .tooMany := by
  decide

/-- A `lean:scratch/` link (`scratch`) acts only on a page of a bundled book. -/
theorem allows_scratch_book (src : WebSource) (h : src.allows true = true) : src = .book := by
  cases src <;> simp_all [WebSource.allows]

/-- No link of a page from elsewhere (an internet page, a file) acts, whatever it asks. -/
theorem allows_elsewhere (scratch : Bool) : WebSource.allows .elsewhere scratch = false := rfl

end IdeilProofs.UI.WebPolicy
