/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Infoview
import Ideil.UI.Diff

/-!
# Markdown preview tab state (round 4 C2)

`EditorDoc.md` of a `DocKind.markdown src` tab (`Ideil/UI/RunMarkdown.lean` fills it): the
folded headings, the source generation and text last rendered, the debounce deadline, the
width the rows were laid out for and the rendered logical lines. Tiny, so `State` can hold it.
-/

namespace Ideil.UI

structure MarkdownView where
  /-- Block indices of the folded headings (`Infoview.Toggle.mdHeading`). -/
  collapsed : Array Nat := #[]
  /-- The source tab's `EditorDoc.editGen` that `text` was taken at. -/
  srcGen : Option Nat := none
  /-- Debounce: re-render (from the source tab) not before this `nowMs`. -/
  dueAt : Option Nat := none
  /-- Width the rows were rendered and laid out for (the text area's). -/
  width : Nat := 0
  /-- The rendered logical lines (`Markdown.render`, before wrapping). -/
  rows : Array Infoview.Line := #[]
  /-- The source text last rendered (kept when the source tab closes, so folding and resizing
  still work). -/
  text : String := ""
  /-- Round 6 M2: the formulas of the text (TeX, display) as last rendered with the math preview on
  (the GUI asks for their bitmaps), the preview was, and the `State.mathGen` it saw. -/
  math : Array (String × Bool) := #[]
  mathOn : Bool := false
  mathGen : Nat := 0
deriving Inhabited

/-- The source file of a Markdown preview tab. -/
def DocKind.markdownSrc? : DocKind → Option System.FilePath
  | .markdown p => some p
  | _ => none

def DocKind.isMarkdown (k : DocKind) : Bool := k.markdownSrc?.isSome

end Ideil.UI
