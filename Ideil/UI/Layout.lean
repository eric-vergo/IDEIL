import Ideil.UI.BuildPanel
import Ideil.Term.Width

/-!
# Layout

Where every pane goes, as rectangles in screen cells. `Layout.compute` is pure geometry over
the preferences, the window size, the number of open documents and the build panel;
`Ideil.UI.layout (s : State)` (in `State.lean`, which imports this file) feeds it the state.

```
| sidebar | tab bar (only with 2+ documents)            | infoview |
|         | gutter(6) | text ...                        |          |
|         |-- build panel (header + output) ---------------------- |
| message line                                                     |
| status bar                                                       |
```

At 80x24 with one document and the sidebar and infoview off this is today's geometry:
`text = ⟨6, 0, 74, 22⟩`, message row 22, status row 23 (`docs/decisions/WP2-B-layout.md`).
When space runs out the panes collapse in the order panel (fewer than 12 rows), sidebar
(fewer than 100 columns), infoview (fewer than `infoWidth + 17` columns).
-/

namespace Ideil.UI

-- F1b (QA4-02, QA5-03, QA5-12): one truncation rule for labels, rows and names
/-- `t` cut to at most `w` cells; a cut text ends in `…` (which takes the last cell). -/
def ellipsize (t : String) (w : Nat) : String := Id.run do
  if Ideil.Term.listWidth t.toList ≤ w then return t
  if w == 0 then return ""
  let mut out : List Char := []
  let mut used := 0
  for c in t.toList do
    let cw := Ideil.Term.charWidth c
    if used + cw > w - 1 then break
    out := c :: out
    used := used + cw
  return String.ofList out.reverse ++ "…"

structure Rect where
  x : Nat := 0
  y : Nat := 0
  w : Nat := 0
  h : Nat := 0
deriving Repr, BEq, Inhabited

def Rect.isEmpty (r : Rect) : Bool := r.w == 0 || r.h == 0
def Rect.contains (r : Rect) (col row : Nat) : Bool :=
  r.x ≤ col && col < r.x + r.w && r.y ≤ row && row < r.y + r.h

inductive Focus | editor | sidebar | infoview | panel deriving Repr, BEq, Inhabited

structure LayoutPrefs where
  sidebar : Bool := false
  /-- Includes the sidebar's right border column. -/
  sidebarWidth : Nat := 28
  /-- The goals pane / infoview (was `State.showGoals`). -/
  infoview : Bool := false
  /-- Includes the left border column. -/
  infoWidth : Nat := 40
  /-- `none`: the build panel's own rule (a third of the rows, at most 10). -/
  panelRows : Option Nat := none
deriving Repr, BEq, Inhabited

structure Layout where
  tooSmall : Bool := false
  /-- `w = 0` when hidden; includes its right border column. -/
  sidebar : Rect := {}
  /-- `h = 0` when hidden (one document). -/
  tabBar : Rect := {}
  /-- Line numbers + marker column. -/
  gutter : Rect := {}
  text : Rect := {}
  /-- `w = 0` when hidden; `x` is the border column. -/
  infoview : Rect := {}
  /-- `h = 0` when hidden; the first row is the header. -/
  panel : Rect := {}
  /-- P4: the find bar, right above the message line (`h = 0` when closed). -/
  find : Rect := {}
  /-- One row; long messages still wrap upward over `text` (WP-08). -/
  message : Rect := {}
  status : Rect := {}
deriving Repr, BEq, Inhabited

inductive Region
  | sidebar | sidebarBorder | tabBar | gutter | text | infoBorder | infoview
  | panelHeader | panel | message | status
  /-- P4: the find bar. -/
  | findBar
deriving Repr, BEq, Inhabited

namespace Layout

/-- Line-number gutter (number + space) for files under 1000 lines. -/
def gutterWidth : Nat := 5
/-- Gutter plus the 1-column diagnostic marker. -/
def gutterCols : Nat := gutterWidth + 1

-- F1b (QA5-14): the gutter grows with the line count so 4-digit numbers keep a blank column
-- on their left; under 1000 lines it is today's 5 (+1 marker), so the pty geometry is unchanged
/-- Number cells + 1 space: the digits of `lineCount` plus one leading blank, at least 5. -/
def gutterWidthFor (lineCount : Nat) : Nat := max gutterWidth ((toString lineCount).length + 2)
def gutterColsFor (lineCount : Nat) : Nat := gutterWidthFor lineCount + 1
/-- The sidebar is hidden in narrower windows. -/
def sidebarMinCols : Nat := 100
/-- Text columns the editor keeps next to the infoview (today's 57-column rule for width 40). -/
def infoReserve : Nat := gutterCols + 11
def minSidebarWidth : Nat := 16
/-- P6: the sidebar width actually used: `prefs.sidebarWidth` clamped to `[16, cols / 2]`. -/
def sidebarWidthFor (p : LayoutPrefs) (cols : Nat) : Nat :=
  max minSidebarWidth (min p.sidebarWidth (cols / 2))
def minInfoWidth : Nat := 20

/-- Whether the infoview fits next to the editor in `cols` columns. -/
def infoFits (p : LayoutPrefs) (cols : Nat) : Bool := cols ≥ p.infoWidth + infoReserve

/-- F1b (QA5-09): the infoview opens by itself only when the editor next to it keeps at least
this many columns (gutter included); F9 still shows it whenever `infoFits`. -/
def autoInfoMinEditor : Nat := 60

def infoAutoFits (p : LayoutPrefs) (cols : Nat) : Bool :=
  infoFits p cols && cols ≥ p.infoWidth + autoInfoMinEditor +
    (if p.sidebar && sidebarMinCols ≤ cols then sidebarWidthFor p cols else 0)

/-- Whether the sidebar fits, given the infoview's width. -/
def sidebarFits (p : LayoutPrefs) (cols infoW : Nat) : Bool :=
  cols ≥ sidebarMinCols && cols ≥ sidebarWidthFor p cols + infoW + gutterCols + 20

/-- Panel height: hidden below 12 rows; otherwise `panelRows` (at least 2, leaving the editor 3
rows) or a third of the rows, at most 10. -/
def panelHeight (p : LayoutPrefs) (b : BuildPanel) (rows : Nat) : Nat :=
  if !b.visible || rows < 12 then 0 else
  match p.panelRows with
  | none => b.height rows
  | some n => max 2 (min n (rows - 5))

/-- `findRows` (P4): rows of the find bar (0 closed, 1, or 2 with the replace row); it takes
the rows right above the message line, and is dropped when the editor would keep fewer than
2 rows. -/
def compute (p : LayoutPrefs) (cols rows docCount : Nat) (b : BuildPanel) (findRows : Nat := 0)
    (lineCount : Nat := 0) : Layout :=
  let gutterCols := gutterColsFor lineCount  -- F1b (QA5-14)
  if rows < 3 || cols < gutterCols + 2 then { tooSmall := true } else
  let infoW := if p.infoview && infoFits p cols then p.infoWidth else 0
  let sideW := if p.sidebar && sidebarFits p cols infoW then sidebarWidthFor p cols else 0
  let tabH := if docCount > 1 then 1 else 0
  let panelH0 := panelHeight p b rows
  let findH := if rows ≥ 2 + panelH0 + findRows + tabH + 2 then findRows else 0
  let panelH := if panelH0 > 0 && rows - 2 - findH - panelH0 < tabH + 3 then 0 else panelH0
  let paneH := rows - 2 - findH - panelH
  let ex := sideW
  let ew := cols - sideW - infoW
  let edRows := paneH - tabH
  { sidebar := if sideW == 0 then {} else ⟨0, 0, sideW, paneH⟩
    tabBar := ⟨ex, 0, ew, tabH⟩
    gutter := ⟨ex, tabH, gutterCols, edRows⟩
    text := ⟨ex + gutterCols, tabH, ew - gutterCols, edRows⟩
    infoview := if infoW == 0 then {} else ⟨cols - infoW, 0, infoW, paneH⟩
    panel := if panelH == 0 then {} else ⟨ex, rows - 2 - findH - panelH, cols - ex, panelH⟩
    find := if findH == 0 then {} else ⟨0, rows - 2 - findH, cols, findH⟩
    message := ⟨0, rows - 2, cols, 1⟩
    status := ⟨0, rows - 1, cols, 1⟩ }

/-- The region under a screen cell. Borders are the sidebar's last column, the infoview's first
column and the panel's first row. -/
def hit (l : Layout) (col row : Nat) : Option Region :=
  if l.tooSmall then none
  else if l.status.contains col row then some .status
  else if l.message.contains col row then some .message
  else if l.find.contains col row then some .findBar
  else if l.panel.contains col row then
    some (if row == l.panel.y then .panelHeader else .panel)
  else if l.sidebar.contains col row then
    some (if col + 1 == l.sidebar.x + l.sidebar.w then .sidebarBorder else .sidebar)
  else if l.infoview.contains col row then
    some (if col == l.infoview.x then .infoBorder else .infoview)
  else if l.tabBar.contains col row then some .tabBar
  else if l.gutter.contains col row then some .gutter
  else if l.text.contains col row then some .text
  else none

end Layout

end Ideil.UI
