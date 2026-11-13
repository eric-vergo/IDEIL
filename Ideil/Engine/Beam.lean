/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.External

/-!
# lean-beam over the external engine

lean-beam is Lean's own language server with Beam's plugin loaded: the toolchain's `lean`, started
as `lean --server --plugin=<toolchain>/lib/lean-beam/libbeam_Beam_LSP.dylib
-Dexperimental.module=true`. IDEiL talks LSP to it through the external engine's client
(`Ideil.Engine.External`), as it talks to plain `lean --server` on older toolchains; this module
holds what is Beam's own:

* which toolchains carry it: `leanVersion?` (the version a toolchain name names), `beamFrom`
  (4.36.0, the first release with Beam), `pluginPath` (the plugin inside a toolchain directory);
* how the server starts with it: `serverArgs`;
* Beam's requests on top of Lean's: `$/lean/goalsPrev` gives the goals before the tactic at a
  position as structured hypotheses and targets (`goalsOfJson?`), which the infoview shows
  without parsing `plainGoal`'s text (`extend`). Beam's other requests (`$/lean/runAt`,
  `$/lean/todo`, …) are added the same way, as functions over `External.State`.

Beam's requests name the document's exact current version; a stale one is answered with
`contentModified`, which `External.callDoc` retries once.

## References

* `docs/decisions/WP7-EN1-lean-beam.md`: how Beam was probed, what it answers, the contract.
-/

namespace Ideil.Engine.Beam

open Lean

/-- The first Lean release whose toolchain ships Beam (4.36.0; its release candidates rc2 and
later). -/
def beamFrom : Nat × Nat × Nat := (4, 36, 0)

/-- The numeric part of a version: `4.36.0-rc2` → `(4, 36, 0)`. -/
def parseVersion? (v : String) : Option (Nat × Nat × Nat) := do
  let v := if v.startsWith "v" then (v.drop 1).toString else v
  let core := (v.splitOn "-").headD v
  match core.splitOn "." with
  | [a, b, c] => return (← a.toNat?, ← b.toNat?, ← c.toNat?)
  | _ => none

/-- The Lean version a toolchain name names (`leanprover/lean4:v4.36.0-rc2`, `v4.34.1`, `4.8.0`);
`none` for a channel or a nightly (`stable`, `nightly-2026-11-01`) or a linked name. -/
def leanVersion? (toolchain : String) : Option (Nat × Nat × Nat) :=
  parseVersion? ((toolchain.splitOn ":").getLastD toolchain)

/-- Whether version `v` is at least `w` (component by component). -/
def atLeast (v w : Nat × Nat × Nat) : Bool :=
  v.1 > w.1 || (v.1 == w.1 && (v.2.1 > w.2.1 || (v.2.1 == w.2.1 && v.2.2 ≥ w.2.2)))

/-- Where Beam's plugin lies in a toolchain directory (the parent of its `bin/`). -/
def pluginRel : System.FilePath := "lib" / "lean-beam" / "libbeam_Beam_LSP.dylib"

/-- The plugin of the toolchain whose `bin/` is `bin`, when it is there. -/
def pluginPath (bin : System.FilePath) : IO (Option System.FilePath) := do
  let some dir := bin.parent | return none
  let p := dir / pluginRel
  return if ← Ideil.Rt.IO.fileExists p then some p else none

/-- Whether a toolchain named `toolchain` whose plugin is present gets Beam: its version is
`beamFrom` or newer, or it names no version (a nightly or a linked toolchain that carries the
plugin). -/
def wants (toolchain : String) : Bool :=
  match leanVersion? toolchain with
  | some v => atLeast v beamFrom
  | none => true

/-- The server's arguments after `--server` that load the plugin; Lean loads plugins only with
`experimental.module` on. -/
def serverArgs (plugin : System.FilePath) : Array String :=
  #[s!"--plugin={plugin}", "-Dexperimental.module=true"]

/-- The label the engine shows for a server with Beam. -/
def label : String := "lean --server + beam"

/-- One hypothesis of Beam's goal answer: `{names, type, value?}`. -/
def hypOfJson? (j : Json) : Option Hyp := do
  let names ← (j.getObjValAs? (Array String) "names").toOption
  let type ← (j.getObjValAs? String "type").toOption
  return { names, type, value? := (j.getObjValAs? String "value").toOption }

/-- One goal of Beam's answer: `{goalPrefix, hyps, target, userName?}`. -/
def goalOfJson? (j : Json) : Option Goal := do
  let type ← (j.getObjValAs? String "target").toOption
  let hyps ← (j.getObjValAs? (Array Json) "hyps").toOption.getD #[] |>.mapM hypOfJson?
  return { type, hyps, goalPrefix := (j.getObjValAs? String "goalPrefix").toOption.getD "⊢ ",
           userName? := (j.getObjValAs? String "userName").toOption }

/-- The goals of a `$/lean/goalsPrev` / `$/lean/goalsAfter` answer (`{goals: [...]}`); `none` for
anything else (`null` where there is no tactic). -/
def goalsOfJson? (j : Json) : Option StructuredGoals := do
  let gs ← (j.getObjValAs? (Array Json) "goals").toOption
  return { goals := ← gs.mapM goalOfJson? }

/-- `Engine.goalsStructuredAt` over Beam: `$/lean/goalsPrev` at `pos` (the goals before the
tactic there, as the infoview shows them at a tactic's start), on the exact current version; a
timeout re-sends the document. `none` where Beam has no goals (also an empty list: the bridge then
asks `goalsAt`, which tells a finished proof from a term's expected type). -/
def goalsPrev (st : External.State) (pos : Pos) : IO (Option StructuredGoals) := do
  let r ← External.callDoc st "$/lean/goalsPrev" (External.docVersionPosParams · pos)
    st.cfg.goalTimeoutMs (recover := true)
  return (r.result?.bind goalsOfJson?).filter (!·.goals.isEmpty)

/-- `eng` (the external engine over a server with Beam's plugin) with Beam's requests. -/
def extend (st : External.State) (eng : Engine) : Engine :=
  { eng with goalsStructuredAt := fun pos _ _ => goalsPrev st pos }

end Ideil.Engine.Beam
