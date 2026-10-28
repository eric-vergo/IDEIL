import Ideil.UI.BuildPanel
import Ideil.UI.Layout
import Ideil.UI.Search
import Ideil.UI.Diff
import Ideil.UI.Commands

/-!
# Bottom panel with tabs (WP2-P4)

The pane under the editor gets three tabs: Build (today's `BuildPanel`, which stays and still
owns the output, the visibility and the height rule), Problems (every open document's
diagnostics plus the build entries for files that are not open) and References (filled by P7
through `PanelState.setReferences`; an empty list with a placeholder until then).

```
| [Build: exit 1 in 0.9 s, 1 error] Problems (2) References  (F8 next, Esc hides) |
| error: Lakeproj/Bad.lean:6:8: Unknown identifier ...                           |
```

The header names the tabs, the active one in brackets (`[Build] Problems (3) References`;
the Build tab shows its run summary inside the brackets). Each list tab keeps its own selection
and scroll. The problem rows are computed from the state (`State.problems`, in `State.lean`)
and handed to `Panel.draw`; the reducer side is in `Ideil/UI/RunPanel.lean`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

inductive PanelTab | build | problems | references
  /-- WP3-T3: the integrated terminal (`Ideil/UI/Terminal.lean` draws its body). -/
  | terminal
  /-- WP3-U5: project-wide search results (`Ideil/UI/Search.lean`). -/
  | search
  /-- WP3-U7: the Comparator audit's verdict and per-declaration rows. -/
  | audit
deriving Repr, BEq, Inhabited

/-- A row of the Problems tab. -/
structure Problem where
  severity : Severity
  /-- The file (an open tab's `doc.path`, or a build entry's resolved path; `""` unknown). -/
  path : System.FilePath
  /-- Display name (`Lakeproj/Bad.lean`). -/
  label : String
  pos : Pos
  message : String
deriving Repr, BEq, Inhabited

/-- A row of the References tab (P7 fills them). -/
structure RefEntry where
  path : System.FilePath
  pos : Pos
  text : String
deriving Repr, BEq, Inhabited

structure PanelState where
  tab : PanelTab := .build
  probSel : Nat := 0
  probScroll : Nat := 0
  refSel : Nat := 0
  refScroll : Nat := 0
  refs : Array RefEntry := #[]
  /-- WP3-U5: the Search tab's results and the find / replace in files state. -/
  search : SearchState := {}
  searchSel : Nat := 0
  searchScroll : Nat := 0
  /-- WP3-U7: the Comparator audit rows (verdict first). -/
  auditRows : Array AuditRow := #[]
  auditSel : Nat := 0
  auditScroll : Nat := 0
deriving Repr, Inhabited

def severityWord : Severity → String
  | .error => "error" | .warning => "warning" | .info => "info"

/-- F1b (QA5-03): `file:line:col severity: message`, the file relative to the workspace (the
`label`), line and column 1-based like the status bar, then the message's first line (the
panel cuts it with `…`). The place comes first so it always fits. -/
def Problem.row (p : Problem) : String :=
  let msg := ((p.message.splitOn "\n").headD "").trimAscii.toString
  s!"{p.label}:{p.pos.line + 1}:{p.pos.col + 1} {severityWord p.severity}: {msg}"

/-- F1b (QA5-11): 1-based columns, as the status bar and the Problems tab. -/
def RefEntry.row (r : RefEntry) : String :=
  let name := (r.path.fileName).getD r.path.toString
  s!"{name}:{r.pos.line + 1}:{r.pos.col + 1} {r.text}"

namespace PanelState

/-- Show a references list (P7: Shift-F12) in the References tab. -/
def setReferences (p : PanelState) (refs : Array (System.FilePath × Pos × String)) : PanelState :=
  { p with tab := .references, refSel := 0, refScroll := 0,
           refs := refs.map fun (path, pos, text) => { path, pos, text } }

/-- WP3-U7: show a list in a list tab (the Audit tab; a generalisation of `setReferences`). -/
def setList (p : PanelState) (t : PanelTab) (rows : Array AuditRow) : PanelState :=
  match t with
  | .audit => { p with tab := .audit, auditRows := rows, auditSel := 0, auditScroll := 0 }
  | .references => p.setReferences (rows.map fun r => (r.path, r.pos.getD ⟨0, 0⟩, r.text))
  | _ => p

/-- WP3-U7: an audit was made (or the tab is shown): the header lists the Audit tab. -/
def auditUsed (p : PanelState) : Bool := p.tab == .audit || !p.auditRows.isEmpty

/-- WP3-U5: a search was made (or the tab is shown): the header lists the Search tab. -/
def searchUsed (p : PanelState) : Bool :=
  p.tab == .search || !p.search.query.isEmpty

/-- The header's tab labels with their column ranges (relative to the panel's x). -/
def tabLabels (p : PanelState) (b : BuildPanel) (problems : Nat) :
    Array (PanelTab × String × Nat × Nat) := Id.run do
  let names : Array (PanelTab × String) := #[
    (.build, if p.tab == .build && !b.data.summary.isEmpty then s!"Build: {b.data.summary}" else "Build"),
    (.problems, s!"Problems ({problems})"),
    (.references, "References"),
    (.terminal, "Terminal")] ++  -- WP3-T3
    -- WP3-U5: the Search tab shows once a search was made
    (if p.searchUsed then #[(.search, Search.label p.search)] else #[]) ++
    (if p.auditUsed then #[(.audit, "Audit")] else #[])  -- WP3-U7
  let mut x := 1
  let mut out := #[]
  for (t, n) in names do
    let label := if t == p.tab then s!"[{n}]" else s!" {n} "
    out := out.push (t, label, x, x + label.length)
    x := x + label.length
  return out

/-- The tab under header column `col` (relative to the panel's x). -/
def tabAt (p : PanelState) (b : BuildPanel) (problems col : Nat) : Option PanelTab :=
  ((p.tabLabels b problems).find? fun (_, _, a, z) => a ≤ col && col < z).map (·.1)

/-- Selection and scroll of the list tab, or `none` for Build. -/
def listPos (p : PanelState) : Option (Nat × Nat) :=
  match p.tab with
  | .problems => some (p.probSel, p.probScroll)
  | .references => some (p.refSel, p.refScroll)
  | .search => some (p.searchSel, p.searchScroll)  -- WP3-U5
  | .audit => some (p.auditSel, p.auditScroll)  -- WP3-U7
  | .build | .terminal => none

/-- Move the list tab's selection to `sel` (clamped to `n` rows), keeping it inside a body
of `body` rows. -/
def select (p : PanelState) (sel n body : Nat) : PanelState :=
  let sel := min sel (n - 1)
  let (_, sc) := p.listPos.getD (0, 0)
  let body := max body 1
  let sc := if sel < sc then sel else if sel ≥ sc + body then sel + 1 - body else sc
  match p.tab with
  | .problems => { p with probSel := sel, probScroll := sc }
  | .references => { p with refSel := sel, refScroll := sc }
  | .search => { p with searchSel := sel, searchScroll := sc }  -- WP3-U5
  | .audit => { p with auditSel := sel, auditScroll := sc }  -- WP3-U7
  | .build | .terminal => p

end PanelState

namespace Panel

/-! ## Panel button row (round 4 B-common) -/

/-- A button of the panel's button row (body row 0): `[label]` runs `cmd`. -/
structure PanelButton where
  label : String
  cmd : Command
deriving Repr, BEq, Inhabited

/-- The buttons of tab `t` (`buildRunning`: the Build tab's run is in progress). B1: Build →
`[Cancel]` while running; B5/B6 add `[Refresh]`, `[Run] [Clear] [History]`. -/
def buttons (t : PanelTab) (buildRunning : Bool := false) : Array PanelButton :=
  match t with
  | .build => if buildRunning then #[{ label := "Cancel", cmd := .buildCancel }] else #[]
  | .problems | .references | .terminal | .search | .audit => #[]

/-- The row's labels with their column ranges (relative to the panel's x): from column 1, two
spaces between, each `[label]`. -/
def buttonCols (bs : Array PanelButton) : Array (PanelButton × Nat × Nat) := Id.run do
  let mut x := 1
  let mut out := #[]
  for b in bs do
    let w := b.label.length + 2
    out := out.push (b, x, x + w)
    x := x + w + 2
  return out

/-- The command of the button under column `col` (relative to the panel's x). -/
def buttonAt (t : PanelTab) (col : Nat) (buildRunning : Bool := false) : Option Command :=
  ((buttonCols (buttons t buildRunning)).find? fun (_, a, z) => a ≤ col && col < z).map (·.1.cmd)

/-- Body rows the button row takes (0 or 1). -/
def buttonRows (t : PanelTab) (buildRunning : Bool := false) : Nat :=
  min 1 (buttons t buildRunning).size

/-- Draw the button row of `t` on row `y` (accent colour). -/
def drawButtons (scr : Screen) (bs : Array PanelButton) (rc : Rect) (y : Nat) (th : Theme) :
    Screen := Id.run do
  let mut scr := scr.fill y rc.x rc.w Cell.blank
  for (b, a, _) in buttonCols bs do
    if a < rc.w then
      scr := scr.putStr y (rc.x + a) s!"[{b.label}]" th.accent (rc.w - a)
  return scr

/-- WP3-U5: the Search tab's body: `Searching…`, a placeholder, or the hit rows with the match
in the find bar's match colour. -/
def drawSearch (scr : Screen) (p : PanelState) (rc : Rect) (th : Theme) : Screen := Id.run do
  let mut scr := scr
  let body := rc.h - 1
  if body == 0 then return scr
  let st := p.search
  if st.running.isSome then
    return scr.putStr (rc.y + 1) rc.x s!" Searching… ({st.query})" th.dim rc.w
  if st.hits.isEmpty then
    let msg := if st.query.isEmpty then " No search yet (Find in Files: Alt-Shift-F or Ctrl-K Ctrl-F)"
      else s!" No results for {st.query}"
    return scr.putStr (rc.y + 1) rc.x msg th.dim rc.w
  let n := st.hits.size
  -- F-3 (QA6-310): a capped search ends with a row that says so
  let rows := n + (if st.truncated then 1 else 0)
  let sel := p.searchSel
  let sc := min p.searchScroll (rows - min body rows)
  for i in [0:body] do
    let k := sc + i
    if k == n && st.truncated then
      let y := rc.y + 1 + i
      let st0 : Style := if k == sel then th.panelSel else th.dim
      if k == sel then scr := scr.fill y rc.x rc.w { ch := ' ', style := st0 }
      scr := scr.putStr y (rc.x + 1) (ellipsize s!"… {n}+ matches, search truncated (refine the query)" (rc.w - 1)) st0 (rc.w - 1)
    if h : k < n then
      let (text, a, z) := Search.row st.root st.hits[k]
      let y := rc.y + 1 + i
      let st0 : Style := if k == sel then th.panelSel else {}
      if k == sel then scr := scr.fill y rc.x rc.w { ch := ' ', style := st0 }
      let w := rc.w - 1
      scr := scr.putStr y (rc.x + 1) (ellipsize text w) st0 w
      -- the match: the find bar's colour (cells before the cut only)
      if k != sel then
        for c in [a:z] do
          if c + 1 < w then
            let cell := scr.get y (rc.x + 1 + c)
            scr := scr.set y (rc.x + 1 + c) { cell with style := { cell.style with bg := th.findMatchBg } }
      else
        for c in [a:z] do
          if c + 1 < w then
            let cell := scr.get y (rc.x + 1 + c)
            scr := scr.set y (rc.x + 1 + c) { cell with style := { cell.style with bold := true, underline := true } }
  return scr

/-- Draw the panel into `rc` (header row, then the active tab's body). -/
def draw (scr : Screen) (p : PanelState) (b : BuildPanel) (problems : Array Problem) (rc : Rect)
    (th : Theme) : Screen := Id.run do
  if rc.isEmpty then return scr
  -- the Build tab's body is today's build panel (its header is replaced below); B-common: a
  -- button row takes body row 0
  let btns := buttons p.tab b.data.running
  let off := min 1 btns.size
  let mut scr := if p.tab == .build then
      (if off == 1 && rc.h ≥ 2 then drawButtons (b.draw scr rc.x (rc.y + 1) rc.w (rc.h - 1) th) btns rc (rc.y + 1) th
       else b.draw scr rc.x rc.y rc.w rc.h th)
    else scr
  let hdr := th.panelHeader
  scr := scr.fill rc.y rc.x rc.w { ch := ' ', style := hdr }
  let mut x := rc.x
  for (_, label, a, _) in p.tabLabels b problems.size do
    x := rc.x + a
    scr := scr.putStr rc.y x label hdr (rc.x + rc.w - min (rc.x + rc.w) x)
  let tabsEnd := ((p.tabLabels b problems.size).back?.map (·.2.2.2)).getD 0
  let nErr := (b.data.entries.filter (·.isError)).size
  let keys := match p.tab with
    | .build => if b.data.running then "(Esc hides)"
      else if nErr > 0 then "(F8 next, Esc hides)" else "(F7 rebuild, Esc hides)"
    | .problems => "(Enter jumps, Esc hides)"
    | .references => "(Enter jumps, Esc hides)"
    | .terminal => "(F6 leaves, Alt-` hides)"  -- WP3-T3
    | .search => "(Enter jumps, Esc hides)"  -- WP3-U5
    | .audit => "(Enter jumps into the Solution, Esc hides)"  -- WP3-U7
  let kx := rc.x + tabsEnd + 2
  if kx < rc.x + rc.w then
    scr := scr.putStr rc.y kx keys hdr (rc.x + rc.w - kx)
  if p.tab == .build then return scr
  if p.tab == .terminal then return scr  -- WP3-T3: `Terminal.draw` fills the body
  for i in [0:rc.h - 1] do
    scr := scr.fill (rc.y + 1 + i) rc.x rc.w Cell.blank
  if off == 1 && rc.h ≥ 2 then scr := drawButtons scr btns rc (rc.y + 1) th  -- B-common
  -- list rows start below the button row
  let rc := if off == 1 && rc.h ≥ 2 then { rc with y := rc.y + 1, h := rc.h - 1 } else rc
  let body := rc.h - 1
  if p.tab == .search then return Panel.drawSearch scr p rc th  -- WP3-U5
  let (rows, styles) : Array String × Array Style := match p.tab with
    | .problems => (problems.map (·.row), problems.map fun q => { fg := (th.diag q.severity).fg })
    -- WP3-U7: ✓ rows in the "added" colour, ✗ rows in the error colour, the verdict bold
    | .audit => (p.auditRows.map (·.text), p.auditRows.zipIdx.map fun (r, i) =>
        ({ fg := if r.ok then th.gitAdded.fg else (th.diag .error).fg, bold := i == 0 } : Style))
    | _ => (p.refs.map (·.row), p.refs.map fun _ => {})
  if rows.isEmpty then
    let msg := if p.tab == .problems then " No problems in the open files or the last build"
      else if p.tab == .audit then " No audit yet (Comparator: Audit Challenge vs Solution)"
      else " No references (Shift-F12 on an identifier lists them here)"
    if body > 0 then scr := scr.putStr (rc.y + 1) rc.x msg th.dim rc.w
    return scr
  let (sel, sc) := p.listPos.getD (0, 0)
  let sc := min sc (rows.size - min body rows.size)
  for i in [0:body] do
    let k := sc + i
    if h : k < rows.size then
      let st : Style := if k == sel then th.panelSel else styles.getD k {}
      if k == sel then scr := scr.fill (rc.y + 1 + i) rc.x rc.w { ch := ' ', style := st }
      -- F1b (QA5-03): a row too long for the panel ends in `…`
      scr := scr.putStr (rc.y + 1 + i) (rc.x + 1) (ellipsize rows[k] (rc.w - 1)) st (rc.w - 1)

  return scr

end Panel

end Ideil.UI
