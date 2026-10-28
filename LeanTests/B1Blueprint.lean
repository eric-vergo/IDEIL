import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Script
import Ideil.Project.Build
import Ideil.UI.EngineBridge

/-! Round 4 B1 checks (blueprint build + serve + build cancel, the Blueprint menu, the panel
button row), run from `LeanTests/Gui.lean`'s `main`. docs/decisions/WP4-B1-blueprint-build.md. -/

namespace B1Blueprint

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

abbrev Check := String → Bool → String → IO Unit

private def evs (s : State) (es : List Event) : State × Array Cmd :=
  es.foldl (fun (s, cs) e => let (s', c) := update s e; (s', cs ++ c)) (s, #[])
private def tdoc (p : String) (text : String := "def a := 1") : EditorDoc :=
  { doc := { path := p }, buf := Buffer.ofString text }

/-- The GUI state (140×40, sidebar, command bar and chrome on), as `tests/gui/blueprint_build_mouse.txt`. -/
def gui (docs : Array EditorDoc) (root : System.FilePath := "/w") (cols := 140) (rows := 40) : State :=
  let s : State := { docs, cols, rows, isGui := true }
  let s := { s with tree := FileTree.ofRoot root "/", prefs := { s.prefs with sidebar := true } }.initTheme {}
  ((s.withBar none (some "on")).withChrome (some "on")).ensureVisible

/-- A running blueprint build in the Build tab. -/
def withRunning (s : State) : State :=
  { s with build := { data := { lines := #["$ lake exe vbp build --verbose", "Blueprint: starting html-multi"],
                                running := true, summary := "vbp build: running 0.1 s", kind := .blueprint },
                      visible := true },
           panel := { s.panel with tab := .build },
           blueprint := { s.blueprint with detected := true, building := true } }.ensureVisible

/-- Cells of `tests/gui/blueprint_build_mouse.txt` (0-based col, row): `[Cancel]` and the status
item `§ blueprint`. -/
def scriptCancel : Nat × Nat := (31, 29)
def scriptStatus : Nat × Nat := (18, 39)

def run (check : Check) : IO Unit := do
  -- 1. the runner's pieces
  check "B1 vbpArgs" (Ideil.Project.vbpArgs .blueprint == #["exe", "vbp", "build", "--verbose"] &&
    Ideil.Project.vbpArgs .blueprintServe == #["exe", "vbp", "build", "--verbose", "--serve"] &&
    Ideil.Project.vbpArgs .lake == #["build", "--no-ansi"]) ""
  let urls := [("Preview URL: http://127.0.0.1:8000/", some "http://127.0.0.1:8000/"),
    ("Preview URL: http://127.0.0.1:8000", some "http://127.0.0.1:8000"),
    ("  Preview URL: http://127.0.0.1:43123/  ", some "http://127.0.0.1:43123/"),
    ("info: Preview URL: http://localhost:9000/ (Ctrl-C stops)", some "http://localhost:9000/"),
    ("Preview URL:", none), ("Preview URL: soon", none), ("Serving HTTP on 127.0.0.1 port 8000", none),
    ("error: Blueprint/X.lean:3:1: msg", none)]
  let bad := urls.filter fun (l, w) => Ideil.Project.parsePreviewUrl? l != w
  check "B1 parsePreviewUrl? (slash, no slash, other port, other host, non-matching)" bad.isEmpty s!"{bad}"
  check "B1 urlPort?" (Ideil.Project.urlPort? "http://127.0.0.1:8123/" == some 8123 &&
    Ideil.Project.urlPort? "http://localhost/" == none) ""
  let prog := [("Blueprint: starting html-multi output", true), ("Blueprint: finished html-multi in 12ms", true),
    ("  Blueprint: finished chapter Intro in 1043ms", true), ("Blueprint: finished soon", false),
    ("Blueprint: finished x in 12s", false), ("Building Blueprint", false), ("✔ [3/4] Built X", false)]
  let badP := prog.filter fun (l, w) => Ideil.Project.isBlueprintProgress l != w
  check "B1 isBlueprintProgress" badP.isEmpty s!"{badP}"
  let es := Ideil.Project.parseOutput #["Blueprint: starting html-multi", "error: Blueprint/X.lean:3:1: msg"]
  check "B1 parseOutput on a vbp error line"
    (es.size == 1 && es[0]!.file == "Blueprint/X.lean" && es[0]!.line == 3 && es[0]!.col == 1 &&
     es[0]!.isError && es[0]!.message == "msg" && es[0]!.outLine == 1) s!"{repr es}"
  -- 2. Workspace.blueprint? on temporary projects
  let tmp ← IO.FS.realPath "/tmp"
  let base := tmp / s!"ideil-b1-{← IO.monoMsNow}"
  let mkWs (name : String) (extra : System.FilePath → IO Unit) : IO Ideil.Project.Workspace := do
    let d := base / name
    IO.FS.createDirAll d
    IO.FS.writeFile (d / "lakefile.toml") "name = \"p\"\n"
    extra d
    return { root := d, lakefile := d / "lakefile.toml", name := "p", toolchain? := none }
  let w1 ← mkWs "main" fun d => IO.FS.writeFile (d / "BlueprintMain.lean") ""
  let w2 ← mkWs "vbp" fun d => IO.FS.writeFile (d / "VbpMain.lean") ""
  let w3 ← mkWs "dir" fun d => IO.FS.createDirAll (d / "blueprint")
  let w4 ← mkWs "manifest" fun d => IO.FS.writeFile (d / "lake-manifest.json")
    "{\"packages\": [{\"name\": \"VersoBlueprint\", \"type\": \"git\"}]}"
  let w5 ← mkWs "none" fun d => IO.FS.writeFile (d / "lake-manifest.json") "{\"packages\": [{\"name\": \"mathlib\"}]}"
  let i1 ← w1.blueprint?
  let i2 ← w2.blueprint?
  let i3 ← w3.blueprint?
  let i4 ← w4.blueprint?
  let i5 ← w5.blueprint?
  check "B1 Workspace.blueprint?: BlueprintMain.lean, VbpMain.lean, blueprint/, the manifest; none"
    ((i1.map (·.mainFile)) == some (w1.root / "BlueprintMain.lean") &&
     (i2.map (·.mainFile)) == some (w2.root / "VbpMain.lean") &&
     (i3.map (·.mainFile)) == some (w3.root / "blueprint") &&
     (i4.map (·.mainFile)) == some (w4.root / "lake-manifest.json") && i5.isNone &&
     (i1.map (·.outDir)) == some (w1.root / "_out" / "site" / "html-multi")) s!"{repr i1} {repr i4} {repr i5}"
  try IO.FS.removeDirAll base catch _ => pure ()
  -- 3. the reducer
  let s0 := gui #[tdoc "/w/Main.lean"]
  let (b1, c1) := Command.blueprintBuild.run s0
  check "B1 Blueprint: Build emits Cmd.blueprint .build and shows the Build tab"
    (c1 == #[.blueprint .build] && b1.panel.tab == .build) s!"{repr c1}"
  let (_, c2) := Command.blueprintServe.run s0
  check "B1 Blueprint: Build and Serve emits Cmd.blueprint .serve" (c2 == #[.blueprint .serve]) s!"{repr c2}"
  let (c3s, c3) := Command.buildCancel.run s0
  check "B1 Build: Cancel while idle says No build running" (c3.isEmpty && c3s.message == "No build running") c3s.message
  let (_, c4) := Command.buildCancel.run (withRunning s0)
  check "B1 Build: Cancel while running emits Cmd.blueprint .cancelBuild" (c4 == #[.blueprint .cancelBuild]) s!"{repr c4}"
  let (c5s, c5) := Command.blueprintStop.run s0
  check "B1 Blueprint: Stop Server with no server says so" (c5.isEmpty && c5s.message == "No blueprint server running") c5s.message
  -- the bridge's update: detection, then the server's URL (with a build update in the same one)
  let u0 : EngineUpdate := { blueprint := some { detected? := some true, outDir? := some "/w/_out/site/html-multi" } }
  let s1 := s0.applyEngineUpdate u0
  check "B1 detected: the GUI status item `§ blueprint`"
    (s1.blueprint.detected && s1.blueprint.statusItem == "§ blueprint" &&
     ((statusText s1).splitOn "§ blueprint").length > 1) (statusText s1)
  let bd : BuildData := { lines := #["Preview URL: http://127.0.0.1:8123/"], running := true, kind := .blueprintServe }
  let bu : BlueprintUpdate := { serving? := some true, url? := some (some "http://127.0.0.1:8123/"), building? := some false }
  let u1 : EngineUpdate := { build := some bd, blueprint := some bu }
  let s2 := s1.applyEngineUpdate u1
  check "B1 blueprintApply: the URL and `§ blueprint :8123` (with a build update in the same update)"
    (s2.blueprint.url? == some "http://127.0.0.1:8123/" && s2.blueprint.serving &&
     s2.blueprint.statusItem == "§ blueprint :8123" && ((statusText s2).splitOn "§ blueprint :8123").length > 1 &&
     s2.build.visible) (statusText s2)
  let tui : State := { docs := #[tdoc "/w/Main.lean"], cols := 120, rows := 30 }
  let t2 := (tui.applyEngineUpdate u0).applyEngineUpdate u1
  check "B1 the plain bar's ` | blueprint :8123`" (((statusText t2).splitOn " | blueprint :8123").length > 1) (statusText t2)
  let tcol := ((RunChrome.findSubLast (statusText t2) "blueprint :8123").getD 0) + 2
  check "B1 the plain bar's item is clickable" (RunChrome.statusHit t2 tcol == some .blueprint) s!"{tcol}"
  let (o1s, o1) := Command.blueprintOpenBrowser.run s2
  check "B1 Open in Browser while serving: Cmd.openUrl" (o1 == #[.openUrl "http://127.0.0.1:8123/"]) s!"{repr o1} {o1s.message}"
  let (o2s, o2) := Command.blueprintOpenBrowser.run s1
  check "B1 Open in Browser while not serving: serve, the open pending"
    (o2 == #[.blueprint .serve] && o2s.blueprint.pendingOpen.isSome) s!"{repr o2}"
  let (o3s, o3) := update (o2s.applyEngineUpdate u1) (.tick 1000)
  check "B1 the pending open opens the URL when it arrives (blueprintKick)"
    (o3.contains (.openUrl "http://127.0.0.1:8123/") && o3s.blueprint.pendingOpen.isNone) s!"{repr o3}"
  let (_, w1c) := Command.blueprintOpenWeb.run s2
  check "B1 Open in Web View (GUI-only): B3's window on the served URL"
    (Command.guiOnly .blueprintOpenWeb && w1c == #[.io (.webOpen "http://127.0.0.1:8123/" "Blueprint")]) s!"{repr w1c}"
  let (w2s, w2c) := Command.blueprintOpenWeb.run s1
  let (_, w3c) := update (w2s.applyEngineUpdate u1) (.tick 1000)
  check "B1 Open in Web View while not serving: serve, then the window when the URL arrives"
    (w2c == #[.blueprint .serve] && w3c.contains (.io (.webOpen "http://127.0.0.1:8123/" "Blueprint"))) s!"{repr w3c}"
  let (op, opc) := Command.blueprintOpen.run s2
  check "B1 Blueprint: Open placeholder names the site and opens the served page"
    ((op.message.splitOn "/w/_out/site/html-multi").length > 1 && opc == #[.openUrl "http://127.0.0.1:8123/"]) op.message
  check "B1 commands: titles and the palette"
    (Command.blueprintServe.title == "Blueprint: Build and Serve" && Command.buildCancel.title == "Build: Cancel" &&
     Command.all.contains .blueprintWorkQueue && Command.all.contains .buildCancel) ""
  -- 4. the panel button row
  check "B1 Panel.buttonAt: [Cancel] at columns 1..8 while running"
    (Panel.buttonAt .build 1 true == some .buildCancel && Panel.buttonAt .build 8 true == some .buildCancel &&
     Panel.buttonAt .build 0 true == none && Panel.buttonAt .build 9 true == none &&
     Panel.buttonAt .build 3 false == none && Panel.buttonAt .problems 3 true == none) ""
  let g := withRunning s0
  let l := layout g
  check "B1 script cells: [Cancel] is the panel's body row 0, the status item"
    (l.panel.y + 1 == scriptCancel.2 && l.panel.x + 1 ≤ scriptCancel.1 && scriptCancel.1 < l.panel.x + 9 &&
     g.panelButtonAt? scriptCancel.1 scriptCancel.2 == some .buildCancel &&
     RunChrome.statusHit (g.applyEngineUpdate u0) scriptStatus.1 == some .blueprint)
    s!"panel {repr l.panel} status {statusText (g.applyEngineUpdate u0)}"
  let scr := render g 140 40
  let rowText := String.ofList ((List.range 140).map fun c => (scr.get scriptCancel.2 c).ch)
  check "B1 the button row is drawn" ((rowText.splitOn "[Cancel]").length > 1) rowText
  let (pc, pcc) := update g (.mouse { kind := .press, button := .left, col := scriptCancel.1, row := scriptCancel.2 })
  check "B1 a press on [Cancel] cancels the build" (pcc.contains (.blueprint .cancelBuild)) s!"{repr pcc} {pc.message}"
  -- 5. the menu
  let bpTitles := ((IdeilGui.Menu.menus.find? (·.1 == "Blueprint")).map fun (_, es) => es.map (·.title)).getD #[]
  check "B1 menu: Blueprint = Build, Build and Serve, Stop Server, —, Open, Open in Web View, Open in Browser, —, Work Queue"
    (bpTitles == #["Build", "Build and Serve", "Stop Server", "", "Open", "Open in Web View", "Open in Browser", "", "Work Queue"])
    s!"{bpTitles}"
  match Script.parse "menu Blueprint Build\nmenu View Cancel Build\nmenu Blueprint Stop Server" with
  | .ok steps =>
    check "B1 script: menu Blueprint Build / View Cancel Build / Blueprint Stop Server resolve"
      (steps == #[.input #[.app (.command .blueprintBuild)], .input #[.app (.command .buildCancel)],
                  .input #[.app (.command .blueprintStop)]]) s!"{repr steps}"
  | .error e => check "B1 script: menu steps" false e
  -- 6. the stub: a hand over [Cancel]; the status item drawn
  let r ← Stub.new 140 40
  let b := Stub.backend r
  r.pointerRef.set (some scriptCancel)
  let some sh ← step b {} { st := g } | check "B1 stub step" false ""; return
  let some _ ← step b {} sh | check "B1 stub step 2" false ""; return
  let log ← Stub.take r
  check "B1 stub: cursor-shape pointing-hand over [Cancel]" (log.contains "cursor-shape pointing-hand")
    s!"{log.filter (·.startsWith "cursor-shape")}"
  let r2 ← Stub.new 140 40
  let some _ ← step (Stub.backend r2) {} { st := (g.applyEngineUpdate u0).applyEngineUpdate u1 } | check "B1 stub step 3" false ""; return
  let log2 ← Stub.take r2
  check "B1 stub: the status item is drawn" (log2.any fun x => (x.splitOn "blueprint :8123").length > 1)
    s!"{log2.size}"
  -- 7. the mouse-only script
  let script ← IO.FS.readFile "tests/gui/blueprint_build_mouse.txt"
  check "B1 script: mouse-only steps, the pinned cells"
    ((Script.parse script).toOption.any (·.size > 5) && (script.splitOn "\n").all (fun ln =>
      let w := (ln.trimAscii.toString.splitOn " ").head!
      w.isEmpty || w.startsWith "#" || ["wait", "move", "mouse", "menu", "resize", "shot", "quit"].contains w) &&
     (script.splitOn s!"mouse press {scriptCancel.1} {scriptCancel.2}").length > 1 &&
     (script.splitOn s!"mouse press {scriptStatus.1} {scriptStatus.2}").length > 1) ""

end B1Blueprint
