import Ideil.UI.RunCore

/-!
# Theme commands (WP3-U10a)

`State.setTheme sp` makes `sp` the theme: `themeSpec := sp`, `theme := Theme.ofSpec sp caps`
(one `Theme` for every tab and pane). The commands that change the theme also emit
`Cmd.redraw`, so both shells repaint the whole frame (`Shell.prev := none`).

`State.darkPreset` is the shell's built-in default: round 5 V2: `dark2026` (VS Code's Dark 2026)
in the GUI, `dark2026Term` on a truecolour terminal, `darkPlus` on 256 colours, `dark16` on 16;
`darkPlusPreset` is the shell's Dark+ (`darkPlusGui` / `darkPlus` / `dark16`). `initTheme caps` is what the shells call once at
launch, after `initialState` read `IDEIL_THEME` / `theme.conf` (`themeStart?`).

Commands: `colorTheme` (a quick pick of the presets, plus "Custom (theme.conf)" when the file
was read), `saveTheme` (`Cmd.io (.saveTheme spec)`, answered by `AppMsg.themeSaved`),
`resetThemeDark`, `themeLight`, `themeDark16`, `themeCustom`; round 5 V2: `themeDarkPlus`,
`themeDarkModern`, `themeLight2026`.
-/

namespace Ideil.UI

namespace State

/-- The shell's built-in default (round 5 V2: Dark 2026 in the GUI and on truecolour). -/
def darkPreset (s : State) : ThemeSpec :=
  if s.isGui then .dark2026 else if s.caps.full then .dark2026Term
  else if s.caps.has256 then .darkPlus else .dark16

/-- Round 5 V2: the shell's Dark+ (the default before V2). -/
def darkPlusPreset (s : State) : ThemeSpec :=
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
  let dplus := s.darkPlusPreset
  let listed := [dark, .darkModern, dplus, .dark16, .light, .light2026] ++ s.themeCustom?.toList
  (if listed.contains s.themeSpec then #[] else
    #[{ label := s.themeSpec.name, detail := "current", action := .none }]) ++
  -- round 5 V2: Dark 2026 (the default) first, then Dark Modern, Dark+, …, Light 2026
  #[{ label := "Dark 2026", detail := cur dark, action := .command .resetThemeDark },
    { label := "Dark Modern", detail := cur .darkModern, action := .command .themeDarkModern },
    { label := "Dark+", detail := cur dplus, action := .command .themeDarkPlus },
    { label := "Dark (16 colours)", detail := cur .dark16, action := .command .themeDark16 },
    { label := "Light+", detail := cur .light, action := .command .themeLight },
    { label := "Light 2026", detail := cur .light2026, action := .command .themeLight2026 }] ++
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

/-- F-12 (QA8-110): `AppMsg.themeRead`: apply the theme file as it is now. -/
def themeReadMsg (s : State) (spec? : Option ThemeSpec) (path : String) : State × Array Cmd :=
  match spec? with
  | some sp =>
    let (s, c) := { s with themeCustom? := some sp }.applyTheme sp
    (s, c)
  | none =>
    let s := { s with themeCustom? := none }
    if path.isEmpty then ({ s with message := "No theme file (IDEIL_THEME=off)" }, #[])
    else ({ s with message := s!"No {(System.FilePath.mk path).fileName.getD path} (Preferences: Save Theme writes one)" }, #[])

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
  | .themeDarkPlus => some (s.applyTheme s.darkPlusPreset)  -- round 5 V2
  | .themeDarkModern => some (s.applyTheme .darkModern)
  | .themeLight2026 => some (s.applyTheme .light2026)
  -- F-12 (QA8-110): the file is read again each time (an edit made outside IDEIL applies)
  | .themeCustom => some (s, #[.io .readThemeFile])
  | _ => none

end RunTheme

end Ideil.UI
