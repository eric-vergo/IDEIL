import IdeilGui.Stub
import IdeilGui.Keys
import IdeilGui.Loop
import Ideil.UI.EngineBridge

/-! F-A regression checks (QA6-A fix pass, docs/decisions/WP3-FA-fixes.md), run from
`LeanTests/Gui.lean`'s `main` on the recording backend. -/

namespace FAFixes

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

abbrev Check := String → Bool → String → IO Unit

def run (check : Check) : IO Unit := do
  let tmp ← IO.FS.createTempDir
  -- QA6-A11: a project on another toolchain goes to the external engine for embedded and
  -- supervised; on IDEIL's own toolchain nothing changes
  let other := tmp / "other"
  IO.FS.createDirAll (other / "P")
  IO.FS.writeFile (other / "lakefile.lean") "package other\n"
  IO.FS.writeFile (other / "lean-toolchain") "leanprover/lean4:v4.99.0\n"
  IO.FS.writeFile (other / "P" / "A.lean") "def a := 1\n"
  let mine := tmp / "mine"
  IO.FS.createDirAll mine
  IO.FS.writeFile (mine / "lakefile.lean") "package mine\n"
  IO.FS.writeFile (mine / "lean-toolchain") (Ideil.Project.ideilToolchain ++ "\n")
  IO.FS.writeFile (mine / "A.lean") "def a := 1\n"
  for k in [EngineKind.embedded, .supervised] do
    let (k1, m1) ← EngineBridge.kindFor { kind := k } (other / "P" / "A.lean")
    check s!"kindFor: foreign toolchain, {k.name} → external (QA6-A11)"
      (k1 == .external && (m1.splitOn "v4.99.0").length > 1 && (m1.splitOn "external engine").length > 1) m1
    let (k2, m2) ← EngineBridge.kindFor { kind := k } (mine / "A.lean")
    check s!"kindFor: IDEIL's toolchain keeps {k.name} (QA6-A11)" (k2 == k && m2 == "") m2
  let (k3, _) ← EngineBridge.kindFor { kind := .external } (other / "P" / "A.lean")
  check "kindFor: external stays external (QA6-A11)" (k3 == .external) ""
  -- QA6-A05: Replace is Ctrl-Alt-F (Cmd-Alt-F) in the GUI, the first key the find bar names;
  -- QA6-A07: completion is shown as Ctrl-Space, never Cmd-Space; QA6-A09: F5 from the editor
  let dec := Keys.decodeEvents
  let ctrlAltF := dec #[70 ||| Keys.ctrlBit ||| Keys.altBit]
  check "Ctrl-Alt-F decodes to Replace (QA6-A05)"
    (ctrlAltF.map (KeyMap.lookup .editor) == #[some .findReplace]) s!"{repr ctrlAltF}"
  let rk := KeyMap.guiKeysFor .findReplace
  check "GUI replace key: Ctrl-Alt-F first, no Cmd-H (QA6-A05)"
    (rk[0]? == some (if System.Platform.isOSX then "Cmd-Alt-F" else "Ctrl-Alt-F") &&
     !rk.contains "Cmd-H") s!"{rk}"
  let ck := KeyMap.guiKeysFor .completion
  check "GUI completion key: Ctrl-Space, not Cmd-Space (QA6-A07)" (ck == #["Ctrl-Space"]) s!"{ck}"
  check "macOS-owned keys keep Ctrl- (QA6-A07)"
    (KeyMap.macLabel "Ctrl-Space" == "Ctrl-Space" && KeyMap.macLabel "Ctrl-H" == "Ctrl-H" &&
     KeyMap.macLabel "Ctrl-S" == "Cmd-S" && KeyMap.macLabel "Ctrl-Shift-P" == "Cmd-Shift-P") ""
  let f5 := dec #[294]
  check "F5 refreshes from the editor and the infoview (QA6-A09)"
    (f5.map (KeyMap.lookup .editor) == #[some .refreshTree] &&
     f5.map (KeyMap.lookup .infoview) == #[some .refreshTree]) s!"{repr f5}"
  -- QA6-A12: Ctrl-B with one tab and no infoview drops the sidebar's edge line
  let nf := tmp / "nav.lean"
  IO.FS.writeFile nf "def a := 1\n"
  let ns ← initialState #[nf] "" 100 24
  let ns := { ns with isGui := true, theme := Theme.gui, prefs := { ns.prefs with sidebar := true } }.ensureVisible
  let rec_ ← Stub.new 100 24
  let rb := Stub.backend rec_
  let some sh ← step rb {} { st := ns } | check "A12 step" false ""; return
  let log0 ← Stub.take rec_
  rec_.keys.set #[.ctrl 'b']
  let some sh ← step rb {} sh | check "A12 step 2" false ""; return
  let some _ ← step rb {} sh | check "A12 step 3" false ""; return
  let log1 ← Stub.take rec_
  check "Ctrl-B clears the sidebar's edge line (QA6-A12)"
    (log0.any (·.startsWith "deco vline") && log1.contains "deco clear" &&
     !log1.any (·.startsWith "deco vline")) s!"{log0.filter (·.startsWith "deco")} / {log1.filter (·.startsWith "deco")}"
  IO.FS.removeDirAll tmp

end FAFixes
