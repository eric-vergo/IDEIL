/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lake

/-!
# The TeX spike's package

A throwaway research package: the metrics slice and the spike executable.
-/

open Lake DSL
package texspike
lean_lib Metrics
@[default_target] lean_exe spike where root := `Spike
