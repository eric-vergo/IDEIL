/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Engines
import LeanTests.Support.Permits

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

`--late [--serve-precompiled true|false] FILE…` acts on each file's late Lake answer as the
editor's bridge does (`ProjectInfo.lateVerdict?`: a `restart` verdict shuts the engine down and
starts it again with the file's own answer, once) and chooses the start rule for projects with
precompiled libraries (`createSupervised (servePrecompiled? := …)`; default: the engine's own
rule); its lines add `restarted=<0|1> fast=<0|1>` (`fast`: the engine started from the project
record).
-/

namespace LeanTests.LakeReuseProbe

/-- Measure each of `files` (see the module docstring); exit code 0. -/
def run (files : List String) : IO UInt32 := do
  for f in files do
    let path : System.FilePath := f
    let text ← IO.FS.readFile path
    let t0 ← IO.monoMsNow
    let (eng, info) ← Ideil.Project.createSupervised (← LeanTests.Support.permit .engine) path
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

/-- `--late`: as `run`, acting on the late answer, with the start rule `serve?` (the module
docstring). -/
def runLate (serve? : Option Bool) (files : List String) : IO UInt32 := do
  for f in files do
    let path ← Ideil.Project.absolutize f
    let text ← IO.FS.readFile path
    let t0 ← IO.monoMsNow
    let (eng0, info0) ← Ideil.Project.createSupervised (← LeanTests.Support.permit .engine)
      path (servePrecompiled? := serve?)
    let t1 ← IO.monoMsNow
    let fast := info0.check?.isSome
    eng0.openDoc path text
    let mut eng := eng0
    let mut info := info0
    let mut restarted := false
    let mut first? : Option Nat := none
    let deadline := t0 + 600000
    repeat
      if !restarted then
        if let some (.restart _) ← info.lateVerdict? (some path) then
          eng.shutdown
          let (e, i) ← Ideil.Project.createSupervised (← LeanTests.Support.permit .engine)
            path (servePrecompiled? := serve?)
          e.openDoc path text
          eng := e
          info := { i with check? := none }
          restarted := true
          first? := none
      if first?.isNone && !(← eng.diagnostics).isEmpty then
        first? := some ((← IO.monoMsNow) - t0)
      let st ← eng.status
      let checking ← match info.check? with
        | some t => do pure (!restarted && !(← IO.hasFinished t))
        | none => pure false
      if (!st.busy && !checking && (← eng.waitIdle 10)) || (← IO.monoMsNow) ≥ deadline then break
      IO.sleep 20
    let t3 ← IO.monoMsNow
    let n := (← eng.diagnostics).size
    let firstS := (first?.map toString).getD "-"
    IO.println s!"file={path.fileName.getD f} start={t1 - t0} firstDiag={firstS} idle={t3 - t0} \
      diags={n} restarted={if restarted then 1 else 0} fast={if fast then 1 else 0} \
      warning={(info.warning?.getD "-").take 60}"
    eng.shutdown
  return 0

end LeanTests.LakeReuseProbe
