/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunCore
import Ideil.UI.ThemeRecipe
import Ideil.UI.ThemePreview.Cache

/-!
# Theme commands

`State.setTheme sp` makes `sp` the theme: `themeSpec := sp`, `theme := Theme.ofSpec sp caps`
(one `Theme` for every tab and pane). The commands that change the theme also emit
`Cmd.redraw`, so both shells repaint the whole frame (`Shell.prev := none`).

`State.darkPreset` is the shell's built-in default: `dark2026` (VS Code's Dark 2026) in the GUI,
`dark2026Term` on a truecolour terminal, `darkPlus` on 256 colours, `dark16` on 16;
`darkPlusPreset` is the shell's Dark+ (`darkPlusGui` / `darkPlus` / `dark16`). `initTheme caps` is
what the shells call once at launch, after `initialState` read `IDEIL_THEME` / `theme.conf`
(`themeStart?`).

Commands: `colorTheme` (a quick pick of the presets, plus "Custom (theme.conf)" when the file
was read), `saveTheme` (with a designer tab's recipe for the theme in use `Cmd.io (.saveThemeHome
spec r)`, as the designer's Save, else `Cmd.io (.saveTheme spec)`, which writes the recipe the
designer would open with; answered by `AppMsg.themeSaved`),
`resetThemeDark`, `themeLight`, `themeDark16`, `themeCustom`, `themeDarkPlus`, `themeDarkModern`,
`themeLight2026`, and IDEiL's own presets `themeIdeilDark`, `themeIdeilLight` (derived from
`ThemeRecipe.ideil`, listed after VS Code's). In the GUI the pick ends with "Follow macOS
appearance" (`themeFollowMac`, `State.followMacCmd`); while it is on, the pick's title names the
present appearance and a theme picked becomes the theme for it (`applyTheme`, as VS Code).
-/

namespace Ideil.UI

namespace State

/-- The shell's built-in default theme: Dark 2026 in the GUI and on a truecolour terminal, Dark+
on 256 colours, the 16-colour dark theme otherwise. -/
def darkPreset (s : State) : ThemeSpec :=
  if s.isGui then .dark2026 else if s.caps.full then .dark2026Term
  else if s.caps.has256 then .darkPlus else .dark16

/-- The shell's Dark+: the GUI's variant, the 256-colour one, or the 16-colour dark theme. -/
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

/-- The mode of the system's appearance while following it: the appearance last read, else the
theme's own mode. -/
def followMode (s : State) : ThemeRules.ThemeMode :=
  match s.sysLight? with
  | some light => if light then .light else .dark
  | none => ThemeRecipe.modeOfSpec s.themeSpec

/-- `setTheme` from a command (a theme picked by hand): a message and a full repaint. While the
theme follows the macOS appearance the theme becomes the one for the present appearance (as VS
Code's theme pick sets `workbench.preferredDarkColorTheme` or `…LightColorTheme` while
`window.autoDetectColorScheme` is on). -/
def applyTheme (s : State) (sp : ThemeSpec) : State × Array Cmd :=
  let s := if s.themeFollow.on then
    { s with themeFollow := s.themeFollow.set s.followMode (.spec sp) } else s
  ({ s.setTheme sp with message := s!"Color theme: {sp.name}" }, #[.redraw])

/-- The Color Theme list: one item per preset (and the file's spec), the current one marked. -/
def themePickItems (s : State) : Array PickItem :=
  let cur (sp : ThemeSpec) := if sp == s.themeSpec then "current" else ""
  let dark := s.darkPreset
  -- an edited theme (no preset, not the file) is listed first, as current
  let dplus := s.darkPlusPreset
  let listed := [dark, .darkModern, dplus, .dark16, .light, .light2026, .ideilDark, .ideilLight] ++
    s.themeCustom?.toList
  (if listed.contains s.themeSpec then #[] else
    #[{ label := s.themeSpec.name, detail := "current", action := .none }]) ++
  -- Dark 2026 (the default) first, then Dark Modern, Dark+, …, Light 2026
  #[{ label := "Dark 2026", detail := cur dark, action := .command .resetThemeDark },
    { label := "Dark Modern", detail := cur .darkModern, action := .command .themeDarkModern },
    { label := "Dark+", detail := cur dplus, action := .command .themeDarkPlus },
    { label := "Dark (16 colours)", detail := cur .dark16, action := .command .themeDark16 },
    { label := "Light+", detail := cur .light, action := .command .themeLight },
    { label := "Light 2026", detail := cur .light2026, action := .command .themeLight2026 },
    { label := "IDEiL Dark", detail := cur .ideilDark, action := .command .themeIdeilDark },
    { label := "IDEiL Light", detail := cur .ideilLight, action := .command .themeIdeilLight }] ++
  (match s.themeCustom? with
   | some sp =>
     #[{ label := "Custom (theme.conf)", detail := cur sp, action := .command .themeCustom }]
   | none => #[]) ++
  #[{ label := "Edit theme…", detail := "Color Theme Editor",
      action := .command .openThemeEditor }] ++
  (if s.isGui then
    #[{ label := "Follow macOS appearance", detail := if s.themeFollow.on then "on" else "off",
        action := .command .themeFollowMac }] else #[])

/-- `s` with the Color Theme pick open, its selection on the theme in use. -/
def openThemePick (s : State) : State :=
  let q := ({ mode := .symbols, symbols := s.themePickItems, gui := s.isGui,
              titleOverride? := some (if s.themeFollow.on then
                s!"Color Theme for the macOS {s.followMode.key} appearance \
                  (Enter applies, Esc closes)"
                else "Color Theme (Enter applies, Esc closes)") } :
                QuickPickState).refresh
  -- the selection starts on the theme in use
  let q :=
    { q with sel :=
               (q.filtered.findIdx? fun (i, _) => (q.items[i]?.map (·.detail)) ==
                 some "current").getD 0 }
  { s with overlay := some (.quickPick q) }

/-- `AppMsg.themeRead`: apply the theme file as it is now, or say there is none. -/
def themeReadMsg (s : State) (spec? : Option ThemeSpec) (path : String) : State × Array Cmd :=
  match spec? with
  | some sp =>
    let (s, c) := { s with themeCustom? := some sp }.applyTheme sp
    (s, c)
  | none =>
    let s := { s with themeCustom? := none }
    if path.isEmpty then s.say "No theme file (IDEIL_THEME=off)"
    else
      s.say
        s!"No {(System.FilePath.mk path).fileName.getD path} (Preferences: Save Theme writes one)"

/-- A message about the theme: on the theme designer's hint row while it is the active tab (the
designer raises no toast), else on the message line. -/
def themeSay (s : State) (m : String) : State :=
  if s.cur.kind == .themeEditor then
    s.modifyDoc fun d => { d with themeEd := { d.themeEd with hint := m } }
  else s.withMessage m

/-- `AppMsg.themeSaved`: the saved theme becomes the Custom entry, or the status line says why
nothing was written. -/
def themeSavedMsg (s : State) (ok : Bool) (path : String := "theme.conf") : State × Array Cmd :=
  if ok then
    ({ s with themeCustom? := some s.themeSpec }.themeSay s!"Theme saved to {path}", #[])
  else if path.isEmpty then
    if s.settingsNote.isEmpty then
      (s.themeSay "Theme not saved (no theme file: IDEIL_THEME=off)", #[])
    else (s.themeSay s!"Theme not saved: no settings folder ({s.settingsNote})", #[])
  else (s.themeSay s!"Theme not saved: could not write {path}", #[])

/-- The recipe a theme designer tab holds for the theme in use, ready to save (`none`: no designer
tab has one, or it is still being prepared). -/
def designerRecipe? (s : State) : Option ThemeRecipe :=
  let key := ThemePreview.specHash s.themeSpec
  s.allDocs.findSome? fun d =>
    if d.kind == .themeEditor && d.themeEd.recipeFor == key && d.themeEd.env?.isSome then
      d.themeEd.recipe?
    else none

end State

namespace RunTheme

/-- Color Theme…, Save Theme and the preset commands; `none` for the rest. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .colorTheme => some (s.openThemePick, #[])
  | .saveTheme =>
    -- a designer tab's recipe for the theme in use is saved with it, as the designer's Save does;
    -- without one the job writes the recipe the designer would open with
    match s.designerRecipe? with
    | some r => some (s.withMessage "Saving theme…", #[.io (.saveThemeHome s.themeSpec (some r))])
    | none => some (s.withMessage "Saving theme…", #[.io (.saveTheme s.themeSpec)])
  | .resetThemeDark => some (s.applyTheme s.darkPreset)
  | .themeLight => some (s.applyTheme .light)
  | .themeDark16 => some (s.applyTheme .dark16)
  | .themeDarkPlus => some (s.applyTheme s.darkPlusPreset)
  | .themeDarkModern => some (s.applyTheme .darkModern)
  | .themeLight2026 => some (s.applyTheme .light2026)
  | .themeIdeilDark => some (s.applyTheme .ideilDark)
  | .themeIdeilLight => some (s.applyTheme .ideilLight)
  -- the file is read again each time (an edit made outside IDEiL applies)
  | .themeCustom => some (s, #[.io .readThemeFile])
  | _ => none

end RunTheme

end Ideil.UI
