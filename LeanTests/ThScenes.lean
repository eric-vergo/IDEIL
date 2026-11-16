/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# The theme designer's sample scenes

Run from `LeanTests/Gui.lean`'s `main`. Checks of `Ideil.UI.Scene`:

1. determinism: every scene built twice gives equal frames (`frameDigest` and `sameFrame`) at the
   reference size in the GUI (composed with `PxFrame.screen`) and in the terminal;
2. the reference size: the preview rectangle at 1440 × 900, its host cell rectangle, and every
   scene's grid inside that rectangle;
3. the workbench at the GUI reference size shows the explorer, the editor, the infoview, the
   problems panel and the status bar; one point under its minimum width the panel runs past the
   window's right edge while the explorer stays (the point layout hides nothing for lack of room);
4. every scene's minimum sizes, per axis and front end: it fits there and not one point (cell)
   below;
5. re-theming: `themed` alone gives the frame that `themed` followed by `prepareFrame` gives, for
   every scene, several presets and both front ends; and a theme changes the frame;
6. the terminal scene's cells carry all 16 standard and bright foregrounds, in both front ends;
7. every scene renders at 80 × 24 cells and gives an 80 × 24 frame;
8. imports: the closure of `Ideil.UI.Scene.Id` and of `Ideil.UI.ColorPicker` holds no
   `Ideil.UI.State` module, and no scene module reaches IDEiL's IO layers or calls `IO`;
9. `notDrawn` are the slots `ThemeSlot.drawnIn` leaves out, by position in `ThemeSlot.all`;
10. the region table names the most specific region at a point.
-/

namespace ThScenes

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.Scene
open LeanTests.Support (Check)

/-- The GUI's default window at the reference size's cell metrics. -/
def geom : PxGeom := defaultGeom 1440 900

/-- The UI metrics the GUI scenes are built with (codicons on, as in the app). -/
def metrics : UiMetrics := { icons := true }

/-- A scene's frame as the front end draws it: composed in the GUI, the cells in the terminal. -/
def frameOf (s : State) : Screen :=
  let scr := render s s.cols s.rows
  if s.pxGeom.isSome then PxFrame.screen s scr else scr

/-- Both reference sizes with their UI metrics. -/
def refs : Array (String × UiMetrics × Size) :=
  #[("gui", metrics, refSize (some geom)), ("terminal", {}, refSize none)]

/-- The import closure of module `m`, read from the sources under the working directory. -/
partial def closure (m : String) : IO (Array String) := do
  let rec go (todo : List String) (seen : Array String) : IO (Array String) := do
    match todo with
    | [] => return seen
    | x :: rest =>
      if seen.contains x then go rest seen else
      let path := System.FilePath.mk (x.replace "." "/" ++ ".lean")
      let deps ← if ← path.pathExists then
          pure ((← IO.FS.readFile path).splitOn "\n" |>.filterMap fun l =>
            if l.startsWith "import " then some (l.drop 7).trimAscii.toString else none)
        else pure []
      go (deps ++ rest) (seen.push x)
  go [m] #[]

/-- The foreground ANSI colours of a frame's cells (`std n` as `n`, `bright n` as `8 + n`). -/
def ansiFgs (scr : Screen) : Array Nat := Id.run do
  let mut out : Array Nat := #[]
  for row in scr.cells do
    for c in row do
      let k := match c.style.fg with | .std n => some n | .bright n => some (8 + n) | _ => none
      if let some k := k then if !out.contains k then out := out.push k
  return out

/-- Run the checks. -/
def run (ck : Check) : IO Unit := do
  -- 1. determinism
  for (fe, m, sz) in refs do
    for sc in Scene.all do
      let a := frameOf (sc.build m sz)
      let b := frameOf (sc.build m sz)
      ck s!"TH13: {sc.id.key} builds twice to the same frame ({fe})"
        (frameDigest a == frameDigest b && sameFrame a b) s!"{frameDigest a} {frameDigest b}"
  -- 2. the reference size, the host cell rectangle and the scene grids
  let r := refPreview geom
  ck "TH13: the GUI preview at 1440 × 900 is 887 × 648 points at (544, 101)"
    (r.x == 544 && r.y == 101 && r.w == 887 && r.h == 648) s!"{repr r}"
  let host := hostCells geom r
  ck "TH13: the preview covers a host cell rectangle of 122 × 36 cells" (host == (122, 36))
    s!"{host}"
  ck "TH13: the reference sizes are the preview's points and 96 × 28 cells"
    (refSize (some geom) == .px { geom with winW := 887, winH := 648 } &&
      refSize none == .cells 96 28) ""
  let grids := Scene.all.map fun sc => (sc.id.key, sceneGrid sc.id metrics (refSize (some geom)))
  ck "TH13: every scene's grid at the GUI reference size fits in the host cell rectangle"
    (grids.all fun (_, (c, r)) => c ≤ host.1 && r ≤ host.2) s!"{grids}"
  ck "TH13: the workbench's scene grid at the GUI reference size is 114 × 32"
    (sceneGrid .workbench metrics (refSize (some geom)) == (114, 32)) s!"{grids}"
  -- 3. the workbench's regions, and just under its minimum width
  let wb := get .workbench
  let rs := wb.regions metrics (refSize (some geom))
  let shown (n : String) := rs.any fun (b, n') => n' == n && !b.isEmpty && b.inside 887 648
  ck "TH13: the workbench at the GUI reference size shows explorer, editor, infoview, problems \
      and status bar"
    (["explorer", "editor", "infoview", "problems", "status bar"].all shown)
    s!"{rs.map (·.2) |>.filter (!·.startsWith "editor, ")}"
  let under := wb.regions metrics (.px (defaultGeom (wb.minPt.1 - 1) 900))
  let box? (n : String) := (under.find? (·.2 == n)).map (·.1)
  ck "TH13: one point under the workbench's minimum width the explorer stays and the problems \
      panel runs past the window's right edge"
    ((box? "explorer").any (!·.isEmpty) &&
      (box? "problems").any fun b => b.x + b.w > wb.minPt.1 - 1) s!"{repr (box? "problems")}"
  -- 4. the minimum sizes, per axis
  for sc in Scene.all do
    let (w, h) := sc.minPt
    let px (x y : Nat) : Size := .px (defaultGeom x y)
    ck s!"TH13: {sc.id.key} fits from {w} × 900 and {1440} × {h} points, not one point under"
      (sc.fits metrics (px w 900) && !sc.fits metrics (px (w - 1) 900) &&
        sc.fits metrics (px 1440 h) && !sc.fits metrics (px 1440 (h - 1)) &&
        sc.fits metrics (px 1440 900)) ""
    let (c, r) := sc.minCells
    ck s!"TH13: {sc.id.key} fits from {c} × 36 and 136 × {r} cells, not one cell under"
      (sc.fits {} (.cells c 36) && !sc.fits {} (.cells (c - 1) 36) &&
        sc.fits {} (.cells 136 r) && !sc.fits {} (.cells 136 (r - 1))) ""
  -- 5. re-theming a prepared scene
  let presets : Array (ThemeSpec × Ansi.Caps) :=
    #[(.dark2026, {}), (.light2026, {}), (.darkPlusGui, {}), (.dark16, { colors := 16 }),
      (.darkPlus, { truecolor := false, colors := 256 })]
  for (fe, m, sz) in refs do
    for sc in Scene.all do
      let st := sc.build m sz
      let ok := presets.all fun (sp, caps) =>
        let t := themed st sp caps
        sameFrame (frameOf t) (frameOf t.prepareFrame)
      ck s!"TH13: {sc.id.key}: setTheme alone gives the frame of setTheme and prepareFrame ({fe})"
        ok ""
    let st := (get .workbench).build m sz
    ck s!"TH13: a theme changes the workbench's frame ({fe})"
      (!sameFrame (frameOf (themed st .dark2026 {})) (frameOf (themed st .light2026 {}))) ""
  -- 6. the terminal scene's sixteen colours
  for (fe, m, sz) in refs do
    let s := (get .terminal).build m sz
    let fgs := ansiFgs (render s s.cols s.rows)
    ck s!"TH13: the terminal scene's cells carry the 16 standard and bright foregrounds ({fe})"
      ((List.range 16).all fgs.contains) s!"{fgs.qsort (· < ·)}"
  -- 7. every scene at 80 × 24
  for sc in Scene.all do
    let s := sc.build {} (.cells 80 24)
    let scr := render s s.cols s.rows
    ck s!"TH13: {sc.id.key} renders at 80 × 24" (scr.cols == 80 && scr.rows == 24 &&
      scr.cells.size == 24 && scr.cells.all (·.size == 80)) s!"{scr.cols}×{scr.rows}"
  -- 8. imports
  let idC ← closure "Ideil.UI.Scene.Id"
  let cpC ← closure "Ideil.UI.ColorPicker"
  let isState (x : String) := x == "Ideil.UI.State" || x.startsWith "Ideil.UI.State."
  ck "TH13: the import closures of Scene.Id and ColorPicker hold no Ideil.UI.State module"
    (!(idC ++ cpC).any isState && idC.contains "Ideil.Term.Screen")
    s!"{(idC ++ cpC).filter isState}"
  let scC ← closure "Ideil.UI.Scene"
  let io (x : String) := ["Ideil.Rt.", "Ideil.Kernel.", "Ideil.Engine", "Ideil.Project.", "Lean.",
    "Lake"].any (fun (p : String) => x.startsWith p) || x == "Lean"
  ck "TH13: the scene library's import closure reaches no IO layer" (!scC.any io)
    s!"{scC.filter io}"
  let sceneFiles := (scC.filter (·.startsWith "Ideil.UI.Scene")).map fun x =>
    System.FilePath.mk (x.replace "." "/" ++ ".lean")
  let mut ioUse : Array String := #[]
  for f in sceneFiles do
    let src ← IO.FS.readFile f
    if (src.splitOn ": IO").length > 1 || (src.splitOn "IO.").length > 1 then
      ioUse := ioUse.push f.toString
  ck "TH13: no scene module uses IO" (ioUse.isEmpty && sceneFiles.size == 13) s!"{ioUse}"
  -- 9. the slots not drawn, by position
  for fe in ThemeSlot.FrontEnd.all do
    let nd := notDrawn fe
    ck s!"TH13: notDrawn {repr fe} are the slots drawnIn leaves out, by position"
      ((List.range ThemeSlot.all.size).all fun i =>
        nd.contains i == !(ThemeSlot.all[i]!).drawnIn fe) s!"{nd.size}"
  -- 10. the most specific region at a point
  let wbS := wb.build metrics (refSize (some geom))
  let wbRs := regionsOf wbS
  let line1 := (wbRs.find? (·.2 == "editor, line 1")).map (·.1)
  ck "TH13: a point on the workbench's first text line is named by that line, not the editor"
    (line1.any fun b => regionAt? wbRs (b.x + 1) (b.y + 1) == some "editor, line 1")
    s!"{repr line1}"

end ThScenes
