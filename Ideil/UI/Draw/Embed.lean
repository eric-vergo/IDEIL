/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxFrame

/-!
# The theme designer's preview as an embedded frame

In the GUI with pixel chrome, the preview of the theme designer is a scene that the pipeline of the
app composes (`render` and `PxFrame.screen`). The scene has the size of the preview in points, and
it is resolved with its own palette (`ThemePreview.Cache.shown`, filled by `ThemePreview.kick`).

`designerEmbed` puts the scene in the window frame (the `embeds` of `PxFrame.screen`). It gives two
rectangles:

* the preview rectangle in window points (`ThemeEditor.previewPt?`);
* the host cell rectangle, from the first cell of the preview.

Thus the point of the cell and the origin of the preview agree, and no sliver of the host shows at
its corner.

The scene is resolved with its own palette, not with the palette of the window. Thus the backend
keeps one palette for each frame. A scene with a theme that is different from the window (the other
mode of a pair) is drawn in its own colors. But each host pixel keeps the colors of the window. The
Pair view embeds two scenes, and each is resolved with the palette of its own mode
(`designerEmbeds`).

## References

* `docs/design/theme-designer.md`: the compositor.
* `docs/design/split-view-layout.md`: embedded frames.
-/

namespace Ideil.UI.Draw

open Ideil.Term ThemeEditor

/-- The embed of the theme designer: the composed frame of the visible scene from the cache, at the
preview rectangle. The result is `none` in these cases:

* the active tab is not the designer;
* the front end is not the GUI with pixel chrome;
* the preview is hidden;
* the cache does not hold the composed scene yet;
* the color depth is reduced (`q`: the terminal rendition, drawn in the cells of the preview). -/
def designerEmbed (s : State) (l : Layout := layout s) : Option Embed := do
  if s.cur.kind != .themeEditor || s.frontEnd != .gui then none
  let c ← s.cur.themeEd.preview
  -- (at a reduced colour depth the preview shows the terminal rendition's cells instead)
  if !c.inPoints || c.shown.cols == 0 || s.cur.themeEd.depthCaps?.isSome then none
  let p ← previewPt? s l
  let rg := s.themeRegions l
  return { x := p.x, y := p.y, w := p.w, h := p.h, col := rg.preview.x, row := rg.preview.y,
           frame := c.shown }

/-- The second embed of the Pair view: the scene in the other mode at the corner of the second
preview. The scene is resolved with the palette of that mode (`ThemeEditorState.other?`), and it has
the size of the first preview. The result is `none` without the Pair view, outside the GUI with
pixel chrome, or before the scene is drawn. -/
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

/-- The embeds of the theme designer in the window frame: its preview, and in the Pair view the
preview of the other mode next to it. -/
def designerEmbeds (s : State) (l : Layout := layout s) : Array Embed :=
  (designerEmbed s l).toArray ++ (otherEmbed s l).toArray

end Ideil.UI.Draw
