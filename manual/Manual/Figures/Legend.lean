/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Figures.Shots
import PILeanVersoManual

/-!
# The manual's figures on a page, and the legends of annotated screenshots

`:::annotated IdeilManual.Figures.Shots.windowTour` … `:::` puts a `Shot` on the page, with its
own text alternative (`Shot.alt`): PILean's figure block (`PILeanVerso.Manual.figure`) with the
shot of the page's theme as its backdrop (`shots/<name>-{theme}.png`), the body as the caption,
and the legend under it. A missing screenshot fails the build, as `:::shot` does.

`:::drawn IdeilManual.Figures.Arch.layerGraph` … `:::` puts a `Pic` or a PILean diagram
(`PILean.Diagram.Diagram`) on the page the same way, with `(proves := T)` for a figure of a proved
property: a theorem that `figure_proves` links to the figure, else the directive is an error.

`{shotLegend IdeilManual.Figures.Shots.windowTour}` writes the numbered list of a `Shot`'s marks,
in their order, so that the numbers under the picture are those of its callouts: both come from
the shot's one list of marks. The block is an ordered list with the class `ideil-legend`, which
the manual's stylesheet draws with numbered discs like the callouts.
-/

namespace IdeilManual

open Lean Elab
open Verso Doc Elab ArgParse
open Verso.Genre.Manual
open IdeilManual.Figures.Shots

/-- The argument of `shotLegend`: the shot's declaration. -/
structure LegendArgs where
  /-- The `Shot`. -/
  shot : Ident

instance : FromArgs LegendArgs DocElabM where
  fromArgs := LegendArgs.mk <$> .positional `shot .ident "a declaration of type Shot"

-- The legend's block: an ordered list with the class `ideil-legend`.
block_extension Block.legend where
  traverse _ _ _ := pure none
  toTeX := some fun _ go _ _ content => content.mapM go
  toHtml := some fun _ go _ _ content => do
    return .element "div" #[("class", "ideil-legend")] (← content.mapM go)

/-- The legend of a `Shot`, as a block. -/
def legendTerm (s : Shot) : DocElabM Term := do
  let items ← s.marks.mapM fun mk =>
    ``(Verso.Doc.ListItem.mk #[Verso.Doc.Block.para #[Verso.Doc.Inline.text $(quote mk.label)]])
  ``(Verso.Doc.Block.other Block.legend #[Verso.Doc.Block.ol 1 #[$items,*]])

/-- The arguments of `annotated`: the shot's declaration. -/
structure AnnotatedArgs where
  /-- The `Shot`. -/
  shot : Ident

instance : FromArgs AnnotatedArgs DocElabM where
  fromArgs := AnnotatedArgs.mk <$> .positional `shot .ident "a declaration of type Shot"

/-- An annotated screenshot with its caption and legend (see the module docstring). -/
@[directive]
def annotated : DirectiveExpanderOf AnnotatedArgs
  | {shot}, contents => do
    let n ← realizeGlobalConstNoOverloadWithInfo shot
    let s ← unsafe evalConstCheck Shot ``Shot n
    for th in ["light", "dark"] do
      let f := s!"{s.name}-{th}.png"
      unless ← (System.FilePath.pathExists (System.FilePath.mk "static/shots" / f) <||>
          System.FilePath.pathExists (System.FilePath.mk "manual/static/shots" / f)) do
        throwErrorAt shot "screenshot {f} is missing (run bash scripts/docs-shots.sh)"
    let cfg : PILeanVerso.FigureConfig := {
      decl := shot, label := some s!"shot-{s.name}", alt := some s.alt, title := none,
      format := none, width := none, links := none, proves := none,
      backdrop := some ⟨s!"shots/{s.name}-\{theme}.png", shot⟩, inline := none }
    let fig ← PILeanVerso.Manual.figure cfg contents
    ``(Verso.Doc.Block.concat #[$fig, $(← legendTerm s)])

/-- The numbered list of a shot's marks (see the module docstring). -/
@[block_command]
def shotLegend : BlockCommandOf LegendArgs
  | {shot} => do
    let n ← realizeGlobalConstNoOverloadWithInfo shot
    let s ← unsafe evalConstCheck Shot ``Shot n
    legendTerm s

/-- The arguments of `drawn`: the figure's declaration and, optionally, the theorem it
illustrates. -/
structure DrawnArgs where
  /-- The `Pic` or the `PILean.Diagram.Diagram`. -/
  pic : Ident
  /-- `proves := name`. -/
  proves : Option Ident

instance : FromArgs DrawnArgs DocElabM where
  fromArgs := DrawnArgs.mk <$> .positional `pic .ident "a declaration of type Pic or Diagram" <*>
    .named `proves .ident true

/-- The text alternative of the figure `n`: `Pic.alt` for a `Pic`, the description of a
`PILean.Diagram.Diagram`. A declaration of any other type is an error. -/
def drawnAlt (n : Name) : DocElabM String := do
  let some info := (← getEnv).find? n | throwError "unknown figure {n}"
  if info.type.isConstOf ``PILean.Diagram.Diagram then
    let d ← unsafe evalConstCheck PILean.Diagram.Diagram ``PILean.Diagram.Diagram n
    return d.description
  let p ← unsafe evalConstCheck IdeilManual.Figures.Pic ``IdeilManual.Figures.Pic n
  return p.alt

/-- `:::drawn Decl (proves := T)` … `:::`: a `Pic` or a PILean diagram of the manual as PILean's
figure block, with its own text alternative (`drawnAlt`) and the label `fig-<name>`; the body is
the caption. With `proves := T`, it is an error unless `figure_proves` links `T` to the figure
(PILean's `figureTheorems`), so a figure with a weaker link is not shown with this option. -/
@[directive]
def drawn : DirectiveExpanderOf DrawnArgs
  | {pic, proves}, contents => do
    let n ← realizeGlobalConstNoOverloadWithInfo pic
    if let some t := proves then
      let thm ← realizeGlobalConstNoOverloadWithInfo t
      unless (PILean.Trust.figureTheorems (← getEnv) n).contains thm do
        throwErrorAt t "{thm} is not linked to {n} with `figure_proves`: `proves :=` is only \
          for a theorem that PILean's check accepts as an unconditional equation of the figure"
    let alt ← drawnAlt n
    let last := match n with | .str _ s => s | _ => n.toString
    let cfg : PILeanVerso.FigureConfig := {
      decl := pic, label := some s!"fig-{last}", alt := some alt, title := none,
      format := none, width := none, links := proves, proves := none, backdrop := none,
      inline := none }
    PILeanVerso.Manual.figure cfg contents

end IdeilManual
