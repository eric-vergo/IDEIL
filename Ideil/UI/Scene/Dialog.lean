/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Build

/-!
# The dialog scene

The "save changes?" dialog that shows when the user closes a dirty tab. It is over the editor, which
is scrolled down two lines (its scroll shadow shows in the GUI). The status bar shows a re-check
that rejected the file (an error item). The app hides toasts when a dialog is open, so the
notification is in the split scene.
-/

namespace Ideil.UI.Scene.Dialog

open Ideil.Core Ideil.Term

/-- The dialog scene at `sz`. -/
def build (m : UiMetrics) (sz : Size) : State :=
  let sample := Build.doc "Sample.lean" ThemeEditor.sampleText
  let sample := { sample with doc := { sample.doc with dirty := true },
                              buf := sample.buf.setCursor ⟨5, 0⟩, scrollLine := 2 }
  let s := Build.atSize (Build.start #[sample] (Build.isPx sz)) m sz
  let s := { s with engineLabel := "engine: embedded idle", checkLabel := "check: rejected: bad",
                    engineRun := .ready, checkRun := .rejected "bad" }
  Build.run (Build.settle s) .closeTab

end Ideil.UI.Scene.Dialog
