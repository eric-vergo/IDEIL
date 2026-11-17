/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.LoadDynlib
import Ideil.Rt.IO

/-!
# Permits: the proof that workspace trust allowed a start

IDEiL runs a folder's code without a sandbox, so a folder the user did not write is treated as
hostile code: in restricted mode
IDEiL starts nothing the folder chooses and loads none of its code. That rule is held by a type.
A process that runs a folder's code (the engine's worker, `lean --server`, Lake, git with the
folder's configuration, the site generator, the extraction worker) and code loaded into a process
of IDEiL (a project's precompiled library, its plugins) start only through the functions of this
module (`Permit.spawn`, `Permit.run`, `Permit.loadDynlib`, `Permit.loadPlugin`),
and each takes a `Permit`: a value whose constructor is private to this module and that safe
Lean code obtains only from `Permit.ask`, which asks the one trust decision of the process
(`Permit.installTrustDecision`, called once by `Ideil.Project.Trust`), or from
`Permit.ofInvocation` (the engine program's own invocation). A start site that calls one of
these functions and whose trust check was removed has no `Permit` to pass and does not compile.
Unsafe code could make a permit out of nothing; the reach gate lists every such route it knows
(below).

## Main definitions

* `Permit.For`: what a permit is for (the effects that run a folder's code).
* `Permit e`: the proof that the trust decision allowed `e` for a subject.
* `Permit.installTrustDecision`, `Permit.ask`: the one decision, and the way to a permit.
* `Permit.ofInvocation`: the engine program's permit (a worker, the command line).
* `Permit.stillHeld`: whether the authority a permit was made by still stands, for a process
  that runs long enough for trust to be taken back meanwhile.
* `Permit.spawn`, `Permit.run`, `Permit.loadDynlib`, `Permit.loadPlugin`: the gated starts.

## Implementation notes

The ungated primitives stay for what runs none of a folder's code (IDEiL's own tools by full
path, the user's shell): `Ideil.Rt.IO.spawnUngated`, `runUngated` and `Ideil.Rt.Pty.spawnUngated`.

## What holds the rule, and what does not

The type holds this much: a call of `Permit.spawn`, `run`, `loadDynlib` or `loadPlugin` needs a
`Permit`, and one is made only by `ask` and `ofInvocation`. It does not stop a declaration from
calling the ungated primitive, Lean's own process start or `Lean.loadDynlib` instead. That
is checked on the built program, after elaboration, by the reach gate (`lake exe ideil-reach
check`, `LeanTests/Reach.lean`): every declaration of IDEiL, and of the packages linked with it,
from which a process start, a load of native code, an import of compiled modules, an elaboration
or an evaluation is reachable along the references the compiler follows must be a function that
takes a `Permit` or be named, with its reason, in `LeanTests/Reach/Allow.lean`, up to the first
function that takes a permit or is listed as safe to call from anywhere (what lies behind
those is not examined); so must every declaration that refers to `installTrustDecision`,
`ofInvocation`, the constructor, `unsafeCast`, `sorryAx` or the compiler's erased-proof
constants, and every declaration that returns a permit and is unsafe, opaque or bound to C. The
gate reads the environment, not the text, so a reference to one of the primitives it lists is
found in any spelling (an `open`, a namespace, a second binding of a C symbol); an effect
reached through a constant on none of its lists is not.

Neither the type nor the gate establishes that a function which takes a permit uses it for the
folder and the effect it was asked for: that is read in the function. The gate follows
references, so a function value handed on is checked where the primitive is mentioned, not where
the value is called; and inside the toolchain's library, where elaborators are found through
tables, the entry points of elaboration are named one by one. Its limits for the C layer are in
`LeanTests/Reach/CObjects.lean`.

A permit is not consumed and carries no time: a start site asks for a new one before every start
(`Supervised.State.gate`), so a folder whose trust was taken back gets none. A process that
outlives its start (a Lake lookup) asks `Permit.stillHeld` while it runs. That question goes to
the authority that made the permit, never to another one: a permit of the trust decision asks
the decision again about the path it was given for; a permit of the process's own invocation
stands while the process runs, because the trust store was never what allowed it (the worker's
supervisor ends the worker when trust is taken back; a command line is the user's own order).
-/

namespace Ideil.Rt

/-- What a `Permit` is for: the effects that run a folder's code. -/
inductive Permit.For where
  /-- An elaboration: Lake's lookup of the file, the worker or server that elaborates it, and
  the project's native code loaded for it. -/
  | engine
  /-- `lake build` and the other Lake commands that elaborate the folder's lakefile. -/
  | lake
  /-- `git` with the folder's own configuration. -/
  | git
  /-- The blueprint and site generators and the extraction that reads a build. -/
  | blueprint
deriving Repr, BEq, DecidableEq, Inhabited

/-- The proof that the process's trust decision allowed `e` for `subject`. Only `Permit.ask`
makes one: the constructor is private to this module. -/
structure Permit (e : Permit.For) where
  private mk ::
  /-- The folder or file the decision was about, as the decision names it. -/
  subject : String
  /-- The path the trust decision was asked about (`Permit.ask`); `none` for a permit of the
  process's own invocation (`Permit.ofInvocation`), which no trust decision made. -/
  private asked? : Option System.FilePath

namespace Permit

/-- A trust decision: for an effect and the path it would run for, the subject it allows, or the
refusal to show. -/
abbrev Decider := Permit.For → System.FilePath → IO (Except String String)

/-- The process's trust decision (`none` until `installTrustDecision`). -/
private initialize decider : IO.Ref (Option Decider) ← IO.mkRef none

/-- The refusal when no trust decision is installed: nothing of any folder runs. -/
def notInstalled : String :=
  "no workspace-trust decision is installed in this process: nothing of a folder runs"

/-- Installs the process's trust decision. Called once, by `Ideil.Project.Trust` as the program
starts; a second call throws and changes nothing, so no later code can replace the decision. -/
def installTrustDecision (d : Decider) : IO Unit := do
  let had ← decider.modifyGet fun old => (old.isSome, old.orElse fun _ => some d)
  if had then throw (IO.userError "a workspace-trust decision is already installed")

/-- The permit for `e` at `path`: asks the installed decision; throws its refusal (or
`notInstalled`) when it does not allow it. The one way to a `Permit`. -/
def ask (e : Permit.For) (path : System.FilePath) : IO (Permit e) := do
  let some d ← decider.get | throw (IO.userError notInstalled)
  match ← d e path with
  | .ok subject => return ⟨subject, some path⟩
  | .error why => throw (IO.userError why)

/-- The permit of a process whose own start is the authority: the engine's worker, started by a
supervisor that held a permit for the folder (the worker reads no trust store of its own), and the
`ideil-engine` command line, where the user named the file or folder themselves (as running `lean`
on it would be). Not a trust decision: the reach gate (`LeanTests/Reach/Allow.lean`, class `mint`)
allows a reference to it in two declarations of the engine program and nowhere else. -/
def ofInvocation (e : Permit.For) (subject : String := "this process's own invocation") :
    IO (Permit e) :=
  return ⟨subject, none⟩

/-- Whether the authority that made `p` still stands: `none` when it does, else the refusal to
show. A permit of the trust decision (`Permit.ask`) asks the decision again about the same path
and effect, so it ends when trust is taken back; a permit of the process's own invocation
(`Permit.ofInvocation`) stands while the process runs. A decision that throws counts as a
refusal with the error's text. -/
def stillHeld {e : Permit.For} (p : Permit e) : IO (Option String) := do
  let some path := p.asked? | return none
  let some d ← decider.get | return some notInstalled
  try
    match ← d e path with
    | .ok _ => return none
    | .error why => return some why
  catch err => return some (toString err)

/-- Starts a process that runs a folder's code (`Ideil.Rt.IO.spawnUngated` behind a permit). -/
def spawn {e : Permit.For} (_p : Permit e) (a : IO.SpawnArgs) : IO IO.Child :=
  IO.spawnUngated a

/-- Runs a process that runs a folder's code to its end (`Ideil.Rt.IO.runUngated` behind a
permit). -/
def run {e : Permit.For} (_p : Permit e) (a : IO.SpawnArgs) (timeoutMs? : Option Nat := none)
    (pollMs : Nat := 10) : IO (Option IO.Output) :=
  IO.runUngated a timeoutMs? pollMs

/-- Loads a project's precompiled library into this process (`Lean.loadDynlib`). -/
def loadDynlib (_p : Permit .engine) (path : System.FilePath) : IO Unit :=
  Lean.loadDynlib path

/-- Loads a project's plugin into this process (`Lean.loadPlugin`). -/
def loadPlugin (_p : Permit .engine) (path : System.FilePath) : IO Unit :=
  Lean.loadPlugin path

end Permit

end Ideil.Rt
