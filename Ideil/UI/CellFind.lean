/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.VM.Find

/-!
# The find bar in cells

The cell painter of the find bar (`VM.Find.FindVM`; the terminal, and the GUI's canvas under the
pixel widget): one or two rows right above the message line (`Layout.find`), the label column
(` Find:`, ` Replace:`), the field, the count and a hint, and the buttons right-aligned one cell
from the edge. The right part shortens first: the hint, then the count. On a bar too narrow for the
buttons the hints name the keys instead.

```
| Find:    query                       3/12  Ctrl-F replace [↑] [↓] [Aa] [ab] [.*] [×] |
| Replace: text                                     Alt-Enter all  [Replace] [All]     |
```

`cells` draws the bar and returns its hit rectangles (`cellHits`): the box, the field rows, the
buttons.
-/

namespace Ideil.UI.CellFind

open Ideil.Term Ideil.UI.VM Ideil.UI.VM.Find

/-- Label column width (` Replace: `). -/
def labelW : Nat := 10

/-- Width of a row of buttons (one space between them). -/
def buttonsW (bs : Array ButtonVM) : Nat :=
  bs.foldl (fun n b => n + listWidth b.label.toList) 0 + (bs.size - min bs.size 1)

/-- Whether a bar `w` cells wide has room for a row of buttons `bw` cells wide. -/
private def fits (bw w : Nat) : Bool := labelW + 8 + bw + 2 ≤ w

/-- The bar's hit rectangles in `rc`: the box, the find row, the replace row (when shown), then each
button's cells (right-aligned one cell from the edge; none on a row too narrow for them). -/
def cellHits (vm : FindVM) (rc : Rect) : CellHits Target := Id.run do
  if rc.isEmpty then return #[]
  let mut out : CellHits Target := #[(.box, rc), (.input, { rc with h := 1 })]
  if vm.showReplace && rc.h ≥ 2 then
    out := out.push (.replaceInput, { rc with y := rc.y + 1, h := 1 })
  for (r, replaceRow) in #[(0, false), (1, true)] do
    let bs := vm.row replaceRow
    if bs.isEmpty || r ≥ rc.h then continue
    let bw := buttonsW bs
    if !fits bw rc.w then continue
    let mut x := rc.x + rc.w - 1 - bw
    for b in bs do
      let w := listWidth b.label.toList
      out := out.push (.button b.button, ⟨x, rc.y + r, w, 1⟩)
      x := x + w + 1
  return out

/-- Whether a bar `w` cells wide shows the match count `count` (the reducer then leaves it off the
message line). -/
def showsCount (count : String) (w : Nat) : Bool :=
  let bw := buttonsW (VM.Find.buttonTable.filter (!·.replaceRow))
  let bw := if fits bw w then bw + 1 else 0
  count.length + 12 + bw ≤ w - min w labelW

/-- Draw the bar into `rc` (one or two rows): the screen, the cursor cell when the bar has the keys,
and the hit rectangles (`cellHits`). -/
def cells (scr : Screen) (vm : FindVM) (rc : Rect) (th : Theme) :
    Screen × Option (Nat × Nat) × CellHits Target := Id.run do
  if rc.isEmpty then return (scr, none, #[])
  let hits := cellHits vm rc
  let mut scr := scr
  let shown := hits.any fun | (.button _, _) => true | _ => false
  -- with the buttons shown the hints only name what the buttons do not (the replace key)
  let hint1 := if shown then (if vm.showReplace then "" else s!"{vm.replaceKey} replace")
    else if vm.showReplace then "Enter next, Up prev, Esc closes"
    else s!"Enter next, Up prev, {vm.replaceKey} replace, Esc closes"
  let hint2 := if shown then "Alt-Enter all" else "Enter replace, Alt-Enter all"
  let count := vm.count
  let row (scr : Screen) (r : Nat) (label : String) (fv : FieldVM) (right : String) :
      Screen × Option (Nat × Nat) := Id.run do
    let y := rc.y + r
    let mut scr := scr.fill y rc.x rc.w { ch := ' ', style := th.tabBar }
    scr := scr.putStr y rc.x label th.panelHeader labelW
    let btns := (vm.row (r == 1)).filterMap fun b =>
      (hits.get? (.button b.button)).map (b, ·)
    let bw := if btns.isEmpty then 0 else buttonsW (btns.map (·.1)) + 1
    -- the right part shrinks first: hint, then the count
    let room := rc.w - min rc.w (labelW + bw)
    let right := if right.length + 12 ≤ room then right
      else if count.length + 12 ≤ room then count else ""
    let rx := rc.x + rc.w - bw - right.length - (if right.isEmpty then 0 else 1)
    let fieldW := rx - (rc.x + labelW) - (if right.isEmpty then 0 else 1)
    let cs := fv.text.toList
    let cur := min fv.cursor cs.length
    let off := if cur + 1 > fieldW then cur + 1 - fieldW else 0
    let shown := String.ofList ((cs.drop off).take fieldW)
    scr := scr.fill y (rc.x + labelW) fieldW { ch := ' ', style := {} }
    -- a selected query is drawn as a selection
    let st : Style := if fv.selectAll then th.selection else {}
    scr := scr.putStr y (rc.x + labelW) shown st fieldW
    if !right.isEmpty then scr := scr.putStr y rx right th.tabBar right.length
    -- the buttons (an option highlighted while it is on)
    for (b, br) in btns do
      let bst : Style := if b.on then { th.panelSel with bold := true }
        else { th.accent with bg := th.tabBar.bg, bold := true }
      scr := scr.putStr y br.x b.label bst br.w
    let c := if fv.active && vm.focused then
        some (y, rc.x + labelW + listWidth ((cs.drop off).take (cur - off)))
      else none
    return (scr, c)
  let r1 := if count.isEmpty then hint1 else if hint1.isEmpty then count else s!"{count}  {hint1}"
  let (scr1, c1) := row scr 0 " Find:" vm.find r1
  scr := scr1
  let mut cursor := c1
  if vm.showReplace && rc.h ≥ 2 then
    let (scr2, c2) := row scr 1 " Replace:" vm.replace hint2
    scr := scr2
    if c2.isSome then cursor := c2
  return (scr, cursor, hits)

end Ideil.UI.CellFind
