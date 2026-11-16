/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeRecipe
import Ideil.UI.App
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# Theme rule and recipe tests

Run from `LeanTests/Gui.lean`'s `main`. Checks of `Ideil/UI/ThemeRules.lean` and
`Ideil/UI/ThemeRecipe.lean`:

1. the rule table: every slot that draws a colour has a rule for it; every anchor keeps its seed;
   links point at earlier slots, make no cycle, and no background reads a foreground;
2. Fit then derive reproduces every shipped preset exactly (overrides where the rules do not
   reach), and Fit finds no override in IDEiL Dark;
3. derive then Fit returns the recipe: IDEiL's own, recipes Fit made of the presets, and seeded
   random recipes with controls, overrides, a pin and a link, in both native modes;
4. the `#@` lines: printing then reading gives the recipe back, a theme file with them still reads
   with no ignored line, and lines the reader does not understand are reported;
5. contrast: every declared pair of IDEiL Dark and IDEiL Light meets its target (the two shadows,
   which no colour below a dark background can make 3:1, are listed), with the closest pairs
   printed; every derived text and mark of seeded random recipes meets its minimum on its surfaces
   wherever white or black does;
6. changing one seed changes exactly the slots it feeds, and nothing outside what it can affect;
7. the Fix the designer runs (`ThemeRecipe.fixOn`, as `fixLive` calls it on a slot's colours):
   Dark 2026's text on the selection (3.94:1) reaches 4.5 by lightness alone, a default foreground
   becomes an override, a pinned slot is left alone;
8. the other mode's re-solve, the per-page counts, the presets and the Color Theme pick;
9. a fidelity report of the default seeds against Dark 2026 and Light 2026 (ΔE OK per slot; report
   only) and the time Fit takes.
-/

namespace ThRecipe

open Ideil.Core Ideil.Core.Color Ideil.Term Ideil.UI Ideil.UI.ThemeRules
open LeanTests.Support (Check)

/-- The designer's one-click Fix (`ThemeRecipe.fixOn`, the function `f`, the card's Fix and the
Check page call) on slot `fg`'s foreground drawn on slot `bg`'s surface (`ThemeRecipe.surfaceIn`,
with `onFg` its foreground) in `sp`, the colours measured as a scene draws them. -/
def fixLive (r : ThemeRecipe) (sp : ThemeSpec) (fg bg : ThemeSlot) (target : Float)
    (onFg : Bool := false) : ThemeRecipe.FixResult :=
  match drawnFg? sp fg, ThemeRecipe.surfaceIn sp bg onFg with
  | some f, some b => r.fixOn sp fg false f b target
  | _, _ => .notExplicit

/-- `fixLive` on the recipe's own theme: the recipe with the pair fixed, or unchanged when Fix
leaves it alone. -/
def fixLiveR (r : ThemeRecipe) (fg bg : ThemeSlot) (target : Float) : ThemeRecipe :=
  match fixLive r (r.derive r.mode) fg bg target with
  | .fixed r' _ _ => r'
  | _ => r

/-- A seeded stream of numbers, so that every run checks the same inputs. -/
private structure Gen where
  g : StdGen

/-- A natural number in `[lo, hi]`. -/
private def Gen.nat (s : Gen) (lo hi : Nat) : Nat × Gen :=
  let (n, g) := randNat s.g lo hi
  (n, ⟨g⟩)

/-- A random 8-bit colour. -/
private def Gen.rgb (s : Gen) : Rgb × Gen :=
  let (r, s) := s.nat 0 255
  let (g, s) := s.nat 0 255
  let (b, s) := s.nat 0 255
  (⟨r.toUInt8, g.toUInt8, b.toUInt8⟩, s)

/-- An element of a non-empty list. -/
private def Gen.pick {α : Type} [Inhabited α] (s : Gen) (xs : List α) : α × Gen :=
  let (i, s) := s.nat 0 (xs.length - 1)
  (xs[i]!, s)

/-- A background for mode `m`: dark (luminance low) or light. -/
private def Gen.background (s : Gen) (m : ThemeMode) : Rgb × Gen :=
  let (v, s) := s.nat 0 40
  let (t, s) := s.nat 0 12
  let base := if m == .dark then 10 + v else 255 - v / 2
  let ch (k : Nat) : UInt8 := (if m == .dark then base + k else base - k).toUInt8
  (⟨ch 0, ch (t / 2), ch t⟩, s)

/-- A random recipe: seeds, controls, native mode. -/
private def Gen.recipe (s : Gen) : ThemeRecipe × Gen := Id.run do
  let mut s := s
  let (n, s1) := s.pick [ThemeMode.dark, .light]
  s := s1
  let mut seeds := Seeds.ideil
  for sd in Seed.all do
    if sd == .background then
      let (d, s2) := s.background .dark
      let (l, s3) := s2.background .light
      seeds := (seeds.set .background .dark d).set .background .light l
      s := s3
    else
      let (c, s2) := s.rgb
      seeds := seeds.set sd n c
      s := s2
  let (ct, s4) := s.pick [Contrast.normal, .high]
  let (ti, s5) := s4.pick ThemeRecipe.tintGrid
  let (sp, s6) := s5.pick ThemeRecipe.spreadGrid
  return ({ native := n, mode := n, seeds, contrast := ct, tint := ti, spread := sp }, s6)

/-- `r` in normal form: what Fit makes of its own derived spec. -/
private def normal (r : ThemeRecipe) : ThemeRecipe :=
  ThemeRecipe.fit (r.derive r.native) r.native r

/-- Whether derive then Fit gives `r` back. -/
private def roundTrips (r : ThemeRecipe) : Bool :=
  ThemeRecipe.fit (r.derive r.native) r.native r == r

/-- The slots whose style differs between two specs. -/
private def diff (a b : ThemeSpec) : Array ThemeSlot :=
  ThemeSlot.all.filter fun sl => a.get sl != b.get sl

/-- A colour rotated in hue by `deg` degrees at the same lightness and chroma. -/
private def rotate (c : Rgb) (deg : Float) : Rgb :=
  let l := c.toOkLch
  Rgb.ofOkLch { l with h := l.h + deg - (if l.h + deg ≥ 360 then 360 else 0) }

/-- The keys of some slots, for messages. -/
private def keys (xs : Array ThemeSlot) : String := ", ".intercalate (xs.map (·.key)).toList

/-- A ratio with two decimals. -/
private def r2 (x : Float) : String := toString ((x * 100).round / 100)

/-- The presets Fit is checked on: the eight of `ThemeSpec.presets`, the terminal's Dark+ and the
terminal's Dark 2026, each with the mode it is in. -/
private def fitted : Array (ThemeSpec × ThemeMode) :=
  ThemeSpec.presets.map (fun sp =>
    (sp, if sp.name.startsWith "Light" || sp.name == "IDEiL Light" then ThemeMode.light
      else .dark)) ++
  #[(ThemeSpec.darkPlus, .dark), (ThemeSpec.dark2026Term, .dark)]

/-- The shadows: a mark that no colour below a dark background can make 3:1 (and that VS Code
draws as a shadow, not a line). -/
private def shadows : Array ThemeSlot := #[.scrollbarShadow, .widgetShadow]

/-- The rule table, its anchors and links. -/
private def tableChecks (ck : Check) : IO Unit := do
  let unruled := ThemeSlot.all.filter fun sl =>
    let r := rule sl
    (sl.paints.usesFg && r.fg == .none &&
      ![ThemeSlot.tokSymbol, .tokIdent, .tokText, .currentLineBorder].contains sl) ||
    (sl.paints.usesBg && r.bg == .none)
  ck "TH3: every slot has a rule for each colour it draws (the plain-text tokens keep the default; \
      so does the current line's border, as VS Code's presets with a line background do)"
    unruled.isEmpty (keys unruled)
  let anchorsOk := Seed.all.all fun s =>
    match s.anchor, s with
    | (sl, .bg), .background => (rule sl).bg == .step .s0
    | (sl, .fg), _ => match (rule sl).fg with
      | .seed s' t => s' == s && t.asIs
      | _ => false
    | _, _ => false
  ck "TH3: every seed's anchor slot keeps it as picked" anchorsOk ""
  let deep := ThemeSlot.all.filter fun sl =>
    (linkDepth fuelSlots sl .fg).isNone || (linkDepth fuelSlots sl .bg).isNone
  ck "TH3: the rule table has no link cycles" deep.isEmpty (keys deep)
  let backward := ThemeSlot.all.filter fun sl =>
    ((rule sl).fg.links ++ (rule sl).bg.links).any (·.1.index ≥ sl.index)
  ck "TH3: every link points at an earlier slot" backward.isEmpty (keys backward)
  let bgReadsFg := ThemeSlot.all.filter fun sl =>
    (rule sl).bg.links.any (·.2 == .fg) ||
      match (rule sl).bg with
      | .text _ | .seed .. => true
      | _ => false
  ck "TH3: no background rule reads a foreground" bgReadsFg.isEmpty (keys bgReadsFg)
  let described := ThemeSlot.all.all fun sl =>
    !(ThemeRecipe.ideil.source .dark sl).isEmpty
  ck "TH3: every slot has a source description" described ""

/-- Fit on every preset, and the round trips. -/
private def fitChecks (ck : Check) : IO Unit := do
  let mut report := #[]
  let mut allExact := true
  for (sp, m) in fitted do
    let t0 : Nat ← IO.monoMsNow
    let r := ThemeRecipe.fit sp m
    let t1 : Nat ← IO.monoMsNow
    let exact := r.derive m == sp.complete
    allExact := allExact && exact
    report := report.push
      s!"{sp.name} ({m.key}): {r.overrideCount m} overrides, {r.links.size} links, {t1 - t0} ms"
    ck s!"TH3: Fit then derive reproduces {sp.name} ({m.key}) exactly" exact ""
  IO.println s!"  TH3 Fit: {"; ".intercalate report.toList}"
  let r := ThemeRecipe.fit .ideilDark .dark
  ck "TH3: Fit of IDEiL Dark is IDEiL's recipe (no override)" (r == ThemeRecipe.ideil)
    s!"{r.overrideCount .dark} overrides"
  ck "TH3: derive then Fit returns IDEiL's recipe" (roundTrips ThemeRecipe.ideil) ""
  -- a recipe Fit made of a preset is in normal form
  let presetsOk := fitted.all fun (sp, m) => roundTrips (ThemeRecipe.fit sp m)
  ck "TH3: derive then Fit returns the recipe Fit made of each preset" presetsOk ""
  -- seeded random recipes with overrides, a pin and a link, in both native modes
  let mut g : Gen := ⟨mkStdGen 7⟩
  let mut bad := #[]
  for i in [0:12] do
    let (r, g1) := g.recipe
    let (c, g2) := g1.rgb
    let (k, g3) := g2.nat 0 (ThemeSlot.all.size - 1)
    g := g3
    let sl := ThemeSlot.all[k]!
    -- an override of a slot that is no anchor, a pinned slot, a link
    let r := if Seed.all.any (·.anchor.1 == sl) then r
      else r.setOverride r.native sl { (r.derive r.native).get sl with fg := ofRgb c }
    let r := (r.pin .gutter)
    let r := ((r.link? .codeLens .dim).getD r)
    let r := normal r
    if !roundTrips r then bad := bad.push i
  ck "TH3: derive then Fit returns seeded random recipes (overrides, a pin, a link)" bad.isEmpty
    s!"cases {bad}"

/-- The `#@` lines. -/
private def lineChecks (ck : Check) : IO Unit := do
  let rich := ((ThemeRecipe.ideil.setOverride .light .tokKeyword
      { fg := .rgb 1 2 3, bold := true }).pin .gutter |>.link? .codeLens .dim).getD
    ThemeRecipe.ideil
  let rich := { rich with nameDark := "My = theme", contrast := .high, tint := 50, mode := .light }
  let back (r : ThemeRecipe) := (ThemeRecipe.ofLines r.toLines).1 == some r
  let fromPresets := fitted.all fun (sp, m) => back (ThemeRecipe.fit sp m)
  ck "TH3: #@ lines round trip (IDEiL, a rich recipe, every preset's Fit)"
    (back ThemeRecipe.ideil && back rich && fromPresets) ""
  -- a theme file: the slot lines then the recipe lines
  let file := ThemeSpec.toLines (rich.derive .light) ++ rich.toLines
  let (sp, ignored) := ThemeSpec.ofLinesReport file
  ck "TH3: a theme file with #@ lines reads the same and reports no ignored line"
    (sp == (rich.derive .light).complete && ignored.isEmpty &&
      (ThemeRecipe.ofLines file).1 == some rich) s!"{ignored}"
  let noisy := #[ThemeRecipe.header, "#@ tint = lots", "#@ seed.accent = #12345", "#@ shade = 3",
    "editor.text = #FFFFFF", "#@ pin = nowhere", "#@ link.editor.gutter = editor.gutter"]
  let (r?, badLines) := ThemeRecipe.ofLines noisy
  ck "TH3: #@ lines it does not understand are reported, the rest read"
    (r? == some ThemeRecipe.ideil && badLines == #[2, 3, 4, 6, 7]) s!"{badLines}"
  ck "TH3: a file without the #@ header has no recipe"
    ((ThemeRecipe.ofLines #["#@ tint = 50", "name = x"]).1.isNone) ""

/-- Contrast of the derived themes. -/
private def contrastChecks (ck : Check) : IO Unit := do
  for (sp, m) in [(ThemeSpec.ideilDark, ThemeMode.dark), (ThemeSpec.ideilLight, .light)] do
    let fails := failures sp
    let real := fails.filter fun p => !shadows.contains p.fg
    ck s!"TH3: every declared pair of {sp.name} meets its target ({m.key})" real.isEmpty
      (", ".intercalate (real.map fun p => s!"{p.fg.key} on {p.surface.key} {r2 p.ratio}").toList)
    let worst := (declaredPairs sp).qsort fun a b => a.ratio / a.target < b.ratio / b.target
    IO.println (s!"  TH3 {sp.name}: {(declaredPairs sp).size} declared pairs; closest: " ++
      ", ".intercalate ((worst.extract 0 8).map fun p =>
        s!"{p.fg.key} on {p.surface.key} {r2 p.ratio}/{r2 p.target}").toList)
  -- random seeds: every text or mark rule meets its minimum where the extreme does
  let mut g : Gen := ⟨mkStdGen 11⟩
  let mut misses := #[]
  let mut checked := 0
  let mut infeasible := 0
  for _ in [0:10] do
    let (r, g1) := g.recipe
    g := g1
    for m in ThemeMode.all do
      let sp := r.derive m
      for sl in ThemeSlot.all do
        let minT? : Option Float := match ((rule sl).fg.inMode m) with
          | .text t | .seed _ t => some (t.minimum r.contrast)
          | _ => none
        let bgs := (drawnOn (fun s => (sp.get s).bg) sl).filterMap fun su =>
          (rgbOf? (sp.get su).bg).map (su, ·)
        -- white or black meets every surface at once (else the surfaces straddle the colour)
        let feasible (t : Float) := bgs.all (fun (_, b) => contrast Rgb.white b ≥ t) ||
          bgs.all (fun (_, b) => contrast Rgb.black b ≥ t)
        match minT?, rgbOf? (sp.get sl).fg with
        | some minT, some f =>
          if feasible minT then
            for (su, b) in bgs do
              checked := checked + 1
              if contrast f b < minT - 0.0001 then
                misses := misses.push s!"{sl.key} on {su.key} {r2 (contrast f b)} < {minT}"
          else infeasible := infeasible + 1
        | _, _ => pure ()
  IO.println (s!"  TH3 random recipes: {checked} derived text and mark pairs checked; " ++
    s!"{infeasible} slots whose surfaces no single colour can meet")
  ck "TH3: derived text and marks meet their minimum on every surface where a colour can"
    misses.isEmpty (", ".intercalate (misses.extract 0 6).toList)

/-- One seed changed. -/
private def feedChecks (ck : Check) : IO Unit := do
  let base := ThemeRecipe.ideil
  for m in ThemeMode.all do
    let d := base.derive m
    let mut wrong := #[]
    for s in Seed.all do
      let c := base.seeds.get s m
      let c' := if s == .background then
          (if m == .dark then ⟨0x22, 0x20, 0x1C⟩ else ⟨0xF4, 0xF0, 0xE8⟩) else rotate c 120
      let d' := (base.setSeed s m c').derive m
      let changed := diff d d'
      let fed := feeds s
      -- a fed slot may stay put only where its target holds it at white or black
      let extreme (sp : ThemeSpec) (sl : ThemeSlot) : Bool :=
        [(sp.get sl).fg, (sp.get sl).bg].any fun c => c == ofRgb Rgb.white || c == ofRgb Rgb.black
      let still := fed.filter (!changed.contains ·)
      -- what changes besides the fed slots is solved on a surface the seed feeds (the border on
      -- the accent's solid fill of a selected row)
      let exact := if s == .background then changed.all (affects s).contains
        else changed.all (affects s).contains && still.all fun sl => extreme d sl && extreme d' sl
      if !still.isEmpty then
        IO.println s!"  TH3 {m.key}: {s.key} feeds {keys still}, held at white or black"
      if !exact then
        wrong := wrong.push (s!"{s.key}: changed {changed.size} fed {fed.size} " ++
          s!"(extra {keys (changed.filter (!fed.contains ·))}; " ++
          s!"unchanged {keys (fed.filter (!changed.contains ·))})")
    ck s!"TH3: changing one seed changes exactly the slots it feeds ({m.key})" wrong.isEmpty
      ("; ".intercalate wrong.toList)
  ck "TH3: the background feeds every neutral; the accent its fills and marks"
    ((feeds .background).contains .sidebar && (feeds .background).contains .editor &&
      (feeds .accent).contains .selection && (feeds .accent).contains .button &&
      !(feeds .accent).contains .tokKeyword) ""

/-- The Fix. -/
private def fixChecks (ck : Check) : IO Unit := do
  let r := ThemeRecipe.fit .dark2026 .dark
  let pairRatio (sp : ThemeSpec) (fg bg : ThemeSlot) : Float :=
    match drawnFg? sp fg, rgbOf? (sp.get bg).bg with
    | some f, some b => contrast f b
    | _, _ => 0
  let before := pairRatio .dark2026 .editor .selection
  let fixed := fixLiveR r .editor .selection 4.5
  let sp := fixed.derive .dark
  let after := pairRatio sp .editor .selection
  let f0 := (rgbOf? (ThemeSpec.dark2026.get .editor).fg).getD Rgb.black
  let f1 := (rgbOf? (sp.get .editor).fg).getD Rgb.black
  let (l0, l1) := (f0.toOkLch, f1.toOkLch)
  ck "TH3: Dark 2026 reports text on the selection at 3.94:1 as a failure"
    ((failures .dark2026).any fun p => p.fg == .editor && p.surface == .selection &&
      p.ratio < 3.95 && p.ratio > 3.93) s!"{r2 before}"
  -- the slots that follow the editor's text by a link follow it; nothing else changes
  let others := (diff sp .dark2026).filter (· != .editor)
  ck "TH3: Fix raises it to 4.5 by lightness alone; only the slots that follow it change with it"
    (after ≥ 4.5 && before < 4.5 && Float.abs (l1.c - l0.c) < 0.01 &&
      (diff sp .dark2026).contains .editor &&
      others.all fun sl => (sp.get sl).fg == (sp.get .editor).fg)
    s!"{r2 before} → {r2 after}, C {l0.c} → {l1.c}, also {keys others}"
  -- a default foreground (Dark 2026's identifiers) becomes an override
  let r' := r.setOverride .dark .selection { bg := .rgb 0x70 0x70 0x70 }
  let fixedIdent := fixLiveR r' .tokIdent .selection 4.5
  ck "TH3: Fix of a default foreground makes it an override"
    ((r'.override? .dark .tokIdent).isNone &&
      ((fixedIdent.override? .dark .tokIdent).bind fun st => rgbOf? st.fg).isSome &&
      pairRatio (fixedIdent.derive .dark) .tokIdent .selection ≥ 4.5) ""
  let pinned := r.pin .editor
  ck "TH3: Fix never moves a pinned slot" (fixLiveR pinned .editor .selection 4.5 == pinned) ""
  ck "TH3: a pair that meets its target is left alone"
    (fixLiveR fixed .editor .selection 4.5 == fixed) ""

/-- The other mode, the counts, the presets, the pick. -/
private def otherChecks (ck : Check) : IO Unit := do
  -- re-solve the light mode from the dark one: a pinned slot is copied, a text override keeps its
  -- contrast on its surface
  let r := (ThemeRecipe.ideil.setOverride .dark .tokNumber { fg := .rgb 0x40 0xE0 0x90 }).pin .dim
  let p := r.pair .dark
  let l := p.derive .light
  let numOk := match rgbOf? (l.get .tokNumber).fg, rgbOf? (l.get .editor).bg with
    | some f, some b => contrast f b ≥ 4.5 && relLum f < relLum b
    | _, _ => false
  ck "TH3: the other mode re-solves an override's lightness and copies a pinned slot"
    (numOk && p.override? .light .dim == r.override? .dark .dim) ""
  -- the counts on the page tabs
  let sp := ThemeSpec.dark2026
  let total := (ThemeSlot.Tab.all.map (failuresOnTab sp)).foldl (· + ·) 0
  ck "TH3: the per-page counts add up to every failing declared pair"
    (total == (failures sp).size && failuresOnTab sp .palette == 0 &&
      failuresOnTab sp .check == 0 && failuresOnTab .ideilDark .syntax == 0) s!"{total}"
  -- the presets
  ck "TH3: presets: VS Code's exact ones, then IDEiL Dark and IDEiL Light"
    (ThemeSpec.presets.map (·.name) == #["Dark 2026", "Dark Modern", "Dark+",
      "Dark (16 colours)", "Light+", "Light 2026", "IDEiL Dark", "IDEiL Light"] &&
     ThemeSpec.ideilDark.isComplete && ThemeSpec.ideilLight.isComplete &&
     ThemeSpec.recipe? .ideilDark == some (ThemeRecipe.ideil, .dark) &&
     (ThemeSpec.recipe? .ideilLight).map (·.2) == some .light &&
     (ThemeSpec.recipe? .dark2026).isNone) ""
  let s : State := State.ofDoc { buf := Buffer.ofLines #["def a := 1"] } 80 24
  let g := { s with isGui := true }.initTheme {}
  let labels := match g.openThemePick.overlay with
    | some (.quickPick q) => q.items.map PickItem.label
    | _ => #[]
  let (g1, _) := Command.run .themeIdeilDark g
  let (g2, _) := Command.run .themeIdeilLight g1
  ck "TH3: the Color Theme pick lists IDEiL Dark and IDEiL Light; their commands apply them"
    (labels.contains "IDEiL Dark" && labels.contains "IDEiL Light" &&
      g.themeSpec == .dark2026 && g1.themeSpec == .ideilDark && g2.themeSpec == .ideilLight &&
      Command.themeIdeilDark.title == "Preferences: IDEiL Dark Theme") s!"{labels}"

/-- ΔE OK of the default seeds against a VS Code preset (report only). -/
private def fidelity (ours vs : ThemeSpec) : String := Id.run do
  let mut ds : Array (Float × String) := #[]
  for sl in ThemeSlot.all do
    for (a, b) in [((ours.get sl).fg, (vs.get sl).fg), ((ours.get sl).bg, (vs.get sl).bg)] do
      match rgbOf? a, rgbOf? b with
      | some x, some y => ds := ds.push (deltaEOK x.toOkLab y.toOkLab, sl.key)
      | _, _ => pure ()
  let n := ds.size.toFloat
  let mean := (ds.foldl (fun a (d, _) => a + d) 0) / (if n == 0 then 1 else n)
  let worst := ds.qsort (fun a b => a.1 > b.1)
  let under := (ds.filter (·.1 ≤ jnd)).size
  return s!"{ds.size} colours, mean ΔE OK {r2 mean}, {under} within {jnd}; largest " ++
    ", ".intercalate ((worst.extract 0 5).map fun (d, k) => s!"{k} {r2 d}").toList

/-- Run every check. -/
def run (ck : Check) : IO Unit := do
  tableChecks ck
  fitChecks ck
  lineChecks ck
  contrastChecks ck
  feedChecks ck
  fixChecks ck
  otherChecks ck
  IO.println s!"  TH3 fidelity, IDEiL Dark vs Dark 2026: {fidelity .ideilDark .dark2026}"
  IO.println s!"  TH3 fidelity, IDEiL Light vs Light 2026: {fidelity .ideilLight .light2026}"
  let t0 ← IO.monoMsNow
  let n ← (pure ((ThemeRecipe.ideil.setSeed .accent .dark ⟨1, 2, 3⟩).derive .dark).styles.size :
    IO Nat)
  let t1 ← IO.monoMsNow
  IO.println s!"  TH3 timing: derive of {n} slots {t1 - t0} ms"

end ThRecipe
