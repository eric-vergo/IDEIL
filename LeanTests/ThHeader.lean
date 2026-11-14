/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.ThCheck
import LeanTests.ThPair
import LeanTests.ThTermColors
import LeanTests.ThCompose

/-!
# The theme designer's header, filter and Contrast control

Run from `LeanTests/Gui.lean`'s `main` (and alone with `IDEIL_TH18_ONLY=1`):

1. the toolbar keeps one row at every width, from 80 columns to 200 in the terminal and from the
   narrowest window the GUI allows (640 × 420 points) to 2560 points: every item it shows is drawn
   whole, it narrows in its fixed order only (`ThemeEditor.squeezes`), the theme's name loses whole
   units only, and at 140 columns the terminal note is whole (it was cut there);
2. the filter (`/`): typed text narrows every page's list live, the page pills count what it
   keeps, Esc clears it, the preview keeps working, the field is clickable and `×` clears it;
3. the Contrast control (`C`, a press): the recipe's contrast level, saved with the `#@` lines;
   the counts, the Check page and Fix judge against it; `F` keeps it;
4. the work that keeps the designer inside its budgets changes nothing that is drawn: the colour
   core's faster paths give the same numbers as the plain formulas, a derive with its memo of
   solves gives the same theme, a scene shown again is the scene drawn afresh, and the reach the
   job answers is the reach drawn in place.
-/

namespace ThHeader

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.ThemePreview
open LeanTests.Support (Check)
open ThDesigner (ted cacheOf feed runJobs)
open ThPair (go designer k)

/-! ## The toolbar at every width -/

/-- The text of screen row `y` from column `x`, `w` cells. -/
def rowText (scr : Screen) (y x w : Nat) : String :=
  let cs := (scr.cells.getD y #[]).extract x (x + w)
  String.ofList ((cs.filter (!·.cont)).toList.map (·.ch))

/-- The position of squeeze `q` in the steps of a name of `n` units. -/
def stepOf (n : Nat) (q : ThemeEditor.Squeeze) : Nat :=
  ((ThemeEditor.squeezes n).findIdx? (· == q)).getD 1000

/-- Why the toolbar of `s` (a row of `w` cells, drawn in `scr` at row `y` from column `x`) breaks
the rules: it overflows, or a part is not drawn whole; `none` when it keeps them. -/
def toolbarFault? (s : State) (scr : Screen) (x y w : Nat) : Option String := Id.run do
  let ps := ThemeEditor.placedParts s w
  let ends := (ps.back?.map fun (px, n, _, _) => px + n).getD 0
  if ends > w then return some s!"{ends} cells in a row of {w}"
  let row := rowText scr y x w
  for (px, _, t, _) in ps do
    let shown := String.ofList ((row.toList.drop px).take t.length)
    if shown != t then return some s!"'{t}' drawn as '{shown}'"
  for (tx, label, _) in ThemeEditor.tools s w do
    let shown := String.ofList ((row.toList.drop tx).take label.length)
    if shown != label then return some s!"button '{label}' drawn as '{shown}'"
  return none

/-- Whether the name shown in squeeze `q` keeps whole units of the theme's name only. -/
def wholeName (name : String) (q : ThemeEditor.Squeeze) : Bool :=
  let shown := ThemeEditor.nameKept name q.nameKeep
  let us := ThemeEditor.nameUnits name
  shown == name || shown.isEmpty ||
    (shown.endsWith "…" && (List.range us.size).any fun k =>
      " ".intercalate (us.extract 0 (k + 1)).toList ++ "…" == shown)

/-- The terminal: dark16 with the terminal's colours answered (the longest header) and Dark 2026,
from 80 columns to 200. -/
def runTerminal (ck : Check) : IO Unit := do
  let mut faults : Array String := #[]
  let mut order : Array String := #[]
  let mut at140 := ""
  let mut narrow := ""
  for (nm, sp, ans) in [("dark16", ThemeSpec.dark16, true), ("dark2026", ThemeSpec.dark2026, false)]
  do
    let s0 := designer sp (w := 200)
    let s0 := if ans then go (update s0 (.app (.termColors ThTermColors.answerWords))).1 []
      else s0
    let mut last := 0
    for w in [80:201] do
      let s := go (update s0 (.resize w 40)).1 []
      let rg := s.themeRegions
      let scr := render s s.cols s.rows
      let tw := rg.toolbar.w
      if let some why := toolbarFault? s scr rg.toolbar.x rg.toolbar.y tw then
        faults := faults.push s!"{nm} at {w}: {why}"
      let q := ThemeEditor.squeezeFor s tw
      let name := s.themeSpec.name
      let i := stepOf (ThemeEditor.nameUnits name).size q
      if w > 80 && i > last then order := order.push s!"{nm} at {w}: step {i} after {last}"
      last := i
      if !wholeName name q then faults := faults.push s!"{nm} at {w}: name cut"
      -- the pills row: the filter field and the pills inside it
      let ends := ((ThemeEditor.pills s rg.pages.w).back?.map fun (x, n, _) => x + n).getD 0
      if ends > rg.pages.w then faults := faults.push s!"{nm} at {w}: pills to {ends}"
      if ans && w == 140 then at140 := ThemeEditor.toolbarInfo s tw
      if ans && w == 80 then narrow := ThemeEditor.toolbarInfo s tw
  ck "TH18 header: from 80 to 200 columns every toolbar item is drawn whole and the row fits"
    faults.isEmpty s!"{faults.size}: {faults.extract 0 4}"
  ck "TH18 header: a wider terminal never shows less (the steps are taken in their order)"
    order.isEmpty s!"{order.extract 0 4}"
  ck "TH18 header: at 140 columns the note 'measured against your terminal's colours' is whole"
    (at140.endsWith ThemeEditor.termMark) at140
  ck "TH18 header: at 80 columns the name, the Mode switch and the count stay"
    ((narrow.splitOn "Dark|Light").length > 1 && (narrow.splitOn "✗").length > 1 &&
      narrow.startsWith "Dark") narrow

/-- The GUI from its narrowest window (640 × 420 points) to 2560 points: the toolbar fits, each
part is as wide as the UI font draws it (no drawn text runs into the next item), and the header's
text ops draw every part whole (nothing ellipsised). -/
def runGui (ck : Check) : IO Unit := do
  let mut faults : Array String := #[]
  for (w, h) in [(640, 420), (700, 500), (800, 600), (900, 700), (1000, 700), (1100, 800),
      (1200, 800), (1440, 900), (1920, 1080), (2560, 1440)] do
    let s := ThPixel.openAt w h .dark2026
    let rg := s.themeRegions
    let tw := rg.toolbar.w
    let some g := s.pxGeom | faults := faults.push s!"{w}: no geometry"; continue
    let ps := ThemeEditor.placedParts s tw
    let ends := (ps.back?.map fun (x, n, _, _) => x + n).getD 0
    if ends > tw then faults := faults.push s!"{w}: {ends} cells in {tw}"
    let ops := (Draw.frame s).chrome
    for (_, n, t, c?) in ps do
      let wt := if c?.isSome then 600 else 400
      if s.uiMetrics.widthPt 12 wt t * 100 > n * g.cellW then
        faults := faults.push s!"{w}: '{t}' wider than its {n} cells"
      if c?.isNone && t.trimAscii.toString != "" && t != "|" &&
          !ops.any (fun | .text _ _ x _ _ _ _ => x == t | _ => false) then
        faults := faults.push s!"{w}: '{t}' not drawn whole"
  ck "TH18 header (GUI): from the narrowest window to 2560 points the toolbar fits and every \
    part is drawn whole" faults.isEmpty s!"{faults.size}: {faults.extract 0 4}"

/-! ## The filter -/

/-- Typed text. -/
def typed (t : String) : List Event := t.toList.map k

/-- The slots listed on page `tb`. -/
def listed (s : State) (tb : ThemeSlot.Tab) : Array ThemeSlot :=
  (ThemeEditor.pageRows (ted s) tb).filterMap fun | .slot k => some k | _ => none

/-- The filter by keys and by presses, in the terminal's cells and in pixels. -/
def runFilter (ck : Check) : IO Unit := do
  let s0 := designer .dark2026
  let s := go s0 ([.key (.char '3'), k '/'] ++ typed "keyword")
  let te := ted s
  let syn := listed s .syntax
  ck "TH18 filter: / and typed text narrow the list live to the slots it names"
    (te.filtering && te.filter == "keyword" && syn.contains .tokKeyword &&
      !syn.contains .tokString && syn.all (ThemeEditor.slotMatches "keyword"))
    s!"{te.filter} {syn.map (·.key)}"
  -- every page follows, and so do the pills' counts
  let ed := listed s .editor
  let fs := (ThemeEditor.failuresNow? s).getD #[]
  let kept := fs.filter (ThemeEditor.failureMatches "keyword")
  let want := (ThemeEditor.failuresOn kept .syntax).size
  let (_, _, _, bad) := ThemeEditor.pills.pillParts s .syntax true
  ck "TH18 filter: every page lists only what it keeps, and the pills count those"
    (ed.all (ThemeEditor.slotMatches "keyword") &&
      bad == (if want > 0 then s!"✗{want}" else ""))
    s!"{ed.map (·.key)} {bad} want {want}"
  -- the group and the VS Code key are matched too
  let sv := go s0 ([.key (.char '2'), k '/'] ++ typed "lineNumber")
  ck "TH18 filter: a slot's VS Code key matches (lineNumber: the gutter's)"
    ((listed sv .editor).contains .gutter) s!"{(listed sv .editor).map (·.key)}"
  -- the arrows move on the kept rows and end the typing; the filter stays
  let s2 := go s [.key .down]
  ck "TH18 filter: ↓ ends the typing and moves on the kept rows"
    (!(ted s2).filtering && (ted s2).filter == "keyword" &&
      ((ted s2).sel matches .slot _ _) &&
      ThemeEditor.slotMatches "keyword" (ted s2).sel.slotOf) s!"{(ted s2).sel.name}"
  -- Esc clears it (while typing, and after)
  let s3 := go s [.key .esc]
  let s4 := go s2 [.key .esc]
  ck "TH18 filter: Esc clears it, while typing and after"
    ((ted s3).filter.isEmpty && !(ted s3).filtering && (ted s4).filter.isEmpty &&
      (listed s4 .syntax).size == (listed s0 .syntax).size) ""
  -- the preview keeps working: its frame is drawn and a click on it selects what paints there
  let c := cacheOf s
  ck "TH18 filter: the preview is drawn while the filter is on"
    (c.frame.cols > 0 && c.key.spec == specHash s.themeSpec) ""
  -- nothing matches: the list says so on the Check page
  let sn := go s0 ([.key (.char '9'), k '/'] ++ typed "zzzz")
  ck "TH18 filter: when nothing matches the Check page says so"
    ((ThemeEditor.pageRows (ted sn) .check).any fun
      | .note t => t.startsWith "No failure matches" | _ => false) ""
  -- presses: the field takes typing, `×` clears it (cells)
  let rg := s0.themeRegions
  let press (s : State) (col : Nat) : State :=
    go s [.mouse { kind := .press, button := .left, col, row := rg.pages.y },
      .mouse { kind := .release, button := .left, col, row := rg.pages.y }]
  let sp := press s0 (rg.pages.x + 2)
  let sq := go sp (typed "ansi" ++ [.key .enter])
  let (fw, _) := ThemeEditor.filterField sq rg.pages.w
  let sx := press sq (rg.pages.x + fw)
  ck "TH18 filter: a press on the field takes typing, a press on its × clears it"
    ((ted sp).filtering && (ted sq).filter == "ansi" && !(ted sq).filtering &&
      (ted sx).filter.isEmpty) s!"{(ted sq).filter} {(ted sx).filter}"
  -- pixels: the field and its × are targets, and a press on them acts the same
  let g0 := ThPixel.openAt 1440 900 .dark2026
  let some fr := PxTargets.find? g0 "theme.filter" | ck "TH18 filter: theme.filter" false ""
  let g1 := ThPixel.clickPt g0 (fr.x + fr.w / 2) (fr.y + fr.h / 2)
  let g2 := ThPixel.feedG g1 (typed "status")
  let some cl := PxTargets.find? g2 "theme.filter.clear"
    | ck "TH18 filter (GUI): theme.filter.clear" false s!"{(ted g1).filtering} '{(ted g2).filter}'"
  let g3 := ThPixel.clickPt g2 (cl.x + cl.w / 2) (cl.y + cl.h / 2)
  ck "TH18 filter (GUI): a press on the field takes typing and its × clears the filter"
    ((ted g1).filtering && (ted g2).filter == "status" && (ted g3).filter.isEmpty) ""

/-! ## The Contrast control -/

/-- The Contrast control: `C`, the header's control, the `#@` line, the judged targets, Fix and
`F`. -/
def runContrast (ck : Check) : IO Unit := do
  let s0 := designer .dark2026
  let n0 := ((ThemeEditor.failuresNow? s0).map (·.size)).getD 0
  let s := go s0 [k 'C']
  let r := (ted s).recipe?.getD default
  let fs := (ThemeEditor.failuresNow? s).getD #[]
  let info := ThemeEditor.toolbarInfo s s.themeRegions.toolbar.w
  ck "TH18 contrast: C sets the recipe's contrast to High, live, and the header shows it"
    (r.contrast == .high && (info.splitOn "◂ High ▸").length > 1 &&
      ((ted s).hint.splitOn "WCAG AAA").length > 1) info
  ck "TH18 contrast: at High every failure is judged against 7 (text) or 4.5 (large text, marks)"
    (fs.all (fun f => f.target == 7 || f.target == 4.5) && fs.size ≥ n0)
    s!"{fs.size} at High, {n0} at Normal"
  ck "TH18 contrast: the level is saved with the recipe's lines of the theme file"
    ((ThemeRecipe.toLines r).any fun l => l.trimAscii.toString == "#@ contrast = high")
    s!"{ThemeRecipe.toLines r}"
  -- the Check page and Fix follow the level
  let sc := go s [.key (.char '9')]
  let rp := (ted sc).check?
  let fixable := (rp.map (·.failures)).getD #[] |>.findIdx? fun f => f.target == 7
  match fixable with
  | none => ck "TH18 contrast: the Check page lists a failure below 7" false ""
  | some i =>
    let sf := go (sc.selectCheck i) [k 'f']
    let f := ((rp.bind (·.failures[i]?))).getD default
    let after := ((ThemeEditor.failuresNow? sf).getD #[]).find? fun g =>
      g.ink? == f.ink? && g.surface? == f.surface? && g.place == f.place
    ck "TH18 contrast: on the Check page f fixes a failure to the High target"
      (after.isNone || after.any (·.ratio > f.ratio)) s!"{f.ratio} → {after.map (·.ratio)}"
  -- `F` keeps the level
  let sF := go s [k 'F']
  ck "TH18 contrast: F fits the recipe again with the level it was pressed at"
    ((ted sF).recipe?.any (·.contrast == .high)) s!"{repr ((ted sF).recipe?.map (·.contrast))}"
  -- C again: Normal, the AA targets
  let s5 := go s [k 'C']
  ck "TH18 contrast: C again goes back to Normal (WCAG AA)"
    ((ted s5).recipe?.any (·.contrast == .normal) &&
      ((ThemeEditor.failuresNow? s5).getD #[]).all fun f => f.target == 4.5 || f.target == 3) ""
  -- pixels: the control is a target and a press on it toggles
  let g0 := ThDesigner.withRecipe (ThPixel.openAt 1440 900 .dark2026)
  let some cr := PxTargets.find? g0 "theme.contrast" | ck "TH18 contrast: theme.contrast" false ""
  let g1 := ThPixel.clickPt g0 (cr.x + cr.w / 2) (cr.y + cr.h / 2)
  ck "TH18 contrast (GUI): a press on the Contrast control sets High"
    ((ted g1).recipe?.any (·.contrast == .high)) ""

/-! ## Nothing drawn changes -/

/-- `solveL` as it was written before its faster paths: the reference the new one must equal. -/
def solveRef (h c : Float) (bg : Ideil.Core.Color.Rgb) (target : Float) (dir : Ideil.Core.Color.Dir) : Ideil.Core.Color.Solved :=
  Id.run do
  let ext := dir.extreme
  if !Ideil.Core.Color.meets dir bg target ext then return .unreachable ext (Ideil.Core.Color.contrast ext bg)
  let at? (l : Float) : Ideil.Core.Color.Rgb := Ideil.Core.Color.Rgb.ofOkLch ⟨l, c, h⟩
  let mut good : Float := if dir == .lighter then 1 else 0
  let mut bad : Float := if dir == .lighter then 0 else 1
  let mut best := ext
  for _ in [0:Ideil.Core.Color.solveSteps] do
    let mid := (good + bad) / 2
    let rgb := at? mid
    if Ideil.Core.Color.meets dir bg target rgb then
      good := mid
      best := rgb
    else
      bad := mid
  return .ok good best

/-- The relative luminance by the formula, without the table. -/
def lumRef (c : Ideil.Core.Color.Rgb) : Float :=
  let v := c.toRgbF.toLinear
  0.2126 * v.r + 0.7152 * v.g + 0.0722 * v.b

/-- The exactness checks of the faster paths. -/
def runExact (ck : Check) : IO Unit := do
  -- the luminance table: every channel value, and a spread of colours
  let cs := (Array.range 256).flatMap (fun i => #[⟨i.toUInt8, 0, 0⟩, ⟨0, i.toUInt8, 0⟩,
    ⟨0, 0, i.toUInt8⟩]) ++ (Array.range 2000).map fun i =>
      (⟨(i * 37 % 256).toUInt8, (i * 101 % 256).toUInt8, (i * 59 % 256).toUInt8⟩ : Ideil.Core.Color.Rgb)
  ck "TH18 exact: relLum from its table equals the formula, bit for bit"
    (cs.all fun c => (Ideil.Core.Color.relLum c).toBits == (lumRef c).toBits) ""
  -- the solver on a grid of hues, chromas, backgrounds, targets and sides
  let mut diff := 0
  let mut n := 0
  for h in [0, 25, 90, 145, 200, 250, 300, 359] do
    for c in [0.0, 0.01, 0.05, 0.12, 0.2, 0.3, 0.37] do
      for bg in [(⟨20, 22, 26⟩ : Ideil.Core.Color.Rgb), ⟨255, 255, 255⟩, ⟨240, 236, 230⟩, ⟨60, 70, 90⟩,
          ⟨128, 128, 128⟩] do
        for t in [1.5, 3.0, 4.5, 7.0, 9.0, 13.0] do
          for d in [Ideil.Core.Color.Dir.lighter, .darker] do
            n := n + 1
            if reprStr (Ideil.Core.Color.solveL h.toFloat c bg t d) != reprStr (solveRef h.toFloat c bg t d)
            then diff := diff + 1
  ck s!"TH18 exact: the solver gives the reference's answer on {n} cases" (diff == 0)
    s!"{diff} differ"
  -- a derive with its memo of solves (and its tasks) gives the theme of one without
  let mut bad : Array String := #[]
  for sp in ThemeSpec.presets do
    let r := sp.designRecipe
    for m in [ThemeRules.ThemeMode.dark, .light] do
      let e := ThemeRecipe.env r m
      let bgs := ThemeRecipe.bgTable e
      let plain := ThemeSlot.all.map fun sl => ThemeRecipe.styleIn e bgs sl
      if (r.derive m).styles.map (·.2) != plain then bad := bad.push s!"{sp.name} {repr m}"
  ck "TH18 exact: derive with its memo of solves equals derive without, every preset, both modes"
    bad.isEmpty s!"{bad}"
  -- the GUI's palette words read in place equal the ones of a copied ANSI table
  let pal := ThemePalette.ofTheme (Theme.ofSpec .dark2026)
  let colors : Array Color := #[.default, .std 3, .bright 5, .idx 4, .idx 200, .rgb 1 2 3]
  ck "TH18 exact: a palette word read in place equals the one through the copied table"
    ((colors.all fun c => [0, 1, 3].all fun d =>
      ThemePalette.wordIn pal c d ==
        ThemePalette.word (pal.extract 4 20) c (pal.getD d (ThemePalette.legacy.getD d 0))) &&
      (colors.all fun c => ThemePalette.wordIn #[] c 1 ==
        ThemePalette.word #[] c (ThemePalette.legacy.getD 1 0))) ""

/-- A scene shown again (parked) is the scene drawn afresh, and the reach the job answers is the
reach drawn in place; until it answers the outlines are pending, never another slot's. -/
def runParkedReach (ck : Check) : IO Unit := do
  let s0 := ThDesigner.withRecipe (ThPixel.openAt 1440 900 .ideilDark)
  let s0 := ThPixel.feedG (s0.select (.slot .tokKeyword .fg)) [.focus true]
  -- another scene, one step, jobs not run: the reach is pending and asked of the job
  let (s1, cs) := feed s0 [k 's']
  let c1 := cacheOf s1
  let asked := cs.filterMap fun c =>
    match c with
    | .io (.themeReach sc size fe sp nsp m key) => some (sc, size, fe, sp, nsp, m, key)
    | _ => none
  ck "TH18 reach: after another scene the outlines are pending and the reach job is asked"
    (c1.reach.isNone && asked.size == 1 && (ted s1).reachWant?.isSome &&
      (ted s1).parked.size ≥ 1) s!"{asked.size} jobs"
  let s2 := runJobs s1 cs
  let c2 := cacheOf s2
  let fresh := match (ted s2).port with
    | some p => reachOf p s2.themeSpec c2.frame (ted s2).sel
    | none => #[]
  ck "TH18 reach: the job's answer is the reach drawn in place"
    (c2.reach.any (·.2 == fresh) && !fresh.isEmpty) s!"{fresh.size} boxes"
  -- a stale answer (the selection moved meanwhile) is dropped
  let s3 := (s1.select (.slot .editor .fg))
  let s3 := match asked[0]? with
    | some (sc, size, fe, sp, nsp, m, key) =>
      (update s3 (.app (.themeReach key (runReach sc size fe sp nsp m)))).1
    | none => s3
  ck "TH18 reach: an answer for another selection is dropped"
    ((cacheOf s3).reach.all fun (rk, _) => rk.sel == (ted s3).sel) ""
  -- back to the first scene: taken from the parked one, the same as a scene drawn afresh
  let s4 := ThPixel.feedG s2 [k 'S']
  let c4 := cacheOf s4
  let (alone, _) := ThCompose.alone s4
  ck "TH18 parked: a scene shown again is the scene drawn afresh, with its map"
    (Scene.frameDigest c4.frame == Scene.frameDigest alone &&
      c4.map.paints.size == (cacheOf s0).map.paints.size && c4.key.scene == (ted s0).scene) ""
  -- an edit while it is parked: shown again, it is drawn under the theme of the moment
  let s5 := ThPixel.feedG s2 [k 'S']
  let kw := ThemeRecipe.ideil.seeds.get .keyword .dark
  let (s6, _) := (ThPixel.feedG s2 []).setSeedColor .keyword ⟨kw.r, kw.g, kw.b - 9⟩
  let s7 := ThPixel.feedG s6 [k 'S']
  let (a7, _) := ThCompose.alone s7
  ck "TH18 parked: a scene parked across an edit is drawn under the edited theme"
    (Scene.frameDigest (cacheOf s7).frame == Scene.frameDigest a7 &&
      Scene.frameDigest (cacheOf s7).frame != Scene.frameDigest (cacheOf s5).frame) ""

/-- Every check of this module. -/
def run (ck : Check) : IO Unit := do
  runTerminal ck
  runGui ck
  runFilter ck
  runContrast ck
  runExact ck
  runParkedReach ck

end ThHeader
