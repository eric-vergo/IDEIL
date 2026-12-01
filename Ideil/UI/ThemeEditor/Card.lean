/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.List

/-!
# The theme designer's card

The card of the selected value opens in the list column under its row, over the rows below it, never
over the preview.

For the channel of a slot, the card shows these items:

* the value, and where it comes from;
* its contrast against each surface that it is drawn on in the scenes. These are the measured pairs
  grouped by the other side, each with its worst ratio, the verdict against its target and one
  place;
* the pairs that it reaches through a different slot that follows it ("via token.ident"). An edit of
  this value also changes those pairs.

A slot that no scene draws says so. For a seed, the card shows the color, its ratio against the
background and how many slots it feeds.
-/

namespace Ideil.UI

namespace ThemeEditor

open Ideil.Core Ideil.Term ThemePreview ThemeRules

/-- One surface row of the card: the other side's description, the worst ratio, its target and a
place. -/
structure CardPair where
  /-- The other side (the surface for a foreground, the ink for a background). -/
  other : String
  /-- The worst ratio. -/
  ratio : Float
  /-- Its target. -/
  target : Float
  /-- One place it is drawn at. -/
  place : String
  /-- Through another slot that follows this one: that slot's name. -/
  via : String := ""
deriving Inhabited

/-- The measured pairs of slot channel `k`/`ch`, grouped by the other side, worst first. Then come
the pairs whose drawn value is this channel, but whose owner is a different slot (the "via" rows).
-/
def cardPairs (c : Cache) (k : ThemeSlot) (ch : Paint.Channel) (high : Bool := false) :
    Array CardPair := Id.run do
  let mut own : Array CardPair := #[]
  let mut via : Array CardPair := #[]
  for (p, r?) in c.scoredPairs do
    let some r := r? | continue
    if p.role == .surface then continue
    let mine := if ch == .fg then p.fg else p.bg
    let other := if ch == .fg then p.bg else p.fg
    let place := if p.where_.isEmpty then p.scene.key else s!"{p.where_}"
    let row : CardPair :=
      { other := paintText other, ratio := r, target := p.role.target high, place }
    if paintSlot? mine == some (k, ch) then
      match own.findIdx? (·.other == row.other) with
      | some i => if r < own[i]!.ratio then own := own.set! i row
      | none => own := own.push row
    else if drawnSlot? mine.drawn == some (k, ch) then
      let name := (mine.owner?.map fun (k', ch') => chName k' ch').getD "another slot"
      let row := { row with via := name }
      match via.findIdx? fun v => v.other == row.other && v.via == name with
      | some i => if r < via[i]!.ratio then via := via.set! i row
      | none => via := via.push row
  return own.qsort (·.ratio < ·.ratio) ++ via.qsort (·.ratio < ·.ratio)

/-- What a control of the card's last row does. -/
inductive CardAct
  /-- Opens the color picker (`Enter`). -/
  | colour
  /-- Resets the slot to its rule (`r`). -/
  | reset
  /-- Pins or unpins the slot (`p`). -/
  | pin
  /-- Link the slot to the value it follows, or unlink it (`l`). -/
  | link
  /-- Selects the value that the slot follows (`g`). -/
  | source
  /-- Fixes the worst pair that fails (`f`). -/
  | fix
  /-- Closes the card (`Esc`). -/
  | close
deriving BEq, Repr, Inhabited

/-- A card control's text in cells (its key and what it does) and its label in pixels. -/
def CardAct.texts : CardAct → String × String
  | .colour => ("Enter colour", "Colour…") | .reset => ("r reset", "Reset")
  | .pin => ("p pin", "Pin") | .link => ("l link", "Link") | .source => ("g source", "Source")
  | .fix => ("f fix", "Fix") | .close => ("Esc close", "Close")

/-- The control rows of the card for a selection, last row last. For a seed, this is
`Enter colour · Esc close`. For a slot, it is `Enter colour · r reset · p pin` and
`l link · g source · f fix` (two rows, so that the two fit the width of the list column). -/
def cardRows (sel : Selection) : Array (Array CardAct) :=
  match sel with
  | .seed _ => #[#[.colour, .close]]
  | .slot .. => #[#[.colour, .reset, .pin], #[.link, .source, .fix]]

/-- The controls at the foot of the card. Each control is a tuple of four parts:

* the row from the last row of the card (0 is the last)
* the column in the card
* the width in cells
* the action.

The text of the rows is `cardKeys`. The controls are its parts, separated by ` · `. -/
def cardActions (sel : Selection) : Array (Nat × Nat × Nat × CardAct) := Id.run do
  let rs := cardRows sel
  let mut out := #[]
  for i in [0:rs.size] do
    -- a row is drawn one cell in, after two spaces
    let mut x := 3
    for a in rs[i]! do
      let w := a.texts.1.length
      out := out.push (rs.size - 1 - i, x, w, a)
      x := x + w + 3
  return out

/-- The card's control rows in cells: their controls' keys (`  Enter colour · r reset · …`). -/
def cardKeys (sel : Selection) : Array String :=
  (cardRows sel).map fun r => "  " ++ " · ".intercalate (r.toList.map (·.texts.1))

/-- The OKLCH component one of the card's strips sets (GUI). -/
inductive Comp
  /-- Lightness, 0 to 1. -/
  | l
  /-- Chroma, 0 to `0.37`. -/
  | c
  /-- Hue, 0 to 360 degrees. -/
  | h
deriving BEq, Repr, Inhabited

/-- The three components, in the card's row order. -/
def Comp.all : Array Comp := #[.l, .c, .h]

/-- A component's name on its strip. -/
def Comp.label : Comp → String | .l => "L" | .c => "C" | .h => "h"

/-- A component's range. -/
def Comp.top : Comp → Float | .l => 1 | .c => 0.37 | .h => 360

/-- A component's nudge by `◂` and `▸`. -/
def Comp.step : Comp → Float | .l => 0.01 | .c => 0.005 | .h => 2

/-- A component of an OKLCH color. -/
def Comp.get (k : Comp) (o : Ideil.Core.Color.OkLch) : Float :=
  match k with | .l => o.l | .c => o.c | .h => o.h

/-- An OKLCH color with component `k` set to `v` (clamped to its range). -/
def Comp.set (k : Comp) (o : Ideil.Core.Color.OkLch) (v : Float) : Ideil.Core.Color.OkLch :=
  let v := if v < 0 then 0 else if v > k.top then k.top else v
  match k with | .l => { o with l := v } | .c => { o with c := v } | .h => { o with h := v }

/-- A component's value as the card shows it: three decimals (`0.630`), whole degrees for the hue
(`231°`). -/
def compText (v : Float) (hue : Bool := false) : String :=
  if hue then s!"{(v + 0.5).floor.toUInt64}°" else
  let n := (v * 1000 + 0.5).floor.toUInt64.toNat
  s!"{n / 1000}.{((n % 1000) + 1000).repr.drop 1}"

/-- The card row of a component's strip (GUI: the rows under the value, before the pairs). -/
def Comp.row (k : Comp) : Nat := 2 + ((Comp.all.findIdx? (· == k)).getD 0)

/-- The card's first row of pair lines in the GUI (after the three strips). -/
def stripRows : Nat := 3

/-- The columns of a strip in a card of width `w`: the first column and width of the strip. Then
come the columns of `◂` and `▸` (one cell each, with a cell between). -/
def stripCols (w : Nat) : Nat × Nat × Nat × Nat :=
  (3, w - min w 16, w - min w 5, w - min w 3)

/-- The color of the selection as RGB, when it is an explicit color. -/
def selRgb? (s : State) : Option Ideil.Core.Color.Rgb :=
  match s.cur.themeEd.sel with
  | .seed sd => s.seedRgb? sd
  | .slot k ch =>
    let st := s.themeSpec.get k
    ThemeRules.rgbOf? (if ch == .fg then st.fg else st.bg)

/-- The card's lines for the selection. -/
def cardLines (s : State) : Array String := Id.run do
  let te := s.cur.themeEd
  match te.sel with
  | .seed sd =>
    let c := s.seedRgb? sd
    let hex := (c.map fun c => colorText (ofRgb c)).getD "default"
    let mut out := #[s!"{sd.label} seed", s!"  {hex}"]
    if sd != .background then
      if let (some a, some b) := (c, s.seedRgb? .background) then
        out := out.push s!"  {ratioText (Ideil.Core.Color.contrast a b)} against the background"
    let fs := feeds sd
    let pages := (fs.map (·.tab)).foldl (init := #[]) fun acc t =>
      if acc.contains t then acc else acc.push t
    out := out.push s!"  feeds {fs.size} slots on {pages.size} pages, underlined"
    return out ++ cardKeys te.sel
  | .slot k ch =>
    let st := s.themeSpec.get k
    let v := if ch == .fg then st.fg else st.bg
    let mut out := #[te.sel.name, s!"  {colorText v} · {sourceOf s k}"]
    match cache? s with
    | none => out := out.push "  measuring the scenes…"
    | some c =>
      match c.pairs with
      | none => out := out.push "  measuring the scenes…"
      | some _ =>
        if notDrawn c k then out := out.push "  not drawn in the window with this theme"
        else
          let ps := cardPairs c k ch s.contrastHigh
          if ps.isEmpty then out := out.push "  no measurable pair in the scenes"
          for p in ps do
            let side := if ch == .fg then "on" else "under"
            let via := if p.via.isEmpty then "" else s!"via {p.via} "
            out := out.push
              s!"  {via}{side} {p.other} · {verdict p.ratio p.target} · {p.place}"
          -- a figure that only the terminal's answered colours make measurable says so
          let term? := renditionTerm s
          if c.termMeasured && !ps.isEmpty &&
              (pairsOf c k ch).any fun (p, _) => p.termMeasured s.themeSpec #[] term? then
            out := out.push s!"  {termMark}"
    return out ++ cardKeys te.sel

/-- The rectangle of the card: under the selected row in the list column, over the rows below it.
The value is `none` when the card is closed or the row is not in view. -/
def cardRect? (s : State) (rg : Regions) : Option Rect := do
  if !s.cur.themeEd.cardOpen || rg.list.isEmpty then none
  let y ← selRowY? s rg
  let below := rg.list.y + rg.list.h - (y + 1)
  if below == 0 then none
  some ⟨rg.list.x, y + 1, rg.list.w, min cardH below⟩

/-- Draws the card over the list column. -/
def drawCard (scr : Screen) (s : State) (rg : Regions) : Screen := Id.run do
  let some r := cardRect? s rg | return scr
  let th := s.theme
  let ls := cardLines s
  -- the control rows stay at the foot when the lines do not all fit
  let k := (cardRows s.cur.themeEd.sel).size
  let mut scr := scr
  for i in [0:r.h] do
    scr := scr.fill (r.y + i) r.x r.w { ch := ' ', style := th.popup }
    let fromEnd := r.h - 1 - i
    let line := if fromEnd < k && ls.size > r.h then ls.getD (ls.size - 1 - fromEnd) ""
      else ls.getD i ""
    let st : Style := if i == 0 then { th.popup with bold := true }
      else if line.endsWith "✗" || (line.splitOn "✗ ·").length > 1 then
        { th.popup with fg := th.messageFg .error } else th.popup
    scr := scr.putStr (r.y + i) (r.x + 1) (ellipsize line (r.w - 1)) st (r.w - 1)
  return scr

end ThemeEditor

end Ideil.UI
