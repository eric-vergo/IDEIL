/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.SharedRuntime
import Ideil.Project.Engines
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Permits

/-!
# The shared-runtime worker, its check and its fallback

Run from `LeanTests/Engine.lean`'s `main` (`ideil-engine-test`, `--shared-runtime` alone). The
supervised engine's default worker runs IDEiL's engine on the installed toolchain's shared
runtime, after checking the toolchain's runtime libraries against the build's
(`Ideil.Engine.SharedRuntime`):

1. **Pins and hashes**: the build recorded the five libraries, and their sha256 is the installed
   toolchain's; `sha256File` agrees with a known digest; this static test executable does not run
   on the shared runtime.
2. **The check**: sizes before hashes, a missing library, a size and a hash mismatch, on stand-in
   files; the verdict kept while path, size and modification time hold, computed again when one
   changes.
3. **The worker**: the shared-runtime worker is chosen and gives the built-in engine's
   diagnostics; a stand-in toolchain folder with a library missing or another library in its
   place gives the built-in engine with the message once; a launcher that cannot load the
   libraries is replaced by the built-in engine for that file and the rest of the run.

The stand-in folders are made of APFS clones and links of the installed toolchain's files in a
temporary folder; the toolchain itself is only read.
-/

namespace LeanTests.SharedRuntime

open LeanTests.Support (Check withTempDir)
open Ideil.Engine.SharedRuntime

/-- The installed toolchain's runtime library folder. -/
def libDir : IO System.FilePath := return (← Ideil.Rt.sysroot) / "lib" / "lean"

/-! ## 1. Pins and hashes -/

/-- The build's pins, the installed libraries' hashes, `sha256File`, `runtimeIsShared`. -/
def pins (check : Check) : IO Unit := do
  check "EN9 pins: the build recorded the five runtime libraries, in the launcher's order"
    (buildPins.map (·.name) == libNames && buildPins.all (·.sha256.length == 64)) ""
  let dir ← libDir
  let hs ← buildPins.mapM fun p => Ideil.Rt.sha256File (dir / p.name).toString
  check "EN9 pins: the installed toolchain's libraries hash to the build's"
    (hs == buildPins.map (·.sha256)) s!"{hs}"
  withTempDir fun tmp => do
    IO.FS.writeFile (tmp / "abc") "abc"
    check "EN9 sha256File: the digest of \"abc\""
      ((← Ideil.Rt.sha256File (tmp / "abc").toString) ==
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad") ""
    let missing ← try discard <| Ideil.Rt.sha256File (tmp / "none").toString; pure false
      catch _ => pure true
    check "EN9 sha256File: a missing file is an error" missing ""
  check "EN9 runtime: this statically linked test executable is not on the shared runtime"
    (!(← Ideil.Rt.runtimeIsShared) && !(← Ideil.Engine.Embedded.hostsPlugins))
    (← Ideil.Rt.runtimeImage ())

/-! ## 2. The check -/

/-- Pins for files `a` and `b` with the contents `ca` and `cb`. -/
def pinsFor (ca cb : String) : Array Pin :=
  #[{ name := "a", bytes := ca.utf8ByteSize, sha256 := "" },
    { name := "b", bytes := cb.utf8ByteSize, sha256 := "" }]

/-- `judgeSizes`, `verify` and `check` on stand-in files with a counting hash. -/
def checks (check : Check) : IO Unit := do
  let ps := pinsFor "aaaa" "bb"
  check "EN9 judgeSizes: a missing library is named first"
    (judgeSizes ps #[some 9, none] == some (.missing "b")) ""
  check "EN9 judgeSizes: a size that differs"
    (judgeSizes ps #[some 4, some 3] ==
      some (.mismatch "b" "3 bytes, IDEiL's build had 2")) ""
  check "EN9 judgeSizes: equal sizes leave the hashes to decide"
    (judgeSizes ps #[some 4, some 2] == none) ""
  withTempDir fun tmp => do
    IO.FS.writeFile (tmp / "a") "aaaa"
    IO.FS.writeFile (tmp / "b") "bb"
    let real ← #["a", "b"].mapM fun (n : String) => Ideil.Rt.sha256File (tmp / n).toString
    let ps : Array Pin := (ps.zip real).map fun (p, h) => { p with sha256 := h }
    let calls ← IO.mkRef 0
    let counting (f : String) : IO String := do calls.modify (· + 1); Ideil.Rt.sha256File f
    check "EN9 verify: matching sizes and hashes"
      ((← verify tmp ps counting) == .ok && (← calls.get) == 2) ""
    let bad := ps.modify 1 fun p => { p with sha256 := String.ofList (List.replicate 64 '0') }
    check "EN9 verify: a hash that differs"
      ((← verify tmp bad) == .mismatch "b" "its sha256 differs from IDEiL's build") ""
    calls.set 0
    IO.FS.writeFile (tmp / "b") "bbb"
    check "EN9 verify: a size that differs is found without hashing"
      (((← verify tmp ps counting) matches .mismatch "b" _) && (← calls.get) == 0) ""
    IO.FS.writeFile (tmp / "b") "bb"
    lastCheck.set none
    let n0 ← hashRuns.get
    let (v1, h1) ← Ideil.Engine.SharedRuntime.check tmp ps
    let (v2, h2) ← Ideil.Engine.SharedRuntime.check tmp ps
    check "EN9 check: hashed once, then the kept verdict while the files are unchanged"
      (v1 == .ok && h1 && v2 == .ok && !h2 && (← hashRuns.get) == n0 + 1) ""
    -- the same size, another modification time (and content): checked again
    IO.sleep 20
    IO.FS.writeFile (tmp / "a") "abcd"
    let (v3, h3) ← Ideil.Engine.SharedRuntime.check tmp ps
    check "EN9 check: a changed modification time checks again"
      (h3 && (v3 matches .mismatch "a" _)) s!"{repr v3}"
    IO.FS.removeFile (tmp / "a")
    let (v4, h4) ← Ideil.Engine.SharedRuntime.check tmp ps
    check "EN9 check: a removed library checks again and is missing"
      (h4 && v4 == .missing "a") s!"{repr v4}"
    lastCheck.set none

/-! ## 3. The worker -/

/-- `ln -s`, or `cp -c` (an APFS clone) when `clone`. -/
def place (src dst : System.FilePath) (clone : Bool := false) : IO Unit := do
  let args := if clone then #["-c", src.toString, dst.toString]
    else #["-s", src.toString, dst.toString]
  discard <| Ideil.Rt.IO.runUngated { cmd := if clone then "cp" else "ln", args }

/-- A stand-in runtime folder in `dir`: every library of `libDir`, as clones, except `skip`
(left out) and `swap` (another library of the same folder in its place). -/
def standInLibs (dir : System.FilePath) (skip swap : Option String := none) : IO Unit := do
  IO.FS.createDirAll dir
  let real ← libDir
  for n in libNames do
    if skip == some n then continue
    let src := if swap == some n then real / "libInit_shared.dylib" else real / n
    place src (dir / n) (clone := true)

/-- The diagnostics of `file` from a supervised engine with worker `cmd`, its status note and
its label. -/
def runWith (file : System.FilePath) (cmd : WorkerCmd) :
    IO (Array Ideil.Engine.Diagnostic × Option String × String) := do
  let (eng, _) ← Ideil.Project.createSupervised (← LeanTests.Support.permit .engine)
    file (interp := false) (worker? := some cmd)
  try
    eng.openDoc file (← IO.FS.readFile file)
    let idle ← eng.waitIdle 120000
    let st ← eng.status
    return (← eng.diagnostics, st.note?, s!"{st.label} idle={idle} error={st.lastError}")
  finally eng.shutdown

/-- The message of each diagnostic. -/
def msgs (ds : Array Ideil.Engine.Diagnostic) : Array String := ds.map (·.message)

/-- The worker choice end to end, on a loose file with one error. -/
def worker (check : Check) : IO Unit := withTempDir fun tmp => do
  let tmp ← IO.FS.realPath tmp
  let file := tmp / "Bad.lean"
  IO.FS.writeFile file "example : Nat := \"x\"\n"
  let static ← Ideil.Engine.Supervised.findWorker
  let some (launcher, lib) ← findShared ((← IO.appPath).parent.getD ".")
    | check "EN9 worker: the launcher and the engine library are built beside the tests" false
        "lake build ideil-engine-rt ideil-engine-lib"
  noted.set false
  broken.set none
  if (← IO.getEnv "IDEIL_WORKER_RUNTIME") == some "builtin" then
    -- the suite runs on the fallback: the default's checks do not apply
    let cmd ← workerCommand
    check "EN9 worker: IDEIL_WORKER_RUNTIME=builtin gives the built-in engine, without a message"
      (!cmd.shared && cmd.exe == ⟨static⟩ && cmd.note?.isNone) s!"{cmd.exe}"
    return
  let cmd ← workerCommand
  check "EN9 worker: the default is the shared-runtime worker on the installed toolchain"
    (cmd.shared && cmd.exe == launcher && cmd.pre == #[(← libDir).toString, lib.toString] &&
      cmd.fallback? == some ⟨static⟩ && cmd.note?.isNone) s!"{cmd.exe} {cmd.pre}"
  let (dShared, _, _) ← runWith file cmd
  let (dStatic, _, _) ← runWith file { exe := static }
  check "EN9 worker: the shared-runtime worker reports what the built-in engine reports"
    (dShared.size == 1 && msgs dShared == msgs dStatic) s!"{msgs dShared} {msgs dStatic}"
  -- a stand-in toolchain folder with a library missing, then with another in its place
  standInLibs (tmp / "missing") (skip := some "libleanshared_2.dylib")
  let m ← workerCommand (libDir? := some (tmp / "missing"))
  let m2 ← workerCommand (libDir? := some (tmp / "missing"))
  check "EN9 fallback: a missing library gives the built-in engine, with the message once"
    (!m.shared && m.exe == ⟨static⟩ && m.pre.isEmpty &&
      m.note?.any (fun n => (n.splitOn "libleanshared_2.dylib is missing").length > 1 &&
        (n.splitOn "Lake's plugins are not loaded").length > 1 &&
        (n.splitOn Ideil.Rt.ownToolchain).length > 1) &&
      !m2.shared && m2.note?.isNone) s!"{m.note?}"
  noted.set false
  standInLibs (tmp / "swapped") (swap := some "libLake_shared.dylib")
  let w ← workerCommand (libDir? := some (tmp / "swapped"))
  check "EN9 fallback: another library in a library's place gives the built-in engine"
    (!w.shared && w.note?.any (fun n =>
      (n.splitOn "libLake_shared.dylib is not the one IDEiL was built with").length > 1))
    s!"{w.note?}"
  let (dFall, note?, _) ← runWith file w
  check "EN9 fallback: the built-in engine's diagnostics, the message on its first status"
    (msgs dFall == msgs dStatic && note? == w.note?) s!"{msgs dFall} {note?}"
  -- a launcher that cannot load the libraries (an empty folder, past the check)
  noted.set false
  IO.FS.createDirAll (tmp / "empty")
  let failing : WorkerCmd :=
    { cmd with pre := #[(tmp / "empty").toString, lib.toString] }
  let (dLate, noteLate?, lLate) ← runWith file failing
  check "EN9 launch failure: the built-in engine takes over the file, with the message"
    (msgs dLate == msgs dStatic &&
      noteLate?.any (fun n => (n.splitOn "the shared runtime did not load").length > 1))
    s!"{msgs dLate} {lLate} {noteLate?}"
  let after ← workerCommand
  check "EN9 launch failure: later engines of the run use the built-in engine, without a message"
    (!after.shared && after.note?.isNone) s!"{after.exe}"
  noted.set false
  broken.set none

/-- The loader's reason in the fallback message: never cut inside a path. -/
def reasons (check : Check) : IO Unit := do
  let tail := "ideil-engine-rt: cannot load dlopen(/Applications/IDEiL.app/Contents/Frameworks/\
    libideil_engine.dylib, 0x000A): tried: '/Applications/IDEiL.app/Contents/Frameworks/\
    libideil_engine.dylib' (segment '__TEXT' load command content extends beyond end of file)"
  let r := Ideil.Engine.SharedRuntime.launchReason tail
  check "shared runtime: the fallback names the library and the loader's whole reason"
    (r == "libideil_engine.dylib: segment '__TEXT' load command content extends beyond end of file")
    r
  let other := Ideil.Engine.SharedRuntime.launchReason "first\nsomething else went wrong\n"
  check "shared runtime: another failure: its last line" (other == "something else went wrong")
    other

/-- Every check of this module. -/
def runAll (check : Check) : IO Unit := do
  reasons check
  pins check
  checks check
  worker check

end LeanTests.SharedRuntime
