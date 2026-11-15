/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Build

/-!
# The split scene

Two editor groups: the theme sample on the left, focused, and a second file moved to the right
group, drawn in the unfocused group's look; the move's message shows as a notification (a toast in
the GUI, the message line in the terminal). The toast lives here because the app hides toasts
while a dialog is open, so the dialog scene cannot show one. The status bar shows a restricted
folder's engine label (a prominent item) and a check that declined (a warning item).
-/

namespace Ideil.UI.Scene.Split

open Ideil.Core Ideil.Term

/-- The split scene at `sz`. -/
def build (m : UiMetrics) (sz : Size) : State :=
  let sample := Build.doc "Sample.lean" ThemeEditor.sampleText
  let basic := Build.doc "Basic.lean"
    "def one : Nat := 1\n\ntheorem one_pos : 0 < one := by\n  decide\n"
  let s := Build.atSize (Build.start #[sample, basic] (Build.isPx sz)) m sz
  let (s, _) := (Build.settle { s with active := 1 }).moveTabToOther 1
  -- the focus back on the left group
  let (s, _) := s.focusGroup 0
  -- a restricted folder's engine label and a check that declined
  let s := { s with engineLabel := "engine: - (restricted)", engineRun := .restricted,
                    checkLabel := "check: declined: use of sorryAx",
                    checkRun := .declined "use of sorryAx" }
  Build.settle s

end Ideil.UI.Scene.Split
