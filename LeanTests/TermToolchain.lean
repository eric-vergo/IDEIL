/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App.Terminal
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import LeanTests.Support.Check

/-!
# The toolchain the terminal panel's `lean` and `lake` find

Run from the stub suite. IDEiL.app puts its own toolchain's `bin` at the head of `PATH`; a shell the
terminal panel opens in a trusted folder gets that `PATH` without it, so elan's shims lead and the
project's `lean-toolchain` decides (`Ideil.UI.trustedPath`, `termEnv`, `termTrusted`):

1. **The trusted `PATH`**: IDEiL's own toolchain directory is removed however it is spelled (a
   trailing or doubled `/`, `/./`, as an `ELAN_HOME` of `/x/` gives), every other entry is kept in
   its order, and nothing is added: no directory the folder could choose ever reaches `PATH`.
2. **The environment**: without the trusted flag `PATH` is left exactly as it is; with it only
   `PATH` changes.
3. **The level read at the shell's start** (`termTrusted`, against a trust file of its own): a
   folder no record covers, an empty working directory, a sibling whose name only starts like the
   trusted folder and a link inside the trusted folder that points outside it keep the restricted
   `PATH`; the trusted folder, a folder inside it and a link to it get the trusted one; after the
   record is removed (Stop Trusting) the restricted one again;
4. **Where the shell starts** (`termStart`, `restrictedShellNotice`, `shellWord`): in a trusted
   folder it starts there with no notice; in a restricted folder that exists it starts in the home
   folder (`/` when `HOME` is not absolute) with the notice that says the folder is restricted and
   how to `cd` there; with no folder, as it is.

The same in the real app, with elan's shims as stubs that log their calls, is the `launch-elan` flow
of `tests/gui/app-flows.sh` (trusted at launch, trusted mid-session, after Stop Trusting).

-/

namespace LeanTests.TermToolchain

open LeanTests.Support (Check withTempDir)

/-- The checks of the module docstring. -/
def run (check : Check) : IO Unit := do
  let own := "/e/toolchains/leanprover--lean4---v4.35.0/bin"
  let path := s!"{own}:/e/bin:/opt/homebrew/bin:/usr/bin:{own}/:/bin"
  check "terminal toolchain: the trusted PATH drops IDEiL's own toolchain, keeps the rest in order"
    (Ideil.UI.trustedPath path #[own] == "/e/bin:/opt/homebrew/bin:/usr/bin:/bin")
    (Ideil.UI.trustedPath path #[own])
  check "terminal toolchain: an ELAN_HOME spelled with doubled or trailing slashes or /./ still \
    matches the app's spelling"
    (Ideil.UI.trustedPath "/x/toolchains/t/bin:/usr/bin" #["/x//toolchains/t/bin"] == "/usr/bin" &&
      Ideil.UI.trustedPath "/x/toolchains/t/bin:/usr/bin" #["/x/./toolchains/t/bin/"] ==
        "/usr/bin") ""
  check "terminal toolchain: the trusted PATH adds nothing"
    ((Ideil.UI.trustedPath "/usr/bin:/bin" #[own, "/x/bin"]) == "/usr/bin:/bin") ""
  let env := #[("PATH", path), ("HOME", "/h")]
  let restricted := Ideil.UI.termEnv env
  let trusted := Ideil.UI.termEnv env (own := some #[own])
  check "terminal toolchain: a restricted shell's PATH is left as it is"
    (restricted.find? (·.1 == "PATH") == some ("PATH", path)) s!"{restricted}"
  check "terminal toolchain: a trusted shell's PATH lacks IDEiL's own toolchain, the rest unchanged"
    (trusted.find? (·.1 == "PATH") == some ("PATH", "/e/bin:/opt/homebrew/bin:/usr/bin:/bin") &&
      trusted.find? (·.1 == "HOME") == some ("HOME", "/h") && trusted.size == restricted.size)
    s!"{trusted}"
  withTempDir fun tmp => do
    let tmp ← IO.FS.realPath tmp
    let f := tmp / "trust"
    let proj := tmp / "proj"
    let sibling := tmp / "projX"
    let outside := tmp / "outside"
    IO.FS.createDirAll (proj / "sub")
    IO.FS.createDirAll sibling
    IO.FS.createDirAll outside
    let link := tmp / "link"
    let escape := proj / "escape"
    discard <| Ideil.Rt.IO.runUngated { cmd := "ln", args := #["-s", proj.toString, link.toString] }
    discard <| Ideil.Rt.IO.runUngated
      { cmd := "ln", args := #["-s", outside.toString, escape.toString] }
    IO.FS.writeFile f s!"{proj}\n"
    let old ← Ideil.Project.Trust.override.get
    Ideil.Project.Trust.override.set (some (.store (some f)))
    try
      let t := Ideil.UI.termTrusted
      check "terminal toolchain: the trusted folder, a folder inside it and a link to it are \
        trusted"
        ((← t proj) && (← t (proj / "sub")) && (← t link)) ""
      check "terminal toolchain: no folder, another folder, a prefix sibling, a link out stay \
        restricted"
        (!(← t "") && !(← t outside) && !(← t sibling) && !(← t escape)) ""
      -- a Lake project that is restricted, with only a folder inside it trusted
      let lk := tmp / "lakeproj"
      IO.FS.createDirAll (lk / "inner")
      IO.FS.writeFile (lk / "lakefile.toml") "name = \"lk\"\n"
      IO.FS.writeFile (lk / "lean-toolchain") "leanprover/lean4:v4.35.0\n"
      IO.FS.writeFile f s!"{proj}\n{lk / "inner"}\n"
      check "terminal toolchain: a trusted folder inside a restricted Lake project stays restricted"
        (!(← t (lk / "inner")) && (← t proj)) ""
      IO.FS.writeFile f ""
      check "terminal toolchain: after Stop Trusting a new shell is restricted again"
        (!(← t proj) && !(← t (proj / "sub"))) ""
      -- where the shell starts: the trusted folder as it is, any other in the home folder
      IO.FS.createDirAll (proj / ".git")
      IO.FS.writeFile f s!"{proj}\n"
      let home := ((← Ideil.Rt.IO.getEnv "HOME").filter (·.startsWith "/")).getD "/"
      let (startT, noticeT) ← Ideil.UI.termStart proj
      check "terminal start: a trusted folder is where the shell starts, with no notice"
        (startT == proj && noticeT.isNone) s!"{startT} {noticeT}"
      let (startU, noticeU) ← Ideil.UI.termStart outside
      check "terminal start: a restricted folder starts the shell in the home folder, with a notice"
        (startU == System.FilePath.mk home &&
          noticeU == some (Ideil.UI.restrictedShellNotice outside)) s!"{startU} {noticeU}"
      let said := noticeU.getD ""
      check "terminal start: the notice says restricted and gives the quoted cd to the folder"
        ((said.splitOn "restricted").length > 1 && (said.splitOn s!"cd '{outside}'").length > 1)
        said.quote
      check "terminal start: no folder starts the shell as it is, with no notice"
        ((← Ideil.UI.termStart "") == (("" : System.FilePath), none)) ""
      check "terminal start: shellWord quotes a quote as '\\''"
        (Ideil.UI.shellWord "a'b" == "'a'\\''b'") (Ideil.UI.shellWord "a'b")
    finally
      Ideil.Project.Trust.override.set old

end LeanTests.TermToolchain
