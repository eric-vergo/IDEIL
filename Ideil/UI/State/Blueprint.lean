/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.BlueprintFresh

/-!
# Blueprint mirror

What the UI knows about the Verso blueprint of the workspace. This is `BlueprintUpdate`, the partial
update of the engine bridge in `EngineUpdate.blueprint`, and `BlueprintState` with `apply` and
`port?`. The bridge builds, serves and polls. The reducer only reads and updates this mirror.
-/

namespace Ideil.UI

/-- What the engine bridge mirrors about the blueprint (`EngineUpdate.blueprint`). Fields that are
`none` are left unchanged. `url?` / `exit?` are `some none` to clear them. -/
structure BlueprintUpdate where
  /-- The workspace has a Verso blueprint (`Workspace.blueprint?`). -/
  detected? : Option Bool := none
  /-- Its `_out/site/html-multi` directory (empty when none). -/
  outDir? : Option String := none
  /-- The URL of the preview server when it runs. -/
  url? : Option (Option String) := none
  /-- `vbp build --serve` runs (it builds or serves). -/
  serving? : Option Bool := none
  /-- A `vbp build` runs (also the serve run's build phase, until its URL is printed). -/
  building? : Option Bool := none
  /-- Exit code of the last finished blueprint build. -/
  exit? : Option (Option UInt32) := none
  /-- `<outDir>/index.html` exists. -/
  outExists? : Option Bool := none
  /-- A blueprint build finished (one time for each run: its `seq`). -/
  finished? : Option BlueprintFinished := none
  /-- The workspace has a LaTeX blueprint (leanblueprint's layout,
  `Workspace.latexBlueprint?`) and no Verso one. -/
  latex? : Option Bool := none
deriving Repr, BEq, Inhabited

/-- The blueprint as the reducer sees it (`State.blueprint`, mirrored by
`BlueprintUpdate`). -/
structure BlueprintState where
  /-- True if the workspace has a Verso blueprint. -/
  detected : Bool := false
  /-- True if the workspace has a LaTeX blueprint (leanblueprint) and no Verso blueprint. IDEiL does
  not build it (`latexMsg`). Its Blueprint commands take the site generated from the compiled code.
  -/
  latex : Bool := false
  /-- Its `_out/site/html-multi` directory (empty when none). -/
  outDir : String := ""
  /-- The URL of the preview server when it runs. -/
  url? : Option String := none
  /-- True if `vbp build --serve` runs (it builds or serves). -/
  serving : Bool := false
  /-- True if a `vbp build` runs (also the serve run's build phase, until its URL is printed). -/
  building : Bool := false
  /-- Exit code of the last finished blueprint build. -/
  lastExit? : Option UInt32 := none
  /-- True if `<outDir>/index.html` exists. -/
  outExists : Bool := false
  /-- The site is up to date with its sources (`RunBlueprintFresh`). -/
  freshness : Freshness := .unknown
  /-- The last finished build the bridge reported (the reducer acts on a new `seq`). -/
  finished? : Option BlueprintFinished := none
  /-- The status item's freshness suffix (`stale: Cayley, Main`, `rebuilding`, …). -/
  freshLabel : String := ""
deriving Repr, BEq, Inhabited

namespace BlueprintState

/-- Applies a mirror update. -/
def apply (b : BlueprintState) (u : BlueprintUpdate) : BlueprintState :=
  { b with detected := u.detected?.getD b.detected, outDir := u.outDir?.getD b.outDir,
           url? := u.url?.getD b.url?, serving := u.serving?.getD b.serving,
           building := u.building?.getD b.building, lastExit? := u.exit?.getD b.lastExit?,
           outExists := u.outExists?.getD b.outExists, latex := u.latex?.getD b.latex,
           finished? := u.finished?.orElse fun _ => b.finished? }

/-- What the Blueprint commands say on a workspace with a LaTeX blueprint (`latex`). -/
def latexMsg : String :=
  "This project has a LaTeX blueprint (leanblueprint); IDEiL does not build it"

/-- `latexMsg` as the trust prompt's first lines (a dialog line holds about 55 characters). -/
def latexWhy : Array String :=
  #["This project has a LaTeX blueprint (leanblueprint);", "IDEiL does not build it."]

/-- The server's port (`8123` for `http://localhost:8123/`), read from its URL. -/
def port? (b : BlueprintState) : Option Nat := b.url?.bind fun u =>
  match u.splitOn "://" with
  | [_, rest] => match ((rest.splitOn "/").headD "").splitOn ":" with
    | [_, p] => p.toNat?
    | _ => none
  | _ => none

end BlueprintState

end Ideil.UI
