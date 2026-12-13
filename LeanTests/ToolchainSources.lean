/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Trust
import LeanTests.Support.Check

/-!
# A toolchain's own sources ask no trust question

Go to Definition into Lean's own sources (`Init/Prelude.lean` for `Nat`) opens the toolchain's file
read-only, with no engine: nothing of it runs, so the trust check of that file has no subject and
no prompt opens (`Ideil.Project.Trust.toolchainSource`, `subjectsOf`). The rule is narrow: only
the `src/` folders of the toolchains IDEiL resolves (installed under elan's home, and IDEiL's own),
by real path; a look-alike folder elsewhere is asked about as before.
-/

namespace LeanTests.ToolchainSources

open LeanTests.Support Ideil.Project

/-- The checks (module docstring); `ideil-engine-test --external` and the full run include them. -/
def run (check : Check) : IO Unit := do
  let some root := (← Ideil.Rt.findSysroot).toOption
    | check "toolchain sources: IDEiL's own toolchain is found" false ""; return
  let prelude := root / "src" / "lean" / "Init" / "Prelude.lean"
  let own ← Trust.subjectsOf prelude true
  check "toolchain sources: IDEiL's own toolchain's Prelude.lean: no subject, no question"
    (own.isEmpty && (← Trust.toolchainSource prelude)) s!"{own.size}"
  let dir ← Ideil.Rt.IO.createTempDir
  try
    -- reached through a link: the real path decides
    let link := dir / "tc"
    let some _ ← Ideil.Rt.IO.runUngated
      { cmd := "/bin/ln", args := #["-s", root.toString, link.toString] }
      (some 2000) | throw (IO.userError "ln -s did not answer within 2 s: no link to check")
    let viaLink ← Trust.subjectsOf (link / "src" / "lean" / "Init" / "Prelude.lean") true
    check "toolchain sources: reached through a symbolic link, still no question"
      viaLink.isEmpty s!"{viaLink.size}"
    -- a look-alike tree elsewhere is a loose file like any other
    let fake := dir / "toolchains" / "x" / "src" / "lean" / "A.lean"
    IO.FS.createDirAll (fake.parent.getD dir)
    IO.FS.writeFile fake "def a := 1\n"
    let other ← Trust.subjectsOf fake true
    check "toolchain sources: a look-alike folder elsewhere is asked about"
      (other.size == 1 && !(← Trust.toolchainSource fake)) s!"{other.size}"
    -- outside `src/` (the toolchain's `lib/`) is not a source
    check "toolchain sources: a toolchain file outside src/ is not a source"
      (!(← Trust.toolchainSource (root / "lib" / "lean" / "Init.olean"))) ""
  finally
    discard <| (Ideil.Rt.IO.removeAll dir).toBaseIO

end LeanTests.ToolchainSources
