/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Embedded
import LeanTests.Support.Check
import LeanTests.Support.Permits

/-!
# The header's diagnostics across edits

Run from `LeanTests/Engine.lean`'s `main` (`ideil-engine-test`; `--header-diags` alone). Lean's
incremental processor gives a version whose header is unchanged the old header snapshots without
their messages, so a warning the header produced (an import of a deprecated module) would vanish
at the first edit below the header. The embedded engine (also the supervised worker's) adds the
header's messages back: the warning stays after an edit, goes when the header no longer imports
the module, and comes back with the import.
-/

namespace LeanTests.HeaderDiags

open LeanTests.Support (Check)
open Ideil.Engine

/-- The deprecated-import warnings on the first line of `ds`. -/
def headerWarnings (ds : Array Diagnostic) : Array Diagnostic :=
  ds.filter fun d => d.severity == .warning && d.range.start.line == 0 &&
    (d.message.splitOn "deprecated").length > 1

/-- The checks (see the module docstring). -/
def run (check : Check) : IO Unit := do
  let eng ← Embedded.create (← LeanTests.Support.permit .engine) 60000
  let path : System.FilePath := "/tmp/ideil-header-diags.lean"
  let withImport (n : Nat) := s!"import Lean.Data.RBMap\n\ndef x : Nat := {n}\n"
  eng.openDoc path (withImport 1)
  let _ ← eng.waitIdle 120000
  let d0 ← eng.diagnostics
  check "header diagnostics: the deprecated import's warning after the first check"
    ((headerWarnings d0).size == 1) s!"{repr d0}"
  eng.update 1 (withImport 2)
  let _ ← eng.waitIdle 120000
  let d1 ← eng.diagnostics
  check "header diagnostics: it stays after an edit below the header"
    ((headerWarnings d1).size == 1 && d1.size == d0.size) s!"{repr d1}"
  eng.update 2 (withImport 3)
  let _ ← eng.waitIdle 120000
  let d2 ← eng.diagnostics
  check "header diagnostics: and after a second edit, once" ((headerWarnings d2).size == 1)
    s!"{repr d2}"
  eng.update 3 "\ndef x : Nat := 3\n"
  let _ ← eng.waitIdle 120000
  let d3 ← eng.diagnostics
  check "header diagnostics: gone with the import" ((headerWarnings d3).isEmpty) s!"{repr d3}"
  eng.update 4 (withImport 4)
  let _ ← eng.waitIdle 120000
  eng.update 5 (withImport 5)
  let _ ← eng.waitIdle 120000
  let d5 ← eng.diagnostics
  check "header diagnostics: back with the import, and kept across the next edit"
    ((headerWarnings d5).size == 1) s!"{repr d5}"
  eng.shutdown

end LeanTests.HeaderDiags
