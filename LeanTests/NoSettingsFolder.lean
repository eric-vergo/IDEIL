/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Update
import Ideil.UI.Library
import LeanTests.Support.Check
import Ideil.UI.Panel
import Ideil.UI.Search

/-!
# Without a settings folder, each feature that keeps something there says so once

With no settings folder (`HOME` not set, empty or relative, or `IDEIL_HOME=off`:
`State.settingsNote` says which), a changed setting, a saved theme, the Trust answer and the
Library's downloads each say why nothing is kept past the run, a setting and the trust once per
run. `tests/pty/test_nohome.py` launches the terminal editor so and checks that nothing is written
outside the edited file's folder.
-/

namespace LeanTests.NoSettingsFolder

open LeanTests.Support (Check)
open Ideil.UI

/-- Whether `s` contains `sub`. -/
private def has (s sub : String) : Bool := (s.splitOn sub).length > 1

/-- The checks (see the module docstring). -/
def run (check : Check) : IO Unit := do
  let s : State := { settingsNote := "HOME is not set" }
  -- a settings change: the first one says so, the next do not
  -- the first event takes the settings as they are; a pane size (it follows the window) says
  -- nothing
  let (s0, c0) := s.configKick
  let (sw, _) := { s0 with prefs := { s0.prefs with sidebarWidth := 41 } }.configKick
  check "no settings folder: the first event and a pane size say nothing"
    (s0.message.isEmpty && c0.isEmpty && s0.settingsBase?.isSome && sw.message.isEmpty) sw.message
  let s1 := { s0 with prefs := { s0.prefs with sidebar := !s0.prefs.sidebar } }
  let (s2, c2) := s1.configKick
  check "no settings folder: the first changed setting says that settings last for the run"
    (s2.message ==
        "Settings are kept only until IDEiL quits: no settings folder (HOME is not set)" &&
      c2.isEmpty) s2.message
  let (s3, _) := { s2 with message := "", prefs := { s2.prefs with infoview := true } }.configKick
  check "no settings folder: said once" s3.message.isEmpty s3.message
  let (u, _) := ({} : State).configKick
  check "with a settings folder nothing is said" u.message.isEmpty u.message
  let (ct, _) := s.configSavedMsg false ""
  let (ct2, _) := ct.configSavedMsg false ""
  check "no settings folder: a save without a file says it once, never 'could not write ()'"
    (has ct.message "no settings folder" && ct2.settingsSaid.size == 1 &&
      !has ct.message "Could not write") ct.message
  -- the theme
  let (th, _) := s.themeSavedMsg false ""
  check "no settings folder: Save Theme says why it saved nothing"
    (th.message == "Theme not saved: no settings folder (HOME is not set)") th.message
  let (th0, _) := ({} : State).themeSavedMsg false ""
  check "with the theme file switched off it says that instead"
    (has th0.message "IDEIL_THEME=off") th0.message
  -- the trust answer
  let (t1, _) := s.trustGrantedMsg #["/w/proj"] true
  let (t2, _) := { t1 with message := "" }.trustGrantedMsg #["/w/other"] true
  check "no settings folder: Trust trusts, and says once that it lasts for the run"
    (has t1.message "Trusted proj" &&
      has t1.message "Trust is kept only until IDEiL quits: no settings folder (HOME is not set)" &&
      has t2.message "Trusted other" && !has t2.message "kept only") s!"{t1.message} | {t2.message}"
  -- the Library
  let v : LibraryView :=
    { loaded := true, scan := { offWhy := "no settings folder: HOME is not set" } }
  let notes := (Library.rows v).filterMap fun | .note t => some t | _ => none
  check "no settings folder: the Library says why downloads are off"
    (notes.any (has · "Downloads are off (no settings folder: HOME is not set)")) s!"{notes}"

end LeanTests.NoSettingsFolder
