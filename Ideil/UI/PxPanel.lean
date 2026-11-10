import Ideil.UI.View
import Ideil.UI.PxIcons

/-!
# The panel header in pixels (round 5 V3)

VS Code 1.145.2's panel title (`docs/decisions/WP5-V3-chrome.md`, "Panel"): 35 points, the tabs in
13 point title case (the reference shows `Problems  Output  Terminal …`, not the classic uppercase 11),
the active one on a 24 point pill (`list.inactiveSelectionBackground`, radius 4) in
`panelTitle.activeForeground`, the others in `panelTitle.inactiveForeground`, a count as a badge;
the actions at the right as icons (the tab's `[+]` / `[⟳]`, Maximize, Close). Each pill stands for its
tab's cells, each icon for its button's cells (`cellAt?`), the empty header (and the 4 point sash
between the editor and the panel cards) for a free header cell, where a drag resizes the panel.
-/

namespace Ideil.UI.PxPanel

open Ideil.Term

def font : Nat := 13
def cpAdd : Nat := Codicon.cp "add"
def cpRefresh : Nat := Codicon.cp "refresh"
def cpMax : Nat := Codicon.cp "screen-full"
def cpRestore : Nat := Codicon.cp "screen-normal"
def cpClose : Nat := Codicon.cp "close"

def bgOf (s : State) (x : ThemeSlot) (d : Color) : Color := match (s.theme.get x).bg with | .default => d | c => c
def fgOf (s : State) (x : ThemeSlot) (d : Color) : Color := match (s.theme.get x).fg with | .default => d | c => c
def hovered (s : State) (r : PxRect) : Bool := s.hoverPt.any fun (x, y) => r.contains x y

/-- `Problems (3)` → (`Problems`, `3`); other names as they are. -/
def splitCount (n : String) : String × String :=
  if n.endsWith ")" then
    match n.splitOn " (" with
    | [a, b] => (a, (b.dropEnd 1).toString)
    | _ => (n, "")
  else (n, "")

/-- A tab pill: the tab, its cells, label, badge and point box. -/
structure Pill where
  tab : PanelTab
  a : Nat
  z : Nat
  label : String
  badge : String
  box : PxRect
deriving Inhabited

/-- The header's rectangle (35 points under the panel card's top border). -/
def header (p : PxLayout) : PxRect := ⟨p.panel.x + 1, p.panel.y + 1, p.panel.w - min p.panel.w 2, VsM.paneTitleH⟩

def pills (s : State) (p : PxLayout) : Array Pill := Id.run do
  let m := s.uiMetrics
  let h := header p
  let y := h.y + (h.h - min h.h 24) / 2
  let mut x := h.x + 5
  let mut out := #[]
  for (t, lab, a, z) in s.panel.tabLabels s.build s.problems.size do
    let n := ((lab.trimAscii.toString.dropWhile (· == '[')).dropEndWhile (· == ']')).toString
    let (label, badge) := splitCount n
    let bw := if badge.isEmpty || badge == "0" then 0 else m.widthPt 11 600 badge + 8 + 6
    let w := 8 + m.widthPt font 400 label + bw + 8
    out := out.push { tab := t, a, z, label, badge := if bw == 0 then "" else badge, box := ⟨x, y, w, 24⟩ }
    x := x + w + 4
  return out

/-- The header actions, right to left: Close, Maximize, then the tab's buttons; each with its cells
(relative to the panel's x). -/
def actions (s : State) (p : PxLayout) : Array (Nat × PxRect × Nat) := Id.run do
  let l := layout s
  let h := header p
  let y := h.y + (h.h - min h.h 22) / 2
  let pw := l.panel.w
  let mut out := #[]
  let mut x := h.x + h.w - min (h.x + h.w) (8 + 22)
  if s.prefs.chrome.panelButtons && pw ≥ 8 then
    out := out.push (cpClose, (⟨x, y, 22, 22⟩ : PxRect), pw - 1)
    x := x - 26
    out := out.push ((if s.panelRowsPrev.isSome then cpRestore else cpMax), (⟨x, y, 22, 22⟩ : PxRect), pw - 3)
    x := x - 26
    for (a, _, c) in (Panel.headerButtonCells s.panel.tab s.build.data.running pw).2.reverse do
      let cp := if c == .newTerminal then cpAdd else cpRefresh
      out := out.push (cp, (⟨x, y, 22, 22⟩ : PxRect), a)
      x := x - 26
  return out

def ops (s : State) : Array ChromeOp := Id.run do
  let l := layout s
  let some p := l.px | return #[]
  if p.panel.isEmpty then return #[]
  let m := s.uiMetrics
  let th := s.theme
  let h := header p
  let fgA := fgOf s .panelHeader th.editor.fg
  let fgI := fgOf s .panelTitleInactive th.dim.fg
  let mut out := #[]
  for pl in pills s p do
    let act := pl.tab == s.panel.tab
    let hov := hovered s pl.box
    if act then out := out.push (.rect pl.box.x pl.box.y pl.box.w pl.box.h (bgOf s .listInactiveSel th.tabActiveBg) VsM.radiusSmall)
    else if hov then out := out.push (.rect pl.box.x pl.box.y pl.box.w pl.box.h (bgOf s .listHover th.tabActiveBg) VsM.radiusSmall)
    let ty := pl.box.y + (24 - min 24 (m.lineBox font)) / 2
    out := out.push (.text (pl.box.x + 8) ty pl.label font (if act || hov then fgA else fgI))
    if !pl.badge.isEmpty then
      let bx := pl.box.x + 8 + m.widthPt font 400 pl.label + 6
      let bw := m.widthPt 11 600 pl.badge + 8
      out := out.push (.rect bx (pl.box.y + 4) bw 16 (bgOf s .badge th.accent.fg) 8)
      out := out.push (.text (bx + 4) (pl.box.y + 4 + (16 - min 16 (m.lineBox 11)) / 2) pl.badge 11 (fgOf s .badge (.rgb 255 255 255)) 600)
  if m.icons then
    for (cp, b, _) in actions s p do
      if hovered s b then out := out.push (.rect b.x b.y b.w b.h (bgOf s .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
      out := out.push (.icon cp (b.x + 3) (b.y + 3) 16 (fgOf s .iconFg fgI))
  let _ := h
  return out

/-- A header cell no tab or button covers (a drag there resizes the panel), `none` if there is none. -/
def freeCell (s : State) : Option (Nat × Nat) :=
  let l := layout s
  let z := ((s.panel.tabLabels s.build s.problems.size).back?.map (·.2.2.2)).getD 1
  let firstBtn := ((Panel.headerButtonCells s.panel.tab s.build.data.running l.panel.w).2[0]?.map (·.1)).getD (l.panel.w - min l.panel.w 4)
  if z + 1 < firstBtn then some (l.panel.x + z + 1, l.panel.y) else none

/-- The cell a point on the header (or the sash above the panel card) stands for. -/
def cellAt? (s : State) (x y : Nat) : Option (Nat × Nat) := do
  let l := layout s
  let p ← l.px
  if p.panel.isEmpty then none
  let h := header p
  let sash : PxRect := ⟨p.panel.x, p.editor.y + p.editor.h, p.panel.w, p.panel.y - min p.panel.y (p.editor.y + p.editor.h)⟩
  if sash.contains x y || (p.panel.contains x y && y < p.panel.y + 1) then return (freeCell s).getD (s.cols, s.rows)
  if !h.contains x y then none
  if let some pl := (pills s p).find? (·.box.contains x y) then return (l.panel.x + pl.a + 1, l.panel.y)
  if let some (_, _, c) := (actions s p).find? (·.2.1.contains x y) then return (l.panel.x + c, l.panel.y)
  return (freeCell s).getD (s.cols, s.rows)

/-- The named targets: `panel.tab:<label>` (`panel.tab:Problems`), `panel.action:<close|max|add|refresh>`,
`panel.sash`. -/
def targets (s : State) : Array (String × PxRect) := Id.run do
  let l := layout s
  let some p := l.px | return #[]
  if p.panel.isEmpty then return #[]
  let mut out := #[]
  for pl in pills s p do
    let n := (pl.label.splitOn ":").head!.map fun c => if c == ' ' then '_' else c
    out := out.push (s!"panel.tab:{n}", pl.box)
  for (cp, b, _) in actions s p do
    let k := if cp == cpClose then "close" else if cp == cpMax || cp == cpRestore then "max" else if cp == cpAdd then "add" else "refresh"
    out := out.push (s!"panel.action:{k}", b)
  out := out.push ("panel.sash", ⟨p.panel.x, p.editor.y + p.editor.h, p.panel.w, p.panel.y - min p.panel.y (p.editor.y + p.editor.h)⟩)
  return out

end Ideil.UI.PxPanel
