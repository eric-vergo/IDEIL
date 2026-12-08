/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Manual.Figures.Proofs
import Manual.Figures.Arch
import Manual.Figures.Shots

/-!
# The statements of the manual's linked figures, as a record

`scripts/docs-build.sh` elaborates this file with `lake env lean` (in `manual/`, after the
manual's build). The command at its end prints, for each figure of the imported modules that a
link command links to a theorem, these lines:

* `figure F`;
* `theorem T H` for each linked theorem `T`, where `H` is the hash of its statement;
* `pin C H` for each definition `C` whose value the statement states (PILean's `statementPins`,
  what `figure_pins%` wrote), sorted by name, where `H` is the hash of that value.

The hash is Lean's structural hash of a term (`Lean.Expr.hash`, 32 bits), which does not change
with the names of bound variables. The build compares the lines with the tracked file
`manual/figure-statements.txt` and stops when they are different. So a change to a drawing
function, to the data or to a function of IDEiL that a figure uses is a difference in a tracked
file, which a person examines. The comparison finds a change; it is not a proof of anything, and
two different terms can have the same hash.

The modules are those of `manual/Manual/Figures/` that register figures. A new module with
linked figures is added to the imports above.
-/

open Lean Elab Command Meta in
/-- Prints the record of the linked figures of the environment (see the module docstring). -/
elab "#figure_statements" : command => do
  let env ← getEnv
  let mut out : Array String := #[]
  for r in PILean.Trust.sortedFigures env do
    let thms := PILean.Trust.figureTheorems env r.decl ++ PILean.Trust.weakTheorems env r.decl
    if thms.isEmpty then continue
    out := out.push s!"figure {r.decl}"
    for t in thms do
      let some c := env.find? t | throwError "no theorem {t}"
      out := out.push s!"theorem {t} {c.type.hash}"
      let pins ← liftTermElabM <| PILean.Trust.statementPins c.type
      let lines := pins.map fun (n, v) => s!"pin {n} {v.hash}"
      out := out ++ lines.qsort (· < ·)
  IO.println ("\n".intercalate out.toList)

#figure_statements
