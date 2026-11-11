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
      let cp := match c with
        | .newTerminal => cpAdd
        | .searchToggleCase => Codicon.cp "case-sensitive"  -- A3: the Search tab's toggles
        | .searchToggleWord => Codicon.cp "whole-word"
        | .searchToggleRegex => Codicon.cp "regex"
        | _ => cpRefresh
      out := out.push (cp, (⟨x, y, 22, 22⟩ : PxRect), a)
      x := x - 26
  return out

/-- Round 5 V6: the tab's body buttons (`Panel.buttons`: the Build tab's `[Cancel]`, the Sorries tab's
`[Refresh]`, the Scratchpad's `[Run] [Clear] [History]`) in the header, left of the actions: Cancel as
a secondary button, the others as icon actions (VS Code keeps a view's actions in its title bar:
`refresh`, `play`, `clear-all`, `history`). Each stands for its button's cell on body row 0:
(icon or 0 for a text button, label, box, cell column relative to the panel's x). -/
def bodyButtons (s : State) (p : PxLayout) : Array (Nat × String × PxRect × Nat) := Id.run do
  let h := header p
  let acts := actions s p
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
        | .scratchRun => "play" | .scratchClear => "clear-all" | .scratchHistory => "history" | _ => "refresh")
      x := x - min x 26
      out := out.push (cp, label, (⟨x, h.y + (h.h - min h.h 22) / 2, 22, 22⟩ : PxRect), a)
  return out

/-- Round 5 V4: an empty list tab's message (the cell body's first row) in the UI font, 22 high and
20 in (`.markers-panel .message-box-container`), as VS Code shows "No problems have been detected…",
over the monospace cell text. -/
def emptyOps (s : State) (p : PxLayout) : Array ChromeOp := Id.run do
  let pn := s.panel
  let empty := match pn.tab with
    | .problems => s.problems.isEmpty | .references => pn.refs.isEmpty
    | .audit => pn.auditRows.isEmpty | .sorries => pn.sorryRows.isEmpty | _ => false
  if !empty || pn.tab == .sorries then return #[]  -- Sorries has a button row above its list
  let msg := match pn.tab with
    | .problems => "No problems in the open files or the last build"
    | .audit => "No audit yet (Comparator: Audit Challenge vs Solution)"
    | _ => "No references (Shift-F12 on an identifier lists them here)"
  let h := header p
  let y := h.y + h.h
  let bot := p.panel.y + p.panel.h
  if y + 24 > bot then return #[]
  let m := s.uiMetrics
  let bg := bgOf s .panel s.theme.editor.bg
  #[.rect h.x y h.w 24 bg, .text (h.x + 20) (y + (22 - min 22 (m.lineBox font)) / 2) (m.ellipsize font 400 msg (h.w - min h.w 28)) font
    (fgOf s .panel s.theme.editor.fg)]

/-- Round 5 V4: the body under the header (points). -/
def bodyRect (p : PxLayout) : PxRect :=
  let h := header p
  let y := h.y + h.h
  let bot := p.panel.y + p.panel.h - min (p.panel.y + p.panel.h) 1
  ⟨h.x, y, h.w, bot - min bot y⟩

/-- Round 5 V4: the Problems list's rows in pixels: (first problem shown, rows that fit). The cell
list keeps the selection inside its 18 point rows; the 22 point rows show a window that holds it. -/
def problemWindow (s : State) (p : PxLayout) : Nat × Nat :=
  let n := (bodyRect p).h / VsM.rowH
  let (sel, sc) := s.panel.listPos.getD (0, 0)
  let start := max sc (sel + 1 - min (sel + 1) n)
  (start, n)

/-- Round 5 V4: the Problems tab's rows as VS Code's markers list: 22 high, the severity codicon
(16, `editorError/Warning/Info.foreground`), the message (13), then dim the file and `[Ln, Col]`;
the selection `list.activeSelectionBackground` while the panel has the focus (else the inactive
one), a hovered row `list.hoverBackground`. Over the monospace cell rows. -/
def problemOps (s : State) (p : PxLayout) : Array ChromeOp := Id.run do
  if s.panel.tab != .problems then return #[]
  let probs := s.problems
  if probs.isEmpty then return #[]
  let m := s.uiMetrics
  let th := s.theme
  let b := bodyRect p
  if b.h < VsM.rowH then return #[]
  let bg := bgOf s .panel th.editor.bg
  let mut out : Array ChromeOp := #[.rect b.x b.y b.w (b.h / 2) bg, .rect b.x b.y b.w b.h bg (VsM.radius - 1)]
  let (start, n) := problemWindow s p
  let (sel, _) := s.panel.listPos.getD (0, 0)
  let focused := s.focus == Focus.panel
  out := out.push (.clip b.x b.y b.w b.h)
  for i in [0:n] do
    let some q := probs[start + i]? | break
    let r : PxRect := ⟨b.x, b.y + i * VsM.rowH, b.w, VsM.rowH⟩
    let hov := hovered s r
    if start + i == sel then
      out := out.push (.rect r.x r.y r.w r.h (bgOf s (if focused then .listActiveSel else .listInactiveSel) th.tabActiveBg))
      if focused then out := out.push (.stroke r.x r.y r.w r.h (fgOf s .listFocusOutline th.accent.fg) 1)
    else if hov then out := out.push (.rect r.x r.y r.w r.h (bgOf s .listHover th.tabActiveBg))
    let cp := Codicon.cp (match q.severity with | .error => "error" | .warning => "warning" | .info => "info")
    if m.icons then out := out.push (.icon cp (r.x + 12) (r.y + 3) 16 (th.diag q.severity).fg)
    let ty := r.y + (r.h - min r.h (m.lineBox font)) / 2
    let msg := ((q.message.splitOn "\n").headD "").trimAscii.toString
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
    -- round 5 V4: the active pill's label `modernTab.activeForeground` (#EDEDED), a hovered one `list.hoverForeground`
    out := out.push (.text (pl.box.x + 8) ty pl.label font (if act then fgOf s .listInactiveSel fgA else if hov then fgOf s .listHover fgA else fgI))
    if !pl.badge.isEmpty then
      let bx := pl.box.x + 8 + m.widthPt font 400 pl.label + 6
      let bw := m.widthPt 11 600 pl.badge + 8
      out := out.push (.rect bx (pl.box.y + 4) bw 16 (bgOf s .badge th.accent.fg) 8)
      out := out.push (.text (bx + 4) (pl.box.y + 4 + (16 - min 16 (m.lineBox 11)) / 2) pl.badge 11 (fgOf s .badge (.rgb 255 255 255)) 600)
  if m.icons then
    for (cp, b, a) in actions s p do
      -- A3: a Search toggle that is on has `inputOption.activeBackground`
      let on := s.panel.tab == .search &&
        (Panel.headerButtonAt s.panel.tab s.build.data.running (layout s).panel.w a).any
          (Panel.searchToggleOn s.panel.search ·)
      if on then out := out.push (.rect b.x b.y b.w b.h (bgOf s .activityBarActiveBg th.selection.bg) VsM.radiusSmall)
      else if hovered s b then out := out.push (.rect b.x b.y b.w b.h (bgOf s .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
      out := out.push (.icon cp (b.x + 3) (b.y + 3) 16 (fgOf s .iconFg fgI))
  -- round 5 V6: the body buttons in the header; body row 0 (their cells) is blank
  let bb := bodyButtons s p
  if !bb.isEmpty then
    let b := bodyRect p
    out := out.push (.rect b.x b.y b.w (min b.h (p.geom.cellH / 100 + 1)) (bgOf s .panel th.editor.bg))
  for (cp, label, b, _) in bb do
    if cp == 0 then
      let hov := hovered s b
      out := out ++ #[.rect b.x b.y b.w b.h (if hov then bgOf s .toolbarHoverBg th.tabActiveBg else bgOf s .buttonSecondary th.tabActiveBg) 4,
        .stroke b.x b.y b.w b.h (fgOf s .buttonBorder th.borderLine) 1 4,
        .text (b.x + 10) (b.y + (b.h - min b.h (m.lineBox 12)) / 2) label 12 (fgOf s .buttonSecondary th.editor.fg)]
    else if m.icons then
      if hovered s b then out := out.push (.rect b.x b.y b.w b.h (bgOf s .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
      out := out.push (.icon cp (b.x + 3) (b.y + 3) 16 (fgOf s .iconFg fgI))
  out := out ++ emptyOps s p ++ problemOps s p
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
  -- round 5 V4: a Problems row in pixels → its cell row
  let b := bodyRect p
  if s.panel.tab == .problems && !s.problems.isEmpty && b.contains x y then
    let (start, n) := problemWindow s p
    let i := (y - b.y) / VsM.rowH
    let (_, sc) := s.panel.listPos.getD (0, 0)
    if i < n && start + i < s.problems.size then return (l.panel.x + 2, l.panel.y + 1 + (start + i - sc))
    return (s.cols, s.rows)
  if !h.contains x y then none
  if let some pl := (pills s p).find? (·.box.contains x y) then return (l.panel.x + pl.a + 1, l.panel.y)
  if let some (_, _, c) := (actions s p).find? (·.2.1.contains x y) then return (l.panel.x + c, l.panel.y)
  if let some (_, _, _, a) := (bodyButtons s p).find? (·.2.2.1.contains x y) then return (l.panel.x + a + 1, l.panel.y + 1)
  return (freeCell s).getD (s.cols, s.rows)

/-- The named targets: `panel.tab:<label>` (`panel.tab:Problems`), `panel.action:<close|max|add|refresh|case|word|regex>`,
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
    let k := if cp == cpClose then "close" else if cp == cpMax || cp == cpRestore then "max" else if cp == cpAdd then "add"
      else if cp == Codicon.cp "case-sensitive" then "case" else if cp == Codicon.cp "whole-word" then "word"
      else if cp == Codicon.cp "regex" then "regex" else "refresh"  -- A3: the Search tab's toggles
    out := out.push (s!"panel.action:{k}", b)
  for (_, label, b, _) in bodyButtons s p do out := out.push (s!"panel.button:{label}", b)  -- round 5 V6
  out := out.push ("panel.sash", ⟨p.panel.x, p.editor.y + p.editor.h, p.panel.w, p.panel.y - min p.panel.y (p.editor.y + p.editor.h)⟩)
  return out

end Ideil.UI.PxPanel
