/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.WebPolicy

/-!
# The gate of the web tabs

These are properties of `Ideil.UI.WebGate`. This decision sets what a page in a web tab can make
IDEiL do:

* IDEiL permits a `lean:` / `ideil:` jump or an external open only after a press in the page. IDEiL
  must record this press at most `pressWindowMs` before.
* One press permits one action.
* The external opens of a tab are never more than `openLimit` in a window of `openWindowMs`.

The source of a page sets what its links can do (`WebSource.allows`). This is a three-row table:
`lean:scratch/` only from a bundled book, and nothing from other sources. Thus a page can put code
into the Scratchpad only through a mistake in the classification (`WebSource.of`). A page counts
as the page of a bundled book only in this case. Its address is on the base of the documentation
server, and the rest is a page of a bundled book. Also, no path part is `.` or `..`, or
percent-decodes to `.` or `..`.

A decoded location shown for one of the sites of IDEiL (`WebLocation.decodePart`) never shows a
control, invisible or direction-changing character.

These facts are properties of the run loop, and they are not proved here:

* each jump and open of a web tab goes through `admit`;
* the run loop classifies each page with `WebSource.of` and the real bases of the servers
  (`Ideil.UI.RunWebTab`, `Ideil.UI.RunWebJump`).

`percentDecode` itself is also not proved here (that it decodes UTF-8 escapes correctly).

## Main statements

* `IdeilProofs.UI.WebPolicy.admit_allow_recent`: an allowed action had an unused press at most
  `pressWindowMs` before.
* `IdeilProofs.UI.WebPolicy.admit_uses_press`: after an action is allowed (or refused for the
  limit), the next request is refused until the next press in the page.
* `IdeilProofs.UI.WebPolicy.admit_opens_bounded`: from the empty record on, and for all requests,
  the record never counts more than `openLimit` external opens in a window.
* `IdeilProofs.UI.WebPolicy.allows_scratch_book`: only a page of a bundled book can put code into
  the Scratchpad.
* `IdeilProofs.UI.WebPolicy.allows_elsewhere`: no link of an internet page or a file acts.
* `IdeilProofs.UI.WebPolicy.of_book`: a page counts as the page of a bundled book only if three
  things are true. It is on the base of the documentation server, it is below a book, and it has no
  dot segment.
* `IdeilProofs.UI.WebPolicy.decodePart_safe`: a decoded location holds no unsafe character.
-/

namespace IdeilProofs.UI.WebPolicy

open Ideil.UI

/-- An action is allowed only when the record holds an unused press at a time `t`, with
`t ≤ now ≤ t + pressWindowMs`. -/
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

/-- A press permits one action. After a request is allowed, or refused for the open limit, the
next request is refused because there is no press (`.noPress`). A refusal for the open limit also
uses the press. -/
theorem admit_uses_press (g : WebGate) (a : WebAct) (now : Nat)
    (h : (g.admit a now).1 ≠ .noPress) (a' : WebAct) (later : Nat) :
    ((g.admit a now).2.admit a' later).1 = .noPress := by
  unfold WebGate.admit at h ⊢
  split at h <;> rename_i hv
  · simp [WebGate.verdict, WebGate.recent]
  · simp [WebGate.verdict, WebGate.recent]
  · simp at h

/-- The property that the external opens counted at every time are at most `openLimit` (the
invariant of `admit_opens_bounded`). -/
def Bounded (g : WebGate) : Prop := ∀ t, (g.recentOpens t).length ≤ WebGate.openLimit

/-- The record of a new tab (no opens yet) counts no more than `openLimit` opens in any window.
That is, it is `Bounded`. -/
theorem bounded_empty : ∀ t, (({} : WebGate).recentOpens t).length ≤ WebGate.openLimit := by
  intro t
  simp [WebGate.recentOpens, WebGate.openLimit]

/-- A press keeps `Bounded`. -/
theorem bounded_press (g : WebGate) (now : Nat) (h : Bounded g) : Bounded (g.press now) :=
  h

/-- For all requests and times, `admit` keeps `Bounded`. With `bounded_empty` and `bounded_press`,
the record of each tab never counts more than `openLimit` opens in a window of `openWindowMs`.
This is true after any sequence of presses and requests. The record forgets an open after the open
has left the window at the time of a later request. Thus, if the clock of the shell never goes
back, this is a limit on the opens allowed in each window. A clock that goes back is not covered.
-/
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

/-- A `lean:scratch/` link (`scratch`) acts only on a page of a bundled book (`.book`). -/
theorem allows_scratch_book (src : WebSource) (h : src.allows true = true) : src = .book := by
  cases src <;> simp_all [WebSource.allows]

/-- No link of a page from other sources (an internet page, a file) acts, for all requests. -/
theorem allows_elsewhere (scratch : Bool) : WebSource.allows .elsewhere scratch = false := rfl

/-- A hex digit is a character between `0` and `f`. -/
private theorem hexVal?_toNat (c : Char) (x : Nat) (h : Ideil.Core.Hex.hexVal? c = some x) :
    0x30 ≤ c.toNat ∧ c.toNat ≤ 0x66 := by
  have e (a b : Char) : a ≤ b ↔ a.toNat ≤ b.toNat := by
    rw [Char.le_def, UInt32.le_iff_toNat_le]; rfl
  unfold Ideil.Core.Hex.hexVal? at h
  simp only [Bool.and_eq_true, decide_eq_true_eq, e] at h
  have h0 : ('0' : Char).toNat = 0x30 := rfl
  have h9 : ('9' : Char).toNat = 0x39 := rfl
  have ha : ('a' : Char).toNat = 0x61 := rfl
  have hf : ('f' : Char).toNat = 0x66 := rfl
  have hA : ('A' : Char).toNat = 0x41 := rfl
  have hF : ('F' : Char).toNat = 0x46 := rfl
  rw [h0, h9, ha, hf, hA, hF] at h
  split at h
  · omega
  · split at h
    · omega
    · split at h
      · omega
      · simp at h

/-- A printable ASCII character is not an `unsafeChar`. -/
private theorem safe_of (c : Char) (h1 : 0x20 ≤ c.toNat) (h2 : c.toNat < 0x7F) :
    WebLocation.unsafeChar c = false := by
  have : c.toNat < 0xAD := by omega
  simp only [WebLocation.unsafeChar, Ideil.Core.Invisible.isFlagged, Ideil.Core.Invisible.kind?,
    this, ↓reduceIte, Option.isSome_none, Bool.or_false]
  have h3 : ¬ 127 ≤ c.toNat := by omega
  simp only [Bool.or_eq_false_iff, decide_eq_false_iff_not, h3, decide_false, Bool.false_and,
    and_true]
  omega

/-- The escapes `chunksOf` keeps as written (`%` and two hex digits) hold no `unsafeChar`. -/
private theorem chunksOf_kept_safe (cs run : List Char) :
    ∀ t, (true, t) ∈ WebLocation.chunksOf cs run → t.toList.any WebLocation.unsafeChar = false := by
  induction cs, run using WebLocation.chunksOf.induct with
  | case1 run => simp [WebLocation.chunksOf]
  | case2 a b rest run x y _ _ hk ih =>
    intro t ht
    simp only [WebLocation.chunksOf, *, ↓reduceIte, List.mem_cons, Prod.mk.injEq, true_and] at ht
    rcases ht with ⟨h, -⟩ | rfl | ht
    · cases h
    · have ha := hexVal?_toNat a x (by assumption)
      have hb := hexVal?_toNat b y (by assumption)
      have hp : WebLocation.unsafeChar '%' = false := by decide
      simp [hp, safe_of a (by omega) (by omega), safe_of b (by omega) (by omega)]
    · exact ih t ht
  | case3 a b rest run x y _ _ hk ih =>
    intro t ht
    simp only [WebLocation.chunksOf, *, ↓reduceIte, Bool.false_eq_true] at ht
    exact ih t ht
  | case4 a b rest run h ih =>
    intro t ht
    apply ih t
    have e : WebLocation.chunksOf ('%' :: a :: b :: rest) run =
        WebLocation.chunksOf (a :: b :: rest) ('%' :: run) := by
      rcases ha : Ideil.Core.Hex.hexVal? a with _ | x <;>
        rcases hb : Ideil.Core.Hex.hexVal? b with _ | y
      · simp [WebLocation.chunksOf, ha]
      · simp [WebLocation.chunksOf, ha]
      · simp [WebLocation.chunksOf, ha, hb]
      · exact (h x y ha hb).elim
    rwa [e] at ht
  | case5 c rest run h ih =>
    intro t ht
    apply ih t
    have e : WebLocation.chunksOf (c :: rest) run = WebLocation.chunksOf rest (c :: run) := by
      rcases rest with _ | ⟨a, _ | ⟨b, r⟩⟩
      · simp [WebLocation.chunksOf]
      · simp [WebLocation.chunksOf]
      · by_cases hc : c = '%'
        · exact absurd rfl (h a b r hc)
        · simp [WebLocation.chunksOf]
    rwa [e] at ht

/-- This is the answer of `WebSource.under?`. It is the rest of `url` after the base `b`, matched
whole (`b` with its final `/`, token included). It answers only when `b` is not empty. -/
theorem under?_eq_some (url b rest : String) (h : WebSource.under? url b = some rest) :
    b ≠ "" ∧ (url ++ "/").startsWith (Ideil.Core.Path.withSlash b) = true ∧
      rest = (url.drop (Ideil.Core.Path.withSlash b).length).toString := by
  unfold WebSource.under? at h
  split at h
  · simp at h
  · rename_i hb
    dsimp only at h
    split at h
    · rename_i hs
      simp only [Option.some.injEq] at h
      exact ⟨by simpa using hb, hs, h.symm⟩
    · simp at h

/-- A page is classified as the page of a bundled book (`WebSource.of … = .book`) only in this
case. This is the one source whose `lean:scratch/` links act. The base of the documentation server
is known, and the address of the page is on it (`under?`). The rest of the address is a page of
one of the bundled books:

* its path (before any `?` or `#`) has at least two parts;
* the first part is the id of the book (not empty);
* no part is `.` or `..`, or percent-decodes to `.` or `..`.

Thus an address of the documentation server outside the books is never the page of a book. An
address on the base of a different server, and all other addresses, are also never the page of a
book. -/
theorem of_book (url : String) (docs? : Option String) (books sites : List String)
    (h : WebSource.of url docs? books sites = .book) :
    ∃ d rest id, docs? = some d ∧ WebSource.under? url d = some rest ∧ id ∈ books ∧
      id ≠ "" ∧
      let parts := ((((rest.splitOn "#").headD "").splitOn "?").headD "").splitOn "/"
      2 ≤ parts.length ∧ parts.headD "" = id ∧
      ∀ p ∈ parts, (Ideil.Core.Url.percentDecode p).getD p ≠ "." ∧
        (Ideil.Core.Url.percentDecode p).getD p ≠ ".." := by
  unfold WebSource.of at h
  split at h
  · rename_i rest hr
    split at h
    · rename_i hany
      obtain ⟨id, hid, hin⟩ := List.any_eq_true.mp hany
      obtain ⟨d, hd, hu⟩ := Option.bind_eq_some_iff.mp hr
      refine ⟨d, rest, id, hd, hu, hid, ?_⟩
      simp only [WebSource.inBook, Bool.and_eq_true, Bool.not_eq_true', decide_eq_true_eq,
        List.any_eq_false, beq_iff_eq] at hin
      obtain ⟨⟨⟨hne, hlen⟩, hhd⟩, hdot⟩ := hin
      refine ⟨by simpa using hne, hlen, hhd, fun p hp => ?_⟩
      have := hdot p hp
      simp only [Bool.or_eq_true, beq_iff_eq, not_or] at this
      exact this
    · simp at h
  · split at h <;> simp at h

/-- A location that `decodePart` decoded holds no `unsafeChar`. That is, it holds no control
character, no C1 control and no invisible or direction-changing character. The location is the
path or the fragment of a page of the sites of IDEiL. The toolbar, the tab and the status messages
show it. If the decoded form of a part has such a character, the part is shown raw
(`forDisplay`). -/
theorem decodePart_safe (part s : String) (h : WebLocation.decodePart part = some s) :
    s.any WebLocation.unsafeChar = false := by
  have hany (t : String) : t.any WebLocation.unsafeChar = t.toList.any WebLocation.unsafeChar :=
    String.contains_bool_eq
  rw [hany]
  unfold WebLocation.decodePart at h
  have hk := chunksOf_kept_safe part.toList []
  generalize WebLocation.chunksOf part.toList [] = cs at h hk
  revert hk
  suffices ∀ (out : String), out.toList.any WebLocation.unsafeChar = false →
      (∀ t, (true, t) ∈ cs → t.toList.any WebLocation.unsafeChar = false) →
      cs.foldlM (init := out) (fun out (kept, t) =>
        if kept then some (out ++ t) else
        match Ideil.Core.Url.percentDecode t with
        | some d => if d.any WebLocation.unsafeChar then none else some (out ++ d)
        | none => none) = some s → s.toList.any WebLocation.unsafeChar = false from
    fun hk => this "" rfl hk h
  clear h
  induction cs with
  | nil =>
    intro out ho _ h
    simp only [List.foldlM_nil, Option.pure_def, Option.some.injEq] at h
    exact h ▸ ho
  | cons x rest ih =>
    intro out ho hk h
    obtain ⟨kept, t⟩ := x
    simp only [List.foldlM_cons, Option.bind_eq_bind] at h
    obtain ⟨out', h1, h2⟩ := Option.bind_eq_some_iff.mp h
    refine ih out' ?_ (fun t' ht' => hk t' (List.mem_cons_of_mem _ ht')) h2
    split at h1
    · rename_i hkept
      subst hkept
      simp only [Option.some.injEq] at h1
      subst h1
      simp only [String.toList_append, List.any_append, ho, hk t (List.mem_cons_self ..),
        Bool.or_self]
    · split at h1
      · rename_i d _
        split at h1
        · simp at h1
        · rename_i hd
          simp only [Option.some.injEq] at h1
          subst h1
          rw [hany] at hd
          simp only [String.toList_append, List.any_append, ho, Bool.false_or]
          simpa using hd
      · simp at h1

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
