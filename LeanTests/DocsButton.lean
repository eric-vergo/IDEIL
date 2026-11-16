/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelChrome
import IdeilGui.Loop
import LeanTests.Support.Events
import LeanTests.Support.Check
import Ideil.UI.Panel

/-!
# The activity bar's Documentation item

Checks of the Documentation item (`Ideil.UI.PxSide.Item.docs`,
`docs/decisions/WP7-FE14-docs-button.md`), run from `LeanTests/Gui.lean`'s `main`:

1. the activity bar: the item right under Blueprint with its own codicon (`library`; Blueprint
   keeps `book`), its target `activity:docs` and tooltip, the gear still at the bottom;
2. a press on it, at its point and at its named target through the shell's path
   (`IdeilGui.resolveTargets`), is Help: Documentation;
3. the reducer: without a manual tab the command asks for the manual's server and the answer opens
   the tab; with one open (on any page of the manual, in another group's place or in its own
   window) the command brings that tab forward on the page it shows, without a new tab, a reload
   or a server request; the terminal keeps its viewer.

The mouse-only GUI script `tests/gui/docs_button_mouse.txt` (`scripts/gui-smoke.sh` flow
`docs_button`) opens the manual by the button in the real app.
-/

namespace DocsButton

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check cmd evs)

/-- The manual's URL in these checks. -/
private def url : String := "http://127.0.0.1:43000/"

/-- The Documentation item's box in state `s`, if drawn. -/
private def docsBox? (s : State) : Option PxRect := do
  let p ← (layout s).px
  let (_, r) ← (PxSide.items p).find? (·.1 == .docs)
  return r

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let s := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  let p := (layout s).px.get!
  let its := PxSide.items p
  -- 1. the item, its icon, its target and tooltip
  check "FE14 activity: Documentation right under Blueprint, the gear still last at the bottom"
    (its.map (·.1) == #[.explorer, .search, .scm, .blueprint, .docs, .settings] &&
      its[4]!.2.y == its[3]!.2.y + VsM.actItemH &&
      its[5]!.2.y + its[5]!.2.h == p.activity.y + p.activity.h) s!"{its.map (·.2.y)}"
  check "FE14 activity: its own codicon (library), Blueprint keeps book"
    (PxSide.Item.docs.icon == Codicon.cp "library" && PxSide.Item.docs.icon != Codicon.book &&
      PxSide.Item.blueprint.icon == Codicon.book &&
      (PxSide.activityOps s p).any fun
        | .icon c _ _ 24 _ _ => c == PxSide.cpLibrary | _ => false) ""
  check "FE14 activity: the target activity:docs is the item, its tooltip Documentation"
    (PxTargets.find? s "activity:docs" == docsBox? s &&
      PxTargets.tooltipText "activity:docs" == some "Documentation") ""
  -- 2. a press on it
  let some b := docsBox? s | check "FE14 activity: the item is drawn" false ""; return
  check "FE14 press: a press on the item is Help: Documentation"
    (PxSide.actionAt? s (b.x + b.w / 2) (b.y + b.h / 2) none == some (.cmd .helpDocs)) ""
  let (out, bad) := IdeilGui.resolveTargets s
    #[.mouse { kind := .press, button := .left, col := 0, row := 0, target := "activity:docs" }]
  check "FE14 press: the shell turns a press on @activity:docs into Help: Documentation"
    (out == #[.app (.command .helpDocs)] && bad.isEmpty) s!"{repr out} {bad}"
  -- 3. the reducer: open, then bring forward as it stands
  let (s1, c1) := cmd s .helpDocs
  check "FE14 docs: without a manual tab the item asks for the manual's server"
    (c1.contains (.io .serveDocs) && s1.webTabs.isEmpty) s!"{repr c1}"
  let (s2, _) := evs s1 [.app (.docsServed (some url) "")]
  let some w := s2.webTabs.find? (·.url == url)
    | check "FE14 docs: the answer opens the manual's tab" false ""; return
  check "FE14 docs: the answer opens the manual's tab and records the manual's URL"
    (s2.cur.kind.isWeb && s2.site.docsUrl? == some url && w.site == url) ""
  let (sb, _) := evs s1 [.app (.docsServed (some url) "" ["reference"])]
  check "FE14 docs: with the bundled books the item opens the manual itself, not the listing"
    (sb.webTabs.any (·.url == url ++ "manual/")) s!"{sb.webTabs.map (·.url)}"
  -- the reader moves to another page of the manual, then to the Lean file
  let page := url ++ "Chapter-One/"
  let s3 := s2.setWebTab { w with url := page }
  let (s3, _) := s3.switchTab 0
  let seq := (s3.webTab? w.id).map (·.loadSeq)
  let (s4, c4) := cmd s3 .helpDocs
  check "FE14 docs: with the manual open the item brings its tab forward on the page it shows"
    (s4.cur.kind.web?.map (·.id) == some w.id && (s4.webTab? w.id).map (·.url) == some page &&
      (s4.webTab? w.id).map (·.loadSeq) == seq && s4.webTabs.size == s3.webTabs.size &&
      s4.docs.size == s3.docs.size && !c4.contains (.io .serveDocs) && s4.focus == .editor)
    s!"{repr c4}"
  -- a page of another site in another tab is not the manual
  let s5 := { s3 with site := { s3.site with docsUrl? := some "http://127.0.0.1:43999/" } }
  let (_, c5) := cmd s5 .helpDocs
  check "FE14 docs: a tab on another site is not the manual's (the server is asked again)"
    (c5.contains (.io .serveDocs)) ""
  -- the manual in its own window: brought to the front there
  let s6 := s3.setWebTab { w with url := page, detached := true }
  let (_, c6) := cmd s6 .helpDocs
  check "FE14 docs: a manual in its own window is brought to the front"
    (c6 == #[.io (.webTabGo w.id "front")]) s!"{repr c6}"
  -- the terminal: the viewer as before (no web tabs there)
  let t : State := { docs := s.docs, cols := 100, rows := 30 }
  let (_, tc) := cmd t .helpDocs
  check "FE14 docs: the terminal still asks for the server (its viewer)"
    (tc.contains (.io .serveDocs)) s!"{repr tc}"

end DocsButton
