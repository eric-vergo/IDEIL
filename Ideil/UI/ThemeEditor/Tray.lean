/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Header

/-!
# The theme designer's tray and hint row

The tray is docked along the bottom. It has these parts:

* two rows of seed chips: a two-cell swatch and the name of the seed. A press selects the seed;
* the neutral ladder `S0 … SH` as swatches, with the ratio of each step against `S0` under it;
* at the end of the row, the Pair control (`P`: the scene in the two modes side by side).

The ladder is that of the recipe. Before the theme has a recipe, it is the ladder that the rules of
IDEiL give its background.

The hint row under the tray shows the messages of the designer itself (it raises no toast), else the
keys.
-/

namespace Ideil.UI

namespace ThemeEditor

open Ideil.Core Ideil.Term ThemePreview ThemeRules

/-- The seed chips of a tray of width `w`: (row 0 or 1, x offset, seed). -/
def chips (w : Nat) : Array (Nat × Nat × Seed) := Id.run do
  let mut out := #[]
  let mut x := 7
  let mut row := 0
  for sd in Seed.all do
    let cw := sd.label.length + 4
    if x + cw > w && row == 0 then
      row := 1
      x := 7
    out := out.push (row, x, sd)
    x := x + cw
  return out

/-- The Pair control of the tray in a tray of `w` cells: its x offset and label, at the right end of
the row of the ladder. The value is `none` when the tray is too narrow for it next to the ladder. -/
def pairCtl (w : Nat) : Option (Nat × String) :=
  let label := "[Pair P]"
  if w < 7 + 6 * Step.all.size + label.length + 2 then none
  else some (w - label.length - 1, label)

/-- The colors of the ladder: the environment of the recipe, else the ladder of the rules on the
background of the theme. -/
def ladder (s : State) : Array (Step × Ideil.Core.Color.Rgb) :=
  match s.cur.themeEd.env? with
  | some e => Step.all.map fun st => (st, e.step st)
  | none =>
    let m := modeOf s.themeSpec
    let r : ThemeRecipe := match anchorRgb? s.themeSpec .background with
      | some bg => { ThemeRecipe.ideil with seeds := ThemeRecipe.ideil.seeds.set .background m bg }
      | none => ThemeRecipe.ideil
    Step.all.map fun st => (st, r.stepRgb m st)

/-- Draws the tray. -/
def drawTray (scr : Screen) (s : State) (rg : Regions) : Screen := Id.run do
  let r := rg.tray
  if r.isEmpty then return scr
  let th := s.theme
  let base : Style := th.editor
  let dim : Style := { th.dim with bg := th.editor.bg }
  let mut scr := scr
  for i in [0:r.h] do scr := scr.fill (r.y + i) r.x r.w { ch := ' ', style := base }
  scr := scr.putStr r.y r.x "SEEDS" { dim with bold := true } 6
  let te := s.cur.themeEd
  for (row, x, sd) in chips r.w do
    if row ≥ r.h || x + 2 > r.w then continue
    let c := seedColor s sd
    let y := r.y + row
    scr := scr.set y (r.x + x) (swatch c base)
    scr := scr.set y (r.x + x + 1) (swatch c base)
    let st := if te.sel == .seed sd then th.popupSel else base
    scr := scr.putStr y (r.x + x + 3) sd.label st (r.w - min r.w (x + 3))
  if r.h < 4 then return scr
  scr := scr.putStr (r.y + 2) r.x "LADDER" { dim with bold := true } 7
  let lad := ladder s
  let s0 := (lad[0]?.map (·.2)).getD ⟨0, 0, 0⟩
  let mut x := 7
  for (st, c) in lad do
    if x + 6 > r.w then break
    let col := ofRgb c
    scr := scr.putStr (r.y + 2) (r.x + x) st.label dim 3
    scr := scr.set (r.y + 2) (r.x + x + 2) { ch := '■', style := { fg := col, bg := col } }
    scr := scr.set (r.y + 2) (r.x + x + 3) { ch := '■', style := { fg := col, bg := col } }
    scr := scr.putStr (r.y + 3) (r.x + x) (ratioText (Ideil.Core.Color.contrast c s0)) dim 5
    x := x + 6
  if let some (px, label) := pairCtl r.w then
    let st := if te.pairView then th.popupSel else { th.accent with bg := th.editor.bg }
    scr := scr.putStr (r.y + 2) (r.x + px) label st label.length
  return scr

/-- The keys of the current page, for the hint row. -/
def pageKeys (s : State) : String :=
  let te := s.cur.themeEd
  if te.picker.isSome then "Tab next field · Enter applies · Esc restores" else
  if te.step?.isSome then "t / T next / previous · Enter select · b background · Esc stop" else
  if te.page == .palette then
    "↑↓ seed · Enter card · 1-9 [ ] page · F fit · q depth · t step · s scene · m mode · \
      P pair · v preview · z/Z undo · Esc close"
  else if te.page == .check then
    "↑↓ failure · f fix · a fix all · Enter its value · q depth · F fit · v preview · \
      z/Z undo · Esc close"
  else
    "↑↓ row · Enter card · r reset · p pin · l link · g source · f fix · a fix all · F fit · \
      q depth · b fg/bg · t step · s scene · v preview · z/Z undo · Esc close"

/-- Draws the hint row: the message of the designer, else the keys. -/
def drawHint (scr : Screen) (s : State) (rg : Regions) : Screen :=
  let r := rg.hint
  if r.isEmpty then scr else
  let th := s.theme
  let te := s.cur.themeEd
  let (t, st) := if te.hint.isEmpty then (pageKeys s, { th.dim with bg := th.editor.bg })
    else (te.hint, { th.editor with bold := true })
  let scr := scr.fill r.y r.x r.w { ch := ' ', style := th.editor }
  scr.putStr r.y (r.x + 1) (ellipsize t (r.w - min r.w 1)) st (r.w - min r.w 1)

/-- The probe line's row: under the shown mode's preview, and in the Pair view the caption under
the other mode's (`none` without it). -/
def probeRects (rg : Regions) : Rect × Option Rect :=
  if rg.other.isEmpty || rg.probe.isEmpty then (rg.probe, none) else
  (⟨rg.preview.x, rg.probe.y, rg.preview.w, 1⟩, some ⟨rg.other.x, rg.probe.y, rg.other.w, 1⟩)

/-- The text of the probe line. In the Pair view, it comes after the name of the shown mode. -/
def probeLineIn (s : State) (rg : Regions) (body : String := probeLine s) : String :=
  if rg.other.isEmpty then body else s!"{modeName (shownMode s)} · {body}"

/-- The caption under the Pair view's other preview. -/
def otherCaption (s : State) : String :=
  s!"{modeName (shownMode s).other} · m shows and edits this mode"

/-- Draws the probe line under the preview (and the caption of the other preview). -/
def drawProbe (scr : Screen) (s : State) (rg : Regions) : Screen :=
  if rg.probe.isEmpty then scr else
  let th := s.theme
  let scr := scr.fill rg.probe.y rg.probe.x rg.probe.w { ch := ' ', style := th.editor }
  let (r, o?) := probeRects rg
  let dim : Style := { th.dim with bg := th.editor.bg }
  let scr := scr.putStr r.y (r.x + 1) (ellipsize (probeLineIn s rg) (r.w - min r.w 1)) dim
    (r.w - min r.w 1)
  match o? with
  | some o => scr.putStr o.y (o.x + 1) (ellipsize (otherCaption s) (o.w - min o.w 1)) dim
      (o.w - min o.w 1)
  | none => scr

end ThemeEditor

end Ideil.UI
