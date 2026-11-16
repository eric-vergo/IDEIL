/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelChrome
import LeanTests.PixelHitPath

/-!
# The slim row of IDEiL's own sites

A web tab whose page is on one of IDEiL's own sites (the manual and the bundled books on the
documentation server, a blueprint or a generated site) shows a slim row: Back, Forward and Reload on
the left, Lean on the right, no address and no breadcrumbs; Open in Browser and Detach are in the
View menu, the palette and the tab's menu. An external page, and one that failed to load, keep the
full row with the address. These checks open the tabs as a user does and read the frame's named
targets, the layout and the commands.
-/

namespace LeanTests.WebSlimRow

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The documentation server's base in these checks. -/
def docsBase : String := "http://127.0.0.1:8123/tok/"

/-- A GUI state with the documentation server at `docsBase` and a web tab on `url` (opened on
`site`). -/
def webState (url : String) (site : String := "") : State :=
  let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  let g := { g with site := { g.site with docsUrl? := some docsBase } }
  (g.openWebTab url "Page" (site := site)).1

/-- The toolbar's target names of the frame. -/
def webTargets (s : State) : Array String :=
  ((PxTargets.targets s).filter (·.1.startsWith "web:")).map (·.1)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let own := webState (docsBase ++ "manual/index.html")
  let ts := webTargets own
  check "slim row: a manual page shows Back, Forward, Reload and Lean, no address, Open in Browser \
      or Detach"
    (["web:back", "web:forward", "web:reload", "web:lean"].all ts.contains &&
      !ts.contains "web:url" && !ts.contains "web:browser" && !ts.contains "web:detach") s!"{ts}"
  let l := layout own
  check "slim row: no breadcrumbs on IDEiL's own pages" l.breadcrumbs.isEmpty ""
  let rect (n : String) := PxTargets.findIn? (PxTargets.targets own) n
  check "slim row: Lean at the row's right, the history buttons at its left"
    (match rect "web:reload", rect "web:lean" with
      | some r, some ln => r.x < ln.x && ln.x > 1440 / 2
      | _, _ => false) ""
  check "slim row: a page of the site the tab was opened on is slim too"
    ((webTargets (webState "http://127.0.0.1:9000/x/graph.html" "http://127.0.0.1:9000/x/")).all
      (· != "web:url")) ""
  let ext := webState "https://example.org/page"
  let te := webTargets ext
  check "slim row: an external page keeps its address and the full row"
    (["web:url", "web:browser", "web:detach"].all te.contains &&
      !(layout ext).breadcrumbs.isEmpty) s!"{te}"
  let failed := match own.curWeb? with
    | some w => own.setWebTab { w with failed := true }
    | none => own
  check "slim row: an own page that failed to load shows its address (and why)"
    ((webTargets failed).contains "web:url") ""
  -- Open in Browser and Detach from the menus
  check "slim row: the View menu has Open Web Page in Browser and Move Web Page to New Window"
    ((MenuTree.entries "View").any (·.cmd == some .webOpenBrowser) &&
      (MenuTree.entries "View").any (·.cmd == some .webDetach)) ""
  check "slim row: the tab's menu has Open in Browser and Move to New Window"
    (let ts := (ContextMenu.forWebTab 1 true true).map (·.title)
     ts.contains "Open in Browser" && ts.contains "Move to New Window") ""
  let (_, cmds) := update own (.app (.command .webOpenBrowser))
  let opened (c : Cmd) : Bool := match c with
    | .openUrl u => u == docsBase ++ "manual/index.html"
    | _ => false
  check "slim row: View: Open Web Page in Browser opens the page in the browser"
    (cmds.any opened) ""

end LeanTests.WebSlimRow
