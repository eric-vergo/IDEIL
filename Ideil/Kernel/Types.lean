/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Json
import Lean.Environment

/-!
# Kernel data

The data types of `Ideil.Kernel.Verify` live here (same fully qualified names) so that
`Engine.verify` can name them and the worker protocol can serialise them; the functions stay in
`Ideil/Kernel/Verify.lean`. So does what the re-check is given, `ElabResult`: the engine fills it
in, the export reads its last environment. This module imports no engine module, so the engine
layer can sit on top of the kernel's.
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

/-- What an in-process engine elaborated: the imported environment and the environment after
each command, in order. The re-check exports from the last one (`finalEnv`). -/
structure ElabResult where
  /-- The environment after the imports. -/
  headerEnv : Lean.Environment
  /-- One entry per command, in order. -/
  commands : Array CommandEnv

/-- The environment after the last command. -/
def ElabResult.finalEnv (r : ElabResult) : Lean.Environment :=
  (r.commands.back?.map (·.env)).getD r.headerEnv

end Ideil.Kernel

namespace Ideil.Kernel.Verify

/-- The second checker run on the saved file. -/
inductive Checker where
  /-- `con-leche --verified`, the toolchain's checker written and proved in Lean. -/
  | conLeche
  /-- No checker. -/
  | off
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

/-- How a checker run ended (`Ideil.Kernel.Verify.judge` is the rule). -/
inductive Outcome where
  /-- The checker exited 0, said it accepted at least as many declarations as IDEiL wrote
  (counted as it counts them: `Ideil.Kernel.Verify.Census.declarations`), and the export held a
  record of every declaration of the file IDEiL meant to judge. -/
  | accepted
  /-- The checker exited 1 with its rejection wording (`invalid:`): it rejected a declaration. -/
  | rejected
  /-- The checker exited 2: it declined to decide (a use of `sorryAx`, another axiom it does not
  take, such as the one `native_decide` adds). -/
  | declined
  /-- The checker exited 3: it gave no answer (a usage or parse error, its fuel ran out). -/
  | noAnswer
  /-- No verdict: the export was not complete, the checker exited 0 without saying it accepted
  every record, exited 1 without a rejection (an uncaught exception), any other exit code, or an
  exception while exporting. -/
  | error
  /-- The checker did not finish within the time limit and was killed. -/
  | timeout
  /-- No checker ran: it is switched off, its program was not found or is not the one IDEiL was
  built with, or the file declares nothing to check. -/
  | unavailable
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

/-- Why the re-check does not judge an item of the file. -/
inductive UnjudgedKind where
  /-- An `unsafe` declaration: the exporter writes no unsafe constant, and no safe declaration
  can use one. -/
  | unsafeDecl
  /-- A `partial` definition: the constant holding its body (the compiler's `_unsafe_rec`
  helper, of `partial` safety) is left out; what the file can state about it rests on the
  opaque constant of its name, which is judged. -/
  | partialImpl
  /-- An `example`: it adds no constant to the environment, so there is nothing to export.
  Found wherever Lean elaborated one: written in the file, under a command combinator, made by
  a macro or by a command elaborator (`Ideil.Engine.Embedded.foundOf`). -/
  | exampleCmd
  /-- A declaration Lean elaborated whose constant did not stay in the environment (a `recall`,
  or a command that elaborated a declaration and then put the environment back): nothing of it
  is in the export. -/
  | discardedDecl
  /-- A command of which Lean kept no record of what it elaborated (its information tree is
  missing, or information trees were switched off): what it elaborated is not known, so the
  file is not known to hold only judged items. -/
  | unseenCmd
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

/-- An item of the file the re-check does not judge (`Ideil.Kernel.Verify.unjudgedOf`). -/
structure Unjudged where
  /-- Why it is not judged. -/
  kind : UnjudgedKind
  /-- The declaration's name as the user wrote it (`example` for an example), macro scopes
  erased; empty for a constant not kept whose name is internal. -/
  name : String
  /-- 0-based line of the declaration. -/
  line : Nat
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

/-- The result of exporting a file's constants and running a checker on them. -/
structure Verdict where
  /-- How the run ended. -/
  outcome : Outcome
  /-- Checker exit code; `none` for a timeout or when no checker ran. -/
  code : Option UInt32 := none
  /-- The declarations the checker said it accepted (`accepted N declarations`). -/
  accepted : Nat := 0
  /-- The declarations IDEiL wrote into the export (with the dependency closure), counted as
  con-leche counts them (`Ideil.Kernel.Verify.Census.declarations`). -/
  records : Nat := 0
  /-- Of the file's own constants, how many IDEiL meant to judge (the safe ones: the exporter
  writes no unsafe constant), each confirmed to have a record in the export. -/
  judged : Nat := 0
  /-- Short reason for a decline, rejection, missing answer or error. -/
  reason : String := ""
  /-- Export plus checker wall time. -/
  ms : Nat := 0
  /-- Size of the exported NDJSON in bytes. -/
  exportBytes : Nat := 0
  /-- Of `ms`, the time spent exporting. -/
  exportMs : Nat := 0
  /-- The checker that was asked to run. -/
  checker : Checker := .conLeche
  /-- The declaration a rejection or decline names (`[at theorem bad, …]`), if any. -/
  failingDecl? : Option Lean.Name := none
  /-- The file's declarations every constant of which went into the export (an engine that
  knows the file's commands fills it in; `0` otherwise). -/
  judgedDecls : Nat := 0
  /-- The items of the file the re-check does not judge (`unsafe` declarations, `partial`
  definitions' bodies, `example`s), filled in by an engine that knows the file's commands. An
  acceptance with any is an acceptance of the judged part only. -/
  unjudged : Array Unjudged := #[]
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

end Ideil.Kernel.Verify
