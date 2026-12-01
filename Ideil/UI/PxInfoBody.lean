/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxThemeEd

/-!
# The body of the infoview in pixels

The model is the infoview of the Lean 4 extension (vscode-lean4 0.0.240, `lean4-infoview/index.css`
and its React tree):

* The code (hypotheses, the turnstile, the goal, the text of the messages) is in the editor font,
  with the colors of the extension.
* The prose is in the UI font of the workbench.
* The `<summary>` heads ("Tactic state", "Messages (n)", "All Messages (n)") are 13 points, with a
  disclosure twistie.
* The goal count is in `lean4.infoView.goalCount`, and the messages have their severity codicons.
* "Restart File" is a button (`vscode-button`, primary).

The body keeps its cells (`Infoview.render`). Each row keeps its toggle, its jump target and its
spans. Thus a press, a double press, the wheel, the span hover and the copy keep their cell rules.

The code rows are the cell tile itself. Menlo 12/18 is the editor font, and the colors come from
`InfoviewState.gui`. This module draws over the rows that are prose or controls, each over its own
row band. Thus each point still stands for the cell under it. The exception is the button, which
goes into the blank row above its own row (`cellAt?`).

## References

* `docs/design/lean-features.md`: the design of the infoview body.
-/

namespace Ideil.UI.PxInfoBody

open Ideil.Term Infoview

/-- The text size of the prose of the infoview (points). -/
def font : Nat := 13
/-- The height of the `Restart File` button of the infoview (points). -/
def btnH : Nat := 26

/-- A drawn body row: its `render` index, its band in points, its role and its toggle. The band goes
from the first body cell to the right edge of the pane. -/
structure Row where
  /-- The index of the row among the rows of `Infoview.render`. -/
  k : Nat
  /-- The band of the row in points, from the first body cell to the right edge of the pane. -/
  box : PxRect
  /-- The role of the row in the infoview. -/
  role : LineRole
  /-- The disclosure toggle of the row, if there is one. -/
  toggle : Option Toggle
  /-- True if the row starts with three blank cells and has text in the fourth (the first row of a
  message head). -/
  lead : Bool := false
deriving Inhabited

/-- The body rows on the screen (with pixel chrome, when the infoview is shown). -/
def rows? (s : State) (l : Layout := layout s) : Option (InfoviewState × Array Row) := do
  let p ← l.px
  let rc := l.infoview
  if rc.isEmpty || rc.h < 2 || rc.w < 4 then none
  let st := s.infoState
  let w := rc.w - 1
  let b := buildAll st s.theme w
  let body := b.rows.size - min b.rows.size 1
  let first := 1 + min st.scroll (body - min body (rc.h - 1))
  let x1 := if l.infoPt > 0 then
    p.editor.x + p.editor.w - min (p.editor.x + p.editor.w) 1 else p.colX (rc.x + rc.w)
  -- scrolled by part of a row: the rows follow the tile's offset, and the row after them shows
  -- in part
  let tile? := p.tiles.find? fun t => t.name == "infoview"
  let extra := (tile?.map (·.rowsAfter p.geom.cellH)).getD 0
  let ptOf (row : Nat) : Nat × Nat := match tile? with
    | some t => p.tilePt t (rc.x + 1) row
    | none => p.cellPt p.tiles (rc.x + 1) row
  let mut out := #[]
  for i in [0:rc.h - 1 + extra] do
    let k := first + i
    if k ≥ b.rows.size then break
    let (x, y) := ptOf (rc.y + 1 + i)
    -- the infoview is a tile of its own: its rows are the cell height (not the bands of the editor
    -- column beside it, where the breadcrumbs row is 22)
    let (_, y2) := ptOf (rc.y + 2 + i)
    let h := if y2 > y && i + 2 < rc.h + extra then y2 - y else p.geom.cellH / 100
    let cells := b.rows.getD k #[]
    let lead := cells.size > 3 && (cells.extract 0 3).all (·.ch == ' ') && cells[3]!.ch != ' '
    out := out.push
      { k, box := ⟨x, y, x1 - min x1 x, h⟩, role := b.roles.getD k .plain,
        toggle := b.toggles.getD k none, lead }
  return (st, out)

/-- The text of a section head: the label and the count after it (`""` if there is none). -/
def sectionText (st : InfoviewState) : Toggle → String × String
  | .section .tacticState =>
    let n := st.goals.goals.size
    ("Tactic state", if n == 0 then "" else s!"{n} goal{if n == 1 then "" else "s"}")
  | .section .expectedType => ("Expected type", "")
  | .section .messages => (s!"Messages ({st.messagesAt.size})", "")
  | .section .allMessages => (s!"All Messages ({st.allMessages.size})", "")
  | _ => ("", "")

/-- The box of the restart button (over its row and the blank row above it). -/
def buttonBox (s : State) (r : Row) : PxRect :=
  let w := s.uiMetrics.widthPt font 400 "Restart File" + 2 * 11
  ⟨r.box.x + 4, r.box.y + r.box.h - min (r.box.y + r.box.h) btnH, w, btnH⟩

/-- The width of a cell in whole points (10 without pixel geometry). -/
def cellW (s : State) (l : Layout := layout s) : Nat := (l.px.map (·.geom.cellW)).getD 1000 / 100

/-- The ops of the prose and control rows for rows `rs` of the infoview state `st`. The state is the
state of the pane, or the live sample of the theme editor (`PxThemeSample`). Thus the sample is this
drawing. -/
def rowOps (s : State) (st : InfoviewState) (rs : Array Row) (l : Layout := layout s) :
    Array ChromeOp := Id.run do
  let th := s.theme
  let m := s.uiMetrics
  let bg := th.editor.bg
  let cw := cellW s l
  let selBg := match th.selection.bg with | .default => th.tabActiveBg | c => c
  let mut out : Array ChromeOp := #[]
  for r in rs do
    let b := r.box
    let rowBg := if st.focused && st.sel == r.k then selBg else bg
    match r.role, r.toggle with
    | .section, some t =>
      let (label, count) := sectionText st t
      out := out.push (.rect b.x b.y b.w b.h rowBg)
      let cp := Codicon.cp (if isCollapsed st t then "chevron-right" else "chevron-down")
      if m.icons then
        out := out.push
          (.icon cp (b.x + 2) (b.y + (b.h - min b.h 16) / 2) 16 (s.theme.fgOr .iconFg th.editor.fg))
      let ty := b.y + (b.h - min b.h (m.lineBox font)) / 2
      out := out.push
        (.text (b.x + 20) ty (m.ellipsize font 400 label (b.w - min b.w 24)) font th.editor.fg)
      if !count.isEmpty then
        let cx := b.x + 20 + m.widthPt font 400 label + 8
        if cx + m.widthPt font 600 count < b.x + b.w then
          out := out.push (.text cx ty count font (turnstileStyle th).fg 600)
    | .goalHead, some t =>
      -- the `▾ ` cells (3 and 4) become the twistie
      out := out.push (.rect (b.x + 3 * cw) b.y (2 * cw) b.h rowBg)
      let cp := Codicon.cp (if isCollapsed st t then "chevron-right" else "chevron-down")
      if m.icons then
        out := out.push
          (.icon cp (b.x + 3 * cw) (b.y + (b.h - min b.h 14) / 2) 14
            (s.theme.fgOr .iconFg th.dim.fg))
    | .message sev, _ =>
      -- a message's head row: the severity codicon in its three leading cells
      if r.lead && m.icons then
        let cp := Codicon.cp sev.word
        out := out.push (.icon cp (b.x + cw / 2) (b.y + (b.h - min b.h 14) / 2) 14 (th.diag sev).fg)
    | .restart, _ =>
      let bb := buttonBox s r
      out := out.push (.rect b.x bb.y b.w (b.y + b.h - min (b.y + b.h) bb.y) bg)
      out := out ++ PxThemeEd.button s bb "Restart File" true
    | _, _ => pure ()
  let _ := cw
  return out

/-- The painter of the prose and control rows of the infoview body, in points. Empty without pixel
chrome or an infoview. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp :=
  match rows? s l with
  | some (st, rs) =>
    let ops := rowOps s st rs l
    -- scrolled by part of a row: cut at the tile, as its cells are
    let tile? := l.px.bind fun p =>
      (p.tiles.find? fun t => t.name == "infoview" && t.inPart).map (p, ·)
    match tile? with
    | some (p, t) =>
      if ops.isEmpty then ops else
      let r := p.tileRect t
      #[.clip r.x r.y r.w r.h] ++ ops ++ #[.unclip]
    | none => ops
  | none => #[]

/-- The restart button stands for the button cell of its row (also over the blank row above). -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s)
    (rows : Option (InfoviewState × Array Row) := rows? s l) : Option (Nat × Nat) := do
  let (_, rs) ← rows
  let r ← rs.find? (·.role == .restart)
  if !(buttonBox s r).contains x y then none
  let i := rs.findIdx? (·.k == r.k) |>.getD 0
  return (l.infoview.x + 2, l.infoview.y + 1 + i)

/-- The named targets: `infoview.restart`, `infoview.section:<label>` (spaces as `_`, without the
count) and `infoview.goal:<n>` (a goal head). -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let some (st, rs) := rows? s l | return #[]
  let mut out := #[]
  for r in rs do
    match r.role, r.toggle with
    | .section, some t =>
      let n := ((sectionText st t).1.splitOn " (").headD ""
      out := out.push (s!"infoview.section:{n.map fun c => if c == ' ' then '_' else c}", r.box)
    | .goalHead, some (.goal i) => out := out.push (s!"infoview.goal:{i + 1}", r.box)
    | .restart, _ => out := out.push ("infoview.restart", buttonBox s r)
    | _, _ => pure ()
  return out

end Ideil.UI.PxInfoBody
