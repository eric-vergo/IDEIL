/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.PxIcons

/-!
# The Welcome tab in pixels

VS Code's Welcome page (the getting-started editor: a large product title with a dim subtitle,
`Start` and `Recent` headings, the actions as links with their codicons, the recent entries as a
link and its folder dim), drawn over the Welcome tab's cell page (`Welcome.draw` stays: the TUI's
and the cells' rules). Each drawn row stands for its cell row (`cellAt?`), so a press, the hand
pointer and `×` (forget a recent entry) keep their cell rules; the keyboard selection (Up / Down)
is the focused row: a rounded `list.hoverBackground` with the focus border.

Metrics (VS Code 1.145.2's `gettingStarted` CSS, scaled to the editor card): content 48 in and 40
down; title 26 (`fontSize.heading1`) regular, subtitle 15 dim; headings 18 (`fontSize.heading2`)
regular, 34 high; rows 24 high with a 16 codicon and 6, labels 13 in `textLink.foreground`.

The logo mark (the app icon, `UiMetrics.logo`, `mac/logo.png`) left of the title and
its subtitle, `logoPt` square; the icon's tile (it has a transparent margin of `logoPad` for the
shadow) starts on the rows' left edge and the title moves right by `logoShift`. The rows keep their
heights, so every row stays where the cell page's rule finds it (`cellAt?`). Without a logo, or on a
page narrower than `logoMinW`, the title stands alone.
-/

namespace Ideil.UI.PxWelcome

open Ideil.Term

/-- The height of a Welcome row (points). -/
def rowH : Nat := 24

/-- The logo mark's size in points (64: the 256 px `mac/logo.png` is exactly 2× and 4×
its pixels at 2× and 1×, so the mipmapped picture stays sharp), the icon's transparent margin
(100 of 1024: 6 points), the title's shift (the tile's 52 points and a 16 point gap) and the
narrowest page that shows it. -/
def logoPt : Nat := 64
/-- The transparent margin of the logo's icon (points). -/
def logoPad : Nat := 6
/-- How far the title moves right of the logo (points). -/
def logoShift : Nat := 68
/-- The narrowest page that shows the logo (points). -/
def logoMinW : Nat := 240

/-- A drawn row: its row index in `Welcome.rows`, its rectangle, the row. -/
structure Placed where
  /-- The row's index in `Welcome.rows`. -/
  j : Nat
  /-- The row's box in points. -/
  box : PxRect
  /-- The row. -/
  row : Welcome.Row

/-- The page's rectangle (the editor's gutter and text) in points, `none` when not shown. -/
def area? (s : State) (l : Layout := layout s) : Option PxRect := do
  if s.cur.kind != .welcome || s.overlay.isSome then none
  let p ← l.px
  let a := Welcome.area l
  if a.w == 0 || a.h == 0 then none
  let (x, y) := p.cellPt p.tiles a.x a.y
  let right := p.editor.x + p.editor.w - min (p.editor.x + p.editor.w) 1
  let bot := p.editor.y + p.editor.h - min (p.editor.y + p.editor.h) 1
  return ⟨x, y, right - min right x, bot - min bot y⟩

/-- The rows from the cell page's first shown row, placed while they fit. -/
def placed (s : State) (r : PxRect) (l : Layout := layout s) : Array Placed := Id.run do
  let rs := Welcome.rows s
  let t0 := Welcome.top s (Welcome.area l).h
  let x := r.x + 48
  let w := min 560 (r.w - min r.w 96)
  let mut y := r.y + 40
  let mut out := #[]
  for j in [t0:rs.size] do
    let row := rs[j]!
    let h := match row with
      | .title => 36 | .blank => 12 | .header _ => 34 | _ => rowH
    if y + h > r.y + r.h then break
    out := out.push { j, box := ⟨x, y, w, h⟩, row }
    -- the subtitle under the title
    if row == .title then y := y + 28
    y := y + h
  return out

/-- The code point of the codicon of the action row for `Command` (`new-file` for the other
commands). -/
def iconOf : Command → Nat
  | .openFolder => Codicon.cp "folder-opened"
  | .openFileDialog => Codicon.cp "go-to-file"
  | _ => Codicon.cp "new-file"

/-- The painter of the Welcome page in points: the logo, the title and subtitle, the headings,
and the action and recent rows with their icons and the focused row; empty when the page is not
shown. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some r := area? s l | return #[]
  let m := s.uiMetrics
  let th := s.theme
  let fg := th.editor.fg
  let dim := th.dim.fg
  let link := s.theme.fgOr .abbrevFg th.accent.fg
  let items := Welcome.items s
  let sel := Welcome.selected s
  let mut out : Array ChromeOp := #[.rect r.x r.y r.w r.h th.editor.bg]
  let rs := Welcome.rows s
  for pl in placed s r l do
    let b := pl.box
    let k := ((rs.extract 0 pl.j).filter Welcome.selectable).size
    let isSel := Welcome.selectable pl.row && k == sel && k < items.size
    let hov := s.hoverPt.any fun (x, y) => b.contains x y
    let ty (size : Nat) := b.y + (b.h - min b.h (m.lineBox size)) / 2
    if Welcome.selectable pl.row && (isSel || hov) then
      out := out.push
        (.rect (b.x - min b.x 6) b.y (b.w + 12) b.h (s.theme.bgOr .listHover th.tabActiveBg)
          VsM.radiusSmall)
      if isSel then
        out := out.push
          (.stroke (b.x - min b.x 6) b.y (b.w + 12) b.h (s.theme.fgOr .focusBorder th.accent.fg) 1
            VsM.radiusSmall)
    match pl.row with
    | .title =>
      let dx := if m.logo.isEmpty || b.w < logoMinW then 0 else logoShift
      if dx > 0 then
        out := out.push (.image m.logo (b.x - min b.x logoPad) (b.y - min b.y 5) logoPt logoPt)
      out := out.push (.text (b.x + dx) b.y "IDEiL" 26 fg)
      out := out.push (.text (b.x + dx) (b.y + b.h) "an IDE for Lean, in Lean" 15 dim)
    | .blank => pure ()
    | .header t =>
      out := out.push (.text b.x (b.y + (b.h - min b.h (m.lineBox 18)) / 2 + 2) t 18 fg)
    | .note t => out := out.push (.text b.x (ty 13) (m.ellipsize 13 400 t b.w) 13 dim)
    | .action c =>
      if m.icons then out := out.push (.icon (iconOf c) b.x (b.y + (b.h - 16) / 2) 16 link)
      out := out.push (.text (b.x + 22) (ty 13) (Welcome.actionLabel c) 13 link)
    | .project p | .file p =>
      let n := Welcome.name p
      let dir :=
        match pl.row with | .file q => (q.parent.map (·.toString)).getD "" | _ => p.toString
      let nw := m.widthPt 13 400 n
      out := out.push (.text b.x (ty 13) (m.ellipsize 13 400 n (b.w - min b.w 24)) 13 link)
      if nw + 40 < b.w then
        out := out.push
          (.text (b.x + nw + 12) (ty 13) (m.ellipsize 13 400 dir (b.w - min b.w (nw + 40))) 13 dim)
      if (isSel || hov) && m.icons then
        out := out.push
          (.icon (Codicon.cp "close") (b.x + b.w - min (b.x + b.w) 20) (b.y + (b.h - 16) / 2) 16
            dim)
  return out

/-- The cell a point on the page stands for: a row's cell (its `×` cell over the close icon),
elsewhere on the page no cell. `none`: not the Welcome page. -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s) (r? : Option PxRect := area? s l) :
    Option (Nat × Nat) := do
  let r ← r?
  if !r.contains x y then none
  let a := Welcome.area l
  let t0 := Welcome.top s a.h
  let (x0, _) := Welcome.cols a
  match (placed s r l).find? fun pl =>
    pl.box.y ≤ y && y < pl.box.y + pl.box.h && Welcome.selectable pl.row with
  | some pl =>
    let row := a.y + (pl.j - t0)
    let onX := x + 24 ≥ pl.box.x + pl.box.w &&
      (match pl.row with | .project _ | .file _ => true | _ => false)
    return (if onX then Welcome.closeCol a else x0 + 2, row)
  | none => return (s.cols, s.rows)

end Ideil.UI.PxWelcome
