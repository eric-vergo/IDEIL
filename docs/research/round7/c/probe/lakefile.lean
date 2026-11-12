-- Research probes of agent C (round 7): small executables over IDEiL's library, built against the
-- worktree's own build (a path dependency). Not product code.
import Lake
open Lake DSL

package «ideil-probe»

require ideil from "../../../../.."

lean_exe «serve-probe» where
  root := `ServeProbe

lean_exe «fuzz-probe» where
  root := `FuzzProbe

lean_exe «osc-probe» where
  root := `OscProbe
