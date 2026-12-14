/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Supervised
import Ideil.Engine.Worker
import LeanTests.Support.Check
import LeanTests.Support.Permits

/-!
# The worker's start with the lines of Lake's artifact cache

`ideil-engine-test --worker-preamble`: the supervised engine with lines on its worker's standard
input before any request (`Supervised.State.preamble`, which the command line announces with
`--import-arts N`) that the worker cannot use. For each case the worker must end at once with exit
code 1, and the engine's status must give the worker's own reason (`worker exited (exit code 1):
worker: …`), not the label of a worker without `hello` (`Supervised.noAnswerTag`), and must never
state a finished check:

* a line that is not such a JSON object;
* fewer lines than announced, so the first request (`openDoc`) is read as one of them;
* a line longer than the worker's reader takes whole (`Ideil.Rt.IO.maxLineBytes`).

The control: one good line, announced as one, and the worker checks the document.
-/

namespace LeanTests.WorkerPreamble

open Ideil.Engine
open LeanTests.Support (Check Span timeOf loadBoundTime)

/-- One line in the shape of Lake's `importArts`, for a module the document does not import. -/
def goodLine : String := "{\"A\":[[\"/tmp/ideil-preamble-A.olean\"],[]]}"

/-- The status of `eng` once its worker's end is reported (`lastError`), or the last status read
within `ms`. -/
def statusAtEnd (eng : Engine) (ms : Nat) : IO EngineStatus := do
  let deadline := (← IO.monoMsNow) + ms
  let mut st ← eng.status
  while st.lastError.isNone && (← IO.monoMsNow) < deadline do
    IO.sleep 50
    st ← eng.status
  return st

/-- The checks of the module docstring. -/
def run (check : Check) : IO Unit := do
  let exe ← Supervised.findWorker
  let huge := "{\"A\":[[\"" ++ String.ofList (List.replicate (Ideil.Rt.IO.maxLineBytes + 16) 'x')
    ++ "\"]]}"
  let cases : List (String × Array String × Nat × String) :=
    [("a line that is not such an object", #["not json"], 1, "bad --import-arts lines"),
     ("fewer lines than announced, then a request", #[goodLine], 2, "bad --import-arts lines"),
     ("a line longer than the reader takes whole", #[huge], 1, "is longer than")]
  for (what, lines, n, reason) in cases do
    let args := ({ importArts := n } : Worker.Args).toList
    let ((eng, st), took) ← timeOf do
      let eng ← Supervised.create exe args 5000 (helloMs? := some 400) (preamble := lines)
        (gate := LeanTests.Support.permit .engine)
      eng.openDoc "/tmp/ideil-preamble.lean" "def one := 1\n"
      return (eng, ← statusAtEnd eng 10000)
    let err := st.lastError.getD ""
    check s!"worker preamble: {what}: the worker ends with exit code 1 and its reason, \
        and the engine states no finished check"
      ((err.splitOn "exit code 1").length > 1 && (err.splitOn reason).length > 1 &&
       !st.label.endsWith Supervised.noAnswerTag && st.finished.isNone)
      s!"{st.label}; {(err.take 300).toString}"
    loadBoundTime check s!"worker preamble: {what}: the worker ends at once" took
      (Span.ofMs 10000) (strict := true)
    eng.shutdown
  let eng ← Supervised.create exe (({ importArts := 1 } : Worker.Args).toList) 5000
    (preamble := #[goodLine]) (gate := LeanTests.Support.permit .engine)
  eng.openDoc "/tmp/ideil-preamble.lean" "def one := 1\n"
  discard <| eng.waitIdle 60000
  let st ← eng.status
  check "worker preamble: one good line, announced as one: the worker checks the document"
    (st.lastError.isNone && st.finished.isSome) s!"{st.label} {st.lastError}"
  eng.shutdown

end LeanTests.WorkerPreamble
