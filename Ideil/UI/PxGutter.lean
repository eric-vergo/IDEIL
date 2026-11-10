import Ideil.UI.View
import Ideil.UI.Codicon

/-!
# The gutter's marks in pixels (round 5 V5, VIS-053)

The cell gutter's marker column showed `E` / `W` / `I` and `✦` right before the text (in the
pixel GUI the letter read as part of the code: `Wtheorem`). With pixel chrome the cell is left
blank (`View.drawEditorRow`) and the mark is a 12 point codicon centred on the marker cell's left
edge (over the blank spacer cell before it, clear of the text): `error` / `warning` / `info` in
`editorError/Warning/Info.foreground` (VS Code's glyph-margin icons), `light-bulb` in
`editorLightBulb.foreground` (#FFCC00). A press on the cell keeps its cell rule (the fixes, the
message).
-/

namespace Ideil.UI.PxGutter

open Ideil.Term

/-- One group's marks: `st` the state that draws it (the other group: `inactiveLook`). -/
def groupOps (st : State) (p : PxLayout) : Array ChromeOp := Id.run do
  let l := layout st
  if l.gutter.isEmpty || st.cur.kind != .text then return #[]
  let numW := l.gutter.w - min l.gutter.w 2
  let col := l.gutter.x + numW + 1
  let bulb := st.lightbulbLine?
  let mut out := #[]
  for r in [0:l.gutter.h] do
    let line := st.scrollLine + r
    if line ≥ st.buf.lineCount then break
    let diags := st.diagsOnLine line
    let strong := diags.any (·.severity != .info)
    let isBulb := bulb == some line
    let mark? : Option (Nat × Color) :=
      if h : 0 < diags.size ∧ (strong || !isBulb) then
        let d := diags[0]
        let cp := match d.severity with | .error => Codicon.error | .warning => Codicon.warning | _ => Codicon.cp "info"
        some (cp, (st.theme.diag d.severity).fg)
      else if isBulb && !strong then some (Codicon.cp "light-bulb", .rgb 0xFF 0xCC 0x00)
      else none
    if let some (cp, c) := mark? then
      let (x, y) := p.cellPt p.tiles col (l.gutter.y + r)
      out := out.push (.icon cp (x - min x 6) (y + (p.geom.cellH / 100 - min (p.geom.cellH / 100) 12) / 2) 12 c)
  return out

def ops (s : State) : Array ChromeOp :=
  match (layout s).px with
  | none => #[]
  | some p =>
    if !s.uiMetrics.icons then #[] else
    groupOps s p ++ (if (layout s).splitBorder.isEmpty then #[] else groupOps s.inactiveLook p)

end Ideil.UI.PxGutter
