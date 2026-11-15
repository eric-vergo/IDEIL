/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.KeyValue
import Ideil.Core.Num
/-!
# UI config

What the editor remembers between runs in `~/.config/ideil/config` (`Ideil/Project/Config.lean`
reads and writes the file): the pane widths and the panel height, which panes are shown, the
split and web window geometry, four switches (blueprint rebuild on save, the math preview,
smooth scrolling: `smoothScrolling`, off by default as VS Code's `editor.smoothScrolling`, whether
a quit asks to save unsaved buffers: `askToSaveOnQuit`, off by default), and following the macOS
appearance with the theme for each appearance (`autoDetectColorScheme`,
`preferredDarkColorTheme`, `preferredLightColorTheme`, VS Code's settings of those names), and
whether the status bar is shown (`statusBarVisible`, VS Code's `workbench.statusBar.visible`; off
when the file does not say, so a file written before the key existed hides it too), and which file
icons the GUI draws (`fileIcons = drawn | glyph`, drawn when the file does not say).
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

The GUI also writes the pane sizes in points (`sidebarWidthPt`, …: `PanePts`); the cell keys stay
for the terminal, the GUI writing them as the cells at the default editor font (Menlo 12). A file
without the point keys is read by the GUI from its cell keys.

Values read from the file are clamped (`UIConfig.clamp`), so a hand-edited `infoWidth = 99999`
cannot hide the infoview in every window or make F9 ask for a 100,016-column window.
-/

namespace Ideil.UI

/-- The GUI's pane sizes in points (`none`: not known). -/
structure PanePts where
  /-- The sidebar's width (`sidebarWidthPt`). -/
  sidebar : Option Nat := none
  /-- The infoview's width (`infoWidthPt`). -/
  info : Option Nat := none
  /-- The panel's height (`panelHeightPt`). -/
  panel : Option Nat := none
  /-- The split editor's right group width (`splitWidthPt`). -/
  split : Option Nat := none
deriving Repr, BEq, Inhabited

namespace PanePts

/-- The file keys, in the order of the fields. -/
def keys : Array String := #["sidebarWidthPt", "infoWidthPt", "panelHeightPt", "splitWidthPt"]

/-- The `key = value` lines of the known sizes. -/
def toLines (p : PanePts) : Array String :=
  (#[p.sidebar, p.info, p.panel, p.split].zip keys).filterMap fun (v, k) =>
    v.map fun n => s!"{k} = {n}"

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

/-- The UI config file's contents. -/
structure UIConfig where
  /-- The sidebar's width in cells. -/
  sidebarWidth : Nat := 28
  /-- The infoview's width in cells. -/
  infoWidth : Nat := 40
  /-- `none`: the panel's own rule (`auto` in the file). -/
  panelRows : Option Nat := none
  /-- `none`: each shell's default (the GUI shows the sidebar, the terminal hides it). -/
  sidebar : Option Bool := none
  /-- `none`: each shell's default. -/
  infoview : Option Bool := none
  /-- The VS Code chrome on or off when `IDEIL_CHROME` does not say (`State.chromeOn`); `none`:
  each shell's default (on in the GUI, off in the terminal). -/
  chrome : Option Bool := none
  /-- The file format's version. -/
  version : Nat := 1
  /-- The split editor's right group width (0: half; written only when set). -/
  splitWidth : Nat := 0
  /-- The web window's frame `x y w h` (Cocoa points; written only when set). -/
  webFrame : Option (Nat × Nat × Nat × Nat) := none
  /-- Rebuild the blueprint on save (`none`: on; written only when set). -/
  blueprintAutoRebuild : Option Bool := none
  /-- The GUI's pane sizes in points (`sidebarWidthPt`, `infoWidthPt`, `panelHeightPt`,
  `splitWidthPt`; written when known). The cell keys above stay for the terminal; the GUI writes
  them as the cells at the default editor font (Menlo 12). A file without the point keys is read
  from its cell keys. -/
  panePts : PanePts := {}
  /-- Inline math preview (`none`: the default, `mathPreviewDefault`, which is on; written only
  when it differs from the saved value). -/
  mathPreview : Option Bool := none
  /-- Smooth scrolling (`none`: off, the default, as VS Code's `editor.smoothScrolling`; written
  only when it differs from the saved value). -/
  smoothScrolling : Option Bool := none
  /-- Quit asks to save unsaved buffers, as before hot exit (`askToSaveOnQuit = on`; `none`: off,
  the default: a quit keeps them as recovery copies and the next start restores them). Written
  back as it was read. -/
  askToSaveOnQuit : Option Bool := none
  /-- The theme follows the macOS appearance (`autoDetectColorScheme`, VS Code's
  `window.autoDetectColorScheme`; `none`: off; written once switched on). -/
  autoDetectColorScheme : Option Bool := none
  /-- The theme for a dark appearance, by name (`preferredDarkColorTheme`, VS Code's
  `workbench.preferredDarkColorTheme`; written once known). -/
  preferredDarkColorTheme : Option String := none
  /-- The theme for a light appearance, by name (`preferredLightColorTheme`). -/
  preferredLightColorTheme : Option String := none
  /-- The status bar is shown (`statusBarVisible`, VS Code's `workbench.statusBar.visible`;
  `none`: hidden, IDEiL's default; written once toggled away from the file's value). -/
  statusBarVisible : Option Bool := none
  /-- The file icons of the explorer, tabs, breadcrumbs and pickers: `drawn`, IDEiL's own (the
  default, `none`), or `glyph`, the Codicon glyphs in Seti's colours (`fileIcons`; VS Code's
  `workbench.iconTheme` chooses a theme the same way). Written back as it was read. -/
  fileIcons : Option String := none
deriving Repr, BEq, Inhabited

namespace UIConfig

open Ideil.Core.KeyValue (boolStr parseBool?)

/-- The file's lines, `version` first; optional keys only when set. -/
def toLines (c : UIConfig) : Array String :=
  #[s!"version = {c.version}", s!"sidebarWidth = {c.sidebarWidth}", s!"infoWidth = {c.infoWidth}",
    s!"panelRows = {(c.panelRows.map toString).getD "auto"}"] ++
  (c.sidebar.map fun b => #[s!"sidebar = {boolStr b}"]).getD #[] ++
  (c.infoview.map fun b => #[s!"infoview = {boolStr b}"]).getD #[] ++
  (c.chrome.map fun b => #[s!"chrome = {boolStr b}"]).getD #[] ++
  (if c.splitWidth == 0 then #[] else #[s!"splitWidth = {c.splitWidth}"]) ++
  (c.webFrame.map fun (x, y, w, h) => #[s!"webFrame = {x} {y} {w} {h}"]).getD #[] ++
  (c.blueprintAutoRebuild.map fun b => #[s!"blueprintAutoRebuild = {boolStr b}"]).getD #[] ++
  (c.mathPreview.map fun b => #[s!"mathPreview = {boolStr b}"]).getD #[] ++
  (c.smoothScrolling.map fun b => #[s!"smoothScrolling = {boolStr b}"]).getD #[] ++
  (c.askToSaveOnQuit.map fun b => #[s!"askToSaveOnQuit = {boolStr b}"]).getD #[] ++
  (c.autoDetectColorScheme.map fun b => #[s!"autoDetectColorScheme = {boolStr b}"]).getD #[] ++
  (c.preferredDarkColorTheme.map fun n => #[s!"preferredDarkColorTheme = {n}"]).getD #[] ++
  (c.preferredLightColorTheme.map fun n => #[s!"preferredLightColorTheme = {n}"]).getD #[] ++
  (c.statusBarVisible.map fun b => #[s!"statusBarVisible = {boolStr b}"]).getD #[] ++
  (c.fileIcons.map fun v => #[s!"fileIcons = {v}"]).getD #[] ++
  c.panePts.toLines

/-- The file's text. -/
def toText (c : UIConfig) : String := Ideil.Core.KeyValue.render c.toLines

/-- The lines of a config file over `base`; `#` comments, blank lines, unknown keys and bad
values are skipped. -/
def ofLines (ls : Array String) (base : UIConfig := {}) : UIConfig :=
  (Ideil.Core.KeyValue.dropBom ls).foldl (init := base) fun c l =>
    let l := l.trimAscii.toString
    if Ideil.Core.KeyValue.isSkipped l then c else
    match Ideil.Core.KeyValue.splitKV? l (eqInValue := false) with
    | some (k, v) =>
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
      | "splitWidth" => (v.toNat?.map fun n => { c with splitWidth := n }).getD c
      | "blueprintAutoRebuild" =>
        { c with blueprintAutoRebuild := (parseBool? v).orElse fun _ => c.blueprintAutoRebuild }
      | "mathPreview" => { c with mathPreview := (parseBool? v).orElse fun _ => c.mathPreview }
      | "smoothScrolling" =>
        { c with smoothScrolling := (parseBool? v).orElse fun _ => c.smoothScrolling }
      | "askToSaveOnQuit" =>
        { c with askToSaveOnQuit := (parseBool? v).orElse fun _ => c.askToSaveOnQuit }
      | "statusBarVisible" =>
        { c with statusBarVisible := (parseBool? v).orElse fun _ => c.statusBarVisible }
      | "fileIcons" => if v == "drawn" || v == "glyph" then { c with fileIcons := some v } else c
      | "autoDetectColorScheme" =>
        { c with autoDetectColorScheme := (parseBool? v).orElse fun _ => c.autoDetectColorScheme }
      -- a theme's name: one line, at most 200 characters (an unknown name is ignored on use)
      | "preferredDarkColorTheme" =>
        if v.isEmpty || v.length > 200 then c else { c with preferredDarkColorTheme := some v }
      | "preferredLightColorTheme" =>
        if v.isEmpty || v.length > 200 then c else { c with preferredLightColorTheme := some v }
      | "sidebarWidthPt" | "infoWidthPt" | "panelHeightPt" | "splitWidthPt" =>
        match c.panePts.read? k v with | some pp => { c with panePts := pp } | none => c
      | "webFrame" =>  -- four numbers, a positive size
        match (v.splitOn " ").filter (!·.isEmpty) |>.map String.toNat? with
        | [some x, some y, some w, some h] =>
          if w > 0 && h > 0 then { c with webFrame := some (x, y, w, h) } else c
        | _ => c
      | _ => c
    | none => c

/-- The config in the text of a file (`ofLines` over the defaults). -/
def ofText (t : String) : UIConfig := ofLines (Ideil.Core.KeyValue.lines t)

/-- The range `sidebarWidth` is clamped to (cells, inclusive). -/
def sidebarRange : Nat × Nat := (10, 200)
/-- The range `infoWidth` is clamped to (cells, inclusive). -/
def infoRange : Nat × Nat := (20, 300)
/-- The range `panelRows` is clamped to (rows, inclusive). -/
def panelRange : Nat × Nat := (3, 100)

/-- Every size in range (a hand-edited `infoWidth = 99999` would hide the infoview in every window
and make F9 ask for a 100,016-column window). -/
def clamp (c : UIConfig) : UIConfig :=
  { c with sidebarWidth := Ideil.Core.clampTo sidebarRange c.sidebarWidth,
           infoWidth := Ideil.Core.clampTo infoRange c.infoWidth,
           panelRows := c.panelRows.map (Ideil.Core.clampTo panelRange),
           panePts := c.panePts.clamp }

end UIConfig

end Ideil.UI
