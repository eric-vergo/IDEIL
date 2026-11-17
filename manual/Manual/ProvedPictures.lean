/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Manual.Figures.Proofs
import Manual.Figures.Legend

open Verso.Genre Manual
open IdeilManual
open Verso.Genre.Manual.InlineLean
open IdeilManual.Figures.Proofs

#doc (Manual) "Proved Properties in Pictures" =>
%%%
tag := "proved-pictures"
%%%

Some of the theorems of {ref "proved-properties"}[Proved Properties] say something one can see.
Each picture below is drawn by calling the function the theorem is about on one concrete case, so
the picture is that function's output, and is linked (*Theorem*) to a theorem of the figures'
module. That theorem says first which values the picture draws (the figure is a drawing function
applied to named data, an equation proved by `rfl`, so a change to the figure's data that the
theorem does not account for stops the build), then applies the proofs package's theorem to
exactly those values; the theorem itself, with its hypotheses and its limits, is in the group the
caption names. The link points to a statement to read; it is not a certificate that the picture
is correct, which rests on the drawing code being the one shown. The pictures are drawn when the
manual is generated (see {ref "arch-docs-figures"}[Figures]).

# Editing a Buffer
%%%
tag := "proved-pictures-buffer"
%%%

:::drawn backspaceFigure (proves := backspaceFigure_spec)
A character typed and taken back with Backspace: the lines and the cursor are as before
(`insertChar_backspace`, {ref "proved-IdeilProofs.Core.Buffer"}[the text buffer]).
:::

:::drawn deleteRangeFigure (proves := deleteRangeFigure_spec)
Text inserted and the range it filled deleted: the lines are as before
(`insertInline_deleteRange`, {ref "proved-IdeilProofs.Core.Buffer"}[the text buffer]).
:::

# Layout
%%%
tag := "proved-pictures-layout"
%%%

:::drawn splitFigure (proves := splitFigure_spec)
A split view laid out to three sizes by {name}`Ideil.UI.SplitView.layout`: the views stay within
their limits and fill the container (`layout_contentSize`, `layout_inLimits`,
{ref "proved-IdeilProofs.UI.Layout.SplitView"}[the split view]).
:::

:::drawn cellsFigure (proves := cellsFigure_spec)
A split editor's cells, by {name}`Ideil.UI.Layout.place`: the two text areas and the border share
no cell (`place_split_text_disjoint`, {ref "proved-IdeilProofs.UI.Layout.Cells"}[the split of the
editor in cells]).
:::

# The Mouse Wheel
%%%
tag := "proved-pictures-wheel"
%%%

:::drawn wheelFigure (proves := wheelFigure_spec)
Wheel events and the points each scrolls, by {name}`Ideil.UI.WheelState.distance`: every notch is
50 points (`distance_notch`, {ref "proved-IdeilProofs.UI.Wheel"}[the wheel's distance]).
:::

# Workspace Trust
%%%
tag := "proved-pictures-trust"
%%%

:::drawn permitsFigure (proves := permitsFigure_spec)
What each trust permits, by {name}`Ideil.UI.Trust.permits`: unchecked exactly what trusted does
(`permits_unchecked`, {ref "proved-IdeilProofs.UI.TrustPolicy"}[workspace trust]).
:::

:::drawn coversFigure (proves := coversFigure_spec)
The paths a trust record covers, by {name}`Ideil.UI.TrustStore.coversOne` (`coversOne_iff`,
{ref "proved-IdeilProofs.UI.TrustPolicy"}[workspace trust]).
:::
