/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# What a project on a different toolchain gets, and how IDEiL tells this

A project on a toolchain other than the own toolchain of IDEiL (Lean 4.36.0) runs on the external
engine. This is the own language server of Lean of the toolchain of the project, in one of two
routes:

* the *Beam route*: with the plugin of lean-beam, on a different toolchain of 4.36 or newer that
  carries it (its release candidates, later releases);
* the *plain route*: plain `lean --server`, on older toolchains.

It answers what that server answers. Each message about what such a project gets is written here, so
that all of them tell the same facts in the same words. They tell which toolchain the project uses
and what works. They also tell what is available only with a project on Lean 4.36.0 (the own engine
of IDEiL). They tell what is available only with lean-beam (a different Lean of 4.36 or newer).

* A request that the server of the project does not answer switches its feature off for that server
  (`serverLacks`). This occurs with an older server ("method not found"). A request that crashes the
  worker of the server for the file two times is switched off for that file (`crashedOn`). It stays
  off until the file is edited or the engine restarts. IDEiL tells one time about a worker that
  stopped. The worker is alive with imports that do not build (`workerCrashed`), or crashes each
  time that it starts (`workerCrashLoop`).
* Some features are available only in the own engine of IDEiL, because it elaborates in the own
  process of IDEiL. These are the re-check, the declaration status, the Comparator audit, hovers in
  the goals, and spans of the printed goals. See `ownEngineOnly` and `needsOwnEngine`. The features
  that use the requests of lean-beam: `needsBeam`.
* The tag of the engine item in the status bar (`routeTag`), and the check item (`checkLabel`). Also
  the message on the first open of such a project (`banner`). Also the toolchain problems of a
  project without a `lean-toolchain` file (`noToolchain`, `elanNotInstalled`). Also the warning when
  the toolchain of the project cannot be used and the file is checked outside the project
  (`notInstalled`, `outsideProject`).

A request to a feature that is off throws `unavailable` with its message. The bridge of the editor
finds it (`unavailableText?`), and shows the message instead of an error. The UI core cannot import
this module (it belongs to the engine layer). Thus, the bridge gives it the refusals that it uses
(`ownEngineRefusals`).

This module imports only the prelude of Lean, so the messages of the project layer also use it.
-/

namespace Ideil.Engine.External.Limits

/-- The start of the error text of a request the engine cannot answer (`unavailable`). -/
def unavailablePrefix : String := "unavailable: "

/-- The error that a request to a feature that is off throws. `msg` is what the message line shows.
-/
def unavailable (msg : String) : IO.Error :=
  .userError (unavailablePrefix ++ msg)

/-- The message of an `unavailable` error. The result is `none` for all other errors. -/
def unavailableText? (e : IO.Error) : Option String :=
  let s := toString e
  if s.startsWith unavailablePrefix then some (s.drop unavailablePrefix.length).toString else none

/-- IDEiL's own Lean version (`4.36.0`), the one its own engines run. -/
def ownVersion : String := Lean.versionString

/-- The first Lean version lean-beam's plugin exists for. -/
def beamVersion : String := "4.36"

/-- How the messages name a toolchain: `Lean v4.8.0` for the status bar's tag `v4.8.0`. -/
def leanOf (toolchain : String) : String := s!"Lean {toolchain}"

/-- How the messages name the server of a project: `Lean v4.8.0's server`. For the own toolchain of
IDEiL (`toolchain` empty), it is the label of the engine (`lean --server`). -/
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

/-- The one-time message when a request for `feature` crashed the worker of the server for the file
two times. The feature is off for this file until it is edited or the engine restarts. -/
def crashedOn (feature toolchain label : String) : String :=
  s!"{feature} is off for this file until it is edited or the engine restarts: it crashed \
    {workerName toolchain label}"

/-- The note when the worker of the server for the file stopped and is alive. (This is a
`fatalError` progress whose worker still answers, because the imports of the file did not
build.) The server continues to run, and the first error of the file tells why. A build (which
restarts the engine when the imports of the file failed) or Restart Engine starts the worker again.
-/
def workerCrashed (toolchain label : String) : String :=
  s!"{(workerName toolchain label).capitalize} stopped with a fatal error (see the file's first \
    error); a build or Restart Engine starts it again"

/-- The note when the worker of the server for the file crashed again directly after IDEiL started
it again for the same text. (It crashes each time, for example because of a stack overflow or a
fault in the worker.) An edit or Restart Engine starts it again. -/
def workerCrashLoop (toolchain label : String) : String :=
  s!"{(workerName toolchain label).capitalize} crashed again after it was started again (likely \
    a stack overflow or a fault in the worker); an edit or Restart Engine starts it again"

/-- The features that only the own engine of IDEiL has. Each one uses the environments or info trees
of the elaborator in the own process of IDEiL. The language server of Lean does not give these out.
-/
def ownEngineOnly : Array String :=
  #["Verify", "Declaration status", "Comparator: Audit",
    "Hover in the goals", "Goal spans"]

/-- The message for a feature that only the own engine of IDEiL has, for a project on `toolchain`.
An empty `toolchain` means a file on the external engine with the own toolchain of IDEiL. An example
is a file that is too long for the other engines. -/
def needsOwnEngine (feature : String) (toolchain : String := "") : String :=
  if toolchain.isEmpty then
    s!"{feature} needs IDEiL's own engine (supervised or embedded); this file uses the external \
      engine"
  else
    s!"{feature} needs a project on Lean {ownVersion}, where IDEiL's own engine runs; this \
      project uses {leanOf toolchain}"

/-- The message for a feature that uses the requests of lean-beam or the own engine of IDEiL, for a
project on `toolchain`. (lean-beam is available for a project on Lean 4.36 or newer.) An empty
`toolchain` means the plain server of the own toolchain of IDEiL. -/
def needsBeam (feature : String) (toolchain : String := "") : String :=
  let uses := if toolchain.isEmpty then "this file uses plain lean --server"
    else s!"this project uses {leanOf toolchain}"
  s!"{feature} needs lean-beam (a project on Lean {beamVersion} or newer) or a project on Lean \
    {ownVersion}; {uses}"

/-- Each of `ownEngineOnly` with its `needsOwnEngine` message for `toolchain`. The bridge gives this
to the UI core for a file on the external engine. These are its own refusals, for example the audit
and the hover in the goals. -/
def ownEngineRefusals (toolchain : String) : Array (String × String) :=
  ownEngineOnly.map fun f => (f, needsOwnEngine f toolchain)

/-- The item of the status bar for the on-save verified re-check on the external engine (it needs
the own engine of IDEiL). -/
def checkLabel (toolchain : String) : String :=
  if toolchain.isEmpty then "check: n/a (external)" else s!"check: n/a ({leanOf toolchain})"

/-- The tag of the status bar after the engine item, for a project on `toolchain` reached by route
`route`. The route is `Ideil.Project.Route.name`: `beam`, `plain`, `missing`, or a different value.
Examples are ` [v4.34.1 · Lean server]`, ` [v4.36.0 · lean-beam]` and ` [v4.30.0 not installed]`.
The tag is empty for the own toolchain of IDEiL. -/
def routeTag (route toolchain : String) : String :=
  if toolchain.isEmpty then "" else
  match route with
  | "beam" => s!" [{toolchain} · lean-beam]"
  | "plain" => s!" [{toolchain} · Lean server]"
  | "missing" => s!" [{toolchain} not installed]"
  | _ => s!" [{toolchain}]"

/-- How a project without a `lean-toolchain` file got its toolchain, for the banner:
`` (no lean-toolchain: elan's default)``. The text is empty when `elanReason` is empty (the file
names the toolchain). -/
def originNote (elanReason : String) : String :=
  if elanReason.isEmpty then "" else s!" (no lean-toolchain: {elanReason})"

/-- The message on the first open of a project on a different toolchain (one time for each project
and run). It tells which toolchain, which server, and what is available only with a project on Lean
4.36.0 or with lean-beam. `route` is as in `routeTag`, and `elanReason` is as in `originNote`. The
message is empty for the own toolchain of IDEiL and for a toolchain that is not installed (the
warning of the project tells that). -/
def banner (route toolchain : String) (elanReason : String := "") : Option String :=
  let what := s!"{leanOf toolchain} project{originNote elanReason}"
  match route with
  | "beam" => some s!"{what}, on its own Lean server with lean-beam. Kernel check, Verify, \
      declaration marks and the audit need Lean {ownVersion}."
  | "plain" => some s!"{what}, on its own Lean server. Kernel check, Verify, declaration marks \
      and the audit need Lean {ownVersion}; the scratchpad needs lean-beam ({beamVersion}+)."
  | _ => none

/-- The warning for a project whose toolchain cannot be used (`why`). The external engine checks the
file with the own Lean of IDEiL outside the project, where Lake does not run. Thus, imports from the
project are not found, and nothing of the project is built. -/
def outsideProject (why : String) : String :=
  s!"{why}: IDEiL checks this file with its own Lean {ownVersion} outside the project, so imports \
    from the project are not found and nothing of the project is built"

/-- The warning for a project whose `lean-toolchain` names `toolchain`, which is not installed
(`outsideProject`). It tells how to install it, and that IDEiL does not install it. -/
def notInstalled (toolchain : String) : String :=
  outsideProject s!"toolchain {toolchain} is not installed (install it with \
    `elan toolchain install {toolchain}`; IDEiL does not install toolchains)"

/-- The message for a Lake project with no `lean-toolchain` file, for which elan names no toolchain.
`why` tells the cause: elan is not installed, has no default, …. IDEiL starts no engine and no build
there, because `lake build` in a terminal does not run either. -/
def noToolchain (why : String) : String :=
  s!"No lean-toolchain file, and {why}: no engine or build for this project (add a \
    lean-toolchain file, or set elan's default toolchain)"

/-- The message for a Lake project with no `lean-toolchain` file, whose toolchain from elan is
`toolchain`, which is not installed. `reason` tells how elan named it (`elan's default`, …). There
is no engine or build there. -/
def elanNotInstalled (toolchain reason : String) : String :=
  s!"No lean-toolchain file; {reason} is {toolchain}, which is not installed: no engine or \
    build for this project (elan toolchain install {toolchain})"

end Ideil.Engine.External.Limits
