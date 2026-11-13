/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Build

/-!
# The menu scene

The editor's context menu open over the theme sample, with a selection under it.
-/

namespace Ideil.UI.Scene.Menu

open Ideil.Core Ideil.Term

/-- The menu scene at `sz`. -/
def build (m : UiMetrics) (sz : Size) : State :=
  let sample := Build.doc "Sample.lean" ThemeEditor.sampleText
  let sample := { sample with buf := sample.buf.setCursor ⟨5, 9⟩, anchor := some ⟨5, 4⟩ }
  let s := Build.atSize (Build.start #[sample] (Build.isPx sz)) m sz
  Build.run (Build.settle s) .contextMenu

end Ideil.UI.Scene.Menu
