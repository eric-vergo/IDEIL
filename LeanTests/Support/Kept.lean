/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge

/-!
# An engine of a test's own in the bridge's pool

`keptEngine` puts an engine a test made into the engine bridge's document pool the way the bridge
keeps its own: wrapped with its record (`EngineBridge.Guard.wrap`), so what is handed to it and its
shutdown go through the record as for every engine of the product.
-/

namespace LeanTests.Support

open Ideil.UI

/-- Engine `e` in the pool of `br` under `key`, with the member state `mk` makes for its record.
`holding`: the document `e` has open already (as an open leaves an engine), whose project's
settings it counts as created for. -/
def keptEngine (br : EngineBridge.Bridge) (key : String) (e : Ideil.Engine.Engine)
    (holding : Option System.FilePath) (mk : IO.Ref EngineBridge.Guard → EngineBridge.DocMember) :
    IO Unit := do
  let token ← match holding with
    | some p => EngineBridge.settingsToken p
    | none => pure 0
  -- (the kind decides whether the engine holds one document at a time)
  let probe ← IO.mkRef 0
  let (_, g0) ← EngineBridge.Guard.wrap true probe 0 e
  let single := EngineBridge.poolSharing (mk g0).kind != some Ideil.Engine.Sharing.perProject
  let (eng, guard) ← EngineBridge.Guard.wrap single br.sh.rev token e holding
  br.sh.pool.modify fun p => (p.insert { key, engine := eng, state := mk guard }).1
  br.sh.rev.modify (· + 1)

end LeanTests.Support
