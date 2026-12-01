/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO

/-!
# The Lean toolchain of IDEiL

The root of the toolchain that this binary was built with (`Lean.versionStringCore`, 4.36.0). The
embedded engine loads its `.olean` files. A loose file (that no `lean-toolchain` governs) runs its
`lean`. The kernel checkers are in its `bin/`. `sysroot` finds it without a run of a program in the
current folder and in two seconds. It is the one lookup that IDEiL uses:

1. `LEAN_SYSROOT`, when it is set.
2. The directory of elan for this exact toolchain,
   `$ELAN_HOME/toolchains/leanprover--lean4---v<ver>` (`ELAN_HOME` is `~/.elan` by default), when it
   holds the library (`lib/lean/Init.olean`). The fake toolchain of a test does not hold it. This
   step starts no process and uses no network.
3. `lean --print-prefix` with `ELAN_TOOLCHAIN` set to this toolchain, run in `/`, for at most
   `lookupMs` (2 s). An installed toolchain answers at once. A toolchain that is not installed is
   not downloaded.
4. If not, an error that tells what is not there and how to install it.

The answer is cached for the process. A failure is not cached (the next call asks again).
-/

namespace Ideil.Rt

/-- The elan name of the toolchain this binary was built with. -/
def ownToolchain : String := s!"leanprover/lean4:v{Lean.versionStringCore}"

/-- elan's directory name for a toolchain spec (`/` → `--`, `:` → `---`). -/
def elanDirName (t : String) : String := (t.replace "/" "--").replace ":" "---"

/-- The time bound of the one `lean --print-prefix` lookup, in milliseconds. -/
def lookupMs : Nat := 2000

/-- The cached root (`sysroot`). -/
initialize sysrootCache : IO.Ref (Option System.FilePath) ← IO.mkRef none

/-- elan's home: `ELAN_HOME`, else `~/.elan` (`none` without either). -/
def elanHome? : IO (Option System.FilePath) := do
  if let some h ← Ideil.Rt.IO.getEnv "ELAN_HOME" then
    if !h.isEmpty then return some h
  return (← Ideil.Rt.IO.homeDir?).map fun h => (h : System.FilePath) / ".elan"

/-- The error when no root is found. It names what IDEiL tried. -/
def sysrootMissing (why : String) : String :=
  s!"IDEiL's Lean toolchain ({ownToolchain}) was not found ({why}); install it with \
  `elan toolchain install {ownToolchain}` or set LEAN_SYSROOT"

/-- Rule 3: `lean --print-prefix` with this toolchain pinned, in `/`, at most `lookupMs`. -/
def askPrefix : IO (Except String System.FilePath) := do
  let a : Ideil.Rt.IO.SpawnArgs :=
    { cmd := "lean", args := #["--print-prefix"], cwd := some "/"
      env := #[("ELAN_TOOLCHAIN", some ownToolchain)] }
  let r? ← try Ideil.Rt.IO.runUngated a (some lookupMs)
    catch e => return .error s!"cannot run `lean`: {e}"
  match r? with
  | none => return .error s!"`lean --print-prefix` gave no answer in {lookupMs / 1000} s"
  | some o =>
    let p := o.stdout.trimAscii.toString
    if o.exitCode == 0 && !p.isEmpty then return .ok p
    return .error s!"`lean --print-prefix` failed: {o.stderr.trimAscii.toString}"

/-- Rules 1-3 of the module doc, uncached: the root, or why there is none. -/
def findSysroot : IO (Except String System.FilePath) := do
  if let some r ← Ideil.Rt.IO.getEnv "LEAN_SYSROOT" then
    if !r.isEmpty then return .ok r
  if let some h ← elanHome? then
    let d := h / "toolchains" / elanDirName ownToolchain
    if ← Ideil.Rt.IO.fileExists (d / "lib" / "lean" / "Init.olean") then return .ok d
  askPrefix

/-- The root of the own toolchain of IDEiL (cached). The function throws `sysrootMissing` when there
is none. -/
def sysroot : IO System.FilePath := do
  if let some r ← sysrootCache.get then return r
  match ← findSysroot with
  | .ok r =>
    sysrootCache.set (some r)
    return r
  | .error why => throw (IO.userError (sysrootMissing why))

end Ideil.Rt
