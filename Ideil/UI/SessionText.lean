/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Config
import Ideil.UI.Layout.Px
import Ideil.Core.KeyValue

/-!
# Session file text

A project's session (`~/.config/ideil/sessions/<hash of the root>`, read and written by
`Ideil/Project/Session.lean`): the open tabs with their cursors and scroll, the active tab, and
the layout (side bar and infoview on or off and their widths, the panel's height, visibility and
tab, the editor groups' proportions, the GUI window's size). The grammar is `UIConfig`'s: one
`key = value` per line (the value is everything after the first `=`, trimmed), `#` comments and
unknown keys skipped; a tab is `tab = <path>\t<line>\t<col>\t<scroll>`, with a fifth field
`\t<group>` for a tab of the right editor group. A file of another `version`, or without a `root`,
reads as nothing (the editor then opens with no tabs rather than with the wrong project's).

The pane sizes are in points, as the GUI lays its panes out (`sidebarWidthPt`, `infoWidthPt`,
`panelHeightPt`; no panel height: the panel's own rule), and the split is the two groups' widths
when it was saved (`splitRatio = <left> <right>`), of which only the ratio counts. Cells are not
written: the terminal derives its cells from the points at the default editor font's cell
(`Session.cellW`, `Session.cellH`, the cell of Menlo 12). In this example `→` stands for a tab
character:

```
version = 1
root = /Users/me/proj
active = 1
sidebar = on
sidebarWidthPt = 223
panelVisible = off
splitRatio = 640 512
tab = /Users/me/proj/A.lean→0→0→0
tab = /Users/me/proj/B.lean→2→4→0→1
```

**The old form.** IDEiL wrote the sizes in cells (`sidebarWidth`, `infoWidth`, `panelRows`,
`splitWidth`: the GUI's at Menlo 12) beside the points, and the split as its right group's width.
The reader takes both forms: a point key wins, a cell key alone is turned into points at the
default cell, `panelRows = auto` is the automatic height, and a split written by `splitWidth` is
kept as its right group's width in points (`Session.splitPt`) until a layout gives it proportions.
A file in the old form keeps `version = 1`; so does the new form, which an older IDEiL reads for
its points.

The types live here, below `AppJob` / `AppMsg`; the reducer side (`Session.ofState`,
`State.applySession`, `State.sessionKick`) is `Ideil/UI/Session.lean`. Both directions are pure:
`Session.toText` and `Session.ofText`.
-/

namespace Ideil.UI

/-- One open tab of a session. -/
structure SessionTab where
  /-- The file, as the tab names it. -/
  path : String
  /-- The cursor's 0-based line. -/
  line : Nat := 0
  /-- The cursor's 0-based codepoint column. -/
  col : Nat := 0
  /-- The first line shown (0-based). -/
  scrollLine : Nat := 0
  /-- The editor group, 0 left, 1 right (a fifth tab field; absent: 0). -/
  group : Nat := 0
deriving Repr, BEq, Inhabited

/-- A project's session file. -/
structure Session where
  /-- The file format's version (1). -/
  version : Nat := 1
  /-- The workspace root the session belongs to. -/
  root : String
  /-- The open tabs, in tab order. -/
  tabs : Array SessionTab := #[]
  /-- Index into `tabs`. -/
  active : Nat := 0
  /-- The sidebar is shown (`none`: not recorded). -/
  sidebar : Option Bool := none
  /-- The infoview is shown (`none`: not recorded). -/
  infoview : Option Bool := none
  /-- The side bar card's width in points (`sidebarWidthPt`; `none`: not recorded). -/
  sidebarPt : Option Nat := none
  /-- The infoview's width in points, its border included (`infoWidthPt`). -/
  infoPt : Option Nat := none
  /-- The panel card's height in points (`panelHeightPt`); `none`: the panel's own rule. -/
  panelPt : Option Nat := none
  /-- The panel is shown. -/
  panelVisible : Bool := false
  /-- `PanelTab` name (`build`, `problems`, …); `""`: unchanged. -/
  panelTab : String := ""
  /-- The editor groups' widths in points when saved, `(left, right)`, of which the ratio counts
  (`splitRatio`); `none`: no proportions saved. -/
  splitRatio : Option (Nat × Nat) := none
  /-- The right editor group's width in points (its border included) when no proportions are
  known yet: a split width not laid out since it was chosen, or an old file's (`splitWidthPt`);
  `none` with no `splitRatio`: half. -/
  splitPt : Option Nat := none
  /-- The OUTLINE section's height in points, its header included (`outlinePt = <n>`; written
  once its sash was dragged; `LayoutPrefs.outlinePt`). -/
  outlinePt : Option Nat := none
  /-- The GUI window's size in points (`window = <w> <h>`; each at least 100). -/
  window : Option (Nat × Nat) := none
deriving Repr, BEq, Inhabited

namespace Session

open Ideil.Core.KeyValue (boolStr parseBool?)

/-! The default editor font's cell, and the cells and points of the panes at it: how the terminal
derives its cells from a session's points, and how the cells of an old file or of the terminal
become points. Each pair is the GUI's own (`State.syncPanePts`), so cells survive the round trip. -/

/-- The width of a cell at the default editor font (Menlo 12), in hundredths of a point. -/
def cellW : Nat := 722

/-- The height of a cell (a text row) at the default editor font, in hundredths of a point. -/
def cellH : Nat := 1800

/-- The points of a panel's border and header above its rows. -/
def panelHead : Nat := 2 + VsM.paneTitleH

/-- The side bar's points for `c` columns at the default cell. -/
def sidebarPtOfCols (c : Nat) : Nat := c * cellW / 100

/-- The infoview's points for `c` columns at the default cell (rounded up, as the GUI's). -/
def infoPtOfCols (c : Nat) : Nat := (c * cellW + 99) / 100

/-- The columns of a pane `pt` points wide at the default cell (rounded). -/
def colsOfPt (pt : Nat) : Nat := (pt * 100 + cellW / 2) / cellW

/-- The panel card's points for `r` rows (its header row included) at the default cell. -/
def panelPtOfRows (r : Nat) : Nat := panelHead + (r - min r 1) * cellH / 100

/-- The panel's rows (its header row included) in a card `pt` points high at the default cell. -/
def rowsOfPt (pt : Nat) : Nat := 1 + (pt - min pt panelHead) * 100 / cellH

/-- The right group's points for `w` columns (its border column included) at the default cell. -/
def splitPtOfCols (w : Nat) : Nat := Layout.splitPtOf w cellW

/-- The right group's columns (its border column included) in `pt` points at the default cell. -/
def splitColsOfPt (pt : Nat) : Nat := Layout.splitCellsOf pt cellW

/-- The `tab = …` line of `t` (the group field only for the right group). -/
def tabLine (t : SessionTab) : String :=
  s!"tab = {t.path}\t{t.line}\t{t.col}\t{t.scrollLine}" ++
    (if t.group == 0 then "" else s!"\t{t.group}")

/-- The pane sizes as `PanePts` (its keys are the file's). -/
def panePts (s : Session) : PanePts :=
  { sidebar := s.sidebarPt, info := s.infoPt, panel := s.panelPt, split := s.splitPt }

/-- The file's lines: `version`, `root`, `active`, the layout keys, then one line per tab. -/
def toLines (s : Session) : Array String :=
  #[s!"version = {s.version}", s!"root = {s.root}", s!"active = {s.active}"] ++
  (s.sidebar.map fun b => #[s!"sidebar = {boolStr b}"]).getD #[] ++
  (s.infoview.map fun b => #[s!"infoview = {boolStr b}"]).getD #[] ++
  s.panePts.toLines ++
  #[s!"panelVisible = {boolStr s.panelVisible}"] ++
  (if s.panelTab.isEmpty then #[] else #[s!"panelTab = {s.panelTab}"]) ++
  (s.splitRatio.map fun (l, r) => #[s!"splitRatio = {l} {r}"]).getD #[] ++
  (s.outlinePt.map fun n => #[s!"outlinePt = {n}"]).getD #[] ++
  (s.window.map fun (w, h) => #[s!"window = {w} {h}"]).getD #[] ++
  s.tabs.map tabLine

/-- The file's text. -/
def toText (s : Session) : String := Ideil.Core.KeyValue.render s.toLines

/-- `key = value` split at the first `=` (paths may contain `=`). -/
def splitKV (l : String) : Option (String × String) := Ideil.Core.KeyValue.splitKV? l

/-- A tab from `<path>\t<line>\t<col>\t<scroll>[\t<group>]` (missing or bad numbers: 0; a group
above 1 reads as 1); `none` for an empty path. -/
def parseTab? (v : String) : Option SessionTab :=
  match v.splitOn "\t" with
  | [] => none
  | p :: ns =>
    let p := p.trimAscii.toString
    if p.isEmpty then none else
    let n (i : Nat) : Nat := ((ns[i]?).bind (·.trimAscii.toString.toNat?)).getD 0
    some { path := p, line := n 0, col := n 1, scrollLine := n 2, group := min 1 (n 3) }

/-- The old form's sizes in cells (`sidebarWidth`, `infoWidth`, `panelRows`, `splitWidth`), as
read; `none`: the key was not in the file (`panelRows = auto` is `some none`). -/
structure OldCells where
  /-- `sidebarWidth`. -/
  sidebar : Option Nat := none
  /-- `infoWidth`. -/
  info : Option Nat := none
  /-- `panelRows` (`some none`: `auto`). -/
  panel : Option (Option Nat) := none
  /-- `splitWidth` (0: half). -/
  split : Option Nat := none
deriving Repr, BEq, Inhabited

/-- The sizes of a file in points: its point keys `pts`, and where a key is missing the old form's
cells `c` turned into points at the default cell (clamped first as the UI config's are); every
size then clamped as `PanePts.clamp`. The old form's panel height is its `panelRows` (`auto`: the
panel's rule) and its split its `splitWidth` (0 or none: half), whatever points it wrote beside
them. -/
def ofOld (s : Session) (pts : PanePts) (c : OldCells) : Session :=
  let side := pts.sidebar.orElse fun _ => c.sidebar.map fun n =>
    sidebarPtOfCols (Ideil.Core.clampTo UIConfig.sidebarRange n)
  let info := pts.info.orElse fun _ => c.info.map fun n =>
    infoPtOfCols (Ideil.Core.clampTo UIConfig.infoRange n)
  let panel := match c.panel with
    | none => pts.panel
    | some none => none
    | some (some r) => pts.panel.orElse fun _ =>
      some (panelPtOfRows (Ideil.Core.clampTo UIConfig.panelRange r))
  let split := match c.split with
    | none => pts.split
    | some 0 => none
    | some w => pts.split.orElse fun _ => some (splitPtOfCols w)
  let q := ({ sidebar := side, info, panel, split } : PanePts).clamp
  { s with sidebarPt := q.sidebar, infoPt := q.info, panelPt := q.panel, splitPt := q.split,
           splitRatio := if c.split == some 0 then none else s.splitRatio }

/-- The lines of a session file, in either form (the module's note); `none` without a `root` or
with another `version`. -/
def ofLines (ls : Array String) : Option Session :=
  let (s, pts, c) := (Ideil.Core.KeyValue.dropBom ls).foldl
      (init := (({ root := "", version := 0 } : Session), ({} : PanePts), ({} : OldCells)))
      fun (s, pts, c) l =>
    let l := l.trimAscii.toString
    if Ideil.Core.KeyValue.isSkipped l then (s, pts, c) else
    match splitKV l with
    | none => (s, pts, c)
    | some (k, v) =>
      let nat := v.toNat?
      match k with
      | "version" => ((nat.map fun n => { s with version := n }).getD s, pts, c)
      | "root" => ({ s with root := v }, pts, c)
      | "active" => ((nat.map fun n => { s with active := n }).getD s, pts, c)
      | "sidebar" => ({ s with sidebar := (parseBool? v).orElse fun _ => s.sidebar }, pts, c)
      | "infoview" => ({ s with infoview := (parseBool? v).orElse fun _ => s.infoview }, pts, c)
      | "panelVisible" =>
        ({ s with panelVisible := (parseBool? v).getD s.panelVisible }, pts, c)
      | "panelTab" => ({ s with panelTab := v }, pts, c)
      -- the OUTLINE section's points, at most 4000 (a hand-edited huge value is clamped by the
      -- layout to the side bar's room)
      | "outlinePt" =>
        ((nat.filter (· > 0)).map (fun n => { s with outlinePt := some (min n 4000) }) |>.getD s,
          pts, c)
      | "splitRatio" =>
        match (v.splitOn " ").filter (!·.isEmpty) |>.map String.toNat? with
        | [some a, some b] =>
          (if a > 0 && b > 0 then { s with splitRatio := some (a, b) } else s, pts, c)
        | _ => (s, pts, c)
      | "window" =>
        match (v.splitOn " ").filter (!·.isEmpty) |>.map String.toNat? with
        | [some w, some h] =>
          (if w ≥ 100 && h ≥ 100 then { s with window := some (w, h) } else s, pts, c)
        | _ => (s, pts, c)
      | "sidebarWidthPt" | "infoWidthPt" | "panelHeightPt" | "splitWidthPt" =>
        (s, (pts.read? k v).getD pts, c)
      -- the old form's cells
      | "sidebarWidth" => (s, pts, (nat.map fun n => { c with sidebar := some n }).getD c)
      | "infoWidth" => (s, pts, (nat.map fun n => { c with info := some n }).getD c)
      | "panelRows" =>
        if v == "auto" then (s, pts, { c with panel := some none })
        else (s, pts, (nat.map fun n => { c with panel := some (some n) }).getD c)
      | "splitWidth" => (s, pts, (nat.map fun n => { c with split := some n }).getD c)
      | "tab" =>
        match parseTab? v with
        | some t => ({ s with tabs := s.tabs.push t }, pts, c)
        | none => (s, pts, c)
      | _ => (s, pts, c)
  if s.version != 1 || s.root.isEmpty then none
  else
    let s := s.ofOld pts c
    some { s with active := if s.tabs.isEmpty then 0 else min s.active (s.tabs.size - 1) }

/-- The session in the text of a file (`ofLines`). -/
def ofText (t : String) : Option Session := ofLines (Ideil.Core.KeyValue.lines t)

/-- Why `ofText t` is `none` (for `session file ignored: <reason>`). -/
def ignoreReason (t : String) : String :=
  -- a leading byte-order mark is dropped, as `ofLines` does
  let kv := ((t.splitOn "\n").toArray.modify 0 fun l =>
      if l.startsWith "\uFEFF" then (l.drop 1).toString else l).toList.filterMap fun l =>
    splitKV l.trimAscii.toString
  match kv.find? (·.1 == "version") with
  | some (_, v) =>
    if v != "1" then s!"version {v} (this IDEiL reads version 1)" else "unreadable (no root line)"
  | none => "unreadable (no version line)"

end Session

end Ideil.UI
