/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.Codicon
import Ideil.UI.PxTabs
import Ideil.UI.PxSide
import Ideil.UI.PxCrumbs
import Ideil.UI.PxPanel
import Ideil.UI.PxScroll
import Ideil.UI.PxPick
import Ideil.UI.PxMenu
import Ideil.UI.PxFind
import Ideil.UI.PxTitle
import Ideil.UI.PxTrust
import Ideil.UI.PxDialog
import Ideil.UI.PxInfo
import Ideil.UI.PxWelcome
import Ideil.UI.PxLibrary
import Ideil.UI.PxWeb
import Ideil.UI.PxHover
import Ideil.UI.PxHelp
import Ideil.UI.PxThemeEd
import Ideil.UI.PxGutter
import Ideil.UI.PxInfoBody
import Ideil.UI.PxPanelList
import Ideil.UI.PxImage
import Ideil.UI.PxPicker
import Ideil.UI.PxDiff
import Ideil.UI.PxThemeSample

/-!
# Pixel chrome: the status bar and the frame's chrome

The GUI's chrome drawn with the pixel primitives (`ChromeOp`, window points) instead of cells
(`docs/decisions/WP5-V1-pixel-chrome.md`). Here: the **status bar**, VS Code's 22 point band at
the window's bottom (`PxLayout.status`), its text in the UI font at 12 points, the branch /
problem glyphs as Codicons. The reducer keeps its status row (`Layout.status`, the last row): the
band shows it. Its content is `View.statusText`, cut into pieces at the item separators (`pieces`:
`|` and runs of two or more spaces).

Two placements (`Placement`):
- `cells`: each piece starts where its first cell is (`col × cell width`), so every item keeps
  its cell span as its hit target and the cell-based scripts and tests click the same items; the
  text is the UI font's, narrower than the cells.
- `packed` (the GUI's): pieces laid out from their measured widths with VS Code's paddings.

`hitCol` maps a point of the band to the cell column `RunChrome.statusHit` reads, so a click in
points and a click in cells reach the same item. The ops come from `ops` (the GUI shell puts them
in `Screen.chrome` each frame); nothing here runs in the terminal (`State.pxGeom = none`).

## Main definitions

* `segments`, `hitCol`, `statusOps`, `statusCol?`: the status bar.
* `ops`, `overlayOps`: every painter's ops of a frame, under and over the overlays.
* `overlayRects`: the overlays' boxes, where a native web view gets a hole.
* `cursor?`, `caretOps`: the caret of a pixel input.
-/

namespace Ideil.UI.PxChrome

open Ideil.Term

/-- Pixel placement of the status pieces. -/
inductive Placement
  /-- Each piece starts at its first cell (`col × cell width`), so an item keeps its cell span as
  its hit target; the text is the UI font's. -/
  | cells
  /-- Pieces laid out from their measured widths with VS Code's paddings (the GUI's). -/
  | packed
deriving Repr, BEq, Inhabited

/-- VS Code's status bar metrics (points): text 12, icons 14 (stand-ins for its 16 px codicons
at the narrower cell placement), item padding 5, the first item 8 from the edge. -/
def statusFont : Nat := 12
/-- The size of a status bar codicon in the cell placement (points), VS Code's 16 px icon
narrowed. -/
def statusIcon : Nat := 14
/-- The padding on each side of a status bar item (points), VS Code's 5. -/
def itemPad : Nat := 5

/-- The status text's pieces: `(first cell column, cell width, text)`, cut at `|` (a piece of its
own) and at runs of two or more spaces; single spaces stay inside a piece. -/
def pieces (t : String) : Array (Nat × Nat × String) := Id.run do
  let cs := t.toList.toArray
  let mut out : Array (Nat × Nat × String) := #[]
  let mut cur := ""
  let mut start := 0
  let mut col := 0
  for i in [0:cs.size] do
    let c := cs[i]!
    let w := charWidth c
    let sep := c == '|' || (c == ' ' && (cs[i + 1]? == some ' ' || (i > 0 && cs[i - 1]! == ' ')))
    if sep || (c == ' ' && cur.isEmpty) then
      let t := cur.trimAsciiEnd.toString
      if !t.isEmpty then out := out.push (start, listWidth t.toList, t)
      cur := ""
      if c == '|' then out := out.push (col, 1, "|")
    else
      if cur.isEmpty then start := col
      cur := cur.push c
    col := col + w
  let t := cur.trimAsciiEnd.toString
  if !t.isEmpty then out := out.push (start, listWidth t.toList, t)
  return out

/-- The Codicon standing for a status glyph (`⑂` branch, `⊗` errors, `⚠` warnings). -/
def iconOf : Char → Option Nat
  | '⑂' => some Codicon.gitBranch
  | '⊗' => some Codicon.error
  | '⚠' => some Codicon.warning
  | _ => none

/-- A piece split into text runs and icons (`none` when the icons are unavailable). -/
def runs (m : UiMetrics) (t : String) : Array (Sum String Nat) := Id.run do
  let mut out : Array (Sum String Nat) := #[]
  let mut cur := ""
  -- the language status `{}` is VS Code's `$(bracket)` codicon (its label's
  -- space after it is the gap, `IconGap.Site.status`)
  let t := if m.icons then t.replace "{}" "\uE001" else t
  for c in t.toList do
    match (if m.icons then
      (if c == '\uE001' then some (Codicon.cp "bracket") else iconOf c) else none) with
    | some cp =>
      if !cur.isEmpty then out := out.push (.inl cur)
      cur := ""
      out := out.push (.inr cp)
    | none => cur := cur.push c
  if !cur.isEmpty then out := out.push (.inl cur)
  return out

/-- VS Code's status bar codicons (16, the codicon font size) in the packed placement.
-/
def packedIcon : Nat := 16
/-- The floating status bar's side padding (`padding-left: spacing.size120`), an item's
label margin (3 each side) and padding (5 each side). -/
def sidePad : Nat := 12
/-- The margin on each side of a status bar item's label (points), VS Code's 3. -/
def labelMargin : Nat := 3

/-- Width of a piece in points (icons `icon` wide). -/
def pieceWidth (m : UiMetrics) (t : String) (icon : Nat := statusIcon) : Nat :=
  (runs m t).foldl (init := 0) fun acc r => acc + match r with
    | .inl s => m.widthPt statusFont 400 s
    | .inr _ => icon

/-- The packed placement's groups: the pieces before the `Ln` item on the left (product,
branch, problems, file), the rest on the right (VS Code's left / right status groups); the `|`
separators are dropped. -/
def groups (ps : Array (Nat × Nat × String)) :
    Array (Nat × Nat × String) × Array (Nat × Nat × String) :=
  let ps := ps.filter (·.2.2 != "|")
  let i := (ps.findIdx? (·.2.2.startsWith "Ln ")).getD ps.size
  (ps.extract 0 i, ps.extract i ps.size)

/-- A placed piece: its cell column and width (the cell rules' item), its text, its rectangle in
the band (`x`, `w`: the hit target), and the room its drawing may take (`room`). -/
structure Seg where
  /-- The piece's first cell column. -/
  col : Nat
  /-- The piece's width in cells. -/
  cells : Nat
  /-- The piece's text. -/
  text : String
  /-- The left edge of the piece's hit target in the band (points). -/
  x : Nat
  /-- The width of the piece's hit target (points). -/
  w : Nat
  /-- The width the piece's drawing may take (points). -/
  room : Nat
deriving Repr, BEq, Inhabited

/-- The status bar's pieces placed in the band `band` (cell width `cellW` hundredths of a point). -/
def segments (m : UiMetrics) (t : String) (band : PxRect) (cellW : Nat) (pl : Placement := .cells) :
    Array Seg := Id.run do
  let ps := pieces t
  let mut out : Array Seg := #[]
  for i in [0:ps.size] do
    let (col, cells, text) := ps[i]!
    match pl with
    | .cells =>
      let x0 := band.x + col * cellW / 100
      let x1 := band.x + (col + cells) * cellW / 100
      let next := match ps[i + 1]? with
        | some (c, _, _) => band.x + c * cellW / 100
        | none => band.x + band.w
      out := out.push { col, cells, text, x := x0, w := x1 - min x1 x0, room := next - min next x0 }
    | .packed => pure ()
  if pl == .packed then
    -- left group from the padding, right group packed against the right padding
    let (left, right) := groups ps
    let mut lx := band.x + sidePad + labelMargin
    for (col, cells, text) in left do
      let w := pieceWidth m text packedIcon + 2 * itemPad
      out := out.push { col, cells, text, x := lx, w, room := w }
      lx := lx + w + 2 * labelMargin
    let ws := right.map fun (_, _, t) => pieceWidth m t packedIcon + 2 * itemPad
    let total := ws.foldl (· + ·) 0 + 2 * labelMargin * right.size
    let mut rx := band.x + band.w - min (band.x + band.w) (sidePad + total) + labelMargin
    rx := max rx lx
    for i in [0:right.size] do
      let (col, cells, text) := right[i]!
      out := out.push { col, cells, text, x := rx, w := ws[i]!, room := ws[i]! }
      rx := rx + ws[i]! + 2 * labelMargin
  return out

/-- The cell column a point of the band stands for (`none`: between the items): the column under
`x` with `cells` placement, the item's first column with `packed`. -/
def hitCol (segs : Array Seg) (pl : Placement) (cellW : Nat) (bandX x : Nat) : Option Nat :=
  (segs.find? fun g => g.x ≤ x && x < g.x + g.w).map fun g =>
    match pl with
    | .cells => min (g.col + g.cells - 1) ((x - min x bandX) * 100 / max cellW 1)
    | .packed => g.col

/-- The ops of one piece: text runs and icons from `x`, vertically centred in `band`, clipped to its
room when it does not fit. -/
def segOps (m : UiMetrics) (g : Seg) (band : PxRect) (fg : Color) (pl : Placement)
    (hoverBg : Option Color := none) : Array ChromeOp := Id.run do
  let icon := if pl == .packed then packedIcon else statusIcon
  let lb := m.lineBox statusFont
  let ty := band.y + (band.h - min band.h lb) / 2
  let iy := band.y + (band.h - min band.h icon) / 2
  let fits := pieceWidth m g.text icon ≤ g.room
  let mut x := g.x + (if pl == .packed then itemPad else 0)
  let mut out : Array ChromeOp := #[]
  -- the hover
  if let some c := hoverBg then out := out.push (.rect g.x band.y g.w band.h c)
  if !fits then out := out.push (.clip g.x band.y g.room band.h)
  for r in runs m g.text do
    match r with
    | .inl s =>
      let s := if fits || (runs m g.text).size > 1 then s else m.ellipsize statusFont 400 s g.room
      out := out.push (.text x ty s statusFont fg)
      x := x + m.widthPt statusFont 400 s
    | .inr cp =>
      out := out.push (.icon cp x iy icon fg)
      x := x + icon
  if !fits then out := out.push .unclip
  return out

/-- The placement the GUI uses: `packed`, VS Code's item groups. -/
def placement : Placement := .packed

/-- The status bar as pixel chrome: the band's background, the slack strip above it (the message
row's background), the pieces. Empty without `State.pxGeom`. -/
def statusOps (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some p := l.px | return #[]
  if l.status.isEmpty then return #[]
  let st := s.theme.status
  let (fg, bg) := if st.reverse then (st.bg, st.fg) else (st.fg, st.bg)
  let _ := bg  -- the status area is on the shell (VS Code's floating panels)
  let mut out : Array ChromeOp := #[]
  let hov := match (s.theme.get .statusItemHoverBg).bg with | .default => st.fg | c => c
  for g in segments s.uiMetrics (statusText s) p.statusItems p.geom.cellW placement do
    let over := s.hoverPt.any fun (x, y) => p.statusItems.contains x y && g.x ≤ x && x < g.x + g.w
    out := out ++ segOps s.uiMetrics g p.statusItems fg placement (if over then some hov else none)
  return out

/-- The cell column of the status item under the point `(x, y)`, `none` when the point is not on
an item of the band. -/
def statusCol? (s : State) (x y : Nat) (l : Layout := layout s) : Option Nat := do
  let p ← l.px
  if !p.status.contains x y then none
  hitCol (segments s.uiMetrics (statusText s) p.statusItems p.geom.cellW placement) placement
    p.geom.cellW p.statusItems.x x

/-- Every pixel chrome op of the frame below the overlays, bottom to top: each painter's ops
(Welcome, theme editor, gutter, web toolbar, title bar, trust banner, side bar, tabs, infoview,
breadcrumbs, panel, image and diff chrome, scrollbars) and the status bar. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp :=
  PxWelcome.ops s l ++ PxLibrary.ops s l ++ PxThemeEd.ops s l ++ PxThemeSample.ops s l ++ PxPicker.ops s l ++
    PxGutter.ops s l ++
  PxWeb.ops s l ++ PxTitle.ops s l ++ PxTrust.ops s l ++ PxSide.ops s l ++ PxTabs.ops s l ++
    PxInfo.ops s l ++
    PxInfoBody.ops s l ++
  PxCrumbs.ops s l ++ PxPanel.ops s l ++ PxPanelList.allOps s l ++ PxImage.ops s l ++
    PxDiff.ops s l ++
  PxScroll.ops s l ++ statusOps s l

/-- The pixel overlays' boxes (find widget, toast, quick pick, menus, dialog): a native
web view gets a hole there (`Backend.webViewHoles`), so no overlay is ever hidden under a page. -/
def overlayRects (s : State) (l : Layout := layout s) : Array PxRect :=
  ((PxFind.frame? s l).bind (·.2.get? .box)).toArray ++ (PxDialog.toasts s l).map (·.1) ++
  (PxPick.geo? s l).toArray.map (·.box) ++ (PxMenu.boxes s l).map (·.box) ++
    (PxDialog.geo? s l).toArray.map (·.box) ++
  PxHover.boxes s l ++ ((PxHelp.frame? s l).bind (·.2.get? .box)).toArray

/-- The overlays in pixels, over everything else: hovers, the find widget, the toasts, the quick
pick, the context menus, the dialog, the key reference. -/
def overlayOps (s : State) (l : Layout := layout s) : Array ChromeOp :=
  PxHover.ops s l ++ ((PxFind.frame? s l).map fun (vm, hs) => PxFind.ops vm s hs).getD #[] ++
  PxDialog.toastOps s l ++ PxPick.ops s l ++ PxMenu.ops s l ++ PxDialog.dialogOps s l ++
  ((PxHelp.frame? s l).map fun (vm, hs) => PxHelp.ops vm s hs).getD #[]

/-- The text cursor of a pixel input (the quick pick's, the tree's inline name input, the find
widget's field), if one has it. -/
def cursor? (s : State) (l : Layout := layout s) : Option (Nat × Nat) :=
  ((PxPick.cursor? s l).orElse fun _ => PxSide.inputCursor? s l).orElse fun _ =>
    (PxFind.frame? s l).bind fun (vm, hs) => PxFind.cursor? vm s hs

/-- A UI input's caret is 1 point wide (the browser's, in `input.foreground`; the
editor's stays 2: `editor.cursorWidth`), as high as the 13 point line box, at `cursor?`'s point
(whose 18 point box it is centred in). -/
def caretOps (s : State) (l : Layout := layout s) : Array ChromeOp :=
  match cursor? s l with
  | some (x, y) =>
    let h := s.uiMetrics.lineBox 13
    let fg := match (s.theme.get .input).fg with | .default => s.theme.editor.fg | c => c
    #[.rect x (y + (18 - min 18 h) / 2) 1 h fg]
  | none => #[]

end Ideil.UI.PxChrome
