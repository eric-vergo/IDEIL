import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Script
import Ideil.UI.EngineBridge
import Ideil.Project.Setup
import LeanTests.V3Chrome

/-! Round 5 F-3: the fixes of the QA-3 real-input pass (`docs/qa/round6/FINDINGS-3.md`, the
`QA8-3xx` rows of `docs/qa/BUGS.md`), run from `LeanTests/Gui.lean`'s `main`.
Status: `docs/status/WP5-F3.md`. -/

namespace F3Round5

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

abbrev Check := String → Bool → String → IO Unit

/-- QA8-301: manifest names → Lake's package directories, on Rokicki's and Noperthedron's
manifests (`tests/fixtures/manifests`, copies of `/tmp/rok5` / `/tmp/noper5`). -/
def packageDirs (check : Check) : IO Unit := do
  check "QA8-301 lakePackageDirName: guillemets dropped, plain names kept"
    (Ideil.Project.lakePackageDirName "«verso-slides»" == "verso-slides" &&
     Ideil.Project.lakePackageDirName "VersoBlueprint" == "VersoBlueprint" &&
     Ideil.Project.lakePackageDirName "MD4Lean" == "MD4Lean" &&
     Ideil.Project.lakePackageDirName "proofwidgets" == "proofwidgets" &&
     Ideil.Project.lakePackageDirName "«a.b»" == "a.b" &&
     Ideil.Project.lakePackageDirName "" == "") ""
  let rok ← IO.FS.readFile "tests/fixtures/manifests/rok5.json"
  let noper ← IO.FS.readFile "tests/fixtures/manifests/noper5.json"
  let names (m : String) := (Ideil.Project.manifestPackageDirs "/r" m).map fun d =>
    (d.toString.drop "/r/.lake/packages/".length).toString
  let rn := names rok
  check "QA8-301 Rokicki: every package under .lake/packages by Lake's name (verso-slides, VersoBlueprint, MD4Lean, proofwidgets)"
    (rn.contains "verso-slides" && rn.contains "VersoBlueprint" && rn.contains "MD4Lean" &&
     rn.contains "proofwidgets" && rn.contains "mathlib" && !rn.any (·.contains '«') && rn.size == 16) s!"{rn}"
  let nd := Ideil.Project.manifestPackageDirs "/r" noper
  check "QA8-301 Noperthedron: the path package's `dir`, the rest by Lake's name"
    (nd.contains ("/r/./Noperthedron" : System.FilePath) && nd.contains ("/r/.lake/packages/verso-slides" : System.FilePath) &&
     !nd.any (·.toString.contains '«') && nd.size == 19) s!"{nd}"
  let m := "{\"packagesDir\": \"deps\", \"packages\": [{\"type\": \"git\", \"name\": \"«x-y»\", \"subDir\": \"lib\"}," ++
    "{\"type\": \"git\", \"name\": \"z\", \"dir\": \"vendor/z\"}, {\"type\": \"git\"}]}"
  let md := Ideil.Project.manifestPackageDirs "/r" m
  check "QA8-301 packagesDir override, subDir, an entry's own `dir`, an entry without a name skipped"
    (md == #[("/r/deps/x-y/lib" : System.FilePath), "/r/vendor/z"]) s!"{md}"
  -- a workspace with Lake's directories present: nothing missing; one absent: reported by name
  let tmp ← IO.FS.createTempDir
  IO.FS.writeFile (tmp / "lakefile.toml") "name = \"r\"\n"
  IO.FS.writeFile (tmp / "lake-manifest.json") rok
  for d in Ideil.Project.manifestPackageDirs tmp rok do IO.FS.createDirAll d
  let ws : Ideil.Project.Workspace := { root := tmp, lakefile := tmp / "lakefile.toml", name := "r", toolchain? := none }
  let m0 ← Ideil.Project.missingDeps ws
  check "QA8-301 missingDeps: Rokicki's manifest with Lake's directories → none missing" m0.isEmpty s!"{m0}"
  IO.FS.removeDirAll (tmp / ".lake" / "packages" / "verso-slides")
  let m1 ← Ideil.Project.missingDeps ws
  check "QA8-301 missingDeps: verso-slides really absent → reported" (m1 == #["verso-slides"]) s!"{m1}"
  -- a directory named as the manifest writes it (not Lake's) also counts: unsure → not blocking
  IO.FS.createDirAll (tmp / ".lake" / "packages" / "«verso-slides»")
  let m2 ← Ideil.Project.missingDeps ws
  check "QA8-301 missingDeps: a directory under the escaped name counts as present" m2.isEmpty s!"{m2}"
  IO.FS.writeFile (tmp / "lake-manifest.json") "{not json"
  let m3 ← Ideil.Project.missingDeps ws
  check "QA8-301 missingDeps: an unreadable manifest never blocks the engine" m3.isEmpty s!"{m3}"
  IO.FS.removeDirAll tmp

/-- QA8-302: a press and its release in ONE frame (a trackpad tap) act, on every kind of target:
tabs, a tab's ×, a tree row, a status item, a panel pill, the activity bar, a title button and the
editor text (the stub shell's frame = one `pollInput` batch, as the raylib backend's edge queue). -/
def tapTargets (check : Check) : IO Unit := do
  let base := V3Chrome.guiDocs 1440 900 #["/w/a.lean", "/w/b.lean", "/w/c.lean"]
  let base := { base with tree := (base.tree.setChildren "/w" #[("src", true), ("a.lean", false), ("b.lean", false)]).1 }
  let tap (st : State) (t : String) : IO (Option State) := do
    let (r, b) ← V3Chrome.pxShell 1440 900
    let some sh ← IdeilGui.step b {} { st := { st with pxGeom := none } } | return none
    r.events.set #[.mouse { kind := .press, button := .left, col := 0, row := 0, target := t },
      .mouse { kind := .release, button := .left, col := 0, row := 0, target := t }]
    let some sh ← IdeilGui.step b {} sh | return none
    return some sh.st
  let some s1 ← tap base "tab:b.lean" | check "QA8-302 tap shell" false ""; return
  check "QA8-302 tap on a tab: it becomes active" (s1.cur.doc.path.toString == "/w/b.lean") s1.cur.doc.path.toString
  let some s2 ← tap base "tab.close:c.lean" | check "QA8-302 tap shell" false ""; return
  check "QA8-302 tap on a tab's ×: it closes" (s2.docs.size == 2 && !s2.docs.any (·.doc.path.toString == "/w/c.lean")) s!"{s2.docs.size}"
  let some s3 ← tap base "tree:src" | check "QA8-302 tap shell" false ""; return
  check "QA8-302 tap on a tree row: selected" (((s3.tree.rows[s3.tree.sel]?).map (·.node.name)) == some "src") s!"{s3.tree.sel}"
  let some s4 ← tap base "status:gotoLine" | check "QA8-302 tap shell" false ""; return
  check "QA8-302 tap on a status item: Go to Line opens" s4.overlay.isSome ""
  let some s5 ← tap base "activity:explorer" | check "QA8-302 tap shell" false ""; return
  check "QA8-302 tap on the activity bar: Explorer hides the side bar" (!s5.prefs.sidebar) ""
  let some s6 ← tap base "title.panel" | check "QA8-302 tap shell" false ""; return
  check "QA8-302 tap on a title button: the panel opens" (s6.build.visible != base.build.visible) ""
  let sp := { base with build := { base.build with visible := true } }
  let pills := (PxPanel.pills sp ((layout sp).px.get!)).filter (·.tab != sp.panel.tab)
  match pills[0]? with
  | some pl =>
    let n := s!"panel.tab:{(pl.label.splitOn ":").head!.map fun c => if c == ' ' then '_' else c}"
    let some s7 ← tap sp n | check "QA8-302 tap shell" false ""; return
    check s!"QA8-302 tap on a panel pill ({n}): its view" (s7.panel.tab == pl.tab) ""
  | none => check "QA8-302 panel pills present" false s!"{(PxTargets.targets sp).map (·.1)}"
  let some s8 ← tap base "text:def_b" | check "QA8-302 tap shell" false ""; return
  check "QA8-302 tap on the editor text: the caret on that line" (s8.buf.cursor.line == 1) s!"{s8.buf.cursor.line}"

/-- QA8-311: the side bar keeps its rows beside a tall (maximised) panel: the panel spans under the
editor area only (VS Code's `workbench.panel.alignment` = center), the Explorer's tree and the
Outline section keep the side bar's full height. -/
def sidebarBesidePanel (check : Check) : IO Unit := do
  let base := V3Chrome.guiDocs 1440 900 #["/w/a.lean"]
  let h0 := (layout base).sidebar.h
  for n in [6, 20, 40, 200] do
    let s := { base with build := { base.build with visible := true }, prefs := { base.prefs with panelRows := some n } }
    let (cols, rows) := PxFrame.fitGrid s s.pxGeom.get!
    let s := { s with cols, rows }
    let l := layout s
    check s!"QA8-311 panel {n} rows: the side bar keeps its {h0} rows (panel {l.panel.h} rows, beside it)"
      (l.panel.h > 0 && l.sidebar.h == h0 && l.panel.x ≥ l.sidebar.x + l.sidebar.w) s!"side {l.sidebar.h} panel {l.panel.h}"
    let p := l.px.get!
    check s!"QA8-311 panel {n} rows: the Outline section still shown; the panel card right of the side bar card"
      ((PxSide.rows s l).any (·.label == "Outline") && p.panel.x ≥ p.sidebar.x + p.sidebar.w && p.sidebar.y + p.sidebar.h ≥ p.panel.y + p.panel.h) ""

def run (check : Check) : IO Unit := do
  packageDirs check
  tapTargets check
  sidebarBesidePanel check

end F3Round5
