/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Check

/-!
# The theme designer's list column

The rows of the current page in the list column: headings and, for each slot, these items:

* a marker;
* its key;
* its two colors as swatches;
* where its value comes from;
* the worst ratio that it is measured at in the scenes. It is `…` when the pair job runs, and `—`
  for a slot that no scene draws with this theme.

The seeds of the Palette page show their color and their ratio against the background.

The markers are `●` an override, `◆` pinned, `=` linked, `▨` the default color, and `·` the rule.
The list scrolls so that the selected row is in view, and the card (`ThemeEditor/Card.lean`) under
it when the card is open.
-/

namespace Ideil.UI

namespace ThemeEditor

open Ideil.Core Ideil.Term ThemePreview ThemeRules

/-- The card's height in rows when open. -/
def cardH : Nat := 10

/-- The first row shown of the list: the row of the wheel when the wheel holds one. Else it is set
so that the selected row (and the open card under it) is in view. -/
def listTop (s : State) (rg : Regions) : Nat :=
  let te := s.cur.themeEd
  let rs := pageRows te te.page
  let h := max rg.list.h 1
  let maxTop := rs.size - min rs.size h
  match te.wheelTop? with
  | some t => min t maxTop
  | none =>
    let sel := (selRow? te te.page).getD 0
    -- on the Check page a failure's lines (two, and the one saying why Fix leaves it)
    let need := if te.page == .check then min 3 h
      else if te.cardOpen then min (cardH + 1) h else 1
    let top := if sel + need > h then sel + need - h else 0
    -- a heading right above the first row stays in view
    let top := if top > 0 && (rs[top - 1]? matches some (.heading _)) && sel + need + 1 ≤ h + top
      then top - 1 else top
    min top maxTop

/-- The points of the first row of the list scrolled out above the list (GUI, by the wheel). It is 0
unless the wheel holds the list, and 0 at the last page (`RowScroll` keeps the position there). -/
def listSub (s : State) (rg : Regions) : Nat :=
  let te := s.cur.themeEd
  let rs := pageRows te te.page
  let maxTop := rs.size - min rs.size (max rg.list.h 1)
  match te.wheelTop? with
  | some t => if s.pxGeom.isSome && t < maxTop then te.wheelSub else 0
  | none => 0

/-- The row height of the list in points in the GUI (a cell's height, whole points). -/
def listRowPt (s : State) : Nat := ((s.pxGeom.map (·.cellH)).getD 1800) / 100

/-- The screen row of the selected row (`none`: not in view). -/
def selRowY? (s : State) (rg : Regions) : Option Nat :=
  let te := s.cur.themeEd
  match selRow? te te.page with
  | none => none
  | some i =>
    let top := listTop s rg
    if i < top || i - top ≥ rg.list.h then none else some (rg.list.y + i - top)

/-- The page row at screen row `row` of the list. -/
def rowAt? (s : State) (rg : Regions) (row : Nat) : Option Row :=
  if row < rg.list.y || row ≥ rg.list.y + rg.list.h then none else
  (pageRows s.cur.themeEd s.cur.themeEd.page)[listTop s rg + (row - rg.list.y)]?

/-- A color as a short text: `#RRGGBB`, `default`, `brightN`, else the form of the theme file. -/
def colorText (c : Color) : String :=
  match c with
  | .rgb r g b => ColorPicker.hexOf (r.toNat, g.toNat, b.toNat)
  | .default => "default"
  | .bright n => s!"bright{n}"
  | c => (ThemeSpec.colorStr c).take 7 |>.toString

/-- The marker of a slot: pinned, override, linked, default color, or the rule. -/
def marker (s : State) (k : ThemeSlot) : Char :=
  let st := s.themeSpec.get k
  let dflt := (if k.paints.usesFg then st.fg else st.bg) == .default
  -- an imported theme in the preview has no recipe yet
  match s.cur.themeEd.recipe?.filter fun _ => s.cur.themeEd.importing?.isNone with
  | some r =>
    if r.isPinned k then '◆' else if (r.override? r.mode k).isSome then '●'
    else if (r.linkOf? k).isSome then '=' else if dflt then '▨' else '·'
  | none => if dflt then '▨' else '·'

/-- Where the value of a slot comes from, for the list and the card: the source of the recipe. It is
`preset` before the theme has a recipe, and for an imported theme in the preview. -/
def sourceOf (s : State) (k : ThemeSlot) : String :=
  match s.cur.themeEd.recipe?.filter fun _ => s.cur.themeEd.importing?.isNone with
  | some r => r.source r.mode k
  | none => "preset"

/-- The ratio column of a slot: its worst measured ratio with the verdict. It is `…` when the pair
job runs, and `—` when no scene draws the slot with this theme. It is empty when the slot is drawn
on no measurable pair. -/
def ratioCol (s : State) (k : ThemeSlot) : String :=
  match cache? s with
  | none => "…"
  | some c =>
    match c.pairs with
    | none => "…"
    | some _ =>
      if notDrawn c k then "—" else
      match worst (pairsOf c k (firstChannel k)) s.contrastHigh with
      | some (r, t) => verdict r t
      | none => ""

/-- A swatch cell of color `c` (`·` for the default color). -/
def swatch (c : Color) (base : Style) : Cell :=
  if c == .default then { ch := '·', style := base }
  else { ch := '■', style := { fg := c, bg := c } }

/-- The swatch color of a seed now. -/
def seedColor (s : State) (sd : Seed) : Color :=
  ((s.seedRgb? sd).map ofRgb).getD .default

/-- The width of a row's source column, in cells. -/
def srcW : Nat := 7

/-- The columns of a row in list column `r`: the key width, then the screen columns of the swatches,
the source and the ratio. The key starts at `r.x + 2`, after the marker. -/
def rowCols (r : Rect) : Nat × Nat × Nat × Nat :=
  let keyW := r.w - min r.w (2 + 3 + srcW + 6 + 1)
  let swX := r.x + 2 + keyW
  (keyW, swX, swX + 3, swX + 3 + srcW + 1)

/-- Draws row `row` of a page at screen row `y` of the list column `r`. -/
def drawRow (scr : Screen) (s : State) (r : Rect) (y : Nat) (row : Row) : Screen := Id.run do
  let th := s.theme
  let te := s.cur.themeEd
  let checkSel := match row with
    | .check i | .checkOn i => i == te.checkSel
    | _ => false
  if te.page == .check && !(row matches .heading _) then
    return drawCheckRow scr s r y row checkSel
  let sel := row.holds te.sel
  let base : Style := if sel then th.popupSel else th.editor
  let mut scr := scr.fill y r.x r.w { ch := ' ', style := base }
  let (keyW, swX, srcX, ratioX) := rowCols r
  match row with
  | .heading h =>
    scr := scr.putStr y (r.x + 1) h.toUpper { th.header with bg := base.bg, bold := true } (r.w - 1)
  | .slot k =>
    let st := s.themeSpec.get k
    scr := scr.set y r.x { ch := marker s k, style := { th.dim with bg := base.bg } }
    scr := scr.putStr y (r.x + 2) (ellipsize k.key keyW) base keyW
    if k.paints.usesFg then scr := scr.set y swX (swatch st.fg base)
    scr := scr.set y (swX + 1) (swatch st.bg base)
    let src := if k.paints.usesFg || k.paints.usesBg then sourceOf s k else ""
    scr := scr.putStr y srcX (ellipsize src srcW) { th.dim with bg := base.bg } srcW
    let rc := ratioCol s k
    let rs : Style := if rc.endsWith "✗" then { base with fg := th.messageFg .error, bold := true }
      else { th.dim with bg := base.bg }
    scr := scr.putStr y ratioX rc rs (r.x + r.w - min (r.x + r.w) ratioX)
  | .seed sd =>
    let c := seedColor s sd
    scr := scr.set y r.x { ch := '·', style := { th.dim with bg := base.bg } }
    scr := scr.putStr y (r.x + 2) (ellipsize sd.label keyW) base keyW
    scr := scr.set y swX (swatch c base)
    scr := scr.set y (swX + 1) (swatch c base)
    let hex := match c with | .rgb .. => colorText c | _ => ""
    scr := scr.putStr y srcX hex { th.dim with bg := base.bg } srcW
    if sd != .background then
      if let (some a, some b) := (s.seedRgb? sd, s.seedRgb? .background) then
        let rt := Ideil.Core.Color.contrast a b
        scr := scr.putStr y ratioX (ratioText rt) { th.dim with bg := base.bg }
          (r.x + r.w - min (r.x + r.w) ratioX)
  | _ => pure ()
  return scr

/-- Draws the list column: the rows of the page from `listTop`. -/
def drawList (scr : Screen) (s : State) (rg : Regions) : Screen := Id.run do
  let r := rg.list
  if r.isEmpty then return scr
  let th := s.theme
  let rs := pageRows s.cur.themeEd s.cur.themeEd.page
  let top := listTop s rg
  let mut scr := scr
  for i in [0:r.h] do
    match rs[top + i]? with
    | some row => scr := drawRow scr s r (r.y + i) row
    | none => scr := scr.fill (r.y + i) r.x r.w { ch := ' ', style := th.editor }
  if !rg.divider.isEmpty then
    for i in [0:rg.divider.h] do
      scr := scr.set (rg.divider.y + i) rg.divider.x
        { ch := '│', style := { th.dim with bg := th.editor.bg } }
  return scr

end ThemeEditor

end Ideil.UI
