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

Some of the theorems of {ref "proved-properties"}[Proved Properties] say something that you can
see. The manual draws each picture below with a call of the function that the theorem is about, on
one concrete case. Thus the picture is the output of that function. Each picture is a PILean
diagram: marks with exact coordinates, which PILean draws in the light theme and in the dark theme.

Each picture is linked to a theorem of the module of the figures. That theorem first says which
values the picture draws: the figure is a drawing function applied to named data, an equation
proved by `rfl`. Then `figure_pins%` gives the value of each definition that the figure uses, down
to the libraries of Lean and PILean. Thus a change to the data or to a function of IDEiL that
changes the figure stops the build. The theorem then applies the theorem of the proofs package to
exactly those values. The caption names the group that has that theorem itself, with its hypotheses
and its limits.

PILean examines each link and gives the figure its label. The page of each figure shows the label
after the words "Claimed by the build:". All seven pictures have the label "Linked theorem, an
unconditional equation of the figure". This label tells you that PILean found these facts:

* The theorem has a proof from the standard axioms, and no hypothesis in front of its statement.
* The statement gives the figure as an equation, figure = value, and the value is not built from
  the figure.
* The statement gives the value of each definition that the value uses, except the definitions of
  the libraries of Lean and PILean.

The label does not tell you more. PILean did not examine the rest of the theorem: the property of
IDEiL that the last part states is for you to read. The build that made the manual claims the
label, and someone who controls that build can make a false label. The build of the manual runs
the audit of PILean (`pilean-audit`) on the compiled files of the manual and stops when the audit
does not give each of these pictures the same label. That check uses the PILean that IDEiL pins, so
it is the check of the build, not your check. To establish a label yourself, get PILean, build
`pilean-audit`, and run it on the compiled files of the manual, as the section "Establish a label
yourself" of each figure page tells. The audit checks the theorem and its proof with the Lean
kernel. It does not check the picture, the page, or the statement that the page shows.

The link goes to a statement for you to read. It is not a certificate that the picture is correct.
The pictures are drawn when the manual is generated (see {ref "arch-docs-figures"}[Figures]).

# Edits of a Buffer
%%%
tag := "proved-pictures-buffer"
%%%

:::drawn backspaceFigure (proves := backspaceFigure_spec)
A character typed and then removed with Backspace: the lines and the cursor are as before
(`insertChar_backspace`, {ref "proved-IdeilProofs.Core.Buffer"}[the text buffer]).
:::

:::drawn deleteRangeFigure (proves := deleteRangeFigure_spec)
Text inserted, and then the range that it filled deleted: the lines are as before
(`insertInline_deleteRange`, {ref "proved-IdeilProofs.Core.Buffer"}[the text buffer]).
:::

# Layout
%%%
tag := "proved-pictures-layout"
%%%

:::drawn splitFigure (proves := splitFigure_spec)
A split view laid out to three sizes by {name}`Ideil.UI.SplitView.layout`: the views stay in
their limits and fill the container (`layout_contentSize`, `layout_inLimits`,
{ref "proved-IdeilProofs.UI.Layout.SplitView"}[the split view]).
:::

:::drawn cellsFigure (proves := cellsFigure_spec)
The cells of a split editor, by {name}`Ideil.UI.Layout.place`. The two text areas share no cell, and
no cell of the active text area is on the border (`place_split_text_disjoint`,
{ref "proved-IdeilProofs.UI.Layout.Cells"}[the split of the editor in cells]).
:::

# The Mouse Wheel
%%%
tag := "proved-pictures-wheel"
%%%

:::drawn wheelFigure (proves := wheelFigure_spec)
Wheel events and the points that each event scrolls, by {name}`Ideil.UI.WheelState.distance`:
each notch without Option is 50 points (`distance_notch`,
{ref "proved-IdeilProofs.UI.Wheel"}[the distance of the wheel]).
:::

# Workspace Trust
%%%
tag := "proved-pictures-trust"
%%%

:::drawn permitsFigure (proves := permitsFigure_spec)
What each trust permits, by {name}`Ideil.UI.Trust.permits`: unchecked permits exactly what trusted
permits
(`permits_unchecked`, {ref "proved-IdeilProofs.UI.TrustPolicy"}[workspace trust]).
:::

:::drawn coversFigure (proves := coversFigure_spec)
The paths that a trust record covers, by {name}`Ideil.UI.TrustStore.coversOne` (`coversOne_iff`,
{ref "proved-IdeilProofs.UI.TrustPolicy"}[workspace trust]).
:::
