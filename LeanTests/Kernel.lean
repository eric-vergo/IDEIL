/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import Ideil.Kernel.Route
import Ideil.Kernel.Verify

/-!
# Kernel replay test

`ideil-kernel-test`: the lean4lean replay path (`Ideil.Kernel.Route`) on
hand-built declarations, against the imported `Init` environment.

Run by `tests/kernel/run.sh`. Exit code 0 when every check passes.
-/

open Lean Ideil.Kernel

private def mkThm (name : Name) (type value : Expr) : Declaration :=
  .thmDecl { name, levelParams := [], type, value, all := [name] }

private def mkDefn (name : Name) (type value : Expr) : Declaration :=
  .defnDecl { name, levelParams := [], type, value, hints := .abbrev, safety := .safe, all :=
                [name] }

/-- A command environment as the elaborator would leave it with
`debug.skipKernelTC`: the declaration added without any check. -/
def addUnchecked (env : Kernel.Environment) (d : Declaration) : IO Kernel.Environment :=
  match env.addDeclWithoutChecking d with
  | .ok e => pure e
  | .error _ => throw <| .userError "addDeclWithoutChecking failed"

/-- Runs the replay checks; exit code 0 when every check passes. -/
def main : IO UInt32 := do
  Lean.initSearchPath (← Lean.findSysroot)
  let env ← importModules #[{ module := `Init }] {} (trustLevel := 1024)
  let header := env.toKernelEnv
  let mut pass := 0
  let mut fail := 0
  let report (name : String) (ok : Bool) (detail : String) : IO Unit :=
    IO.println s!"{if ok then "PASS" else "FAIL"} {name}: {detail}"
  -- 1. `theorem bad : False := Nat.zero` must be rejected
  let bad := mkThm `bad (.const ``False []) (.const ``Nat.zero [])
  let cmd1 ← addUnchecked header bad
  let o ← Route.checkKernelEnvs header #[(0, cmd1)]
  let ok := o.errors.size == 1 && o.checked == 0
  report "ill-typed theorem rejected" ok (repr o.errors |>.pretty)
  if ok then pass := pass + 1 else fail := fail + 1
  -- 2. a well-typed theorem and def are accepted
  let good := mkThm `good (.const ``True []) (.const ``True.intro [])
  let two := mkDefn `two (.const ``Nat [])
      (mkApp (.const ``Nat.succ []) (mkApp (.const ``Nat.succ []) (.const ``Nat.zero [])))
  let cmd1 ← addUnchecked header good
  let cmd2 ← addUnchecked cmd1 two
  let o ← Route.checkKernelEnvs header #[(0, cmd1), (1, cmd2)]
  let ok := o.errors.isEmpty && o.checked == 2 && o.commands == 2
  report "well-typed declarations accepted" ok s!"checked={o.checked} commands={o.commands}"
  if ok then pass := pass + 1 else fail := fail + 1
  -- 3. an error in one command is reported at its line, and later commands are still checked
  let cmd1 ← addUnchecked header good
  let cmd2 ← addUnchecked cmd1 (mkDefn `wrong (.const ``Nat []) (.const ``True.intro []))
  let cmd3 ← addUnchecked cmd2 two
  let o ← Route.checkKernelEnvs header #[(0, cmd1), (4, cmd2), (7, cmd3)]
  let ok := o.errors.size == 1 && (o.errors[0]?.map (·.line)) == some 4 && o.checked == 2 &&
    o.okLines == #[0, 7]
  report "error located, later commands checked" ok
    s!"errors={(o.errors.map (·.line))} checked={o.checked}"
  if ok then pass := pass + 1 else fail := fail + 1
  -- 4. the C++ kernel agrees on the ill-typed theorem (sanity check of the test itself)
  let ok := match header.addDecl {} bad with | .error _ => true | .ok _ => false
  report "C++ kernel also rejects it" ok ""
  if ok then pass := pass + 1 else fail := fail + 1
  -- 5. verdict-line parsing
  let ok := Verify.parseAccepted? "con-leche: accepted 26 declarations (--verified)\n" == some 26 &&
    Verify.parseReason
        "con-leche: not implemented yet: use of the sorryAx axiom in value of bad [at theorem bad, \
              fold position 302] (--verified) t=0.1s" ==
      "not implemented yet: use of the sorryAx axiom in value of bad" &&
    Verify.parseFailingDecl?
        "con-leche: not implemented yet: use of the sorryAx axiom in value of bad [at theorem bad, \
              fold position 302] (--verified) t=0.1s" == some `bad
  report "verdict parsing" ok ""
  if ok then pass := pass + 1 else fail := fail + 1
  IO.println s!"kernel unit: {pass} passed, {fail} failed"
  return if fail == 0 then 0 else 1
