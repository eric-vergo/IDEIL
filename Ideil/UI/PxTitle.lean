/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.Codicon
import Ideil.UI.VM.Types

/-!
# The title bar (the command bar row) in pixels

The custom title bar content of VS Code (`docs/design/chrome.md`, "Title bar") in the title row.
With the unified title bar, the row starts after the traffic lights (`PxGeom.titleInset`). A press
on the row outside the controls drags the window (`noDrag`). The row has these items:

* At the left, the `≡` menu and ← → (Go Back and Go Forward, dim when there is nothing in that
  direction).
* In the middle, the command center. It has the `commandBar` color (`toolbarHoverBg` under the
  pointer), a `commandBarBorder` border and radius 6. It is 22 high, at most 38 % of the window and
  at most 600. It shows the search icon and `file — workspace` in 12 points.
* At the right, the layout toggles, when there is room next to the command center:
  `layout-sidebar-left`, `layout-panel`, and `layout-sidebar-right` for the infoview.

A layout toggle is filled when its part is shown, and is the `-off` outline when its part is hidden,
both in the foreground color. The toggle of the infoview is filled and dim when the infoview gives
its place to a split. Without icons (the text-only metrics), only the command center is drawn.

Each item stands for its cell of the bar row (`Layout.barCols`, `barBox`, `cellOf`), so the cell
rules of the bar apply. The controls are semantic targets (`Target`). The hit rectangles of the bar
(`hits`) give both its named targets and its layer of the GUI hit map (`layer`).
-/

namespace Ideil.UI.PxTitle

open Ideil.Term

/-- The code point of the `menu` codicon. -/
def cpMenu : Nat := Codicon.cp "menu"
/-- The code point of the `arrow-left` codicon. -/
def cpBack : Nat := Codicon.cp "arrow-left"
/-- The code point of the `arrow-right` codicon. -/
def cpFwd : Nat := Codicon.cp "arrow-right"
/-- The code point of the `search` codicon. -/
def cpSearch : Nat := Codicon.cp "search"
/-- The code point of the `layout-sidebar-left` codicon. -/
def cpSide : Nat := Codicon.cp "layout-sidebar-left"
/-- The code point of the `layout-panel` codicon. -/
def cpPanel : Nat := Codicon.cp "layout-panel"
/-- The code point of the `layout-sidebar-right` codicon. -/
def cpInfo : Nat := Codicon.cp "layout-sidebar-right"

/-- The code point of the `-off` variant of the codicon `cp` of a layout toggle (the toggle when the
surface is hidden). For another icon, this is `cp` itself. -/
def offOf (cp : Nat) : Nat :=
  if cp == cpSide then
    Codicon.cp "layout-sidebar-left-off" else if cp == cpPanel then Codicon.cp "layout-panel-off"
  else if cp == cpInfo then Codicon.cp "layout-sidebar-right-off" else cp

/-- A title bar control. -/
inductive Target
  /-- The `≡` application menu. -/
  | menu
  /-- Go Back. -/
  | back
  /-- Go Forward. -/
  | forward
  /-- The layout toggle of the side bar. -/
  | sidebar
  /-- The layout toggle of the panel. -/
  | panel
  /-- The layout toggle of the infoview. -/
  | infoview
  /-- The command center. -/
  | centre
deriving Repr, BEq, Inhabited

instance : VM.Named Target where
  name
    | .menu => "title.menu" | .back => "title.back" | .forward => "title.forward"
    | .sidebar => "title.sidebar" | .panel => "title.panel" | .infoview => "title.infoview"
    | .centre => "title.centre"

/-- The cell of the bar row that a control stands for (`Layout.barCols`, `barBox`). -/
def cellOf (l : Layout) : Target → Nat × Nat
  | .menu => (Layout.barMenuCol, l.commandBar.y)
  | .back => (l.barCols.1, l.commandBar.y)
  | .forward => (l.barCols.2.1, l.commandBar.y)
  | .sidebar => (l.barCols.2.2.1, l.commandBar.y)
  | .panel => (l.barCols.2.2.2.1, l.commandBar.y)
  | .infoview => (l.barCols.2.2.2.2, l.commandBar.y)
  | .centre => (l.barBox.x + 1, l.commandBar.y)

/-- The items of the bar: (control, icon, box, the cell that it stands for). Empty without a title
bar.

* The menu and the two arrows are at the left.
* The three layout toggles are at the right, when the bar has room for them next to the command
  center. -/
def items (s : State) (l : Layout := layout s) :
    Array (Target × Nat × PxRect × (Nat × Nat)) := Id.run do
  let some p := l.px | return #[]
  if p.title.isEmpty then return #[]
  let t := p.title
  let y := t.y + (t.h - min t.h 22) / 2
  let (_, _, cs, _, _) := l.barCols
  let b := l.barBox
  let item (k : Target) (cp x : Nat) : Target × Nat × PxRect × (Nat × Nat) :=
    (k, cp, ⟨x, y, 22, 22⟩, cellOf l k)
  -- after the traffic lights when the title bar is unified (`PxGeom.titleInset`)
  let x0 := p.geom.titleInset
  let mut out :=
    #[item .menu cpMenu (x0 + 8), item .back cpBack (x0 + 34), item .forward cpFwd (x0 + 58)]
  let r := t.x + t.w
  if cs > b.x + b.w then
    out := out ++
      #[item .sidebar cpSide (r - min r 86), item .panel cpPanel (r - min r 60),
        item .infoview cpInfo (r - min r 34)]
  return out

/-- The box of the command center: centered in the window, 22 high, 38 % of the window wide and at
most 600. The value is `none` without a title bar, or without a command box in the bar row. -/
def centre (s : State) (l : Layout := layout s) : Option PxRect := do
  let _ := s
  let p ← l.px
  if p.title.isEmpty || l.barBox.isEmpty then none
  let w := min 600 (p.window.w * 38 / 100)
  return ⟨(p.window.w - min p.window.w w) / 2, p.title.y + (p.title.h - min p.title.h 22) / 2, w,
    22⟩

/-- The painter of the title bar, in points. It draws the command center, and with icons the `≡`
menu, the back and forward arrows and the layout toggles (`items`). Each has its hover background.
Empty without a title bar. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some p := l.px | return #[]
  if p.title.isEmpty then return #[]
  let m := s.uiMetrics
  let th := s.theme
  let fg := s.theme.fgOr .titleBar th.dim.fg
  let fgOn := th.editor.fg
  let mut out := #[]
  if let some c := centre s l then
    let hov := s.hoverPt.any fun (x, y) => c.contains x y
    out := out.push
      (.rect c.x c.y c.w c.h
        (if hov then
          s.theme.bgOr .toolbarHoverBg (s.theme.bgOr .commandBar th.tabActiveBg) else
            s.theme.bgOr .commandBar th.tabActiveBg) 6)
    out := out.push (.stroke c.x c.y c.w c.h (s.theme.fgOr .commandBarBorder th.borderLine) 1 6)
    let ws := s.tree.root.fileName.getD ""
    let txt := if ws.isEmpty then s.cur.tabName else s!"{s.cur.tabName} — {ws}"
    let txt := m.ellipsize 12 400 txt (c.w - min c.w 40)
    let tw := m.widthPt 12 400 txt + (if m.icons then 20 else 0)
    let x0 := c.x + (c.w - min c.w tw) / 2
    if m.icons then out := out.push (.icon cpSearch x0 (c.y + 3) 16 (s.theme.fgOr .commandBar fg))
    out := out.push
      (.text
        (x0 +
          (if m.icons then
            20 else
              0)) (c.y + (22 - min 22 (m.lineBox 12)) / 2) txt 12 (s.theme.fgOr .commandBar fgOn))
  if m.icons then
    for (k, cp, b, _) in items s l do
      -- Go Forward is lit only with a place to go to other than here (a
      -- forward entry equal to the current place goes nowhere), and a dimmed arrow takes no hover
      let here := s.navHere?
      let on := match k with
        | .back => !s.nav.back.isEmpty | .forward => s.nav.fwd.any (some · != here)
        | .sidebar =>
          !l.sidebar.isEmpty | .panel => !l.panel.isEmpty | .infoview => !l.infoview.isEmpty
        | _ => true
      let nav := k == .back || k == .forward
      let hov := (on || !nav) && s.hoverPt.any fun (x, y) => b.contains x y
      if hov then
        out := out.push
          (.rect b.x b.y b.w b.h (s.theme.bgOr .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
      -- VS Code's layout toggles: the filled icon while the part is shown, its `-off`
      -- outline while hidden; the infoview on but yielding to a split: filled, dim
      let yields := k == .infoview && !on && s.prefs.infoview && s.other?.isSome &&
        !(layout { s with other? := none }).infoview.isEmpty
      let toggle := k == .sidebar || k == .panel || k == .infoview
      let cp := if toggle && !on && !yields then offOf cp else cp
      out :=
        out.push (.icon cp (b.x + 3) (b.y + 3) 16 (if on || (toggle && !yields) then fgOn else fg))
  return out

/-- The hit rectangles of the bar: its items, then the command center. -/
def hits (s : State) (l : Layout := layout s) : VM.Hits Target :=
  (items s l).map (fun (k, _, b, _) => (k, b)) ++
    ((centre s l).map fun c => #[(.centre, c)]).getD #[]

/-- The layer of the bar in the GUI hit map. A control stands for its cell of the bar row, and the
rest of the bar stands for no cell. The value is `none` without the bar. -/
def layer (s : State) (l : Layout := layout s) : Option VM.Layer := do
  let p ← l.px
  return VM.Layer.ofHits .title p.title (hits s l) fun k => let (c, r) := cellOf l k; .cell c r

/-- The rectangles of the controls of the title row (flattened x y w h), for the unified title bar.
A press in other places on the row drags the window. -/
def noDrag (s : State) (l : Layout := layout s) : Array Nat :=
  ((items s l).map (·.2.2.1) ++ (centre s l).toArray).flatMap fun r => #[r.x, r.y, r.w, r.h]

/-- The named targets in points: `title.menu`, `title.back`, `title.forward`, `title.sidebar`,
`title.panel`, `title.infoview` and `title.centre`. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := (hits s l).named

end Ideil.UI.PxTitle
