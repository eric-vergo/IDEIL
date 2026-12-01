/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.VM.Help
import Ideil.Term.Screen
import Ideil.UI.Theme
import Ideil.Core.Text

/-!
# The key reference in cells

The cell painter of the key reference (`VM.Help.HelpVM`). The terminal uses it, and so does the
canvas of the GUI under the pixel page. It draws these parts:

* a box centered over the window, with the status bar kept visible;
* a `+--+` frame (blank cells in the GUI, where `View.decorations` draws a rounded outline);
* the title row with `[×]` at its right;
* the rows from `scroll` on.

`cells` draws the box and returns its hit rectangles (`cellHits`): the box, the `[×]` cells.
-/

namespace Ideil.UI.CellHelp

open Ideil.Term Ideil.UI.VM Ideil.UI.VM.Help

/-- The box in a `cols × rows` grid (with the status bar kept visible). It is as wide as the widest
line, and as high as all the lines. -/
def rect (vm : HelpVM) (cols rows : Nat) : Rect :=
  let rows := rows - 1
  let wide := vm.rows.foldl (fun m r => max m (listWidth r.line.toList)) (listWidth vm.title.toList)
  let w := min (wide + 4) cols
  let h := min (vm.rows.size + 3) rows
  ⟨(cols - w) / 2, (rows - h) / 2, w, h⟩

/-- The hit rectangles of the box in `r`: the box, then `[×]` on the title row. `[×]` is 3 cells,
with one blank cell between it and the right frame. -/
def cellHits (r : Rect) : CellHits Target :=
  #[(.box, r), (.close, ⟨r.x + r.w - 5, r.y + 1, 3, 1⟩)]

/-- Draws the reference into its box `r` (`gui`: blank frame cells) and returns the hit rectangles.
The title row stays, and the rows scroll by `vm.scroll`. -/
def cells (scr : Screen) (vm : HelpVM) (r : Rect) (th : Theme) (gui : Bool) :
    Screen × CellHits Target :=
  Id.run do
  let ⟨left, top, w, h⟩ := r
  let border : Style := th.helpBorder
  let body := vm.rows.size
  let shown := h - 3
  let scroll := min vm.scroll (body - min body shown)
  let mut scr := scr
  for i in [0:h] do
    scr := scr.fill (top + i) left w Cell.blank
  let horiz := if gui then Ideil.Core.Text.spaces w else
    "+" ++ String.ofList (List.replicate (w - 2) '-') ++ "+"
  let vert := if gui then ' ' else '|'
  scr := scr.putStr top left horiz border
  scr := scr.putStr (top + h - 1) left horiz border
  for i in [0:h - 2] do
    scr := scr.set (top + 1 + i) left { ch := vert, style := border }
    scr := scr.set (top + 1 + i) (left + w - 1) { ch := vert, style := border }
    let line := if i == 0 then vm.title else ((vm.rows[i + scroll - 1]?).map (·.line)).getD ""
    let st : Style := if i == 0 then { bold := true } else {}
    scr := scr.putStr (top + 1 + i) (left + 2) line st (w - 4 - (if i == 0 then 4 else 0))
  let hits := cellHits r
  if let some c := hits.get? .close then
    scr := scr.putStr c.y c.x "[×]" { th.accent with bold := true } c.w
  return (scr, hits)

end Ideil.UI.CellHelp
