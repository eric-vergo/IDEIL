/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Loop
import IdeilGui.Stub
import LeanTests.PixelHitPath
import LeanTests.ThPixel
import LeanTests.PixelChrome

/-!
# The theme designer's preview composed into the window

Run from `LeanTests/Gui.lean`'s `main` (a unit of the stub suite's shards; `IDEIL_TH_ONLY=1` with
the designer's other suites, `IDEIL_TH15_ONLY=1` these alone). In the GUI with pixel chrome the
designer's preview is the scene composed by the app's own pipeline at the preview's size, resolved
with the scene's palette and embedded in the window frame (`Draw.frame`, `Draw.designerEmbed`):

1. (**guard**) the frame the GUI shell draws (`IdeilGui.screenOf`) of every `PixelHitPath` scene but
   the theme designer's is the frame recorded in `tests/th/screen-digests.txt` before the
   designer's preview was composed into the window (`IDEIL_TH15_DIGEST_UPDATE=1` rewrites the
   file);
2. for every scene, the embedded scene is the scene composed alone and translated: its cells in
   the host cell rectangle, its ops under and over the tiles moved to the preview's origin and
   clipped to it, its tiles moved and re-based;
3. the composed scenes' provenance: value decode equals perturbation op by op (Dark 2026), owner
   inclusion (Dark+), the designer's map is that decode, and the cached reach is the diff of a
   fresh nudged render containing the owner regions;
4. the embedded scene is resolved with its own palette: a second palette changes the preview and
   leaves every host element as it was;
5. the designer frame of every scene stays below the GUI's stores (3,000 ops, 48 KiB of text and
   image paths, 48 tiles; the Lean constants mirror the C ones);
6. a live resize composes the preview at the new size (`kick`'s live step, no command), and the
   next step decodes it.
-/

namespace ThCompose

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.ThemePreview
open LeanTests.Support (Check)
open ThDesigner (ted cacheOf)
open ThPixel (openAt feedG)

/-! ## The guard -/

/-- The digest file of the window frames. -/
def digestPath : System.FilePath := "tests/th/screen-digests.txt"

/-- A frame's digest in 16 hex digits (`Scene.frameDigest`: cells, cursor, decorations, images,
web views, ops, tiles, the cursor's point). -/
def hex (scr : Screen) : String :=
  let d := Nat.toDigits 16 (Scene.frameDigest scr).toNat
  String.ofList (List.replicate (16 - min 16 d.length) '0' ++ d)

/-- The recorded digests: `<scene> <digest>` per line. -/
def recorded : IO (Array (String × String)) := do
  let t ← try IO.FS.readFile digestPath catch _ => pure ""
  return ((t.splitOn "\n").filterMap fun l => match l.splitOn " " with
    | [n, d] => some (n, d)
    | _ => none).toArray

/-- The scenes whose window frame the designer's preview leaves as it was: every `PixelHitPath`
scene but the designer's own. -/
def guardScenes : Array (String × State) :=
  PixelHitPath.scenes.filter (·.1 != "theme-editor")

/-- The guard: the shell's frame of every scene without the designer equals the recorded one. -/
def runGuard (ck : Check) : IO Unit := do
  if (← IO.getEnv "IDEIL_TH15_DIGEST_UPDATE").isSome then
    let rows := PixelHitPath.scenes.map fun (n, s) => s!"{n} {hex (IdeilGui.screenOf s)}"
    IO.FS.createDirAll "tests/th"
    IO.FS.writeFile digestPath ("\n".intercalate rows.toList ++ "\n")
    IO.println s!"TH15: wrote {digestPath} ({rows.size} scenes)"
    return
  let gold ← recorded
  let differ := guardScenes.filterMap fun (n, s) =>
    let d := hex (IdeilGui.screenOf s)
    if (gold.find? (·.1 == n)).map (·.2) == some d then none else some n
  ck "TH15: the window frame of every scene without the designer is the recorded one (guard)"
    (gold.size == PixelHitPath.scenes.size && differ.isEmpty) s!"{differ} ({gold.size} recorded)"

/-! ## The embed -/

/-- The designer open at `w × h` points with theme `sp` showing scene `id`, its jobs answered. -/
def showing (w h : Nat) (sp : ThemeSpec) (id : Scene.Id) : State :=
  let s := openAt w h sp
  let ids := Scene.Id.all
  let i := (ids.findIdx? (· == id)).getD 0
  (List.range i).foldl (fun s _ => feedG s [.key (.char 's')]) s

/-- The visible scene composed alone at the preview's size, themed like the window, and its
palette: built afresh (`buildFor`, `frameOf`), not read from the cache. -/
def alone (s : State) : Screen × Array UInt32 :=
  let st := Scene.themed (buildFor (ted s).scene .gui (previewSize s) s.uiMetrics) s.themeSpec {}
  (frameOf st, palFor .gui st)

/-- Whether `hay` holds `run` from index `i` on. -/
def runAt (hay run : Array ChromeOp) (i : Nat) : Bool :=
  i + run.size ≤ hay.size && (hay.extract i (i + run.size)) == run

/-- Whether `hay` holds `run` anywhere. -/
def holds (hay run : Array ChromeOp) : Bool :=
  (List.range (hay.size + 1)).any (runAt hay run ·)

/-- The embed of the designer showing a scene equals the scene composed alone and translated:
cells, the ops under and over its tiles, the tiles. `none` when it does. -/
def embedFailure? (s : State) : Option String := Id.run do
  let some e := Draw.designerEmbed s | return some "no embed"
  let (scr, pal) := alone s
  let a := scr.resolve pal
  if !Scene.sameFrame a e.frame then return some "the cache's frame is not the scene composed alone"
  let f := Draw.frame s
  -- cells
  for i in [0:a.rows] do
    for j in [0:a.cols] do
      if f.get (e.row + i) (e.col + j) != a.get i j then return some s!"cell {j},{i}"
  -- ops: each run moved by the preview's origin and clipped to the preview rectangle, its canvas
  -- blocks (a view showing a row in part) re-based to the host cell rectangle, the under run
  -- before the window's tiles marker, the over run straight after it
  let some px := (layout s).px | return some "no pixel layout"
  let r := PxFrame.hostRect px.geom f.cols f.rows e
  let mv (ops : Array ChromeOp) : Array ChromeOp :=
    #[.clip e.x e.y e.w e.h] ++
      ops.filterMap (fun op => (op.translate e.x e.y).map (PxFrame.rebase r)) ++ #[.unclip]
  let (under, over) := PxFrame.opRuns a
  let some k := f.chrome.findIdx? (· == .tiles) | return some "no tiles marker"
  if !under.isEmpty && !runAt f.chrome (mv under) (k - (mv under).size) then
    return some "the under-tile run is not just before the marker"
  if !over.isEmpty && !runAt f.chrome (mv over) (k + 1) then
    return some "the over-tile run is not just after the marker"
  if under.isEmpty && over.isEmpty then return some "the scene has no ops"
  -- tiles: moved by the origin, re-based to the host cell rectangle; the empty tile of a scene
  -- whose views are all drawn by canvas blocks (a view showing a row in part) is not placed, and
  -- such a scene has its blocks in the under run
  let want := (List.range (a.tiles.size / 6)).foldl (init := #[]) fun acc q =>
    let n (i : Nat) := a.tiles[6 * q + i]!
    if n 2 == 0 || n 3 == 0 then acc else
      acc ++ #[e.col + n 0, e.row + n 1, n 2, n 3, e.x + n 4, e.y + n 5]
  let blocks := under.any fun | .tile .. => true | _ => false
  if f.tiles.extract (f.tiles.size - want.size) f.tiles.size != want ||
      (want.isEmpty && !blocks) then
    return some s!"tiles {f.tiles} want {want} at the end"
  return none

/-- Check 2: for every scene at 1440 × 900 on Dark 2026. -/
def runEmbed (ck : Check) : IO Unit := do
  let bad := Scene.Id.all.filterMap fun id =>
    (embedFailure? (showing 1440 900 .dark2026 id)).map (s!"{id.key}: " ++ ·)
  ck "TH15: every scene embedded equals the scene composed alone, translated (cells, ops, tiles)"
    bad.isEmpty s!"{bad}"
  -- the preview's cells in the window are the scene's, the cell's point is the preview's origin
  let s := showing 1440 900 .dark2026 .workbench
  match Draw.designerEmbed s, (layout s).px with
  | some e, some px =>
    ck "TH15: the host cell rectangle's corner is the preview's origin"
      (px.cellPt px.tiles e.col e.row == (e.x, e.y)) s!"{e.x},{e.y}"
  | _, _ => ck "TH15: the designer embeds its preview" false ""
  -- inside a card's outline the cells answer for themselves: a point on an editor line's text
  let c := cacheOf s
  let inText := match PxTargets.find? s "theme.preview:editor-line-6", ThemeEditor.previewPt? s with
    | some r, some p =>
      let (x, y) := (r.x + 40 - p.x, r.y + r.h / 2 - p.y)
      match c.map.cellAt? x y with
      | some (cc, rr) => ThemeEditor.markAt? s x y == c.map.atCell? cc rr
      | none => false
    | _, _ => false
  ck "TH15: a point inside the scene's editor card names the cell there, not the card's outline"
    inText ""
  ck "TH15: no 'terminal rendition' caption: the probe line names the element"
    (!(ThemeEditor.probeLine s).startsWith "terminal rendition") (ThemeEditor.probeLine s)

/-! ## Provenance on the composed scenes -/

/-- Check 3: value decode equals perturbation op by op on Dark 2026 and owner inclusion on Dark+,
on three scenes at the preview's size; the designer's map is that decode; the reach. -/
def runProvenance (ck : Check) : IO Unit := do
  for (key, sp) in #[("dark2026", ThemeSpec.dark2026), ("darkPlusGui", ThemeSpec.darkPlusGui)] do
    for id in #[Scene.Id.workbench, .search, .terminal] do
      let s := showing 1440 900 sp id
      let base := buildFor id .gui (previewSize s) s.uiMetrics
      let p := ThProv.probe .gui id.key id key sp base
      let c := cacheOf s
      let ops := ((ThProv.drawnElems p.map).filter (· ≥ 2 * p.map.cols * p.map.rows)).size
      ck s!"TH15: {id.key}/{key}: the designer's map is the decode of the composed scene"
        (p.err.isNone && c.inPoints && c.map.paints.map (·.drawn) == p.map.paints.map (·.drawn) &&
          c.map.ops.size == p.map.ops.size && ops > 0) s!"{p.err} {ops} ops"
      if key == "dark2026" then
        ThProv.ckList ck s!"TH15: {id.key}/{key}: value decode equals perturbation (ops included)"
          (ThProv.perturbationFailures p)
      else
        ThProv.ckList ck s!"TH15: {id.key}/{key}: owner inclusion" (ThProv.inclusionFailures p)
  -- the reach: the diff of a fresh nudged render, containing the owner regions
  let s := showing 1440 900 .dark2026 .workbench
  let s := feedG (s.select (.slot .editor .fg)) [.focus true]
  let c := cacheOf s
  match c.reach, (ted s).port with
  | some (_, bs), some port =>
    let (real, pal) := alone s
    let n := nudged s.themeSpec (reachChannels (ted s).recipe? (.slot .editor .fg))
    let st := Scene.themed (buildFor .workbench .gui (previewSize s) s.uiMetrics) n {}
    let fresh := Paint.diffBoxes real (frameOf st) pal (palFor .gui st) port.placement
    let regs := c.map.regions .editor .fg
    let inside := regs.all fun r => bs.any (·.covers r)
    ck "TH15: the reach of editor.text is the diff of a fresh nudged render, in points"
      (fresh matches .ok _ && (match fresh with | .ok f => f == bs | _ => false) && !bs.isEmpty &&
        bs.all fun b => b.x + b.w ≤ (ThemeEditor.previewPt? s).get!.w)
      s!"{bs.size} boxes"
    ck "TH15: the reach of editor.text contains its owner regions" (inside) s!"{regs.size}"
  | _, _ => ck "TH15: the reach of editor.text" false ""

/-! ## The scene's own palette -/

/-- Check 4: the composed scene resolved with a second palette (Light+'s) in place of its own: the
preview's cells and ops change, every other cell, op and tile of the window frame stays. -/
def runPalette (ck : Check) : IO Unit := do
  let s := showing 1440 900 .darkPlusGui .workbench
  let some e := Draw.designerEmbed s | ck "TH15: palette: the embed" false ""; return
  let c := cacheOf s
  let pal2 := ThemePalette.ofTheme (Theme.ofSpec .light {})
  let e2 := { e with frame := c.frame.resolve pal2 }
  let l := layout s
  let host := render s s.cols s.rows
  let f1 := PxFrame.screen s host l #[e]
  let f2 := PxFrame.screen s host l #[e2]
  let r := PxFrame.hostRect (l.px.get!.geom) host.cols host.rows e
  let mut cellsOut := true
  let mut cellsIn := false
  for i in [0:f1.rows] do
    for j in [0:f1.cols] do
      let inside := r.contains j i
      if !inside && f1.get i j != f2.get i j then cellsOut := false
      if inside && f1.get i j != f2.get i j then cellsIn := true
  -- the embed's runs are the ops inside its clips; the rest of the chrome is the host's
  let (u1, o1) := PxFrame.opRuns e.frame
  let (u2, o2) := PxFrame.opRuns e2.frame
  let strip (f : Screen) (u o : Array ChromeOp) : Array ChromeOp :=
    let a := f.chrome
    let k := (a.findIdx? (· == .tiles)).getD 0
    let nu := if u.isEmpty then 0 else (PxFrame.clipRun e r u).size
    let no := if o.isEmpty then 0 else (PxFrame.clipRun e r o).size
    a.extract 0 (k - nu) ++ a.extract k (k + 1) ++ a.extract (k + 1 + no) a.size
  ck "TH15: a second palette changes the preview's cells and ops"
    (cellsIn && f1.chrome != f2.chrome) ""
  ck "TH15: a second palette leaves every host cell, op and tile of the window as it was"
    (cellsOut && strip f1 u1 o1 == strip f2 u2 o2 && f1.tiles == f2.tiles &&
      ThemePalette.ofTheme s.theme == ThemePalette.ofTheme s.theme) ""
  -- the window's backend palette is the window theme's, whatever the scene's
  ck "TH15: the embedded scene's colours are resolved: no palette-relative colour reaches the host"
    (e.frame.chrome.all fun op => (Paint.opColor op).all fun (c, _, _) => c matches .rgb ..) ""

/-! ## The GUI's stores -/

/-- The value of `#define <name> <n>` in a C file. -/
def cDefine (path name : String) : IO (Option Nat) := do
  let t ← IO.FS.readFile path
  let l := (t.splitOn "\n").find? (·.startsWith s!"#define {name} ")
  return l.bind fun l => ((l.drop (9 + name.length)).trimAscii.toString).toNat?

/-- Check 5: every scene's designer frame (the selection's reach outlined, the pointer over the
preview) at 1440 × 900 stays below 3,000 ops, 48 KiB of pool text and 48 tiles; the constants are
the C stores'. -/
def runCaps (ck : Check) : IO Unit := do
  let nops ← cDefine "c/ideil_gui_px.c" "NOPS"
  let npool ← cDefine "c/ideil_gui_px.c" "NPOOL"
  let ntiles ← cDefine "c/ideil_gui_tiles.c" "NTILES"
  ck "TH15: the Lean store sizes mirror the C ones (NOPS, NPOOL, NTILES)"
    (nops == some Draw.opStore && npool == some Draw.textPool && ntiles == some Draw.tileStore)
    s!"{nops} {npool} {ntiles}"
  let mut worst := (0, 0, 0)
  let mut bad : Array String := #[]
  for id in Scene.Id.all do
    let s := showing 1440 900 .dark2026 id
    let s := feedG (s.select (.slot .editor .fg)) [.focus true]
    let p := (ThemeEditor.previewPt? s).getD {}
    let s := { s with hoverPt := some (p.x + p.w / 2, p.y + p.h / 2) }
    let f := Draw.frame s
    let (o, b, n) := (f.chrome.size, Draw.poolBytes f, f.tiles.size / 6)
    worst := (max worst.1 o, max worst.2.1 b, max worst.2.2 n)
    if o ≥ 3000 || b ≥ 48 * 1024 || n ≥ 48 || o > Draw.opStore then
      bad := bad.push s!"{id.key}: {o} ops, {b} bytes, {n} tiles"
  ck "TH15: every scene's designer frame stays below 3,000 ops, 48 KiB of text, 48 tiles"
    bad.isEmpty s!"{bad} (worst {worst.1} ops, {worst.2.1} bytes, {worst.2.2} tiles)"
  IO.println s!"  TH15 caps: the largest designer frame has {worst.1} ops, {worst.2.1} pool bytes, \
    {worst.2.2} tiles"

/-! ## Live resize -/

/-- Check 6: a live frame from inside a window resize composes the preview at the new size and
issues nothing; the next reducer step decodes it. -/
def runLive (ck : Check) : IO Unit := do
  let s := openAt 1440 900 .dark2026
  let (r, b) ← PixelChrome.pxShell 1440 900
  let some sh ← IdeilGui.step b {} { st := s } | ck "TH15 live: a shell" false ""; return
  discard <| IdeilGui.Stub.take r
  r.pixRef.set (1360 * 2, 860 * 2)
  let lv ← IdeilGui.liveResize b sh
  let c := cacheOf lv.st
  let p := ThemeEditor.previewPt? lv.st
  let shownSize := (lv.prev.bind fun _ => (Draw.designerEmbed lv.st).map fun e => (e.w, e.h))
  ck "TH15 live: a live resize composes the preview at the window's new size"
    (c.key.size == previewSize lv.st && (p.map (·.w)) == (shownSize.map (·.1)) &&
      c.shown.cols > 0 && c.key.size != (cacheOf sh.st).key.size)
    s!"{repr (p.map (·.w))} {repr shownSize}"
  let (k, cmds) := kick lv.st
  let k := ThDesigner.mapsOnly k cmds
  ck "TH15 live: the next step decodes the scene at its size (the map job's answer)"
    ((cacheOf k).mapKeys.1 == Paint.valueKey k.themeSpec {} && (cacheOf k).map.paints.size > 0 &&
      !(cacheOf k).mapPending) ""

/-! ## The list's pointing hand -/

/-- The list scrolled by part of a row: at every point down the list column, the pointing hand
(`ThemeEditor.clickable` with the pointer's point) answers for the row drawn there (the rows are
drawn moved up by the part scrolled out), as a press there selects it. -/
def runHand (ck : Check) : IO Unit := do
  let tabs := ThemeSlot.Tab.all
  let size (j : Nat) : Nat := (ThemeEditor.rows (tabs.getD j .palette)).size
  let i := (List.range tabs.size).foldl (init := 0) fun b j => if size j > size b then j else b
  let s := feedG (openAt 1440 900 .dark2026) [.key (.char (Char.ofNat (49 + i)))]
  let some lb := PxTargets.find? s "theme.list" | ck "TH15 hand: theme.list" false ""; return
  let wheel := IdeilGui.remapMouse (VM.Hit.Map.of s)
    { kind := .wheelDown, col := 0, row := 0, pt := some (lb.x + 40, lb.y + 40) }
  let s := feedG s [.mouse wheel]
  let rg := s.themeRegions
  let sub := ThemeEditor.listSub s rg
  let h := ThemeEditor.listRowPt s
  let rs := ThemeEditor.rows (ted s).page
  let top := ThemeEditor.listTop s rg
  let hm := VM.Hit.Map.of s
  let x := lb.x + 60
  let mut off : Array Nat := #[]
  for y in [lb.y:lb.y + lb.h] do
    let some (col, row) := hm.cellAt? x y | continue
    let k := RowScroll.rowAt lb.y h sub y
    let want := ((rs[top + k]? >>= ThemeEditor.Row.sel?).isSome) &&
      !((ThemeEditor.cardRect? s rg).any (·.contains col (rg.list.y + k)))
    if ThemeEditor.clickable { s with hoverPt := some (x, y) } col row != want then
      off := off.push y
  ck "TH15 hand: with the list scrolled by part of a row the pointing hand follows the drawn row"
    (sub > 0 && off.isEmpty) s!"sub {sub}; wrong at {off.size} points, first {off[0]?}"

/-! ## Timing -/

/-- The composed preview's costs, under the timing lock with the load (reported, not gated: the
end-of-round batch measures on a quiet machine), at 1440 × 900 points and in a window of a 5K
display at 2x (2560 × 1440 points), against the record's budgets (median; p95): a seed nudge with
the visible scene drawn, composed and resolved (≤ 4 ms added to the step); the probes when the
value key changes (real and value probe and decode, ≤ 10 ms); the all-scene re-score from
provenance; the selection's reach (≤ 4 ms); a live resize's frame of the preview (as a colour
edit); the window frame with the preview embedded, and what the embed adds to it (≤ 0.5 ms). -/
def runTiming (ck : Check) : IO Unit := do
  let mut lines : Array String := #[]
  for (w, h) in #[(1440, 900), (2560, 1440)] do
    let s0 := openAt w h .ideilDark
    let s0 := ThDesigner.withRecipe s0
    let s0 := feedG (s0.select (.seed .keyword)) [.focus true]
    let c0 := cacheOf s0
    let nudge (i : Nat) : Nat :=
      let c := ThemeRecipe.ideil.seeds.get .keyword .dark
      let (s, _) := s0.setSeedColor .keyword ⟨c.r, c.g, c.b - (i % 5).toUInt8 - 1⟩
      let (s, _) := kick s
      (cacheOf s).ratios.size + (cacheOf s).shown.cols
    let probes (i : Nat) : Nat :=
      let te := ted s0
      let c := { c0 with mapKeys := ((i + 1).toUInt64, c0.mapKeys.2) }
      let (s, _) := kick (s0.setThemeEd { te with preview := some c })
      (cacheOf s).map.paints.size
    let rescore (i : Nat) : Nat :=
      match c0.pairs with
      | some ps => (score ps s0.themeSpec .gui).size + i % 2
      | none => 0
    let reach (i : Nat) : Nat :=
      match (ted s0).port with
      | some p =>
        let sel : Selection := if i % 2 == 0 then .slot .editor .fg else .slot .tokKeyword .fg
        (reachOf p s0.themeSpec c0.frame (reachChannels (ted s0).recipe? sel)).size
      | none => 0
    let live (i : Nat) : Nat :=
      let s := PxFrame.sized s0 (w - 40 - i % 7) h
      let (s, _) := kick s (live := true)
      (cacheOf s).shown.cols
    let pr := (ThemeEditor.previewPt? s0).getD ⟨0, 0, 1, 1⟩
    let at_ (i : Nat) : State :=
      { s0 with hoverPt := some (pr.x + (i * 37) % pr.w, pr.y + (i * 23) % pr.h) }
    let frame (i : Nat) : Nat := (Draw.frame (at_ i)).chrome.size
    let bare (i : Nat) : Nat :=
      let s := at_ i
      (PxFrame.screen s (render s s.cols s.rows)).chrome.size
    let (load, r) ← ThProv.withTimingLock (owner := "TH15 (LeanTests/ThCompose.lean timing)") do
      let _ ← ThProv.timeRuns 5 nudge
      let a ← ThProv.timeRuns 40 nudge
      let b ← ThProv.timeRuns 30 probes
      let c ← ThProv.timeRuns 40 rescore
      let d ← ThProv.timeRuns 40 reach
      let e ← ThProv.timeRuns 30 live
      let f ← ThProv.timeRuns 40 frame
      let g ← ThProv.timeRuns 40 bare
      return (← ThProv.loadAvg, #[a, b, c, d, e, f, g].map ThProv.stats)
    let fmt (i : Nat) : String := let (a, b) := r.getD i (0, 0); s!"{a} / {b} ms"
    let added := (r.getD 5 (0, 0)).1 - (r.getD 6 (0, 0)).1
    let over (i : Nat) (budget : Float) : String :=
      if (r.getD i (0, 0)).2 > budget then s!" (p95 over the {budget} ms budget)" else ""
    lines := lines.push s!"TH15 timing ({w} × {h} pt, scene {pr.w} × {pr.h}, \
      {(c0.pairs.map (·.size)).getD 0} pairs, median / p95, load {load}): seed nudge {fmt 0}\
      {over 0 4}; probes on a value-key change {fmt 1}{over 1 10}; all-scene re-score {fmt 2}; \
      reach {fmt 3}{over 3 4}; live resize of the preview {fmt 4}{over 4 4}; window frame \
      {fmt 5}, without the embed {fmt 6}, the embed adds {added} ms\
      {if added > 0.5 then " (over the 0.5 ms budget)" else ""}"
  for l in lines do IO.println l
  ck "TH15: composed preview timing reported" true ""

/-- Every check of this module (`IDEIL_TH_ONLY=1`, `IDEIL_TH15_ONLY=1`). -/
def runAll (ck : Check) : IO Unit := do
  runGuard ck
  runEmbed ck
  runProvenance ck
  runPalette ck
  runCaps ck
  runLive ck
  runHand ck

end ThCompose
