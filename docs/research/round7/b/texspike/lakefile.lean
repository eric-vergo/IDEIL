import Lake
open Lake DSL
-- Throwaway spike package (round-7 research B).
package texspike
lean_lib Metrics
@[default_target] lean_exe spike where root := `Spike
