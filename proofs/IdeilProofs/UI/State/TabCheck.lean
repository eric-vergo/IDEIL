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

/-- If the tab of document `i` shows the double tick (`tabCheck?` is `passed`), then the document
`d` at `i` is the followed tab, the engine item of its verdict is `ready` for its current text
generation, the rule of the tick holds for it (`EditorDoc.recheckAccepted`), and its diagnostics
count no error and no warning. -/
theorem tabCheck?_passed {s : State} {i : Nat} {route : String}
    (h : s.tabCheck? i = some (.passed route)) :
    ∃ d, s.docs[i]? = some d ∧ s.follows d ∧
      (s.verdictOf d).engine = some (.ready, d.editGen) ∧
      d.recheckAccepted (s.verdictOf d) ∧ State.diagCounts d.diagnostics = (0, 0) := by
  sorry

end IdeilProofs.UI.State.TabCheck
