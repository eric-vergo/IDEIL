/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View.StatusBar
import IdeilProofs.UI.State.TabCheck

/-!
# The tick of the status bar's check item

These are properties of `Ideil.UI.checkForm`, which decides how the check item of the status bar
shows the re-check's label (`checkShown`). Only its form `asIs` shows the label's own `✓`; the other
forms are fixed texts, or the label with `partial` in the place of the `✓`. The statements say what
the label shown as it is rests on:

* a label with a `✓` (`hasTick`): the active document is the followed tab, the engine item of its
  verdict is `ready` for the current generation of its text, the rule of the tick holds for it
  (`EditorDoc.recheckAccepted`), the file was checked with the settings of its project, and its
  diagnostics name no error;
* the label of a file that the re-check judged in part (`CheckRun.acceptedExcept`): the same, with
  the rule of the judged part (`EditorDoc.judgedAccepted`) in the place of the rule of the tick.

## Main statements

* `IdeilProofs.UI.View.StatusBar.checkForm_asIs_tick`: a label with a `✓` shown as it is meets the
  conditions above.
* `IdeilProofs.UI.View.StatusBar.checkForm_asIs_partlyJudged`: the label of a file judged in part,
  shown as it is, meets the conditions above.
-/

namespace IdeilProofs.UI.View.StatusBar

open Ideil.UI IdeilProofs.UI.State.TabCheck

/-- The rule of the tick for tab `d` under verdict `v` (`EditorDoc.recheckAccepted`) has the engine
item `ready` for the current generation of the text of `d`. -/
private theorem ready_of_recheckAccepted {d : EditorDoc} {v : DocVerdict}
    (h : d.recheckAccepted v = true) : v.engine = some (.ready, d.editGen) := by
  apply engine_of_finishedAt
  simp only [EditorDoc.recheckAccepted, DocVerdict.recheckAccepted, Bool.and_eq_true] at h
  exact h.2.1

/-- The rule of the judged part for tab `d` under verdict `v` (`EditorDoc.judgedAccepted`) has the
engine item `ready` for the current generation of the text of `d`. -/
private theorem ready_of_judgedAccepted {d : EditorDoc} {v : DocVerdict}
    (h : d.judgedAccepted v = true) : v.engine = some (.ready, d.editGen) := by
  apply engine_of_finishedAt
  simp only [EditorDoc.judgedAccepted, DocVerdict.judgedAccepted, Bool.and_eq_true] at h
  exact h.2.1

/-- The rule of the tick for tab `d` under verdict `v` (`EditorDoc.recheckAccepted`) implies the
rule of the judged part (`EditorDoc.judgedAccepted`). -/
private theorem judgedAccepted_of_recheckAccepted {d : EditorDoc} {v : DocVerdict}
    (h : d.recheckAccepted v = true) : d.judgedAccepted v = true := by
  simp only [EditorDoc.recheckAccepted, DocVerdict.recheckAccepted, DocVerdict.checkAccepts,
    Bool.and_eq_true] at h
  simp only [EditorDoc.judgedAccepted, DocVerdict.judgedAccepted, DocVerdict.judgedAccepts,
    Bool.and_eq_true, h.1, h.2.1, true_and]
  refine ⟨h.2.2.1, ?_⟩
  have hc := h.2.2.2
  rcases hv : v.check with _ | ⟨c, g⟩
  · rw [hv] at hc
    exact absurd hc Bool.false_ne_true
  · rw [hv] at hc
    -- (the re-check items compare by their derived `==`)
    change ((c == CheckRun.accepted) && (g == d.editGen)) = true at hc
    rw [Bool.and_eq_true] at hc
    cases c <;> first | exact hc.2 | exact absurd hc.1 Bool.false_ne_true

/-- If the check item of the bar shows its label as it is (`checkForm` is `asIs`) and the label
holds a `✓` (`hasTick`), then the active document is the followed tab, the engine item of its
verdict is `ready` for its current text generation, the rule of the tick holds for it
(`EditorDoc.recheckAccepted`), the engine item of the state is not `noProject`, and no diagnostic
is an error. -/
theorem checkForm_asIs_tick {s : State} (hf : checkForm s = .asIs)
    (ht : hasTick s.checkLabel) :
    s.follows s.cur ∧
      (s.verdictOf s.cur).engine = some (.ready, s.cur.editGen) ∧
      s.cur.recheckAccepted (s.verdictOf s.cur) ∧
      !(s.engineRun matches .noProject _) ∧
      !s.diagnostics.any (·.severity == .error) := by
  unfold checkForm at hf
  simp only [ht, Bool.not_true, Bool.false_and, Bool.false_eq_true, ↓reduceIte, Bool.true_and]
    at hf
  repeat' split at hf
  all_goals try simp_all
  -- the one branch left: the label shown as it is under the rule of the tick
  rename_i hacc _
  have he := ready_of_recheckAccepted hacc
  exact ⟨follows_of_ready he, he⟩

/-- If the check item of the bar shows its label as it is (`checkForm` is `asIs`) and the re-check
item of the state is an acceptance of a file judged in part (`CheckRun.acceptedExcept`), then the
active document is the followed tab, the engine item of its verdict is `ready` for its current
text generation, the rule of the judged part holds for it (`EditorDoc.judgedAccepted`), and the
engine item of the state is not `noProject`. -/
theorem checkForm_asIs_partlyJudged {s : State} (hf : checkForm s = .asIs)
    (hp : s.checkRun matches .acceptedExcept ..) :
    s.follows s.cur ∧
      (s.verdictOf s.cur).engine = some (.ready, s.cur.editGen) ∧
      s.cur.judgedAccepted (s.verdictOf s.cur) ∧
      !(s.engineRun matches .noProject _) := by
  by_cases ht : hasTick s.checkLabel = true
  · obtain ⟨hfo, he, hacc, hnp, -⟩ := checkForm_asIs_tick hf ht
    exact ⟨hfo, he, judgedAccepted_of_recheckAccepted hacc, hnp⟩
  · unfold checkForm at hf
    simp only [ht, Bool.not_false, Bool.true_and, Bool.false_eq_true, ↓reduceIte,
      Bool.false_and] at hf
    repeat' split at hf
    all_goals try simp_all
    -- the one branch left: the label shown as it is under the rule of the judged part
    rename_i hacc
    have he := ready_of_judgedAccepted hacc
    exact ⟨follows_of_ready he, he⟩

/-- The row of the board for the tab `1` of `/w/a.lean`: the engine item `e` and the re-check item
`c`, both of generation `0`. -/
private def rowOf (e : EngineRun) (c : CheckRun) : Board.Row :=
  { path := "/w/a.lean", uid := 1, verdict := { engine := some (e, 0), check := some (c, 0) } }

/-- A state with one Lean tab, `/w/a.lean`, whose row of the board holds the engine item `e` and
the re-check item `c`, both of generation `0`, and whose check label is `label`. -/
private def oneTab (e : EngineRun) (c : CheckRun) (label : String) : State :=
  { docs := #[({ doc := { path := "/w/a.lean" }, uid := 1 } : EditorDoc).readText ""]
    board := Board.ofRows #[rowOf e c]
    checkLabel := label }

/-- The label of con-leche's acceptance of a whole file. -/
private def tickLabel : String := "check: con-leche ✓ 2 (5 ms)"

/-- The label of con-leche's acceptance of a file judged in part. -/
private def partLabel : String := "check: partly judged: con-leche accepted 2, 1 not judged (5 ms)"

-- The hypotheses can be met: a ready tab with con-leche's acceptance shows the label with its `✓`
-- as it is; with an acceptance of a file judged in part, the label of the counts (evaluated).
#guard checkForm (oneTab .ready .accepted tickLabel) == .asIs
#guard hasTick tickLabel
#guard checkShown (oneTab .ready .accepted tickLabel) == tickLabel
#guard checkForm { oneTab .ready (.acceptedExcept 2 #[]) partLabel with
  checkRun := .acceptedExcept 2 #[] } == .asIs

-- And they fail where the engine item is not `ready`: an engine item `uncovered`, and a tab that
-- is not followed, which reads its row's `ready` as `seen`, show neither label (evaluated).
#guard checkForm (oneTab (.uncovered "x") .accepted tickLabel) == .notConfirmed
#guard checkForm { oneTab .ready .accepted tickLabel with drawingOther := true } == .notConfirmed
#guard checkForm { oneTab (.uncovered "x") (.acceptedExcept 2 #[]) partLabel with
  checkRun := .acceptedExcept 2 #[] } == .notConfirmed
#guard checkForm { oneTab .ready (.acceptedExcept 2 #[]) partLabel with
  checkRun := .acceptedExcept 2 #[], drawingOther := true } == .notConfirmed

end IdeilProofs.UI.View.StatusBar
