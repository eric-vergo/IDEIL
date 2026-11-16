/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.ThemeFile
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.ThDesigner
import LeanTests.ThPixel
import LeanTests.ThProv
import LeanTests.PixelChrome
import IdeilGui.Loop

/-!
# The light and dark pair: tests

Run from `LeanTests/Gui.lean`'s `main` (`run`). Checks of the recipe's pair:

1. a generated other mode (`ThemeRecipe.pairUp`) meets every contrast target the shown mode meets
   (every declared pair of the rule table), for the fit of every shipped preset and for IDEiL's own
   recipe with overrides and pins, dark to light and light to dark; pinned slots are copied as they
   are and stay pinned;
2. the `#@` lines: a pair and the follow flag print and read back; a recipe of one mode prints
   exactly as before (no new line), and a file without the new lines reads as before;
3. the theme file: a pair saved and read again has both modes, and the designer takes it in its
   other mode for that mode's theme; a file of one mode is written and read as before;
4. the designer (in cells): `m` and the Mode switch show and edit the other mode, live, generating
   it the first time, undoably; `o` generates it again; the Pair view (`P`, the tray's control)
   shows the scene in both modes, each themed with its own mode, and an edit of a seed in one mode
   leaves the other preview as it was unless the seed is shared; the other mode derived again where
   an edit reaches equals a whole derive;
5. following the macOS appearance (`M`, the command, the pick): an appearance change applies the
   matching mode, live, also on another tab; a theme picked by hand while following becomes the
   theme for the present appearance (VS Code); with following off nothing changes.

With `IDEIL_TH_ONLY=1` or `IDEIL_TH9_ONLY=1` (`runAll`, `runTiming`): the Pair view in the GUI with
pixel chrome (two embeds, each resolved with its own palette, the window's host cells and ops left
as they are, the targets and presses) and its timing under the timing lock.
-/

namespace ThPair

open Ideil.Term Ideil.UI Ideil.UI.ThemeRules Ideil.Project Ideil.UI.ThemePreview
open LeanTests.Support (Check)
open ThDesigner (base feed runJobs ted cacheOf openD)

/-- `x` with two decimals. -/
private def r2 (x : Float) : String := toString ((x * 100).round / 100)

/-- The declared pairs of the source mode that meet their targets and fail in the generated mode
(a pinned foreground excepted: it is copied as it is). -/
private def lost (r : ThemeRecipe) (src : ThemeMode) (p : ThemeRecipe) : Array Pair :=
  let met := ThemeRecipe.metPairs (r.derive src)
  (declaredPairs (p.derive src.other)).filter fun q =>
    q.fails && met.contains (q.fg, q.surface) && !p.isPinned q.fg

/-- IDEiL's recipe with a text override, a surface override and a pinned text slot. -/
private def edited : ThemeRecipe :=
  (ThemeRecipe.ideil.setOverride .dark .tokNumber { fg := .rgb 0x40 0xE0 0x90 }
    |>.setOverride .dark .sidebar { fg := .rgb 0xCC 0xCC 0xCC, bg := .rgb 0x30 0x18 0x40 }).pin
    .dim

/-- A lost pair as text. -/
private def showLost (ps : Array Pair) : String :=
  ", ".intercalate (ps.toList.take 6 |>.map fun q =>
    s!"{q.fg.key} on {q.surface.key} {r2 q.ratio}/{r2 q.target}")

/-- Generation keeps every met contrast target, both ways, and copies the pins. -/
def contrastChecks (ck : Check) : IO Unit := do
  let cases : Array (String × ThemeRecipe) :=
    (ThemeSpec.presets.map fun sp => (sp.name, sp.designRecipe)) ++
    #[("edited", edited), ("edited (light)", { edited with mode := .light })]
  for (n, r) in cases do
    let src := r.mode
    let p := r.pairUp src
    let bad := lost r src p
    ck s!"TH9: the generated {src.other.key} mode of {n} meets every target its {src.key} mode \
      meets"
      bad.isEmpty (showLost bad)
    -- and back: the generated mode generating the first one again
    let p2 := { p with mode := src.other }.pairUp src.other
    let bad2 := lost { p with mode := src.other } src.other p2
    ck s!"TH9: generated back from {src.other.key}, {n}'s {src.key} mode meets every target"
      bad2.isEmpty (showLost bad2)
    ck s!"TH9: generating {n}'s other mode keeps its pins and their colours"
      (p.pins == r.pins && p.paired && p.mode == r.mode &&
        r.pins.all fun sl => p.override? src.other sl == r.override? src sl) ""
  -- a pinned surface is copied as it is: the dark gutter in the light mode. A target is lost only
  -- where no one lightness of the foreground meets that surface and its others together.
  let r := edited.pin .gutter
  let p := r.pairUp .dark
  let sp := p.derive .light
  let met := ThemeRecipe.metPairs (r.derive .dark)
  let bad := lost r .dark p
  let impossible := bad.all fun q =>
    let surfaces := ((declaredPairs sp).filter fun x => x.fg == q.fg &&
      met.contains (x.fg, x.surface)).map fun x => (x.surface, false, x.target)
    p.isPinned q.surface &&
      ({ p with mode := .light }.fixJointIn sp q.fg surfaces matches .unreachable ..)
  ck "TH9: with a pinned surface, only the targets no lightness can meet beside it are lost"
    (impossible && p.override? .light .gutter == r.override? .dark .gutter) (showLost bad)

/-- The `#@` lines of a pair. -/
def lineChecks (ck : Check) : IO Unit := do
  let one := ThemeRecipe.ideil.toLines
  ck "TH9: a recipe of one mode prints no pair or follow line"
    (!one.any fun l => l.startsWith "#@ pair" || l.startsWith "#@ follow") ""
  let p := { edited.pairUp .dark with follow := true }
  let back := (ThemeRecipe.ofLines p.toLines).1
  ck "TH9: a pair with the follow flag reads back as it was printed" (back == some p)
    s!"{(back.map (·.paired))} {(back.map (·.follow))}"
  ck "TH9: a file without the new lines reads as one mode, not following"
    ((ThemeRecipe.ofLines one).1.any fun r => !r.paired && !r.follow) ""
  ck "TH9: the other mode's name is made from the shown one's"
    (ThemeRecipe.otherName "Solarized Dark" .dark == "Solarized Light" &&
      ThemeRecipe.otherName "Dark 2026" .dark ThemeEditor.takenNames == "Dark 2026 (light)" &&
      ThemeRecipe.otherName "Mine" .light == "Mine (dark)") ""

/-- A theme file with a pair: saved, read again, both modes; a file of one mode as before. -/
def fileChecks (ck : Check) : IO Unit := do
  let r := ThemeSpec.dark2026.designRecipe
  let p := { r.pairUp .dark with follow := true }
  let sp := p.derive .dark
  let c := ThemeFile.ofText (ThemeFile.toText sp (some p))
  let both := c.recipe.any fun q => q.paired && q.follow &&
    q.overrides .dark == p.overrides .dark && q.overrides .light == p.overrides .light &&
    (q.derive .light).styles == (p.derive .light).styles
  ck "TH9: a theme file saved with a pair and read again has both modes"
    (both && c.bad.isEmpty && c.editedOutside.isEmpty && c.spec.styles == sp.styles) s!"{c.bad}"
  let light := p.derive .light
  let (dr, outside) := ThemeFile.designerRecipe light (some c)
  ck "TH9: the designer takes the file's pair in its other mode for that mode's theme"
    (dr.mode == .light && dr.paired && outside.isEmpty && (dr.derive).styles == light.styles) ""
  let (dr1, _) := ThemeFile.designerRecipe light
    (some (ThemeFile.ofText (ThemeFile.toText (r.derive .dark) (some r))))
  ck "TH9: a recipe of one mode is not taken for a theme of its other mode"
    (dr1 == light.designRecipe) ""
  let t1 := ThemeFile.toText (r.derive .dark) (some r)
  let c1 := ThemeFile.ofText t1
  ck "TH9: a theme file of one mode is written and read as before"
    (!(t1.splitOn "#@ pair").length > 1 && !(t1.splitOn "#@ follow").length > 1 &&
      c1.recipe.any (fun q => !q.paired && !q.follow && q.overrides .light == r.overrides .light) &&
      c1.bad.isEmpty) ""

/-! ## The designer -/

/-- Events through the reducer, the designer's jobs answered and the preview's step run. -/
def go (s : State) (es : List Event) : State :=
  let (s, cs) := feed s es
  let s := runJobs s cs
  let (s, cs) := kick s
  runJobs s cs

/-- The designer open on a `w × h` cell window with theme `sp`, its recipe ready. -/
def designer (sp : ThemeSpec) (gui : Bool := false) (w : Nat := 140) (h : Nat := 40) : State :=
  let (s, cs) := openD (base w h sp gui)
  go (runJobs s cs) []

/-- A key. -/
def k (c : Char) : Event := .key (.char c)

/-- A frame's digest (cells, colours, ops). -/
def dg (scr : Screen) : UInt64 := Scene.frameDigest scr

/-- The recipe the designer holds. -/
def recipeOf (s : State) : ThemeRecipe := (ted s).recipe?.getD default

/-- The Mode switch, generation and undo. -/
def modeChecks (ck : Check) : IO Unit := do
  let s := designer .ideilDark
  let s1 := go s [k 'm']
  let r1 := recipeOf s1
  ck "TH9: m shows and edits the light mode of IDEiL Dark, live"
    (r1.mode == .light && r1.paired && s1.themeSpec.styles == (r1.derive .light).styles &&
      (s1.theme.editor.bg == (Theme.ofSpec (r1.derive .light) {}).editor.bg)) s1.themeSpec.name
  let s2 := go s1 [k 'm']
  ck "TH9: m again shows the dark mode, as it was"
    ((recipeOf s2).mode == .dark && s2.themeSpec.styles == ThemeSpec.ideilDark.styles) ""
  let s3 := go s1 [k 'z']
  ck "TH9: undo after the Mode switch goes back to the mode before"
    (s3.themeSpec.styles == ThemeSpec.ideilDark.styles) s3.themeSpec.name
  -- a fitted theme: the other mode is generated (its overrides re-solved) the first time
  let d := designer .dark2026
  let r := recipeOf d
  let d1 := go d [k 'm']
  let want := (r.pairUp .dark ThemeEditor.takenNames).derive .light
  ck "TH9: the first switch of a theme of one mode generates its other mode"
    (d1.themeSpec.styles == want.styles && (recipeOf d1).paired &&
      d1.themeSpec.name.startsWith "Dark 2026 (light)") d1.themeSpec.name
  -- the toolbar's Mode switch, by mouse
  let rg := d.themeRegions
  let ctl := (ThemeEditor.headerCtls d rg.toolbar.w).find? (·.2.2 == .mode .light)
  let dm := match ctl with
    | some (x, _, _) => go d (ThDesigner.click (rg.toolbar.x + x) rg.toolbar.y)
    | none => d
  ck "TH9: a press on the Mode switch's Light side switches the mode"
    (ctl.isSome && dm.themeSpec.styles == want.styles) ""
  -- `o`: generated again from the shown mode, undoable; the shown theme is unchanged
  let e := (go d1 [k 'm']).setThemeEd { ted (go d1 [k 'm']) with hint := "" }
  let ec := go e [k 'i']  -- an override in the dark mode
  let eo := go ec [k 'o']
  let ro := recipeOf eo
  ck "TH9: o generates the other mode again from the shown one"
    (ro.overrides .light == ((recipeOf ec).pairUp .dark ThemeEditor.takenNames).overrides .light &&
      eo.themeSpec.styles == ec.themeSpec.styles && (ted eo).undo.size == (ted ec).undo.size + 1)
    (ted eo).hint
  let eu := go eo [k 'z']
  ck "TH9: undo after o restores the other mode as it was"
    ((recipeOf eu).overrides .light == (recipeOf ec).overrides .light) ""

/-- The Pair view in cells. -/
def pairChecks (ck : Check) : IO Unit := do
  let s := go (designer .ideilDark) [k 'P']
  let rg := s.themeRegions
  let te := ted s
  let c := cacheOf s
  let o? := te.other?
  ck "TH9: P shows the scene in both modes side by side, the same size"
    (te.pairView && !rg.other.isEmpty && rg.preview.w == rg.other.w && rg.preview.x < rg.other.x &&
      (o?.any fun o => o.mode == .light && o.frame.cols == c.frame.cols &&
        o.frame.rows == c.frame.rows)) s!"{repr rg.preview} {repr rg.other}"
  -- the two previews differ only by mode: each is the same port's scene themed with its mode
  let same := match te.port, o? with
    | some p, some o =>
      dg (p.frame ThemeSpec.ideilDark) == dg c.frame &&
        dg (p.frame ThemeSpec.ideilLight) == dg o.frame && dg c.frame != dg o.frame
    | _, _ => false
  ck "TH9: the Pair view's previews are one scene themed with each mode" same ""
  -- drawn: the other preview's cells at its region (the terminal keeps their colours)
  let scr := render s s.cols s.rows
  let drawn := match o? with
    | some o => (List.range (min o.frame.rows rg.other.h)).all fun y =>
        (List.range (min o.frame.cols rg.other.w)).all fun x =>
          scr.get (rg.other.y + y) (rg.other.x + x) == o.frame.get y x
    | none => false
  ck "TH9: the terminal draws the other mode's cells at its preview" drawn ""
  ck "TH9: the probe row names both previews' modes"
    ((Screen.rowText scr rg.probe.y).contains "Dark ·" &&
      (Screen.rowText scr rg.probe.y).contains "Light · m shows and edits this mode") ""
  -- what only one mode has leaves the other preview as it was: an override of the shown mode,
  -- and the background of the mode the seeds were not picked in (the light one of IDEiL's recipe;
  -- the hues keep in the light mode the contrast they have on the dark background, so that one is
  -- shared)
  let (s0, cs) := s.setSlotStyle .tokString { fg := .rgb 0xE0 0x90 0x40 }
  let s0 := go (runJobs s0 cs) []
  ck "TH9: an override in the dark mode leaves the light preview as it was"
    (s0.themeSpec != s.themeSpec && ((ted s0).other?.map (dg ·.frame)) == o?.map (dg ·.frame)) ""
  let sl := go s [k 'm']
  let ol := (ted sl).other?
  let bg := ThemeRecipe.ideil.seeds.get .background .light
  let (s1, cs) := sl.setSeedColor .background ⟨bg.r - 8, bg.g - 4, bg.b⟩
  let s1 := go (runJobs s1 cs) []
  ck "TH9: an edit of the light background leaves the dark preview as it was"
    (s1.themeSpec != sl.themeSpec && (ol.any (·.mode == .dark)) &&
      ((ted s1).other?.map (dg ·.frame)) == ol.map (dg ·.frame) &&
      ((ted s1).other?.map (·.key)) == ol.map (·.key)) ""
  ck "TH9: in the light mode the light preview is on the right and is the one edited"
    (sl.themeRegions.preview.x > sl.themeRegions.other.x) ""
  -- a shared seed changes both
  let kw := ThemeRecipe.ideil.seeds.get .keyword .dark
  let (s2, cs) := s.setSeedColor .keyword ⟨kw.r, kw.g, kw.b - 40⟩
  let s2 := go (runJobs s2 cs) []
  let r2 := recipeOf s2
  let fresh := (r2.derive .light)
  let o2 := (ted s2).other?
  ck "TH9: an edit of a shared seed changes the other preview too, as a whole derive gives it"
    ((o2.map (dg ·.frame)) != o?.map (dg ·.frame) &&
      (((ted s2).otherFor?.map (·.2.1.styles)) == some fresh.styles) &&
      (match (ted s2).port, o2 with
        | some p, some o => dg (p.frame fresh) == dg o.frame
        | _, _ => false)) ""
  -- the tray's Pair control, by mouse
  let off := go s [k 'P']
  let t := off.themeRegions.tray
  let on := match ThemeEditor.pairCtl t.w with
    | some (x, _) => go off (ThDesigner.click (t.x + x + 1) (t.y + 2))
    | none => off
  ck "TH9: P again shows one preview; the tray's Pair control shows two again"
    (!(ted off).pairView && off.themeRegions.other.isEmpty && (ted off).other?.isNone &&
      (ted on).pairView && (ted on).other?.isSome) ""

/-- The other mode derived again only where an edit reaches equals a whole derive. -/
def otherDeriveChecks (ck : Check) : IO Unit := do
  let r := (ThemeSpec.dark2026.designRecipe).pairUp .dark
  let held := ThemeEditor.otherSpec r none
  let edits : Array (String × ThemeRecipe) := #[
    ("a shared seed", r.setSeed .keyword .dark ⟨0x40, 0x90, 0xF0⟩),
    ("the shown mode's background", r.setSeed .background .dark ⟨0x10, 0x10, 0x18⟩),
    ("the other mode's background", r.setSeed .background .light ⟨0xF4, 0xF0, 0xE8⟩),
    ("an override in the shown mode", r.setOverride .dark .tokString { fg := .rgb 1 2 3 }),
    ("an override in the other mode", r.setOverride .light .tokString { fg := .rgb 9 8 7 }),
    ("a link", (r.link? .codeLens .dim).getD r),
    ("a control", { r with tint := 50 })]
  for (n, r') in edits do
    let (_, sp, _) := ThemeEditor.otherSpec r' (some held)
    ck s!"TH9: the other mode after {n} equals a whole derive"
      (sp.styles == (r'.derive .light).styles) ""

/-- Following the macOS appearance. -/
def followChecks (ck : Check) : IO Unit := do
  let app (s : State) (light : Bool) : State := go s [.app (.appearance light)]
  -- in the designer: M follows with this pair
  let s := designer .ideilDark (gui := true)
  let s := app s false
  let f := go s [k 'M']
  ck "TH9: M follows the macOS appearance with the designer's pair"
    (f.themeFollow.on && (recipeOf f).follow && (recipeOf f).paired &&
      f.themeSpec.styles == ThemeSpec.ideilDark.styles) ""
  let l := app f true
  ck "TH9: the system turning light applies the light mode, live"
    ((recipeOf l).mode == .light && l.themeSpec.styles == ThemeSpec.ideilLight.styles) ""
  let d := app l false
  ck "TH9: and dark again the dark mode"
    ((recipeOf d).mode == .dark && d.themeSpec.styles == ThemeSpec.ideilDark.styles) ""
  -- edits of the pair are followed: a keyword seed changed, then the appearance changes
  let kw := ThemeRecipe.ideil.seeds.get .keyword .dark
  let (e, cs) := (d.select (.seed .keyword)).setSeedColor .keyword ⟨kw.r, kw.g, 0x20⟩
  let e := go (runJobs e cs) []
  let el := app e true
  ck "TH9: an edit of the pair is followed into the other mode"
    (el.themeSpec.styles == ((recipeOf e).derive .light).styles) ""
  -- following off: an appearance change changes nothing
  let o := go d [k 'M']
  let o2 := app o true
  ck "TH9: with following off an appearance change leaves the theme as it was"
    (!o.themeFollow.on && o2.themeSpec == o.themeSpec && o2.sysLight? == some true) ""
  -- outside the designer: the command, IDEiL's presets as a pair
  let g := app (base 140 40 .ideilDark (gui := true)) false
  let (g1, _) := feed g [.app (.command .themeFollowMac)]
  let g2 := app g1 true
  ck "TH9: Follow macOS Appearance on IDEiL Dark applies IDEiL Light when the system is light"
    (g1.themeFollow.on && g2.themeSpec.styles == ThemeSpec.ideilLight.styles) g2.themeSpec.name
  -- VS Code: a theme picked by hand while following is the theme for the present appearance
  let (g3, _) := feed g2 [.app (.command .themeLight2026)]
  let g4 := app g3 false
  let g5 := app g4 true
  ck "TH9: a theme picked while following becomes the theme for the present appearance (VS Code)"
    (g3.themeFollow.light == .spec .light2026 && g4.themeSpec.styles == ThemeSpec.ideilDark.styles
      && g5.themeSpec == ThemeSpec.light2026) g5.themeSpec.name
  let items := g3.themePickItems
  ck "TH9: the Color Theme pick offers Follow macOS appearance, on, and names the appearance"
    ((items.find? (·.label == "Follow macOS appearance")).any (·.detail == "on") &&
      ((g3.openThemePick.overlay.bind fun
        | .quickPick q => q.titleOverride?
        | _ => none).any (·.contains "macOS light appearance"))) ""
  -- a designer tab that holds the pair follows while another tab is active
  let t := go (designer .ideilDark (gui := true)) [.app (.appearance false), k 'M']
  let (t1, _) := feed t [.app (.command .nextTab)]
  let t2 := app t1 true
  let back := go t2 [.app (.command .nextTab)]
  ck "TH9: off the designer's tab the pair still follows, and the designer keeps it"
    (t1.cur.kind != .themeEditor && t2.themeSpec.styles == ThemeSpec.ideilLight.styles &&
      back.cur.kind == .themeEditor && (recipeOf back).mode == .light &&
      (recipeOf back).paired && (ted back).recipeWant?.isNone) s!"{t2.themeSpec.name}"
  -- the terminal never reads the appearance; the command says so
  let (tm, _) := feed (base 140 40 .ideilDark) [.app (.command .themeFollowMac)]
  ck "TH9: in the terminal Follow macOS Appearance says it needs the GUI"
    (!tm.themeFollow.on && tm.message.contains "needs the GUI") tm.message

/-- Every check of this module that runs in the stub suite. -/
def run (ck : Check) : IO Unit := do
  contrastChecks ck
  lineChecks ck
  fileChecks ck
  modeChecks ck
  pairChecks ck
  otherDeriveChecks ck
  followChecks ck

/-! ## The GUI with pixel chrome -/

/-- The designer open at `w × h` points on theme `sp`, its recipe ready, with the Pair view. -/
def pairAt (w h : Nat) (sp : ThemeSpec) : State :=
  ThPixel.feedG (ThDesigner.withRecipe (ThPixel.openAt w h sp)) [.focus true, k 'P']

/-- The Pair view in the GUI: two embeds, each the scene resolved with its own mode's palette; the
second leaves every host cell and tile as they are; the stores; the targets and presses. -/
def guiChecks (ck : Check) : IO Unit := do
  let s := pairAt 1440 900 .ideilDark
  let es := Draw.designerEmbeds s
  let te := ted s
  let ok := match es[0]?, es[1]?, te.port, te.otherFor? with
    | some e1, some e2, some p, some (_, osp, _) =>
      e1.w == e2.w && e1.h == e2.h && e1.x < e2.x && e1.y == e2.y &&
        dg e2.frame == dg ((p.frame osp).resolve (p.pal osp)) &&
        osp.styles == ThemeSpec.ideilLight.styles &&
        dg e1.frame == dg ((p.frame s.themeSpec).resolve (p.pal s.themeSpec))
    | _, _, _, _ => false
  let why := match es[0]?, es[1]?, te.port, te.otherFor? with
    | some e1, some e2, some p, some (_, osp, _) =>
      s!"{e1.x} {e1.y} {e1.w} {e1.h} / {e2.x} {e2.y} {e2.w} {e2.h}; \
        {dg e2.frame == dg ((p.frame osp).resolve (p.pal osp))} \
        {osp.styles == ThemeSpec.ideilLight.styles} \
        {dg e1.frame == dg ((p.frame s.themeSpec).resolve (p.pal s.themeSpec))}"
    | _, _, _, _ => "missing"
  ck "TH9 GUI: the Pair view embeds the scene twice, each resolved with its own mode's palette"
    (es.size == 2 && ok) s!"{es.size} embeds: {why}"
  -- no tile of an embed reaches past its points (a scene's grid is wider than the points it is
  -- composed at): with two previews one would draw over the other
  let overrun (t : State) : Array String := Id.run do
    let f := Draw.frame t
    let some g := t.pxGeom | return #["no geometry"]
    let mut bad := #[]
    for e in Draw.designerEmbeds t do
      for q in [0:f.tiles.size / 6] do
        let n (i : Nat) := f.tiles[6 * q + i]!
        if e.x ≤ n 4 && n 4 < e.x + e.w && e.y ≤ n 5 && n 5 < e.y + e.h then
          let right := n 4 + n 2 * g.cellW / 100
          if right > e.x + e.w + g.cellW / 100 then
            bad := bad.push s!"tile at {n 4} {n 5}, {n 2} cells, ends at {right} past {e.x + e.w}"
    return bad
  let bad := overrun s ++ overrun (ThPixel.feedG s [k 'P'])
  ck "TH9 GUI: no tile of an embedded scene reaches past the embed (one preview or two)"
    bad.isEmpty s!"{bad}"
  ck "TH9 GUI: the second embed's colours are resolved: no palette-relative colour reaches the host"
    (es[1]?.any fun e => e.frame.chrome.all fun op =>
      (Paint.opColor op).all fun (c, _, _) => c matches .rgb ..) ""
  -- the second embed under another palette: only its own rectangle changes
  if let (some e1, some e2, some p) := (es[0]?, es[1]?, te.port) then
    let alt := (p.frame .light2026).resolve (p.pal .light2026)
    let l := layout s
    let host := render s s.cols s.rows
    let f1 := PxFrame.screen s host l #[e1, e2]
    let f2 := PxFrame.screen s host l #[e1, { e2 with frame := alt }]
    let r := PxFrame.hostRect (l.px.get!.geom) host.cols host.rows e2
    let mut out := true
    let mut inn := false
    for i in [0:f1.rows] do
      for j in [0:f1.cols] do
        if f1.get i j != f2.get i j then
          if r.contains j i then inn := true else out := false
    ck "TH9 GUI: the other mode's palette leaves every host cell and tile as it was"
      (inn && out && f1.tiles == f2.tiles) ""
  -- the stores, at the two sizes TH15 measured
  for (w, h) in #[(1440, 900), (2560, 1440)] do
    let t := pairAt w h .dark2026
    let pr := (ThemeEditor.previewPt? t).getD {}
    let t := { t with hoverPt := some (pr.x + pr.w / 2, pr.y + pr.h / 2) }
    let f := Draw.frame t
    let (o, b, n) := (f.chrome.size, Draw.poolBytes f, f.tiles.size / 6)
    IO.println s!"  TH9 caps at {w} × {h} pt with the Pair view: {o} ops, {b} pool bytes, \
      {n} tiles (stores {Draw.opStore}, {Draw.textPool}, {Draw.tileStore})"
    ck s!"TH9 GUI: the Pair view's frame fits the GUI's stores at {w} × {h} pt"
      (o < Draw.opStore && b < Draw.textPool && n < Draw.tileStore &&
        (Draw.designerEmbeds t).size == 2) s!"{o} ops, {b} bytes, {n} tiles"
  -- the targets, and presses on them
  let names := (PxThemeEd.targets s).map (·.1)
  ck "TH9 GUI: the Mode switch, Follow macOS, Pair and the second preview are targets"
    (#["theme.mode:dark", "theme.mode:light", "theme.follow", "theme.pair",
      "theme.preview.other"].all names.contains) ""
  let s1 := (ThPixel.clickAt? s "theme.pair").getD s
  let s2 := (ThPixel.clickAt? s1 "theme.mode:light").getD s1
  ck "TH9 GUI: a press on Pair shows one preview; on the Mode switch's Light side the light mode"
    (!(ted s1).pairView && (Draw.designerEmbeds s1).size == 1 &&
      (recipeOf s2).mode == .light && s2.themeSpec.styles == ThemeSpec.ideilLight.styles) ""
  let s3 := (ThPixel.clickAt? s "theme.follow").getD s
  ck "TH9 GUI: a press on Follow macOS follows the appearance with the pair"
    (s3.themeFollow.on && (recipeOf s3).follow) ""
  -- the pixel layer draws the Mode switch's shown side filled and the Pair control marked
  let ops := PxThemeEd.ops s
  ck "TH9 GUI: the header draws the Mode switch and Follow macOS, the tray the Pair control"
    (["Dark", "Light", "Follow macOS", "Pair  P"].all fun t =>
      ops.any fun | .text _ _ x .. => x == t | _ => false) ""

/-- The loop's read of the system's appearance: while following it, a change of what the backend
reads applies the matching mode in the next step; while not following nothing is read. -/
def loopChecks (ck : Check) : IO Unit := do
  let s := ThPixel.feedG (ThDesigner.withRecipe (ThPixel.openAt 1440 900 .ideilDark))
    [.focus true, .app (.appearance false), k 'M']
  let (_, b) ← PixelChrome.pxShell 1440 900
  let light ← IO.mkRef false
  let reads ← IO.mkRef 0
  let b := { b with systemLight := do reads.modify (· + 1); return some (← light.get) }
  IdeilGui.appearAt.set 0
  let some sh ← IdeilGui.step b {} { st := s } | ck "TH9 loop: a shell" false ""; return
  light.set true
  IdeilGui.appearAt.set 0
  let some sh ← IdeilGui.step b {} sh | ck "TH9 loop: a step" false ""; return
  ck "TH9 loop: the system turning light applies the light mode in the next step"
    (sh.st.themeSpec.styles == ThemeSpec.ideilLight.styles && sh.st.sysLight? == some true)
    sh.st.themeSpec.name
  -- following off: nothing is read, nothing changes
  let off := ThPixel.feedG sh.st [k 'M']
  let n0 ← reads.get
  light.set false
  IdeilGui.appearAt.set 0
  let some sh2 ← IdeilGui.step b {} { sh with st := off } | ck "TH9 loop: a step" false ""; return
  ck "TH9 loop: with following off the appearance is not read and the theme stays"
    ((← reads.get) == n0 && sh2.st.themeSpec == off.themeSpec) ""

/-- The checks on the scenes (the th-only stage). -/
def runAll (ck : Check) : IO Unit := do
  guiChecks ck
  loopChecks ck

/-- The timing of the Pair view under the timing lock, at 1440 × 900 and 2560 × 1440 points,
against the record's budgets (section 14): a seed nudge with the Pair view (both previews: the
other mode derived again and drawn) and with one preview, a nudge of the shown mode's own
background (the other preview kept) with both and with one preview, the window frame with two
embeds and with one, the live resize with both, and the parts of the difference (the other mode
derived again, its scene drawn and resolved). Reported with the load average; no budget fails the
check (the end of the round re-measures on a quiet machine). -/
def runTiming (ck : Check) : IO Unit := do
  let mut lines : Array String := #[]
  for (w, h) in #[(1440, 900), (2560, 1440)] do
    let one := ThPixel.feedG (ThDesigner.withRecipe (ThPixel.openAt w h .ideilDark))
      [.focus true]
    let two := ThPixel.feedG one [k 'P']
    let kw := ThemeRecipe.ideil.seeds.get .keyword .dark
    let nudge (s0 : State) (i : Nat) : Nat :=
      let (s, _) := s0.setSeedColor .keyword ⟨kw.r, kw.g, kw.b - (i % 5).toUInt8 - 1⟩
      let (s, _) := kick s
      (cacheOf s).shown.cols + ((ted s).other?.map (·.shown.cols)).getD 0
    let lightBg := go two [k 'm']
    let lightOne := go lightBg [k 'P']
    let bg := ThemeRecipe.ideil.seeds.get .background .light
    let own (s0 : State) (i : Nat) : Nat :=
      let (s, _) := s0.setSeedColor .background ⟨bg.r - (i % 5).toUInt8 - 1, bg.g, bg.b⟩
      let (s, _) := kick s
      (cacheOf s).shown.cols + ((ted s).other?.map (·.shown.cols)).getD 0
    let pr := (ThemeEditor.previewPt? two).getD ⟨0, 0, 1, 1⟩
    let at_ (s : State) (i : Nat) : State :=
      { s with hoverPt := some (pr.x + (i * 37) % pr.w, pr.y + (i * 23) % pr.h) }
    let frame2 (i : Nat) : Nat := (Draw.frame (at_ two i)).chrome.size
    let frame1 (i : Nat) : Nat := (Draw.frame (at_ one i)).chrome.size
    let live (i : Nat) : Nat :=
      let s := PxFrame.sized two (w - 40 - i % 7) h
      let (s, _) := kick s (live := true)
      (cacheOf s).shown.cols + ((ted s).other?.map (·.shown.cols)).getD 0
    let probeOther (i : Nat) : Nat :=
      let r := recipeOf two
      let r := r.setSeed .keyword .dark ⟨kw.r, kw.g, kw.b - (i % 5).toUInt8 - 1⟩
      (ThemeEditor.otherSpec r (ted two).otherFor?).2.1.styles.size
    let probeFrame (i : Nat) : Nat :=
      match (ted two).port with
      | some p => ((p.frame (if i % 2 == 0 then .ideilLight else .light2026)).resolve
          (p.pal .ideilLight)).cols
      | none => 0
    let (load, r) ← ThProv.withTimingLock (owner := "TH9 (LeanTests/ThPair.lean timing)") do
      let _ ← ThProv.timeRuns 5 (nudge two)
      let a ← ThProv.timeRuns 30 (nudge two)
      let b ← ThProv.timeRuns 30 (nudge one)
      let c ← ThProv.timeRuns 30 (own lightBg)
      let d ← ThProv.timeRuns 30 frame2
      let e ← ThProv.timeRuns 30 frame1
      let f ← ThProv.timeRuns 20 live
      let g ← ThProv.timeRuns 30 (own lightOne)
      let x ← ThProv.timeRuns 30 probeOther
      let y ← ThProv.timeRuns 30 probeFrame
      return (← ThProv.loadAvg, #[a, b, c, d, e, f, g, x, y].map ThProv.stats)
    let fmt (i : Nat) : String := let (a, b) := r.getD i (0, 0); s!"{a} / {b} ms"
    let over (i : Nat) (budget : Float) : String :=
      if (r.getD i (0, 0)).2 > budget then s!" (p95 over the {budget} ms budget)" else ""
    let added := (r.getD 3 (0, 0)).1 - (r.getD 4 (0, 0)).1
    lines := lines.push s!"TH9 timing ({w} × {h} pt, each preview {pr.w} × {pr.h}, median / p95, \
      load {load}): seed nudge with the Pair view {fmt 0}{over 0 4}, with one preview {fmt 1}\
      {over 1 4} (of the difference: the other mode derived again {fmt 7}, drawn and resolved \
      {fmt 8}); the light mode's own background with the Pair view {fmt 2}{over 2 4}, with one \
      preview {fmt 6}{over 6 4}; window frame with two embeds {fmt 3}, with one {fmt 4}, the \
      second adds {added} ms\
      {if added > 0.5 then " (over the 0.5 ms budget)" else ""}; live resize of both previews \
      {fmt 5}{over 5 4}"
  for l in lines do IO.println l
  ck "TH9: the Pair view's timing reported" true ""

end ThPair
