import Ideil.UI.RunMenu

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
  { s.configSaved with
    sidebarWidth := s.prefs.sidebarWidth, infoWidth := s.prefs.infoWidth,
    panelRows := s.prefs.panelRows, sidebar := some s.prefs.sidebar,
    infoview := some s.prefs.infoview }

/-- Start from a config read at launch (`none`: `IDEIL_CONFIG=off`, nothing is saved;
`some none`: no file yet). -/
def withConfig (s : State) (cfg? : Option (Option UIConfig)) : State :=
  match cfg? with
  | none => s
  | some none => { s with configOn := true, configSaved := {} }  -- each shell keeps its pane defaults
  | some (some c) =>
    let s := { s with prefs := { s.prefs with
      sidebarWidth := max Layout.minSidebarWidth c.sidebarWidth,
      infoWidth := max Layout.minInfoWidth c.infoWidth, panelRows := c.panelRows,
      sidebar := c.sidebar.getD s.prefs.sidebar, infoview := c.infoview.getD s.prefs.infoview } }
    { s with configOn := true, configSaved := c }

/-- `(commandBar, commandBarMinCols)` for `IDEIL_COMMAND_BAR` (`on`/`off` override),
`IDEIL_CHROME` and the shell: on in the GUI; in the terminal only with `IDEIL_CHROME=on`, in
windows of 100 columns or more. -/
def barPrefs (bar chrome : Option String) (gui : Bool) : Bool × Nat :=
  match bar with
  | some "on" => (true, 0)
  | some "off" => (false, 0)
  | _ => if gui then (true, 0) else if chrome == some "on" then (true, 100) else (false, 0)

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
def configSavedMsg (s : State) (ok : Bool) : State × Array Cmd :=
  if ok then (s, #[]) else ({ s with message := "Could not write the UI config (~/.config/ideil/config)" }, #[])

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
    some <| match h with
      | .back => run .back s
      | .forward => run .forward s
      | .centre => run .quickOpen s
      | .sidebar => run .toggleSidebar s
      | .infoview => run .toggleInfoview s
      | .panel => if s.build.visible then s.hidePanel else run .problems s

end RunCore

end Ideil.UI
