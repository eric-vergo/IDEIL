/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lake

/-!
# Research probes

Small executables over IDEiL's library, built against the checkout's own build (a path
dependency); research material, not product code.
-/

open Lake DSL

package «ideil-probe»

require ideil from "../../../../.."

lean_exe «serve-probe» where
  root := `ServeProbe

lean_exe «fuzz-probe» where
  root := `FuzzProbe

lean_exe «osc-probe» where
  root := `OscProbe
