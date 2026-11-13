/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Layout

/-!
# The theme designer's edits

Every edit of the designer changes the recipe (`ThemeRecipe`: seeds, overrides, pins, links) and
re-derives the theme from it, live: `State.setTheme` re-themes the whole window, and the preview
follows on the next step. A VS Code preset has no recipe of its own; the first edit that needs one
fits the theme to seeds (`ThemeRecipe.fit`, exact: the theme does not change).

`rederive` re-derives only the slots an edit can reach: the slots whose rules use the edited seed
(or the edited slot itself), closed under what a slot's value is read from (the rule table's links,
the recipe's links, the surfaces its text is solved on). A change of the background seed or of a
control re-derives everything. A test checks the result against a whole `derive`.

Undo and redo keep the theme and its recipe (`ThemeSnap`); Cancel restores the theme the designer
opened with.
-/

namespace Ideil.UI

open Ideil.Term (Color Style)
open Ideil.Core.Color (Rgb)
open ThemeRules

namespace ThemeEditor

/-! ### Re-deriving what an edit reaches -/

/-- Whether a rule uses seed `sd` directly. -/
def Rule.uses (sd : Seed) : Rule → Bool
  | .seed s _ | .solid s _ | .tint s _ _ => s == sd
  | .dual d l => Rule.uses sd d || Rule.uses sd l
  | _ => false

/-- The slots a slot's value is read from: its recipe link, its rules' links and the surfaces its
text is solved on. -/
def readsFrom (r : ThemeRecipe) (sl : ThemeSlot) : List ThemeSlot :=
  (r.linkOf? sl).toList ++ ((rule sl).fg.links ++ (rule sl).bg.links).map (·.1) ++ sl.surfaces

/-- `start` (by `ThemeSlot.index`) closed under `readsFrom`: every slot whose value can change when
the slots in `start` change. -/
def closure (r : ThemeRecipe) (start : Array Bool) : Array Bool := Id.run do
  let deps := ThemeSlot.all.map (readsFrom r)
  let mut set := start
  let mut more := true
  let mut fuel := fuelSlots
  while more && fuel > 0 do
    more := false
    fuel := fuel - 1
    for i in [0:ThemeSlot.all.size] do
      if set.getD i false then continue
      if (deps.getD i []).any fun d => set.getD d.index false then
        set := set.set! i true
        more := true
  return set

/-- The slots whose rules use seed `sd`, by index. -/
def usersOf (sd : Seed) : Array Bool :=
  ThemeSlot.all.map fun sl => Rule.uses sd (rule sl).fg || Rule.uses sd (rule sl).bg

/-- The set holding slot `sl` alone. -/
def only (sl : ThemeSlot) : Array Bool := ThemeSlot.all.map (· == sl)

/-- The spec of recipe `r` in its mode, with its environment: a whole `derive`. -/
def deriveAll (r : ThemeRecipe) : ThemeSpec × ThemeRecipe.Env :=
  let e := ThemeRecipe.env r r.mode
  let bgs := ThemeRecipe.bgTable e
  ({ name := r.name r.mode, radiusPx := r.radiusPx,
     styles := ThemeSlot.all.map fun sl => (sl, ThemeRecipe.styleIn e bgs sl) }, e)

/-- What an edit changed in the recipe, for `rederive`. -/
inductive Touch
  /-- Seed `sd` (not the background). -/
  | seed (sd : Seed)
  /-- Slot `sl`'s own entry (override, pin, link). -/
  | slot (sl : ThemeSlot)
  /-- Anything else: everything is derived again. -/
  | all

/-- The spec of the edited recipe `r'`, from the spec `sp` and environment `e` of the recipe before
the edit: only the slots the edit reaches are derived again (`closure`); a background or control
edit, or a spec not in slot order, derives everything. -/
def rederive (r' : ThemeRecipe) (e : ThemeRecipe.Env) (sp : ThemeSpec) (t : Touch) :
    ThemeSpec × ThemeRecipe.Env :=
  let inOrder := sp.styles.size == ThemeSlot.all.size &&
    (sp.styles.zip ThemeSlot.all).all fun ((a, _), b) => a == b
  let start? : Option (Array Bool) := match t with
    | .seed .background | .all => none
    | .seed sd => some (usersOf sd)
    | .slot sl => some (only sl)
  match start?, inOrder && e.m == r'.mode with
  | some start, true => Id.run do
    let touched := closure r' start
    -- a seed's tints move with it; the ladder does not
    let tints := match t with
      | .seed _ => (ThemeSlot.all.zip e.tints).map fun (sl, old) =>
          if touched.getD sl.index false then ThemeRecipe.tintOf? r' r'.mode sl else old
      | _ => e.tints
    let e' : ThemeRecipe.Env := { e with r := r', tints }
    let mut bgs := sp.styles.map (·.2.bg)
    for sl in ThemeSlot.all do
      if touched.getD sl.index false then
        bgs := bgs.set! sl.index (ThemeRecipe.bgCh e' fuelSlots sl)
    let mut styles := sp.styles
    for sl in ThemeSlot.all do
      if touched.getD sl.index false then
        styles := styles.set! sl.index (sl, ThemeRecipe.styleIn e' bgs sl)
    return ({ name := r'.name r'.mode, radiusPx := r'.radiusPx, styles }, e')
  | _, _ => deriveAll r'

/-! ### The theme's mode and recipe -/

/-- The mode of a spec: light when the editor background is an explicit light colour. -/
def modeOf (sp : ThemeSpec) : ThemeMode :=
  match (ThemeSpec.recipe? sp) with
  | some (_, m) => m
  | none =>
    match (sp.get .editor).bg with
    | .rgb r g b => if r.toNat + g.toNat + b.toNat > 384 then .light else .dark
    | _ => .dark

/-- The name of an edited theme: `<name> (edited)` (once). -/
def editedName (n : String) : String := if n.endsWith " (edited)" then n else n ++ " (edited)"

/-- A seed's colour in a spec without a recipe: its anchor slot's colour (`Seed.anchor`). -/
def anchorRgb? (sp : ThemeSpec) (sd : Seed) : Option Rgb :=
  let (sl, ch) := Seed.anchor sd
  let st := sp.get sl
  rgbOf? (if ch == .fg then st.fg else st.bg)

end ThemeEditor

namespace State

open ThemeEditor

/-- `s` with the active tab's theme editor state `te`. -/
def setThemeEd (s : State) (te : ThemeEditorState) : State := s.modifyDoc fun d =>
    { d with themeEd := te }

/-- The designer's message on its hint row (it raises no toast). -/
def hintMsg (s : State) (m : String) : State := s.setThemeEd { s.cur.themeEd with hint := m }

/-- The designer's recipe: the one it holds, the theme's own (IDEiL Dark and Light), or the theme
fitted to seeds (exact). Kept with its environment. -/
def ensureRecipe (s : State) : State × ThemeRecipe :=
  let te := s.cur.themeEd
  let sp := s.themeSpec
  match te.recipe?, te.env?, te.recipeFor == ThemePreview.specHash sp with
  | some r, some _, true => (s, r)
  | _, _, _ =>
    let r := match ThemeSpec.recipe? sp with
      | some (r, m) => { r with mode := m }
      | none =>
        let m := modeOf sp
        let r := ThemeRecipe.fit sp m
        { r.setName m sp.name with mode := m }
    let (_, e) := deriveAll r
    (s.setThemeEd { te with recipe? := some r, env? := some e,
                            recipeFor := ThemePreview.specHash sp }, r)

/-- The theme now, for undo. -/
def themeSnap (s : State) : ThemeSnap := { spec := s.themeSpec, recipe? := s.cur.themeEd.recipe? }

/-- Make recipe `r'` the theme (re-deriving what `t` reaches), live: the theme is renamed
`<name> (edited)`, the previous theme goes on the undo history, and the slots whose style changed
are remembered for the page pills' `●` counts. -/
def applyRecipe (s : State) (r' : ThemeRecipe) (t : Touch) : State × Array Cmd :=
  let (s, r0) := s.ensureRecipe
  let te := s.cur.themeEd
  let old := s.themeSpec
  let r' := r'.setName r'.mode (editedName (r0.name r0.mode))
  let (sp, e) := match te.env? with
    | some e => rederive r' e old t
    | none => deriveAll r'
  if sp.styles == old.styles then
    (s.setThemeEd { te with recipe? := some r', env? := some e }, #[]) else
  let changed := (sp.styles.zip old.styles).zipIdx.filterMap fun (((_, a), (_, b)), i) =>
    if a != b then some i else none
  -- an open picker's edits share the entry pushed when it opened
  let undo := if te.picker.isSome then te.undo else
    (if te.undo.size ≥ 100 then te.undo.extract 1 te.undo.size else te.undo).push s.themeSnap
  let redo := if te.picker.isSome then te.redo else #[]
  let s := s.setTheme sp
  (s.setThemeEd { te with recipe? := some r', env? := some e, undo, redo, lastChanged := changed,
                          recipeFor := ThemePreview.specHash sp }, #[.redraw])

/-- Give slot `sl` style `st`, live, as an override of the recipe. -/
def setSlotStyle (s : State) (sl : ThemeSlot) (st : Style) : State × Array Cmd :=
  if s.themeSpec.get sl == st then (s, #[]) else
  let (s, r) := s.ensureRecipe
  s.applyRecipe (r.setOverride r.mode sl st) (.slot sl)

/-- Set seed `sd` (in the recipe's mode) to `c`, live. -/
def setSeedColor (s : State) (sd : Seed) (c : Rgb) : State × Array Cmd :=
  let (s, r) := s.ensureRecipe
  if r.seeds.get sd r.mode == c then (s, #[]) else
  s.applyRecipe (r.setSeed sd r.mode c) (.seed sd)

/-- A seed's colour now: the recipe's, else its anchor slot's in the theme. -/
def seedRgb? (s : State) (sd : Seed) : Option Rgb :=
  match s.cur.themeEd.recipe? with
  | some r => some (r.seeds.get sd r.mode)
  | none => anchorRgb? s.themeSpec sd

/-- Restore a snapshot of the theme. -/
def restoreSnap (s : State) (sn : ThemeSnap) : State :=
  let te := s.cur.themeEd
  let env? := sn.recipe?.map fun r => (deriveAll r).2
  (s.setTheme sn.spec).setThemeEd
    { te with recipe? := sn.recipe?, env?, lastChanged := #[],
              recipeFor := ThemePreview.specHash sn.spec }

/-- `z`: undo the last edit. -/
def undoTheme (s : State) : State × Array Cmd :=
  let te := s.cur.themeEd
  match te.undo.back? with
  | none => (s.hintMsg "Nothing to undo", #[])
  | some sn =>
    let now := s.themeSnap
    let s := s.restoreSnap sn
    let te := s.cur.themeEd
    (s.setThemeEd { te with undo := te.undo.pop, redo := te.redo.push now, hint := "Undone" },
      #[.redraw])

/-- `Z`: redo the last undone edit. -/
def redoTheme (s : State) : State × Array Cmd :=
  let te := s.cur.themeEd
  match te.redo.back? with
  | none => (s.hintMsg "Nothing to redo", #[])
  | some sn =>
    let now := s.themeSnap
    let s := s.restoreSnap sn
    let te := s.cur.themeEd
    (s.setThemeEd { te with redo := te.redo.pop, undo := te.undo.push now, hint := "Redone" },
      #[.redraw])

/-- Cancel: the theme the designer opened with, again (undoable). -/
def cancelTheme (s : State) : State × Array Cmd :=
  match s.cur.themeEd.atOpen? with
  | none => (s, #[])
  | some sn =>
    if sn.spec == s.themeSpec then (s.hintMsg "No changes to cancel", #[]) else
    let now := s.themeSnap
    let s := s.restoreSnap sn
    let te := s.cur.themeEd
    (s.setThemeEd { te with undo := te.undo.push now, redo := #[],
                            hint := s!"Changes cancelled: {sn.spec.name}" }, #[.redraw])

end State

end Ideil.UI
