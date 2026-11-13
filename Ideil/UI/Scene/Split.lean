/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Build

/-!
# The split scene

Two editor groups: the theme sample on the left, focused, and a second file on the right, drawn in
the unfocused group's look.
-/

namespace Ideil.UI.Scene.Split

open Ideil.Core Ideil.Term

/-- The split scene at `sz`. -/
def build (m : UiMetrics) (sz : Size) : State :=
  let sample := Build.doc "Sample.lean" ThemeEditor.sampleText
  let basic := Build.doc "Basic.lean"
    "def one : Nat := 1\n\ntheorem one_pos : 0 < one := by\n  decide\n"
  let s := Build.atSize (Build.start #[sample, basic] (Build.isPx sz)) m sz
  let s := Build.run (Build.settle { s with active := 1 }) .splitEditor
  -- the focus back on the left group
  Build.run s .focusPrev

end Ideil.UI.Scene.Split
