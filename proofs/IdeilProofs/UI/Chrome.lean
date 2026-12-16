/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Types
import Ideil.UI.Chrome
import IdeilProofs.UI.State.TabCheck

/-!
# The double tick beside a declaration

This is a property of `Ideil.UI.Chrome.declMark`, the function that gives the mark that the gutter
of the active document shows beside the declaration that starts on a line. The double tick is its
kind `proved`. The statement says what that mark rests on:

* the active document is the followed tab (`State.follows`);
* the engine item of its verdict is `ready` for the current generation of its text, so it is not
  `uncovered`, `seen` or any other item;
* the rule of the judged part holds for the tab as it is now (`EditorDoc.judgedAccepted`): no line
  of a check in progress, the buffer saved, and con-leche's acceptance of that same generation;
* the declaration statuses are of that engine run and of that generation
  (`EditorDoc.declCurrent`), and of the visit that the engine confirmed
  (`DocVerdict.confirmsStatuses`);
* the declaration shown has constants, and no item that con-leche does not judge.

## Main statements

* `IdeilProofs.UI.Chrome.declMark_proved`: a declaration whose mark is the double tick meets all of
  the conditions above.
-/

namespace IdeilProofs.UI.Chrome

open Ideil.UI Ideil.UI.Chrome IdeilProofs.UI.State.TabCheck

/-- The derived `==` of mark kinds is equality, so `simp` can read the tests of `declMark` on a
known kind without evaluating them. -/
private instance : LawfulBEq MarkKind where
  eq_of_beq {a b} h := by
    cases a <;> cases b <;> first | rfl | exact absurd h Bool.false_ne_true
  rfl {a} := by cases a <;> rfl

/-- The glyph of declaration `x` is the double tick (`declGlyph` of kind `proved`) only when the
second checker's word on it is `verified`. -/
private theorem declGlyph_proved {x : UIDeclStatus} {g : String}
    (h : declGlyph x = some (g, .proved)) : x.kernel = .verified := by
  unfold declGlyph at h
  repeat' split at h
  all_goals try simp_all
  -- the branch of the double tick: the derived `==` of the word said `verified`
  rename_i hv
  revert hv
  cases x.kernel <;> intro hv <;> first | rfl | exact absurd hv Bool.false_ne_true

/-- What the rule of the document says of declaration `x` of tab `d` under verdict `v`
(`EditorDoc.declKernel`) is `verified` only for current statuses, under the rule of the judged
part, and for a declaration with constants and no item that is not judged. -/
private theorem declKernel_verified {d : EditorDoc} {v : DocVerdict} {x : UIDeclStatus}
    (h : d.declKernel v x = .verified) :
    d.declCurrent v ∧ d.judgedAccepted v ∧ x.unjudged.isEmpty ∧ !x.constants.isEmpty := by
  unfold EditorDoc.declKernel at h
  repeat' split at h
  all_goals simp_all

/-- The declaration that `declShown` gives is a declaration of the statuses with the word that
the rule of the document says of it (`EditorDoc.declKernel`). -/
private theorem declShown_kernel {s : State} {line : Nat} {x : UIDeclStatus}
    (h : declShown s line = some x) :
    ∃ y, x.kernel = s.cur.declKernel (s.verdictOf s.cur) y ∧ x.unjudged = y.unjudged ∧
      x.constants = y.constants := by
  unfold declShown at h
  simp only [Option.bind_eq_bind, Option.bind_eq_some_iff] at h
  obtain ⟨_, _, y, _, _, _, h⟩ := h
  split at h
  · exact absurd h (by simp)
  · cases h
    exact ⟨y, rfl, rfl, rfl⟩

/-- If the gutter of the active document of `s` shows the double tick beside the declaration of
line `line` (`declMark` is of kind `proved`), then the active document is the followed tab, the
engine item of its verdict is `ready` for its current text generation, the rule of the judged part
holds for it (`EditorDoc.judgedAccepted`), its declaration statuses are current
(`EditorDoc.declCurrent`) and of the confirmed visit (`DocVerdict.confirmsStatuses`), and the
declaration shown (`declShown`) is `verified`, with constants and no item that is not judged. -/
theorem declMark_proved {s : State} {line : Nat} {g : String}
    (h : declMark s line = some (g, .proved)) :
    s.follows s.cur ∧
      (s.verdictOf s.cur).engine = some (.ready, s.cur.editGen) ∧
      s.cur.judgedAccepted (s.verdictOf s.cur) ∧
      s.cur.declCurrent (s.verdictOf s.cur) ∧
      (s.verdictOf s.cur).confirmsStatuses (s.cur.declStatus.bind (·.run?)) ∧
      ∃ x, declShown s line = some x ∧ x.kernel = .verified ∧ x.unjudged.isEmpty ∧
        !x.constants.isEmpty := by
  unfold declMark at h
  cases hs : declShown s line with
  | none => simp [hs] at h
  | some x =>
    simp only [hs, Option.bind_eq_bind, Option.bind_some] at h
    cases hg : declGlyph x with
    | none => simp [hg] at h
    | some p =>
      obtain ⟨g', k⟩ := p
      simp only [hg, Option.bind_some] at h
      cases k <;> simp at h
      -- a dash or the mark of a declaration in progress is never the double tick
      case elaborated | pending => split at h <;> simp_all
      -- the double tick: the word of the rule of the document on the declaration is `verified`
      obtain ⟨hc, -⟩ := h
      have hv := declGlyph_proved hg
      obtain ⟨y, hk, hu, hcs⟩ := declShown_kernel hs
      obtain ⟨hcur, hacc, hun, hcon⟩ := declKernel_verified (hk ▸ hv)
      have he := engine_of_finishedAt (by
        simp only [EditorDoc.judgedAccepted, DocVerdict.judgedAccepted, Bool.and_eq_true] at hacc
        exact hacc.2.1)
      exact ⟨follows_of_ready he, he, hacc, hcur, hc, x, rfl, hv, hu ▸ hun, hcs ▸ hcon⟩

/-- The text of the one line of the sample tab. -/
private def text : String := "theorem a : True := trivial"

/-- The statuses of the sample tab: one accomplished theorem `a` of generation and run `0`,
with the declaration mark `kernel` and the table's completeness `complete`. -/
private def statuses (kernel : UIKernelState) (complete : Bool) : UIDeclStatuses :=
  { decls := #[{ name := "a", kind := "theorem", start := ⟨0, 0⟩, stop := ⟨0, 27⟩, sel := ⟨0, 8⟩,
                 status := .accomplished, kernel, constants := #["a"] }],
    text := #[text], complete, gen? := some 0, run? := some 0 }

/-- The row of the board for the tab `1` of `/w/a.lean`: the engine item `e` and con-leche's
acceptance, of generation and run `0`. -/
private def rowOf (e : EngineRun) : Board.Row :=
  { path := "/w/a.lean", uid := 1,
    verdict := { engine := some (e, 0), check := some (.accepted, 0), run := some 0 } }

/-- A state with one Lean tab, `/w/a.lean`, holding `text` and its `statuses`, whose row of the
board holds the engine item `e` and con-leche's acceptance, of generation and run `0`. By default
the declaration is verified in a complete table. -/
private def oneTab (e : EngineRun) (kernel := UIKernelState.verified) (complete := true) :
    State :=
  { docs := #[{ doc := { path := "/w/a.lean" }, uid := 1, buf := Ideil.Core.Buffer.ofString text,
                declStatus := some (statuses kernel complete), declFresh := some 1 }]
    board := Board.ofRows #[rowOf e] }

-- The hypothesis can be met: beside the theorem of a ready tab with con-leche's acceptance the
-- gutter shows the double tick (evaluated).
#guard (declMark (oneTab .ready) 0).map (·.2) == some .proved

-- The same acceptance of the file gives only a dash for a declaration without a kernel mark
-- or a declaration in an incomplete table.
#guard (declMark (oneTab .ready .notRun) 0).map (·.2) == some .elaborated
#guard (declMark (oneTab .ready .verified false) 0).map (·.2) == some .elaborated

-- And it fails on the same acceptance where the engine item is not `ready`: an engine item
-- `uncovered` (not every input watched), and a tab that is not followed, which reads its row's
-- `ready` as `seen`, show no mark beside the theorem (evaluated).
#guard (declMark (oneTab (.uncovered "x")) 0).isNone
#guard ((oneTab .ready).verdictOf (oneTab .ready).cur).engine == some (.ready, 0)
#guard (declMark { oneTab .ready with drawingOther := true } 0).isNone
#guard (({ oneTab .ready with drawingOther := true } : State).verdictOf
  (oneTab .ready).cur).engine == some (.seen, 0)

/-! ### A separate export after a decline for a placeholder -/

namespace Separate

open Ideil.Engine Ideil.Kernel.Verify

/-- Checker equality used by the production guard. -/
private instance : LawfulBEq Checker where
  eq_of_beq {a b} h := by cases a <;> cases b <;> first | rfl | exact absurd h Bool.false_ne_true
  rfl {a} := by cases a <;> rfl

/-- Outcome equality used by the production guard. -/
private instance : LawfulBEq Outcome where
  eq_of_beq {a b} h := by cases a <;> cases b <;> first | rfl | exact absurd h Bool.false_ne_true
  rfl {a} := by cases a <;> rfl

/-- Declaration state equality used by the production guard. -/
private instance : LawfulBEq DeclState where
  eq_of_beq {a b} h := by cases a <;> cases b <;> first | rfl | exact absurd h Bool.false_ne_true
  rfl {a} := by cases a <;> rfl

/-- A verified row of the separate export requires a whole-file decline for a placeholder,
con-leche's acceptance covering the separate export and a complete status table. Its declaration
is elaborated without axioms or excluded parts and has constants among the submitted roots. -/
theorem recoveryVerified_requires_acceptance
    (whole subset : Verdict) (ds : DeclStatuses) (roots : Std.HashSet Lean.Name) (d : DeclStatus)
    (h : recoveryVerified whole subset ds roots d = true) :
    whole.checker = .conLeche ∧ whole.outcome = .declined ∧ whole.code = some 2 ∧
    (whole.hasRecovery = true ∨ whole.hasHole = true) ∧ declinedForSorry whole.reason = true ∧
    subset.checker = .conLeche ∧ subset.outcome = .accepted ∧ subset.code = some 0 ∧
    subset.judged = roots.size ∧ 0 < subset.judged ∧ subset.judged ≤ subset.records ∧
    subset.records ≤ subset.accepted ∧ ds.complete = true ∧
    (d.status = .ok ∨ d.status = .accomplished ∨ d.status = .warning) ∧
    d.axioms = #[] ∧ d.unjudged = #[] ∧ d.constants ≠ #[] ∧
    ∀ n ∈ d.constants, roots.contains n = true := by
  simpa only [recoveryVerified, Verdict.canCheckPart, DeclStatus.canCheckPart, Bool.and_eq_true,
    Bool.or_eq_true, beq_iff_eq, decide_eq_true_eq, Array.isEmpty_iff, Bool.not_eq_true',
    ← Bool.not_eq_true, Array.all_eq_true_iff_forall_mem, Ne, and_assoc, or_assoc] using h

end Separate

end IdeilProofs.UI.Chrome
