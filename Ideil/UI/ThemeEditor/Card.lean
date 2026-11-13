/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.List

/-!
# The theme designer's card

The selected value's card opens in the list column under its row, over the rows below it, never
over the preview. For a slot's channel it shows the value and where it comes from, then its
contrast against every surface it is drawn on in the scenes (the measured pairs grouped by the
other side, each with its worst ratio, the verdict against its target and one place), and the
pairs it reaches through another slot that follows it ("via token.ident"): an edit of this value
changes those too. A slot no scene draws says so. For a seed it shows the colour, its ratio
against the background and how many slots it feeds.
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

/-- The measured pairs of slot channel `k`/`ch`, grouped by the other side, worst first; then the
pairs whose drawn value is this channel but whose owner is another slot (the "via" rows). -/
def cardPairs (c : Cache) (k : ThemeSlot) (ch : Paint.Channel) : Array CardPair := Id.run do
  let mut own : Array CardPair := #[]
  let mut via : Array CardPair := #[]
  for (p, r?) in c.scoredPairs do
    let some r := r? | continue
    if p.role == .surface then continue
    let mine := if ch == .fg then p.fg else p.bg
    let other := if ch == .fg then p.bg else p.fg
    let place := if p.where_.isEmpty then p.scene.key else s!"{p.where_}"
    let row : CardPair := { other := paintText other, ratio := r, target := p.role.target, place }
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
    return out.push "  Enter colour · Esc close"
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
          let ps := cardPairs c k ch
          if ps.isEmpty then out := out.push "  no measurable pair in the scenes"
          for p in ps do
            let side := if ch == .fg then "on" else "under"
            let via := if p.via.isEmpty then "" else s!"via {p.via} "
            out := out.push
              s!"  {via}{side} {p.other} · {verdict p.ratio p.target} · {p.place}"
    return out.push "  Enter colour · r reset · p pin · l link · g source · f fix"

/-- The card's rectangle: under the selected row in the list column, over the rows below it
(`none` when it is closed or the row is not in view). -/
def cardRect? (s : State) (rg : Regions) : Option Rect := do
  if !s.cur.themeEd.cardOpen || rg.list.isEmpty then none
  let y ← selRowY? s rg
  let below := rg.list.y + rg.list.h - (y + 1)
  if below == 0 then none
  some ⟨rg.list.x, y + 1, rg.list.w, min cardH below⟩

/-- Draw the card over the list column. -/
def drawCard (scr : Screen) (s : State) (rg : Regions) : Screen := Id.run do
  let some r := cardRect? s rg | return scr
  let th := s.theme
  let ls := cardLines s
  let mut scr := scr
  for i in [0:r.h] do
    scr := scr.fill (r.y + i) r.x r.w { ch := ' ', style := th.popup }
    let line := if i + 1 == r.h && ls.size > r.h then ls.back!
      else ls.getD i ""
    let st : Style := if i == 0 then { th.popup with bold := true }
      else if line.endsWith "✗" || (line.splitOn "✗ ·").length > 1 then
        { th.popup with fg := th.messageFg .error } else th.popup
    scr := scr.putStr (r.y + i) (r.x + 1) (ellipsize line (r.w - 1)) st (r.w - 1)
  return scr

end ThemeEditor

end Ideil.UI
