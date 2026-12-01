/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.Px
import Ideil.Term.Screen

/-!
# Scene identities, sizes and frame digests

This module holds the types that the state of the theme designer keeps about its built-in sample
scenes. The module imports no `State`. It has these types:

* which scene (`Scene.Id`);
* the size that the scene is laid out at (`Scene.Size`);
* the frame comparison that the scene tests use (`frameDigest`, `sameFrame`), because `Screen` has
  no `BEq`.

A rectangle in scene points or cells (`Paint.Box`) is declared with the other provenance types in
`Ideil/UI/Paint/Types.lean`, which imports this module.

The scenes themselves (`Ideil/UI/Scene.lean`) import the full state and reducer. Thus the state of
the designer (`Ideil/UI/ColorPicker.lean`) refers to them only through this module.

## References

* `docs/design/theme-designer.md`: the scene library.
-/

namespace Ideil.UI

open Ideil.Term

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
  /-- The integrated terminal with ANSI, 256-color and 24-bit output. -/
  | terminal
  /-- A diff tab with added, removed and changed lines. -/
  | diff
  /-- Two editor groups, the unfocused one dimmed, and a notification. -/
  | split
  /-- A Markdown document. -/
  | markdown
deriving BEq, Hashable, Repr, Inhabited, DecidableEq

/-- Each scene, in the order of the steps. -/
def Id.all : Array Id :=
  #[.workbench, .search, .menu, .hover, .completion, .dialog, .terminal, .diff, .split, .markdown]

/-- The scene's key (`theme.preview:<key>` names and test labels). -/
def Id.key : Id → String
  | .workbench => "workbench" | .search => "search" | .menu => "menu" | .hover => "hover"
  | .completion => "completion" | .dialog => "dialog" | .terminal => "terminal" | .diff => "diff"
  | .split => "split" | .markdown => "markdown"

/-- The size that a scene is laid out at. For the terminal (and the GUI drawn in cells) it is cells.
For the pixel chrome it is the GUI geometry: the window points, the cell metrics of the host and the
DPI. -/
inductive Size
  /-- A grid of `cols × rows` cells. -/
  | cells (cols rows : Nat)
  /-- A window of the GUI with pixel chrome. -/
  | px (geom : PxGeom)
deriving BEq, Repr, Inhabited

/-- `PxGeom` derives no `Hashable`, so each field is mixed in. -/
instance : Hashable Size where
  hash
    | .cells c r => mixHash 1 (mixHash (hash c) (hash r))
    | .px g =>
      [g.winW, g.winH, g.cellW, g.cellH, g.dpi, g.statusH, g.titleInset, g.fontPt].foldl
        (fun h n => mixHash h (hash n)) (mixHash 2 (hash g.focused))

/-! ## Frames -/

/-- The digest of a color. -/
def colorHash : Color → UInt64
  | .default => 11
  | .std n => mixHash 12 (hash n)
  | .bright n => mixHash 13 (hash n)
  | .idx n => mixHash 14 (hash n)
  | .rgb r g b => mixHash 15 (hash (r.toNat * 65536 + g.toNat * 256 + b.toNat))

/-- The digest of a cell: glyph, continuation flag, both colors and each style flag. -/
def cellHash (c : Cell) : UInt64 :=
  let st := c.style
  let flags := (if st.bold then 1 else 0) + (if st.underline then 2 else 0) +
    (if st.reverse then 4 else 0) + (if st.italic then 8 else 0) + (if c.cont then 16 else 0)
  mixHash (mixHash (hash c.ch.toNat) (hash flags)) (mixHash (colorHash st.fg) (colorHash st.bg))

/-- A digest of all the parts of a frame: its size, cells, cursor, decorations, images, web views,
chrome ops, tiles and point cursor. Two frames with equal digests are equal with a very high
probability. `sameFrame` is the exact comparison. -/
def frameDigest (scr : Screen) : UInt64 := Id.run do
  let mut h := mixHash (hash scr.cols) (hash scr.rows)
  for row in scr.cells do
    h := mixHash h (hash row.size)
    for c in row do
      h := mixHash h (cellHash c)
  -- the GUI parts are few; their printed form covers every field
  let rest := s!"{repr scr.cursor}|{repr scr.decos}|{repr scr.images}|{repr scr.webs}|\
    {repr scr.chrome}|{scr.tiles}|{repr scr.cursorPt}" ++
    (if scr.formulas.isEmpty then "" else s!"|{repr scr.formulas}")
  return mixHash h (hash rest)

/-- True if two frames are equal in each part (`Screen` has no `BEq`). -/
def sameFrame (a b : Screen) : Bool :=
  a.cols == b.cols && a.rows == b.rows && a.cells == b.cells && a.cursor == b.cursor &&
    a.decos == b.decos && a.images == b.images && a.webs == b.webs && a.chrome == b.chrome &&
    a.tiles == b.tiles && a.cursorPt == b.cursorPt && a.formulas == b.formulas

end Scene

end Ideil.UI
