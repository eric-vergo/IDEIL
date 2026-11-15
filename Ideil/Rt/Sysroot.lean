/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO

/-!
# IDEiL's own Lean toolchain

The root of the toolchain this binary was built with (`Lean.versionStringCore`, 4.35.0): the
embedded engine loads its `.olean` files, a loose file (no `lean-toolchain` governs it) runs its
`lean`, the kernel checkers sit in its `bin/`. `Lean.findSysroot` asks `lean --print-prefix` on
`PATH` from the current directory at every call, without a time bound: with elan's proxy first
on `PATH` that resolves the folder's `lean-toolchain` or elan's default channel, which can mean the
network (tens of seconds on a slow link, for ever offline), and it throws when elan fails (a
malformed `lean-toolchain` in the working directory). `sysroot` replaces it everywhere:

1. `LEAN_SYSROOT`, when set;
2. elan's directory for this exact toolchain, `$ELAN_HOME/toolchains/leanprover--lean4---v<ver>`
   (`ELAN_HOME` defaults to `~/.elan`) when it holds the library (`lib/lean/Init.olean`; a test's
   fake toolchain does not): no process, no network;
3. `lean --print-prefix` with `ELAN_TOOLCHAIN` pinned to this toolchain, run in `/`, at most
   `lookupMs` (2 s): an installed toolchain answers at once, a missing one is not fetched;
4. otherwise an error that says what is missing and how to install it.

The answer is cached for the process; a failure is not (the next call asks again).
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

/-- The error when no root is found, naming what was tried. -/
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

/-- IDEiL's own toolchain root (cached); throws `sysrootMissing` when there is none. -/
def sysroot : IO System.FilePath := do
  if let some r ← sysrootCache.get then return r
  match ← findSysroot with
  | .ok r =>
    sysrootCache.set (some r)
    return r
  | .error why => throw (IO.userError (sysrootMissing why))

end Ideil.Rt
