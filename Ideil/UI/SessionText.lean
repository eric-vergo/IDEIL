/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Config
import Ideil.Core.KeyValue

/-!
# Session file text

A project's session (`~/.config/ideil/sessions/<hash of the root>`, read and written by
`Ideil/Project/Session.lean`): the open tabs with their cursors and scroll, the active tab, and
the layout (sidebar / infoview on-off and widths, panel rows / visibility / tab). The grammar is
`UIConfig`'s: one `key = value` per line (the value is everything after the first `=`, trimmed),
`#` comments and unknown keys skipped; a tab is `tab = <path>\t<line>\t<col>\t<scroll>`, with a
fifth field `\t<group>` for a tab of the right editor group. A file of another `version`, or
without a `root`, reads as nothing (the editor then opens with no tabs rather than with the wrong
project's).

In this example `→` stands for a tab character:

```
version = 1
root = /Users/me/proj
active = 1
sidebar = on
sidebarWidth = 31
tab = /Users/me/proj/A.lean→0→0→0
tab = /Users/me/proj/B.lean→2→4→0
```

The types live here, below `AppJob` / `AppMsg`; the reducer side (`Session.ofState`,
`State.applySession`, `State.sessionKick`) is `Ideil/UI/Session.lean`.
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
  /-- The sidebar's width in cells. -/
  sidebarWidth : Option Nat := none
  /-- The infoview's width in cells. -/
  infoWidth : Option Nat := none
  /-- `none`: the panel's own rule (`auto` in the file). -/
  panelRows : Option Nat := none
  /-- The panel is shown. -/
  panelVisible : Bool := false
  /-- `PanelTab` name (`build`, `problems`, …); `""`: unchanged. -/
  panelTab : String := ""
  /-- The split editor's right group width in cells (0: half; written only when set). -/
  splitWidth : Nat := 0
  /-- The pane sizes in points (`UIConfig.panePts`' keys). -/
  panePts : PanePts := {}
  /-- The GUI window's size in points (`window = <w> <h>`; each at least 100). -/
  window : Option (Nat × Nat) := none
deriving Repr, BEq, Inhabited

namespace Session

open Ideil.Core.KeyValue (boolStr parseBool?)

/-- The `tab = …` line of `t` (the group field only for the right group). -/
def tabLine (t : SessionTab) : String :=
  s!"tab = {t.path}\t{t.line}\t{t.col}\t{t.scrollLine}" ++
    (if t.group == 0 then "" else s!"\t{t.group}")

/-- The file's lines: `version`, `root`, `active`, the layout keys, then one line per tab. -/
def toLines (s : Session) : Array String :=
  #[s!"version = {s.version}", s!"root = {s.root}", s!"active = {s.active}"] ++
  (s.sidebar.map fun b => #[s!"sidebar = {boolStr b}"]).getD #[] ++
  (s.infoview.map fun b => #[s!"infoview = {boolStr b}"]).getD #[] ++
  (s.sidebarWidth.map fun n => #[s!"sidebarWidth = {n}"]).getD #[] ++
  (s.infoWidth.map fun n => #[s!"infoWidth = {n}"]).getD #[] ++
  #[s!"panelRows = {(s.panelRows.map toString).getD "auto"}",
    s!"panelVisible = {boolStr s.panelVisible}"] ++
  (if s.panelTab.isEmpty then #[] else #[s!"panelTab = {s.panelTab}"]) ++
  (if s.splitWidth == 0 then #[] else #[s!"splitWidth = {s.splitWidth}"]) ++
  s.panePts.toLines ++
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

/-- The lines of a session file; `none` without a `root` or with another `version`. -/
def ofLines (ls : Array String) : Option Session :=
  let s := (Ideil.Core.KeyValue.dropBom ls).foldl
      (init := ({ root := "", version := 0 } : Session)) fun s l =>
    let l := l.trimAscii.toString
    if Ideil.Core.KeyValue.isSkipped l then s else
    match splitKV l with
    | none => s
    | some (k, v) =>
      match k with
      | "version" => (v.toNat?.map fun n => { s with version := n }).getD s
      | "root" => { s with root := v }
      | "active" => (v.toNat?.map fun n => { s with active := n }).getD s
      | "sidebar" => { s with sidebar := (parseBool? v).orElse fun _ => s.sidebar }
      | "infoview" => { s with infoview := (parseBool? v).orElse fun _ => s.infoview }
      | "sidebarWidth" => (v.toNat?.map fun n => { s with sidebarWidth := some n }).getD s
      | "infoWidth" => (v.toNat?.map fun n => { s with infoWidth := some n }).getD s
      | "panelRows" =>
        if v == "auto" then { s with panelRows := none }
        else (v.toNat?.map fun n => { s with panelRows := some n }).getD s
      | "panelVisible" => { s with panelVisible := (parseBool? v).getD s.panelVisible }
      | "panelTab" => { s with panelTab := v }
      | "splitWidth" => (v.toNat?.map fun n => { s with splitWidth := n }).getD s
      | "window" =>
        match (v.splitOn " ").filter (!·.isEmpty) |>.map String.toNat? with
        | [some w, some h] => if w ≥ 100 && h ≥ 100 then { s with window := some (w, h) } else s
        | _ => s
      | "sidebarWidthPt" | "infoWidthPt" | "panelHeightPt" | "splitWidthPt" =>
        match s.panePts.read? k v with | some pp => { s with panePts := pp } | none => s
      | "tab" =>
        match parseTab? v with
        | some t => { s with tabs := s.tabs.push t }
        | none => s
      | _ => s
  if s.version != 1 || s.root.isEmpty then none
  else some { s with active := if s.tabs.isEmpty then 0 else min s.active (s.tabs.size - 1) }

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
