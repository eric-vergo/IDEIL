import Ideil.UI.RunMenu
import Ideil.UI.RunPick

/-!
# Boundaries, command bar, UI config (WP3-U9)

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

/-- Default sizes a double click on a border restores. -/
def defaultSidebarWidth : Nat := 28
def defaultInfoWidth : Nat := 40

/-- The config the state would save. -/
def uiConfig (s : State) : UIConfig :=
  let (sp, pts) := s.savedPanes  -- round 5 V5
  { s.configSaved with
    sidebarWidth := sp.sidebarWidth, infoWidth := sp.infoWidth,
    panelRows := sp.panelRows, sidebar := some s.prefs.sidebar,
    panePts := pts,
    -- F-4 (QA6-408): an infoview that opened by itself keeps the saved choice
    infoview := if s.infoAuto && s.prefs.infoview then s.configSaved.infoview else some s.prefs.infoview,
    splitWidth := sp.splitWidth,  -- round 4 C4
    webFrame := s.web.frame?,  -- round 4 B3 (kept as read; round 5 B8 has no web window)
    -- round 5 B9: written once toggled away from what the file said (default on)
    blueprintAutoRebuild := if s.bpAuto.enabled == s.configSaved.blueprintAutoRebuild.getD true
      then s.configSaved.blueprintAutoRebuild else some s.bpAuto.enabled,
    -- math preview: written once toggled away from what the file said (default on)
    -- round 6 M2: `IDEIL_MATH_PREVIEW` is for the run: the stored value stays
    mathPreview := if s.mathOverride || s.mathPreview == s.configSaved.mathPreview.getD mathPreviewDefault
      then s.configSaved.mathPreview else some s.mathPreview }

/-- Start from a config read at launch (`none`: `IDEIL_CONFIG=off`, nothing is saved;
`some none`: no file yet). -/
def withConfig (s : State) (cfg? : Option (Option UIConfig)) : State :=
  match cfg? with
  | none => s
  | some none => { s with configOn := true, configSaved := {} }  -- each shell keeps its pane defaults
  | some (some raw) =>
    -- F-4 (QA6-406): out-of-range values are clamped; `configSaved` keeps what the file said, so
    -- a clamped value is written back by the next debounced save
    let c := raw.clamp
    let s := { s with prefs := { s.prefs with
      sidebarWidth := max Layout.minSidebarWidth c.sidebarWidth,
      infoWidth := max Layout.minInfoWidth c.infoWidth, panelRows := c.panelRows,
      sidebar := c.sidebar.getD s.prefs.sidebar, infoview := c.infoview.getD s.prefs.infoview,
      splitWidth := c.splitWidth,  -- round 4 C4
      -- round 5 V5: the points when the file has them (`syncPanePts` checks them against the cells)
      sidebarPt := c.panePts.sidebar.getD 0, infoPt := c.panePts.info.getD 0,
      panelPt := c.panePts.panel.getD 0, splitPt := c.panePts.split.getD 0 } }
    { s with configOn := true, configSaved := raw, web := { s.web with frame? := raw.webFrame },  -- B3
             bpAuto := { s.bpAuto with enabled := raw.blueprintAutoRebuild.getD true },  -- round 5 B9
             mathPreview := raw.mathPreview.getD mathPreviewDefault }

/-- `(commandBar, commandBarMinCols)` for `IDEIL_COMMAND_BAR` (`on`/`off` override) and the
shell: on in the GUI; in the terminal on in windows of 100 columns or more (round 4 M3,
`docs/decisions/WP4-M3-command-bar-default.md`; before M3 the terminal needed `IDEIL_CHROME=on`
too, which no longer matters here). -/
def barPrefs (bar _chrome : Option String) (gui : Bool) : Bool × Nat :=
  match bar with
  | some "on" => (true, 0)
  | some "off" => (false, 0)
  | _ => if gui then (true, 0) else (true, 100)

def withBar (s : State) (bar chrome : Option String) : State :=
  let (on, n) := barPrefs bar chrome s.isGui
  { s with prefs := { s.prefs with commandBar := on, commandBarMinCols := n } }

/-- WP3-U8: whether the VS Code chrome is on: `IDEIL_CHROME=on|off` forces it, else the UI
config's `chrome`, else the shell (on in the GUI, off in the terminal). -/
def chromeOn (env : Option String) (cfg : Option Bool) (gui : Bool) : Bool :=
  match env with
  | some "on" => true
  | some "off" => false
  | _ => cfg.getD gui

/-- WP3-U8: `prefs.chrome` from `chromeOn` (every part on or off). -/
def withChrome (s : State) (env : Option String) : State :=
  { s with prefs := { s.prefs with chrome := ChromePrefs.all (chromeOn env s.configSaved.chrome s.isGui) } }

/-- Milliseconds between the last change and the save. -/
def configDebounceMs : Nat := 2000

/-- The debounced save of the UI config: a changed config is remembered with the time it was
first seen in that shape; once it stayed so for `configDebounceMs` (or the app quits) it is
saved. -/
def configKick (s : State) (quitting : Bool := false) : State × Array Cmd :=
  if !s.configOn then (s, #[]) else
  let cfg := s.uiConfig
  if cfg == s.configSaved then
    (if s.configPending?.isSome then { s with configPending? := none } else s, #[])
  else
  let save : State × Array Cmd := ({ s with configSaved := cfg, configPending? := none }, #[.io (.saveConfig cfg)])
  if quitting then save else
  match s.configPending? with
  | some (c, t) => if c == cfg then (if s.nowMs ≥ t + configDebounceMs then save else (s, #[]))
      else ({ s with configPending? := some (cfg, s.nowMs) }, #[])
  | none => ({ s with configPending? := some (cfg, s.nowMs) }, #[])

/-- `AppMsg.configSaved`: quiet when it worked. -/
def configSavedMsg (s : State) (ok : Bool) (path : String := "~/.config/ideil/config") : State × Array Cmd :=
  if ok then (s, #[]) else ({ s with message := s!"Could not write the UI config ({path})" }, #[])

/-- A drag on a border is in progress. -/
def resizing (s : State) : Bool :=
  match s.drag with
  | some .sidebarBorder | some .infoBorder | some .panelHeader => true
  | _ => false

/-- Presses on the borders (wide in the GUI), double-click resets, and the motion / release of
a resize drag; `none`: the usual handling. The terminal's body selection (F-1) never starts
here: only the header row and the two border columns do. -/
def boundaryMouse (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  if s.mode != .normal || s.overlay.isSome then none else
  match m.kind with
  | .drag | .release => if s.resizing then some (s.mouseEvent m) else none
  | .press =>
    if m.button != .left || m.mods.ctrl || m.mods.shift then none else
    let reset (p : LayoutPrefs) : State × Array Cmd := ({ s with prefs := p, drag := none }.ensureVisible, #[.redraw])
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

/-- WP3-U9: a left press on the command bar (`run` is `Command.run`); `none` elsewhere. With the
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
    -- F-4 (QA6-405): a glyph of a pane that is on but collapsed for lack of room says so and
    -- leaves the preference alone
    let tight (m : String) : State × Array Cmd := ({ s with message := m }, #[])
    some <| match h with
      | .back => run .back s
      | .forward => run .forward s
      | .centre => run .quickOpen s
      | .menu => (s.openMenuBar m.col m.row, #[])  -- round 4 M3: the `≡` menu
      | .sidebar =>
        if s.prefs.sidebar && l.sidebar.isEmpty then
          tight s!"Sidebar hidden: it needs a window at least {Layout.sidebarMinCols} columns wide with room for the editor (now {s.cols})"
        else run .toggleSidebar s
      | .infoview =>
        if s.prefs.infoview && l.infoview.isEmpty then
          tight (if s.cur.kind == .themeEditor then "The infoview is hidden on the Color Theme tab"
            else if s.cur.kind == .welcome then "The infoview is hidden on the Welcome tab"  -- WP4-W1
            else if s.cur.kind.isDiff then "The infoview is hidden on diff tabs"  -- F (QA6-511)
            else s!"Infoview hidden: it needs a window at least {s.goalsMinCols} columns wide (now {s.cols})")
        else run .toggleInfoview s
      | .panel =>
        if s.build.visible && l.panel.isEmpty then
          tight s!"Panel hidden: it needs a window at least 12 rows high (now {s.rows})"
        else if s.build.visible then s.hidePanel else run .problems s

end RunCore

end Ideil.UI
