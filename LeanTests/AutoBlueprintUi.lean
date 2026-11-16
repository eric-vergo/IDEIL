/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.TrustPrompt
import Ideil.UI.Panel

/-!
# Blueprint: Extract from Code, in the reducer and the shell

Run from `LeanTests/Gui.lean`'s `main` (`ideil-gui-test`):

1. **The model**: the job's effect is a blueprint run, refused in restricted mode with the
   refusal as its answer.
2. **The command**: with no folder it says so; in a trusted folder it asks the shell for the
   extraction; in a folder known to be restricted it sends nothing and opens the trust prompt,
   and **Trust** runs it; the answer goes to the message line.
3. **The shell** (`runJob`, the real trust store): a restricted folder's extraction starts nothing
   and answers with the refusal; a trusted folder that is not a Lake project answers that there
   is no built module.

The extraction itself (the worker, the cache, the data) is tested by `LeanTests.AutoBlueprint`
(`ideil-engine-test --auto-blueprint`).
-/

namespace LeanTests.AutoBlueprintUi

open LeanTests.Support (Check withTempDir evs cmd hasJob keys)
open LeanTests.TrustPrompt (base answered pressButton runJobs)
open Ideil.UI

/-- Every check of the module. -/
def run (check : Check) : IO Unit := do
  -- 1. the model
  let job : AppJob := .autoBlueprint "/w/proj"
  check "autobp job: a blueprint run, refused in restricted mode with the refusal"
    (job.effect == .blueprint && !allowed .restricted (.io job) && allowed .trusted (.io job) &&
      job.refusedAnswer == some (.autoBlueprintDone "/w/proj" false (Trust.refusal .blueprint)))
    s!"{repr job.effect}"
  -- 2. the command
  let none' : State := { docs := #[{}], cols := 120, rows := 30 }
  let (n, cs) := cmd none' .blueprintExtract
  check "autobp command, no folder: says so, sends nothing"
    (cs.isEmpty && (n.message.splitOn "needs an open folder").length == 2) n.message
  let (t, cs) := cmd (base false) .blueprintExtract
  check "autobp command, trusted: the shell is asked for the project's declarations"
    (hasJob cs (· == .autoBlueprint "/w/proj") &&
      (t.message.splitOn "reading the project's declarations").length == 2) s!"{repr cs}"
  let (r, _) := answered (evs (base) [.focus false]).1
  let (r, _) := keys r [.esc]  -- the first prompt answered: Stay restricted
  let (r, cs) := cmd r .blueprintExtract
  check "autobp command, restricted: nothing sent, the prompt opens and the request waits"
    (!hasJob cs (· matches .autoBlueprint ..) && r.site.extractAfterTrust &&
      r.dialog?.any (·.body.extract 0 2 == State.extractWhy)) s!"{repr cs} {repr r.dialog?}"
  let (r2, cs) := pressButton r "Trust"
  let (r3, cs2) := evs r2 [.app (.trustGranted #["/w/proj"] true)]
  check "autobp command, Trust: the waiting extraction runs"
    (hasJob cs (· matches .grantTrust ..) && hasJob cs2 (· == .autoBlueprint "/w/proj") &&
      !r3.site.extractAfterTrust) s!"{repr cs2}"
  let (d, _) := evs t [.app (.autoBlueprintDone "/w/proj" true "Auto-blueprint: 3 declarations")]
  check "autobp answer: on the message line"
    (d.message == "Auto-blueprint: 3 declarations") d.message
  -- 3. the shell, with the real store
  withTempDir fun tmp => do
    let tmp ← IO.FS.realPath tmp
    let proj := tmp / "proj"
    IO.FS.createDirAll proj
    let empty := tmp / "trust-empty"
    IO.FS.writeFile empty ""
    let refused ← runJobs empty #[.io (.autoBlueprint proj)]
    check "autobp runJob, restricted: nothing starts; the refusal is the answer"
      (refused == #[.app (.autoBlueprintDone proj false (Trust.refusal .blueprint))])
      s!"{repr refused}"
    let f := tmp / "trust"
    IO.FS.writeFile f s!"{proj}\n"
    let ok ← runJobs f #[.io (.autoBlueprint proj)]
    check "autobp runJob, trusted folder without a build: says there is nothing to read"
      (match ok with
       | #[.app (.autoBlueprintDone p false m)] => p == proj && (m.splitOn "build it").length == 2
       | _ => false) s!"{repr ok}"

end LeanTests.AutoBlueprintUi
