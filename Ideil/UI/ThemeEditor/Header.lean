/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Card

/-!
# The theme designer's header

The header has two rows.

The toolbar has these items:

* Undo, Redo, Cancel, Save;
* the name of the theme, with `● edited`;
* the Mode switch `Dark|Light` (the shown mode is marked, and a press on the other side switches,
  `m`);
* Follow macOS (the GUI, `M`);
* the Contrast control `Contrast ◂ Normal ▸` (`C`);
* "N seeds · N overrides · N ✗".

At narrow widths, the toolbar keeps one row. It makes items shorter and drops items in a fixed
order, and it never cuts a word (`squeezes`).

The pills row has the filter (`/`), then the page pills `1 Palette` … `9 Check`. Each pill has `●N`,
the slots that the last edit changed on that page. It also has `✗N`, the contrast problems on that
page (`…` when the scenes are measured). Both count the rows that the filter keeps. The labels are
full from 94 columns, short from 70 columns, and `◂ Syntax 3/9 ▸` below that.
-/

namespace Ideil.UI

namespace ThemeEditor

open Ideil.Core Ideil.Term ThemePreview ThemeRules

/-- What a toolbar button does. -/
inductive Tool
  /-- Undoes the last edit. -/
  | undo
  /-- Does again the last undone edit. -/
  | redo
  /-- Restores the theme that the designer opened with. -/
  | cancel
  /-- Saves the theme file. -/
  | save
  /-- Accepts the imported VS Code color theme shown in the preview. -/
  | accept
deriving BEq, Repr, Inhabited

/-- True if the designer shows an imported VS Code color theme that is not accepted yet. -/
def importing (s : State) : Bool := s.cur.themeEd.importing?.isSome

/-- The buttons of the toolbar: (x offset, label, tool). Without `all`, there is only Save (the
narrow rows: Undo, Redo and Cancel keep their keys `z`, `Z`). When an imported theme is shown
(`imp`), the buttons are Accept and Cancel. -/
def toolsOf (all : Bool) (imp : Bool := false) : Array (Nat × String × Tool) :=
  if imp then #[(1, "[Accept]", .accept), (10, "[Cancel]", .cancel)]
  else if all then #[(1, "[Undo]", .undo), (8, "[Redo]", .redo), (15, "[Cancel]", .cancel),
    (24, "[Save]", .save)]
  else #[(1, "[Save]", .save)]

/-- Where the toolbar's text starts after buttons `ts`. -/
def textX (ts : Array (Nat × String × Tool)) : Nat :=
  (ts.back?.map fun (x, l, _) => x + l.length + 2).getD 1

/-! ### Narrow widths

The toolbar keeps one row at each width. It takes these steps in order until it fits. Each step
makes an item shorter or drops the least important item, and no step cuts a word:

1. the counts of seeds and overrides go;
2. the terminal note becomes shorter;
3. Undo, Redo, Cancel and Follow macOS go (their keys stay);
4. the Contrast control goes (`C` stays);
5. the Mode label goes;
6. the terminal note becomes shorter again;
7. `● edited` becomes `●`;
8. the name of the theme loses words from its end (a group in parentheses as one), with `…`;
9. the terminal note goes;
10. the name goes. -/

/-- What the toolbar shows at one width (`squeezes`). -/
structure Squeeze where
  /-- "N seeds · N overrides" before the `✗` count. -/
  counts : Bool := true
  /-- The terminal note's form (`termMarks`): 0 the whole sentence, then shorter, 3 none. -/
  mark : Nat := 0
  /-- Undo, Redo and Cancel (and Follow macOS in the GUI). -/
  buttons : Bool := true
  /-- The Contrast control. -/
  contrast : Bool := true
  /-- The word `Mode` before the Mode switch. -/
  modeLabel : Bool := true
  /-- `● edited`, else `●`. -/
  edited : Bool := true
  /-- The units of the name of the theme that are kept (`nameUnits`). `none` means all. -/
  nameKeep : Option Nat := none
deriving BEq, Repr, Inhabited

/-- The terminal note's forms, longest first. -/
def termMarks : Array String :=
  #[termMark, "on your terminal's colours", "terminal colours", ""]

/-- The units that a name loses one at a time at narrow widths: its words, with a group in
parentheses as one unit. `Dark (16 colours)` is `Dark` and `(16 colours)`. -/
def nameUnits (n : String) : Array String := Id.run do
  let mut out : Array String := #[]
  let mut cur := ""
  let mut depth := 0
  for c in n.toList do
    if c == ' ' && depth == 0 then
      if !cur.isEmpty then out := out.push cur
      cur := ""
    else
      cur := cur.push c
      if c == '(' then depth := depth + 1
      if c == ')' && depth > 0 then depth := depth - 1
  if !cur.isEmpty then out := out.push cur
  return out

/-- The name with its first `k` units (`nameUnits`), and `…` when some were dropped. It is empty
for 0. -/
def nameKept (n : String) (k? : Option Nat) : String :=
  match k? with
  | none => n
  | some k =>
    let us := nameUnits n
    if k ≥ us.size then n else if k == 0 then "" else " ".intercalate (us.extract 0 k).toList ++ "…"

/-- The steps of the toolbar at narrow widths, widest first, for a name of `units` units. -/
def squeezes (units : Nat) : Array Squeeze := Id.run do
  let s1 : Squeeze := { counts := false }
  let s2 := { s1 with mark := 1 }
  let s3 := { s2 with buttons := false }
  let s4 := { s3 with contrast := false }
  let s5 := { s4 with modeLabel := false }
  let s6 := { s5 with mark := 2 }
  let s7 := { s6 with edited := false }
  let mut out : Array Squeeze := #[{}, s1, s2, s3, s4, s5, s6, s7]
  for i in [0:units - min units 1] do
    out := out.push { s7 with nameKeep := some (units - 1 - i) }
  let one := { s7 with nameKeep := some (min units 1) }
  out := out.push { one with mark := 3 }
  out.push { one with mark := 3, nameKeep := some 0 }

/-- A control of the toolbar's text: the Mode switch's two sides, Follow macOS, Contrast. -/
inductive HeaderCtl
  /-- The Mode switch's side for mode `m`. -/
  | mode (m : ThemeMode)
  /-- Follows macOS (only the GUI). -/
  | follow
  /-- The Contrast control: a press shows the other level (`C`). -/
  | contrast
deriving BEq, Repr, Inhabited

/-- The mode the designer shows (`State.themeEdMode`). -/
def shownMode (s : State) : ThemeMode := s.themeEdMode

/-- The cells that a header text takes: its length. In the GUI with pixel chrome, it is at least the
width in the UI font (12 points, semibold for a control). Thus no drawn text runs into the next
item. -/
def partW (s : State) (t : String) (ctl : Bool := false) : Nat :=
  match s.pxGeom with
  | some g =>
    if g.cellW == 0 then t.length else
    max t.length ((s.uiMetrics.widthPt 12 (if ctl then 600 else 400) t * 100 + g.cellW - 1) /
      g.cellW)
  | none => t.length

/-- The text of the toolbar after the buttons at squeeze `q`, in parts. Each part comes with the
control that it is (`none`: text). The parts are these:

* the name and `● edited`;
* the Mode switch `Dark|Light`;
* Follow macOS (`●` when on, in the GUI, which reads the appearance of the system);
* the Contrast control (`◂ Normal ▸`);
* the counts (`fs?`: the failing pairs, `none` when the scenes are measured);
* the terminal note, when some figure is measured with the answered colors of the terminal. -/
def partsAt (s : State) (q : Squeeze) (fs? : Option (Array ThemeCheck.Failure)) :
    Array (String × Option HeaderCtl) :=
  let sp := s.themeSpec
  let edited := s.cur.themeEd.undo.size > 0 || sp.name.endsWith " (edited)"
  let name0 := if sp.name.endsWith " (edited)" then (sp.name.dropEnd 9).toString else sp.name
  let name := nameKept name0 q.nameKeep
  let r? := s.cur.themeEd.recipe?
  let seeds := Seed.all.size
  let overrides := (r?.map fun r => r.overrideCount r.mode).getD 0
  let bad := match fs? with
    | none => "…"
    | some fs => toString fs.size
  let counts := if q.counts then s!"{seeds} seeds · {overrides} overrides · {bad} ✗"
    else s!"{bad} ✗"
  let viaTerm := (renditionTerm s).isSome && (cache? s).any (·.termMeasured)
  let mark := termMarks.getD q.mark ""
  let mark := if viaTerm && !mark.isEmpty then s!" · {mark}" else ""
  let mk := if !edited then "" else if q.edited then " ● edited" else " ●"
  let lead := s!"{name}{mk}"
  let lead := if lead.isEmpty then "" else lead ++ "   "
  let follow := if s.isGui && q.buttons then
    #[(s!"{if s.themeFollow.on then "●" else "○"} Follow macOS", some .follow), ("   ", none)]
    else #[]
  let contrast := if q.contrast then
    #[("Contrast ", none), (s!"◂ {s.contrastNow.label} ▸", some .contrast), ("   ", none)]
    else #[]
  #[(s!"{lead}{if q.modeLabel then "Mode " else ""}", none), ("Dark", some (.mode .dark)),
    ("|", none), ("Light", some (.mode .light)), ("   ", none)] ++ follow ++ contrast ++
  #[(counts ++ mark, none)]

/-- The parts of the toolbar for an imported theme in the preview: its name, its file and what the
import counted. They are made shorter to fit `w` cells: full items of the summary are dropped from
its end, then the file, then the name. The contrast problems are the measured failures `fs?` (the
count that the pills and the Check page show), `…` when the scenes are measured. -/
def importParts (s : State) (w : Nat) (fs? : Option (Array ThemeCheck.Failure)) :
    Array (String × Option HeaderCtl) :=
  match s.cur.themeEd.importing? with
  | none => #[]
  | some v =>
    let r := v.report
    let x := textX (toolsOf false (imp := true))
    let n? := fs?.map (·.size)
    let bad := match n? with | some n => s!"{n} ✗" | none => "✗…"
    -- the summary loses its items from the end, then the file goes, then the name
    let items := ((r.summary n?).splitOn " · ").toArray
    let long := (Array.range items.size).reverse.map fun k =>
      s!"Import \"{r.name}\" ({r.file}): {" · ".intercalate (items.extract 0 (k + 1)).toList}"
    let forms := long ++ #[s!"Import \"{r.name}\": {bad}", s!"Import: {bad}"]
    #[((forms.find? fun t => x + partW s t ≤ w).getD (forms.back?.getD ""), none)]

/-- The width of a toolbar at squeeze `q` (buttons and text). -/
def squeezeW (s : State) (q : Squeeze) (fs? : Option (Array ThemeCheck.Failure)) : Nat :=
  (partsAt s q fs?).foldl (init := textX (toolsOf q.buttons))
    fun a (t, c?) => a + partW s t c?.isSome

/-- The toolbar's squeeze in a row of `w` cells: the first step that fits (`squeezes`), else the
narrowest. -/
def squeezeFor (s : State) (w : Nat) (fs? : Option (Array ThemeCheck.Failure) := failuresNow? s) :
    Squeeze :=
  let sp := s.themeSpec
  let name0 := if sp.name.endsWith " (edited)" then (sp.name.dropEnd 9).toString else sp.name
  let qs := squeezes (nameUnits name0).size
  (qs.find? fun q => squeezeW s q fs? ≤ w).getD (qs.back?.getD {})

/-- The toolbar's buttons in a row of `w` cells: (x offset, label, tool). -/
def tools (s : State) (w : Nat) (fs? : Option (Array ThemeCheck.Failure) := failuresNow? s) :
    Array (Nat × String × Tool) :=
  if importing s then toolsOf false (imp := true) else toolsOf (squeezeFor s w fs?).buttons

/-- The text of the toolbar after the buttons in a row of `w` cells, in parts. This is `partsAt` at
the squeeze that fits (`squeezeFor`), or the `importParts` of an imported theme. -/
def toolbarParts (s : State) (w : Nat)
    (fs? : Option (Array ThemeCheck.Failure) := failuresNow? s) :
    Array (String × Option HeaderCtl) :=
  if importing s then importParts s w fs? else partsAt s (squeezeFor s w fs?) fs?

/-- The toolbar's text after the buttons (`toolbarParts` joined). -/
def toolbarInfo (s : State) (w : Nat)
    (fs? : Option (Array ThemeCheck.Failure) := failuresNow? s) : String :=
  String.join ((toolbarParts s w fs?).toList.map (·.1))

/-- Where the toolbar's text starts in the toolbar row of `w` cells: after the buttons. -/
def infoX (s : State) (w : Nat) (fs? : Option (Array ThemeCheck.Failure) := failuresNow? s) :
    Nat :=
  textX (tools s w fs?)

/-- The toolbar's parts placed in a row of `w` cells: (x offset, width, text, control). -/
def placedParts (s : State) (w : Nat)
    (fs? : Option (Array ThemeCheck.Failure) := failuresNow? s) :
    Array (Nat × Nat × String × Option HeaderCtl) := Id.run do
  let mut x := infoX s w fs?
  let mut out := #[]
  for (t, c?) in toolbarParts s w fs? do
    let n := partW s t c?.isSome
    out := out.push (x, n, t, c?)
    x := x + n
  return out

/-- The toolbar's controls in a row of `w` cells: (x offset, width, control). -/
def headerCtls (s : State) (w : Nat)
    (fs? : Option (Array ThemeCheck.Failure) := failuresNow? s) :
    Array (Nat × Nat × HeaderCtl) :=
  (placedParts s w fs?).filterMap fun (x, n, _, c?) => c?.map fun c => (x, n, c)

/-! ### The filter and the page pills -/

/-- The filter field at the start of the pills row of `w` cells: its width and text. The text is the
typed text after `⌕` (its end when it is long, `▏` when it takes input, and ` ×` clears it). Else it
is the prompt `⌕ filter values  /` (`⌕ /` in a narrow row). -/
def filterField (s : State) (w : Nat) : Nat × String :=
  let te := s.cur.themeEd
  -- in pixels the field draws the search icon and a margin around the text
  let pad := if s.pxGeom.isSome then 2 else 0
  if te.filter.isEmpty && !te.filtering then
    let t := if w ≥ 110 then "⌕ filter values  /" else "⌕ /"
    (partW s t + pad, t)
  else
    let room := if w ≥ 110 then 24 else 14
    let caret := if te.filtering then "▏" else ""
    let clear := if te.filter.isEmpty then "" else " ×"
    let keep := room - min room (2 + caret.length + clear.length)
    let q := te.filter
    let q := if q.length ≤ keep then q else "…" ++ (q.drop (q.length - keep + 1)).toString
    let t := s!"⌕ {q}{caret}{clear}"
    (partW s t + pad, t)

/-- The cells at the end of the filter field where a press clears it (its `×`). -/
def filterClearW (s : State) : Nat := if s.pxGeom.isSome then 4 else 2

/-- The cells of the pills row that the filter field and its gap take. The field is one cell in from
the start of the row, as the first button of the toolbar. -/
def filterSpan (s : State) (w : Nat) : Nat := 1 + (filterField s w).1 + 1

/-- The parts of a pill: its number, its label, `●N` (empty: none changed) and `✗N` or `✗…` (empty:
no problem). `fs?` is the failing pairs, `none` when the scenes are measured. With a filter, the
counts are of the rows that it keeps. -/
def pills.pillParts (s : State) (tb : ThemeSlot.Tab) (full : Bool)
    (fs? : Option (Array ThemeCheck.Failure) := failuresNow? s) :
    Nat × String × String × String :=
  let te := s.cur.themeEd
  let n := pageIndex tb + 1
  let label := if full then tb.label else shortLabel tb
  let changed := (te.lastChanged.filter fun i =>
    (ThemeSlot.all[i]?.any fun sl => sl.tab == tb && slotMatches te.filter sl)).size
  let dot := if changed > 0 then s!"●{changed}" else ""
  let bad := match fs? with
    | none => if tb.isVirtual && tb != ThemeSlot.Tab.check then "" else "✗…"
    | some fs =>
      let fs := fs.filter (failureMatches te.filter)
      let k := if tb == ThemeSlot.Tab.check then fs.size else (failuresOn fs tb).size
      if k > 0 then s!"✗{k}" else ""
  (n, label, dot, bad)

/-- A pill's text: `3 Syntax ●2 ✗1`. -/
def pills.pillText (s : State) (tb : ThemeSlot.Tab) (full : Bool)
    (fs? : Option (Array ThemeCheck.Failure) := failuresNow? s) : String :=
  let (n, label, dot, bad) := pills.pillParts s tb full fs?
  let dot := if dot.isEmpty then "" else " " ++ dot
  let bad := if bad.isEmpty then "" else " " ++ bad
  s!"{n} {label}{dot}{bad}"

/-- The narrow form's one pill: the current page with its number and counts,
` Syntax 3/9 ●2 ✗1 `. -/
def pills.narrowText (s : State) (fs? : Option (Array ThemeCheck.Failure) := failuresNow? s) :
    String :=
  let tb := s.cur.themeEd.page
  let (n, label, dot, bad) := pills.pillParts s tb true fs?
  let dot := if dot.isEmpty then "" else " " ++ dot
  let bad := if bad.isEmpty then "" else " " ++ bad
  s!" {label} {n}/{ThemeSlot.Tab.all.size}{dot}{bad} "

/-- How the page pills fit a row of `w` cells after the filter field:

* `some true`: with full labels (from 94 columns, when they fit);
* `some false`: with short labels;
* `none`: the current page alone between `◂` and `▸` (below 70 columns, or when the short labels
  also do not fit). -/
def pills.form (s : State) (w : Nat)
    (fs? : Option (Array ThemeCheck.Failure) := failuresNow? s) : Option Bool :=
  let room := w - min w (filterSpan s w)
  let len (full : Bool) : Nat :=
    ThemeSlot.Tab.all.foldl (fun a tb => a + partW s (pills.pillText s tb full fs?) + 1) 0
  if w < 70 then none
  else if w ≥ 94 && len true ≤ room + 1 then some true
  else if len false ≤ room + 1 then some false
  else none

/-- The page pills of a row of `w` cells: (x offset, width, page), after the filter field, in the
form that `pills.form` gives. In the narrow form, this is the current page alone between `◂` and
`▸`, which step to the previous and next page. -/
def pills (s : State) (w : Nat)
    (fs? : Option (Array ThemeCheck.Failure) := failuresNow? s) :
    Array (Nat × Nat × ThemeSlot.Tab) := Id.run do
  let te := s.cur.themeEd
  let x0 := filterSpan s w
  let some full := pills.form s w fs? |
    let i := pageIndex te.page
    let n := ThemeSlot.Tab.all.size
    let prev := ThemeSlot.Tab.all.getD ((i + n - 1) % n) .palette
    let next := ThemeSlot.Tab.all.getD ((i + 1) % n) .palette
    let mw := partW s (pills.narrowText s fs?)
    return #[(x0, 1, prev), (x0 + 1, mw, te.page), (x0 + 1 + mw, 1, next)]
  let mut out := #[]
  let mut x := x0
  for tb in ThemeSlot.Tab.all do
    let t := partW s (pills.pillText s tb full fs?)
    out := out.push (x, t, tb)
    x := x + t + 1
  return out

/-- Draws the two header rows. -/
def drawHeader (scr : Screen) (s : State) (rg : Regions) : Screen := Id.run do
  let th := s.theme
  -- the failing pairs once for every count
  let fs? := failuresNow? s
  let mut scr := scr
  let t := rg.toolbar
  if !t.isEmpty then
    scr := scr.fill t.y t.x t.w { ch := ' ', style := th.editor }
    let ts := tools s t.w fs?
    for (x, label, _) in ts do
      scr := scr.putStr t.y (t.x + x) label { th.accent with bg := th.editor.bg, bold := true }
        (t.w - min t.w x)
    let mode := shownMode s
    for (ix, _, txt, c?) in placedParts s t.w fs? do
      let st : Style := match c? with
        | some (.mode m) => if m == mode then th.popupSel else { th.dim with bg := th.editor.bg }
        | some .follow =>
          if s.themeFollow.on then { th.accent with bg := th.editor.bg, bold := true }
          else { th.dim with bg := th.editor.bg }
        | some .contrast => { th.accent with bg := th.editor.bg }
        | none => { th.dim with bg := th.editor.bg }
      scr := scr.putStr t.y (t.x + ix) txt st (t.w - min t.w ix)
  let p := rg.pages
  if !p.isEmpty then
    scr := scr.fill p.y p.x p.w { ch := ' ', style := th.editor }
    let (fw, ft) := filterField s p.w
    let te := s.cur.themeEd
    let fst : Style := if te.filtering then th.popupSel
      else if te.filter.isEmpty then { th.dim with bg := th.editor.bg }
      else { th.accent with bg := th.editor.bg }
    scr := scr.putStr p.y (p.x + 1) ft fst (min fw (p.w - min p.w 1))
    let ps := pills s p.w fs?
    let form := pills.form s p.w fs?
    let cur := s.cur.themeEd.page
    for (x, w, tb) in ps do
      let txt := match form with
        | none =>
          if x == filterSpan s p.w then "◂" else if w == 1 then "▸" else
            pills.narrowText s fs?
        | some full => pills.pillText s tb full fs?
      let st : Style := if tb == cur && (form.isSome || w > 1) then th.popupSel
        else { th.editor with bold := false }
      scr := scr.putStr p.y (p.x + x) txt st (p.w - min p.w x)
  return scr

end ThemeEditor

end Ideil.UI
