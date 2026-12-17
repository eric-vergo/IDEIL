/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Script
import Ideil.UI.EngineBridge
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Flow
import LeanTests.Support.Fixtures

/-!
# Web view command tests

Checks for Open URL in Web View, which opens a web tab, and Close Web View, run from
`LeanTests/Gui.lean`'s `main`: the prompt, the tab through the stub
(`webview show 1 https://example.org/ …`), Close Web View (the tab closes, `webview close 1`), the
UI config's `webFrame` kept as read, the terminal's browser fallback, the prompt's clickable row,
the menu entries and the mouse-only script.

## References

* `docs/design/site-server.md`
* `docs/design/site-server.md`
-/

namespace WebCommands

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check evs guiDoc)
open LeanTests.Support (Flow.mouseOnly Flow.presses Flow.hasStep Flow.expects)

private def key (k : Key) (m : Mods := {}) : Event := .key k m

/-- The GUI state of the script (140×40, sidebar, command bar and chrome on). -/
def gui (cols := 140) (rows := 40) : State :=
  guiDoc "/w/a.lean" "a\nb\n" cols rows

/-- The cell the script clicks: the prompt's `Open in Web View` row (140×40, chrome on). -/
def scriptRow : Nat × Nat := (70, 3)

/-- The web view command checks. -/
def run (check : Check) : IO Unit := do
  -- 1. the prompt: prefilled, with its row; Enter opens the window (stub `web open`)
  let s0 := { gui with web := { testUrl := "https://example.org/" } }
  let (p, _) := evs s0 [.app (.command .openUrlInWebView)]
  let q? := match p.overlay with | some (.quickPick q) => some q | _ => none
  check "prompt: prefilled from IDEIL_WEB_TEST_URL, one row" (q?.any fun q =>
    q.query == "https://example.org/" && q.items.map (·.label) == #["Open in Web View"]) s!"{repr (q?.map (·.query))}"
  let (p0, _) := evs gui [.app (.command .openUrlInWebView)]
  check "prompt: prefilled https:// otherwise" (match p0.overlay with
    | some (.quickPick q) => q.query == "https://" && !q.selectAll | _ => false) ""
  let r ← Stub.new 140 40
  let b := Stub.backend r
  r.events.set #[.app (.command .openUrlInWebView), key .enter]
  let some sh ← step b {} { st := s0 } | check "step" false ""; return
  let log ← Stub.take r
  check "stub: Open URL in Web View → a web tab, its view shown (webview show 1 https://example.org/ …)"
    (log.any (·.startsWith "webview show 1 https://example.org/ ")) s!"{log.filter (·.startsWith "webview")}"
  check "opened: the active tab is web tab 1 at the URL" ((sh.st.curWeb?.map (·.url)) == some "https://example.org/" &&
    sh.st.webTabs.size == 1) s!"{repr sh.st.webTabs}"
  -- 2. the tab's events through webViewPoll (`kind\tid\targ`)
  r.wvRef.set #["done\t1\thttp://x/", "title\t1\thttp://x/\tPage X"]
  let some sh ← step b {} sh | check "step 3" false ""; return
  check "wvRef done/title: url and tab name" ((sh.st.curWeb?.map (·.url)) == some "http://x/" && sh.st.cur.tabName == "Page X")
    s!"{repr sh.st.curWeb?} {sh.st.cur.tabName}"
  check "webTabEventsOf: split, key lines decoded"
    (webTabEventsOf "done\t1\ta\tb" == #[.app (.webEvent "done" 1 "a\tb")] &&
    webTabEventsOf s!"key\t1\t{0x1000000 + 0x8000000 + 80}" ==
      #[.key (.ctrl 'p') { ctrl := true, cmd := true }])
      s!"{repr (webTabEventsOf s!"key\t1\t{0x1000000 + 0x8000000 + 80}")}"
  -- 3. Close Web View: the tab closes, its view goes
  r.events.set #[.app (.command .closeWebView)]
  let some sh ← step b {} sh | check "step 5" false ""; return
  let log ← Stub.take r
  check "stub: Close Web View → the tab closes, webview close 1"
    (log.contains "webview close 1" && sh.st.webTabs.isEmpty &&
    !sh.st.cur.kind.isWeb) s!"{log.filter (·.startsWith "webview")}"
  let (c1, _) := evs sh.st [.app (.command .closeWebView)]
  check "Close Web View with no web tab: a message"
    (c1.message == "The active tab is not a web page") c1.message
  -- 4. UI config round trip
  let cfg : UIConfig := { webFrame := some (1, 2, 800, 600) }
  check "UIConfig: webFrame line and round trip"
    (cfg.toLines.contains "webFrame = 1 2 800 600" &&
    (UIConfig.ofText cfg.toText).webFrame == some (1, 2, 800, 600)) s!"{cfg.toLines}"
  check "UIConfig: no webFrame line when unset; bad values skipped"
    (!(({} : UIConfig).toLines.any (·.startsWith "webFrame")) &&
    (UIConfig.ofText "webFrame = 1 2 0 5\n").webFrame == none &&
      (UIConfig.ofText "webFrame = a b c d\n").webFrame == none) ""
  let s1 := gui.withConfig (some (some cfg))
  check "withConfig: webFrame kept as read (written back unchanged)"
    (s1.web.frame? == some (1, 2, 800, 600) &&
    s1.uiConfig.webFrame == some (1, 2, 800, 600)) ""
  -- 5. the terminal: no web tab, the browser
  let (t0, tc0) := ({ gui with isGui := false } : State).openWebTab "https://example.org/" "Web View"
  check "terminal: a web page → the browser (no tab)" (tc0.contains (.openUrl "https://example.org/") && t0.webTabs.isEmpty) s!"{repr tc0}"
  let (t1, tc) := update gui (.app (.webEvent "unsupported" 0 "https://example.org/"))
  check "terminal: the browser fallback message + openUrl"
    (t1.message == RunWeb.unsupportedMsg &&
    tc.contains (.openUrl "https://example.org/")) t1.message
  -- 6. URL normalisation, the prompt's row by mouse, menu and script
  check "web: normalize turns input into a URL"
      (RunWeb.normalize "example.org" == some "https://example.org" &&
    RunWeb.normalize "/tmp/a.html" == some "file:///tmp/a.html" && RunWeb.normalize "https://" == none &&
    RunWeb.normalize " http://127.0.0.1:8000/ " == some "http://127.0.0.1:8000/") ""
  let (m1, mc) :=
    evs p [.mouse { kind := .press, button := .left, col := scriptRow.1, row := scriptRow.2 }]
  check "a click on the prompt's row opens a web tab"
    (m1.overlay.isNone && mc.contains .docSwitched &&
    (m1.curWeb?.map (·.url)) == some "https://example.org/") s!"{repr (p.pickGeo?.map (·.2))}"
  check "web: the web view commands are GUI only and titled"
      (Command.openUrlInWebView.guiOnly && Command.closeWebView.guiOnly &&
    Command.closeWebView.title == "View: Close Web View" && Command.all.contains .openUrlInWebView)
      ""
  check "View menu: Open URL in Web View…, Close Web View"
    ((Menu.menus.find? (·.1 == "View")).any fun (_, its) =>
    its.any (·.title == "Open URL in Web View…") && its.any (·.title == "Close Web View")) ""
  check "Script.parse: menu View Close Web View"
    ((Script.parse "menu View Close Web View\n").toOption.any (·.size == 1)) ""
  let script ← IO.FS.readFile "tests/gui/web_view_mouse.txt"
  let steps := (Script.parse script).toOption.getD #[]
  check "script: the web commands flow parses into mouse-only steps"
      (steps.size > 4 && Flow.mouseOnly script) ""
  check "script: presses the prompt's row by name, each step checked"
    (Flow.presses script ["pick.row:0"] && Flow.expects script ≥ 3) s!"{scriptRow}"

end WebCommands
