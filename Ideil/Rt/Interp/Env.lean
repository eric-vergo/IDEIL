/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Compiler.IR.CompilerM
import Ideil.Rt.Interp.Value

/-!
# `Ideil.Rt.Interp.Env`: IR declarations by name, configuration, interpreter state (WP-11)

Declarations are looked up lazily in a `Lean.Environment` with `Lean.IR.findEnvDecl`
(the elaborated file's own IR, and the imported modules' IR that the frontend loads).
-/

namespace Ideil.Rt.Interp

open Lean

structure Config where
  /-- Evaluation steps (one per `let`, call and `jmp`). -/
  fuel : Nat := 10_000_000
  /-- Maximum depth of non-tail calls. -/
  maxDepth : Nat := 4000
  deriving Inhabited

structure Ctx where
  env : Environment
  cfg : Config

structure St where
  fuel : Nat
  /-- Values of zero-parameter declarations (constants and closed terms), computed once. -/
  consts : Std.HashMap Name Value := {}
  /-- Declarations already looked up. -/
  decls : Std.HashMap Name IR.Decl := {}

abbrev M := ReaderT Ctx (EStateM Error St)

def findDecl? (n : Name) : M (Option IR.Decl) := do
  if let some d := (← get).decls[n]? then return some d
  match IR.findEnvDecl (← read).env n with
  | some d =>
    modify fun s => { s with decls := s.decls.insert n d }
    return some d
  | none => return none

/-- A declaration by name; `f._boxed` falls back to `f` (boxing is the identity here). -/
def getDecl (n : Name) : M IR.Decl := do
  if let some d ← findDecl? n then return d
  if let .str p "_boxed" := n then
    if let some d ← findDecl? p then return d
  throw (.unsupported s!"no IR for {n}")

def tick : M Unit := do
  let s ← get
  if s.fuel == 0 then throw .outOfFuel
  set { s with fuel := s.fuel - 1 }

end Ideil.Rt.Interp
