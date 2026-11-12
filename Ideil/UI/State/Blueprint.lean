/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.BlueprintFresh

/-!
# Blueprint mirror

What the UI knows about the workspace's Verso blueprint: `BlueprintUpdate` (the engine bridge's
partial update, carried in `EngineUpdate.blueprint`), `BlueprintPending` (what an open command
waits for) and `BlueprintState` with `apply` and `port?`. The bridge builds, serves and polls; the
reducer only reads and updates this mirror.
-/

namespace Ideil.UI

/-- What the engine bridge mirrors about the blueprint (`EngineUpdate.blueprint`);
`none` fields are left unchanged. `url?` / `exit?` are `some none` to clear. -/
structure BlueprintUpdate where
  /-- The workspace has a Verso blueprint (`Workspace.blueprint?`). -/
  detected? : Option Bool := none
  /-- Its `_out/site/html-multi` directory (empty when none). -/
  outDir? : Option String := none
  /-- The preview server's URL while it runs. -/
  url? : Option (Option String) := none
  /-- `vbp build --serve` runs (building or serving). -/
  serving? : Option Bool := none
  /-- A `vbp build` runs (also the serve run's build phase, until its URL is printed). -/
  building? : Option Bool := none
  /-- Exit code of the last finished blueprint build. -/
  exit? : Option (Option UInt32) := none
  /-- `<outDir>/index.html` exists. -/
  outExists? : Option Bool := none
  /-- A blueprint build finished (once per run: its `seq`). -/
  finished? : Option BlueprintFinished := none
deriving Repr, BEq, Inhabited

/-- What `Blueprint: Open…` waits for once its build / serve lands
(`RunBlueprint.firePending`, on a tick once the server's URL is known). -/
structure BlueprintPending where
  /-- Open the site in a web tab. -/
  web : Bool := false
  /-- Open the site in the system's browser. -/
  browser : Bool := false
deriving Repr, BEq, Inhabited

/-- The blueprint as the reducer sees it (`State.blueprint`, mirrored by
`BlueprintUpdate`). -/
structure BlueprintState where
  /-- The workspace has a Verso blueprint. -/
  detected : Bool := false
  /-- Its `_out/site/html-multi` directory (empty when none). -/
  outDir : String := ""
  /-- The preview server's URL while it runs. -/
  url? : Option String := none
  /-- `vbp build --serve` runs (building or serving). -/
  serving : Bool := false
  /-- A `vbp build` runs (also the serve run's build phase, until its URL is printed). -/
  building : Bool := false
  /-- Exit code of the last finished blueprint build. -/
  lastExit? : Option UInt32 := none
  /-- `<outDir>/index.html` exists. -/
  outExists : Bool := false
  /-- What `Blueprint: Open…` opens once the build or server lands (`none`: nothing waits). -/
  pendingOpen : Option BlueprintPending := none
  /-- Whether the site is up to date with its sources (`RunBlueprintFresh`). -/
  freshness : Freshness := .unknown
  /-- The last finished build the bridge reported (the reducer acts on a new `seq`). -/
  finished? : Option BlueprintFinished := none
  /-- The status item's freshness suffix (`stale: Cayley, Main`, `rebuilding`, …). -/
  freshLabel : String := ""
deriving Repr, BEq, Inhabited

namespace BlueprintState

/-- Apply a mirror update. -/
def apply (b : BlueprintState) (u : BlueprintUpdate) : BlueprintState :=
  { b with detected := u.detected?.getD b.detected, outDir := u.outDir?.getD b.outDir,
           url? := u.url?.getD b.url?, serving := u.serving?.getD b.serving,
           building := u.building?.getD b.building, lastExit? := u.exit?.getD b.lastExit?,
           outExists := u.outExists?.getD b.outExists,
           finished? := u.finished?.orElse fun _ => b.finished? }

/-- The server's port (`8123` for `http://localhost:8123/`), read from its URL. -/
def port? (b : BlueprintState) : Option Nat := b.url?.bind fun u =>
  match u.splitOn "://" with
  | [_, rest] => match ((rest.splitOn "/").headD "").splitOn ":" with
    | [_, p] => p.toNat?
    | _ => none
  | _ => none

end BlueprintState

end Ideil.UI
