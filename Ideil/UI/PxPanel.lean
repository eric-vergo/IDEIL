/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.PxIcons
import Ideil.UI.PanelRows
import Ideil.UI.Panel

/-!
# The panel header and the Problems list in pixels

The panel title of VS Code 1.145.2 (`docs/design/chrome.md`, "Panel"):

* The title is 35 points.
* The tabs are in 13 point title case. The reference shows `Problems  Output  Terminal …`, not the
  classic uppercase 11.
* The active tab is on a 24 point pill (`list.inactiveSelectionBackground`, radius 4), in
  `panelTitle.activeForeground`. The other tabs are in `panelTitle.inactiveForeground`. A count is a
  badge.
* The actions are icons at the right: the `[+]` or `[⟳]` of the tab, Maximize and Close.

Each pill stands for the cells of its tab, and each icon for the cells of its button (`cellAt?`).
The empty header, and the 4 point sash between the editor and the panel cards, stand for a free
header cell. A drag there resizes the panel.
-/

namespace Ideil.UI.PxPanel

open Ideil.Term

/-- The text size of the panel title and list (points). -/
def font : Nat := 13
/-- The code point of the `add` codicon. -/
def cpAdd : Nat := Codicon.cp "add"
/-- The code point of the `screen-full` codicon (Maximize). -/
def cpMax : Nat := Codicon.cp "screen-full"
/-- The code point of the `screen-normal` codicon (Restore). -/
def cpRestore : Nat := Codicon.cp "screen-normal"

/-- `Problems (3)` → (`Problems`, `3`). Other names stay as they are. -/
def splitCount (n : String) : String × String :=
  if n.endsWith ")" then
    match n.splitOn " (" with
    | [a, b] => (a, (b.dropEnd 1).toString)
    | _ => (n, "")
  else (n, "")

/-- A tab pill: the tab, its cells, label, badge and point box. -/
structure Pill where
  /-- The panel tab the pill stands for. -/
  tab : PanelTab
  /-- The first cell column of the label of the tab. -/
  a : Nat
  /-- The cell column after the label of the tab. -/
  z : Nat
  /-- The name of the tab without its count. -/
  label : String
  /-- The count of the tab, or `""` when no count is shown. -/
  badge : String
  /-- The box of the pill in points. -/
  box : PxRect
deriving Inhabited

/-- Each tab pill of the panel in header order, with its box in points, also when it does not fit.
`pills` keeps the pills that fit. -/
def allPills (s : State) (p : PxLayout) : Array Pill := Id.run do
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
    out := out.push
      { tab := t, a, z, label, badge := if bw == 0 then "" else badge, box := ⟨x, y, w, 24⟩ }
    x := x + w + 4
  return out

/-- The header actions from right to left: Close, Maximize, then the buttons of the tab. Each has
its cells, relative to the x of the panel. -/
def actions (s : State) (p : PxLayout) (l : Layout := layout s) :
    Array (Nat × PxRect × Nat) := Id.run do
  let h := header p
  let y := h.y + (h.h - min h.h 22) / 2
  let pw := l.panel.w
  let mut out := #[]
  let mut x := h.x + h.w - min (h.x + h.w) (8 + 22)
  if s.prefs.chrome.panelButtons && pw ≥ 8 then
    out := out.push (PxIcons.cpClose, (⟨x, y, 22, 22⟩ : PxRect), pw - 1)
    x := x - 26
    out := out.push
      ((if s.panelRowsPrev.isSome then cpRestore else cpMax), (⟨x, y, 22, 22⟩ : PxRect), pw - 3)
    x := x - 26
    for (a, _, c) in (Panel.headerButtonCells s.panel.tab s.build.data.running pw).2.reverse do
      let cp := match c with
        | .newTerminal => cpAdd
        | .searchToggleCase => Codicon.cp "case-sensitive"  -- the Search tab's toggles
        | .searchToggleWord => Codicon.cp "whole-word"
        | .searchToggleRegex => Codicon.cp "regex"
        | _ => PxIcons.cpRefresh
      out := out.push (cp, (⟨x, y, 22, 22⟩ : PxRect), a)
      x := x - 26
  return out

/-- The body buttons of the tab (`Panel.buttons`) in the header, to the left of the actions. These
are `[Cancel]` of the Build tab, `[Refresh]` of the Sorries tab, and `[Run] [Clear] [History]` of
the Scratchpad.

* Cancel is a secondary button.
* The other buttons are icon actions, because VS Code keeps the actions of a view in its title bar
  (`refresh`, `play`, `clear-all`, `history`).

Each stands for the cell of its button on body row 0. Each entry has the icon (or 0 for a text
button), the label and the box. It also has the cell column relative to the x of the panel. -/
def bodyButtons (s : State) (p : PxLayout) (l : Layout := layout s) :
    Array (Nat × String × PxRect × Nat) := Id.run do
  let h := header p
  let acts := actions s p l
  let mut x := (acts.back?.map (·.2.1.x)).getD (h.x + h.w - min (h.x + h.w) 8)
  let mut out := #[]
  let cells := (Panel.buttonCells s.panel.tab s.build.data.running).2
  for (a, _, c) in cells.reverse do
    let label := match c with
      | .buildCancel => "Cancel" | .scratchRun => "Run" | .scratchClear => "Clear"
      | .scratchHistory => "History" | .sorryTracker => "Refresh" | _ => "?"
    if c == .buildCancel then
      let w := s.uiMetrics.widthPt 12 400 label + 2 * 10
      x := x - min x (w + 6)
      out := out.push (0, label, (⟨x, h.y + (h.h - min h.h 22) / 2, w, 22⟩ : PxRect), a)
    else
      let cp := Codicon.cp (match c with
        | .scratchRun =>
          "play" | .scratchClear => "clear-all" | .scratchHistory => "history" | _ => "refresh")
      x := x - min x 26
      out := out.push (cp, label, (⟨x, h.y + (h.h - min h.h 22) / 2, 22, 22⟩ : PxRect), a)
  return out

/-- The left edge, in points, of the buttons of the header (the actions and the body buttons of the
tab). When there are no buttons, this is the right end of the header less its margin. -/
def toolbarLeft (s : State) (p : PxLayout) (l : Layout := layout s) : Nat :=
  let h := header p
  let xs := (actions s p l).map (·.2.1.x) ++ (bodyButtons s p l).map (·.2.2.1.x)
  xs.foldl min (h.x + h.w - min (h.x + h.w) 8)

/-- The width of the overflow button (the `...` action of VS Code, 22 points and its 4 point gaps).
-/
def moreW : Nat := 26

/-- The tab pills of the panel that are drawn. These are the pills that end to the left of the
buttons of the header (`toolbarLeft`). Thus the toolbar is never drawn over the label or count of a
tab.

When some pills do not fit, the room of the overflow button (`moreW`, `more?`) stays after them. VS
Code also moves the tabs that do not fit into the overflow menu of its panel. The active tab is
always shown. When it does not fit, it takes the place of the last pill that fits. -/
def pills (s : State) (p : PxLayout) (l : Layout := layout s) : Array Pill := Id.run do
  let all := allPills s p
  let right0 := toolbarLeft s p l
  let fitsIn (r x w : Nat) : Bool := x + w + 4 ≤ r
  if all.all fun pl => fitsIn right0 pl.box.x pl.box.w then return all
  let right := right0 - min right0 moreW
  let fits (x w : Nat) : Bool := fitsIn right x w
  let shown := all.filter fun pl => fits pl.box.x pl.box.w
  if shown.any (·.tab == s.panel.tab) then return shown
  let some act := all.find? (·.tab == s.panel.tab) | return shown
  let next (ps : Array Pill) : Nat :=
    (ps.back?.map fun pl => pl.box.x + pl.box.w + 4).getD ((header p).x + 5)
  let mut kept := shown
  while !kept.isEmpty && !fits (next kept) act.box.w do kept := kept.pop
  if !fits (next kept) act.box.w then return kept
  return kept.push { act with box := { act.box with x := next kept } }

/-- The overflow button and the tabs that it lists, when some tabs do not fit (`pills`). This is the
box of the button (22 points square, after the last shown pill) and the hidden pills in header
order. -/
def more? (s : State) (p : PxLayout) (l : Layout := layout s) : Option (PxRect × Array Pill) :=
  let all := allPills s p
  let shown := pills s p l
  if shown.size == all.size then none else
  let hidden := all.filter fun pl => !shown.any (·.tab == pl.tab)
  let h := header p
  let x := (shown.back?.map fun pl => pl.box.x + pl.box.w + 4).getD (h.x + 5)
  some (⟨x, h.y + (h.h - min h.h 22) / 2, 22, 22⟩, hidden)

/-- The rows of the overflow menu: each hidden tab by its name (and count). The active tab is marked
`✓`, because it is also shown as a pill. -/
def moreItems (s : State) (hidden : Array Pill) : Array MenuItem :=
  hidden.map fun pl =>
    { title := (if pl.tab == s.panel.tab then "✓ " else "") ++ pl.label ++
        (if pl.badge.isEmpty then "" else s!" ({pl.badge})"),
      action := .panelTab pl.tab }

/-- The message of an empty list tab (the first row of the cell body) in the UI font, 22 high and 20
in (`.markers-panel .message-box-container`). VS Code shows "No problems have been detected…" in the
same way. It is drawn over the monospace cell text. -/
def emptyOps (s : State) (p : PxLayout) : Array ChromeOp := Id.run do
  let pn := s.panel
  let empty := match pn.tab with
    | .problems => s.problems.isEmpty | .references => pn.refs.isEmpty
    | .audit => pn.auditRows.isEmpty | .sorries => pn.sorryRows.isEmpty | _ => false
  if !empty || pn.tab == .sorries then return #[]  -- Sorries has a button row above its list
  let msg := match pn.tab with
    | .problems => s.problemsEmptyText
    | .audit => "No audit yet (Comparator: Audit Challenge vs Solution)"
    | _ => s!"No references ({KeyMap.keyName s.isGui .references} on an identifier lists them here)"
  let h := header p
  let y := h.y + h.h
  let bot := p.panel.y + p.panel.h
  if y + 24 > bot then return #[]
  let m := s.uiMetrics
  let bg := s.theme.bgOr .panel s.theme.editor.bg
  #[.rect h.x y h.w 24 bg,
    .text (h.x + 20) (y + (22 - min 22 (m.lineBox font)) / 2)
    (m.ellipsize font 400 msg (h.w - min h.w 28)) font
    (s.theme.fgOr .panel s.theme.editor.fg)]

/-- The rows of the Problems list in pixels: (first shown problem, rows that fit). The cell list
keeps the selection inside its 18 point rows. The 22 point rows show a window that holds the
selection, unless the wheel moved the view last (`PanelState.listWheel`,
`PxPanelList.problemStart`). -/
def problemWindow (s : State) (p : PxLayout) : Nat × Nat :=
  let n := (bodyRect p).h / VsM.rowH
  (PxPanelList.problemStart s n, n)

/-- The rows after a window of `n` rows of 22 points in the body `b`, which the body shows in part.
Their number (0 to 2) comes from the part of a row that the wheel scrolled out (`sub`), and the
points under the whole rows. VS Code also draws the rows that its view cuts. -/
def listAfter (b : PxRect) (n sub : Nat) : Nat :=
  (sub + (b.h - min b.h (n * VsM.rowH)) + VsM.rowH - 1) / VsM.rowH

/-- The rectangles of the list rows of a window of `n` rows in the body `b`, and the clip of the
rows (the body).

* The first row moves up by `sub` points (the part of a row that the wheel scrolled out).
* The rows after the window, which the body shows in part, are included (`listAfter`). -/
def listRows (b : PxRect) (n sub : Nat) : Array PxRect × PxRect :=
  let drawn := n + listAfter b n sub
  ((Array.range drawn).map fun k => ⟨b.x, RowScroll.rowY b.y VsM.rowH sub k, b.w, VsM.rowH⟩, b)

/-- The rows of the Problems tab, as in the markers list of VS Code, over the monospace cell rows:

* Each row is 22 high, with the severity codicon (16, `editorError/Warning/Info.foreground`), the
  message (13), then the file and `[Ln, Col]` dim.
* The selection is `list.activeSelectionBackground` when the panel has the focus, and otherwise the
  inactive selection.
* A hovered row is `list.hoverBackground`. -/
def problemOps (s : State) (p : PxLayout) : Array ChromeOp := Id.run do
  if s.panel.tab != .problems then return #[]
  let probs := s.problems
  if probs.isEmpty then return #[]
  let m := s.uiMetrics
  let th := s.theme
  let b := bodyRect p
  if b.h < VsM.rowH then return #[]
  let bg := s.theme.bgOr .panel th.editor.bg
  let mut out : Array ChromeOp :=
    #[.rect b.x b.y b.w (b.h / 2) bg, .rect b.x b.y b.w b.h bg (VsM.radius - 1)]
  let (start, n) := problemWindow s p
  let (sel, _) := s.panel.listPos.getD (0, 0)
  let focused := s.focus == Focus.panel
  let (rects, c) := listRows b n (PxPanelList.viewSub s)
  out := out.push (.clip c.x c.y c.w c.h)
  for i in [0:rects.size] do
    let some q := probs[start + i]? | break
    let r := rects[i]!
    let hov := PxIcons.hovered s r
    if start + i == sel then
      out := out.push
        (.rect r.x r.y r.w r.h
          (s.theme.bgOr (if focused then .listActiveSel else .listInactiveSel) th.tabActiveBg))
      if focused then
        out := out.push (.stroke r.x r.y r.w r.h (s.theme.fgOr .listFocusOutline th.accent.fg) 1)
    else if hov then
      out := out.push (.rect r.x r.y r.w r.h (s.theme.bgOr .listHover th.tabActiveBg))
    let cp := Codicon.cp q.severity.word
    if m.icons then out := out.push (.icon cp (r.x + 12) (r.y + 3) 16 (th.diag q.severity).fg)
    let ty := r.y + (r.h - min r.h (m.lineBox font)) / 2
    -- the message's drawn part only (`Problem.row`)
    let msg := (((Ideil.Core.Text.shownPart q.message).splitOn "\n").headD "").trimAscii.toString
    let place := s!"{q.label}  [Ln {q.pos.line + 1}, Col {q.pos.col + 1}]"
    let pw := m.widthPt font 400 place
    let x0 := r.x + 34
    let room := r.w - min r.w (34 + 12)
    let msgShown := m.ellipsize font 400 msg (if pw + 80 < room then room - pw - 8 else room)
    out := out.push (.text x0 ty msgShown font th.editor.fg)
    let mw := m.widthPt font 400 msgShown
    if mw + 8 + pw ≤ room then out := out.push (.text (x0 + mw + 8) ty place font th.dim.fg)
  out := out.push .unclip
  return out

/-- The window of rows of the scratchpad in points, when it is scrolled by part of a row
(`scratchSub`, hundredths of a point). The cells were drawn one row taller (`View.renderCells`). The
value has the top-left point of the output and the height of the rows (hundredths). It also has the
rows of the output (whole rows over the input line). The value is `none` at rest. -/
def scratchView? (s : State) (p : PxLayout) (l : Layout := layout s) :
    Option ((Nat × Nat) × Nat × Nat) := do
  let sub := scratchSub s l
  if sub == 0 then none
  let b := ScratchState.bodyRect l.panel (Panel.buttonRows .scratch)
  return (p.cellPt p.tiles b.x b.y, p.geom.cellH, b.h - 1)

/-- The scratchpad scrolled by part of a row (`scratchView?`). Empty at rest.

* Its rows are drawn one row taller into the cells: the rows of the window over the body, and the
  row of the input line.
* The rows move up, so that the window moves down by the part of a row scrolled (`scratchSub`). They
  are cut at the whole rows of the output.
* The input line comes from the row under the panel, at its place. -/
def scratchOps (s : State) (p : PxLayout) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some ((x, y), ch, n) := scratchView? s p l | return #[]
  let b := ScratchState.bodyRect l.panel (Panel.buttonRows .scratch)
  let up : Int := Int.ofNat (ch - min ch (scratchSub s l))
  let w := b.w * p.geom.cellW / 100
  #[.clip x y w (n * ch / 100),
    .tile b.x b.y b.w (n + 1) (x * 100) (Int.ofNat (y * 100) - up), .unclip,
    .tile b.x (l.panel.y + l.panel.h) b.w 1 (x * 100) (y * 100 + n * ch)]

/-- Which row after the row that the cell of a point stands for (0 or 1, `Mouse.nextRow`) the
scratchpad draws under the point. This applies when the scratchpad is scrolled by part of a row
(`scratchOps`). The rows are moved up, so the lower part of the band of each cell shows the next
row. The value is 0 at rest and outside its rows. -/
def scratchNextRow (s : State) (x y : Nat) (l : Layout := layout s) : Nat := Id.run do
  let some p := l.px | return 0
  let some ((x0, y0), ch, n) := scratchView? s p l | return 0
  let b := ScratchState.bodyRect l.panel (Panel.buttonRows .scratch)
  if x < x0 || x ≥ x0 + b.w * p.geom.cellW / 100 || y < y0 || (y - y0) * 100 ≥ n * ch then
    return 0
  let up := ch - min ch (scratchSub s l)
  let ch := max ch 1
  return ((y - y0) * 100 + up) / ch - (y - y0) * 100 / ch

/-- The painter of the panel, in points: the header with its pills, badges and action icons, the
background of the body, and the Problems list. Empty without a panel. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some p := l.px | return #[]
  if p.panel.isEmpty then return #[]
  let m := s.uiMetrics
  let th := s.theme
  let h := header p
  let fgA := s.theme.fgOr .panelHeader th.editor.fg
  let fgI := s.theme.fgOr .panelTitleInactive th.dim.fg
  let mut out := #[]
  for pl in pills s p l do
    let act := pl.tab == s.panel.tab
    let hov := PxIcons.hovered s pl.box
    if act then
      out := out.push
        (.rect pl.box.x pl.box.y pl.box.w pl.box.h (s.theme.bgOr .listInactiveSel th.tabActiveBg)
          VsM.radiusSmall)
    else if hov then
      out := out.push
        (.rect pl.box.x pl.box.y pl.box.w pl.box.h (s.theme.bgOr .listHover th.tabActiveBg)
          VsM.radiusSmall)
    let ty := pl.box.y + (24 - min 24 (m.lineBox font)) / 2
    -- the active pill's label `modernTab.activeForeground` (#EDEDED), a hovered one
    -- `list.hoverForeground`
    out := out.push
      (.text (pl.box.x + 8) ty pl.label font
        (if act then
          s.theme.fgOr .listInactiveSel fgA else if hov then s.theme.fgOr .listHover fgA else fgI))
    if !pl.badge.isEmpty then
      let bx := pl.box.x + 8 + m.widthPt font 400 pl.label + 6
      let bw := m.widthPt 11 600 pl.badge + 8
      let bbg := s.theme.bgOr .badge th.accent.fg
      let bfg := ThemePalette.controlText th .badge bbg
      out := out.push (.rect bx (pl.box.y + 4) bw 16 bbg 8)
      out := out.push
        (.text (bx + 4) (pl.box.y + 4 + (16 - min 16 (m.lineBox 11)) / 2) pl.badge 11 bfg 600)
  -- the overflow button (`...`) when some tabs do not fit
  if let some (b, _) := more? s p l then
    if PxIcons.hovered s b then
      out := out.push
        (.rect b.x b.y b.w b.h (s.theme.bgOr .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
    if m.icons then out := out.push (.icon (Codicon.cp "ellipsis") (b.x + 3) (b.y + 3) 16 fgI)
    else out := out.push (.text (b.x + 4) (b.y + 3) "…" font fgI)
  if m.icons then
    for (cp, b, a) in actions s p l do
      -- a Search toggle that is on has `inputOption.activeBackground`
      let on := s.panel.tab == .search &&
        (Panel.headerButtonAt s.panel.tab s.build.data.running l.panel.w a).any
          (Panel.searchToggleOn s.panel.search ·)
      if on then
        out := out.push
          (.rect b.x b.y b.w b.h (s.theme.bgOr .activityBarActiveBg th.selection.bg)
            VsM.radiusSmall)
      else if PxIcons.hovered s b then
        out := out.push
          (.rect b.x b.y b.w b.h (s.theme.bgOr .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
      out := out.push (.icon cp (b.x + 3) (b.y + 3) 16 (s.theme.fgOr .iconFg fgI))
  -- the scratchpad's rows scrolled by part of a row, under the blank body row 0
  out := out ++ scratchOps s p l
  -- the body buttons in the header; body row 0 (their cells) is blank
  let bb := bodyButtons s p l
  if !bb.isEmpty then
    let b := bodyRect p
    out := out.push
      (.rect b.x b.y b.w (min b.h (p.geom.cellH / 100 + 1)) (s.theme.bgOr .panel th.editor.bg))
  for (cp, label, b, _) in bb do
    if cp == 0 then
      let hov := PxIcons.hovered s b
      out := out ++
        #[.rect b.x b.y b.w b.h
          (if hov then
            s.theme.bgOr .toolbarHoverBg th.tabActiveBg else
              s.theme.bgOr .buttonSecondary th.tabActiveBg) 4,
        .stroke b.x b.y b.w b.h (s.theme.fgOr .buttonBorder th.borderLine) 1 4,
        .text (b.x + 10) (b.y + (b.h - min b.h (m.lineBox 12)) / 2) label 12
          (s.theme.fgOr .buttonSecondary th.editor.fg)]
    else if m.icons then
      if PxIcons.hovered s b then
        out := out.push
          (.rect b.x b.y b.w b.h (s.theme.bgOr .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
      out := out.push (.icon cp (b.x + 3) (b.y + 3) 16 (s.theme.fgOr .iconFg fgI))
  out := out ++ emptyOps s p ++ problemOps s p
  let _ := h
  return out

/-- A header cell that no tab or button covers (a drag there resizes the panel), or `none` if there
is none. -/
def freeCell (s : State) (l : Layout := layout s) : Option (Nat × Nat) :=
  let z := ((s.panel.tabLabels s.build s.problems.size).back?.map (·.2.2.2)).getD 1
  let firstBtn :=
    ((Panel.headerButtonCells s.panel.tab s.build.data.running l.panel.w).2[0]?.map (·.1)).getD
    (l.panel.w - min l.panel.w 4)
  if z + 1 < firstBtn then some (l.panel.x + z + 1, l.panel.y) else none

/-- The cell that a point on the header (or on the sash above the panel card) stands for. -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s) : Option (Nat × Nat) := do
  let p ← l.px
  if p.panel.isEmpty then none
  let h := header p
  let sash :
    PxRect :=
    ⟨p.panel.x, p.editor.y + p.editor.h, p.panel.w,
      p.panel.y - min p.panel.y (p.editor.y + p.editor.h)⟩
  if sash.contains x y || (p.panel.contains x y && y < p.panel.y + 1) then
    return (freeCell s l).getD (s.cols, s.rows)
  -- a Problems row in pixels → its cell row
  let b := bodyRect p
  if s.panel.tab == .problems && !s.problems.isEmpty && b.contains x y then
    let (start, n) := problemWindow s p
    let sub := PxPanelList.viewSub s
    -- the drawn row under the point (moved up by the part of a row the wheel scrolled out; the
    -- row after the window, shown in part, has its own cell)
    let i := RowScroll.rowAt b.y VsM.rowH sub y
    let (_, sc) := s.panel.listPos.getD (0, 0)
    if i < n + listAfter b n sub && start + i < s.problems.size then
      return (l.panel.x + 2, l.panel.y + 1 + (start + i - sc))
    return (s.cols, s.rows)
  if !h.contains x y then none
  if let some pl := (pills s p l).find? (·.box.contains x y) then
    return (l.panel.x + pl.a + 1, l.panel.y)
  if let some (_, _, c) := (actions s p l).find? (·.2.1.contains x y) then
    return (l.panel.x + c, l.panel.y)
  if let some (_, _, _, a) := (bodyButtons s p l).find? (·.2.2.1.contains x y) then
    return (l.panel.x + a + 1, l.panel.y + 1)
  return (freeCell s l).getD (s.cols, s.rows)

/-- The named targets: `panel.tab:<label>` (`panel.tab:Problems`), `panel.tab.more` (the overflow
button), `panel.action:<close|max|add|refresh|case|word|regex>` and `panel.sash`. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let some p := l.px | return #[]
  if p.panel.isEmpty then return #[]
  let mut out := #[]
  for pl in pills s p l do
    let n := (pl.label.splitOn ":").head!.map fun c => if c == ' ' then '_' else c
    out := out.push (s!"panel.tab:{n}", pl.box)
  if let some (b, _) := more? s p l then out := out.push ("panel.tab.more", b)
  for (cp, b, _) in actions s p l do
    let k := if cp == PxIcons.cpClose then
      "close" else if cp == cpMax || cp == cpRestore then "max" else if cp == cpAdd then "add"
      else if cp == Codicon.cp "case-sensitive" then
        "case" else if cp == Codicon.cp "whole-word" then "word"
      else if cp == Codicon.cp "regex" then "regex" else "refresh"  -- the Search tab's toggles
    out := out.push (s!"panel.action:{k}", b)
  for (_, label, b, _) in bodyButtons s p l do out := out.push (s!"panel.button:{label}", b)
  out := out.push
    ("panel.sash",
      ⟨p.panel.x, p.editor.y + p.editor.h, p.panel.w,
        p.panel.y - min p.panel.y (p.editor.y + p.editor.h)⟩)
  return out

end Ideil.UI.PxPanel
