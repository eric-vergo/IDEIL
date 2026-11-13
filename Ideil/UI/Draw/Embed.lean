/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxFrame

/-!
# The theme designer's preview as an embedded frame

In the GUI with pixel chrome the theme designer's preview is the scene composed by the app's own
pipeline (`render` and `PxFrame.screen`) at the preview's size in points, resolved with the scene's
own palette (`ThemePreview.Cache.shown`, filled by `ThemePreview.kick`). `designerEmbed` places it
in the window frame (`PxFrame.screen`'s `embeds`): the preview rectangle in window points
(`ThemeEditor.previewPt?`) and the host cell rectangle from the preview's first cell, so the cell's
point and the preview's origin agree and no sliver of the host shows at its corner.

Resolving with the scene's palette, not the window's, keeps the backend's one palette per frame:
a scene themed differently from the window (the other mode of a pair) is drawn in its own colours
while every host pixel keeps the window's. The Pair view embeds two scenes, each resolved with its
own mode's palette (`designerEmbeds`).

## References

* `docs/decisions/WP7-TH15-compositor.md`: the compositor.
* `docs/decisions/WP7-FE9b-embeds.md`: embedded frames.
-/

namespace Ideil.UI.Draw

open Ideil.Term ThemeEditor

/-- The theme designer's embed: the visible scene's composed frame from the cache at the preview
rectangle; `none` when the active tab is not the designer, outside the GUI with pixel chrome,
while the preview is hidden, before the cache holds the composed scene, or at a reduced colour
depth (`q`: the terminal rendition, drawn in the preview's cells). -/
def designerEmbed (s : State) (l : Layout := layout s) : Option Embed := do
  if s.cur.kind != .themeEditor || s.frontEnd != .gui then none
  let c ← s.cur.themeEd.preview
  -- (at a reduced colour depth the preview shows the terminal rendition's cells instead)
  if !c.inPoints || c.shown.cols == 0 || s.cur.themeEd.depthCaps?.isSome then none
  let p ← previewPt? s l
  let rg := s.themeRegions l
  return { x := p.x, y := p.y, w := p.w, h := p.h, col := rg.preview.x, row := rg.preview.y,
           frame := c.shown }

/-- The Pair view's second embed: the scene in the other mode (`ThemeEditorState.other?`, resolved
with that mode's own palette) at the second preview's corner, the first preview's size; `none`
without the Pair view, outside the GUI with pixel chrome or before it is drawn. -/
def otherEmbed (s : State) (l : Layout := layout s) : Option Embed := do
  if s.cur.kind != .themeEditor || s.frontEnd != .gui then none
  let c ← s.cur.themeEd.preview
  let o ← s.cur.themeEd.other?
  if !c.inPoints || o.shown.cols == 0 then none
  let px ← l.px
  let rg := s.themeRegions l
  if rg.other.isEmpty then none
  -- the size of the first preview, which the scene is composed at (the two cell rectangles' points
  -- can differ by a point)
  let p0 ← previewPt? s l
  let p := rectPt px rg.other
  return { x := p.x, y := p.y, w := p0.w, h := p0.h, col := rg.other.x, row := rg.other.y,
           frame := o.shown }

/-- The window frame's embeds of the theme designer: its preview, and in the Pair view the other
mode's beside it. -/
def designerEmbeds (s : State) (l : Layout := layout s) : Array Embed :=
  (designerEmbed s l).toArray ++ (otherEmbed s l).toArray

end Ideil.UI.Draw
