import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Script
import Ideil.UI.EngineBridge
import Ideil.Project.Setup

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

def run (check : Check) : IO Unit := do
  packageDirs check

end F3Round5
