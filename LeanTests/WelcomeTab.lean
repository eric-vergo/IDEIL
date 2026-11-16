/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Render
import IdeilGui.Script
import IdeilGui.Menu
import Ideil.UI.Launch
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import LeanTests.Support.Mouse

/-!
# Welcome tab and workspace switch

Checks of the Welcome tab, Open Folder / File / Recent and the workspace switch, run from
`LeanTests/Gui.lean`'s `main`: `Workspace.find?` on a folder, `initialState` with no file, the
reducer (`State.setWorkspace`, the path prompt, the recent lists' `×`, Close Folder), the stub
backend (pointer, the native dialog's answer), the menus, and the cells
`tests/gui/welcome_mouse.txt` presses (`docs/decisions/WP4-W1-welcome-workspace.md`).
-/

namespace WelcomeTab

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check evs hasJob withTempDir)
open LeanTests.Support.Mouse (click mouse press release)

private def key (k : Key) : Event := .key k {}

private def pick? (s : State) : Option QuickPickState :=
  match s.overlay with | some (.quickPick q) => some q | _ => none

private def labels (q : QuickPickState) : Array String :=
  q.filtered.map fun (i, _) => (q.items[i]?.map (·.label)).getD ""

/-- The GUI the script resizes to (140×40, sidebar, command bar and chrome on), on the Welcome
tab with the workspace `/w/start` (the script's working directory). -/
def gui (root : System.FilePath := "/w/start") : State :=
  let s : State := { State.ofDoc {} 140 40 with isGui := true, tree := FileTree.ofRoot root root }
  let s := { s with docs := #[Welcome.doc s], prefs := { s.prefs with sidebar := true } }.initTheme
      {}
  ((s.withBar none).withChrome (some "on")).ensureVisible

/-- The cells `tests/gui/welcome_mouse.txt` uses (140×40), each checked below by replaying the
script on `gui`. -/
structure ScriptCells where
  /-- Welcome rows with one tab (text area from row 2): Open Folder… 5, Open File… 6, New File 7. -/
  openFileRow : Nat × Nat := (40, 6)
  /-- The Welcome tab's New File row (one tab). -/
  newFileRow : Nat × Nat := (40, 7)
  /-- With two tabs the tab bar takes row 2: Open Folder… is row 6. -/
  openFolderRow2 : Nat × Nat := (40, 6)
  /-- The path prompt hangs under the bar's centre box: two title rows, items from row 3. -/
  promptOpenThis : Nat × Nat := (50, 3)
  /-- The path prompt's parent-folder row. -/
  promptUp : Nat × Nat := (50, 4)
  /-- The path prompt's project row. -/
  promptProj : Nat × Nat := (50, 5)
  /-- The tree after the switch: the root row 1, `A.lean` row 2. -/
  treeRoot : Nat × Nat := (5, 1)
  /-- The tree's `A.lean` row. -/
  treeFile : Nat × Nat := (5, 2)
  /-- The tree root's context menu (opened by the right press at `treeRoot`): its second row. -/
  openAsWorkspace : Nat × Nat := (8, 3)
  /-- After Close Folder (three tabs): the Recent projects row and its `×`. -/
  projectClose : Nat × Nat := (105, 11)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- 1. Workspace.find? on a folder with its own lakefile is that folder (it started at its parent)
  withTempDir fun tmp => do
    IO.FS.createDirAll (tmp / "inner" / "Mathlib")
    IO.FS.writeFile (tmp / "inner" / "lakefile.toml") "name = \"inner\"\n"
    IO.FS.writeFile (tmp / "inner" / "A.lean") "def a := 1\n"
    let w ← Ideil.Project.find? (tmp / "inner")
    let wf ← Ideil.Project.find? (tmp / "inner" / "A.lean")
    let r1 ← Ideil.Project.Tree.rootOfDir (tmp / "inner" / "Mathlib")
    let r2 ← Ideil.Project.Tree.rootOfDir tmp
    check "W1 Workspace.find?: a folder with its own lakefile is its own root (and a file in it)"
      ((w.map (·.root)) == some (tmp / "inner") && (wf.map (·.root)) == some (tmp / "inner"))
          s!"{repr (w.map (·.root))}"
    check "W1 Tree.rootOfDir: a subfolder goes up to its workspace, a plain folder is itself"
      (r1 == Path.normPath (tmp / "inner") && r2 == Path.normPath tmp) s!"{r1} {r2}"
    check "W1 Launch.splitArgs: the first folder is the root, the rest are files"
      ((← Launch.splitArgs
            [(tmp / "inner" / "A.lean").toString, (tmp / "inner").toString, "x.lean"]) ==
        (some (tmp / "inner"), [(tmp / "inner" / "A.lean").toString, "x.lean"])) ""
    check "W1 FileTree.readOnlyUnder (= EngineBridge.readOnlyTarget)"
      (!FileTree.readOnlyUnder "/w" "/w/A.lean" && FileTree.readOnlyUnder "/w" "/v/A.lean" &&
       FileTree.readOnlyUnder "/w" "/w/.lake/packages/x/B.lean" &&
       !FileTree.readOnlyUnder "/w" "/w" &&
       EngineBridge.readOnlyTarget "/w" "/v/A.lean") ""
    -- 2. initialState with no file: one read-only Welcome tab, three actions (a temp root is not
    -- recorded, the recent lists are off in the tests)
    let st ← initialState #[] "" 100 30 (some (tmp / "inner"))
    let its := Welcome.items st
    check
        "W1 initialState #[]: one Welcome tab, read-only, items = the 3 actions, the folder's tree"
      (st.docs.size == 1 && st.cur.kind == .welcome && st.cur.readOnly && its.size == 3 &&
       its == Welcome.actions.map .action && st.tree.root == Path.normPath (tmp / "inner") &&
       st.prefs.sidebar) s!"{st.docs.size} {its.size} {st.tree.root}"
    let scr := render st 100 30
    let txt := String.intercalate "\n"
        (scr.cells.toList.map fun row => String.ofList (row.toList.map (·.ch)))
    check "W1 Welcome draws the product line, the actions and the headers; no cursor"
      ((txt.splitOn Welcome.productLine).length > 1 && (txt.splitOn "Open Folder…").length > 1 &&
       (txt.splitOn "Recent projects").length > 1 && scr.cursor.isNone) ""
    -- 3. Down Down Enter: New File; the untitled tab takes the Welcome tab's place
    let (s3, c3) := evs st [key .down, key .down, key .enter]
    check "W1 Down Down Enter runs New File (a tab opens, the Welcome tab closes)"
      (s3.docs.size == 1 && s3.cur.untitled && s3.cur.kind == .text && c3.contains .docSwitched)
          s!"{s3.docs.size}"
    -- the infoview stays hidden on the Welcome tab, with its message
    let (si, _) :=
        Command.toggleInfoview.run { st with prefs := { st.prefs with infoview := false } }
    check "W1 the infoview is hidden on the Welcome tab" ((layout si).infoview.isEmpty &&
      (si.message.splitOn "Welcome tab").length > 1) si.message
    -- 4. a project row: the root changes, the project is recorded, the engine hears of the switch
    let sp := { st with recentProjects := #["/p/rok"] }.refreshWelcome
    let (s4, c4) := evs sp [key .down, key .down, key .down, key .enter]
    check "W1 a Recent projects row: setWorkspace (root, recordProject, docSwitched)"
      (s4.tree.root == "/p/rok" && hasJob c4 (· matches .recordProject _) &&
          c4.contains .docSwitched &&
       s4.recentProjects[0]? == some ("/p/rok" : System.FilePath)) s!"{s4.tree.root} {repr c4}"
    -- 5. the switch rule: a clean outside tab becomes read-only, a modified one stays writable
    let mk (p : String) (dirty : Bool) : EditorDoc :=
        { doc := { path := p, dirty }, buf := Buffer.ofString "x" }
    let s5 : State := { State.ofDoc (mk "/a/A.lean" false) 120 30 with
      docs := #[mk "/a/A.lean" false, mk "/a/B.lean" true, mk "/b/C.lean" false,
                { mk "/z/Lib.lean" false with readOnly := true }], tree :=
                          FileTree.ofRoot "/a" "/a" }
    let (s6, c6) := s5.setWorkspace "/b"
    let d := s6.docs
    check
        "W1 setWorkspace: clean outside tab read-only, modified one writable, inside one untouched"
      (d[0]!.readOnly && d[0]!.roByWorkspace && !d[1]!.readOnly && d[1]!.roByWorkspace &&
       !d[2]!.readOnly && !d[2]!.roByWorkspace && d[3]!.readOnly && !d[3]!.roByWorkspace &&
       s6.tree.root == "/b" && s6.scan.isNone && c6.contains .docSwitched &&
       (s6.message.splitOn "1 tab outside it is read-only; 1 modified one stays editable").length >
       1) s6.message
    let s7 := { s6 with active := 1 }.markSaved { path := "/a/B.lean" }
    check "W1 markSaved re-applies the rule: the saved outside tab becomes read-only"
      (s7.docs[1]!.readOnly && s7.docs[1]!.roByWorkspace) ""
    let (s8, _) := s7.setWorkspace "/a"
    check
        "W1 back to the first root: the workspace's read-only tabs are writable again (P7's stays)"
      (!s8.docs[0]!.readOnly && !s8.docs[1]!.readOnly && s8.docs[2]!.readOnly &&
          s8.docs[3]!.readOnly &&
       !s8.docs[0]!.roByWorkspace) ""
    -- 6. the bar box: `file — <root>`
    let (g6, _) := (gui).setWorkspace "/w/proj"
    let l6 := layout g6
    let bar := render g6 140 40
    let barText := String.ofList ((bar.cells[l6.barBox.y]!).toList.map (·.ch))
    check "W1 the bar box names the new root" ((barText.splitOn "Welcome — proj").length > 1)
        barText
    -- 7. no dialog: the path prompt; its listing; Tab completes; Enter opens
    let (p1, _) := (State.ofDoc {} 100 30).pathPicked .folder .unsupported
    let p1 := { p1 with tree := { cwd := "/" } }
    check "W1 pathPicked .folder .unsupported opens the path prompt"
      ((pick? p1).any fun q => q.pathDir?.isSome && q.pathKind == .folder) ""
    let (p2, c2) := (State.ofDoc {} 100 30).pathPrompt .folder (some "/w")
    check "W1 the path prompt lists its folder" (hasJob c2 (· == .listDir "/w") &&
      ((pick? p2).map labels) == some #["[Open this folder]", ".."]) s!"{(pick? p2).map labels}"
    let (p3, _) :=
        update p2 (.app (.dirLoaded "/w" #[("Mathlib", true), ("Other", true), ("x.lean", false)]))
    check "W1 .dirLoaded fills the rows (folders only for Open Folder)"
      (((pick? p3).map labels) == some #["[Open this folder]", "..", "Mathlib/", "Other/"])
          s!"{(pick? p3).map labels}"
    let (p4, c4') :=
        evs p3 [key (.char '/'), key (.char 'w'), key (.char '/'), key (.char 'M'), key (.char 'a')]
    check "W1 a typed folder is listed" (hasJob c4' (· == .listDir "/w")) s!"{repr c4'}"
    let (p4, _) :=
        update p4 (.app (.dirLoaded "/w" #[("Mathlib", true), ("Other", true), ("x.lean", false)]))
    check "W1 typing filters by the name after the last /"
        (((pick? p4).map labels) == some #["Mathlib/"])
      s!"{(pick? p4).map labels} {(pick? p4).map (·.query)}"
    let (p5, c5) := update p4 (key .tab)
    check "W1 Tab completes Ma → Mathlib/ (and lists it)"
      (((pick? p5).map (·.query)) == some "/w/Mathlib/" && hasJob c5 (· == .listDir "/w/Mathlib"))
          s!"{(pick? p5).map (·.query)}"
    let (p6, c6') := update p5 (key .enter)
    check "W1 Enter on [Open this folder] opens it"
        (p6.tree.root == "/w/Mathlib" && p6.overlay.isNone &&
      hasJob c6' (· matches .recordProject _)) s!"{p6.tree.root}"
    let (t1, tc1) := update p3 (key .enter)  -- `[Open this folder]` of /w selected
    check "W1 [Open this folder] → the root"
        (t1.tree.root == "/w" && hasJob tc1 (· matches .recordProject _)) ""
    -- a typed path with no row: Enter accepts it (acceptPathPick)
    let (a1, _) := evs p3 ("/q/zz".toList.map (key ∘ .char))
    -- The typed folder is checked by the shell first (`checkPath`, answer `openPaths`)
    let (a2, ac2) := update a1 (key .enter)
    let (a2, _) := update a2 (.app (.openPaths #[("/q/zz", true)]))
    check "W1 Enter on a typed path with no row opens it (acceptPathPick)"
      (a2.tree.root == "/q/zz" && hasJob ac2 (· == .checkPath .folder "/q/zz"))
          a2.tree.root.toString
    check "W1 acceptPathPick is hidden from the palette"
      (!(QuickPick.commandItems true).any (·.action == .command .acceptPathPick) &&
       (QuickPick.commandItems false).any (·.action == .command .openFolder)) ""
    -- the mouse: a press on a folder row descends, on `..` goes up
    let g0 := gui
    let (m1, _) := g0.pathPrompt .folder (some "/w")
    let (m1, _) := update m1 (.app (.dirLoaded "/w" #[("Mathlib", true)]))
    let gm := ((m1.pickGeo?).map (·.2)).getD default
    let (m2, mc2) := evs m1 (click (gm.x0 + 2) (gm.firstItem + 2))
    check "W1 a press on a folder row descends into it"
        (((pick? m2).bind (·.pathDir?)) == some "/w/Mathlib" &&
      hasJob mc2 (· == .listDir "/w/Mathlib")) s!"{repr ((pick? m2).bind (·.pathDir?))}"
    let gm2 := ((m2.pickGeo?).map (·.2)).getD default
    let (m3, _) := evs m2 (click (gm2.x0 + 2) (gm2.firstItem + 1))
    check "W1 a press on .. goes up" (((pick? m3).bind (·.pathDir?)) == some "/w") ""
    let (m4, _) := evs m3 (click (gm2.x0 + 2) gm2.firstItem)
    check "W1 a press on [Open this folder] opens it" (m4.tree.root == "/w" && m4.overlay.isNone) ""
    -- 8. the recent rows' ×: forgets the entry and writes the list
    let rs := { (gui) with recentProjects := #["/p/a", "/p/b"], recent :=
                             #["/p/a/X.lean"] }.refreshWelcome
    let lr := layout rs
    let ar := Welcome.area lr
    let rowOf (s : State) (i : Nat) : Nat :=
        (List.range 40).find? (fun y => Welcome.rowAt s lr y == some i) |>.getD 0
    let (x1, xc1) := evs rs (click (Welcome.closeCol ar) (rowOf rs 3))
    check "W1 × on a Recent projects row forgets it (saveProjects)"
      (x1.recentProjects == #[("/p/b" : System.FilePath)] &&
          hasJob xc1 (· == .saveProjects #["/p/b"]) && x1.tree.root == "/w/start")
          s!"{x1.recentProjects}"
    let (x2, xc2) := evs x1 (click (Welcome.closeCol ar) (rowOf x1 4))
    check "W1 × on a Recent files row forgets it (saveRecent)"
      (x2.recent.isEmpty && hasJob xc2 (· == .saveRecent #[])) s!"{x2.recent}"
    -- Open Recent: projects, then files; × keeps the pick open
    let (o1, _) := Command.openRecent.run { rs with docs := #[{}] }
    let q1 := (pick? o1).getD default
    check "W1 Open Recent lists projects then files, each with ×"
      (labels q1 == #["/p/a", "/p/b", "/p/a/X.lean"] && q1.items.all (·.closeAction.isSome) &&
       (q1.items.map (·.detail)) == #["project", "project", "recent"]) s!"{labels q1}"
    let go := ((o1.pickGeo?).map (·.2)).getD default
    let (o2, oc2) := evs o1 (click go.closeCol go.firstItem)
    check "W1 × in Open Recent forgets the project, the pick stays open"
      (((pick? o2).map labels) == some #["/p/b", "/p/a/X.lean"] &&
          hasJob oc2 (· matches .saveProjects _)) s!"{(pick? o2).map labels}"
    let (o3, oc3) := evs o2 (click (go.x0 + 2) go.firstItem)
    check "W1 a project row in Open Recent opens it"
        (o3.tree.root == "/p/b" && hasJob oc3 (· matches .recordProject _)) ""
    -- 9. Close Folder: no root, the Welcome tab again
    let (cw, _) := { (gui "/w/proj") with docs := #[mk "/w/proj/A.lean" false] }.closeWorkspace
    check "W1 Close Folder: no root, the Welcome tab opens, the tabs stay"
      (cw.tree.root.toString.isEmpty && cw.cur.kind == .welcome && cw.docs.size == 2)
          s!"{cw.tree.root}"
    -- 10. the menus and the tree's context menu
    check "W1 Menu.encode has Open Folder…, Open File…, Open Recent…, Close Folder, View Welcome"
      (Menu.encode.any (·.startsWith "File\tOpen Folder…\t") &&
          Menu.encode.any (·.startsWith "File\tOpen File…\t") &&
       Menu.encode.any (·.startsWith "File\tOpen Recent…\t") &&
       Menu.encode.any (·.startsWith "File\tClose Folder\t") &&
       Menu.encode.any (·.startsWith "View\tWelcome\t")) ""
    match Script.parse "menu View Welcome\nmenu File Close Folder\nmenu File Open Folder…" with
    | .ok steps =>
      check "W1 script: menu View Welcome / File Close Folder / File Open Folder… resolve"
        (steps == #[.input #[.app (.command .showWelcome)],
              .input #[.app (.command .closeWorkspace)],
                    .input #[.app (.command .openFolder)]]) s!"{repr steps}"
    | .error e => check "W1 script: menu steps" false e
    check "W1 tree context menu: a folder row has Open as Workspace, a file row not"
      ((ContextMenu.forTree "/w/d" true).any (·.action == .openFolder "/w/d") &&
       !(ContextMenu.forTree "/w/a.lean" false).any (·.title == "Open as Workspace")) ""
    -- 11. the GUI script's cells (tests/gui/welcome_mouse.txt), replayed on the pure state
    let sc : ScriptCells := {}
    let w0 := gui
    check "W1 script: hand cells are Welcome rows"
        (Welcome.clickable w0 sc.openFileRow.1 sc.openFileRow.2 &&
      Welcome.clickable w0 sc.newFileRow.1 sc.newFileRow.2 &&
      !Welcome.clickable w0 sc.newFileRow.1 (sc.newFileRow.2 + 1)) ""
    let (w1, _) := evs w0 (click sc.newFileRow.1 sc.newFileRow.2)
    check "W1 script: New File replaces the Welcome tab" (w1.docs.size == 1 && w1.cur.untitled) ""
    let (w2, _) := update w1 (.app (.command .showWelcome))
    let (w3, wc3) := evs w2 (click sc.openFolderRow2.1 sc.openFolderRow2.2)
    check "W1 script: Open Folder… on the reopened Welcome tab asks for the dialog"
      (w2.docs.size == 2 && w2.cur.kind == .welcome &&
          hasJob wc3 (· == .pickPath .folder "/w/start")) s!"{repr wc3}"
    let (w4, _) :=
        evs w3 [.app (.pathPicked .folder .unsupported), .app (.dirLoaded "/w/start" #[])]
    let (w5, _) := evs w4 (click sc.promptUp.1 sc.promptUp.2)
    check "W1 script: .. lists the work directory" (((pick? w5).bind (·.pathDir?)) == some "/w")
        s!"{(pick? w4).map labels}"
    let (w6, _) :=
        update w5 (.app (.dirLoaded "/w" #[("gui.log", false), ("proj", true), ("start", true)]))
    check "W1 script: proj/ under its cell"
        (((pick? w6).map labels) == some #["[Open this folder]", "..", "proj/", "start/"]) ""
    let (w7, _) := evs w6 (click sc.promptProj.1 sc.promptProj.2)
    let (w7, _) := update w7 (.app (.dirLoaded "/w/proj" #[("A.lean", false)]))
    let (w8, _) := evs w7 (click sc.promptOpenThis.1 sc.promptOpenThis.2)
    let (w8, _) := update w8 (.app (.dirLoaded "/w/proj" #[("A.lean", false)]))
    check "W1 script: [Open this folder] makes /w/proj the workspace"
        (w8.tree.root == "/w/proj" && w8.overlay.isNone) w8.tree.root.toString
    let (w9, wc9) := evs w8 (click sc.treeFile.1 sc.treeFile.2)
    check "W1 script: the tree's A.lean row opens it" (wc9.any (· matches .openFile _ _ _))
        s!"{repr wc9}"
    let w9 := (w9.openDoc
        { doc := { path := "/w/proj/A.lean" }, buf := Buffer.ofString "def a := 1" }).ensureVisible
    let (wa, _) := evs w9 (click sc.treeRoot.1 sc.treeRoot.2 .right)
    let mrow := match wa.overlay with | some (.contextMenu m) =>
                                        m.rowAt sc.openAsWorkspace.1
                                        sc.openAsWorkspace.2 | _ => none
    let mt := match wa.overlay with | some (.contextMenu m) =>
                                      (m.items[mrow.getD 99]?.map (·.title)).getD "" | _ => ""
    check "W1 script: Open as Workspace under its cell in the tree root's menu"
        (mt == "Open as Workspace") s!"{mt}"
    let (wb, wcb) := evs wa (click sc.openAsWorkspace.1 sc.openAsWorkspace.2)
    check "W1 script: Open as Workspace switches (to the same root)"
        (wb.tree.root == "/w/proj" && hasJob wcb (· matches .recordProject _)) ""
    let (wc, _) := update wb (.app (.command .closeWorkspace))
    let lc := layout wc
    check "W1 script: Close Folder: the Welcome tab lists proj under Recent projects, × at its cell"
      (wc.cur.kind == .welcome && wc.recentProjects == #[("/w/proj" : System.FilePath)] &&
       Welcome.onClose wc lc sc.projectClose.1 sc.projectClose.2)
       s!"{wc.docs.size} {wc.recentProjects}"
    let (wd, _) := evs wc (click sc.projectClose.1 sc.projectClose.2)
    check "W1 script: its × forgets it" (wd.recentProjects.isEmpty) ""
    -- 12. the stub backend: the hand over a Welcome row; Open Folder… through the native dialog
    let pr ← Stub.new 140 40
    let pb : Backend := { Stub.backend pr with hasDialogs := pure true }
    pr.pickRef.set (some "/tmp/x")
    pr.pointerRef.set (some sc.openFileRow)
    let some sh ← step pb {} { st := w0 } | check "W1 stub step" false ""; return
    check "W1 stub: cursor-shape pointing-hand over a Welcome row"
        ((← Stub.take pr).contains "cursor-shape pointing-hand") ""
    pr.events.set #[press 40 5, release 40 5]
    let some sh ← step pb {} sh | check "W1 stub step 2" false ""; return
    let log ← Stub.take pr
    let some sh ← step pb {} sh | check "W1 stub step 3" false ""; return
    check "W1 stub: Open Folder… asks the native dialog (pick folder <dir>), its answer is the root"
      (log.contains "pick folder /w/start" && sh.st.tree.root == "/tmp/x")
          s!"{log.filter (·.startsWith "pick")} {sh.st.tree.root}"
    -- no dialogs (the default stub): the path prompt
    let qr ← Stub.new 140 40
    let some sq ← step (Stub.backend qr) {} { st := w0, prev := none }
      | check "W1 stub step 4" false ""; return
    qr.events.set #[press 40 5, release 40 5]
    let some sq ← step (Stub.backend qr) {} sq | check "W1 stub step 5" false ""; return
    let some sq ← step (Stub.backend qr) {} sq | check "W1 stub step 6" false ""; return
    check "W1 stub: no dialogs → the path prompt" ((pick? sq.st).any (·.pathDir?.isSome) &&
      !(← Stub.take qr).any (·.startsWith "pick")) ""

end WelcomeTab
