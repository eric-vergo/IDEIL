import Lean
import Lean4Lean.Replay
import Ideil.Engine.Types

/-!
# Kernel route (WP-07 B)

`--kernel cpp|lean4lean|skip` (env `IDEIL_KERNEL`) chooses who type-checks the
declarations of the open file in the embedded engine:

* `cpp` (default): the C++ kernel, as usual.
* `lean4lean`: the elaborator runs with `debug.skipKernelTC := true`, and once a
  version is elaborated every command's new constants are replayed, in order,
  through lean4lean's `addDecl` (`Lean4Lean.Replay.replay`) against a mirrored
  `Lean.Kernel.Environment` that starts from the imported environment. A
  rejected command is reported at its line; the mirror then continues from the
  elaborator's environment after that command, so later commands are still
  checked.
* `skip`: `debug.skipKernelTC := true` and nothing else. Nothing checks the
  declarations; the badge says `kernel: NONE`.

Imported constants are not re-checked (they come from `.olean`s built by the
toolchain); only the file's own constants are.
-/

namespace Ideil.Kernel.Route

open Lean

inductive Mode where
  | cpp
  | lean4lean
  | skip
deriving BEq, Inhabited, Repr

namespace Mode

def name : Mode → String
  | .cpp => "cpp"
  | .lean4lean => "lean4lean"
  | .skip => "skip"

def parse? : String → Option Mode
  | "cpp" => some .cpp
  | "lean4lean" => some .lean4lean
  | "skip" => some .skip
  | _ => none

/-- Whether the embedded engine should bypass the C++ kernel. -/
def skipsCpp : Mode → Bool
  | .cpp => false
  | _ => true

end Mode

structure KernelError where
  /-- 0-based line of the command whose constants were rejected. -/
  line : Nat
  message : String
deriving Inhabited, Repr

structure Outcome where
  /-- Declarations lean4lean added (constructors and recursors are generated
  with their inductive and compared, not counted). -/
  checked : Nat := 0
  /-- Commands that added constants. -/
  commands : Nat := 0
  errors : Array KernelError := #[]
  ms : Nat := 0
  /-- E1b: 0-based start lines of the commands whose constants lean4lean accepted (in order). -/
  okLines : Array Nat := #[]
deriving Inhabited, Repr

/-- The constants of `env` (stage 2: added after the imports) that `mirror` lacks. -/
def newConstants (mirror : Kernel.Environment) (env : Kernel.Environment) :
    Std.HashMap Name ConstantInfo :=
  env.constants.foldStage2 (fun m n ci =>
    if mirror.constants.contains n then m else m.insert n ci) {}

/-- Replays `consts` through lean4lean into `mirror`. Anything lean4lean prints
(slow-declaration notes) is swallowed so it cannot reach the terminal. -/
def replayInto (mirror : Kernel.Environment) (consts : Std.HashMap Name ConstantInfo) :
    IO (Nat × Kernel.Environment) := do
  let (_, r) ← IO.FS.withIsolatedStreams (isolateStderr := true) do
    Lean4Lean.Replay.replay { newConstants := consts, checkQuot := false } mirror
  return r

/-- Checks each command's new constants in order, starting from `header`. -/
def checkKernelEnvs (header : Kernel.Environment) (cmds : Array (Nat × Kernel.Environment)) :
    IO Outcome := do
  let t0 ← IO.monoMsNow
  let mut mirror := header
  let mut out : Outcome := {}
  for (line, env) in cmds do
    let consts := newConstants mirror env
    if consts.isEmpty then continue
    out := { out with commands := out.commands + 1 }
    try
      let (n, env') ← replayInto mirror consts
      mirror := env'
      out := { out with checked := out.checked + n, okLines := out.okLines.push line }
    catch e =>
      let msg := (toString e).replace "\n" " "
      out := { out with errors := out.errors.push { line, message := s!"lean4lean: {msg}" } }
      -- carry on from what the elaborator built, so later commands are checked
      mirror := env
  return { out with ms := (← IO.monoMsNow) - t0 }

def check (r : Engine.ElabResult) : IO Outcome :=
  checkKernelEnvs r.headerEnv.toKernelEnv (r.commands.map fun c => (c.line, c.env.toKernelEnv))

/-- The status-bar badge for a finished lean4lean run. -/
def Outcome.label (o : Outcome) : String :=
  if o.errors.isEmpty then s!"kernel: lean4lean ✓ {o.checked}"
  else s!"kernel: lean4lean ✗ {o.errors.size}"

end Ideil.Kernel.Route
