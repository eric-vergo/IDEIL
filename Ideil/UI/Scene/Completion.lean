/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Build

/-!
# The completion scene

The completion list open in the theme sample after `Nat.su`, with items of several kinds and the
selected item's detail.
-/

namespace Ideil.UI.Scene.Completion

open Ideil.Core Ideil.Term

/-- The completion items, of several kinds. -/
def items : Array UICompletionItem :=
  #[{ label := "sub", kind := "function", detail? := some "Nat → Nat → Nat" },
    { label := "succ", kind := "constructor", detail? := some "Nat → Nat" },
    { label := "sub_eq", kind := "theorem", detail? := some "x.sub y = x - y" },
    { label := "succ_le", kind := "theorem" },
    { label := "Subtype", kind := "structure" },
    { label := "sum", kind := "variable" },
    { label := "suffices", kind := "keyword" }]

/-- The completion scene at `sz`. -/
def build (m : UiMetrics) (sz : Size) : State :=
  let text := ThemeEditor.sampleText ++ "def two : Nat := Nat.su\n"
  let sample := Build.doc "Sample.lean" text
  let sample := { sample with buf := sample.buf.setCursor ⟨16, 23⟩ }
  let s := Build.atSize (Build.start #[sample] (Build.isPx sz)) m sz
  match CompletionState.make items ⟨16, 21⟩ s.buf with
  | some c => Build.settle { s with completion? := some c }
  | none => Build.settle s

end Ideil.UI.Scene.Completion
