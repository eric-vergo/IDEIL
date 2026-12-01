/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Compiler.IR.CompilerM
import Ideil.Rt.Interp.Value

/-!
# `Ideil.Rt.Interp.Env`: IR declarations by name, configuration, interpreter state

Declarations are looked up lazily in a `Lean.Environment` with `Lean.IR.findEnvDecl`
(the elaborated file's own IR, and the imported modules' IR that the frontend loads).
-/

namespace Ideil.Rt.Interp

open Lean

/-- The interpreter's limits. -/
structure Config where
  /-- Evaluation steps (one per `let`, call and `jmp`). -/
  fuel : Nat := 10_000_000
  /-- Maximum depth of non-tail calls. -/
  maxDepth : Nat := 4000
  deriving Inhabited

/-- The read-only context of a run: the environment the IR is taken from and the limits. -/
structure Ctx where
  /-- The environment that holds the IR declarations. -/
  env : Environment
  /-- The limits. -/
  cfg : Config

/-- The mutable state of a run: the fuel that is left, and the lookup caches. -/
structure St where
  /-- The evaluation steps left. -/
  fuel : Nat
  /-- The values of declarations with zero parameters (constants and closed terms), calculated one
  time. -/
  consts : Std.HashMap Name Value := {}
  /-- Declarations already looked up. -/
  decls : Std.HashMap Name IR.Decl := {}

/-- The interpreter monad: reads the context, threads the state, throws `Error`. -/
abbrev M := ReaderT Ctx (EStateM Error St)

/-- The IR declaration named `n`, if the environment has one (cached). -/
def findDecl? (n : Name) : M (Option IR.Decl) := do
  if let some d := (← get).decls[n]? then return some d
  match IR.findEnvDecl (← read).env n with
  | some d =>
    modify fun s => { s with decls := s.decls.insert n d }
    return some d
  | none => return none

/-- A declaration by name. If there is no `f._boxed`, the function uses `f` (boxing is the identity
here). -/
def getDecl (n : Name) : M IR.Decl := do
  if let some d ← findDecl? n then return d
  if let .str p "_boxed" := n then
    if let some d ← findDecl? p then return d
  throw (.unsupported s!"no IR for {n}")

/-- Uses one unit of fuel. Fails with `Error.outOfFuel` when no fuel is left. -/
def tick : M Unit := do
  let s ← get
  if s.fuel == 0 then throw .outOfFuel
  set { s with fuel := s.fuel - 1 }

end Ideil.Rt.Interp
