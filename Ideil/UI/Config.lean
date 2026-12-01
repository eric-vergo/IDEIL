/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.KeyValue
import Ideil.Core.Num
/-!
# UI config

What the editor keeps between runs in `~/.config/ideil/config` (`Ideil/Project/Config.lean`
reads and writes the file). It keeps these values:

* the pane widths and the panel height, and which panes are shown;
* the geometry of the split and of the web window;
* four switches:
  * blueprint rebuild on save;
  * the math preview;
  * smooth scrolling (`smoothScrolling`, off by default as the `editor.smoothScrolling` of VS
    Code);
  * if a quit asks to save unsaved buffers (`askToSaveOnQuit`, off by default);
* if the theme follows the macOS appearance, and the theme for each appearance
  (`autoDetectColorScheme`, `preferredDarkColorTheme`, `preferredLightColorTheme`, the VS Code
  settings of those names);
* if the status bar is shown (`statusBarVisible`, the `workbench.statusBar.visible` of VS Code).
  It is off when the file does not say, so a file written before the key existed also hides it;
* which file icons the GUI draws (`fileIcons = drawn | glyph`, and `drawn` when the file does
  not say).

The file has one `key = value` on each line. IDEiL skips unknown keys and bad values, so an old
or hand-edited file never stops the editor at start.

```
version = 1
sidebarWidth = 28
infoWidth = 40
panelRows = auto
sidebar = on
infoview = off
```

The GUI also writes the pane sizes in points (`sidebarWidthPt`, …: `PanePts`). The cell keys stay
for the terminal, and the GUI writes them as the cells at the default editor font (Menlo 12). For
a file without the point keys, the GUI reads its cell keys.

IDEiL clamps the values that it reads from the file (`UIConfig.clamp`). Thus a hand-edited
`infoWidth = 99999` cannot hide the infoview in each window, or make F9 ask for a 100,016-column
window.
-/

namespace Ideil.UI

/-- The pane sizes of the GUI in points (`none`: not known). -/
structure PanePts where
  /-- The width of the sidebar (`sidebarWidthPt`). -/
  sidebar : Option Nat := none
  /-- The width of the infoview (`infoWidthPt`). -/
  info : Option Nat := none
  /-- The height of the panel (`panelHeightPt`). -/
  panel : Option Nat := none
  /-- The width of the right group of the split editor (`splitWidthPt`). -/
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

/-- Each size clamped to `[20, 4000]` points. -/
def clamp (p : PanePts) : PanePts :=
  let c (v : Option Nat) := v.map fun n => max 20 (min 4000 n)
  { sidebar := c p.sidebar, info := c p.info, panel := c p.panel, split := c p.split }

end PanePts

/-- The contents of the UI config file. -/
structure UIConfig where
  /-- The width of the sidebar in cells. -/
  sidebarWidth : Nat := 28
  /-- The width of the infoview in cells. -/
  infoWidth : Nat := 40
  /-- `none`: the own rule of the panel (`auto` in the file). -/
  panelRows : Option Nat := none
  /-- True if the sidebar is shown. `none` means the default of each shell (the GUI shows the
  sidebar, and the terminal hides it). -/
  sidebar : Option Bool := none
  /-- True if the infoview is shown. `none` means the default of each shell. -/
  infoview : Option Bool := none
  /-- True if the VS Code chrome is on when `IDEIL_CHROME` does not say (`State.chromeOn`). `none`
  means the default of each shell (on in the GUI, off in the terminal). -/
  chrome : Option Bool := none
  /-- The version of the file format. -/
  version : Nat := 1
  /-- The width of the right group of the split editor (0 means half). It is written only when it
  is set. -/
  splitWidth : Nat := 0
  /-- The frame `x y w h` of the web window, in Cocoa points. It is written only when it is set. -/
  webFrame : Option (Nat × Nat × Nat × Nat) := none
  /-- True if IDEiL rebuilds the blueprint on save (`none` means true). It is written only when it
  is set. -/
  blueprintAutoRebuild : Option Bool := none
  /-- The pane sizes of the GUI in points (`sidebarWidthPt`, `infoWidthPt`, `panelHeightPt`,
  `splitWidthPt`). They are written when they are known. The cell keys above stay for the terminal.
  The GUI writes them as the cells at the default editor font (Menlo 12). For a file without the
  point keys, IDEiL reads its cell keys. -/
  panePts : PanePts := {}
  /-- True if the inline math preview is on. `none` means the default, `mathPreviewDefault`, which
  is on. It is written only when it is different from the saved value. -/
  mathPreview : Option Bool := none
  /-- True if smooth scrolling is on. `none` means off, the default, as the
  `editor.smoothScrolling` of VS Code. It is written only when it is different from the saved
  value. -/
  smoothScrolling : Option Bool := none
  /-- True if a quit asks to save unsaved buffers, as before hot exit (`askToSaveOnQuit = on`).
  `none` means false, the default: a quit keeps them as recovery copies, and the next start restores
  them. It is written back as it was read. -/
  askToSaveOnQuit : Option Bool := none
  /-- True if the theme follows the macOS appearance (`autoDetectColorScheme`, the
  `window.autoDetectColorScheme` of VS Code). `none` means false. It is written after the first
  switch to on. -/
  autoDetectColorScheme : Option Bool := none
  /-- The theme for a dark appearance, by name (`preferredDarkColorTheme`, the
  `workbench.preferredDarkColorTheme` of VS Code). It is written when it is known. -/
  preferredDarkColorTheme : Option String := none
  /-- The theme for a light appearance, by name (`preferredLightColorTheme`). -/
  preferredLightColorTheme : Option String := none
  /-- True if the status bar is shown (`statusBarVisible`, the `workbench.statusBar.visible` of VS
  Code).
  `none` means hidden, the default of IDEiL. It is written after a toggle away from the value of
  the file. -/
  statusBarVisible : Option Bool := none
  /-- The file icons of the explorer, tabs, breadcrumbs and pickers (`fileIcons`). The values are
  `drawn`, the own icons of IDEiL (the default, `none`), or `glyph`, the Codicon glyphs in the
  colors of Seti. The `workbench.iconTheme` of VS Code selects a theme in the same way. It is
  written back as it was read. -/
  fileIcons : Option String := none
deriving Repr, BEq, Inhabited

namespace UIConfig

open Ideil.Core.KeyValue (boolStr parseBool?)

/-- The lines of the file, `version` first. Optional keys are written only when set. -/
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

/-- The text of the file. -/
def toText (c : UIConfig) : String := Ideil.Core.KeyValue.render c.toLines

/-- The lines of a config file over `base`. IDEiL skips `#` comments, blank lines, unknown keys and
bad values. -/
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

/-- The range to which IDEiL clamps `sidebarWidth` (cells, inclusive). -/
def sidebarRange : Nat × Nat := (10, 200)
/-- The range to which IDEiL clamps `infoWidth` (cells, inclusive). -/
def infoRange : Nat × Nat := (20, 300)
/-- The range to which IDEiL clamps `panelRows` (rows, inclusive). -/
def panelRange : Nat × Nat := (3, 100)

/-- Each size in its range. Without this, a hand-edited `infoWidth = 99999` hides the infoview in
each window, and makes F9 ask for a 100,016-column window. -/
def clamp (c : UIConfig) : UIConfig :=
  { c with sidebarWidth := Ideil.Core.clampTo sidebarRange c.sidebarWidth,
           infoWidth := Ideil.Core.clampTo infoRange c.infoWidth,
           panelRows := c.panelRows.map (Ideil.Core.clampTo panelRange),
           panePts := c.panePts.clamp }

end UIConfig

end Ideil.UI
