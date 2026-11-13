/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Card

/-!
# The theme designer's header

Two rows. The toolbar: Undo, Redo, Cancel, Save, the theme's name with `● edited`, its mode, and
"N seeds · N overrides · N ✗"; below 100 columns Undo, Redo and Cancel go (their keys `z`, `Z`
stay) and the counts shorten. The page pills: `1 Palette` … `9 Check`, each with `●N` (slots the
last edit changed on that page) and `✗N` (contrast problems on that page; `…` while the scenes are
measured): full labels from 94 columns, short ones from 70, and `◂ Syntax 3/9 ▸` below.
-/

namespace Ideil.UI

namespace ThemeEditor

open Ideil.Core Ideil.Term ThemePreview ThemeRules

/-- What a toolbar button does. -/
inductive Tool
  /-- Undo the last edit. -/
  | undo
  /-- Redo the last undone edit. -/
  | redo
  /-- Restore the theme the designer opened with. -/
  | cancel
  /-- Save the theme file. -/
  | save
deriving BEq, Repr, Inhabited

/-- The toolbar's buttons that fit a row of `w` cells: (x offset, label, tool). -/
def tools (w : Nat) : Array (Nat × String × Tool) :=
  if w ≥ 100 then #[(1, "[Undo]", .undo), (8, "[Redo]", .redo), (15, "[Cancel]", .cancel),
    (24, "[Save]", .save)]
  else #[(1, "[Save]", .save)]

/-- A pill's parts: its number, its label, `●N` (empty: none changed) and `✗N` or `✗…` (empty:
no problem); `fs?` the failing pairs, `none` while the scenes are measured. -/
def pills.pillParts (s : State) (tb : ThemeSlot.Tab) (full : Bool)
    (fs? : Option (Array (Paint.Pair × Float)) := (cache? s).bind failures) :
    Nat × String × String × String :=
  let n := pageIndex tb + 1
  let label := if full then tb.label else shortLabel tb
  let changed := (s.cur.themeEd.lastChanged.filter fun i =>
    (ThemeSlot.all[i]?.map (·.tab)) == some tb).size
  let dot := if changed > 0 then s!"●{changed}" else ""
  let bad := match fs? with
    | none => if tb.isVirtual && tb != ThemeSlot.Tab.check then "" else "✗…"
    | some fs =>
      let k := if tb == ThemeSlot.Tab.check then fs.size else (failuresOn fs tb).size
      if k > 0 then s!"✗{k}" else ""
  (n, label, dot, bad)

/-- A pill's text: `3 Syntax ●2 ✗1`. -/
def pills.pillText (s : State) (tb : ThemeSlot.Tab) (full : Bool)
    (fs? : Option (Array (Paint.Pair × Float)) := (cache? s).bind failures) : String :=
  let (n, label, dot, bad) := pills.pillParts s tb full fs?
  let dot := if dot.isEmpty then "" else " " ++ dot
  let bad := if bad.isEmpty then "" else " " ++ bad
  s!"{n} {label}{dot}{bad}"

/-- How the page pills fit a row of `w` cells with their counts: `some true` with full labels
(from 94 columns, when they fit), `some false` with short ones, `none` the current page alone
between `◂` and `▸` (below 70 columns, or when the short labels do not fit either). -/
def pills.form (s : State) (w : Nat)
    (fs? : Option (Array (Paint.Pair × Float)) := (cache? s).bind failures) : Option Bool :=
  let len (full : Bool) : Nat :=
    ThemeSlot.Tab.all.foldl (fun a tb => a + (pills.pillText s tb full fs?).length + 1) 0
  if w < 70 then none
  else if w ≥ 94 && len true ≤ w + 1 then some true
  else if len false ≤ w + 1 then some false
  else none

/-- The page pills of a row of `w` cells: (x offset, width, page), in the form `pills.form` gives;
in the narrow form the current page alone between `◂` and `▸`, which step to the previous and
next page. -/
def pills (s : State) (w : Nat)
    (fs? : Option (Array (Paint.Pair × Float)) := (cache? s).bind failures) :
    Array (Nat × Nat × ThemeSlot.Tab) := Id.run do
  let te := s.cur.themeEd
  let some full := pills.form s w fs? |
    let i := pageIndex te.page
    let n := ThemeSlot.Tab.all.size
    let prev := ThemeSlot.Tab.all.getD ((i + n - 1) % n) .palette
    let next := ThemeSlot.Tab.all.getD ((i + 1) % n) .palette
    let mid := s!" {te.page.label} {i + 1}/{n} "
    return #[(0, 1, prev), (1, mid.length, te.page), (1 + mid.length, 1, next)]
  let mut out := #[]
  let mut x := 0
  for tb in ThemeSlot.Tab.all do
    let t := pills.pillText s tb full fs?
    out := out.push (x, t.length, tb)
    x := x + t.length + 1
  return out

/-- The toolbar's text after the buttons: name, `● edited`, mode and counts (`fs?`: the failing
pairs, `none` while the scenes are measured), then `termMark` when some figure is measured with
the terminal's answered colours. -/
def toolbarInfo (s : State) (w : Nat)
    (fs? : Option (Array (Paint.Pair × Float)) := (cache? s).bind failures) : String :=
  let sp := s.themeSpec
  let edited := s.cur.themeEd.undo.size > 0 || sp.name.endsWith " (edited)"
  let name := if sp.name.endsWith " (edited)" then (sp.name.dropEnd 9).toString else sp.name
  let mode := if modeOf sp == .light then "Light" else "Dark"
  let r? := s.cur.themeEd.recipe?
  let seeds := Seed.all.size
  let overrides := (r?.map fun r => r.overrideCount r.mode).getD 0
  let bad := match fs? with
    | none => "…"
    | some fs => toString fs.size
  let counts := if w ≥ 100 then s!"{seeds} seeds · {overrides} overrides · {bad} ✗" else s!"{bad} ✗"
  let viaTerm := (renditionTerm s).isSome && (cache? s).any (·.termMeasured)
  s!"{name}{if edited then " ● edited" else ""}   Mode {mode}   {counts}" ++
    (if viaTerm then s!" · {termMark}" else "")

/-- Draw the two header rows. -/
def drawHeader (scr : Screen) (s : State) (rg : Regions) : Screen := Id.run do
  let th := s.theme
  -- the failing pairs once for every count
  let fs? := (cache? s).bind failures
  let mut scr := scr
  let t := rg.toolbar
  if !t.isEmpty then
    scr := scr.fill t.y t.x t.w { ch := ' ', style := th.editor }
    let ts := tools t.w
    for (x, label, _) in ts do
      scr := scr.putStr t.y (t.x + x) label { th.accent with bg := th.editor.bg, bold := true }
        (t.w - min t.w x)
    let ix := ((ts.back?.map fun (x, l, _) => x + l.length + 2)).getD 1
    scr := scr.putStr t.y (t.x + ix) (toolbarInfo s t.w fs?) { th.dim with bg := th.editor.bg }
      (t.w - min t.w ix)
  let p := rg.pages
  if !p.isEmpty then
    scr := scr.fill p.y p.x p.w { ch := ' ', style := th.editor }
    let ps := pills s p.w fs?
    let form := pills.form s p.w fs?
    let cur := s.cur.themeEd.page
    for (x, w, tb) in ps do
      let txt := match form with
        | none =>
          if x == 0 then "◂" else if w == 1 then "▸" else
            s!" {tb.label} {pageIndex tb + 1}/{ThemeSlot.Tab.all.size} "
        | some full => pills.pillText s tb full fs?
      let st : Style := if tb == cur && (form.isSome || w > 1) then th.popupSel
        else { th.editor with bold := false }
      scr := scr.putStr p.y (p.x + x) txt st (p.w - min p.w x)
  return scr

end ThemeEditor

end Ideil.UI
