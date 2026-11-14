/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.SharedRuntime
import Ideil.Rt.Sysroot
import Ideil.Engine.RuntimePins
import Ideil.Engine.Supervised
import Ideil.Engine.Embedded.Plugins

/-!
# The shared-runtime worker: which worker a supervised engine runs

Lake lists the shared libraries of a file's precompiled imports (a Verso document's, a
blueprint's) under `plugins`, and Lean's server loads them, so that those packages' elaborators
run natively. A process can host them only when it runs on the toolchain's shared runtime
(`libleanshared.dylib` and its companions), which the statically linked `ideil-engine` does not
(`docs/decisions/WP7-EN7-worker-memory.md`, section 3). The default worker is therefore IDEiL's
engine library on the installed toolchain's shared runtime:

    ideil-engine-rt <toolchain>/lib/lean <dir>/libideil_engine.dylib --serve …

`ideil-engine-rt` (`c/ideil_engine_rt.c`) loads the toolchain's runtime libraries by the
absolute paths given here, then the engine library, and runs the engine; its plugins later bind
to the same copies. The launcher is started without any of the dynamic loader's `DYLD_` variables
(`loaderEnv`), which would make it load a library of the same name from another folder, and it
refuses to run when one is set: it loads exactly the files the check below saw.
`workerCommand` chooses:

1. The test build's `workerExe` hook set (`IDEIL_WORKER_EXE`, `Ideil.Rt.TestHooks`; the product
   reads none): that program (tests, wrappers); it hosts plugins when it links the shared runtime
   itself (`Embedded.linksSharedLean`).
2. `IDEIL_WORKER_RUNTIME=builtin`: the built-in engine, `ideil-engine` (no message: the user
   chose it).
3. Not macOS, or the build recorded no runtime pins: the built-in engine.
4. The launcher and the engine library next to this program (`findShared`) and the installed
   toolchain's runtime libraries the ones IDEiL was built with (`check`): the shared-runtime
   worker, with the built-in engine kept as its fallback for a launch that fails.
5. Otherwise the built-in engine, with a message once per app run (`fallbackMessage`): which
   toolchain, what was wrong, and what the user loses.

## The check

Each of `libNames` in the toolchain's `lib/lean` must exist and have the size and sha256 that
IDEiL's build recorded (`buildPins`, a constant compiled into the program). Sizes are compared
first; the hashes (about 0.1 s for all five, `Ideil.Rt.sha256File`) only when every size
matches. The verdict is kept for the process together with each file's path, size and
modification time (`FileState`): a later engine stats the five files and reuses it while they
are unchanged, so the check runs once per app run and library state.

A worker that the launcher could not start (exit status `launchFailedCode` before the worker said
`hello`: a library that passed the check but does not load) is replaced by the built-in engine
for that file and for the rest of the run (`noteLaunchFailure`), with the same kind of message.

## Main definitions

* `Verdict`, `verify`, `check`: the comparison of the installed libraries with the build's.
* `findShared`: where the launcher and the engine library are.
* `WorkerCmd`, `workerCommand`, `loaderEnv`: the worker a supervised engine starts, and the
  environment it starts with.

## References

* `docs/decisions/WP7-EN9-shared-runtime-worker.md`: the design, the alternatives, the
  entitlements a notarized build would need, the measurements.
-/

namespace Ideil.Engine.SharedRuntime

/-- What the check of the installed runtime libraries found. -/
inductive Verdict where
  /-- Every library is there with the build's size and sha256. -/
  | ok
  /-- `lib` is not in the toolchain's `lib/lean`. -/
  | missing (lib : String)
  /-- `lib` is there but differs from the build's (`what`: its size or its sha256). -/
  | mismatch (lib what : String)
  deriving BEq, Repr, Inhabited

/-- A library file's path, size and modification time (seconds, nanoseconds): the key under which
a verdict is kept. -/
structure FileState where
  /-- The file's path. -/
  path : String
  /-- Its size in bytes. -/
  bytes : Nat
  /-- Its modification time (seconds since the epoch, nanoseconds). -/
  mtime : Int × Nat
  deriving BEq, Repr, Inhabited

/-- The state of the file at `p`; `none` when it is missing or cannot be read. -/
def fileState? (p : System.FilePath) : IO (Option FileState) := do
  try
    let m ← p.metadata
    return some { path := p.toString, bytes := m.byteSize.toNat,
                  mtime := (m.modified.sec, m.modified.nsec.toNat) }
  catch _ => return none

/-- The verdict on libraries with sizes `sizes` (`none`: missing), in the order of `pins`, before
any hash: the first missing library, else the first whose size differs, else `none` (hash them). -/
def judgeSizes (pins : Array Pin) (sizes : Array (Option Nat)) : Option Verdict := Id.run do
  for (p, s?) in pins.zip sizes do
    if s?.isNone then return some (.missing p.name)
  for (p, s?) in pins.zip sizes do
    if let some s := s? then
      if s != p.bytes then
        return some (.mismatch p.name s!"{s} bytes, IDEiL's build had {p.bytes}")
  return none

/-- The verdict on the libraries of `pins` in `dir`: `judgeSizes`, then each sha256 (`hash`,
default `Ideil.Rt.sha256File`) against the pin's. -/
def verify (dir : System.FilePath) (pins : Array Pin)
    (hash : String → IO String := Ideil.Rt.sha256File) : IO Verdict := do
  let states ← pins.mapM fun p => fileState? (dir / p.name)
  if let some v := judgeSizes pins (states.map (·.map (·.bytes))) then return v
  for p in pins do
    let h ← try hash (dir / p.name).toString catch _ => pure ""
    if h.isEmpty then return .missing p.name
    if h != p.sha256 then return .mismatch p.name "its sha256 differs from IDEiL's build"
  return .ok

/-- The last check: the files' states it was made on, and its verdict. -/
builtin_initialize lastCheck : IO.Ref (Option (Array (Option FileState) × Verdict)) ←
  IO.mkRef none

/-- How many times `check` hashed the libraries in this process (tests and the measurement). -/
builtin_initialize hashRuns : IO.Ref Nat ← IO.mkRef 0

/-- The verdict on the runtime libraries in `dir` against `pins` (default the build's), and
whether this call computed it: the last verdict while every file keeps its path, size and
modification time, else `verify` (kept as the new last verdict). -/
def check (dir : System.FilePath) (pins : Array Pin := buildPins) : IO (Verdict × Bool) := do
  let states ← pins.mapM fun p => fileState? (dir / p.name)
  if let some (s, v) ← lastCheck.get then
    if s == states then return (v, false)
  let v ← verify dir pins
  hashRuns.modify (· + 1)
  lastCheck.set (some (states, v))
  return (v, true)

/-- The one-line message for falling back to the built-in engine because of `why`, about the
toolchain `toolchain` at `dir`: what was wrong and what the user loses. -/
def fallbackMessage (toolchain : String) (dir : System.FilePath) (why : String) : String :=
  s!"{toolchain} ({dir}): {why}; using IDEiL's built-in engine: Lake's plugins are not \
  loaded, so files that import precompiled packages (Verso documents, blueprints) check slower"

/-- What `v` means for the message (`none` for `.ok`). -/
def Verdict.why? : Verdict → Option String
  | .ok => none
  | .missing lib => some s!"the runtime library {lib} is missing"
  | .mismatch lib what => some s!"the runtime library {lib} is not the one IDEiL was built \
      with ({what})"

/-- The exit status of `ideil-engine-rt` when a library or the engine cannot be loaded. -/
def launchFailedCode : UInt32 := 70

/-- The launcher and the engine library for a program in `dir`: `dir/ideil-engine-rt` with
`libideil_engine.dylib` in `dir/../Frameworks` (the app bundle), `dir/../lib` (Lake's build
folder) or `dir`; `none` when either is missing. -/
def findShared (dir : System.FilePath) : IO (Option (System.FilePath × System.FilePath)) := do
  let launcher := dir / "ideil-engine-rt"
  unless ← Ideil.Rt.IO.fileExists launcher do return none
  let lib := "libideil_engine.dylib"
  let up := dir.parent.getD dir
  for p in #[up / "Frameworks" / lib, up / "lib" / lib, dir / lib] do
    if ← Ideil.Rt.IO.fileExists p then return some (launcher, p)
  return none

/-- The worker a supervised engine starts. -/
structure WorkerCmd where
  /-- The program. -/
  exe : System.FilePath
  /-- Its arguments before the worker's own (`Worker.Args.toList`): the launcher's two paths. -/
  pre : Array String := #[]
  /-- The worker runs on the shared runtime and loads Lake's plugins. -/
  shared : Bool := false
  /-- The built-in engine to switch to when the launcher fails (`launchFailedCode`). -/
  fallback? : Option System.FilePath := none
  /-- The one-time message (the first engine that falls back in this process shows it). -/
  note? : Option String := none
  /-- The environment overrides the worker starts with (`loaderEnv` for the shared-runtime
  worker). -/
  env : Array (String × Option String) := #[]
  deriving Inhabited

/-- The overrides that unset every `DYLD_` variable of this process's environment: the dynamic
loader would otherwise look a library loaded by path up by its name in `DYLD_LIBRARY_PATH` (and
the like) first, and the shared-runtime worker would run on a library the check never saw. -/
def loaderEnv : IO (Array (String × Option String)) := do
  return (← Ideil.Rt.IO.environ).filterMap fun (k, _) =>
    if k.startsWith "DYLD_" then some (k, none) else none

/-- The reason the shared-runtime worker was given up on in this process (`noteLaunchFailure`). -/
builtin_initialize broken : IO.Ref (Option String) ← IO.mkRef none

/-- Whether this process has shown the fallback message. -/
builtin_initialize noted : IO.Ref Bool ← IO.mkRef false

/-- `msg` the first time this process falls back with a message, `none` after. -/
def noteOnce (msg : String) : IO (Option String) := do
  if ← noted.swap true then return none
  return some msg

/-- The reason in the launcher's stderr tail `tail`, short enough for a message: from the dynamic
loader's `cannot load dlopen(<path>, …): tried: '<path>' (<reason>)` the library's file name and
the reason in the last parentheses (the paths would push the reason past any cut); otherwise the
last non-empty line, at most 240 characters. -/
def launchReason (tail : String) : String :=
  let lines := (tail.splitOn "\n").map (·.trimAscii.toString) |>.filter (!·.isEmpty)
  let line := ((lines.reverse.find? (fun l => (l.splitOn "cannot load").length > 1)).orElse
    fun _ => lines.getLast?).getD ""
  let parts := line.splitOn "("
  let reason := if line.endsWith ")" && parts.length > 2 then
      ((parts.getLastD "").dropEnd 1).toString else ""
  let lib := match (line.splitOn "dlopen(").drop 1 with
    | rest :: _ => (((rest.splitOn ",").headD "").splitOn "/").getLastD ""
    | [] => ""
  if !reason.isEmpty && !lib.isEmpty then s!"{lib}: {reason}"
  else if line.length ≤ 240 then line else (line.take 239).toString ++ "…"

/-- The shared-runtime worker failed to start (the launcher's stderr tail `tail`): no engine of
this process uses it again; the message for the engine that switches to the built-in one. -/
def noteLaunchFailure (tail : String) : IO String := do
  let dir := (← Ideil.Rt.sysroot) / "lib" / "lean"
  let why := s!"the shared runtime did not load ({launchReason tail})"
  broken.set (some why)
  noted.set true
  return fallbackMessage Ideil.Rt.ownToolchain dir why

/-- The worker for the next supervised engine (the rules of the module docstring). `static`
finds the built-in engine (default `Supervised.findWorker`); `libDir?` is the folder of the
toolchain's runtime libraries (default: IDEiL's toolchain's `lib/lean`, `Ideil.Rt.sysroot`). -/
def workerCommand (static : IO String := Supervised.findWorker)
    (libDir? : Option System.FilePath := none) : IO WorkerCmd := do
  if let some e ← Ideil.Rt.TestHooks.get .workerExe then
    if !e.isEmpty then return { exe := e, shared := ← Embedded.linksSharedLean ⟨e⟩ }
  let builtin (note? : Option String) : IO WorkerCmd := do
    return { exe := ← static, note? }
  if (← IO.getEnv "IDEIL_WORKER_RUNTIME") == some "builtin" then return ← builtin none
  if !System.Platform.isOSX || buildPins.isEmpty then return ← builtin none
  let some dir := (← IO.appPath).parent | builtin none
  let libDir ← match libDir? with
    | some d => pure d
    | none => try pure ((← Ideil.Rt.sysroot) / "lib" / "lean") catch _ => return ← builtin none
  let msg (why : String) := fallbackMessage Ideil.Rt.ownToolchain libDir why
  if let some why ← broken.get then return ← builtin (← noteOnce (msg why))
  let some (launcher, lib) ← findShared dir
    | builtin (← noteOnce (msg s!"IDEiL's shared engine (ideil-engine-rt, \
        libideil_engine.dylib) is not installed beside {dir}"))
  let (v, _) ← check libDir
  if let some why := v.why? then return ← builtin (← noteOnce (msg why))
  return { exe := launcher, pre := #[libDir.toString, lib.toString], shared := true,
           fallback? := some (← static), env := ← loaderEnv }

end Ideil.Engine.SharedRuntime
