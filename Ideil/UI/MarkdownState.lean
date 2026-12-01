/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Infoview
import Ideil.UI.Diff

/-!
# Markdown preview tab state

`EditorDoc.md` of a `DocKind.markdown src` tab (`Ideil/UI/RunMarkdown.lean` fills it): the
folded headings, the source generation and text last rendered, the debounce deadline, the
width the rows were laid out for and the rendered logical lines. Tiny, so `State` can hold it.
-/

namespace Ideil.UI

/-- The state of one Markdown preview tab, `EditorDoc.md`. -/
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
  /-- The formulas of the text as last rendered with the math preview on: the TeX source and
  whether it is display math. The GUI lays them out (`texWarm`). -/
  math : Array (String × Bool) := #[]
  /-- Whether the math preview was on at the last render (a change re-renders). -/
  mathOn : Bool := false
  /-- The `State.mathGen` the last render saw (a newer one re-renders when there are formulas). -/
  mathGen : Nat := 0
  /-- The formulas of `math` are laid out in `State.texCache` (`prepareFrame` does it once after
  each render). -/
  texWarm : Bool := false
  /-- The rows wrapped at `width` (`Infoview.layoutLines rows width`), made once per render: the
  frames, the keys and the mouse read them (`RunMarkdown.layoutAt`) while `layFor` is `rows`. -/
  built : Infoview.Built := {}
  /-- The rendered lines `built` was made from (the same object as `rows` after a render). -/
  layFor : Array Infoview.Line := #[]
  /-- The theme the rows were rendered in (a theme change renders again). -/
  theme : Theme := {}
deriving Inhabited

/-- The source file of a Markdown preview tab. -/
def DocKind.markdownSrc? : DocKind → Option System.FilePath
  | .markdown p => some p
  | _ => none

/-- Whether the tab is a Markdown preview. -/
def DocKind.isMarkdown (k : DocKind) : Bool := k.markdownSrc?.isSome

end Ideil.UI
