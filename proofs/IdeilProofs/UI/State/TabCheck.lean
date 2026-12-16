/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.TabCheck

/-!
# The double tick of a tab

This is a property of `Ideil.UI.State.tabCheck?`, the function that gives the check state that the
tab of a document shows. The double tick is its state `passed`. The statement says what a tab that
shows it rests on:

* the tab is the followed tab (`State.follows`);
* the engine item of the tab's verdict is `ready` for the current generation of its text, so it
  is not `uncovered`, `seen` or any other item;
* the rule of the tick holds for the tab as it is now (`EditorDoc.recheckAccepted`): no line of a
  check in progress, the buffer saved, and con-leche's acceptance of that same generation;
* its diagnostics name no error and no warning.

## Main statements

* `IdeilProofs.UI.State.TabCheck.tabCheck?_passed`: a tab whose check state is `passed` meets all
  of the conditions above.
-/

namespace IdeilProofs.UI.State.TabCheck

open Ideil.UI

/-- `checkOf` is `passed` only with no error and no warning, on the acceptance that the re-check
item says. -/
private theorem checkOf_passed {ds : Array Diag} {k : State.KernelSays} {r : String}
    (h : State.checkOf ds k = some (.passed r)) :
    State.diagCounts ds = (0, 0) ∧ k.accepted? = some r := by
  unfold State.checkOf at h
  repeat' split at h
  all_goals simp_all [State.partlyJudgedTab]

/-- What the re-check says (`kernelOf`) has an acceptance only when the re-check item is an
acceptance of that generation of a saved buffer (`DocVerdict.checkAccepts`). -/
private theorem kernelOf_accepted {gen : Nat} {dirty : Bool} {c? : Option (CheckRun × Nat)}
    {decl? : Option UIDeclStatuses} {r : String}
    (h : (State.kernelOf gen dirty c? decl?).accepted? = some r) :
    DocVerdict.checkAccepts c? gen dirty = true := by
  unfold State.kernelOf at h
  simp only at h
  split at h <;> simp_all

/-- The verdict `v` as a tab that is not followed reads it (`DocVerdict.notFollowed`) has no engine
item `ready`, of any generation `g`. -/
theorem notFollowed_engine (v : DocVerdict) (g : Nat) :
    v.notFollowed.engine ≠ some (.ready, g) := by
  unfold DocVerdict.notFollowed
  rcases v.engine with _ | ⟨e, n⟩
  · simp
  · cases e <;> simp

/-- If the verdict that state `s` gives tab `d` (`State.verdictOf`) has the engine item `ready`
of generation `g`, then `d` is the followed tab (`State.follows`). -/
theorem follows_of_ready {s : State} {d : EditorDoc} {g : Nat}
    (h : (s.verdictOf d).engine = some (.ready, g)) : s.follows d = true := by
  unfold State.verdictOf at h
  cases hf : s.follows d
  · simp only [hf] at h
    exact absurd h (notFollowed_engine _ g)
  · rfl

/-- If the engine item of verdict `v` is `ready` for generation `g` by its own test
(`DocVerdict.finishedAt`), then it is `ready` of generation `g`. -/
theorem engine_of_finishedAt {v : DocVerdict} {g : Nat} (h : v.finishedAt g = true) :
    v.engine = some (.ready, g) := by
  unfold DocVerdict.finishedAt at h
  rcases he : v.engine with _ | ⟨e, n⟩
  · simp [he] at h
  · rw [he] at h
    -- (the engine items compare by their derived `==`)
    change ((e == EngineRun.ready) && (n == g)) = true at h
    rw [Bool.and_eq_true] at h
    have hn := beq_iff_eq.mp h.2
    subst hn
    cases e <;> first | rfl | exact absurd h.1 Bool.false_ne_true

/-- If the tab of document `i` shows the double tick (`tabCheck?` is `passed`), then the document
`d` at `i` is the followed tab, the engine item of its verdict is `ready` for its current text
generation, the rule of the tick holds for it (`EditorDoc.recheckAccepted`), and its diagnostics
count no error and no warning. -/
theorem tabCheck?_passed {s : State} {i : Nat} {route : String}
    (h : s.tabCheck? i = some (.passed route)) :
    ∃ d, s.docs[i]? = some d ∧ s.follows d ∧
      (s.verdictOf d).engine = some (.ready, d.editGen) ∧
      d.recheckAccepted (s.verdictOf d) ∧ State.diagCounts d.diagnostics = (0, 0) := by
  unfold State.tabCheck? at h
  cases hd : s.docs[i]? with
  | none => simp [hd] at h
  | some d =>
    refine ⟨d, rfl, ?_⟩
    simp only [hd, Option.bind_eq_bind, Option.bind_some, Option.bind_none, Option.pure_def] at h
    repeat' split at h
    all_goals simp_all [TabCheck.isProblem]
    -- the one branch left: the engine item `ready`, its check stated for this text
    rename_i hv hc
    obtain ⟨hdiag, hacc⟩ := checkOf_passed h
    have hca := kernelOf_accepted hacc
    simp [EditorDoc.checked, DocVerdict.finishedAt, hv] at hc
    -- (the engine items compare by their derived `==`: the pair's second parts are equal)
    have hg := hc.2
    change ((EngineRun.ready == EngineRun.ready) && (_ == d.editGen)) = true at hg
    rw [Bool.and_eq_true] at hg
    have he := beq_iff_eq.mp hg.2
    subst he
    refine ⟨follows_of_ready hv, rfl, ?_, hdiag⟩
    simp [EditorDoc.recheckAccepted, DocVerdict.recheckAccepted, DocVerdict.finishedAt, hv, hc,
      hca]

/-- The row of the board for the tab `uid` of `/w/<name>`: the engine item `e` and con-leche's
acceptance, both of generation `0`. -/
private def rowOf (name : String) (uid : Nat) (e : EngineRun) : Board.Row :=
  { path := s!"/w/{name}", uid, verdict := { engine := some (e, 0), check := some (.accepted, 0) } }

/-- A state with one Lean tab, `/w/a.lean`, whose row of the board holds the engine item `e` and
con-leche's acceptance. -/
private def oneTab (e : EngineRun) : State :=
  { docs := #[({ doc := { path := "/w/a.lean" }, uid := 1 } : EditorDoc).readText ""]
    board := Board.ofRows #[rowOf "a.lean" 1 e] }

/-- `oneTab .ready` with a second tab, `/w/b.lean`, that is not followed, whose row of the board
says the same. -/
private def twoTabs : State :=
  { oneTab .ready with
    docs := #[({ doc := { path := "/w/a.lean" }, uid := 1 } : EditorDoc).readText "",
      ({ doc := { path := "/w/b.lean" }, uid := 2 } : EditorDoc).readText ""]
    board := Board.ofRows #[rowOf "a.lean" 1 .ready, rowOf "b.lean" 2 .ready] }

-- The hypothesis can be met: the tab of a ready engine item with con-leche's acceptance shows the
-- double tick (evaluated).
#guard (oneTab .ready).tabCheck? 0 matches some (.passed _)

-- And it fails on the same acceptance where the engine item is not `ready`: an engine item
-- `uncovered` (not every input watched) shows the neutral state with the reason; a tab that is
-- not followed reads its row's `ready` as `seen` (evaluated).
#guard (oneTab (.uncovered "x")).tabCheck? 0 == some (.uncovered "x")
#guard twoTabs.tabCheck? 0 matches some (.passed _)
#guard twoTabs.tabCheck? 1 == some .seen

end IdeilProofs.UI.State.TabCheck
