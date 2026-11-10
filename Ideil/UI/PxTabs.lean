import Ideil.UI.View
import Ideil.UI.PxIcons

/-!
# The editor tab strips in pixels (round 5 V3)

VS Code 1.145.2's connected editor tabs (`docs/decisions/WP5-V3-chrome.md`, "Tab strip"): a 32
point strip on `editorGroupHeader.connectedTabsBackground` with a 1 point bottom border; the active
tab on the editor background, joined to the editor (no bottom border, 1 point sides); inactive tabs
with 1 × 16 dividers; each tab: padding 8, the file icon (16), 6, the label (13 points), the
actions slot (28: the close button 16, shown on the active and the hovered tab; a dirty tab shows a
dot there that turns into the close button on hover); the group actions (split, more) at the
right.

The tabs are the cell strip's (`State.tabBarItems`, which in pixel mode gives each tab the cells
its pixel width needs), so a point over a tab is over that tab's cells and every cell rule
(activate, drag, middle press, menu, `‹ ›`) applies; only the close button needs its own mapping
(`cellAt?`: the pixel button → the label's `×` cell). The group actions are commands (`actionAt?`).
-/

namespace Ideil.UI.PxTabs

open Ideil.Term

def font : Nat := 13
def cpClose : Nat := Codicon.cp "close"
def cpDirty : Nat := Codicon.cp "circle-filled"
def cpSplit : Nat := Codicon.cp "split-horizontal"
def cpMore : Nat := Codicon.cp "ellipsis"
def cpLeft : Nat := Codicon.cp "chevron-left"
def cpRight : Nat := Codicon.cp "chevron-right"

/-- A tab as placed: document index, rectangle (points), label shown, flags. -/
structure Tab where
  i : Nat
  x : Nat
  w : Nat
  label : String
  active : Bool
  dirty : Bool
  /-- Its cells in the strip (first column offset, width). -/
  cx : Nat := 0
  cn : Nat := 0
deriving Repr, BEq, Inhabited

/-- One group's strip: its state (the other group: `State.inactiveLook`), its rect, its tabs, the
`‹ ›` flags, and whether it is the focused group. -/
structure Strip where
  st : State
  cells : Rect
  rect : PxRect
  tabs : Array Tab
  left : Bool
  more : Bool
  focused : Bool
deriving Inhabited

/-- The strips of the frame: the focused group's, then the other group's (a split). -/
def strips (s : State) : Array Strip := Id.run do
  let l := layout s
  let some p := l.px | return #[]
  let cw := p.geom.cellW
  let one (st : State) (r : Rect) (focused : Bool) : Option Strip :=
    if r.isEmpty then none else
    let (y, h) := p.rowBand r.y
    let rect : PxRect := ⟨p.colX r.x, y, r.w * cw / 100, h⟩
    let (left, more, items) := st.tabBarItems r.w
    let tabs := items.map fun (i, dx, lab) =>
      let d := st.docs.getD i default
      let wc := Ideil.Term.listWidth lab.toList
      { i, x := rect.x + dx * cw / 100, w := wc * cw / 100, label := d.pxTabName, active := i == st.active,
        dirty := d.doc.dirty, cx := dx, cn := wc : Tab }
    some { st, cells := r, rect, tabs, left, more, focused }
  let mut out := #[]
  if let some t := one s l.tabBar true then out := out.push t
  if !l.splitBorder.isEmpty then
    let s2 := s.inactiveLook
    if let some t := one s2 (layout s2).tabBar false then out := out.push t
  return out

/-- A tab's close button box (20 points square: the 16 point icon and its padding 2). -/
def closeBox (t : Tab) (strip : PxRect) : PxRect :=
  ⟨t.x + t.w - min (t.x + t.w) (6 + 16 + 2), strip.y + (strip.h - min strip.h 20) / 2, 20, 20⟩

/-- The group action buttons (split, more) at the strip's right: 26 points apart, 22 square. -/
def actionBoxes (st : Strip) : Array (Nat × PxRect) :=
  let r := st.rect
  let x0 := r.x + r.w - min (r.x + r.w) (4 + 2 * 26)
  let y := r.y + (r.h - min r.h 22) / 2
  #[(cpSplit, ⟨x0 + 2, y, 22, 22⟩), (cpMore, ⟨x0 + 28, y, 22, 22⟩)]

def hovered (s : State) (r : PxRect) : Bool := s.hoverPt.any fun (x, y) => r.contains x y

/-- The slot's colour, else `d`. -/
def bgOf (s : State) (x : ThemeSlot) (d : Color) : Color := match (s.theme.get x).bg with | .default => d | c => c
def fgOf (s : State) (x : ThemeSlot) (d : Color) : Color := match (s.theme.get x).fg with | .default => d | c => c

/-- A rectangle filled with its top corners rounded where it meets the card's (`left`, `right`):
the card's radius less its border (the strips sit in the card's top corners). -/
def topRounded (r : PxRect) (c : Color) (left right : Bool) : Array ChromeOp :=
  if !left && !right then #[.rect r.x r.y r.w r.h c] else
  let rad := VsM.radius - 1
  let half := r.h / 2
  #[.rect r.x r.y r.w r.h c rad, .rect r.x (r.y + half) r.w (r.h - half) c] ++
    (if left then #[] else #[.rect r.x r.y rad half c]) ++
    (if right then #[] else #[.rect (r.x + r.w - min (r.x + r.w) rad) r.y rad half c])

/-- The ops of one strip. -/
def stripOps (s : State) (st : Strip) : Array ChromeOp := Id.run do
  let th := s.theme
  let r := st.rect
  let m := s.uiMetrics
  let line := fgOf s .tabBorder th.borderLine
  -- `editorGroupHeader.connectedTabsBackground` (#202122 in Dark 2026: `editorWidget.background`)
  let barBg := bgOf s .widget th.tabInactiveBg
  let edBg := th.editor.bg
  let fgA := fgOf s .tabActive th.editor.fg
  let fgI := fgOf s .tabInactiveFg th.dim.fg
  let card := ((layout s).px.map (·.editor)).getD {}
  let atLeft := r.x ≤ card.x + 1
  let atRight := r.x + r.w + 2 ≥ card.x + card.w
  let mut out : Array ChromeOp := topRounded r barBg atLeft atRight ++ #[.rect r.x (r.y + r.h - 1) r.w 1 line]
  let lb := m.lineBox font
  let ty := r.y + (r.h - min r.h lb) / 2
  let iy := r.y + (r.h - min r.h 16) / 2
  out := out.push (.clip r.x r.y r.w r.h)
  for k in [0:st.tabs.size] do
    let t := st.tabs[k]!
    let hov := hovered s ⟨t.x, r.y, t.w, r.h⟩
    if t.active then
      out := out ++ topRounded ⟨t.x, r.y, t.w, r.h⟩ edBg (atLeft && t.x ≤ r.x) false ++
        #[.rect t.x r.y 1 r.h line, .rect (t.x + t.w - 1) r.y 1 r.h line]
    else
      if hov then out := out.push (.rect t.x r.y t.w (r.h - 1) (bgOf s .tabHover edBg))
      -- a divider between two inactive tabs
      let prevActive := k > 0 && st.tabs[k - 1]!.active
      if k > 0 && !prevActive then out := out.push (.rect t.x (r.y + (r.h - min r.h 16) / 2) 1 16 line)
    let (cp, ic) := match (st.st.docs.getD t.i default).kind with
      | .web _ => (PxIcons.cpGlobe, fgOf s .iconFg th.dim.fg)
      | .diff _ => (PxIcons.cpDiff, PxIcons.orange)
      | .themeEditor => (PxIcons.cpPaint, PxIcons.purple)
      | .welcome => (PxIcons.cpHome, PxIcons.blue)
      | .markdown _ => (PxIcons.cpPreview, PxIcons.blue)
      | _ => PxIcons.ofName t.label
    let x0 := t.x + State.pxTabPadL
    if m.icons then out := out.push (.icon cp x0 iy 16 ic)
    let lx := x0 + State.pxTabIcon + State.pxTabIconGap
    let room := t.w - min t.w (lx - t.x + State.pxTabActions)
    let fg := if t.active && st.focused then fgA else if t.active then fgOf s .tabUnfocusedActiveFg fgA else fgI
    out := out.push (.text lx ty (m.ellipsize font 400 t.label room) font fg)
    -- the actions slot: × on the active / hovered tab, ● on a dirty one (× while hovered)
    let cb := closeBox t r
    let overClose := hovered s cb && s.prefs.chrome.tabClose
    if overClose then out := out.push (.rect cb.x cb.y cb.w cb.h (bgOf s .toolbarHoverBg barBg) VsM.radiusSmall)
    -- `chrome.tabClose` off: no close button (the dirty dot stays)
    let closeOn := s.prefs.chrome.tabClose
    let icon? := if t.dirty && !(hov && closeOn) then some cpDirty else if closeOn && (t.active || hov) then some cpClose else none
    if let some c := icon? then
      if m.icons then out := out.push (.icon c (cb.x + 2) (cb.y + 2) 16 (if t.active then fgA else fgI))
  -- `‹ ›`: the strip scrolled (the cell strip's markers)
  let cw := (layout s).px.map (·.geom.cellW) |>.getD 700
  if st.left && m.icons then out := out.push (.icon cpLeft r.x iy 16 fgI)
  if st.more && m.icons then
    let mx := r.x + (st.cells.w - min st.cells.w (1 + State.pxActionCells (((layout s).px.map (·.geom)).getD default))) * cw / 100
    out := out.push (.icon cpRight mx iy 16 fgI)
  out := out.push .unclip
  -- the group actions
  for (cp, b) in actionBoxes st do
    if hovered s b then out := out.push (.rect b.x b.y b.w b.h (bgOf s .toolbarHoverBg barBg) VsM.radiusSmall)
    if m.icons then out := out.push (.icon cp (b.x + 3) (b.y + 3) 16 (fgOf s .iconFg fgI))
  return out

/-- Every strip's ops. -/
def ops (s : State) : Array ChromeOp := (strips s).flatMap (stripOps s)

/-- The cell a point over a strip stands for: over a close button, that tab's `×` cell (its label's
last cells but one); elsewhere `none` (the tile / band mapping applies: the tabs are the cells'). -/
def cellAt? (s : State) (x y : Nat) : Option (Nat × Nat) := do
  let st ← (strips s).find? (·.rect.contains x y)
  let t ← st.tabs.find? fun t => (closeBox t st.rect).contains x y
  return (st.cells.x + t.cx + t.cn - min t.cn 2, st.cells.y)

/-- The command a press on a group action stands for (`splitEditor`; `more`: the tab menu of the
group's active tab, as the shell's right press on its cell). -/
def actionAt? (s : State) (x y : Nat) : Option (Sum Command (Nat × Nat)) := do
  let st ← (strips s).find? (·.rect.contains x y)
  let (cp, _) ← (actionBoxes st).find? (·.2.contains x y)
  if cp == cpSplit then return .inl (if (layout s).splitBorder.isEmpty then .splitEditor else .joinEditors)
  let t ← st.tabs.find? (·.active)
  return .inr (st.cells.x + t.cx, st.cells.y)

/-- The named targets: `tab:<name>`, `tab.close:<name>`, `tabs.split`, `tabs.more` (the second
group's with a `2:` prefix: `tab:2:<name>`). -/
def targets (s : State) : Array (String × PxRect) := Id.run do
  let mut out := #[]
  let ss := strips s
  for k in [0:ss.size] do
    let st := ss[k]!
    let pre := if k == 0 then "" else "2:"
    for t in st.tabs do
      let n := t.label.map fun c => if c == ' ' then '_' else c
      out := out.push (s!"tab:{pre}{n}", (⟨t.x, st.rect.y, t.w, st.rect.h⟩ : PxRect))
      out := out.push (s!"tab.close:{pre}{n}", closeBox t st.rect)
    let bs := actionBoxes st
    if let some (_, b) := bs[0]? then out := out.push (s!"tabs.split{if k == 0 then "" else "2"}", b)
    if let some (_, b) := bs[1]? then out := out.push (s!"tabs.more{if k == 0 then "" else "2"}", b)
  return out

end Ideil.UI.PxTabs
