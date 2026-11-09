import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Keys
import IdeilGui.Menu
import Ideil.Project.Session
import Ideil.UI.EngineBridge

/-! F-1 of round 4 (QA-1 fix pass, `docs/qa/BUGS.md` QA7-101..116), run from `LeanTests/Gui.lean`'s
`main`: documents sent to the running app (`Backend.pollOpen` → `AppMsg.openPaths`), the raw
Ctrl-\ / Cmd-\ key events, the path prompt's typed folder (`typedPath`, `checkPath`,
`pathMissing`), `/` refused, temporary directories, Open File with no folder, the session file
ignored once, the restored horizontal scroll, Markdown autolinks, the theme name after Cancel, the
picker wheel's direction, the status items of special tabs, the 80-column palette's tag, the
infoview auto-show width, a press in the other group, the engine with no Lean tab, the empty
sidebar's `[Open Folder…]`. docs/decisions/WP4-F1-fixes.md. -/

namespace F1Round4

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

abbrev Check := String → Bool → String → IO Unit

private def evs (s : State) (es : List Event) : State × Array Cmd :=
  es.foldl (fun (s, cs) e => let (s', c) := update s e; (s', cs ++ c)) (s, #[])
private def key (k : Key) (m : Mods := {}) : Event := .key k m
private def hasJob (cs : Array Cmd) (f : AppJob → Bool) : Bool :=
  cs.any fun | .io j => f j | _ => false
private def opens (cs : Array Cmd) : Array String :=
  cs.filterMap fun | .openFile p _ _ => some p.toString | _ => none
private def tdoc (p : String) (text : String := "a\nb\nc") : EditorDoc :=
  { doc := { path := p }, buf := Buffer.ofString text }
private def press (c r : Nat) : Event := .mouse { kind := .press, button := .left, col := c, row := r }
private def release (c r : Nat) : Event := .mouse { kind := .release, button := .left, col := c, row := r }

/-- The GUI state (140×40, sidebar, command bar and chrome on). -/
def gui (docs : Array EditorDoc) (root : System.FilePath := "") (cols := 140) (rows := 40) : State :=
  let s : State := { docs, cols, rows, isGui := true }
  let s := { s with tree := if root.toString.isEmpty then { cwd := "/" } else FileTree.ofRoot root "/",
                    prefs := { s.prefs with sidebar := true } }.initTheme {}
  ((s.withBar none (some "on")).withChrome (some "on")).ensureVisible

def run (check : Check) : IO Unit := do
  -- QA7-101: documents sent to the running app
  let s0 := gui #[tdoc "/w/a.lean"] "/w"
  let (o1, oc1) := update s0 (.app (.openPaths #[("/x/proj", true), ("/x/proj/B.lean", false)]))
  check "F1 QA7-101 openPaths: a folder becomes the workspace, then the file opens"
    (o1.tree.root == "/x/proj" && hasJob oc1 (· matches .recordProject _) && opens oc1 == #["/x/proj/B.lean"])
    s!"{o1.tree.root} {opens oc1}"
  let (_, oc2) := update s0 (.app (.openPaths #[("/w/c.lean", false)]))
  check "F1 QA7-101 openPaths: a file alone opens in the current workspace"
    (opens oc2 == #["/w/c.lean"] && !hasJob oc2 (· matches .recordProject _)) s!"{opens oc2}"
  -- the stub's pollOpen through one loop step (the readInput path): a real folder and file
  let fx ← IO.FS.realPath "tests/fixtures"
  let r ← Stub.new 140 40
  r.openRef.set #[(fx / "split").toString, (fx / "ok.lean").toString, "/nonexistent/f1"]
  let some sh ← step (Stub.backend r) {} { st := s0 } | check "F1 QA7-101 step" false ""; return
  check "F1 QA7-101 stub pollOpen → openPaths: the folder is the root, the missing path is skipped"
    (sh.st.tree.root == fx / "split") s!"{sh.st.tree.root}"
  let ps ← openPathsOf "" #[(fx / "ok.lean").toString]
  check "F1 QA7-101 openPathsOf: a file with no folder open brings its folder first"
    (ps.size == 2 && ps[0]!.2 && !ps[1]!.2 && ps[1]!.1 == fx / "ok.lean") s!"{repr ps}"
  -- QA7-104: the raw GLFW key events (KEY_BACKSLASH 92 with Ctrl, with Cmd) split
  let ctrlBs := Keys.decodeEvents #[92 ||| Keys.ctrlBit]
  let cmdBs := Keys.decodeEvents #[92 ||| Keys.ctrlBit ||| Keys.cmdBit]
  check "F1 QA7-104 Ctrl-\\ and Cmd-\\ decode to .ctrl '\\\\'"
    (ctrlBs == #[key (.ctrl '\\') { ctrl := true }] && cmdBs == #[key (.ctrl '\\') { ctrl := true, cmd := true }])
    s!"{repr ctrlBs} {repr cmdBs}"
  let t0 := gui #[tdoc "/w/sample.toml"] "/w"
  let (t1, _) := evs t0 ctrlBs.toList
  let (t2, _) := evs t0 cmdBs.toList
  check "F1 QA7-104 Ctrl-\\ / Cmd-\\ split the editor" (t1.isSplit && t2.isSplit) ""
  -- QA7-103: the typed path
  check "F1 QA7-103 typedPath: an absolute path after the prefilled one starts at /"
    (typedPath "/private/tmp//tmp/rok" == "/tmp/rok" && typedPath "/private/tmp/rok" == "/private/tmp/rok") ""
  let (p0, _) := s0.pathPrompt .folder (some "/private/tmp")
  let (p1, _) := evs p0 ("/tmp/rok".toList.map (key ∘ .char))
  let (p2, pc2) := update p1 (key .enter)
  check "F1 QA7-103 Enter on a typed folder asks the shell to check it (no switch yet)"
    (hasJob pc2 (· == .checkPath .folder "/tmp/rok") && p2.tree.root == "/w") s!"{p2.tree.root}"
  let (p3, _) := update p2 (.app (.pathMissing "/private/tmprok"))
  let q3 := match p3.overlay with | some (.quickPick q) => some q | _ => none
  check "F1 QA7-103 a missing folder: message, the prompt again with the typed path, not recorded"
    (p3.message == "No such folder: /private/tmprok" && (q3.map (·.query)) == some "/private/tmprok" &&
     p3.tree.root == "/w" && !p3.recentProjects.contains "/private/tmprok") s!"{p3.message}"
  -- QA7-105: `/` is not a workspace
  let (r1, rc1) := s0.setWorkspace "/"
  check "F1 QA7-105 / is refused (no switch, not recorded)"
    (r1.tree.root == "/w" && !hasJob rc1 (· matches .recordProject _) && r1.message.startsWith "Not opening /") r1.message
  -- QA7-113: Open File with no folder; temporary directories
  let n0 := gui #[tdoc "/tmp/x.lean"]
  let (_, nc) := n0.pathPicked .file (.picked "/tmp/qa1/fx/ok.lean")
  check "F1 QA7-113 Open File with no folder asks for the file's project first"
    (hasJob nc (· == .checkPath .file "/tmp/qa1/fx/ok.lean") && (opens nc).isEmpty) ""
  let (_, nc2) := s0.pathPicked .file (.picked "/w/b.lean")
  check "F1 QA7-113 with a folder open the file just opens" (opens nc2 == #["/w/b.lean"]) ""
  check "F1 QA7-113 the temporary directories themselves are temporary"
    (Ideil.Project.Tree.isTempPath none "/private/tmp" && Ideil.Project.Tree.isTempPath none "/tmp" &&
     Ideil.Project.Tree.isTempPath (some "/var/folders/x/T/") "/var/folders/x/T" &&
     !Ideil.Project.Tree.isTempPath none "/private/tmpx") ""
  -- QA7-106: a session file ignored once, kept aside
  check "F1 QA7-106 ignoreReason"
    (Session.ignoreReason "version = 7\nroot = /x\n" == "version 7 (this IDEIL reads version 1)" &&
     Session.ignoreReason "garbage" == "unreadable (no version line)") ""
  let tmp ← IO.FS.createTempDir
  let f := tmp / "abc"
  IO.FS.writeFile f "version = 7\nroot = /x\n"
  let l1 ← Ideil.Project.Session.loadFrom f "/x"
  let why ← Ideil.Project.Session.takeIgnored
  let again ← Ideil.Project.Session.takeIgnored
  check "F1 QA7-106 loadFrom: ignored, moved to .bad, the reason said once"
    (l1.isNone && !(← f.pathExists) && (← (tmp / "abc.bad").pathExists) && why.startsWith "version 7" && again.isEmpty) why
  let (m1, _) := update s0 (.app (.sessionIgnored why))
  check "F1 QA7-106 the message" (m1.message == s!"session file ignored: {why}") m1.message
  -- QA7-107: a restored cursor column does not scroll the GUI's first view (initialState at 0 × 0)
  let proj := tmp / "proj"
  IO.FS.createDirAll proj
  IO.FS.writeFile (proj / "A.lean") ("-- " ++ String.ofList (List.replicate 100 'x') ++ "\n")
  let root ← Ideil.Project.Tree.rootOfDir proj
  let sdir := tmp / "sessions"
  let sess : Session := { root := root.toString, tabs := #[{ path := (root / "A.lean").toString, line := 0, col := 60 }] }
  discard <| Ideil.Project.Session.saveTo (Ideil.Project.Session.fileIn sdir (← Ideil.Project.Session.canonical root.toString)) sess
  Ideil.Project.Session.testDir.set (some sdir)
  try
    let st ← initialState #[] "" 0 0 (root? := some proj)
    let g := ({ st with cols := 140, rows := 40, isGui := true }).ensureVisible
    check "F1 QA7-107 restored at column 60: column 1 stays visible in a wide pane"
      (st.buf.cursor.col == 60 && g.scrollCol == 0) s!"{st.buf.cursor.col} {st.scrollCol} {g.scrollCol}"
  finally
    Ideil.Project.Session.testDir.set none
  -- QA7-108: Markdown autolinks
  check "F1 QA7-108 <http://…> is a link, <span> stays HTML"
    (Ideil.Lang.MarkdownLex.inlines "open <http://localhost:8000>." ==
       #[.text "open ", .link "http://localhost:8000" "http://localhost:8000", .text "."] &&
     Ideil.Lang.MarkdownLex.inlines "<span>x" == #[.html "<span>", .text "x"] &&
     Ideil.Lang.MarkdownLex.isAutolink "a@b.org" && !Ideil.Lang.MarkdownLex.isAutolink "a b:c") ""
  -- QA7-109: Cancel with the colour unchanged gives the theme its name back
  let th0 := (gui #[tdoc "/w/a.lean"] "/w")
  let (th1, _) := Command.run .openThemeEditor th0
  let (th2, _) := th1.openPicker .fg
  let name0 := th2.themeSpec.name
  let some pk := th2.cur.themeEd.picker | check "F1 QA7-109 picker" false ""; return
  let some stp := pk.wheel th2.cur.themeEd.flagsCol 3 ColorPicker.hueRow true false | check "F1 QA7-109 wheel" false ""; return
  let (th3, _) := th2.pickerStep stp
  let some pk3 := th3.cur.themeEd.picker | check "F1 QA7-109 picker 3" false ""; return
  let (th4, _) := th3.pickerStep { picker? := none, flagsCol := 0, style? := some pk3.orig }
  check "F1 QA7-109 Cancel: the style and the name (no `(edited)`) come back"
    (th3.themeSpec.name.endsWith "(edited)" && th4.themeSpec.name == name0 &&
     th4.themeSpec == th2.themeSpec) s!"{th3.themeSpec.name} → {th4.themeSpec.name}"
  -- QA7-110: the wheel raises a value
  let fieldX := ((ColorPicker.fieldCells.find? (·.1 == .r)).map (·.2.1)).getD 0 + 2
  let rUp := (pk.wheel 0 fieldX ColorPicker.fieldRow true false).bind (·.picker?) |>.map (·.rgb.1)
  check "F1 QA7-110 wheel up on R raises it" (rUp == some (pk.rgb.1 + 1)) s!"{pk.rgb.1} {rUp}"
  -- QA7-111: special tabs have no text items
  let (w1, _) := s0.openWelcome
  check "F1 QA7-111 Welcome / theme tab: no Spaces / UTF-8 / LF / {} item"
    (Chrome.statusRightParts w1 == #[] && Chrome.statusRightParts th1 == #[] &&
     (Chrome.statusRightParts s0).size == 4) s!"{Chrome.statusRightParts w1}"
  -- QA7-112: the 80-column palette keeps `recently used`
  let pal0 := { (gui #[tdoc "/w/a.lean"] "/w" 80 24) with isGui := false }.withCommandMru true #["save", "findInFiles", "openRecent"]
  let (pal1, _) := pal0.menuCommand .palette
  let rowsTxt := (List.range 24).map (render pal1 80 24).rowText
  let mruRows := rowsTxt.filter fun t => (t.splitOn "Find in Files").length > 1 || (t.splitOn "File: Save").length > 1
  check "F1 QA7-112 each MRU row says `recently used` (or `recent`) at 80 columns"
    (mruRows.length ≥ 2 && mruRows.all fun t => (t.splitOn "recent").length > 1) s!"{mruRows}"
  -- QA7-114: a widened infoview auto-shows narrower when the wide one does not fit
  let lp : LayoutPrefs := { infoWidth := 55, sidebar := true }
  check "F1 QA7-114 autoInfoWidth: 55 does not fit at 140 with the sidebar, a narrower one does"
    (!Layout.infoAutoFits lp 140 && (Layout.autoInfoWidth lp 140).any (fun w => w < 55 && w ≥ 40) &&
     Layout.autoInfoWidth { lp with infoWidth := 40 } 140 == (if Layout.infoAutoFits { lp with infoWidth := 40 } 140 then some 40 else none))
    s!"{Layout.autoInfoWidth lp 140}"
  -- QA7-115: a press in the unfocused (left) group focuses it in the same update
  let sp0 := gui #[tdoc "/w/sample.toml" "a\nb\nc\nd\ne\nf\ng"] "/w"
  let (sp1, _) := update sp0 (.app (.command .splitEditor))
  let l := layout sp1
  let lx := (if l.text2.isEmpty then l.text else l.text2)
  let (sp2, _) := evs sp1 [press (lx.x + 5) (lx.y + 3), release (lx.x + 5) (lx.y + 3)]
  check "F1 QA7-115 a click into the other group focuses it: status name and title follow"
    (sp1.cur.untitled && sp2.cur.doc.path.toString == "/w/sample.toml" && guiTitle sp2 == "sample.toml — IDEIL")
    s!"{sp2.cur.doc.path} {guiTitle sp2}"
  -- QA7-116: no tab needs an engine once the only Lean tab became TOML
  let e0 := gui #[{ tdoc "/w/lakefile.toml" with lang := .lean }] "/w"
  let (e1, ec1) := RunLang.setLang e0 .toml
  check "F1 QA7-116 a tab changed away from Lean: no tab needs the engine, .docSwitched"
    (EngineBridge.anyEngineTab e0 && !EngineBridge.anyEngineTab e1 && ec1.any (· matches .docSwitched)) ""
  -- W1 open issue: the empty sidebar's [Open Folder…]
  let b0 := gui #[tdoc "/tmp/x.lean"]
  let lb := layout b0
  let scr := render b0 140 40
  let (_, bc) := update b0 (press (lb.sidebar.x + 3) lb.sidebar.y)
  check "F1 W1: no folder open: the sidebar shows [Open Folder…], a press opens the folder dialog"
    (!lb.sidebar.isEmpty && (scr.rowText lb.sidebar.y).startsWith " [Open Folder…]" &&
     hasJob bc (· matches .pickPath .folder _)) s!"{scr.rowText lb.sidebar.y}"

end F1Round4
