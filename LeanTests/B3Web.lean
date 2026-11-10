import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Script
import Ideil.UI.EngineBridge

/-! Round 4 B3: the GUI's web window (`Ideil/UI/RunWeb.lean`, `c/ideil_gui_web.m`), run from
`LeanTests/Gui.lean`'s `main`: Open URL in Web View through the stub (`web open`), the web
window's events (`webRef` lines `closed` / `nav` / `jump`), Close Web View (`web close`), the UI
config's `webFrame`, the terminal's browser fallback, the prompt's clickable row, the menu
entries and the mouse-only script. docs/decisions/WP4-B3-web-window.md. -/

namespace B3Web

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

abbrev Check := String → Bool → String → IO Unit

private def key (k : Key) (m : Mods := {}) : Event := .key k m
private def hasJob (cs : Array Cmd) (f : AppJob → Bool) : Bool :=
  cs.any fun | .io j => f j | _ => false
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
  check "B3 stub: Open URL in Web View → web open https://example.org/" (log.contains "web open https://example.org/")
    s!"{log.filter (·.startsWith "web")}"
  let some sh ← step b {} sh | check "B3 step 2" false ""; return
  check "B3 opened: web.isOpen, web.url" (sh.st.web.isOpen && sh.st.web.url == "https://example.org/") s!"{repr sh.st.web}"
  -- 2. the window's events through webPoll
  r.webRef.set #["nav\thttp://x/"]
  let some sh ← step b {} sh | check "B3 step 3" false ""; return
  check "B3 webRef nav: web.url" (sh.st.web.url == "http://x/" && sh.st.web.isOpen) s!"{sh.st.web.url}"
  r.webRef.set #["jump\thttp://x/#a"]
  let some sh ← step b {} sh | check "B3 step 4" false ""; return
  check "B3 webRef jump: the message (B2's jump finds no node for the URL)" (sh.st.message.startsWith "Jump to Lean: http://x/#a") sh.st.message
  check "B3 webEventOf: split at the first tab" (webEventOf "done\ta\tb" == .app (.webEvent "done" 0 "a\tb") &&
    webEventOf "closed" == .app (.webEvent "closed" 0 "")) ""
  -- 3. Close Web View: `web close`, the stub queues `closed`
  r.events.set #[.app (.command .closeWebView)]
  let some sh ← step b {} sh | check "B3 step 5" false ""; return
  let log ← Stub.take r
  check "B3 stub: Close Web View → web close" (log.contains "web close") s!"{log.filter (·.startsWith "web")}"
  let some sh ← step b {} sh | check "B3 step 6" false ""; return
  check "B3 closed (stub): web.isOpen cleared" (!sh.st.web.isOpen) ""
  -- a `closed` line with the frame: kept for the next window and the config
  r.webRef.set #["opened\thttp://y/", "closed\t10 20 640 480"]
  let some sh ← step b {} sh | check "B3 step 7" false ""; return
  check "B3 webRef closed: web.isOpen cleared, frame kept" (!sh.st.web.isOpen && sh.st.web.frame? == some (10, 20, 640, 480))
    s!"{repr sh.st.web}"
  check "B3 uiConfig: webFrame from the state" (sh.st.uiConfig.webFrame == some (10, 20, 640, 480)) ""
  let (c1, _) := sh.st.webMsg "closed" ""
  check "B3 closed with no frame keeps the old one" (c1.web.frame? == some (10, 20, 640, 480)) ""
  let (_, cw) := evs sh.st [.app (.command .closeWebView)]
  check "B3 Close Web View with none open: no job" (!hasJob cw (· matches .webClose)) ""
  -- 4. UI config round trip
  let cfg : UIConfig := { webFrame := some (1, 2, 800, 600) }
  check "B3 UIConfig: webFrame line and round trip" (cfg.toLines.contains "webFrame = 1 2 800 600" &&
    (UIConfig.ofText cfg.toText).webFrame == some (1, 2, 800, 600)) s!"{cfg.toLines}"
  check "B3 UIConfig: no webFrame line when unset; bad values skipped" (!(({} : UIConfig).toLines.any (·.startsWith "webFrame")) &&
    (UIConfig.ofText "webFrame = 1 2 0 5\n").webFrame == none && (UIConfig.ofText "webFrame = a b c d\n").webFrame == none) ""
  let s1 := gui.withConfig (some (some cfg))
  check "B3 withConfig: the frame for the next window" (s1.web.frame? == some (1, 2, 800, 600)) ""
  -- 5. the terminal: no Platform.web → unsupported → message + the browser
  let tsh ← runCmds {} {} { st := gui } #[.io (.webOpen "https://example.org/" "Web View")]
  let tev ← tsh.jobs.mapM fun t => IO.wait t
  check "B3 terminal: webOpen answers unsupported" (tev.any fun | .ok (.app (.webEvent "unsupported" 0 u)) => u == "https://example.org/" | _ => false) ""
  let (t1, tc) := update gui (.app (.webEvent "unsupported" 0 "https://example.org/"))
  check "B3 terminal: the browser fallback message + openUrl" (t1.message == "Web view is GUI only; opening in the browser" &&
    tc.contains (.openUrl "https://example.org/")) t1.message
  -- 6. URL normalisation, the prompt's row by mouse, menu and script
  check "B3 normalize" (RunWeb.normalize "example.org" == some "https://example.org" &&
    RunWeb.normalize "/tmp/a.html" == some "file:///tmp/a.html" && RunWeb.normalize "https://" == none &&
    RunWeb.normalize " http://127.0.0.1:8000/ " == some "http://127.0.0.1:8000/") ""
  let (m1, mc) := evs p [.mouse { kind := .press, button := .left, col := scriptRow.1, row := scriptRow.2 }]
  check "B3 a click on the prompt's row opens the window" (m1.overlay.isNone &&
    hasJob mc (· == .webOpen "https://example.org/" "Web View")) s!"{repr (p.pickGeo?.map (·.2))}"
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
