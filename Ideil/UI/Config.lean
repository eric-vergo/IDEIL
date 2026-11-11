/-!
# UI config (WP3-U9)

What the editor remembers between runs in `~/.config/ideil/config` (`Ideil/Project/Config.lean`
reads and writes the file): the pane widths and the panel height, and which panes are shown.
One `key = value` per line; unknown keys and bad values are skipped, so an old or hand-edited
file never stops the editor from starting.

```
version = 1
sidebarWidth = 28
infoWidth = 40
panelRows = auto
sidebar = on
infoview = off
```
-/

namespace Ideil.UI

/-- Round 5 V5: pane sizes in points (`none`: not known). -/
structure PanePts where
  sidebar : Option Nat := none
  info : Option Nat := none
  panel : Option Nat := none
  split : Option Nat := none
deriving Repr, BEq, Inhabited

namespace PanePts

def keys : Array String := #["sidebarWidthPt", "infoWidthPt", "panelHeightPt", "splitWidthPt"]

def toLines (p : PanePts) : Array String :=
  (#[p.sidebar, p.info, p.panel, p.split].zip keys).filterMap fun (v, k) => v.map fun n => s!"{k} = {n}"

/-- `k = v` read into `p` (`none`: not one of its keys). -/
def read? (p : PanePts) (k v : String) : Option PanePts :=
  let n := v.toNat?.filter (· > 0)
  match k with
  | "sidebarWidthPt" => some { p with sidebar := n.orElse fun _ => p.sidebar }
  | "infoWidthPt" => some { p with info := n.orElse fun _ => p.info }
  | "panelHeightPt" => some { p with panel := n.orElse fun _ => p.panel }
  | "splitWidthPt" => some { p with split := n.orElse fun _ => p.split }
  | _ => none

/-- Every size clamped to `[20, 4000]` points. -/
def clamp (p : PanePts) : PanePts :=
  let c (v : Option Nat) := v.map fun n => max 20 (min 4000 n)
  { sidebar := c p.sidebar, info := c p.info, panel := c p.panel, split := c p.split }

end PanePts

structure UIConfig where
  sidebarWidth : Nat := 28
  infoWidth : Nat := 40
  /-- `none`: the panel's own rule (`auto` in the file). -/
  panelRows : Option Nat := none
  /-- `none`: each shell's default (the GUI shows the sidebar, the terminal hides it). -/
  sidebar : Option Bool := none
  infoview : Option Bool := none
  /-- Reserved for the chrome preferences (U8); kept as read. -/
  chrome : Option Bool := none
  version : Nat := 1
  /-- Round 4 C4: the split editor's right group width (0: half; written only when set). -/
  splitWidth : Nat := 0
  /-- Round 4 B3: the web window's frame `x y w h` (Cocoa points; written only when set). -/
  webFrame : Option (Nat × Nat × Nat × Nat) := none
  /-- Round 5 B9: rebuild the blueprint on save (`none`: on; written only when set). -/
  blueprintAutoRebuild : Option Bool := none
  /-- Round 5 V5 (VIS-046): the GUI's pane sizes in points (`sidebarWidthPt`, `infoWidthPt`,
  `panelHeightPt`, `splitWidthPt`; written when known). The cell keys above stay (the terminal, older
  builds): the GUI writes them as the cells at the default editor font (Menlo 12). A file without
  the point keys (before V5) is read as before: the GUI takes the points from its cells. -/
  panePts : PanePts := {}
  /-- Inline math preview (`none`: off until the QA pass turns the default on; written only when
  set). -/
  mathPreview : Option Bool := none
deriving Repr, BEq, Inhabited

namespace UIConfig

private def boolStr : Bool → String | true => "on" | false => "off"

private def parseBool? : String → Option Bool
  | "on" | "true" | "1" => some true
  | "off" | "false" | "0" => some false
  | _ => none

def toLines (c : UIConfig) : Array String :=
  #[s!"version = {c.version}", s!"sidebarWidth = {c.sidebarWidth}", s!"infoWidth = {c.infoWidth}",
    s!"panelRows = {(c.panelRows.map toString).getD "auto"}"] ++
  (c.sidebar.map fun b => #[s!"sidebar = {boolStr b}"]).getD #[] ++
  (c.infoview.map fun b => #[s!"infoview = {boolStr b}"]).getD #[] ++
  (c.chrome.map fun b => #[s!"chrome = {boolStr b}"]).getD #[] ++
  (if c.splitWidth == 0 then #[] else #[s!"splitWidth = {c.splitWidth}"]) ++  -- round 4 C4
  (c.webFrame.map fun (x, y, w, h) => #[s!"webFrame = {x} {y} {w} {h}"]).getD #[] ++  -- round 4 B3
  (c.blueprintAutoRebuild.map fun b => #[s!"blueprintAutoRebuild = {boolStr b}"]).getD #[] ++  -- round 5 B9
  (c.mathPreview.map fun b => #[s!"mathPreview = {boolStr b}"]).getD #[] ++
  c.panePts.toLines  -- round 5 V5

def toText (c : UIConfig) : String := "\n".intercalate c.toLines.toList ++ "\n"

/-- The lines of a config file over `base`; `#` comments, blank lines, unknown keys and bad
values are skipped. -/
def ofLines (ls : Array String) (base : UIConfig := {}) : UIConfig :=
  let ls := ls.modify 0 fun l => if l.startsWith "\uFEFF" then (l.drop 1).toString else l  -- round 5 B7 (T5-01): a UTF-8 BOM
  ls.foldl (init := base) fun c l =>
    let l := l.trimAscii.toString
    if l.isEmpty || l.startsWith "#" then c else
    match l.splitOn "=" with
    | [k, v] =>
      let k := k.trimAscii.toString
      let v := v.trimAscii.toString
      match k with
      | "version" => (v.toNat?.map fun n => { c with version := n }).getD c
      | "sidebarWidth" => (v.toNat?.map fun n => { c with sidebarWidth := n }).getD c
      | "infoWidth" => (v.toNat?.map fun n => { c with infoWidth := n }).getD c
      | "panelRows" =>
        if v == "auto" then { c with panelRows := none }
        else (v.toNat?.map fun n => { c with panelRows := some n }).getD c
      | "sidebar" => { c with sidebar := (parseBool? v).orElse fun _ => c.sidebar }
      | "infoview" => { c with infoview := (parseBool? v).orElse fun _ => c.infoview }
      | "chrome" => { c with chrome := (parseBool? v).orElse fun _ => c.chrome }
      | "splitWidth" => (v.toNat?.map fun n => { c with splitWidth := n }).getD c  -- round 4 C4
      | "blueprintAutoRebuild" => { c with blueprintAutoRebuild := (parseBool? v).orElse fun _ => c.blueprintAutoRebuild }  -- round 5 B9
      | "mathPreview" => { c with mathPreview := (parseBool? v).orElse fun _ => c.mathPreview }
      | "sidebarWidthPt" | "infoWidthPt" | "panelHeightPt" | "splitWidthPt" =>  -- round 5 V5
        match c.panePts.read? k v with | some pp => { c with panePts := pp } | none => c
      | "webFrame" =>  -- round 4 B3: four numbers, a positive size
        match (v.splitOn " ").filter (!·.isEmpty) |>.map String.toNat? with
        | [some x, some y, some w, some h] => if w > 0 && h > 0 then { c with webFrame := some (x, y, w, h) } else c
        | _ => c
      | _ => c
    | _ => c

def ofText (t : String) : UIConfig := ofLines (t.splitOn "\n").toArray

/-- F-4 (QA6-406): the ranges a value read from the file is clamped to. -/
def sidebarRange : Nat × Nat := (10, 200)
def infoRange : Nat × Nat := (20, 300)
def panelRange : Nat × Nat := (3, 100)

private def clampTo (r : Nat × Nat) (v : Nat) : Nat := max r.1 (min r.2 v)

/-- F-4 (QA6-406): every size in range (a hand-edited `infoWidth = 99999` would hide the
infoview in every window and make F9 ask for a 100 016-column window). -/
def clamp (c : UIConfig) : UIConfig :=
  { c with sidebarWidth := clampTo sidebarRange c.sidebarWidth, infoWidth := clampTo infoRange c.infoWidth,
           panelRows := c.panelRows.map (clampTo panelRange), panePts := c.panePts.clamp }

end UIConfig

end Ideil.UI
