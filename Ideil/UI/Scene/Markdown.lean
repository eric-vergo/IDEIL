/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Build

/-!
# The Markdown scene

A Markdown document in the editor: headings, emphasis, inline code, a code block, a list, a quote
and a link, for the Markdown text styles.
-/

namespace Ideil.UI.Scene.Markdown

open Ideil.Core Ideil.Term

/-- The document. -/
def text : String :=
  "# Sample\n\nA *short* note with **bold** text and `inline code`.\n\n## Usage\n\n  - first item\n- second item with a [link](https://lean-lang.org)\n\n  > A quoted line.\n\n```lean\ndef greet (name : String) : String := s!\"Hello, {name}!\"\n```\n"

/-- The Markdown scene at `sz`. -/
def build (m : UiMetrics) (sz : Size) : State :=
  let s := Build.start #[Build.doc "README.md" text] (Build.isPx sz)
  Build.settle (Build.atSize s m sz)

end Ideil.UI.Scene.Markdown
