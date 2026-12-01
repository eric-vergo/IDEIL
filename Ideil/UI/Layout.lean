/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.Cells
import Ideil.UI.Layout.SplitView
import Ideil.UI.Layout.Points

/-!
# Layout (re-export)

The layout modules:

* `Layout/Rect.lean`: `Rect`, `PxRect`;
* `Layout/Px.lean`: `PxGeom`, `VsM`, `PxTile`, `PxLayout`;
* `Layout/Cells.lean`: the preferences, `Layout`, `Layout.compute`, the hit regions,
  `Layout.compose`;
* `Layout/SplitView.lean`: `SplitView`, the split-view layout of VS Code for a row or a column of
  panes, in any unit;
* `Layout/Points.lean`: `Layout.Points`, the point-first layout of the GUI on `SplitView`, and
  the cells derived from it.

An import of this module imports all five.
-/
