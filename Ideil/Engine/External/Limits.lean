/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# What a project on another toolchain gets, and how IDEiL says so

A project on a toolchain other than IDEiL's own (Lean 4.35.0) runs on the external engine: Lean's
own language server of the project's toolchain, with lean-beam's plugin on 4.36 and newer
(the *Beam route*) or plain `lean --server` on older toolchains (the *plain route*). It answers what
that server answers. Every message about what such a project gets is worded here, so that they all
say the same things the same way: which toolchain the project uses, what works, and what needs a
project on Lean 4.35.0 (IDEiL's own engine) or lean-beam (Lean 4.36 and newer).

* A request the project's server does not answer (an older server: "method not found") switches
  its feature off for that server (`serverLacks`); one that crashes the server's worker for the file
  twice is switched off for that file until it is edited or the engine restarts (`crashedOn`). A
  worker that stopped is said once: alive with imports that do not build (`workerCrashed`), or
  crashing every time it starts (`workerCrashLoop`).
* The features only IDEiL's own engine has (it elaborates in IDEiL's own process: kernel replay,
  verification, declaration status, the Comparator audit, hovers inside the goals, spans of the
  printed goals): `ownEngineOnly`, `needsOwnEngine`; the ones that need lean-beam's requests:
  `needsBeam`.
* The status bar's tag of the engine item (`routeTag`), the kernel and check items (`kernelLabel`,
  `checkLabel`), the message on the first open of such a project (`banner`), the toolchain
  problems of a project without a `lean-toolchain` file (`noToolchain`, `elanNotInstalled`), and
  the warning when the project's toolchain cannot be used and the file is checked outside the
  project (`notInstalled`, `outsideProject`).

A request to a feature that is off throws `unavailable` with its message; the editor's bridge
recognises it (`unavailableText?`) and shows the message instead of an error. The UI core cannot
import this module (it is the engine layer's); the bridge hands it the refusals it needs
(`ownEngineRefusals`).

This module imports nothing beyond Lean's prelude, so the project layer's messages use it too.
-/

namespace Ideil.Engine.External.Limits

/-- The start of the error text of a request the engine cannot answer (`unavailable`). -/
def unavailablePrefix : String := "unavailable: "

/-- The error a request to a feature that is off throws; `msg` is what the message line shows. -/
def unavailable (msg : String) : IO.Error :=
  .userError (unavailablePrefix ++ msg)

/-- The message of an `unavailable` error; `none` for any other error. -/
def unavailableText? (e : IO.Error) : Option String :=
  let s := toString e
  if s.startsWith unavailablePrefix then some (s.drop unavailablePrefix.length).toString else none

/-- IDEiL's own Lean version (`4.35.0`), the one its own engines run. -/
def ownVersion : String := Lean.versionString

/-- The first Lean version lean-beam's plugin exists for. -/
def beamVersion : String := "4.36"

/-- How the messages name a toolchain: `Lean v4.8.0` for the status bar's tag `v4.8.0`. -/
def leanOf (toolchain : String) : String := s!"Lean {toolchain}"

/-- How the messages name a project's server: `Lean v4.8.0's server`, or the engine's label when
the toolchain is IDEiL's own (`toolchain` empty: `lean --server`). -/
def serverName (toolchain label : String) : String :=
  if toolchain.isEmpty then label else s!"{leanOf toolchain}'s server"

/-- How the messages name the server's worker for the open file: `the Lean v4.8.0 worker for this
file`, or `the worker of lean --server` for IDEiL's own toolchain (`toolchain` empty). -/
def workerName (toolchain label : String) : String :=
  if toolchain.isEmpty then s!"the worker of {label} for this file"
  else s!"the {leanOf toolchain} worker for this file"

/-- The one-time message when the server answers `method` with "method not found": `feature` is
switched off for this server. `toolchain` is the project's (empty: IDEiL's own, then the server is
named by `label`). -/
def serverLacks (feature toolchain label method : String) : String :=
  if toolchain.isEmpty then s!"{feature} is not available: {label} does not answer {method}"
  else s!"{feature} is not available on {leanOf toolchain}: its server does not answer {method}"

/-- The one-time message when a request for `feature` crashed the server's worker for the file
twice: the feature is off for this file until it is edited or the engine restarts. -/
def crashedOn (feature toolchain label : String) : String :=
  s!"{feature} is off for this file until it is edited or the engine restarts: it crashed \
    {workerName toolchain label}"

/-- The note when the server's worker for the file stopped and is alive (a `fatalError` progress
whose worker still answers: the file's imports could not be built): the server runs on, the
file's first error says why, and a build (which restarts the engine when the file's imports
failed) or Restart Engine starts the worker again. -/
def workerCrashed (toolchain label : String) : String :=
  s!"{(workerName toolchain label).capitalize} stopped with a fatal error (see the file's first \
    error); a build or Restart Engine starts it again"

/-- The note when the server's worker for the file crashed again right after IDEiL started it
again for the same text (a crash every time: a stack overflow or a fault in the worker): an edit or
Restart Engine starts it again. -/
def workerCrashLoop (toolchain label : String) : String :=
  s!"{(workerName toolchain label).capitalize} crashed again after it was started again (likely \
    a stack overflow or a fault in the worker); an edit or Restart Engine starts it again"

/-- The features only IDEiL's own engine has: each needs the elaborator's environments or info trees
in IDEiL's own process, which Lean's language server keeps to itself. -/
def ownEngineOnly : Array String :=
  #["Kernel replay (lean4lean)", "Verify", "Declaration status", "Comparator: Audit",
    "Hover in the goals", "Goal spans"]

/-- The message for a feature only IDEiL's own engine has, for a project on `toolchain` (empty: a
file on the external engine with IDEiL's own toolchain, e.g. a file too long for the others). -/
def needsOwnEngine (feature : String) (toolchain : String := "") : String :=
  if toolchain.isEmpty then
    s!"{feature} needs IDEiL's own engine (supervised or embedded); this file uses the external \
      engine"
  else
    s!"{feature} needs a project on Lean {ownVersion}, where IDEiL's own engine runs; this \
      project uses {leanOf toolchain}"

/-- The message for a feature that needs lean-beam's requests (a project on Lean 4.36 or newer) or
IDEiL's own engine, for a project on `toolchain` (empty: IDEiL's own toolchain's plain server). -/
def needsBeam (feature : String) (toolchain : String := "") : String :=
  let uses := if toolchain.isEmpty then "this file uses plain lean --server"
    else s!"this project uses {leanOf toolchain}"
  s!"{feature} needs lean-beam (a project on Lean {beamVersion} or newer) or a project on Lean \
    {ownVersion}; {uses}"

/-- Each of `ownEngineOnly` with its `needsOwnEngine` message for `toolchain`: what the bridge hands
the UI core for a file on the external engine (its own refusals: the audit, the hover in the
goals). -/
def ownEngineRefusals (toolchain : String) : Array (String × String) :=
  ownEngineOnly.map fun f => (f, needsOwnEngine f toolchain)

/-- The status bar's kernel item on the external engine: the project's Lean checks the
declarations itself (`cpp`), IDEiL does not replay them. -/
def kernelLabel (toolchain : String) : String :=
  if toolchain.isEmpty then "kernel: cpp (external)" else s!"kernel: cpp ({leanOf toolchain})"

/-- The status bar's item for the on-save verified re-check on the external engine (it needs IDEiL's
own engine). -/
def checkLabel (toolchain : String) : String :=
  if toolchain.isEmpty then "check: n/a (external)" else s!"check: n/a ({leanOf toolchain})"

/-- The status bar's tag after the engine item for a project on `toolchain` reached by route
`route` (`Ideil.Project.Route.name`: `beam`, `plain`, `missing`, anything else): ` [v4.34.1 · Lean
server]`, ` [v4.36.0 · lean-beam]`, ` [v4.30.0 not installed]`; nothing for IDEiL's own. -/
def routeTag (route toolchain : String) : String :=
  if toolchain.isEmpty then "" else
  match route with
  | "beam" => s!" [{toolchain} · lean-beam]"
  | "plain" => s!" [{toolchain} · Lean server]"
  | "missing" => s!" [{toolchain} not installed]"
  | _ => s!" [{toolchain}]"

/-- How a project without a `lean-toolchain` file came to its toolchain, for the banner: `` (no
lean-toolchain: elan's default)``; nothing when `elanReason` is empty (the file names it). -/
def originNote (elanReason : String) : String :=
  if elanReason.isEmpty then "" else s!" (no lean-toolchain: {elanReason})"

/-- The message on the first open of a project on another toolchain (once per project and run):
which toolchain, which server, and what needs a project on Lean 4.35.0 or lean-beam. `route` as in
`routeTag`; `elanReason` as in `originNote`. Nothing for IDEiL's own toolchain and for a toolchain
that is not installed (the project's warning says that). -/
def banner (route toolchain : String) (elanReason : String := "") : Option String :=
  let what := s!"{leanOf toolchain} project{originNote elanReason}"
  match route with
  | "beam" => some s!"{what}, on its own Lean server with lean-beam. Kernel check, Verify, \
      declaration marks and the audit need Lean {ownVersion}."
  | "plain" => some s!"{what}, on its own Lean server. Kernel check, Verify, declaration marks \
      and the audit need Lean {ownVersion}; the scratchpad needs lean-beam ({beamVersion}+)."
  | _ => none

/-- The warning for a project whose toolchain cannot be used (`why`): the external engine checks
the file with IDEiL's own Lean outside the project, where Lake does not run, so imports from the
project are not found and nothing of the project is built. -/
def outsideProject (why : String) : String :=
  s!"{why}: IDEiL checks this file with its own Lean {ownVersion} outside the project, so imports \
    from the project are not found and nothing of the project is built"

/-- The warning for a project whose `lean-toolchain` names `toolchain`, which is not installed
(`outsideProject`): how to install it, and that IDEiL does not. -/
def notInstalled (toolchain : String) : String :=
  outsideProject s!"toolchain {toolchain} is not installed (install it with \
    `elan toolchain install {toolchain}`; IDEiL does not install toolchains)"

/-- The message for a Lake project with no `lean-toolchain` file for which elan names no
toolchain (`why`: elan is not installed, has no default, …): IDEiL starts no engine and no build
there, as `lake build` in a terminal would not run either. -/
def noToolchain (why : String) : String :=
  s!"No lean-toolchain file, and {why}: no engine or build for this project (add a \
    lean-toolchain file, or set elan's default toolchain)"

/-- The message for a Lake project with no `lean-toolchain` file whose toolchain from elan
(`reason`: `elan's default`, …) is `toolchain`, not installed: no engine or build there. -/
def elanNotInstalled (toolchain reason : String) : String :=
  s!"No lean-toolchain file; {reason} is {toolchain}, which is not installed: no engine or \
    build for this project (elan toolchain install {toolchain})"

end Ideil.Engine.External.Limits
