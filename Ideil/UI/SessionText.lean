import Ideil.UI.Config

/-!
# Session file text (round 4 W2)

A project's session (`~/.config/ideil/sessions/<hash of the root>`, read and written by
`Ideil/Project/Session.lean`): the open tabs with their cursors and scroll, the active tab, and
the layout (sidebar / infoview on-off and widths, panel rows / visibility / tab). The grammar is
`UIConfig`'s: one `key = value` per line (the value is everything after the first `=`, trimmed),
`#` comments and unknown keys skipped; a tab is `tab = <path>\t<line>\t<col>\t<scroll>`. A file
of another `version`, or without a `root`, reads as nothing.

```
version = 1
root = /Users/me/proj
active = 1
sidebar = on
sidebarWidth = 31
tab = /Users/me/proj/A.lean	0	0	0
tab = /Users/me/proj/B.lean	2	4	0
```

The types live here, below `AppJob` / `AppMsg`; the reducer side (`Session.ofState`,
`State.applySession`, `State.sessionKick`) is `Ideil/UI/Session.lean`.
-/

namespace Ideil.UI

structure SessionTab where
  path : String
  line : Nat := 0
  col : Nat := 0
  scrollLine : Nat := 0
  /-- Round 5 F-3 (QA8-317): the editor group, 0 left, 1 right (a fifth tab field; absent: 0). -/
  group : Nat := 0
deriving Repr, BEq, Inhabited

structure Session where
  version : Nat := 1
  root : String
  tabs : Array SessionTab := #[]
  /-- Index into `tabs`. -/
  active : Nat := 0
  sidebar : Option Bool := none
  infoview : Option Bool := none
  sidebarWidth : Option Nat := none
  infoWidth : Option Nat := none
  /-- `none`: the panel's own rule (`auto` in the file). -/
  panelRows : Option Nat := none
  panelVisible : Bool := false
  /-- `PanelTab` name (`build`, `problems`, …); `""`: unchanged. -/
  panelTab : String := ""
  /-- Reserved for the split editor (round 4); kept as read. -/
  splitWidth : Nat := 0
  /-- Round 5 V5: the pane sizes in points (`UIConfig.panePts`' keys). -/
  panePts : PanePts := {}
  /-- Round 5 F-3 (QA8-317): the GUI window's size in points (`window = <w> <h>`). -/
  window : Option (Nat × Nat) := none
deriving Repr, BEq, Inhabited

namespace Session

private def boolStr : Bool → String | true => "on" | false => "off"

private def parseBool? : String → Option Bool
  | "on" | "true" | "1" => some true
  | "off" | "false" | "0" => some false
  | _ => none

def tabLine (t : SessionTab) : String :=
  s!"tab = {t.path}\t{t.line}\t{t.col}\t{t.scrollLine}" ++ (if t.group == 0 then "" else s!"\t{t.group}")

def toLines (s : Session) : Array String :=
  #[s!"version = {s.version}", s!"root = {s.root}", s!"active = {s.active}"] ++
  (s.sidebar.map fun b => #[s!"sidebar = {boolStr b}"]).getD #[] ++
  (s.infoview.map fun b => #[s!"infoview = {boolStr b}"]).getD #[] ++
  (s.sidebarWidth.map fun n => #[s!"sidebarWidth = {n}"]).getD #[] ++
  (s.infoWidth.map fun n => #[s!"infoWidth = {n}"]).getD #[] ++
  #[s!"panelRows = {(s.panelRows.map toString).getD "auto"}", s!"panelVisible = {boolStr s.panelVisible}"] ++
  (if s.panelTab.isEmpty then #[] else #[s!"panelTab = {s.panelTab}"]) ++
  (if s.splitWidth == 0 then #[] else #[s!"splitWidth = {s.splitWidth}"]) ++
  s.panePts.toLines ++  -- round 5 V5
  (s.window.map fun (w, h) => #[s!"window = {w} {h}"]).getD #[] ++  -- F-3 (QA8-317)
  s.tabs.map tabLine

def toText (s : Session) : String := "\n".intercalate s.toLines.toList ++ "\n"

/-- `key = value` split at the first `=` (paths may contain `=`). -/
def splitKV (l : String) : Option (String × String) :=
  match l.splitOn "=" with
  | k :: rest@(_ :: _) => some (k.trimAscii.toString, ("=".intercalate rest).trimAscii.toString)
  | _ => none

/-- `<path>\t<line>\t<col>\t<scroll>` (missing or bad numbers: 0). -/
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
  let ls := ls.modify 0 fun l => if l.startsWith "\uFEFF" then (l.drop 1).toString else l  -- round 5 B7 (T5-01): a UTF-8 BOM
  let s := ls.foldl (init := ({ root := "", version := 0 } : Session)) fun s l =>
    let l := l.trimAscii.toString
    if l.isEmpty || l.startsWith "#" then s else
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
      | "window" =>  -- F-3 (QA8-317)
        match (v.splitOn " ").filter (!·.isEmpty) |>.map String.toNat? with
        | [some w, some h] => if w ≥ 100 && h ≥ 100 then { s with window := some (w, h) } else s
        | _ => s
      | "sidebarWidthPt" | "infoWidthPt" | "panelHeightPt" | "splitWidthPt" =>  -- round 5 V5
        match s.panePts.read? k v with | some pp => { s with panePts := pp } | none => s
      | "tab" =>
        match parseTab? v with
        | some t => { s with tabs := s.tabs.push t }
        | none => s
      | _ => s
  if s.version != 1 || s.root.isEmpty then none
  else some { s with active := if s.tabs.isEmpty then 0 else min s.active (s.tabs.size - 1) }

def ofText (t : String) : Option Session := ofLines (t.splitOn "\n").toArray

/-- F-1 (QA7-106): why `ofText t` is `none` (for `session file ignored: <reason>`). -/
def ignoreReason (t : String) : String :=
  let kv := ((t.splitOn "\n").toArray.modify 0 fun l => if l.startsWith "\uFEFF" then (l.drop 1).toString else l).toList.filterMap fun l => splitKV l.trimAscii.toString  -- B7 (T5-01)
  match kv.find? (·.1 == "version") with
  | some (_, v) => if v != "1" then s!"version {v} (this IDEIL reads version 1)" else "unreadable (no root line)"
  | none => "unreadable (no version line)"

end Session

end Ideil.UI
