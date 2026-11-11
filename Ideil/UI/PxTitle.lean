import Ideil.UI.View
import Ideil.UI.Codicon

/-!
# The title bar (the command bar row) in pixels (round 5 V3)

VS Code's custom title bar content (`docs/decisions/WP5-V3-chrome.md`, "Title bar"), under the
native macOS title bar IDEiL keeps: the `≡` menu and ← → (Go Back / Forward, dim when there is
nothing that way) at the left, the command center in the middle (`commandCenter.background`, its
border, radius 6, 22 high, at most 38 % of the window and 600: the search icon and
`file — workspace`, 12 points), the layout toggles at the right (`layout-sidebar-left`,
`layout-panel`, `layout-sidebar-right` for the infoview; the shown ones in the foreground colour).
Each item stands for its cell of the bar row (`Layout.barCols`, `barBox`), so the bar's cell rules
apply (`cellAt?`).
-/

namespace Ideil.UI.PxTitle

open Ideil.Term

def cpMenu : Nat := Codicon.cp "menu"
def cpBack : Nat := Codicon.cp "arrow-left"
def cpFwd : Nat := Codicon.cp "arrow-right"
def cpSearch : Nat := Codicon.cp "search"
def cpSide : Nat := Codicon.cp "layout-sidebar-left"
def cpPanel : Nat := Codicon.cp "layout-panel"
def cpInfo : Nat := Codicon.cp "layout-sidebar-right"

def offOf (cp : Nat) : Nat :=
  if cp == cpSide then Codicon.cp "layout-sidebar-left-off" else if cp == cpPanel then Codicon.cp "layout-panel-off"
  else if cp == cpInfo then Codicon.cp "layout-sidebar-right-off" else cp

def bgOf (s : State) (x : ThemeSlot) (d : Color) : Color := match (s.theme.get x).bg with | .default => d | c => c
def fgOf (s : State) (x : ThemeSlot) (d : Color) : Color := match (s.theme.get x).fg with | .default => d | c => c

/-- The bar's items: (key, icon, box, the cell it stands for). -/
def items (s : State) : Array (String × Nat × PxRect × (Nat × Nat)) := Id.run do
  let l := layout s
  let some p := l.px | return #[]
  if p.title.isEmpty then return #[]
  let t := p.title
  let y := t.y + (t.h - min t.h 22) / 2
  let (cb, cf, cs, cp, ci) := l.barCols
  let row := l.commandBar.y
  let b := l.barBox
  let box (x : Nat) : PxRect := ⟨x, y, 22, 22⟩
  -- round 5 V4: after the traffic lights when the title bar is unified (`PxGeom.titleInset`)
  let x0 := p.geom.titleInset
  let mut out := #[("title.menu", cpMenu, box (x0 + 8), (Layout.barMenuCol, row)), ("title.back", cpBack, box (x0 + 34), (cb, row)),
    ("title.forward", cpFwd, box (x0 + 58), (cf, row))]
  let r := t.x + t.w
  if cs > b.x + b.w then
    out := out ++ #[("title.sidebar", cpSide, box (r - min r 86), (cs, row)), ("title.panel", cpPanel, box (r - min r 60), (cp, row)),
      ("title.infoview", cpInfo, box (r - min r 34), (ci, row))]
  return out

/-- The command center's box (centred). -/
def centre (s : State) : Option PxRect := do
  let l := layout s
  let p ← l.px
  if p.title.isEmpty || l.barBox.isEmpty then none
  let w := min 600 (p.window.w * 38 / 100)
  return ⟨(p.window.w - min p.window.w w) / 2, p.title.y + (p.title.h - min p.title.h 22) / 2, w, 22⟩

def ops (s : State) : Array ChromeOp := Id.run do
  let l := layout s
  let some p := l.px | return #[]
  if p.title.isEmpty then return #[]
  let m := s.uiMetrics
  let th := s.theme
  let fg := fgOf s .titleBar th.dim.fg
  let fgOn := th.editor.fg
  let mut out := #[]
  if let some c := centre s then
    let hov := s.hoverPt.any fun (x, y) => c.contains x y
    out := out.push (.rect c.x c.y c.w c.h (if hov then bgOf s .toolbarHoverBg (bgOf s .commandBar th.tabActiveBg) else bgOf s .commandBar th.tabActiveBg) 6)
    out := out.push (.stroke c.x c.y c.w c.h (fgOf s .commandBarBorder th.borderLine) 1 6)
    let ws := s.tree.root.fileName.getD ""
    let txt := if ws.isEmpty then s.cur.tabName else s!"{s.cur.tabName} — {ws}"
    let txt := m.ellipsize 12 400 txt (c.w - min c.w 40)
    let tw := m.widthPt 12 400 txt + (if m.icons then 20 else 0)
    let x0 := c.x + (c.w - min c.w tw) / 2
    if m.icons then out := out.push (.icon cpSearch x0 (c.y + 3) 16 (fgOf s .commandBar fg))
    out := out.push (.text (x0 + (if m.icons then 20 else 0)) (c.y + (22 - min 22 (m.lineBox 12)) / 2) txt 12 (fgOf s .commandBar fgOn))
  if m.icons then
    for (k, cp, b, _) in items s do
      -- F-3 (FINDINGS-3 V-4): Go Forward is lit only with a place to go to other than here (a
      -- forward entry equal to the current place goes nowhere), and a dimmed arrow takes no hover
      let here := s.navHere?
      let on := match k with
        | "title.back" => !s.nav.back.isEmpty | "title.forward" => s.nav.fwd.any (some · != here)
        | "title.sidebar" => !l.sidebar.isEmpty | "title.panel" => !l.panel.isEmpty | "title.infoview" => !l.infoview.isEmpty
        | _ => true
      let nav := k == "title.back" || k == "title.forward"
      let hov := (on || !nav) && s.hoverPt.any fun (x, y) => b.contains x y
      if hov then out := out.push (.rect b.x b.y b.w b.h (bgOf s .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
      -- round 5 V4: VS Code's layout toggles: the filled icon while the part is shown, its `-off`
      -- outline while hidden; the infoview on but yielding to a split (F-12, QA8-103): filled, dim
      let yields := k == "title.infoview" && !on && s.prefs.infoview && s.other?.isSome &&
        !(layout { s with other? := none }).infoview.isEmpty
      let toggle := k == "title.sidebar" || k == "title.panel" || k == "title.infoview"
      let cp := if toggle && !on && !yields then offOf cp else cp
      out := out.push (.icon cp (b.x + 3) (b.y + 3) 16 (if on || (toggle && !yields) then fgOn else fg))
  return out

/-- The cell a point on the title bar stands for: an item's, the command center's (its first
cell); elsewhere no cell. `none`: not on the bar. -/
def cellAt? (s : State) (x y : Nat) : Option (Nat × Nat) := do
  let l := layout s
  let p ← l.px
  if !p.title.contains x y then none
  if let some (_, _, _, c) := (items s).find? (·.2.2.1.contains x y) then return c
  if let some c := centre s then
    if c.contains x y then return (l.barBox.x + 1, l.commandBar.y)
  return (s.cols, s.rows)

/-- Round 5 V4: the rectangles of the title row's controls (flattened x y w h), for the unified
title bar: a press elsewhere on the row drags the window. -/
def noDrag (s : State) : Array Nat :=
  ((items s).map (·.2.2.1) ++ (centre s).toArray).flatMap fun r => #[r.x, r.y, r.w, r.h]

def targets (s : State) : Array (String × PxRect) :=
  (items s).map (fun (k, _, b, _) => (k, b)) ++ ((centre s).map fun c => #[("title.centre", c)]).getD #[]

end Ideil.UI.PxTitle
