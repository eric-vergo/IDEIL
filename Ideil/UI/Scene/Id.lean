/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.Px
import Ideil.Term.Screen

/-!
# Scene identities, sizes and frame digests

The types the theme designer's state holds about its built-in sample scenes, kept in a module that
imports no `State`: which scene (`Scene.Id`), the size it is laid out at (`Scene.Size`), a
rectangle in scene points or cells (`Paint.Box`), and the frame comparison the scene tests use
(`frameDigest`, `sameFrame`; `Screen` has no `BEq`).

The scenes themselves (`Ideil/UI/Scene.lean`) import the whole state and reducer, so the designer
state (`Ideil/UI/ColorPicker.lean`) refers to them only through this module.

## References

* `docs/decisions/WP7-TH13-scenes.md`: the scene library.
-/

namespace Ideil.UI

open Ideil.Term

namespace Paint

/-- A rectangle in scene points (GUI) or scene cells (terminal, the GUI drawn in cells). -/
structure Box where
  /-- The left edge. -/
  x : Nat
  /-- The top edge. -/
  y : Nat
  /-- The width. -/
  w : Nat
  /-- The height. -/
  h : Nat
deriving BEq, Repr, Inhabited, Hashable

/-- Whether the box has no area. -/
def Box.isEmpty (b : Box) : Bool := b.w == 0 || b.h == 0

/-- Whether the box lies inside a `w × h` area at the origin. -/
def Box.inside (b : Box) (w h : Nat) : Bool := b.x + b.w ≤ w && b.y + b.h ≤ h

end Paint

namespace Scene

/-- The built-in scenes, in the order the designer steps through them. -/
inductive Id
  /-- The whole workbench: explorer, editor with diagnostics, infoview, problems, status bar. -/
  | workbench
  /-- In-file find, find-in-files results and the quick pick. -/
  | search
  /-- The context menu over the editor. -/
  | menu
  /-- A hover with code and a link. -/
  | hover
  /-- The completion list with kinds. -/
  | completion
  /-- A dialog. -/
  | dialog
  /-- The integrated terminal with ANSI, 256-colour and 24-bit output. -/
  | terminal
  /-- A diff tab with added, removed and changed lines. -/
  | diff
  /-- Two editor groups, the unfocused one dimmed, and a notification. -/
  | split
  /-- A Markdown document. -/
  | markdown
deriving BEq, Hashable, Repr, Inhabited, DecidableEq

/-- Every scene, in stepping order. -/
def Id.all : Array Id :=
  #[.workbench, .search, .menu, .hover, .completion, .dialog, .terminal, .diff, .split, .markdown]

/-- The scene's key (`theme.preview:<key>` names and test labels). -/
def Id.key : Id → String
  | .workbench => "workbench" | .search => "search" | .menu => "menu" | .hover => "hover"
  | .completion => "completion" | .dialog => "dialog" | .terminal => "terminal" | .diff => "diff"
  | .split => "split" | .markdown => "markdown"

/-- The size a scene is laid out at: cells for the terminal (and the GUI drawn in cells), or the
GUI geometry (window points, the host's cell metrics and DPI) for the pixel chrome. -/
inductive Size
  /-- A grid of `cols × rows` cells. -/
  | cells (cols rows : Nat)
  /-- A window of the GUI with pixel chrome. -/
  | px (geom : PxGeom)
deriving BEq, Repr, Inhabited

/-- `PxGeom` derives no `Hashable`; every field is mixed in. -/
instance : Hashable Size where
  hash
    | .cells c r => mixHash 1 (mixHash (hash c) (hash r))
    | .px g =>
      [g.winW, g.winH, g.cellW, g.cellH, g.dpi, g.statusH, g.titleInset, g.fontPt].foldl
        (fun h n => mixHash h (hash n)) (mixHash 2 (hash g.focused))

/-! ## Frames -/

/-- A colour's digest. -/
def colorHash : Color → UInt64
  | .default => 11
  | .std n => mixHash 12 (hash n)
  | .bright n => mixHash 13 (hash n)
  | .idx n => mixHash 14 (hash n)
  | .rgb r g b => mixHash 15 (hash (r.toNat * 65536 + g.toNat * 256 + b.toNat))

/-- A cell's digest: glyph, continuation flag, both colours and every style flag. -/
def cellHash (c : Cell) : UInt64 :=
  let st := c.style
  let flags := (if st.bold then 1 else 0) + (if st.underline then 2 else 0) +
    (if st.reverse then 4 else 0) + (if st.italic then 8 else 0) + (if c.cont then 16 else 0)
  mixHash (mixHash (hash c.ch.toNat) (hash flags)) (mixHash (colorHash st.fg) (colorHash st.bg))

/-- A digest of everything a frame consists of: its size, cells, cursor, decorations, images, web
views, chrome ops, tiles and point cursor. Two frames with equal digests are equal with
overwhelming likelihood; `sameFrame` is the exact comparison. -/
def frameDigest (scr : Screen) : UInt64 := Id.run do
  let mut h := mixHash (hash scr.cols) (hash scr.rows)
  for row in scr.cells do
    h := mixHash h (hash row.size)
    for c in row do
      h := mixHash h (cellHash c)
  -- the GUI parts are few; their printed form covers every field
  let rest := s!"{repr scr.cursor}|{repr scr.decos}|{repr scr.images}|{repr scr.webs}|\
    {repr scr.chrome}|{scr.tiles}|{repr scr.cursorPt}"
  return mixHash h (hash rest)

/-- Whether two frames are equal in every part (`Screen` has no `BEq`). -/
def sameFrame (a b : Screen) : Bool :=
  a.cols == b.cols && a.rows == b.rows && a.cells == b.cells && a.cursor == b.cursor &&
    a.decos == b.decos && a.images == b.images && a.webs == b.webs && a.chrome == b.chrome &&
    a.tiles == b.tiles && a.cursorPt == b.cursorPt

end Scene

end Ideil.UI
