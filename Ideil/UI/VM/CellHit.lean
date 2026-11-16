/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.CellFind
import Ideil.UI.CellHelp
import Ideil.UI.State.Layout

/-!
# The cell front end's hit map

The cell-side twin of `VM.Hit.Map` (`docs/decisions/WP6-B5-view-models.md`, "Hit testing"): the hit
rectangles of the cell painters of a frame state, topmost last, so that the reducer's mouse rules
ask what a cell *is* (a find button, the key reference's `[×]`) instead of re-deriving the painters'
geometry. Only the surfaces on their view models are in it; the others keep their cell rules
(`Layout.hit`, the per-surface `buttonAt`s).

`CellMap.of s` builds the map from the frame's layout; `targetAt? col row` is the topmost target at
a cell.
-/

namespace Ideil.UI.VM.CellHit

open Ideil.Term

/-- A target of the cell map: a surface's own target. -/
inductive Target
  /-- A target of the find bar. -/
  | find (t : VM.Find.Target)
  /-- A target of the key reference. -/
  | help (t : VM.Help.Target)
deriving Repr, BEq, Inhabited

/-- The cell hit rectangles of one frame state, bottom first. -/
structure CellMap where
  /-- The targets' cells, bottom first. -/
  hits : CellHits Target

/-- The cell map of state `s` (layout `l`): the find bar under the key reference. -/
def CellMap.of (s : State) (l : Layout := layout s) : CellMap := Id.run do
  let mut hits : CellHits Target := #[]
  if let some vm := VM.Find.compute s then
    hits := hits ++ (CellFind.cellHits vm l.find).lift .find
  if let some vm := VM.Help.compute s then
    hits := hits ++ (CellHelp.cellHits (CellHelp.rect vm s.cols s.rows)).lift .help
  return { hits }

/-- The topmost target at cell (`col`, `row`). -/
def CellMap.targetAt? (m : CellMap) (col row : Nat) : Option Target := m.hits.at? col row

end Ideil.UI.VM.CellHit
