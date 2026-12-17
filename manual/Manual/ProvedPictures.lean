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

#doc (Manual) "Figures of Proved Statements" =>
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
to the libraries of Lean and PILean. The theorem then states the value of each datum again, and
applies the theorem of the proofs package to exactly those values. The caption names the group that
has that theorem itself, with its hypotheses and its limits.

Lean writes the pins again from the present definitions each time the manual is built. Thus a
change to a drawing function, or to a function of IDEiL, does not stop the build if the theorem
still has a proof: the pins follow the change, and the page of the figure shows the new statement.
Only these changes stop the build:

* a change to a datum, when the theorem states its value again and the two are different;
* a change that makes the last part of the theorem false;
* a change that makes PILean give the link a label other than "Linked theorem".

For each other change, the build compares the statement of each theorem and each pin with a
record in the repository (`manual/figure-statements.txt`). The build stops when they are
different, until a person writes the record again. Thus a change to a figure is a visible change
to that record, and a person examines it. This comparison finds a change. It is not a proof, and
it does not tell you that the new picture is correct.

PILean examines each link and gives the figure its label. The page of each figure shows the label
after the words "Claimed by the build:", or after the words of a release (see below). All seven
pictures of this chapter have the label "Linked theorem, an unconditional equation of the figure".
The build of the manual counts the pictures of this chapter, and stops when a picture here has a
different label or when the number in this paragraph is wrong. This label tells you that PILean
found these facts:

* The theorem has a proof from the standard axioms, and no hypothesis in front of its statement.
* The statement gives the figure as an equation, figure = value, and the value is not built from
  the figure.
* The statement gives the value of each definition that the value uses, except the definitions of
  the libraries of Lean, PILean and LeAnTeX.
* The picture uses no feature that can hide one of its marks, and each of its coordinates is exact.

The label does not tell you more. PILean did not examine the rest of the theorem: the property of
IDEiL that the last part states is for you to read. The build that made the manual claims the
label, and someone who controls that build can make a false label. The source has a file,
{file}`manual/figure-audit.txt`, with one line of the audit of PILean (`pilean-audit`) for each
picture: the picture and its label. Two types of build use this file:

* A build of the manual that is not in a sandbox (the build of a developer, and of the published
  site) runs the audit on the compiled files of the manual. It stops when the audit does not give
  each picture the label in the file. That check uses the PILean that IDEiL pins, so it is the
  check of the build, not your check.
* The build of the manual of a release, which is the manual in the app, is in a sandbox. The audit
  cannot run there. This build compares the label of each picture with the line in the file, and
  stops on a difference. Then the release runs the audit outside that sandbox, from a PILean that it
  compiles itself. The release stops when the audit does not give each picture the label in the file
  and on the pages.

In the manual of a release, the page of each picture of this chapter has the words "Checked by the
publisher's audit, if the build's compiled files are well formed:" before its label. The text below
the label tells what that audit checks. It is the check of the publisher, not your check. To
establish a label yourself, get PILean, build `pilean-audit`, and run it on the compiled files of
the manual, as the section "Establish a label yourself" of each figure page tells. The script
`scripts/figure-audit.sh` of the repository builds the compiled files in a new clone, copies them
into folders that the audit accepts, and prints the command that you then start yourself (see
`docs/proved/FIGURES.md`, "Run the audit yourself"). The audit checks the theorem and its proof with
the Lean kernel. For a picture, it also makes sure that each mark can be seen. It does not check the
page, or the statement that the page shows.

The link goes to a statement for you to read. It is not a certificate that the picture is correct.
The pictures are drawn when the manual is generated (see {ref "arch-docs-figures"}[Figures]).

# Edits of a Buffer
%%%
tag := "proved-pictures-buffer"
%%%

:::drawn backspaceFigure (proves := backspaceFigure_spec)
A character typed and then removed with the Backspace key of the editor
({name}`Ideil.Edit.Indent.backspace`): the lines and the cursor are as before
(`insertChar_backspace`,
{ref "proved-IdeilProofs.Edit.Indent"}[Enter and Backspace in the editor]).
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
The cells of a split editor, by {name}`Ideil.UI.Layout.place`. No cell of the left text area is
in the right text area or on the border (`place_split_text_disjoint`,
{ref "proved-IdeilProofs.UI.Layout.Cells"}[the split of the editor in cells]). No cell of the right
text area is on the border: the theorem of the figure has a proof of this for the sizes of the
figure only.
:::

# The Mouse Wheel
%%%
tag := "proved-pictures-wheel"
%%%

:::drawn wheelFigure (proves := wheelFigure_spec)
Wheel events and the points that each event scrolls, by {name}`Ideil.UI.WheelState.distance`:
each notch without Option is 50 points (`distance_notch`,
{ref "proved-IdeilProofs.UI.Wheel"}[the distance of the wheel]). The rows of the trackpad and of
Option are examples. The theorem of the figure gives their points (20, 60, 150 and 250) and no
general statement about them.
:::

# Workspace Trust
%%%
tag := "proved-pictures-trust"
%%%

:::drawn permitsFigure (proves := permitsFigure_spec)
What each trust permits, by {name}`Ideil.UI.Trust.permits`: unchecked permits exactly what trusted
permits
(`permits_unchecked`, {ref "proved-IdeilProofs.UI.TrustPolicy"}[workspace trust]). For the effects
of the figure, trusted permits each effect that restricted permits, and one or more effects that
restricted does not permit: the theorem of the figure has a proof of this for these effects only.
:::

:::drawn coversFigure (proves := coversFigure_spec)
The paths that a trust record covers, by {name}`Ideil.UI.TrustStore.coversOne` (`coversOne_iff`,
{ref "proved-IdeilProofs.UI.TrustPolicy"}[workspace trust]).
:::
