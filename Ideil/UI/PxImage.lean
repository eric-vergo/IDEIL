/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxThemeEd

/-!
# The chrome of the image tab in pixels

The image preview of VS Code has no toolbar of its own (its zoom is a status bar item). IDEiL keeps
its row of controls, drawn as the toolbar actions of VS Code on the first row:

* `screen-full` (Fit);
* `1:1` as a small text action (no codicon names it), as wide as its text;
* `zoom-in` and `zoom-out` (22 points each).

Each control stands for its `[…]` cells, so the cell rules, the hand pointer and the cells of the
scripts continue to work. The scale and the facts of the file are status bar items, as in the image
preview of VS Code (`Chrome.statusRightParts`).

The bottom rows cover the info rows of the reducer. When IDEiL reads the file, the row shows
`a.png checking…` in the UI font, dim. For an image that PILean generated, the rows show the
standing that the file records as a quiet note in the description color, as VS Code draws a
description, then the source line as a link (`sourceBox?`), each broken into lines of the width of
the pane (`State.imageLines`). The picture itself is the texture (`View.images`).

## References

* `docs/design/images-and-figures.md`: the image viewer;
* `docs/design/chrome.md`: the metrics of the toolbar actions.
-/

namespace Ideil.UI.PxImage

open Ideil.Term

/-- The controls: (action, icon or 0 for text, label, box, first cell column). -/
def controls (s : State) (l : Layout := layout s) :
    Array (RunImage.Action × Nat × String × PxRect × Nat) := Id.run do
  if !s.cur.kind.isImage || s.overlay.isSome then return #[]
  let some p := l.px | return #[]
  if l.text.h < 2 then return #[]
  let (x0, y0) := p.cellPt p.tiles l.text.x l.text.y
  let ch := p.geom.cellH / 100
  let mut x := x0
  let mut out := #[]
  for (bx, label, a) in RunImage.buttons do
    if bx + label.length > l.text.w then continue
    let (cp, t) := match a with
      | .fit => (Codicon.cp "screen-full", "Fit") | .actual => (0, "1:1")
      | .zoomIn =>
        (Codicon.cp "zoom-in", "Zoom In") | .zoomOut => (Codicon.cp "zoom-out", "Zoom Out")
    let w := if cp == 0 then s.uiMetrics.widthPt 12 600 t + 10 else 22
    out :=
      out.push (a, cp, t, (⟨x, y0 + (ch - min ch 20) / 2, w, min ch 20⟩ : PxRect), l.text.x + bx)
    x := x + w + 4
  return out

/-- The box of the source line in points: the rows of `ls.source` at the bottom of the image tab,
as wide as the widest of them. There is none without such a row. -/
def sourceBoxOf (s : State) (l : Layout) (ls : ImageSource.Lines) : Option PxRect := do
  if ls.source.isEmpty then none
  let p ← l.px
  let a := RunImage.area l
  if a.h < 2 then none
  let (x0, yb) := p.cellPt p.tiles l.text.x (a.y + a.h - ls.source.size)
  let x1 := p.colX (l.text.x + l.text.w)
  let tw := ls.source.foldl (fun w t => max w (s.uiMetrics.widthPt 12 400 t)) 0
  some ⟨x0, yb, min (tw + 8) (x1 - min x1 x0), ls.source.size * (p.geom.cellH / 100)⟩

/-- The painter of the rows of the image tab, in points. Empty for another tab kind. It draws these
items:

* the background of the control row, the pill of the hovered action, and the icon or text of each
  action;
* the background of the bottom rows, with the `checking…` note when the file is read;
* the lines of a generated image (`State.imageLines`): the standing that its file records as a
  quiet note, then the source line as a link, with its pill under the pointer. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let cs := controls s l
  if cs.isEmpty then return #[]
  let some p := l.px | return #[]
  let th := s.theme
  let m := s.uiMetrics
  let bg := th.editor.bg
  let ch := p.geom.cellH / 100
  let (x0, y0) := p.cellPt p.tiles l.text.x l.text.y
  let x1 := p.colX (l.text.x + l.text.w)
  let fg := s.theme.fgOr .iconFg th.dim.fg
  let mut out : Array ChromeOp := #[.rect x0 y0 (x1 - min x1 x0) ch bg]
  for (_, cp, t, b, _) in cs do
    if s.hoverPt.any fun (x, y) => b.contains x y then
      out := out.push
        (.rect b.x b.y b.w b.h (s.theme.bgOr .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
    if cp == 0 then
      out := out.push (.text (b.x + 5) (b.y + (b.h - min b.h (m.lineBox 12 600)) / 2) t 12 fg 600)
    else if m.icons then out := out.push (.icon cp (b.x + 3) (b.y + (b.h - min b.h 16) / 2) 16 fg)
  -- the scale and the file's facts are status bar items (VS Code's image preview entries:
  -- `Chrome.statusRightParts`); the info rows' cells are covered (the picture's area)
  let a := RunImage.area l
  if a.h ≥ 2 then
    let ls := s.imageLines l
    let n := max 1 ls.size
    let (_, yb) := p.cellPt p.tiles l.text.x (a.y + a.h - n)
    out := out.push (.rect x0 yb (x1 - min x1 x0) (n * ch) bg)
    let ty (i : Nat) : Nat := yb + i * ch + (ch - min ch (m.lineBox 12 400)) / 2
    if let .image info := s.cur.kind then
      -- the file still being read: the row says so (no picture is drawn meanwhile)
      if info.checking.isSome then
        let t := s!"{s.doc.path.fileName.getD s.doc.path.toString} checking…"
        out := out.push (.text (x0 + 4) (ty 0) t 12 th.dim.fg 400)
      -- the file read again and no picture now: why (no picture, no source line)
      else if let some why := info.unreadable then
        out := out.push (.text (x0 + 4) (ty 0) why 12 th.dim.fg 400)
      -- the lines of an image PILean generated: the standing that the file records as a quiet
      -- note (the description color), then the source line as a link, with its pill when hovered
      for t in ls.standing, i in [0:ls.standing.size] do
        out := out.push (.text (x0 + 4) (ty i) t 12 th.dim.fg 400)
      if let some b := sourceBoxOf s l ls then
        if s.hoverPt.any fun (x, y) => b.contains x y then
          out := out.push (.rect b.x b.y b.w b.h
            (s.theme.bgOr .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
        let link := s.theme.fgOr .abbrevFg th.accent.fg
        for t in ls.source, i in [0:ls.source.size] do
          out := out.push (.text (x0 + 4) (ty (ls.standing.size + i)) t 12 link 400)
  return out

/-- The cell that a point on a control stands for (the middle cell of its label). -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s)
    (cs : Array (RunImage.Action × Nat × String × PxRect × Nat) := controls s l) : Option
      (Nat × Nat) := do
  let (_, _, _, _, c) ← cs.find? (·.2.2.2.1.contains x y)
  return (c + 1, l.text.y)

/-- The box of the source line in points (the bottom rows of the image tab, `sourceBoxOf`), when
the image carries a source record. -/
def sourceBox? (s : State) (l : Layout := layout s) : Option PxRect :=
  if (controls s l).isEmpty then none else sourceBoxOf s l (s.imageLines l)

/-- The named targets in points: `image.fit`, `image.actual`, `image.zoomIn` and `image.zoomOut`,
one for each shown control, and `image.source` for the source line. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) :=
  (controls s l).map (fun (a, _, _, b, _) =>
    let name := match a with
      | .fit => "fit" | .actual => "actual" | .zoomIn => "zoomIn" | .zoomOut => "zoomOut"
    (s!"image.{name}", b)) ++ ((sourceBox? s l).map (("image.source", ·))).toArray

end Ideil.UI.PxImage
