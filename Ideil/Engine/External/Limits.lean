/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# What the external engine cannot answer, and how it says so

The external engine (Lean's own language server, with lean-beam's plugin on 4.36 and newer or
plain `lean --server` on older toolchains) answers what the server answers. Two kinds of request
are left, and this module holds every message about them, so that they are worded in one place:

* a request the project's server does not answer (an older server: "method not found"), which
  switches its feature off for that server (`serverLacks`);
* a feature only IDEiL's own engine has, because it elaborates in IDEiL's own process (kernel
  replay, verification, declaration status, the Comparator audit, hovers inside the goals, spans of
  the printed goals): `ownEngineOnly`, `needsOwnEngine`; and the ones that need lean-beam's
  requests (`needsBeam`).

A request to a feature that is off throws `unavailable` with its message; the editor's bridge
recognises it (`unavailableText?`) and shows the message instead of an error.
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

/-- How the messages name a project's server: `the Lean server of v4.8.0`, or the engine's label
when the toolchain is IDEiL's own (`lean --server`). -/
def serverName (toolchain label : String) : String :=
  if toolchain.isEmpty then label else s!"the Lean server of {toolchain}"

/-- The one-time message when the server answers `method` with "method not found": `feature` is
switched off for this server. -/
def serverLacks (feature server method : String) : String :=
  s!"{feature} is not available: {server} does not answer {method}"

/-- The features only IDEiL's own engine has (it elaborates in IDEiL's own process); the decision
file `docs/decisions/WP7-EN3-navigation.md` lists why each has no LSP counterpart. -/
def ownEngineOnly : Array String :=
  #["Kernel replay (lean4lean)", "Verify", "Declaration status", "Comparator: Audit",
    "Hover in the goals", "Goal spans"]

/-- The message for a feature only IDEiL's own engine has. -/
def needsOwnEngine (feature : String) : String :=
  s!"{feature} needs a project on Lean {Lean.versionString} (IDEiL's own engine)"

/-- The message for a feature that needs lean-beam's requests (a project on Lean 4.36 or newer) or
IDEiL's own engine. -/
def needsBeam (feature : String) : String :=
  s!"{feature} needs lean-beam (a project on Lean 4.36 or newer) or a project on Lean \
    {Lean.versionString}"

end Ideil.Engine.External.Limits
