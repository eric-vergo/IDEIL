/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Json
import Lean.Environment

/-!
# Kernel data

The data types of `Ideil.Kernel.Route` and `Ideil.Kernel.Verify` live here (same fully
qualified names) so that `Engine.kernelCheck`/`Engine.verify` can name them and the worker
protocol can serialise them; the functions stay in `Ideil/Kernel/{Route,Verify}.lean`. So does
what the kernel checks are given, `ElabResult`: the engine fills it in, the kernel route replays it.
This module imports no engine module, so the engine layer can sit on top of the kernel's.
-/

/-- Checker exit codes on the wire (the toolchain has JSON instances only for `UInt64`). -/
instance : Lean.ToJson UInt32 := ⟨fun n => Lean.toJson n.toNat⟩
instance : Lean.FromJson UInt32 := ⟨fun j => do
  let n ← j.getNat?
  if n < UInt32.size then return n.toUInt32 else throw s!"{n} does not fit in UInt32"⟩

namespace Ideil.Kernel

/-- The environment after one command of the elaborated file. -/
structure CommandEnv where
  /-- 0-based line where the command starts. -/
  line : Nat
  /-- The environment after the command. -/
  env : Lean.Environment

/-- What an in-process engine elaborated: the imported environment and the
environment after each command, in order (the input of the kernel checks). -/
structure ElabResult where
  /-- The environment after the imports. -/
  headerEnv : Lean.Environment
  /-- One entry per command, in order. -/
  commands : Array CommandEnv

/-- The environment after the last command. -/
def ElabResult.finalEnv (r : ElabResult) : Lean.Environment :=
  (r.commands.back?.map (·.env)).getD r.headerEnv

end Ideil.Kernel

namespace Ideil.Kernel.Route

/-- Who type-checks the declarations of the open file in the embedded engine. -/
inductive Mode where
  /-- The C++ kernel, as usual. -/
  | cpp
  /-- The elaborator skips the kernel and lean4lean replays each command's new constants. -/
  | lean4lean
  /-- The kernel is skipped and nothing checks the declarations. -/
  | skip
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

/-- A command whose constants the lean4lean replay rejected. -/
structure KernelError where
  /-- 0-based line of the command whose constants were rejected. -/
  line : Nat
  /-- The rejection message. -/
  message : String
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

/-- The result of a lean4lean replay of a file's commands. -/
structure Outcome where
  /-- Declarations lean4lean added (constructors and recursors are generated
  with their inductive and compared, not counted). -/
  checked : Nat := 0
  /-- Commands that added constants. -/
  commands : Nat := 0
  /-- The commands lean4lean rejected. -/
  errors : Array KernelError := #[]
  /-- Wall time of the replay in milliseconds. -/
  ms : Nat := 0
  /-- 0-based start lines of the commands whose constants lean4lean accepted (in order). -/
  okLines : Array Nat := #[]
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

end Ideil.Kernel.Route

namespace Ideil.Kernel.Verify

/-- The external checker run on save. -/
inductive Checker where
  /-- `con-leche --verified`. -/
  | conLeche
  /-- The official `leanchecker`, run on the export file. -/
  | leanchecker
  /-- No checker. -/
  | off
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

/-- How a checker run ended. -/
inductive Outcome where
  /-- The checker accepted every declaration (exit code 0). -/
  | accepted
  /-- The checker rejected a declaration (exit code 1; for `leanchecker` any non-zero code). -/
  | rejected
  /-- `con-leche` declined to decide (exit code 2), for example because of `sorryAx`. -/
  | declined
  /-- The checker or the export failed (any other exit code, or an exception). -/
  | error
  /-- The checker did not finish within the time limit and was killed. -/
  | timeout
  /-- No checker ran: it is switched off or its executable was not found. -/
  | unavailable
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

/-- The result of exporting a file's constants and running a checker on them. -/
structure Verdict where
  /-- How the run ended. -/
  outcome : Outcome
  /-- Checker exit code; `none` for a timeout or when no checker ran. -/
  code : Option UInt32 := none
  /-- Declarations the checker reports as accepted. -/
  accepted : Nat := 0
  /-- Short reason for a decline/reject/error. -/
  reason : String := ""
  /-- Export plus checker wall time. -/
  ms : Nat := 0
  /-- Size of the exported NDJSON in bytes. -/
  exportBytes : Nat := 0
  /-- Of `ms`, the time spent exporting. -/
  exportMs : Nat := 0
  /-- The checker that was asked to run. -/
  checker : Checker := .conLeche
  /-- The declaration a reject/decline names (`[at theorem bad, …]`), if any. -/
  failingDecl? : Option Lean.Name := none
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

end Ideil.Kernel.Verify
