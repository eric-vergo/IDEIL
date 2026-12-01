/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Build

/-!
# The split scene

Two editor groups. The theme sample is on the left, and it has the focus. A second file is moved to
the right group, which is drawn with the look of an unfocused group. The message of the move shows
as a notification (a toast in the GUI, the message line in the terminal).

The toast is in this scene because the app hides toasts when a dialog is open. Thus the dialog scene
cannot show a toast. The status bar shows the engine label of a restricted folder (a prominent item)
and a check that declined (a warning item).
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
