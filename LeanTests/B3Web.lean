import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Script
import Ideil.UI.EngineBridge

/-! Round 4 B3, updated by round 5 B8: Open URL in Web View now opens a web tab (the round-4 window,
`c/ideil_gui_web.m`, is gone). Run from `LeanTests/Gui.lean`'s `main`: the prompt, the tab through the
stub (`webview show 1 https://example.org/ …`), Close Web View (the tab closes, `webview close 1`), the
UI config's `webFrame` kept as read, the terminal's browser fallback, the prompt's clickable row, the
menu entries and the mouse-only script. docs/decisions/WP4-B3-web-window.md,
docs/decisions/WP5-B8-webview-embed.md. -/

namespace B3Web

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

abbrev Check := String → Bool → String → IO Unit

private def key (k : Key) (m : Mods := {}) : Event := .key k m
private def evs (s : State) (es : List Event) : State × Array Cmd :=
  es.foldl (fun (s, cs) e => let (s', c) := update s e; (s', cs ++ c)) (s, #[])

/-- The GUI state of the script (140×40, sidebar, command bar and chrome on). -/
def gui (cols := 140) (rows := 40) : State :=
  let s : State := { docs := #[{ doc := { path := "/w/a.lean" }, buf := Buffer.ofString "a\nb\n" }], cols, rows, isGui := true }
  let s := { s with tree := FileTree.ofRoot "/w" "/", prefs := { s.prefs with sidebar := true } }.initTheme {}
  ((s.withBar none (some "on")).withChrome (some "on")).ensureVisible

/-- The cell the script clicks: the prompt's `Open in Web View` row (140×40, chrome on). -/
def scriptRow : Nat × Nat := (70, 3)

def run (check : Check) : IO Unit := do
  -- 1. the prompt: prefilled, with its row; Enter opens the window (stub `web open`)
  let s0 := { gui with web := { testUrl := "https://example.org/" } }
  let (p, _) := evs s0 [.app (.command .openUrlInWebView)]
  let q? := match p.overlay with | some (.quickPick q) => some q | _ => none
  check "B3 prompt: prefilled from IDEIL_WEB_TEST_URL, one row" (q?.any fun q =>
    q.query == "https://example.org/" && q.items.map (·.label) == #["Open in Web View"]) s!"{repr (q?.map (·.query))}"
  let (p0, _) := evs gui [.app (.command .openUrlInWebView)]
  check "B3 prompt: prefilled https:// otherwise" (match p0.overlay with
    | some (.quickPick q) => q.query == "https://" && !q.selectAll | _ => false) ""
  let r ← Stub.new 140 40
  let b := Stub.backend r
  r.events.set #[.app (.command .openUrlInWebView), key .enter]
  let some sh ← step b {} { st := s0 } | check "B3 step" false ""; return
  let log ← Stub.take r
  check "B3 stub: Open URL in Web View → a web tab, its view shown (webview show 1 https://example.org/ …)"
    (log.any (·.startsWith "webview show 1 https://example.org/ ")) s!"{log.filter (·.startsWith "webview")}"
  check "B3 opened: the active tab is web tab 1 at the URL" ((sh.st.curWeb?.map (·.url)) == some "https://example.org/" &&
    sh.st.webTabs.size == 1) s!"{repr sh.st.webTabs}"
  -- 2. the tab's events through webViewPoll (`kind\tid\targ`)
  r.wvRef.set #["done\t1\thttp://x/", "title\t1\tPage X"]
  let some sh ← step b {} sh | check "B3 step 3" false ""; return
  check "B3 wvRef done/title: url and tab name" ((sh.st.curWeb?.map (·.url)) == some "http://x/" && sh.st.cur.tabName == "Page X")
    s!"{repr sh.st.curWeb?} {sh.st.cur.tabName}"
  check "B8 webTabEventsOf: split, key lines decoded" (webTabEventsOf "done\t1\ta\tb" == #[.app (.webEvent "done" 1 "a\tb")] &&
    webTabEventsOf s!"key\t1\t{0x1000000 + 0x8000000 + 80}" == #[.key (.ctrl 'p') { ctrl := true, cmd := true }]) s!"{repr (webTabEventsOf s!"key\t1\t{0x1000000 + 0x8000000 + 80}")}"
  -- 3. Close Web View: the tab closes, its view goes
  r.events.set #[.app (.command .closeWebView)]
  let some sh ← step b {} sh | check "B3 step 5" false ""; return
  let log ← Stub.take r
  check "B3 stub: Close Web View → the tab closes, webview close 1" (log.contains "webview close 1" && sh.st.webTabs.isEmpty &&
    !sh.st.cur.kind.isWeb) s!"{log.filter (·.startsWith "webview")}"
  let (c1, _) := evs sh.st [.app (.command .closeWebView)]
  check "B3 Close Web View with no web tab: a message" (c1.message == "The active tab is not a web page") c1.message
  -- 4. UI config round trip
  let cfg : UIConfig := { webFrame := some (1, 2, 800, 600) }
  check "B3 UIConfig: webFrame line and round trip" (cfg.toLines.contains "webFrame = 1 2 800 600" &&
    (UIConfig.ofText cfg.toText).webFrame == some (1, 2, 800, 600)) s!"{cfg.toLines}"
  check "B3 UIConfig: no webFrame line when unset; bad values skipped" (!(({} : UIConfig).toLines.any (·.startsWith "webFrame")) &&
    (UIConfig.ofText "webFrame = 1 2 0 5\n").webFrame == none && (UIConfig.ofText "webFrame = a b c d\n").webFrame == none) ""
  let s1 := gui.withConfig (some (some cfg))
  check "B3 withConfig: webFrame kept as read (written back unchanged)" (s1.web.frame? == some (1, 2, 800, 600) &&
    s1.uiConfig.webFrame == some (1, 2, 800, 600)) ""
  -- 5. the terminal: no web tab, the browser
  let (t0, tc0) := ({ gui with isGui := false } : State).openWebTab "https://example.org/" "Web View"
  check "B3 terminal: a web page → the browser (no tab)" (tc0.contains (.openUrl "https://example.org/") && t0.webTabs.isEmpty) s!"{repr tc0}"
  let (t1, tc) := update gui (.app (.webEvent "unsupported" 0 "https://example.org/"))
  check "B3 terminal: the browser fallback message + openUrl" (t1.message == RunWeb.unsupportedMsg &&
    tc.contains (.openUrl "https://example.org/")) t1.message
  -- 6. URL normalisation, the prompt's row by mouse, menu and script
  check "B3 normalize" (RunWeb.normalize "example.org" == some "https://example.org" &&
    RunWeb.normalize "/tmp/a.html" == some "file:///tmp/a.html" && RunWeb.normalize "https://" == none &&
    RunWeb.normalize " http://127.0.0.1:8000/ " == some "http://127.0.0.1:8000/") ""
  let (m1, mc) := evs p [.mouse { kind := .press, button := .left, col := scriptRow.1, row := scriptRow.2 }]
  check "B3 a click on the prompt's row opens a web tab" (m1.overlay.isNone && mc.contains .docSwitched &&
    (m1.curWeb?.map (·.url)) == some "https://example.org/") s!"{repr (p.pickGeo?.map (·.2))}"
  check "B3 guiOnly, titles" (Command.openUrlInWebView.guiOnly && Command.closeWebView.guiOnly &&
    Command.closeWebView.title == "View: Close Web View" && Command.all.contains .openUrlInWebView) ""
  check "B3 View menu: Open URL in Web View…, Close Web View" ((Menu.menus.find? (·.1 == "View")).any fun (_, its) =>
    its.any (·.title == "Open URL in Web View…") && its.any (·.title == "Close Web View")) ""
  check "B3 Script.parse: menu View Close Web View" ((Script.parse "menu View Close Web View\n").toOption.any (·.size == 1)) ""
  let script ← IO.FS.readFile "tests/gui/web_view_mouse.txt"
  let steps := (Script.parse script).toOption.getD #[]
  check "B3 script: mouse-only steps" (steps.size > 4 && (script.splitOn "\n").all fun ln =>
    let w := (ln.trimAscii.toString.splitOn " ").head!
    w.isEmpty || w.startsWith "#" || ["wait", "move", "mouse", "menu", "resize", "shot", "quit"].contains w) ""
  check "B3 script: clicks the pinned row" ((script.splitOn s!"mouse press {scriptRow.1} {scriptRow.2}").length > 1) ""

end B3Web
