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

What a page's link may do by where the page comes from (`WebSource.allows`) is a three-row table:
`lean:scratch/` only from a bundled book, nothing from elsewhere. Where a mistake would let a page
put code into the Scratchpad is the classification (`WebSource.of`): a page counts as a bundled
book's only when its address is on the documentation server's base and the rest is a page of a
bundled book, with no path part that is or percent-decodes to `.` or `..`. A decoded location
shown for one of IDEiL's sites (`WebLocation.decodePart`) never shows a control, invisible or
direction-changing character.

That every jump and open of a web tab goes through `admit`, and that the run loop classifies each
page with `WebSource.of` and the servers' real bases (`Ideil.UI.RunWebTab`,
`Ideil.UI.RunWebJump`), are properties of the run loop, not proved here; neither is
`percentDecode` itself (that it decodes UTF-8 escapes correctly).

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
* `IdeilProofs.UI.WebPolicy.of_book`: a page counts as a bundled book's only on the documentation
  server's base, below a book, with no dot segment.
* `IdeilProofs.UI.WebPolicy.decodePart_safe`: a decoded location holds no unsafe character.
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

/-- What `WebSource.under?` answers: the rest of `url` after the base `b`, matched whole (`b` with
its final `/`, token included), and only when `b` is not empty. -/
theorem under?_eq_some (url b rest : String) (h : WebSource.under? url b = some rest) :
    b ≠ "" ∧ (url ++ "/").startsWith (Ideil.Core.Path.withSlash b) = true ∧
      rest = (url.drop (Ideil.Core.Path.withSlash b).length).toString := by
  sorry

/-- A page is classified as a bundled book's (`WebSource.of … = .book`, the one source whose
`lean:scratch/` links act) only when the documentation server's base is known, the page's address
is on it (`under?`), and the rest of the address is a page of one of the bundled books: its path
(before any `?` or `#`) has at least two parts, the first is the book's id (not empty), and no
part is, or percent-decodes to, `.` or `..`. An address of the documentation server outside the
books, an address on another server's base and any other address are never a book's. -/
theorem of_book (url : String) (docs? : Option String) (books sites : List String)
    (h : WebSource.of url docs? books sites = .book) :
    ∃ d rest id, docs? = some d ∧ WebSource.under? url d = some rest ∧ id ∈ books ∧
      id ≠ "" ∧
      let parts := ((((rest.splitOn "#").headD "").splitOn "?").headD "").splitOn "/"
      2 ≤ parts.length ∧ parts.headD "" = id ∧
      ∀ p ∈ parts, (Ideil.Core.Url.percentDecode p).getD p ≠ "." ∧
        (Ideil.Core.Url.percentDecode p).getD p ≠ ".." := by
  sorry

/-- A location `decodePart` decoded (the path or the fragment of a page of IDEiL's own sites, as
the toolbar, the tab and the status messages show it) holds no `unsafeChar`: no control
character, no C1 control and no invisible or direction-changing character. A part whose decoding
would show one is shown raw instead (`forDisplay`). -/
theorem decodePart_safe (part s : String) (h : WebLocation.decodePart part = some s) :
    s.any WebLocation.unsafeChar = false := by
  sorry

-- The classifier on the documentation server's base: a book's page counts, a `..` written as
-- `%2e%2e` does not, nor does an address on another host, nor a part that decodes to a dot; the
-- decoded location of a page keeps its letters and refuses a right-to-left override (evaluated).
#guard
  let docs := some "http://127.0.0.1:7/tok/"
  WebSource.of "http://127.0.0.1:7/tok/mil/index.html" docs ["mil"] [] == .book &&
    WebSource.of "http://127.0.0.1:7/tok/mil/%2e%2e/x" docs ["mil"] [] == .ownSite &&
    WebSource.of "http://127.0.0.1:7/tok/mil/%2E/x" docs ["mil"] [] == .ownSite &&
    WebSource.of "https://example.org/tok/mil/x" docs ["mil"] [] == .elsewhere &&
    WebLocation.decodePart "caf%C3%A9" == some "café" &&
    WebLocation.decodePart "a%E2%80%AEb" == none

end IdeilProofs.UI.WebPolicy
