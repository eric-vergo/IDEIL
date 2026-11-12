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
This module imports no engine module, so the engine layer can sit on top of the kernel's. -/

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

inductive Mode where
  | cpp
  | lean4lean
  | skip
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

structure KernelError where
  /-- 0-based line of the command whose constants were rejected. -/
  line : Nat
  message : String
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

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
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

end Ideil.Kernel.Route

namespace Ideil.Kernel.Verify

inductive Checker where
  | conLeche
  | leanchecker
  | off
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

inductive Outcome where
  | accepted
  | rejected
  | declined
  | error
  | timeout
  | unavailable
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

structure Verdict where
  outcome : Outcome
  /-- Checker exit code; `none` for a timeout or when no checker ran. -/
  code : Option UInt32 := none
  /-- Declarations the checker reports as accepted. -/
  accepted : Nat := 0
  /-- Short reason for a decline/reject/error. -/
  reason : String := ""
  /-- Export plus checker wall time. -/
  ms : Nat := 0
  exportBytes : Nat := 0
  /-- Of `ms`, the time spent exporting. -/
  exportMs : Nat := 0
  checker : Checker := .conLeche
  /-- E1b: the declaration a reject/decline names (`[at theorem bad, …]`), if any. -/
  failingDecl? : Option Lean.Name := none
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

end Ideil.Kernel.Verify
