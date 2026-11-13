/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Build

/-!
# The dialog scene

The "save changes?" dialog of closing a dirty tab, and a toast.
-/

namespace Ideil.UI.Scene.Dialog

open Ideil.Core Ideil.Term

/-- The dialog scene at `sz`. -/
def build (m : UiMetrics) (sz : Size) : State :=
  let sample := Build.doc "Sample.lean" ThemeEditor.sampleText
  let sample := { sample with doc := { sample.doc with dirty := true } }
  let s := Build.atSize (Build.start #[sample] (Build.isPx sz)) m sz
  let s := Build.settle { s with message := "Saved Basic.lean" }
  Build.run s .closeTab

end Ideil.UI.Scene.Dialog
