/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunMenu
import Ideil.UI.RunPick
import Ideil.UI.Debounce

/-!
# Boundaries, command bar, UI config

* **Borders**: a left press on the sidebar's or the infoview's border starts a resize drag
  (`State.hitAt`: in the GUI the hit takes a cell more on each side, `Layout.hit … wide`); the
  motion and the release go to `mouseEvent`'s drag handling, which also serves the panel
  header. A double click on a border (or the panel header) resets that size: sidebar 28,
  infoview 40, panel rows the panel's own rule. Keyboard resizing is unchanged.
* **Command bar** (`RunCore.commandBarMouse`): `◀` / `▶` go back / forward, the centre box opens
  quick open, the glyphs toggle the sidebar, the panel and the infoview.
* **UI config** (`~/.config/ideil/config`, `Ideil/Project/Config.lean`): `State.uiConfig` is
  what would be saved; `configKick` (after every event, `State.update`) sends
  `Cmd.io (.saveConfig cfg)` 2 s after the last change (at once when the app quits).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

/-- The sidebar width a double click on its border restores (columns). -/
def defaultSidebarWidth : Nat := 28
/-- The infoview width a double click on its border restores (columns). -/
def defaultInfoWidth : Nat := 40

/-- The config the state would save. -/
def uiConfig (s : State) : UIConfig :=
  let (sp, pts) := s.savedPanes
  { s.configSaved with
    sidebarWidth := sp.sidebarWidth, infoWidth := sp.infoWidth,
    panelRows := sp.panelRows, sidebar := some s.prefs.sidebar,
    panePts := pts,
    -- an infoview that opened by itself keeps the saved choice
    infoview := if s.infoAuto && s.prefs.infoview then
      s.configSaved.infoview else some s.prefs.infoview,
    splitWidth := sp.splitWidth,
    webFrame := s.web.frame?,  -- written back as it was read
    -- written once toggled away from what the file said (default on)
    blueprintAutoRebuild := if s.bpAuto.enabled == s.configSaved.blueprintAutoRebuild.getD true
      then s.configSaved.blueprintAutoRebuild else some s.bpAuto.enabled,
    -- math preview: written once toggled away from what the file said (default on)
    -- `IDEIL_MATH_PREVIEW` is for the run: the stored value stays
    mathPreview :=
      if s.mathOverride || s.mathPreview == s.configSaved.mathPreview.getD mathPreviewDefault
      then s.configSaved.mathPreview else some s.mathPreview
    -- smooth scrolling: written once toggled away from what the file said (default off)
    smoothScrolling := if s.smoothScroll == s.configSaved.smoothScrolling.getD false
      then s.configSaved.smoothScrolling else some s.smoothScroll
    -- the status bar: written once toggled away from what the launch began with (the file's
    -- value, else the default)
    statusBarVisible := if s.prefs.statusBar == s.statusBarStart
      then s.configSaved.statusBarVisible else some s.prefs.statusBar
    -- following the macOS appearance: written once switched away from the file's value (default
    -- off), with the theme for each appearance once known by a name (`ThemeFollow.choiceName?`)
    autoDetectColorScheme :=
      if s.themeFollow.on == s.configSaved.autoDetectColorScheme.getD false
      then s.configSaved.autoDetectColorScheme else some s.themeFollow.on
    preferredDarkColorTheme :=
      (ThemeFollow.choiceName? s.themeFollow.dark .dark s.themeCustom?).orElse
        fun _ => s.configSaved.preferredDarkColorTheme
    preferredLightColorTheme :=
      (ThemeFollow.choiceName? s.themeFollow.light .light s.themeCustom?).orElse
        fun _ => s.configSaved.preferredLightColorTheme }

/-- Following the macOS appearance at launch: the theme file's own (`#@ follow = on`, a pair)
when it follows, else the config's switch with the remembered theme for each appearance (a name
that stands for no theme keeps the default, Dark 2026 or Light 2026). -/
def followOfConfig (s : State) (c : UIConfig) : ThemeFollow :=
  if s.themeFollow.on then s.themeFollow else
  let pick (n? : Option String) (d : ThemeChoice) : ThemeChoice :=
    (n?.bind (ThemeFollow.choiceOfName? · s.themeCustom?)).getD d
  { on := c.autoDetectColorScheme.getD false,
    dark := pick c.preferredDarkColorTheme s.themeFollow.dark,
    light := pick c.preferredLightColorTheme s.themeFollow.light }

/-- Start from a config read at launch (`none`: `IDEIL_CONFIG=off`, nothing is saved;
`some none`: no file yet). -/
def withConfig (s : State) (cfg? : Option (Option UIConfig)) : State :=
  match cfg? with
  | none => s
  -- each shell keeps its pane defaults
  | some none => { s with configOn := true, configSaved := {} }
  | some (some raw) =>
    -- out-of-range values are clamped; `configSaved` keeps what the file said, so
    -- a clamped value is written back by the next debounced save
    let c := raw.clamp
    let s := { s with prefs := { s.prefs with
      sidebarWidth := max Layout.minSidebarWidth c.sidebarWidth,
      infoWidth := max Layout.minInfoWidth c.infoWidth, panelRows := c.panelRows,
      sidebar := c.sidebar.getD s.prefs.sidebar, infoview := c.infoview.getD s.prefs.infoview,
      splitWidth := c.splitWidth,
      -- the points when the file has them (`syncPanePts` checks them against the cells)
      sidebarPt := c.panePts.sidebar.getD 0, infoPt := c.panePts.info.getD 0,
      panelPt := c.panePts.panel.getD 0, splitPt := c.panePts.split.getD 0 } }
    { s with configOn := true, configSaved := raw, web := { s.web with frame? := raw.webFrame },
             bpAuto := { s.bpAuto with enabled := raw.blueprintAutoRebuild.getD true },
             mathPreview := raw.mathPreview.getD mathPreviewDefault,
             smoothScroll := raw.smoothScrolling.getD false,
             themeFollow := s.followOfConfig raw }

/-- Whether the status bar shows at launch: the settings file's `statusBarVisible`, else the
default `dflt` (`none`, the product: hidden; the test build's `IDEIL_STATUS_BAR=on|off` hook, which
the suites set to `on`). -/
def statusBarAtLaunch (cfg : Option Bool) (dflt : Option String) : Bool :=
  cfg.getD (dflt == some "on")

/-- `s` with the status bar as it shows at launch (`statusBarAtLaunch`), remembered as the value
`uiConfig` compares with. -/
def withStatusBar (s : State) (dflt : Option String) : State :=
  let on := statusBarAtLaunch s.configSaved.statusBarVisible dflt
  { s with prefs := { s.prefs with statusBar := on }, statusBarStart := on }

/-- `(commandBar, commandBarMinCols)` for `IDEIL_COMMAND_BAR` (`on`/`off` override) and the
shell: on in the GUI; in the terminal on in windows of 100 columns or more (whatever
`IDEIL_CHROME` says). -/
def barPrefs (bar : Option String) (gui : Bool) : Bool × Nat :=
  match bar with
  | some "on" => (true, 0)
  | some "off" => (false, 0)
  | _ => if gui then (true, 0) else (true, 100)

/-- `s` with the command bar preferences of `barPrefs`. -/
def withBar (s : State) (bar : Option String) : State :=
  let (on, n) := barPrefs bar s.isGui
  { s with prefs := { s.prefs with commandBar := on, commandBarMinCols := n } }

/-- Whether the VS Code chrome is on: `IDEIL_CHROME=on|off` forces it, else the UI
config's `chrome`, else the shell (on in the GUI, off in the terminal). -/
def chromeOn (env : Option String) (cfg : Option Bool) (gui : Bool) : Bool :=
  match env with
  | some "on" => true
  | some "off" => false
  | _ => cfg.getD gui

/-- `prefs.chrome` from `chromeOn` (every part on or off). -/
def withChrome (s : State) (env : Option String) : State :=
  { s with prefs :=
             { s.prefs with chrome := ChromePrefs.all
                              (chromeOn env s.configSaved.chrome s.isGui) } }

/-- The settings of `c` a user switches (the side bar, the infoview, the blueprint's automatic
rebuild, the math preview, smooth scrolling, following the macOS appearance, the status bar),
without the pane
sizes, which follow the window. -/
def switched (c : UIConfig) : List (Option Bool) :=
  [c.sidebar, c.infoview, c.blueprintAutoRebuild, c.mathPreview, c.smoothScrolling,
    c.autoDetectColorScheme, c.statusBarVisible]

/-- Milliseconds between the last change and the save. -/
def configDebounceMs : Nat := 2000

/-- The debounced save of the UI config: a changed config is remembered with the time it was
first seen in that shape; once it stayed so for `configDebounceMs` (or the app quits) it is
saved. With no config file because there is no settings folder, the first change says once
that settings are kept only until IDEiL quits. -/
def configKick (s : State) (quitting : Bool := false) : State × Array Cmd :=
  if !s.configOn then
    -- no settings folder: the first change of a setting says, once, that it lasts for this run
    -- (the settings the user switches; pane sizes also follow the window, so they do not count)
    if s.settingsNote.isEmpty || s.settingsSaid.contains "Settings are" then (s, #[]) else
    let cfg := s.uiConfig
    match s.settingsBase? with
    | none => ({ s with settingsBase? := some cfg }, #[])
    | some b =>
      if switched b == switched cfg then (s, #[]) else
      match s.noSettingsNote "Settings are" with
      | some (m, s) => (s.withMessage m, #[])
      | none => (s, #[])
  else
  let cfg := s.uiConfig
  match Debounce.decide (cfg == s.configSaved) s.configPending? cfg s.nowMs configDebounceMs
    quitting with
  | .idle => (s, #[])
  | .clearPending => ({ s with configPending? := none }, #[])
  | .wait p => ({ s with configPending? := some p }, #[])
  | .save => ({ s with configSaved := cfg, configPending? := none }, #[.io (.saveConfig cfg)])

/-- `AppMsg.configSaved`: quiet when it worked. -/
def configSavedMsg (s : State) (ok : Bool) (path : String := "~/.config/ideil/config") :
    State × Array Cmd :=
  if ok then (s, #[]) else
  -- no file: no settings folder (said once), or the config switched off (`IDEIL_CONFIG=off`)
  if path.isEmpty then
    match s.noSettingsNote "Settings are" with
    | some (m, s) => s.say m
    | none => (s, #[])
  else s.say s!"Could not write the UI config ({path})"

/-- A drag on a border is in progress. -/
def resizing (s : State) : Bool :=
  match s.drag with
  | some .sidebarBorder | some .infoBorder | some .panelHeader => true
  | _ => false

/-- Presses on the borders (wide in the GUI), double-click resets, and the motion / release of
a resize drag; `none`: the usual handling. The terminal panel's body selection never starts
here: only the header row and the two border columns do. -/
def boundaryMouse (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  if s.mode != .normal || s.overlay.isSome then none else
  match m.kind with
  | .drag | .release => if s.resizing then some (s.mouseEvent m) else none
  | .press =>
    if m.button != .left || m.mods.ctrl || m.mods.shift then none else
    let reset (p : LayoutPrefs) : State × Array Cmd :=
      ({ s with prefs := p, drag := none }.clampScroll, #[.redraw])
    match s.hitAt m.col m.row with
    | some .sidebarBorder =>
      some (if m.clicks ≥ 2 then reset { s.prefs with sidebarWidth := defaultSidebarWidth }
        else ({ s with drag := some .sidebarBorder }, #[]))
    | some .infoBorder =>
      some (if m.clicks ≥ 2 then reset { s.prefs with infoWidth := defaultInfoWidth }
        else ({ s with drag := some .infoBorder }, #[]))
    | some .panelHeader =>
      if m.clicks == 2 then some (reset { s.prefs with panelRows := none }) else none
    | _ => none
  | _ => none

end State

namespace RunCore

/-- A left press on the command bar (`run` is `Command.run`); `none` elsewhere. With the
quick pick open in the bar a press on the centre box keeps it; elsewhere on the bar it closes
first. -/
def commandBarMouse (run : Command → State → State × Array Cmd) (s : State) (m : Mouse) :
    Option (State × Array Cmd) :=
  if s.mode != .normal || m.kind != .press || m.button != .left then none else
  let l := layout s
  let pick := match s.overlay with | some (.quickPick _) => true | _ => false
  if !(s.overlay.isNone || pick) then none else
  match l.barHit? m.col m.row with
  | none => if l.commandBar.contains m.col m.row then some (s, #[]) else none
  | some h =>
    if pick && h == .centre then some (s, #[]) else
    let s := { s with overlay := none }
    -- a glyph of a pane that is on but collapsed for lack of room says so and
    -- leaves the preference alone
    let tight (m : String) : State × Array Cmd := s.say m
    some <| match h with
      | .back => run .back s
      | .forward => run .forward s
      | .centre => run .quickOpen s
      | .menu => (s.openMenuBar m.col m.row, #[])  -- the `≡` menu
      | .sidebar =>
        if s.prefs.sidebar && l.sidebar.isEmpty then
          tight
            s!"Sidebar hidden: it needs a window at least {Layout.sidebarMinCols} columns \
              wide with room for the editor (now {s.cols})"
        else run .toggleSidebar s
      | .infoview =>
        if s.prefs.infoview && l.infoview.isEmpty then
          tight (if s.cur.kind == .themeEditor then "The infoview is hidden on the Color Theme tab"
            else if s.cur.kind == .welcome then "The infoview is hidden on the Welcome tab"
            else if s.cur.kind.isDiff then "The infoview is hidden on diff tabs"
            else
              s!"Infoview hidden: it needs a window at least {s.goalsMinCols} columns \
                wide (now {s.cols})")
        else run .toggleInfoview s
      | .panel =>
        if s.build.visible && l.panel.isEmpty then
          tight s!"Panel hidden: it needs a window at least 12 rows high (now {s.rows})"
        else if s.build.visible then s.hidePanel else run .problems s

end RunCore

end Ideil.UI
