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
  IO.FS.removeDirAll tmp

end FAFixes
