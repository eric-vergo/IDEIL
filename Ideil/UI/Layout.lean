/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.Cells
import Ideil.UI.Layout.SplitView
import Ideil.UI.Layout.Points

/-!
# Layout (re-export)

The layout modules: `Layout/Rect.lean` (`Rect`, `PxRect`), `Layout/Px.lean` (`PxGeom`, `VsM`,
`PxTile`, `PxLayout`), `Layout/Cells.lean` (the preferences, `Layout`, `Layout.compute`, the hit
regions, `Layout.compose`), `Layout/SplitView.lean` (`SplitView`: VS Code's split-view layout
of a row or a column of panes, in any unit), `Layout/Points.lean` (`Layout.Points`: the GUI's
point-first layout on `SplitView`, and the cells derived from it). Importing this module imports
all five.
-/
