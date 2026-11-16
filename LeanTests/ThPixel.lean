/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Loop
import IdeilGui.Probe
import LeanTests.ThDesigner
import LeanTests.PixelHitPath

/-!
# The theme designer on the pixel layer

Run from `LeanTests/Gui.lean`'s `main` (a unit of the stub suite's shards; `IDEIL_TH_ONLY=1` with
the designer's other suites, `IDEIL_TH6_ONLY=1` these alone): checks of the designer's pixel chrome
(`PxThemeEd`, `PxPicker`'s strips, `PxThemeSample`) in pixel-chrome GUI states at 1440 × 900 and
1200 × 800 points, pointed at as the GUI shell points (`VM.Hit.Map.of`, `IdeilGui.remapMouse`):

1. a press at a preview point selects what paints it there (the perturbation oracle: the selected
   slot channel, nudged alone, changes that cell), at both sizes; on Dark+ GUI the status bar's
   point selects the slot the GUI script `tests/gui/theme_mouse.txt` expects;
2. a hover over the preview changes `PxChrome.ops` (the probe line follows it, a frame is drawn
   for it) and draws a frame around the element; the reach's outlines cover the reach;
3. a press at the preview's bottom-right corner reaches `themeEditorMouse`;
4. the pills with their counts, the list rows, the card and its controls, the strips and the tray
   are drawn and named; pills, rows, the card's controls and the strips work by mouse;
5. (`runTiming`, alone) the GUI front end's costs under the timing lock.
-/

namespace ThPixel

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.ThemePreview
open LeanTests.Support (Check)
open ThDesigner (runJobs ted cacheOf)

/-! ## Driving the designer in the GUI -/

/-- The jobs among `cs` answered, the state settled as the shell settles it, and the jobs the
settled state's refresh issues answered too. -/
def settled (s : State) (cs : Array Cmd) : State :=
  let s := PixelHitPath.settle (runJobs s cs)
  let (s, cs) := kick s
  runJobs s cs

/-- The designer open with theme `sp` in a pixel-chrome window of `w × h` points (a Lean file
open, the side bar shown), its jobs answered; `v` pressed when the window is too narrow for the
preview beside the list. -/
def openAt (w h : Nat) (sp : ThemeSpec) : State :=
  let s := PixelHitPath.scene w h #["/w/a.lean"]
  let s := PixelHitPath.settle (s.setTheme sp)
  let (s, cs) := ThDesigner.openD s
  let s := settled s cs
  if s.themeRegions.wide then s else
  let (s, cs) := ThDesigner.feed s [.key (.char 'v')]
  settled s cs

/-- Events through the reducer as the GUI shell sends them, the jobs answered, settled. -/
def feedG (s : State) (es : List Event) : State :=
  let (s, cs) := ThDesigner.feed s es
  settled s cs

/-- A left press and release at window point (`x`, `y`), mapped to its cell by the frame's hit
map. -/
def clickPt (s : State) (x y : Nat) (clicks : Nat := 1) : State :=
  let m := IdeilGui.remapMouse (VM.Hit.Map.of s)
    { kind := .press, button := .left, col := 0, row := 0, pt := some (x, y), clicks }
  feedG s [.mouse m, .mouse { m with kind := .release }]

/-- A press at the centre of target `n` (`none`: no such target). -/
def clickAt? (s : State) (n : String) (clicks : Nat := 1) : Option State :=
  (PxTargets.find? s n).map fun r => let (x, y) := r.centre; clickPt s x y clicks

/-- The place of the composed scene under window point (`x`, `y`) (scene points). -/
def sceneAt? (s : State) (x y : Nat) : Option (Nat × Nat) := PxThemeSample.scenePtAt? s x y

/-- The element of map `m` that paints scene point (`x`, `y`), as `SlotMap.at?` finds it: the
topmost op over the cells, else the cell (its background, or with `fg` its glyph), else the
topmost op under the cells. -/
def elemAt? (m : Paint.SlotMap) (x y : Nat) (fg : Bool) : Option Nat := Id.run do
  let over := m.ops.filter fun o => o.over && o.hits x y
  if let some o := over.back? then return some o.elem
  if let some (c, r) := m.cellAt? x y then
    if m.shown.getD (r * m.cols + c) false then
      return some (2 * (r * m.cols + c) + (if fg then 1 else 0))
  let under := m.ops.filter fun o => !o.over && o.hits x y
  return under.back?.map (·.elem)

/-- Whether slot channel `sel`, nudged alone, changes the element that paints scene point
(`x`, `y`) (with `fg`, a cell's glyph): the perturbation oracle. -/
def changes (s : State) (sel : Selection) (x y : Nat) (fg : Bool) : Bool :=
  match sel, (ted s).port with
  | .slot k ch, some p =>
    let c := cacheOf s
    let n := Paint.nudge s.themeSpec k ch
    let d := Paint.diffElems c.frame (p.frame n) (p.pal s.themeSpec) (p.pal n)
    match d, elemAt? c.map x y fg with
    | .ok es, some e => es.contains e
    | _, _ => false
  | _, _ => false

/-- The cache's ratio table (`PxThemeEd.ratioTable`). -/
def _root_.Ideil.UI.ThemePreview.Cache.ratioTableOf (c : Cache) : Option PxThemeEd.RatioTable :=
  PxThemeEd.ratioTable c

/-- The texts of `ops`. -/
def texts (ops : Array ChromeOp) : Array String :=
  ops.filterMap fun | .text _ _ t .. => some t | _ => none

/-- The rectangles of the strokes among `ops`. -/
def strokes (ops : Array ChromeOp) : Array PxRect :=
  ops.filterMap fun | .stroke x y w h .. => some ⟨x, y, w, h⟩ | _ => none

/-- The slot `tests/gui/theme_mouse.txt` expects a press on the preview's status bar to select (its
first `expect themeslot = …` line). -/
def scriptSlot : IO String := do
  let t ← IO.FS.readFile "tests/gui/theme_mouse.txt"
  let l := (t.splitOn "\n").find? (·.startsWith "expect themeslot = ")
  return ((l.map (·.drop 19)).map (·.toString)).getD ""

/-! ## The checks -/

/-- Pointing at both sizes, the hover, the outlines and the bottom-right corner. -/
def runPointing (ck : Check) : IO Unit := do
  let want ← scriptSlot
  for (w, h) in #[(1440, 900), (1200, 800)] do
    let s := openAt w h .darkPlusGui
    let sz := s!"{w} × {h}"
    ck s!"TH6: {sz}: the designer shows its preview in the GUI"
      (s.frontEnd == .gui && !s.themeRegions.preview.isEmpty && (cacheOf s).frame.cols > 0 &&
        (cacheOf s).map.owned) s!"{repr s.themeRegions.preview}"
    match PxTargets.find? s "theme.preview:status" with
    | none =>
      let names := ((PxThemeEd.targets s).map (·.1)).filter (·.startsWith "theme.preview")
      ck s!"TH6: {sz}: theme.preview:status is a target" false s!"{names}"
    | some r =>
      let (x, y) := r.centre
      let s1 := clickPt s x y
      let cell := sceneAt? s x y
      let sel := (ted s1).sel
      let ok := match cell, (cell.bind fun (cx, cy) => ThemeEditor.markAt? s cx cy) with
        | some (cx, cy), some mk => changes s sel cx cy (mk.fg?.isSome && sel matches .slot _ .fg)
        | _, _ => false
      ck s!"TH6: {sz}: a press on the preview's status bar selects what paints it (the oracle)"
        (ok && (ted s1).probe? == cell) s!"{repr sel} at {repr cell}"
      -- the status band between the items (where the script's point falls with the real fonts;
      -- the stub's UI metrics place the items elsewhere): the GUI script's slot
      let band := (List.range r.w).find? fun i =>
        match sceneAt? s (r.x + i) y with
        | some (bx, by_) => (ThemeEditor.markAt? s bx by_).any (·.fg?.isNone)
        | none => false
      let gotBand := match band with
        | some i =>
          let sb := clickPt s (r.x + i) y
          IdeilGui.Probe.value sb (render sb sb.cols sb.rows) "themeslot"
        | none => "no band point"
      ck s!"TH6: {sz}: Dark+ GUI: a press on the status band selects the GUI script's slot"
        (!want.isEmpty && gotBand == want) s!"{gotBand} want {want}"
      -- the hover: the probe line follows the pointer, a frame for the move, the hover outline
      let sh := { s with hoverPt := some (x, y) }
      let ops := PxChrome.ops sh
      let probe := (texts (PxThemeSample.ops sh)).getD 0 ""
      ck s!"TH6: {sz}: a hover over the preview changes PxChrome.ops"
        (ops != PxChrome.ops s && (probe.splitOn "status").length > 1 &&
          (probe.splitOn "chrome.titleBar bg").length > 1) probe
      -- `b`: the element's background, the status band (the window shell) on Dark+ GUI
      let sb := feedG s1 [.key (.char 'b')]
      ck s!"TH6: {sz}: Dark+ GUI: b selects the status band's background, chrome.titleBar's"
        (IdeilGui.Probe.value sb (render sb sb.cols sb.rows) "themeslot" == "chrome.titleBar bg")
        (IdeilGui.Probe.value sb (render sb sb.cols sb.rows) "themeslot")
      ck s!"TH6: {sz}: the hover draws a frame around the element under the pointer"
        ((strokes (PxThemeSample.ops sh)).any fun q => q.contains x y) ""
      -- the bottom-right corner of the preview
      match PxTargets.find? s "theme.preview" with
      | none => ck s!"TH6: {sz}: theme.preview is a target" false ""
      | some p =>
        let (bx, by_) := (p.x + p.w - 1, p.y + p.h - 1)
        let m := IdeilGui.remapMouse (VM.Hit.Map.of s)
          { kind := .press, button := .left, col := 0, row := 0, pt := some (bx, by_) }
        let kept := (IdeilGui.pxEvents s #[m]).2.size == 1
        let s2 := clickPt s bx by_
        let want := (p.w - 1, p.h - 1)
        ck s!"TH6: {sz}: a press at the preview's bottom-right corner reaches themeEditorMouse"
          (kept && (ted s2).probe? == some want)
          s!"{repr (ted s2).probe?} want {repr want}; cell {m.col},{m.row} preview \
            {repr s.themeRegions.preview} at {bx},{by_} kept {kept}"
  -- the reach's outlines
  let s := openAt 1440 900 .dark2026
  let s := feedG (s.select (.slot .editor .fg)) [.focus true]
  match (cacheOf s).reach, ThemeEditor.previewPt? s with
  | some (_, bs), some p =>
    let st := strokes (PxThemeSample.ops s)
    let shown := bs.filter fun b => !b.isEmpty && b.x < p.w && b.y < p.h
    let covered := shown.all fun b => st.contains ⟨p.x + b.x, p.y + b.y, b.w, b.h⟩
    ck "TH6: the outlines cover the reach of the selection (editor.text, Dark 2026)"
      (!shown.isEmpty && covered) s!"{shown.size} boxes, {st.size} strokes"
  | _, _ => ck "TH6: the reach of editor.text exists in the GUI" false ""

/-- The pixel elements, their targets, and the pages, rows, card and strips by mouse. -/
def runElements (ck : Check) : IO Unit := do
  -- before the pair job: the waiting mark on the pills
  let s0 := PixelHitPath.settle ((PixelHitPath.scene 1440 900 #["/w/a.lean"]).setTheme .dark2026)
  let (o, _) := ThDesigner.openD s0
  let o := PixelHitPath.settle o
  ck "TH6: the pills show ✗… while the scenes are measured"
    ((texts (PxThemeEd.ops o)).contains "✗…") ""
  let s := openAt 1440 900 .dark2026
  let ts := (PxThemeEd.targets s).map (·.1)
  let need := (List.range 9).map (s!"theme.tab:{· + 1}") ++
    (ThemeRules.Seed.all.toList.map (s!"theme.seed:{·.key}")) ++
    ["theme.ladder:S0", "theme.list", "theme.probe", "theme.hint", "theme.preview",
      "theme.preview:status", "theme.preview:editor", "theme.button:Save"]
  let missing := need.filter (!ts.contains ·)
  ck "TH6: the pills, seeds, ladder, list, probe line, hint and preview regions are named"
    missing.isEmpty s!"{missing}"
  let ops := PxThemeEd.ops s
  let tx := texts ops
  match ThemeEditor.failuresNow? s with
  | none => ck "TH6: the pairs arrived" false ""
  | some fs =>
    let bad := (ThemeEditor.failuresOn fs .syntax).size
    ck "TH6: the pills show their ✗ counts once the scenes are measured"
      (!tx.contains "✗…" && (bad == 0 || tx.contains s!"✗{bad}")) s!"syntax {bad}"
  -- the pill row fits its row at every width, with the counts (full, short or one pill)
  let over := (List.range 140).filter fun i =>
    let w := 60 + i
    !((ThemeEditor.pills s w).all fun (x, n, _) => x + n ≤ w)
  ck "TH6: the page pills with their counts fit their row at every width from 60 to 199 cells"
    over.isEmpty s!"{over.map (60 + ·)}"
  let rt := (cacheOf s).ratioTableOf
  let differ := ThemeSlot.all.filter fun k =>
    PxThemeEd.ratioText? rt k != ThemeEditor.ratioCol s k
  ck "TH6: the pixel list's ratio column (one pass) equals the cell list's, every slot"
    (rt.isSome && differ.isEmpty) s!"{differ.map (·.key)}"
  ck "TH6: the tray draws the seeds and the ladder with its ratios"
    (tx.contains "SEEDS" && tx.contains "LADDER" && tx.contains "S0" && tx.contains "1.00" &&
      ThemeRules.Seed.all.all fun sd => tx.contains sd.label) ""
  -- the pages by their pills
  let some s3 := clickAt? s "theme.tab:3" | ck "TH6: theme.tab:3" false ""; return
  ck "TH6: a press on pill 3 shows the Syntax page" ((ted s3).page == .syntax) ""
  let s3t := (PxThemeEd.targets s3).map (·.1)
  ck "TH6: the Syntax page's rows are named" (s3t.contains "theme.slot:token.keyword") ""
  -- a row, its card, the card's controls
  let some s4 := clickAt? s3 "theme.slot:token.keyword" | ck "TH6: the keyword row" false ""; return
  ck "TH6: a press on a list row selects it" ((ted s4).sel == .slot .tokKeyword .fg) ""
  let some s5 := clickAt? s4 "theme.slot:token.keyword" 2 | return
  ck "TH6: a double press on the selected row opens its card"
    ((ted s5).cardOpen && (PxTargets.find? s5 "theme.card").isSome) ""
  let t5 := texts (PxThemeEd.ops s5 ++ PxPicker.ops s5)
  ck "TH6: the card draws its title, strips and controls"
    (tx.size > 0 && t5.contains "token.keyword · foreground" && t5.contains "L" &&
      t5.contains "C" && t5.contains "h" && t5.contains "Colour…" && t5.contains "Fix") s!"{t5}"
  let before := (s5.themeSpec.get .tokKeyword).fg
  let l0 := (ThemeEditor.selRgb? s5).map (·.toOkLch.l)
  let some s6 := clickAt? s5 "theme.strip:L.plus" | ck "TH6: theme.strip:L.plus" false ""; return
  let l1 := (ThemeEditor.selRgb? s6).map (·.toOkLch.l)
  ck "TH6: ▸ on the card's L strip makes the colour lighter, live"
    ((s6.themeSpec.get .tokKeyword).fg != before && (s6.theme.token .keyword).fg != before &&
      match l0, l1 with | some a, some b => b > a | _, _ => false) s!"{repr l0} {repr l1}"
  match PxTargets.find? s6 "theme.strip:h" with
  | none => ck "TH6: theme.strip:h" false ""
  | some r =>
    let s7 := clickPt s6 (r.x + r.w / 4) (r.y + r.h / 2)
    let h7 := (ThemeEditor.selRgb? s7).map (·.toOkLch.h)
    ck "TH6: a press a quarter along the hue strip sets the hue near 90°"
      (h7.any fun hv => hv > 60 && hv < 120) s!"{repr h7}"
  let some s8 := clickAt? s6 "theme.card.button:Colour" |
    ck "TH6: the card's Colour" false ""; return
  ck "TH6: the card's Colour… button opens the picker" ((ted s8).picker.isSome) ""
  let some s9 := clickAt? s6 "theme.card.close" | return
  ck "TH6: the card's close button closes it" (!(ted s9).cardOpen) ""
  -- a seed chip
  let some sa := clickAt? s "theme.seed:keyword" | ck "TH6: theme.seed:keyword" false ""; return
  ck "TH6: a press on a seed chip selects the seed" ((ted sa).sel == .seed .keyword) ""

/-- The list scrolls by points in the GUI (FE13's `RowScroll`): a wheel notch moves it by the
notch's points, the rows drawn moved up by the part of a row, and a press on the row shown in part
under the last whole row selects that row. -/
def runScroll (ck : Check) : IO Unit := do
  -- the longest page
  let tabs := ThemeSlot.Tab.all
  let size (j : Nat) : Nat := (ThemeEditor.rows (tabs.getD j .palette)).size
  let i := (List.range tabs.size).foldl (init := 0) fun b j => if size j > size b then j else b
  let s := feedG (openAt 1440 900 .dark2026) [.key (.char (Char.ofNat (49 + i)))]
  let some lb := PxTargets.find? s "theme.list" | ck "TH6 scroll: theme.list" false ""; return
  let wheel := IdeilGui.remapMouse (VM.Hit.Map.of s)
    { kind := .wheelDown, col := 0, row := 0, pt := some (lb.x + 40, lb.y + 40) }
  let s1 := feedG s [.mouse wheel]
  let te := ted s1
  let rg := s1.themeRegions
  let sub := ThemeEditor.listSub s1 rg
  let h := ThemeEditor.listRowPt s1
  ck "TH6 scroll: a wheel notch over the list moves it by its points (rows and part of a row)"
    (te.wheelTop?.isSome && sub > 0 && sub < h &&
      ((te.wheelTop?.getD 0) * h + sub) % 50 == 0)
    s!"{repr te.wheelTop?} {sub} page {i + 1}: {size i} rows, {rg.list.h} shown"
  -- the first drawn row starts above the list's top
  let ys := (PxThemeEd.listOps s1 (PxThemeEd.geo? s1).get!).filterMap fun
    | .text _ y .. => some y | _ => none
  ck "TH6 scroll: the rows are drawn moved up by the part of a row, clipped to the list"
    (ys.any (· < lb.y) && (PxThemeEd.listOps s1 (PxThemeEd.geo? s1).get!).any (· matches .clip ..))
    s!"{ys.extract 0 3} {lb.y}"
  -- a press on the row shown in part under the last whole row (one more notch while that row is
  -- a heading)
  let partSel (s : State) : Option Selection :=
    let rg := s.themeRegions
    (ThemeEditor.rows (ted s).page)[ThemeEditor.listTop s rg + rg.list.h]? >>= ThemeEditor.Row.sel?
  let s1 := if (partSel s1).isSome then s1 else
    feedG s1 [.mouse (IdeilGui.remapMouse (VM.Hit.Map.of s1) wheel)]
  let te := ted s1
  let sub := ThemeEditor.listSub s1 rg
  let y := lb.y + lb.h - 2
  let k := RowScroll.rowAt lb.y h sub y
  let want := (ThemeEditor.rows te.page)[ThemeEditor.listTop s1 rg + k]? >>= ThemeEditor.Row.sel?
  let s2 := clickPt s1 (lb.x + 60) y
  ck "TH6 scroll: a press on the row shown in part selects that row"
    (k == rg.list.h && want.isSome && some (ted s2).sel == want)
    s!"{k} {repr want} list {repr rg.list} box {repr lb} sub {sub} h {h} y {y}"

/-- The checks that run the jobs (alone: `IDEIL_TH_ONLY=1`, or `IDEIL_TH6_ONLY=1`). -/
def runAll (ck : Check) : IO Unit := do
  runPointing ck
  runElements ck
  runScroll ck

/-! ## Timing -/

/-- The GUI front end's costs at 1440 × 900 points, Dark 2026's recipe, under the timing lock with
the load: a seed nudge (the edit, the visible scene's refresh, the re-score of every scene's
pairs), a reach (the selection's nudged render and diff), the designer's pixel ops for a pointer
moving over the preview, and the whole frame (`render`, `PxFrame.screen`) with it. Reported, not
gated: the end-of-round batch measures on a quiet machine. -/
def runTiming (ck : Check) : IO Unit := do
  let s0 := openAt 1440 900 .ideilDark
  let s0 := ThDesigner.withRecipe s0
  let s0 := (feedG (s0.select (.seed .keyword)) [.focus true])
  let nudge (i : Nat) : Nat :=
    let c := ThemeRecipe.ideil.seeds.get .keyword .dark
    let (s, _) := s0.setSeedColor .keyword ⟨c.r, c.g, c.b - (i % 5).toUInt8 - 1⟩
    let (s, _) := kick s
    (cacheOf s).ratios.size + (cacheOf s).frame.cols
  let reach (i : Nat) : Nat :=
    match (ted s0).port with
    | some p =>
      let sel : Selection := if i % 2 == 0 then .slot .editor .fg else .slot .tokKeyword .fg
      (reachOf p s0.themeSpec (cacheOf s0).frame (reachChannels (ted s0).recipe? sel)).size
    | none => 0
  let pr := (PxTargets.find? s0 "theme.preview").getD ⟨0, 0, 1, 1⟩
  let at_ (i : Nat) : State :=
    { s0 with hoverPt := some (pr.x + (i * 37) % pr.w, pr.y + (i * 23) % pr.h) }
  let chrome (i : Nat) : Nat :=
    let s := at_ i
    (PxThemeEd.ops s).size + (PxThemeSample.ops s).size + (PxPicker.ops s).size
  let frame (i : Nat) : Nat :=
    let s := at_ i
    (PxFrame.screen s (render s s.cols s.rows)).chrome.size
  let measure : IO (Float × Array (Float × Float)) := ThProv.withTimingLock (owner :=
      "TH6 (LeanTests/ThPixel.lean timing)") do
    let _ ← ThProv.timeRuns 5 nudge
    let a ← ThProv.timeRuns 40 nudge
    let b ← ThProv.timeRuns 40 reach
    let c ← ThProv.timeRuns 60 chrome
    let d ← ThProv.timeRuns 40 frame
    let G := (PxThemeEd.geo? s0).get!
    let parts : Array (State → Nat) := #[fun s => (PxThemeEd.headerOps s G).size,
      fun s => (PxThemeEd.listOps s G).size, fun s => (PxThemeEd.trayOps s G).size,
      fun s => (PxThemeEd.hintOps s G).size, fun s => (PxThemeSample.ops s).size]
    let mut ps := #[]
    for f in parts do ps := ps.push (ThProv.stats (← ThProv.timeRuns 40 fun i => f (at_ i)))
    let load ← ThProv.loadAvg
    return (load, #[ThProv.stats a, ThProv.stats b, ThProv.stats c, ThProv.stats d] ++ ps)
  let (load, r) ← measure
  let pairs := ((cacheOf s0).pairs.map (·.size)).getD 0
  let f (i : Nat) : String := let (a, b) := r.getD i (0, 0); s!"{a} / {b} ms"
  IO.println s!"TH6 timing (GUI, 1440 × 900, median / p95): seed nudge (re-score of {pairs} \
    pairs) {f 0}; reach {f 1}; designer pixel ops per pointer move {f 2}; whole frame with the \
    designer {f 3}; of the pixel ops: header {f 4}, list {f 5}, tray {f 6}, hint {f 7}, preview \
    layer {f 8} (load {load})"
  ck "TH6: GUI designer timing reported" true ""

end ThPixel
