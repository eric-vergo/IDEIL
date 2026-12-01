/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Build

/-!
# The hover scene

A hover box over an identifier of the theme sample. It shows the signature as code, a docstring with
inline code, a code block and a link.
-/

namespace Ideil.UI.Scene.Hover

open Ideil.Core Ideil.Term

/-- The hover's answer. -/
def answer : UIHover :=
  { signature := "greet (name : String) : String",
    doc := "Greets `name`.\n\n```lean\n#eval greet \"world\"\n```\n\n      See [the manual](https://lean-lang.org/doc/reference/latest/)." }

/-- The hover scene at `sz`. -/
def build (m : UiMetrics) (sz : Size) : State :=
  let sample := Build.doc "Sample.lean" ThemeEditor.sampleText
  let sample := { sample with buf := sample.buf.setCursor ⟨5, 6⟩ }
  let s := Build.atSize (Build.start #[sample] (Build.isPx sz)) m sz
  let h := Ideil.UI.Hover.ofAnswer answer ⟨5, 4⟩
  Build.settle { s with hover? := some { h with gotoAnchor := true } }

end Ideil.UI.Scene.Hover
