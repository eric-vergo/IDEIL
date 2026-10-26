import Ideil.UI.RunCore

/-!
# Theme commands (WP3-U10a)

`State.setTheme sp` makes `sp` the theme: `themeSpec := sp`, `theme := Theme.ofSpec sp caps`
(one `Theme` for every tab and pane). The commands that change the theme also emit
`Cmd.redraw`, so both shells repaint the whole frame (`Shell.prev := none`).

`State.darkPreset` is the shell's built-in Dark+: `darkPlusGui` in the GUI, `dark16` on a
16-colour terminal, `darkPlus` otherwise. `initTheme caps` is what the shells call once at
launch, after `initialState` read `IDEIL_THEME` / `theme.conf` (`themeStart?`).

Commands: `colorTheme` (a quick pick of the presets, plus "Custom (theme.conf)" when the file
was read), `saveTheme` (`Cmd.io (.saveTheme spec)`, answered by `AppMsg.themeSaved`),
`resetThemeDark`, `themeLight`, `themeDark16`, `themeCustom`.
-/

namespace Ideil.UI

namespace State

/-- The shell's built-in Dark+. -/
def darkPreset (s : State) : ThemeSpec :=
  if s.isGui then .darkPlusGui else if s.caps.has256 then .darkPlus else .dark16

/-- Make `sp` the theme of every tab and pane. -/
def setTheme (s : State) (sp : ThemeSpec) : State :=
  { s with themeSpec := sp, theme := Theme.ofSpec sp s.caps }

/-- At launch: the shell's colour depth, then the start theme (`themeStart?`, else
`darkPreset`). -/
def initTheme (s : State) (caps : Ideil.Term.Ansi.Caps) : State :=
  let s := { s with caps }
  s.setTheme (s.themeStart?.getD s.darkPreset)

/-- `setTheme` from a command: a message and a full repaint. -/
def applyTheme (s : State) (sp : ThemeSpec) : State × Array Cmd :=
  ({ s.setTheme sp with message := s!"Color theme: {sp.name}" }, #[.redraw])

/-- The Color Theme list: one item per preset (and the file's spec), the current one marked. -/
def themePickItems (s : State) : Array PickItem :=
  let cur (sp : ThemeSpec) := if sp == s.themeSpec then "current" else ""
  let dark := s.darkPreset
  -- F-4 (QA6-412): an edited theme (no preset, not the file) is listed first, as current
  let listed := [dark, .dark16, .light] ++ s.themeCustom?.toList
  (if listed.contains s.themeSpec then #[] else
    #[{ label := s.themeSpec.name, detail := "current", action := .none }]) ++
  #[{ label := "Dark+", detail := cur dark, action := .command .resetThemeDark },
    { label := "Dark (16 colours)", detail := cur .dark16, action := .command .themeDark16 },
    { label := "Light+", detail := cur .light, action := .command .themeLight }] ++
  (match s.themeCustom? with
   | some sp => #[{ label := "Custom (theme.conf)", detail := cur sp, action := .command .themeCustom }]
   | none => #[]) ++
  #[{ label := "Edit theme…", detail := "Color Theme Editor", action := .command .openThemeEditor }]  -- WP3-U10b

def openThemePick (s : State) : State :=
  let q := ({ mode := .symbols, symbols := s.themePickItems, gui := s.isGui,
              titleOverride? := some "Color Theme (Enter applies, Esc closes)" } : QuickPickState).refresh
  -- F-4 (QA6-412): the cursor starts on the theme in use
  let q := { q with sel := (q.filtered.findIdx? fun (i, _) => (q.items[i]?.map (·.detail)) == some "current").getD 0 }
  { s with overlay := some (.quickPick q) }

/-- `AppMsg.themeSaved`. -/
def themeSavedMsg (s : State) (ok : Bool) (path : String := "theme.conf") : State × Array Cmd :=
  if ok then
    ({ s with themeCustom? := some s.themeSpec, message := s!"Theme saved to {path}" }, #[])
  else if path.isEmpty then
    ({ s with message := "Theme not saved (no theme file: IDEIL_THEME=off)" }, #[])
  else ({ s with message := s!"Theme not saved: could not write {path}" }, #[])

end State

namespace RunTheme

/-- U10a's commands; `none` for the rest. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .colorTheme => some (s.openThemePick, #[])
  | .saveTheme => some ({ s with message := "Saving theme…" }, #[.io (.saveTheme s.themeSpec)])
  | .resetThemeDark => some (s.applyTheme s.darkPreset)
  | .themeLight => some (s.applyTheme .light)
  | .themeDark16 => some (s.applyTheme .dark16)
  | .themeCustom =>
    some (match s.themeCustom? with
      | some sp => s.applyTheme sp
      | none => ({ s with message := "No theme.conf (Preferences: Save Theme writes one)" }, #[]))
  | _ => none

end RunTheme

end Ideil.UI
