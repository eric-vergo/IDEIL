/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.ThemeFile
import LeanTests.Support
import LeanTests.ThDesigner
import LeanTests.ThPixel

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

/-- The checks on the scenes (the th-only stage). -/
def runAll (_ck : Check) : IO Unit := pure ()

/-- The timing of the Pair view (the th-only stage). -/
def runTiming (_ck : Check) : IO Unit := pure ()

end ThPair
