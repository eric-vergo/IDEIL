/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Fixtures

/-!
# Following the macOS appearance across launches

Run from the stub suite. Preferences: Follow macOS Appearance, once switched on, is kept in the
UI config as VS Code keeps `window.autoDetectColorScheme`, with the theme for each appearance
(`preferredDarkColorTheme`, `preferredLightColorTheme`), so the next launch follows again with
the same pair (`State.uiConfig`, `State.withConfig`, `State.followOfConfig`,
`ThemeFollow.choiceName?`):

1. **The file**: the three keys are written and read back; a name too long or empty is not read.
2. **Switched on**: the config the state would save says on, with the pair it follows; a theme
   picked by hand while following becomes the remembered theme for that appearance; switched off,
   the switch says off and the pair stays remembered.
3. **The next launch**: a config that says on starts following with the remembered pair; an
   unknown name keeps that appearance's default (Dark 2026, Light 2026); the theme file's own
   following (a pair saved with `#@ follow = on`) wins over the config; a config without the keys
   does not follow.
4. **A theme that has no name to be remembered by** (an edited one) leaves the saved name as it
   was.
-/

namespace LeanTests.FollowAppearance

open LeanTests.Support (Check guiDocs cmd)
open Ideil.Core Ideil.UI

/-- A GUI state on one empty Lean tab, with the system appearance read as `light`. -/
def gui (light : Bool := false) : State :=
  let d : EditorDoc := ({ doc := { path := "/w/a.lean" } } : EditorDoc).withLang
  { (guiDocs #[d]) with sysLight? := some light }

/-- The checks of the module docstring. -/
def run (check : Check) : IO Unit := do
  -- 1. the file
  let c : UIConfig :=
    { autoDetectColorScheme := some true, preferredDarkColorTheme := some "Dark Modern",
      preferredLightColorTheme := some "Light+" }
  let back := UIConfig.ofText c.toText
  check "follow appearance: the three keys are written and read back"
    (back.autoDetectColorScheme == some true &&
      back.preferredDarkColorTheme == some "Dark Modern" &&
      back.preferredLightColorTheme == some "Light+") c.toText
  let long := String.ofList (List.replicate 201 'x')
  check "follow appearance: an empty or overlong name is not read"
    ((UIConfig.ofText s!"preferredDarkColorTheme = {long}\n").preferredDarkColorTheme.isNone) ""
  -- 2. switched on
  let (s1, _) := cmd (gui) .themeFollowMac
  let c1 := s1.uiConfig
  check "follow appearance: switched on, the config says so with the pair it follows"
    (s1.themeFollow.on && c1.autoDetectColorScheme == some true &&
      c1.preferredDarkColorTheme == some "Dark 2026" &&
      c1.preferredLightColorTheme == some "Light 2026") s!"{repr c1}"
  let (s2, _) := cmd s1 .themeDarkModern
  check "follow appearance: a theme picked while following is remembered for that appearance"
    (s2.uiConfig.preferredDarkColorTheme == some "Dark Modern" &&
      s2.uiConfig.preferredLightColorTheme == some "Light 2026") s!"{repr s2.uiConfig}"
  let s2 := { s2 with configSaved := s2.uiConfig }
  let (s3, _) := cmd s2 .themeFollowMac
  check "follow appearance: switched off, the switch says off and the pair stays"
    (!s3.themeFollow.on && s3.uiConfig.autoDetectColorScheme == some false &&
      s3.uiConfig.preferredDarkColorTheme == some "Dark Modern") s!"{repr s3.uiConfig}"
  -- 3. the next launch
  let l := (gui).withConfig (some (some s2.uiConfig))
  check "follow appearance: the next launch follows again with the remembered pair"
    (l.themeFollow.on && l.themeFollow.dark == .spec .darkModern &&
      l.themeFollow.light == .spec .light2026) ""
  let (l2, _) := l.followSystem false (force := true)
  check "follow appearance: and the dark appearance shows the remembered dark theme"
    (l2.themeSpec == .darkModern) l2.themeSpec.name
  let uc : UIConfig :=
    { autoDetectColorScheme := some true, preferredDarkColorTheme := some "No Such Theme" }
  let u := (gui).withConfig (some (some uc))
  check "follow appearance: an unknown name keeps that appearance's default"
    (u.themeFollow.on && u.themeFollow.dark == .spec .dark2026) ""
  let fileFollows : State := { gui with themeFollow := ThemeFollow.ofPair ThemeRecipe.ideil }
  let w := fileFollows.withConfig (some (some { autoDetectColorScheme := some false }))
  check "follow appearance: the theme file's own following wins over the config"
    (w.themeFollow.on && w.themeFollow.ofRecipe) ""
  let n := (gui).withConfig (some (some {}))
  check "follow appearance: a config without the keys does not follow" (!n.themeFollow.on) ""
  -- 4. a theme without a name
  let edited := { ThemeSpec.dark2026 with name := "Edited" }
  let e := { s2 with themeFollow := s2.themeFollow.set .dark (.spec edited) }
  check "follow appearance: a theme with no name to be remembered by keeps the saved name"
    (e.uiConfig.preferredDarkColorTheme == some "Dark Modern") s!"{repr e.uiConfig}"

end LeanTests.FollowAppearance
