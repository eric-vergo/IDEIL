import Ideil.UI.BuildPanel
import Ideil.UI.Layout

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

/-- The header's tab labels with their column ranges (relative to the panel's x). -/
def tabLabels (p : PanelState) (b : BuildPanel) (problems : Nat) :
    Array (PanelTab × String × Nat × Nat) := Id.run do
  let names : Array (PanelTab × String) := #[
    (.build, if p.tab == .build && !b.data.summary.isEmpty then s!"Build: {b.data.summary}" else "Build"),
    (.problems, s!"Problems ({problems})"),
    (.references, "References"),
    (.terminal, "Terminal")]  -- WP3-T3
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
  | .build | .terminal => p

end PanelState

namespace Panel

/-- Draw the panel into `rc` (header row, then the active tab's body). -/
def draw (scr : Screen) (p : PanelState) (b : BuildPanel) (problems : Array Problem) (rc : Rect)
    (th : Theme) : Screen := Id.run do
  if rc.isEmpty then return scr
  -- the Build tab's body is today's build panel (its header is replaced below)
  let mut scr := if p.tab == .build then b.draw scr rc.x rc.y rc.w rc.h th else scr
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
  let kx := rc.x + tabsEnd + 2
  if kx < rc.x + rc.w then
    scr := scr.putStr rc.y kx keys hdr (rc.x + rc.w - kx)
  if p.tab == .build then return scr
  if p.tab == .terminal then return scr  -- WP3-T3: `Terminal.draw` fills the body
  let body := rc.h - 1
  for i in [0:body] do
    scr := scr.fill (rc.y + 1 + i) rc.x rc.w Cell.blank
  let (rows, styles) : Array String × Array Style := match p.tab with
    | .problems => (problems.map (·.row), problems.map fun q => { fg := (th.diag q.severity).fg })
    | _ => (p.refs.map (·.row), p.refs.map fun _ => {})
  if rows.isEmpty then
    let msg := if p.tab == .problems then " No problems in the open files or the last build"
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
