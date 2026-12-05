/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Engines
import Ideil.UI.EngineBridge.Config
import LeanTests.Support.Permits

/-!
# The cost of the question about the inputs

`ideil-engine-test --inputs-cost KIND FILE ROUNDS LINE COL`: opens `FILE` in an engine of `KIND`
(`supervised` or `embedded`, as the editor creates them: `Project.createSupervised`,
`Project.createEmbedded`), waits until it finished, and asks it about its inputs `ROUNDS` times
(`Engine.inputs`: the first question lists the files, each later one is a `stat` of each). For each
round it prints its duration and the interval of the periodic question that follows it
(`EngineBridge.inputsIntervalMs` with the default `Config`). Then it measures the latency of a hover
at `LINE:COL` (1-based) alone, and while a round of the question runs on a task of its own, as the
bridge runs it:

```
listed answer=<the answer>
round=<k> ms=<duration> interval=<ms>
hover alone=<ms> during=<ms> roundMs=<ms>
```

The rounds run one after the other on a quiet engine. A machine under load stretches every figure:
the caller reports the load average beside them.
-/

namespace LeanTests.InputsCostProbe

/-- The answer of `Engine.inputs` as one word and its count or reason. -/
def answerText : Ideil.Engine.InputsState → String
  | .unchanged n => s!"unchanged {n}"
  | .changed m => s!"changed {m}"
  | .incomplete why => s!"incomplete {why}"
  | .untracked => "untracked"

/-- The probe of the module docstring. Exit code 0, or 2 for a usage error. -/
def run (args : List String) : IO UInt32 := do
  let [kind, file, rounds, line, col] := args
    | IO.eprintln "usage: --inputs-cost supervised|embedded FILE ROUNDS LINE COL"; return 2
  let path ← Ideil.Project.absolutize file
  let text ← IO.FS.readFile path
  let permit ← LeanTests.Support.permit .engine
  let (eng, _) ← if kind == "embedded" then Ideil.Project.createEmbedded permit path
    else Ideil.Project.createSupervised permit path
  eng.openDoc path text
  discard <| eng.waitIdle 600000
  let cfg : Ideil.UI.EngineBridge.Config := {}
  let first ← eng.inputs
  IO.println s!"listed answer={answerText first}"
  for k in [0:rounds.toNat?.getD 5] do
    let t0 ← IO.monoNanosNow
    let i ← eng.inputs
    let ms := ((← IO.monoNanosNow) - t0) / 1000000
    let iv := Ideil.UI.EngineBridge.inputsIntervalMs cfg.inputsPollMs cfg.inputsCoreShare ms
    IO.println s!"round={k + 1} ms={ms} interval={iv} answer={answerText i}"
  let pos : Ideil.Engine.Pos := ⟨(line.toNat?.getD 1) - 1, (col.toNat?.getD 1) - 1⟩
  let hover : IO Nat := do
    let t0 ← IO.monoNanosNow
    discard <| eng.hoverAt pos
    return ((← IO.monoNanosNow) - t0) / 1000000
  discard hover
  let alone ← hover
  let t0 ← IO.monoNanosNow
  let round ← IO.asTask (prio := .dedicated) eng.inputs
  let during ← hover
  discard <| IO.wait round
  let roundMs := ((← IO.monoNanosNow) - t0) / 1000000
  IO.println s!"hover alone={alone} during={during} roundMs={roundMs}"
  eng.shutdown
  return 0

end LeanTests.InputsCostProbe
