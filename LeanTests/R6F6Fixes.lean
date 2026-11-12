/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App
import Ideil.Project.Workspace
import Ideil.Rt.Sysroot
import Ideil.Project.Document
import LeanTests.Support.Check
import LeanTests.Support.TempDir

/-!
# Fixes of the second regression pass

One section per fixed finding (`docs/qa/round7/FINDINGS-2.md`). Run from
`LeanTests/Gui.lean`'s `main`.
-/

namespace R6F6Fixes

open Ideil.UI
open LeanTests.Support (Check withTempDir)

/-! ## A `lean-toolchain` that names no toolchain -/

private def toolchainTests (check : Check) : IO Unit := do
  let ok (t : String) := match Ideil.Project.parseToolchain t with | .ok _ => true | _ => false
  check "QA9-601 parseToolchain: elan's forms"
    (ok "leanprover/lean4:v4.35.0\n" && ok "v4.35.0" && ok "stable" && ok "nightly-2026-01-01" &&
     ok "leanprover/lean4-pr-releases:pr-release-1234" && ok "my-linked" && ok "4.35.0") ""
  check "QA9-601 parseToolchain: empty, two lines, spaces, odd bytes are malformed"
    (!ok "" && !ok "  \n" && !ok "leanprover/lean4:v4.35.0\nx" && !ok "theorem t : True" &&
     !ok "a\uFFFDb" && !ok (String.ofList (List.replicate 201 'a'))) ""
  check "QA9-601 parseToolchain: the trimmed name"
    (match Ideil.Project.parseToolchain "  v4.35.0 \n" with | .ok t => t == "v4.35.0" | _ => false)
    ""
  let ws (t : Option String) : Ideil.Project.Workspace :=
    { root := "/w", lakefile := "/w/lakefile.toml", name := "w", toolchain? := t }
  check "QA9-601 toolchainProblem?: none for no file and for IDEiL's own toolchain"
    ((← (ws none).toolchainProblem?).isNone &&
     (← (ws (some Ideil.Project.ideilToolchain)).toolchainProblem?).isNone) ""
  let p ← (ws (some "two words")).toolchainProblem?
  check "QA9-601 toolchainProblem?: a malformed file says why"
    ((p.getD "").startsWith "cannot resolve the toolchain of /w: lean-toolchain does not name")
    (p.getD "none")
  check "QA9-601 IDEiL's own toolchain name matches the one it is built with"
    (Ideil.Rt.ownToolchain == Ideil.Project.ideilToolchain) Ideil.Rt.ownToolchain

/-! ## A special tab is never written under its pseudo-name -/

private def pseudoSaveTests (check : Check) : IO Unit := do
  let isFile := Ideil.Core.Document.isFilePath
  check "QA9-610 isFilePath: pseudo-names and web tabs are no files"
    (!isFile "<Welcome>" && !isFile "/r/<Color Theme>" && !isFile "web:3" && !isFile "" &&
     isFile "/r/A.lean" && isFile "a<b>.lean") ""
  withTempDir fun dir => do
    for name in ["<Welcome>", "<Color Theme>"] do
      let d : Ideil.Core.Document := { path := dir / name, displayName := name }
      let threw ← try
          discard <| d.save (Ideil.Core.Buffer.ofLines #["typed"]) (force := true)
          pure false
        catch _ => pure true
      check s!"QA9-610 Document.save refuses {name} and writes nothing"
        (threw && !(← (dir / name).pathExists)) ""

/-- Every check of this file, in order (called by `ideil-gui-test`). -/
def run (check : Check) : IO Unit := do
  toolchainTests check
  pseudoSaveTests check

end R6F6Fixes
