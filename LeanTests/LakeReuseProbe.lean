/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Engines

/-!
# Open-to-engine probe

`ideil-engine-test --lake-reuse-probe FILE…`: opens the files one after the other in one process,
as tabs that each get their own supervised engine, and prints per file, in milliseconds from the
open, when the engine was started (`Project.createSupervised` returned: the Lake lookup and the
worker's spawn), when the first diagnostic arrived, and when the file was fully elaborated:

```
file=<name> start=<ms> firstDiag=<ms or -> idle=<ms> diags=<count> warning=<Lake's or ->
```

Each engine is shut down before the next file opens (one Mathlib-sized worker at a time). Only
APIs that predate the project record are used, so the same file measures a parent commit.
-/

namespace LeanTests.LakeReuseProbe

/-- Measure each of `files` (see the module docstring); exit code 0. -/
def run (files : List String) : IO UInt32 := do
  for f in files do
    let path : System.FilePath := f
    let text ← IO.FS.readFile path
    let t0 ← IO.monoMsNow
    let (eng, info) ← Ideil.Project.createSupervised path
    let t1 ← IO.monoMsNow
    eng.openDoc path text
    let idle ← IO.asTask (prio := .dedicated) (eng.waitIdle 600000)
    let mut first? : Option Nat := none
    repeat
      if first?.isNone && !(← eng.diagnostics).isEmpty then
        first? := some ((← IO.monoMsNow) - t0)
      if ← IO.hasFinished idle then break
      IO.sleep 20
    let t3 ← IO.monoMsNow
    let n := (← eng.diagnostics).size
    let firstS := (first?.map toString).getD "-"
    IO.println s!"file={path.fileName.getD f} start={t1 - t0} firstDiag={firstS} idle={t3 - t0} \
      diags={n} warning={(info.warning?.getD "-").take 60}"
    eng.shutdown
  return 0

end LeanTests.LakeReuseProbe
