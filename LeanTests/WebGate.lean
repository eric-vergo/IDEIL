/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Script
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Fixtures
import LeanTests.PixelChrome
import Ideil.UI.WebPolicy

/-!
# What a web tab's page may make IDEiL do, and the location its toolbar shows

Run from `LeanTests/Gui.lean`'s `main`.

1. **The gate** (`behaviour`, through the reducer): a page's `lean:` / `ideil:` link (a `jump`
   event) and its link to another site (`open`) act only right after a press in that page (the
   native view's `focus` event, or a scripted run's `press`); one press allows one action; a
   press too long ago counts for nothing; a burst of external opens yields at most
   `WebGate.openLimit`; the detached window's `Lean` button (a `jump` with the page's own address)
   needs no press; a jump from a tab that is gone does nothing.
2. **The location** (`behaviour`): a page of IDEiL's own site (the manual, opened through
   `docsServedMsg`; a blueprint through `siteServedMsg`) shows its path in the site in the cell and
   the pixel toolbar and in the tab name, never the server's token; Open in Browser gets the real
   address; an external page shows its whole address.
3. **The model** (`model`): `WebGate.admit` and `WebLocation.shown` on their own: an allowed
   action always had a recent press; no window of `openWindowMs` holds more than `openLimit`
   allowed opens, over random request sequences; the location examples of the user guide.
4. **The scripted runs** (`script`): a `web <id> click` step sends IDEiL a press, `eval` does not.
5. **The messages** (`messages`): "Opening …", "Cannot load …", "Blueprint served at …" and the
   terminal viewers' messages show a page of IDEiL's own site by its path, as the toolbar does.

Parts 1 and 2 use only what existed before the gate (`openWebTab`, `docsServedMsg`,
`siteServedMsg`, `AppMsg.webEvent`, `.tick`, `RunWebTab.draw`, `PxWeb.ops`, `webAction`), so
they run unchanged on the parent commit, where they fail (`docs/status/WP7-TR3.md`).
-/

namespace LeanTests.WebGate

open Ideil.Core Ideil.Term Ideil.UI LeanTests.Support

/-- A served site's base, as `Serve.Server.url` makes it (port, 32 hex characters of token). -/
def base : String := "http://127.0.0.1:41234/0123456789abcdef0123456789abcdef/"

/-- The web event `kind` of tab 1. -/
def ev (kind arg : String) (id : Nat := 1) : Event := .app (.webEvent kind id arg)

/-- A press in tab 1's page, as the native view reports it. -/
def pressEv (id : Nat := 1) : Event := ev "focus" "page" id

/-- Whether the commands open `url` in the system browser. -/
def opens (cs : Array Cmd) (url : String) : Nat := (cs.filter (· == .openUrl url)).size

/-- Whether the commands ask for declaration `n`. -/
def finds (cs : Array Cmd) (n : String) : Bool :=
  hasJob cs fun | .findDecl _ m => m == n | _ => false

/-- The cell toolbar's row of the active web tab. -/
def toolbarRow (s : State) : String :=
  let l := layout s
  (RunWebTab.draw (render s s.cols s.rows) s l).rowText (RunWebTab.area l).y

/-- The pixel toolbar's texts. -/
def pxTexts (s : State) : Array String :=
  (PxWeb.ops s.prepareFrame).filterMap fun | .text _ _ t .. => some t | _ => none

/-- Parts 1 and 2 (see the module doc). -/
def behaviour (check : Check) : IO Unit := do
  -- the page is one of IDEiL's own sites (a blueprint served at `http://a/`), so its links may
  -- act (`WebSource`), and it has loaded
  let g0 := guiDoc "/w/a.lean" "a\nb\n"
  let (g, _) :=
    { g0 with site := { g0.site with url? := some "http://a/" } }.openWebTab "http://a/" "A"
  let g := (update (update g (.tick 10_000)).1 (ev "done" "http://a/")).1
  -- 1. the gate
  let (_, c1) := evs g [ev "jump" "lean:decl/T.script"]
  check "S-5 a page's lean: link without a press in the page does not jump"
    (!finds c1 "T.script") s!"{repr c1}"
  let (_, c2) := evs g [pressEv, ev "jump" "lean:decl/T.clicked"]
  check "S-5 right after a press in the page it jumps" (finds c2 "T.clicked") s!"{repr c2}"
  let (_, c3) := evs g [pressEv, .tick 13_000, ev "jump" "lean:decl/T.late"]
  check "S-5 a press three seconds before does not count" (!finds c3 "T.late") s!"{repr c3}"
  let (_, c4) := evs g [pressEv, ev "jump" "lean:decl/T.first", ev "jump" "lean:decl/T.second"]
  check "S-5 one press, one jump" (finds c4 "T.first" && !finds c4 "T.second") s!"{repr c4}"
  let (_, c5) := evs g [ev "jump" "ideil:source/Ideil/Core/Buffer.lean:1:1"]
  check "S-5 an ideil: link without a press does not open IDEiL's source"
    (!hasJob c5 (· matches .findOwnSource ..)) s!"{repr c5}"
  let (_, c6) := evs g [ev "jump" "lean:decl/T.gone" 7]
  check "S-5 a jump from a tab that is gone does nothing" (!finds c6 "T.gone") s!"{repr c6}"
  let (_, c7) := evs g [ev "blocked" "lean:decl/T.blocked", ev "jump" "lean:decl/T.blocked"]
  check "S-5 a navigation the native side refused does not count as a press"
    (!finds c7 "T.blocked") s!"{repr c7}"
  -- the detached window's `Lean`: a native button, the page's own address
  let (s8, _) := evs { g with site := { g.site with url? := none } } [ev "jump" "http://a/"]
  check "S-5 the window strip's Lean (the page's own address) still acts without a press"
    (s8.message == RunWebJump.noDeclMsg) s8.message
  let x := "https://example.org/x"
  let (_, o1) := evs g [ev "open" x]
  check "S-6 a page's link to another site without a press opens no browser" (opens o1 x == 0)
    s!"{repr o1}"
  let (_, o2) := evs g [pressEv, ev "open" x]
  check "S-6 right after a press it opens the browser" (opens o2 x == 1) s!"{repr o2}"
  let flood := (List.range 10).map fun _ => ev "open" x
  let (_, o3) := evs g (pressEv :: flood)
  check "S-6 a page that opens ten links after one press opens one" (opens o3 x == 1)
    s!"{opens o3 x}"
  let burst := (List.range 10).foldr (fun _ acc => pressEv :: ev "open" x :: acc) []
  let (gb, o4) := evs g burst
  check "S-6 a burst of ten pressed opens yields at most three" (opens o4 x ≤ 3) s!"{opens o4 x}"
  let (_, o5) := evs gb [.tick 21_000, pressEv, ev "open" x]
  check "S-6 the limit is per window of time: later the browser opens again" (opens o5 x == 1)
    s!"{opens o5 x}"
  -- a scripted run's click step
  let (_, c9) := evs g [ev "press" "script", ev "jump" "lean:decl/T.scripted"]
  check "S-5 a scripted run's click step (a press event) lets the jump act"
    (finds c9 "T.scripted") s!"{repr c9}"
  -- 2. the location
  let px := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  let (d, _) := px.docsServedMsg (some base) ""
  let d := d.prepareFrame
  let some w := d.curWeb? | check "location: the manual opens in a web tab" false ""; return
  let (d2, _) := evs d [ev "done" (base ++ "Architecture/Web/#tabs") w.id]
  let d2 := d2.prepareFrame
  let row := toolbarRow d2
  -- the slim row of IDEiL's own sites shows no address at all; the full toolbar of the same page
  -- after a failed load shows its path in the site
  check "location (cells): the manual's page: the slim row, no address, no token"
    ((row.splitOn "/Architecture/Web/#tabs").length == 1 &&
      (row.splitOn "0123456789abcdef").length == 1) row
  let failedOf (st : State) : State := match st.curWeb? with
    | some w => (st.setWebTab { w with failed := true }).prepareFrame
    | none => st
  let ts := pxTexts (failedOf d2)
  check "location (pixels): a failed own page shows its path in the site, no token"
    (ts.any (· == "/Architecture/Web/#tabs") && !ts.any (·.contains "0123456789abcdef")) s!"{ts}"
  let (dr, _) := evs d [ev "done" base w.id]
  check "location: the site's first page shows / (failed, the full toolbar)"
    ((pxTexts (failedOf dr.prepareFrame)).any (· == "/"))
    s!"{pxTexts (failedOf dr.prepareFrame)}"
  let some w2 := d2.curWeb? | return
  let (_, cb) := d2.webAction w2 .browser
  check "location: Open in Browser gets the real address, token and all"
    (cb.contains (.openUrl (base ++ "Architecture/Web/#tabs"))) s!"{repr cb}"
  let (d3, _) := evs d [ev "done" "https://example.org/page" w.id]
  check "location: a page off the site shows its whole address"
    ((pxTexts d3.prepareFrame).any (· == "https://example.org/page")) s!"{pxTexts d3.prepareFrame}"
  let (dn, _) := evs d [ev "done" (base ++ "Intro/") w.id]
  let dn := match dn.curWeb? with | some w => dn.setWebTab { w with title := "" } | none => dn
  check "location: a page without a title is named by its path, not the token"
    (dn.cur.doc.displayName == "/Intro/") dn.cur.doc.displayName
  -- the blueprint
  let b0 := { px.blueprint with detected := true, outDir := "/w/_out/site", outExists := true }
  let bp := { px with blueprint := b0, site := { px.site with pending? := some {} } }
  let (b1, _) := bp.siteServedMsg "/w/_out/site" (some base) ""
  let (b1, _) := evs b1 [ev "done" (base ++ "Chapter-One/") ((b1.curWeb?.map (·.id)).getD 1)]
  check "location: a blueprint page shows its path in the site (failed, the full toolbar)"
    ((pxTexts (failedOf b1.prepareFrame)).any (· == "/Chapter-One/"))
    s!"{pxTexts (failedOf b1.prepareFrame)}"

/-- Part 3 (see the module doc). -/
def model (check : Check) : IO Unit := do
  -- allowed only after a recent press, at every time around a press
  let mut ok := true
  for t in [0:40] do
    for n in [0:60] do
      let p := t * 100
      let now := n * 100
      for a in [WebAct.jump, .openExternal] do
        let (v, _) := ({ pressAt? := some p } : WebGate).admit a now
        if (v == .allow) != (p ≤ now && now ≤ p + WebGate.pressWindowMs) then ok := false
        if (({} : WebGate).admit a now).1 == .allow then ok := false
  check "model: an action is allowed exactly when an unused press lies within the window" ok ""
  -- random request sequences: no window holds more than the limit of allowed opens
  let mut seed := 12345
  let mut worst := 0
  for _ in [0:300] do
    let mut g : WebGate := {}
    let mut now := 0
    let mut allowed : Array Nat := #[]
    for _ in [0:60] do
      seed := (seed * 1103515245 + 12345) % 2147483648
      now := now + seed % 1500
      if seed % 3 == 0 then g := g.press now
      else
        let (v, g') := g.admit .openExternal now
        g := g'
        if v == .allow then allowed := allowed.push now
    for t in allowed do
      let inWin := (allowed.filter fun u => t ≤ u && u < t + WebGate.openWindowMs).size
      worst := max worst inWin
  check s!"model: in random runs no {WebGate.openWindowMs} ms window holds more than \
    {WebGate.openLimit} allowed opens" (worst ≤ WebGate.openLimit && worst > 0) s!"worst {worst}"
  check "model: a press is used up by the action it allows"
    ((({ pressAt? := some 5 } : WebGate).admit .jump 6).2.pressAt? == none) ""
  check "model: the detached strip's address is not a page link"
    (!WebGate.pageLink "http://127.0.0.1:1/t/" && WebGate.pageLink "LEAN:decl/x" &&
      WebGate.pageLink "ideil:source/a:1:1") ""
  -- the location
  let sh (u : String) := WebLocation.shown u [base]
  check "location examples (the user guide's)"
    (sh base == "/" && sh (base.dropEnd 1).toString == "/" &&
      sh (base ++ "Chapter-One/") == "/Chapter-One/" &&
      sh (base ++ "Dependency-Graph/#node=thm") == "/Dependency-Graph/#node=thm" &&
      sh "https://leanprover.github.io/x" == "https://leanprover.github.io/x" &&
      sh "http://127.0.0.1:41234/0123456789abcdef0123456789abcdefx/a" ==
        "http://127.0.0.1:41234/0123456789abcdef0123456789abcdefx/a" &&
      sh "http://127.0.0.1:41235/0123456789abcdef0123456789abcdef/a" ==
        "http://127.0.0.1:41235/0123456789abcdef0123456789abcdef/a" &&
      WebLocation.shown (base ++ "a") [] == base ++ "a" &&
      WebLocation.shown (base ++ "a") ["", base] == "/a") (sh base)
  -- shown percent-decoded: the path and the fragment, never the query; raw when unsafe
  let dec : List (String × String) := [
    ("It%27s%20%C3%BC%20dir/page%20%C3%A9.html", "/It's ü dir/page é.html"),
    ("Dependency-Graph/#node=thm:b%C3%A4r%20x", "/Dependency-Graph/#node=thm:bär x"),
    ("a%20b?q=%C3%A4%20x#c%20d", "/a b?q=%C3%A4%20x#c d"),
    ("a%2Fb%3Fc%23d%25e%C3%A4", "/a%2Fb%3Fc%23d%25eä"),
    ("a%zz/b%C3%A4", "/a%zz/b%C3%A4"),
    ("a%FF/b%C3%A4", "/a%FF/b%C3%A4"),
    ("a%0Ab%C3%A4", "/a%0Ab%C3%A4"),
    ("a%7Fb%C3%A4", "/a%7Fb%C3%A4"),
    ("a%C2%85b%C3%A4", "/a%C2%85b%C3%A4"),
    ("x%E2%80%AEnael.txt", "/x%E2%80%AEnael.txt"),
    ("x%E2%81%A6y", "/x%E2%81%A6y"),
    ("x%E2%80%8Fy", "/x%E2%80%8Fy"),
    ("x%D8%9Cy", "/x%D8%9Cy"),
    ("ok%C3%A4/#f%E2%80%AEg", "/okä/#f%E2%80%AEg")]
  let bad := dec.filter fun (u, want) => sh (base ++ u) != want
  check "location: the path and fragment are shown percent-decoded, raw when unsafe"
    bad.isEmpty s!"{bad.map fun (u, _) => (u, sh (base ++ u))}"
  check "location: a page off IDEiL's sites is shown as it is (not decoded)"
    (sh "https://example.org/a%20b" == "https://example.org/a%20b") ""

/-- Part 5 (see the module doc): the status messages about IDEiL's own sites show the page's
path in the site, as the toolbar does, never the server's token. -/
def messages (check : Check) : IO Unit := do
  let noToken (m : String) : Bool := (m.splitOn "0123456789abcdef").length == 1
  let px := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  let (o, _) := px.openWebTab (base ++ "Chapter-One/") "Blueprint" (site := base)
  check "messages: opening a page of the site says its path"
    (o.message == "Opening /Chapter-One/") o.message
  let some w := o.curWeb? | check "messages: the page opens in a web tab" false ""; return
  let (od, _) := evs o [ev "done" (base ++ "Chapter-One/") w.id]
  check "messages: the page's load answers that message" (od.message.isEmpty) od.message
  let (of, _) := evs o [ev "fail" (base ++ "Chapter-One/\tno server") w.id]
  check "messages: a failed load says the path"
    (of.message == "Cannot load /Chapter-One/: no server (⟳ tries again)") of.message
  let (ob, _) := evs o [ev "done" "about:blank" w.id]
  check "messages: a page WebKit refused says the path"
    (ob.message.startsWith "Cannot load /Chapter-One/: WebKit" && noToken ob.message) ob.message
  let (obr, cbr) := o.webAction w .browser
  check "messages: Open in Browser says the path and opens the real address"
    (obr.message == "Opening /Chapter-One/ in the browser" &&
      cbr.contains (.openUrl (base ++ "Chapter-One/"))) obr.message
  let b0 := { px.blueprint with detected := true, outDir := "/w/_out/site", outExists := true }
  let bp := { px with blueprint := b0 }
  let (bs, _) := { bp with site := { bp.site with pending? := some { serveOnly := true } } }
    |>.siteServedMsg "/w/_out/site" (some base) ""
  check "messages: Blueprint served at the site's path" (bs.message == "Blueprint served at /")
    bs.message
  let (bn, _) := bp.siteServedMsg "/w/_out/site" (some base) ""
  check "messages: … also when nothing waited for it" (bn.message == "Blueprint served at /")
    bn.message
  let (bb, cb) := { bn with site := { bn.site with pending? := some { browser := true } } }
    |>.siteServedMsg "/w/_out/site" (some base) ""
  check "messages: Blueprint: Open in Browser says the path, opens the real address"
    (bb.message == "Opening / in the browser" && cb.contains (.openUrl base)) bb.message
  -- the terminal: the viewers
  let t := State.ofDoc { buf := Buffer.ofString "x" } 100 30
  let (td, _) := t.docsServedMsg (some base) ""
  check "messages (terminal): the documentation viewer says the path"
    (td.message == "Opening the documentation viewer: /") td.message
  let (tv, _) := td.webTabEvent "viewerOpened" 0 base
  check "messages (terminal): … and once it is open" (tv.message == "Documentation viewer open: /")
    tv.message
  let tb := { t with blueprint := b0 }
  let (tbs, _) := { tb with site := { tb.site with pending? := some {} } }
    |>.siteServedMsg "/w/_out/site" (some base) ""
  check "messages (terminal): the blueprint viewer says the path"
    (tbs.message == "Opening the blueprint viewer: /") tbs.message
  let (tbo, _) := { tbs with message := "Opening the blueprint…" }.webTabEvent "viewerOpened" 0
    (base ++ "Chapter-One/#thm-alpha")
  check "messages (terminal): … and once it is open, decoded like the toolbar"
    (tbo.message == "Blueprint viewer open: /Chapter-One/#thm-alpha") tbo.message
  check "messages: a page off IDEiL's sites keeps its whole address"
    ((px.openWebTab "https://example.org/x" "X").1.message == "Opening https://example.org/x") ""

/-- Part 4 (see the module doc). -/
def script (check : Check) : IO Unit := do
  check "script: click and clicktext stand for a press, eval and type do not"
    (IdeilGui.WebTest.pressVerb "click" && IdeilGui.WebTest.pressVerb "clicktext" &&
      !IdeilGui.WebTest.pressVerb "eval" && !IdeilGui.WebTest.pressVerb "type") ""

/-- All parts. -/
def run (check : Check) : IO Unit := do
  behaviour check
  model check
  script check
  messages check

end LeanTests.WebGate
