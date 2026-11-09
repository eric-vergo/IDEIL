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
  /-- Round 4 B6: the scratchpad (`Ideil/UI/Scratch.lean` draws its body). -/
  | scratch
  /-- Round 4 B5: the blueprint work queue (`Ideil/UI/WorkQueue.lean`) and the project-wide
  sorry tracker (`Ideil/UI/Sorries.lean`); both `AuditRow` lists with a `[Refresh]` button. -/
  | workQueue | sorries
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
  /-- Round 4 B6: the scratchpad was opened (the header lists its tab from then on). -/
  scratchUsed : Bool := false
  -- B5 begin
  /-- Round 4 B5: the Work Queue rows, the node label of each row (the jump of a row without a
  located declaration opens that card in the reader), selection and scroll; `wqUsed`: the tab
  was opened (listed in the header from then on). -/
  wqRows : Array AuditRow := #[]
  wqLabels : Array String := #[]
  wqSel : Nat := 0
  wqScroll : Nat := 0
  wqUsed : Bool := false
  /-- Round 4 B5: the Sorries rows, selection and scroll; `sorriesUsed` as `wqUsed`. -/
  sorryRows : Array AuditRow := #[]
  sorrySel : Nat := 0
  sorryScroll : Nat := 0
  sorriesUsed : Bool := false
  -- B5 end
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
  -- round 4 B5: the Work Queue (labels through `setWorkQueue`) and Sorries tabs
  | .workQueue => { p with tab := .workQueue, wqRows := rows, wqSel := min p.wqSel (rows.size - 1), wqScroll := 0, wqUsed := true }
  | .sorries => { p with tab := .sorries, sorryRows := rows, sorrySel := min p.sorrySel (rows.size - 1), sorryScroll := 0, sorriesUsed := true }
  | _ => p

/-- Round 4 B5: show the Work Queue rows with their node labels (`WorkQueue.rows` / `labels`). -/
def setWorkQueue (p : PanelState) (rows : Array AuditRow) (labels : Array String) : PanelState :=
  { p.setList .workQueue rows with wqLabels := labels }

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
    (if p.auditUsed then #[(.audit, "Audit")] else #[]) ++  -- WP3-U7
    -- round 4 B5: the Work Queue and Sorries tabs once opened, with their counts
    (if p.wqUsed || p.tab == .workQueue then #[(.workQueue, s!"Work Queue ({p.wqRows.size})")] else #[]) ++
    (if p.sorriesUsed || p.tab == .sorries then #[(.sorries, s!"Sorries ({p.sorryRows.size})")] else #[]) ++
    (if p.scratchUsed || p.tab == .scratch then #[(.scratch, "Scratchpad")] else #[])  -- round 4 B6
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
  | .workQueue => some (p.wqSel, p.wqScroll) | .sorries => some (p.sorrySel, p.sorryScroll)  -- round 4 B5
  | .build | .terminal | .scratch => none  -- round 4 B6: the scratchpad has no list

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
  | .workQueue => { p with wqSel := sel, wqScroll := sc }  -- round 4 B5
  | .sorries => { p with sorrySel := sel, sorryScroll := sc }
  | .build | .terminal | .scratch => p

end PanelState

namespace Panel

/-! ## Round 4 B-common: the panel button row

A tab may show a row of buttons as its first body row (`[Cancel]` on the Build tab while a run
is in progress; B5/B6 add `[Refresh]` and `[Run] [Clear] [History]` for their tabs). The labels
start at column 1 with two spaces between them; `buttonAt` maps a column to the button's
command, `p4Mouse` / `RunChrome.mouse` run it on a left press and the GUI shows a hand over it.
-/

structure PanelButton where
  label : String
  cmd : Command
deriving Repr, BEq, Inhabited

/-- The buttons of a tab; `running`: the Build tab's run is in progress. -/
def buttons (t : PanelTab) (running : Bool := false) : Array PanelButton :=
  match t with
  | .build => if running then #[{ label := "Cancel", cmd := .buildCancel }] else #[]
  -- round 4 B6: the scratchpad's buttons (`RunScratch`)
  | .scratch => #[{ label := "Run", cmd := .scratchRun }, { label := "Clear", cmd := .scratchClear },
      { label := "History", cmd := .scratchHistory }]
  -- round 4 B5: `[Refresh]` re-reads the site / re-scans the project
  | .workQueue => #[{ label := "Refresh", cmd := .workQueueRefresh }]
  | .sorries => #[{ label := "Refresh", cmd := .sorryTracker }]
  | _ => #[]

/-- Body rows the button row takes (0 or 1). -/
def buttonRows (t : PanelTab) (running : Bool := false) : Nat := min (buttons t running).size 1

/-- The button row's text and each button's `(first column, width)`. -/
def buttonCells (t : PanelTab) (running : Bool := false) : String × Array (Nat × Nat × Command) := Id.run do
  let mut text := " "
  let mut cells := #[]
  for b in buttons t running do
    let label := s!"[{b.label}]"
    cells := cells.push (text.length, label.length, b.cmd)
    text := text ++ label ++ "  "
  return (text, cells)

/-- The button under column `col` (relative to the panel's x) of the button row. -/
def buttonAt (t : PanelTab) (running : Bool) (col : Nat) : Option Command :=
  ((buttonCells t running).2.find? fun (a, w, _) => a ≤ col && col < a + w).map (·.2.2)

-- M2 begin: the header's buttons

/-- Round 4 M2: the header's buttons, drawn right-aligned before ` ⤢ ×` (`prefs.chrome.panelButtons`):
`[+]` on the Terminal tab (a fresh shell), `[⟳]` on the Build tab (build again, not while running),
the Search tab (the last search again) and the Audit tab (audit again). -/
def headerButtons (t : PanelTab) (running : Bool := false) : Array PanelButton :=
  match t with
  | .terminal => #[{ label := "+", cmd := .newTerminal }]
  | .build => if running then #[] else #[{ label := "⟳", cmd := .build }]
  | .search => #[{ label := "⟳", cmd := .searchAgain }]
  | .audit => #[{ label := "⟳", cmd := .comparatorAudit }]
  | _ => #[]

/-- Round 4 M2: the header buttons' text (` [+]`), ending 4 cells before the panel's right edge
(the ` ⤢ ×` cells), and each button's `(first column, width, command)` relative to the panel's x. -/
def headerButtonCells (t : PanelTab) (running : Bool) (panelW : Nat) : String × Array (Nat × Nat × Command) := Id.run do
  let bs := headerButtons t running
  if bs.isEmpty || panelW < 12 then return ("", #[])
  let mut text := ""
  let mut cells := #[]
  let total := bs.foldl (fun n b => n + Ideil.Term.listWidth b.label.toList + 3) 0
  let mut x := panelW - 4 - total
  for b in bs do
    let label := s!" [{b.label}]"
    cells := cells.push (x + 1, Ideil.Term.listWidth label.toList - 1, b.cmd)
    text := text ++ label
    x := x + Ideil.Term.listWidth label.toList
  return (text, cells)

/-- Round 4 M2: the header button under column `col` (relative to the panel's x). -/
def headerButtonAt (t : PanelTab) (running : Bool) (panelW col : Nat) : Option Command :=
  ((headerButtonCells t running panelW).2.find? fun (a, w, _) => a ≤ col && col < a + w).map (·.2.2)

-- M2 end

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

/-- Round 4 B5: the style of a Work Queue / Sorries row by its leading glyph: `?` (a sorry) in
the warning colour, `○` (not started) dim, `✓` in the "added" colour. -/
def glyphStyle (th : Theme) (text : String) : Style :=
  if text.startsWith "?" then { fg := (th.diag .warning).fg }
  else if text.startsWith "○" then th.dim
  else if text.startsWith "✓" then { fg := th.gitAdded.fg }
  else {}

/-- F-2 (QA7-205): the fewest cells a header hint is drawn in (else it is dropped). -/
def minHintCells : Nat := 8

/-- F-2 (QA7-205): the header hint `keys` in `room` cells: whole, cut to `…`, or `""` when the
room is under `minHintCells`. -/
def fitHint (keys : String) (room : Nat) : String :=
  if room < minHintCells then "" else ellipsize keys room

/-- Draw the panel into `rc` (header row, then the active tab's body). `reserveRight` (F-2,
QA7-205): header cells on the right the shell draws over afterwards (` ⤢ ×` and the ` [⟳]` /
` [+]` buttons): the key hint stops before them. -/
def draw (scr : Screen) (p : PanelState) (b : BuildPanel) (problems : Array Problem) (rc : Rect)
    (th : Theme) (reserveRight : Nat := 0) : Screen := Id.run do
  if rc.isEmpty then return scr
  -- round 4 B1: the button row (`[Cancel]` while a run is in progress) takes body row 0
  let bRows := buttonRows p.tab b.data.running
  -- the Build tab's body is today's build panel (its header is replaced below)
  let mut scr := if p.tab == .build then b.draw scr rc.x (rc.y + bRows) rc.w (rc.h - bRows) th else scr
  if bRows > 0 && rc.h > 1 then
    scr := scr.fill (rc.y + 1) rc.x rc.w Cell.blank
    scr := scr.putStr (rc.y + 1) rc.x (buttonCells p.tab b.data.running).1 { th.accent with bold := true } rc.w
  let hdr := th.panelHeader
  scr := scr.fill rc.y rc.x rc.w { ch := ' ', style := hdr }
  let mut x := rc.x
  for (_, label, a, _) in p.tabLabels b problems.size do
    x := rc.x + a
    scr := scr.putStr rc.y x label hdr (rc.x + rc.w - min (rc.x + rc.w) x)
  let tabsEnd := ((p.tabLabels b problems.size).back?.map (·.2.2.2)).getD 0
  let nErr := (b.data.entries.filter (·.isError)).size
  let keys := match p.tab with
    | .build => if b.data.running then "([Cancel] stops, Esc hides)"  -- round 4 B1
      else if nErr > 0 then "(F8 next, Esc hides)" else "(F7 rebuild, Esc hides)"
    | .problems => "(Enter jumps, Esc hides)"
    | .references => "(Enter jumps, Esc hides)"
    | .terminal => "(F6 leaves, Alt-` hides)"  -- WP3-T3
    | .search => "(Enter jumps, Esc hides)"  -- WP3-U5
    | .audit => "(Enter jumps into the Solution, Esc hides)"  -- WP3-U7
    | .scratch => "(Enter runs, Up/Down history, Ctrl-L clears, Esc leaves)"  -- round 4 B6
    | .workQueue => "(Enter jumps, [Refresh] re-reads, Esc hides)"  -- round 4 B5
    | .sorries => "(Enter jumps, [Refresh] / F5 re-scan, Esc hides)"
  let kx := rc.x + tabsEnd + 2
  if kx + reserveRight < rc.x + rc.w then  -- F-2 (QA7-205): never under the right-hand buttons
    let room := rc.x + rc.w - reserveRight - kx
    let hint := fitHint keys room
    unless hint.isEmpty do scr := scr.putStr rc.y kx hint hdr room
  if p.tab == .build then return scr
  if p.tab == .terminal then return scr  -- WP3-T3: `Terminal.draw` fills the body
  if p.tab == .scratch then return scr  -- round 4 B6: `ScratchState.draw` fills the body
  -- round 4 B5: a list tab with a button row (Work Queue, Sorries) lists below it
  let top := rc.y + 1 + bRows
  let body := rc.h - 1 - bRows
  for i in [0:body] do
    scr := scr.fill (top + i) rc.x rc.w Cell.blank
  if p.tab == .search then return Panel.drawSearch scr p rc th  -- WP3-U5
  let (rows, styles) : Array String × Array Style := match p.tab with
    | .problems => (problems.map (·.row), problems.map fun q => { fg := (th.diag q.severity).fg })
    -- WP3-U7: ✓ rows in the "added" colour, ✗ rows in the error colour, the verdict bold
    | .audit => (p.auditRows.map (·.text), p.auditRows.zipIdx.map fun (r, i) =>
        ({ fg := if r.ok then th.gitAdded.fg else (th.diag .error).fg, bold := i == 0 } : Style))
    -- round 4 B5: `?` rows (a sorry) in the warning colour, `○` rows (not started) dim, `✓` added
    | .workQueue => (p.wqRows.map (·.text), p.wqRows.map fun r => Panel.glyphStyle th r.text)
    | .sorries => (p.sorryRows.map (·.text), p.sorryRows.map fun r => Panel.glyphStyle th r.text)
    | _ => (p.refs.map (·.row), p.refs.map fun _ => {})
  if rows.isEmpty then
    let msg := if p.tab == .problems then " No problems in the open files or the last build"
      else if p.tab == .audit then " No audit yet (Comparator: Audit Challenge vs Solution)"
      else if p.tab == .workQueue then " Nothing to do: every blueprint node is formalized ([Refresh] re-reads the site)"  -- round 4 B5
      else if p.tab == .sorries then " No sorry in the project's .lean files ([Refresh] / F5 re-scan)"
      else " No references (Shift-F12 on an identifier lists them here)"
    if body > 0 then scr := scr.putStr top rc.x msg th.dim rc.w
    return scr
  let (sel, sc) := p.listPos.getD (0, 0)
  let sc := min sc (rows.size - min body rows.size)
  for i in [0:body] do
    let k := sc + i
    if h : k < rows.size then
      let st : Style := if k == sel then th.panelSel else styles.getD k {}
      if k == sel then scr := scr.fill (top + i) rc.x rc.w { ch := ' ', style := st }
      -- F1b (QA5-03): a row too long for the panel ends in `…`
      scr := scr.putStr (top + i) (rc.x + 1) (ellipsize rows[k] (rc.w - 1)) st (rc.w - 1)

  return scr

end Panel

end Ideil.UI
