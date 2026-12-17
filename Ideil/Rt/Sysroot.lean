/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Rt.CheckedWrite

/-!
# The Lean toolchain of IDEiL

The root of the toolchain that this binary was built with (`Lean.versionStringCore`, 4.36.0). The
embedded engine loads its `.olean` files. A loose file (that no `lean-toolchain` governs) runs its
`lean`. The kernel checkers are in its `bin/`. `sysroot` finds it without a run of a program in the
current folder or through a proxy. It is the one lookup that IDEiL uses:

1. `LEAN_SYSROOT`, when it is set.
2. The installation of this exact toolchain in the toolchain folder of elan.
3. A direct installation on an absolute entry of `PATH`.

The process reuses its choice while it stays valid. An explicit root always takes precedence.
-/

namespace Ideil.Rt

/-- The elan name of the toolchain this binary was built with. -/
def ownToolchain : String := s!"leanprover/lean4:v{Lean.versionStringCore}"

/-- elan's directory name for a toolchain spec (`/` → `--`, `:` → `---`). -/
def elanDirName (t : String) : String := (t.replace "/" "--").replace ":" "---"

/-- The lookup timeout for callers that set one, in milliseconds. -/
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

/-- Test execute permission without launching the program. -/
@[extern "ideil_sys_executable"] private opaque executable (path : @& String) : IO Bool

/-- An elan manager or proxy has the same device and inode as the tool. Follow links to
the manager. Check the proxy entry itself so that a link from the proxy directory to a real
installation does not disqualify that installation. -/
def isLauncher (bin : System.FilePath) (name : String) (program : Ideil.Rt.IO.Stat) :
    IO Bool := do
  let same (s : Ideil.Rt.IO.Stat) := s.dev == program.dev && s.ino == program.ino
  if let .ok manager ← (Ideil.Rt.IO.stat (bin / "elan")).toBaseIO then
    if same manager then return true
  if let some home ← elanHome? then
    if let .ok manager ← (Ideil.Rt.IO.stat (home / "bin" / "elan")).toBaseIO then
      if same manager then return true
    if let .ok proxy ← (Ideil.Rt.IO.lstat (home / "bin" / name)).toBaseIO then
      if same proxy then return true
  return false

/-- The library and program must belong to an installation of this version. Check the version
field of the serialized library before any import. The fixed header starts with five magic bytes,
a format byte, a flag byte and the version as a string with a zero terminator. -/
private def inspectRoot (root : System.FilePath) : IO (Except String System.FilePath) := do
  unless root.isAbsolute do return .error "the toolchain root must be absolute"
  let lean := root / "bin" / "lean"
  let .ok program ← (Ideil.Rt.IO.stat lean).toBaseIO
    | return .error s!"missing bin/lean in {root}"
  unless program.kind == .file && program.size > 0 && (← executable lean.toString) do
    return .error s!"bin/lean is not executable in {root}"
  if ← isLauncher (root / "bin") "lean" program then
    return .error "bin/lean is an elan launcher"
  if let .ok lake ← (Ideil.Rt.IO.stat (root / "bin" / "lake")).toBaseIO then
    if ← isLauncher (root / "bin") "lake" lake then
      return .error "bin/lake is an elan launcher"
  let .ok header _ ← Ideil.Rt.IO.readUser (root / "lib" / "lean" / "Init.olean") 40 true
    | return .error s!"missing or unreadable lib/lean/Init.olean in {root}"
  let version := Lean.versionStringCore.toUTF8
  unless header.size == 40 && header.extract 0 5 == "olean".toUTF8 &&
      header.extract 7 (7 + version.size) == version &&
      header[7 + version.size]? == some 0 do
    return .error s!"Init.olean in {root} is not for Lean {Lean.versionStringCore}"
  return .ok root

/-- Find a direct Lean installation from an absolute `PATH` entry. Resolve a link to the
program, but never run a candidate to find out whether it is a toolchain manager. -/
def askPrefix : IO (Except String System.FilePath) := do
  for dir in ((← Ideil.Rt.IO.getEnv "PATH").getD "").splitOn ":" do
    let bin : System.FilePath := dir
    unless bin.isAbsolute do continue
    let .ok resolved ← (Ideil.Rt.IO.sysRealPath (bin / "lean").toString).toBaseIO | continue
    let exe : System.FilePath := resolved
    if exe.fileName != some "lean" then continue
    let some root := exe.parent.bind (·.parent) | continue
    if let .ok found ← inspectRoot root then return .ok found
  return .error "no matching installation on PATH"

/-- An explicit root takes precedence, including when it is incomplete. Otherwise try the pinned
installation and a direct system installation. This lookup starts no process. -/
def findSysroot : IO (Except String System.FilePath) := do
  if let some r ← Ideil.Rt.IO.getEnv "LEAN_SYSROOT" then
    if !r.isEmpty then return ← inspectRoot r
  if let some r ← sysrootCache.get then
    if let .ok root ← inspectRoot r then return .ok root
  let some h ← elanHome? | return ← askPrefix
  let d := h / "toolchains" / elanDirName ownToolchain
  match ← inspectRoot d with
  | .ok r => return .ok r
  | .error why =>
    if let .ok r ← askPrefix then return .ok r
    if ← Ideil.Rt.IO.fileExists d then return .error why
    if ← Ideil.Rt.IO.fileExists (h / "bin" / "lean") then
      return .error "elan launcher present but the pinned Lean installation is missing"
    return .error "no elan launcher or matching Lean installation"

/-- The root of IDEiL's own toolchain. Recheck a cached root before each use.
Throw `sysrootMissing` if no usable root remains. -/
def sysroot : IO System.FilePath := do
  match ← findSysroot with
  | .ok r =>
    sysrootCache.set (some r)
    return r
  | .error why => throw (IO.userError (sysrootMissing why))

end Ideil.Rt
