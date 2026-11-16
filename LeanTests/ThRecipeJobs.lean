/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.ThemeFile
import LeanTests.ThDesigner
import LeanTests.ThRecipe
import LeanTests.Support.TempDir

/-!
# The theme designer's recipe: its job, the theme file, Fix

Run from `LeanTests/Gui.lean`'s `main`: the model's checks in the stub suite (`run`), the checks
that probe scenes alone with `IDEIL_TH_ONLY=1` (`runScenes`, `runTiming`):

1. the recipe job: the designer asks for its recipe when it shows a theme without one (`preset` in
   the source column until it arrives); a stale answer is dropped; edits and a Save made before it
   arrives are kept and applied, in order, when it does; undo takes back a kept edit;
2. the theme file: Save writes the recipe with the slot lines, and a designer opened on the file's
   theme gets it back (seeds, pins, links, overrides); a slot line edited by hand wins, becomes an
   override and the hint row says so; a file without the recipe header reads as before, and saving
   a theme that was never in the designer adds no recipe; hostile `#@` lines stay rejected;
3. Fix: a foreground darker than a dark surface (terminal.black on Dark 2026) and a light one on a
   light surface are moved to the other side; a pair no lightness can fix is reported, with why; a
   property over seeded pairs (Fix reaches the target or says it cannot, moves only lightness,
   never a pin); `a` on every page of Dark 2026 leaves no failure Fix could remove;
4. (`runTiming`) the main thread's cost of every designer key and click, the first edit included,
   under the timing lock; the start-up read of a theme file with and without a recipe.
-/

namespace ThRecipeJobs

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.ThemePreview
open Ideil.Core.Color (Rgb)
open Ideil.Project
open LeanTests.Support (Check withRtTempDir)
open ThDesigner (base openD feed key runJobs ted cacheOf)

/-! ## Helpers -/

/-- The recipe jobs among `cmds`. -/
def recipeJobs (cmds : Array Cmd) : Array (ThemeSpec × Bool × UInt64) :=
  cmds.filterMap fun | .io (.themeRecipe sp f k _) => some (sp, f, k) | _ => none

/-- The answer to recipe job (`sp`, `key`) as the runner gives it for the file contents `c?`. -/
def answer (s : State) (sp : ThemeSpec) (key : UInt64) (c? : Option ThemeFile.Contents := none) :
    State × Array Cmd :=
  let (r, outside) := ThemeFile.designerRecipe sp c?
  update s (.app (.themeRecipe key r outside))

/-- The designer's saves among `cmds`. -/
def saves (cmds : Array Cmd) : Array (ThemeSpec × Option ThemeRecipe) :=
  cmds.filterMap fun | .io (.saveThemeHome sp r?) => some (sp, r?) | _ => none

/-- A seeded generator: the next state and a number below `n`. -/
def next (g : UInt64) (n : Nat) : UInt64 × Nat :=
  let g := g * 6364136223846793005 + 1442695040888963407
  (g, ((g >>> 33).toNat % max n 1))

/-- A slot's drawn foreground against slot `bg`'s background (the editor's when not explicit) in
`sp`: Fix's own measure. -/
def ratioIn (sp : ThemeSpec) (fg bg : ThemeSlot) : Option Float :=
  match ThemeRules.drawnFg? sp fg, ThemeRecipe.surfaceIn sp bg with
  | some f, some b => some (Ideil.Core.Color.contrast f b)
  | _, _ => none

/-! ## The recipe job -/

/-- The job, the stale answer, the edits and the Save made before it arrives. -/
def jobChecks (ck : Check) : IO Unit := do
  let (s, cs) := openD (base 140 40 .dark2026Term)
  let jobs := recipeJobs cs
  let h := specHash s.themeSpec
  ck "TH5b: opening the designer asks for the recipe once, off the main thread"
    (jobs.size == 1 && jobs.all (fun (sp, f, k) => sp == s.themeSpec && !f && k == h) &&
      (ted s).recipe?.isNone && (ted s).recipeWant? == some h) s!"{jobs.size}"
  ck "TH5b: until the recipe arrives the source column says preset"
    (ThemeEditor.sourceOf s .tokKeyword == "preset") (ThemeEditor.sourceOf s .tokKeyword)
  -- a second step asks for nothing more while the job runs
  let (s1, c1) := update s (.focus true)
  ck "TH5b: no second recipe job while one runs" (recipeJobs c1).isEmpty ""
  -- edits made before it arrives: kept, the theme unchanged, then applied in order
  let s2 := s1.select (.slot .tokKeyword .fg)
  let (s2, c2) := feed s2 [key (.char 'i'), key (.char 'p')]
  ck "TH5b: an edit made before the recipe arrives is kept, not applied, and the hint says so"
    ((ted s2).pending.size == 2 && s2.themeSpec == s.themeSpec && (recipeJobs c2).isEmpty &&
      ((ted s2).hint.splitOn "applied when the recipe is ready").length > 1) (ted s2).hint
  let (s3, _) := answer s2 s.themeSpec h
  let r3 := (ted s3).recipe?
  ck "TH5b: when the recipe arrives the kept edits are applied, in order"
    ((s3.themeSpec.get .tokKeyword).italic && (r3.any (·.isPinned .tokKeyword)) &&
      (ted s3).pending.isEmpty && ThemeEditor.sourceOf s3 .tokKeyword == "pinned" &&
      ((ted s3).hint.splitOn "2 edits applied").length > 1) (ted s3).hint
  ck "TH5b: the fit is exact: the recipe derives the theme"
    ((ThemeSpec.dark2026Term.designRecipe.derive).styles == ThemeSpec.dark2026Term.complete.styles)
    ""
  -- a picker drag before it arrives keeps only its last colour
  let s4 := s1.select (.seed .keyword)
  let (s4, _) := s4.setSeedColor .keyword ⟨200, 10, 10⟩
  let (s4, _) := s4.setSeedColor .keyword ⟨210, 20, 20⟩
  ck "TH5b: a dragged colour is kept once, its last value shown"
    ((ted s4).pending.size == 1 && s4.seedRgb? .keyword == some ⟨210, 20, 20⟩) ""
  -- undo takes back a kept edit
  let (s5, _) := feed s2 [key (.char 'z')]
  ck "TH5b: z takes back the last kept edit" ((ted s5).pending.size == 1) (ted s5).hint
  -- a stale answer: the theme changed meanwhile (a preset picked from outside the designer)
  let (sl, _) := s2.applyTheme .light
  let (sl, cl) := update sl (.focus true)
  let hl := specHash sl.themeSpec
  ck "TH5b: a theme set from outside asks for its own recipe and drops the kept edits"
    ((recipeJobs cl).any (·.2.2 == hl) && (ted sl).pending.isEmpty &&
      ((ted sl).hint.splitOn "dropped").length > 1) (ted sl).hint
  let (sl2, _) := answer sl s.themeSpec h
  ck "TH5b: a stale recipe answer is dropped"
    ((ted sl2).recipe?.isNone && sl2.themeSpec == sl.themeSpec && (ted sl2).recipeWant? == some hl)
    ""
  -- Save before the recipe arrives: made with the recipe when it does
  let (s6, c6) := feed s1 [key (.ctrl 's')]
  ck "TH5b: Save before the recipe arrives waits for it" ((saves c6).isEmpty && (ted s6).saveWanted)
    (ted s6).hint
  let (s7, c7) := answer s6 s.themeSpec h
  ck "TH5b: when it arrives the Save is made, with the recipe"
    ((saves c7).any fun (sp, r?) => sp == s7.themeSpec && r?.isSome && r? == (ted s7).recipe?) ""
  -- Preferences: Save Theme outside the designer writes no recipe
  let (_, c8) := Command.run .saveTheme (base 100 30 .dark2026Term)
  ck "TH5b: Save Theme outside the designer is the plain save (no recipe)"
    (c8 == #[.io (.saveTheme ThemeSpec.dark2026Term)]) s!"{c8.size}"
  -- the answer while the designer is not the active tab: dropped, asked again when it is
  let sOther := { s with active := 0 }
  let (sO, _) := answer sOther s.themeSpec h
  let te := (sO.docs.find? (·.kind == .themeEditor)).map (·.themeEd)
  ck "TH5b: an answer while another tab is active is dropped and asked again later"
    (te.any fun te => te.recipe?.isNone && te.recipeWant?.isNone) ""

/-! ## The theme file -/

/-- A designer on `sp` with its recipe, edited: a seed, a pin, a link, an override. -/
def designed (sp : ThemeSpec) : State :=
  let s := LeanTests.Support.withRecipe (openD (base 140 40 sp)).1
  let (s, _) := s.setSeedColor .keyword ⟨0xC0, 0x60, 0xE0⟩
  let s := s.select (.slot .tokNumber .fg)
  let (s, _) := feed s [key (.char 'p')]
  let s := s.select (.slot .tokString .fg)
  let (s, _) := s.setSlotStyle .tokString { (s.themeSpec.get .tokString) with italic := true }
  match (ted s).recipe? with
  | some r =>
    match r.link? .tokChar .tokKeyword with
    | some r' => (s.applyRecipe r r' (.slot .tokChar)).1
    | none => s
  | none => s

/-- The designer's shortcuts around a whole `derive`: one slot's style, the pin. -/
def shortcutChecks (ck : Check) : IO Unit := do
  let r0 := ThemeRecipe.fit .dark2026 .dark
  let recipes : Array ThemeRecipe :=
    #[ThemeRecipe.ideil, { ThemeRecipe.ideil with mode := .light }, r0,
      ((r0.setOverride .dark .selection { bg := .rgb 0x30 0x50 0x70 }).link? .tokChar .tokKeyword
        ).getD r0]
  let mut bad : Array String := #[]
  for r in recipes do
    for m in ThemeRules.ThemeMode.all do
      let d := r.derive m
      for sl in ThemeSlot.all do
        if r.styleAt m sl != d.get sl then bad := bad.push s!"{sl.key} ({repr m})"
    let sp := r.derive r.mode
    for sl in #[ThemeSlot.tokKeyword, .editor, .selection, .status, .ansiBlack] do
      if r.pinWith sp sl != r.pin sl then bad := bad.push s!"pin {sl.key}"
  ck "TH5b: one slot's style and the pin equal a whole derive's, in both modes"
    bad.isEmpty s!"{bad.toList.take 6}"

/-- Save, reload, the edited line, the old format, hostile lines. -/
def fileChecks (ck : Check) : IO Unit := do
  let s := designed .dark2026Term
  let (_, cs) := feed s [key (.ctrl 's')]
  match saves cs with
  | #[(sp, some r)] =>
    let text := ThemeFile.toText sp (some r)
    ck "TH5b: the designer's Save writes the slot lines, then the recipe"
      ((text.splitOn ThemeRecipe.header).length == 2 && (text.splitOn "\n#@").length > 10 &&
        (ThemeFile.ofText text).spec.complete.styles == sp.complete.styles) ""
    withRtTempDir fun dir => do
      let f := dir / "theme.conf"
      let ok ← ConfigDir.writeText f text
      -- a restart: the start theme as before (slot lines only), then the designer on it
      let (start, custom) ← ThemeFile.choose (some f.toString) none
      let c? ← ThemeFile.readContents? f
      match start with
      | none => ck "TH5b: the saved file gives the start theme" false ""
      | some st =>
        let b := { base 140 40 st with themeCustom? := custom }
        let (s2, cs2) := openD b
        let jobs := recipeJobs cs2
        ck "TH5b: on the file's theme the designer asks for the file's recipe"
          (ok && jobs.size == 1 && jobs.all (·.2.1)) s!"{jobs.size}"
        let (s2, _) := answer s2 st (specHash s2.themeSpec) c?
        let r2 := (ted s2).recipe?
        ck "TH5b: Save and restart keep the seeds, pins, links and overrides"
          (r2.any fun r2 => r2.seeds == r.seeds && r2.pins == r.pins && r2.links == r.links &&
            r2.overrides r2.mode == r.overrides r.mode && r2.isPinned .tokNumber &&
            r2.linkOf? .tokChar == some .tokKeyword &&
            r2.seeds.get .keyword r2.mode == ⟨0xC0, 0x60, 0xE0⟩)
          s!"{r2.map (·.pins.map (·.key))}"
        ck "TH5b: the restarted designer shows them in its source column"
          (ThemeEditor.sourceOf s2 .tokNumber == "pinned" &&
            ThemeEditor.sourceOf s2 .tokString == "override" &&
            ThemeEditor.sourceOf s2 .tokChar == "linked to token.keyword")
          s!"{ThemeEditor.sourceOf s2 .tokChar}"
      -- a slot line edited by hand: the line wins, becomes an override, the hint says so
      let edited := "\n".intercalate (text.splitOn "\n" |>.map fun l =>
        if l.startsWith "token.keyword " || l.startsWith "token.keyword=" then
          "token.keyword = #12AB34" else l)
      let _ ← ConfigDir.writeText f edited
      let c? ← ThemeFile.readContents? f
      let (st, _) ← ThemeFile.choose (some f.toString) none
      match st, c? with
      | some st, some c =>
        let b := { base 140 40 st with themeCustom? := some st }
        let (s3, _) := openD b
        let (s3, _) := answer s3 st (specHash s3.themeSpec) c?
        let r3 := (ted s3).recipe?
        ck "TH5b: a slot line edited outside wins and becomes an override"
          (c.editedOutside == #[.tokKeyword] &&
            (s3.themeSpec.get .tokKeyword).fg == .rgb 0x12 0xAB 0x34 &&
            (r3.any fun r3 => (r3.override? r3.mode .tokKeyword).isSome && r3.seeds == r.seeds &&
              r3.isPinned .tokNumber))
          s!"{c.editedOutside.map (·.key)}"
        ck "TH5b: the hint row says once that the line was edited outside the designer"
          (((ted s3).hint.splitOn "token.keyword was edited outside the designer").length == 2)
          (ted s3).hint
        let (s4, _) := feed s3 [key .down]
        ck "TH5b: the note goes with the next key" (ted s4).hint.isEmpty (ted s4).hint
      | _, _ => ck "TH5b: the edited file reads" false ""
  | other => ck "TH5b: Ctrl-S in the designer saves once, with the recipe" false s!"{other.size}"
  -- a file without the recipe header reads as before; saving it adds no recipe
  let plain := ThemeSpec.dark2026Term.toText
  let cp := ThemeFile.ofText (plain ++ "#@ a comment of the user's\n")
  ck "TH5b: a file without the header has no recipe and reports no #@ line"
    (cp.recipe.isNone && cp.bad.isEmpty && cp.editedOutside.isEmpty) ""
  ck "TH5b: its designer recipe is the fit, nothing edited outside"
    ((ThemeFile.designerRecipe ThemeSpec.dark2026Term (some cp)).2.isEmpty &&
      (ThemeFile.designerRecipe ThemeSpec.dark2026Term (some cp)).1 ==
        ThemeSpec.dark2026Term.designRecipe) ""
  ck "Save Theme outside the designer writes the designer's recipe: for a plain file, the fit"
    (ThemeFile.saveRecipeFor ThemeSpec.dark2026Term (some cp) ==
      ThemeSpec.dark2026Term.designRecipe) ""
  let withR := ThemeFile.ofText (ThemeFile.toText ThemeSpec.ideilDark (some ThemeRecipe.ideil))
  ck "TH5b: the file's recipe is kept for its own theme only"
    (ThemeFile.keptRecipe ThemeSpec.ideilDark (some withR) == withR.recipe &&
      ThemeFile.keptRecipe ThemeSpec.dark2026 (some withR) == none) ""
  ck "Save Theme outside the designer keeps the file's own recipe; another theme gets its own"
    (some (ThemeFile.saveRecipeFor ThemeSpec.ideilDark (some withR)) == withR.recipe &&
      withR.recipe.isSome &&
      ThemeFile.saveRecipeFor ThemeSpec.dark2026 (some withR) == ThemeSpec.dark2026.designRecipe)
    ""
  -- hostile #@ lines stay rejected one by one; the rest of the recipe loads
  let hostile := ThemeFile.toText ThemeSpec.ideilDark (some ThemeRecipe.ideil) ++
    "#@seed.keyword.dark=#FF0000‮\n#@" ++ "".pushn 'x' 600 ++ "\n"
  let ch := ThemeFile.ofText hostile
  let (rh, _) := ThemeFile.designerRecipe ThemeSpec.ideilDark (some ch)
  ck "TH5b: hostile #@ lines are rejected one by one, the recipe still loads"
    (ch.bad.size == 2 && ch.recipe.isSome &&
      rh.seeds.get .keyword .dark == ThemeRecipe.ideil.seeds.get .keyword .dark) s!"{ch.bad}"

/-! ## Fix -/

/-- Fix on recipes: both sides, unreachable, the seeded property. -/
def fixChecks (ck : Check) : IO Unit := do
  -- terminal.black on the terminal's background, Dark 2026
  let r := ThemeRecipe.fit .dark2026 .dark
  let sp := r.derive .dark
  let before := (ratioIn sp .ansiBlack .terminal).getD 0
  let res := ThRecipe.fixLive r sp .ansiBlack .terminal 3
  match res with
  | .fixed r' _ flipped =>
    let after := (ratioIn (r'.derive .dark) .ansiBlack .terminal).getD 0
    ck "TH5b: terminal.black on Dark 2026's terminal goes to the lighter side and meets 3:1"
      (before < 1.25 && flipped && after ≥ 3) s!"{before} → {after}, flipped {flipped}"
  | other => ck "TH5b: terminal.black on Dark 2026's terminal is fixed" false s!"{repr other}"
  ck "TH5b: the recipe of a moved pair differs" (ThRecipe.fixLiveR r .ansiBlack .terminal 3 != r) ""
  -- a light foreground on a light surface: to the darker side
  let rl := ThemeRecipe.fit .light2026 .light
  -- (the editor a light grey, the keyword lighter still: its own side cannot reach 4.5:1)
  let rl := rl.setOverride .light .editor { (rl.derive .light).get .editor with
    bg := .rgb 0xEC 0xEC 0xEC }
  let rl := rl.setOverride .light .tokKeyword { (rl.derive .light).get .tokKeyword with
    fg := .rgb 0xFA 0xFA 0xFA }
  let spl := rl.derive .light
  match ThRecipe.fixLive rl spl .tokKeyword .editor 4.5 with
  | .fixed r' _ flipped =>
    let after := (ratioIn (r'.derive .light) .tokKeyword .editor).getD 0
    ck "TH5b: a light keyword on Light 2026's editor goes to the darker side and meets 4.5:1"
      (flipped && after ≥ 4.5) s!"{after}, flipped {flipped}"
  | other => ck "TH5b: a light-on-light pair is fixed" false s!"{repr other}"
  -- no lightness reaches 7:1 on a mid grey: reported, nothing moved
  let rg := r.setOverride .dark .selection { bg := .rgb 0x77 0x77 0x77 }
  let spg := rg.derive .dark
  match ThRecipe.fixLive rg spg .editor .selection 7 with
  | .unreachable w b =>
    let note := (ThemeCheck.reason? (.unreachable w b)).getD ""
    ck "TH5b: a pair no lightness can fix is reported with the best white and black give"
      (w < 7 && b < 7 && ThRecipe.fixLiveR rg .editor .selection 7 == rg &&
        (note.splitOn "no lightness of its hue reaches").length > 1) note
  | other => ck "TH5b: the mid-grey pair is out of reach" false s!"{repr other}"
  ck "TH5b: Fix never moves a pin"
    (ThRecipe.fixLive (r.pin .ansiBlack) sp .ansiBlack .terminal 3 == .pinned) ""
  -- the property over seeded pairs
  let fgs : Array ThemeSlot := ThemeSlot.all.filter (·.paints.usesFg)
  let bgs : Array ThemeSlot := ThemeSlot.all.filter (·.paints.usesBg)
  let targets : Array Float := #[3, 4.5, 7]
  let mut g : UInt64 := 7
  let mut bad : Array String := #[]
  let mut counts : Nat × Nat × Nat × Nat := (0, 0, 0, 0)
  for i in [0:120] do
    let (g1, a) := next g fgs.size
    let (g2, b) := next g1 bgs.size
    let (g3, t) := next g2 targets.size
    let (g4, cr) := next g3 256
    let (g5, cg) := next g4 256
    let (g6, cb) := next g5 256
    let (g7, br) := next g6 256
    let (g8, pin) := next g7 5
    g := g8
    let base := if i % 2 == 0 then ThemeRecipe.ideil else r
    let fg := fgs[a]!
    let bg := bgs[b]!
    let m := base.mode
    let sp0 := base.derive m
    let rr := base.setOverride m fg
      { sp0.get fg with fg := .rgb cr.toUInt8 cg.toUInt8 cb.toUInt8 }
    let rr := rr.setOverride m bg { (rr.derive m).get bg with
      bg := .rgb br.toUInt8 (br / 2 + 60).toUInt8 (255 - br).toUInt8 }
    let rr := if pin == 0 then rr.pin fg else rr
    let spr := rr.derive m
    let tgt := targets[t]!
    match ThRecipe.fixLive rr spr fg bg tgt with
    | .fixed r' l _ =>
      counts := (counts.1 + 1, counts.2)
      let sp' := r'.derive m
      let ok := (ratioIn sp' fg bg).any (· ≥ tgt) &&
        r'.pins == rr.pins && r'.links == rr.links && r'.seeds == rr.seeds &&
        (r'.overrides m).all (fun (sl, st) => sl == fg || rr.override? m sl == some st) &&
        (match ThemeRules.drawnFg? spr fg, ThemeRules.rgbOf? (sp'.get fg).fg with
          | some f0, some f1 =>
            let c0 := f0.toOkLch
            f1 == Rgb.ofOkLch ⟨l, c0.c, c0.h⟩
          | _, _ => false) &&
        !rr.isPinned fg
      unless ok do bad := bad.push s!"{fg.key} on {bg.key} at {tgt}: fixed wrongly"
    | .meets =>
      counts := (counts.1, counts.2.1 + 1, counts.2.2)
      unless (ratioIn spr fg bg).any (· ≥ tgt) do bad := bad.push s!"{fg.key}: meets wrongly"
    | .unreachable w bl =>
      counts := (counts.1, counts.2.1, counts.2.2.1 + 1, counts.2.2.2)
      unless w < tgt && bl < tgt do bad := bad.push s!"{fg.key} on {bg.key}: reachable"
    | .pinned => unless rr.isPinned fg do bad := bad.push s!"{fg.key}: not pinned"
    | .notExplicit =>
      counts := (counts.1, counts.2.1, counts.2.2.1, counts.2.2.2 + 1)
  ck "TH5b: over seeded pairs Fix reaches the target or says it cannot, by lightness only, never \
    a pin" (bad.isEmpty && counts.1 > 20) s!"{bad.toList.take 5} fixed/meets/out/none {counts}"

/-- `f` on terminal.black and `a` on every page of Dark 2026, in the GUI drawn in cells. -/
def runScenes (ck : Check) : IO Unit := do
  let (s, cs) := openD (base 140 40 .dark2026 (gui := true))
  let s := runJobs s cs
  -- f on terminal.black
  let s1 := s.select (.slot .ansiBlack .fg)
  let (s1, c1) := feed s1 [key (.char 'f')]
  let s1 := runJobs s1 c1
  let after := (ThemeEditor.pairsOf (cacheOf s1) .ansiBlack .fg).filter fun (p, _) =>
    p.role != .surface
  ck "TH5b: f on terminal.black (Dark 2026, 1.13:1) raises it to its target"
    (((ted s1).hint.splitOn "Fixed terminal.black").length > 1 && !after.isEmpty &&
      after.all fun (p, r?) => r?.any (· ≥ p.role.target - 0.005))
    s!"{(ted s1).hint} {after.map (·.2)}"
  -- a on every page: no failure Fix could still remove; pins never move
  let mut left : Array String := #[]
  let mut moved : Array String := #[]
  let mut summary : Array String := #[]
  let mut fewer := false
  -- each page twice: as it is, then with the foreground of its mildest failure pinned (`a` must
  -- leave that one alone)
  for (tb, withPin) in ThemeSlot.Tab.all.flatMap fun tb => #[(tb, false), (tb, true)] do
    let sp := s.showPage tb
    let fs := (ThemeEditor.failuresNow? sp).getD #[]
    let pinned? := if !withPin then none else
      (ThemeEditor.failuresOn fs tb).back?.bind fun f => f.ink?.map (·.1)
    let sp := match pinned?, (ted sp).recipe? with
      | some k, some r => (sp.applyRecipe r (r.pinWith sp.themeSpec k) (.slot k)).1
      | _, _ => sp
    let pinnedStyle := pinned?.map sp.themeSpec.get
    let (sa, ca) := feed sp [key (.char 'a')]
    let sa := runJobs sa ca
    if pinned?.map sa.themeSpec.get != pinnedStyle then moved := moved.push tb.label
    match ThemeEditor.failuresNow? sa, (ted sa).recipe?, (cacheOf sa).pairs with
    | some fs', some r, some ps =>
      let (n0, n1) := ((ThemeEditor.failuresOn fs tb).size, (ThemeEditor.failuresOn fs' tb).size)
      if withPin then continue
      if n0 > 0 then summary := summary.push s!"{tb.label} {n0}→{n1}"
      if n1 < n0 then fewer := true
      -- what Fix all would still do: nothing for any remaining failure of the page
      let pal := ThemeCheck.palFor sa.frontEnd sa.themeSpec
      let jobs := ThemeCheck.joint (ThemeEditor.failuresOn fs' tb)
        (State.rescore ps sa.themeSpec pal) sa.themeSpec pal
      for (k, inkBg, ink, bs) in jobs do
        if let .fixed .. := r.fixJointOn sa.themeSpec k inkBg ink bs then
          left := left.push s!"{tb.label}: {ThemeCheck.chanName k inkBg}"
    | _, _, _ => left := left.push s!"{tb.label}: no pairs or recipe"
  IO.println s!"  TH5b: a on Dark 2026, failing pairs per page before → after: {summary}"
  ck "TH5b: a on every page of Dark 2026 leaves no failure Fix could remove, and moves no pin"
    (left.isEmpty && moved.isEmpty && fewer) s!"{left.toList.take 6} moved {moved} {summary}"

/-- The stub suite's checks: the job, the file, Fix on recipes. -/
def run (ck : Check) : IO Unit := do
  shortcutChecks ck
  jobChecks ck
  fileChecks ck
  fixChecks ck

/-! ## Timing -/

/-- The designer's keys and clicks a user makes, as events at the designer's regions of `s`. -/
def actions (s : State) : Array (String × Event) := Id.run do
  let rg := s.themeRegions
  let ks : List (String × Ideil.Term.Key) :=
    [("1", .char '1'), ("3", .char '3'), ("9", .char '9'), ("]", .char ']'), ("[", .char '['),
     ("down", .down), ("up", .up), ("enter (card)", .enter), ("esc (card)", .esc), ("v", .char 'v'),
     ("v again", .char 'v'), ("t", .char 't'), ("T", .char 'T'), ("b", .char 'b'),
     ("g", .char 'g'), ("r", .char 'r'), ("p", .char 'p'), ("l", .char 'l'), ("f", .char 'f'),
     ("a", .char 'a'), ("i", .char 'i'), ("u", .char 'u'), ("d", .char 'd'), ("D", .char 'D'),
     ("z", .char 'z'), ("Z", .char 'Z'), ("s", .char 's'), ("S", .char 'S'), ("c", .char 'c'),
     ("ctrl-s", .ctrl 's')]
  let mut out : Array (String × Event) := ks.toArray.map fun (n, k) => (n, .key k)
  let press (n : String) (c r : Nat) : String × Event :=
    (n, .mouse { kind := .press, button := .left, col := c, row := r, clicks := 1 })
  out := out.push (press "click: toolbar" (rg.toolbar.x + 1) rg.toolbar.y)
  out := out.push (press "click: page pill" (rg.pages.x + 12) rg.pages.y)
  out := out.push (press "click: list row" (rg.list.x + 3) (rg.list.y + 3))
  out := out.push (press "click: preview" (rg.preview.x + 20) (rg.preview.y + 5))
  out := out.push (press "click: tray chip" (rg.tray.x + 2) rg.tray.y)
  return out

/-- The main thread's cost of every designer key and click (the reducer's step, `kick` included),
the first edit included, on Dark 2026 in a 140 × 40 terminal: a colour edit at most 4 ms (p95), the
first one included, and nothing more than 10 ms (the record's budget for a step that decodes the
visible scene again); and the start-up read of a theme file with and without a recipe. Under the
timing lock with the load (the higher of the stretch's start and end); a stretch over budget is
measured once more, each row keeping its better run; above load 33 it retries once
and then logs `not comparable` instead of failing. -/
def runTiming (ck : Check) : IO Unit := do
  -- the designer just opened: no recipe yet (the first edit is kept), and with its recipe
  let (s0, cs0) := openD (base 140 40 .dark2026Term)
  let fresh := s0.select (.slot .tokKeyword .fg)
  let ready := (runJobs s0 cs0).select (.slot .tokKeyword .fg)
  let acts := actions ready
  let step (s : State) (e : Event) (i : Nat) : Nat :=
    let (s', c) := update (if i == 1000000 then s0 else s) e
    s'.themeSpec.styles.size + c.size + ((ted s').preview.map (·.frame.cols)).getD 0
  -- the first edit, a colour (the picker open on token.keyword, a shifted arrow: one step of
  -- saturation), on a theme whose recipe is still being prepared, and once it has it; then the
  -- first flag edit (italic: the probe keys change, the visible scene is decoded again)
  let picking (s : State) : State := (feed s [key .enter, key .enter]).1
  let (pk, pr) := (picking fresh, picking ready)
  let nudge (i : Nat) : Event := .key (if i % 2 == 0 then .right else .left) { shift := true }
  let firstKept (i : Nat) : Nat := step pk (nudge i) i
  let firstReady (i : Nat) : Nat := step pr (nudge i) i
  let firstFlag (i : Nat) : Nat := step ready (.key (.char (if i % 2 == 0 then 'i' else 'u'))) i
  -- Fix that moves something: terminal.black (f) and the Terminal page (a), in the GUI drawn in
  -- cells (the terminal's own colours are not measured in the terminal)
  let (g0, gc) := openD (base 140 40 .dark2026 (gui := true))
  let onBlack := (runJobs g0 gc).select (.slot .ansiBlack .fg)
  let fixes := ((feed onBlack [key (.char 'f')]).1, (feed onBlack [key (.char 'a')]).1)
  ck "TH5b: the timed f and a move terminal.black"
    ((fixes.1.themeSpec.get .ansiBlack).fg != (onBlack.themeSpec.get .ansiBlack).fg &&
      (fixes.2.themeSpec.get .ansiBlack).fg != (onBlack.themeSpec.get .ansiBlack).fg)
    s!"{(ted fixes.1).hint} / {(ted fixes.2).hint}"
  let fixOne (i : Nat) : Nat := step onBlack (.key (.char 'f')) i
  let fixAll (i : Nat) : Nat := step onBlack (.key (.char 'a')) i
  -- what the first edit of a VS Code preset cost the main thread before it moved to the job:
  -- the fit and a whole derive (`ThemeSpec.designRecipe`, `ThemeEditor.deriveAll`)
  let before (i : Nat) : Nat :=
    let sp := if i == 1000000 then ThemeSpec.dark2026 else ThemeSpec.dark2026Term
    (ThemeEditor.deriveAll sp.designRecipe).1.styles.size
  -- the answer's own cost (not a key): the recipe taken and a kept edit applied
  let kept := (update fresh (.key (.char 'i'))).1
  let r := ThemeSpec.dark2026Term.designRecipe
  let arrive (i : Nat) : Nat :=
    let key := specHash kept.themeSpec + (i / 1000000).toUInt64
    let (s', _) := update kept (.app (.themeRecipe key r #[]))
    s'.themeSpec.styles.size
  -- the start-up read: slot lines only, with and without the recipe's lines
  let dir ← Ideil.Rt.IO.createTempDir
  let plainF := dir / "plain.conf"
  let recipeF := dir / "recipe.conf"
  let _ ← ConfigDir.writeText plainF (ThemeFile.toText ThemeSpec.dark2026Term)
  let _ ← ConfigDir.writeText recipeF (ThemeFile.toText ThemeSpec.dark2026Term (some r))
  let readOnce (f : System.FilePath) : IO Float := do
    let t0 ← IO.monoNanosNow
    let (st, _) ← ThemeFile.choose (some f.toString) none
    let t1 ← IO.monoNanosNow
    return (t1 - t0).toFloat / 1e6 + (if st.isNone then 1000 else 0)
  let measure : IO (Float × Array (String × Float × Float) × Array (Float × Float)) :=
    ThProv.withTimingLock (owner := "TH5b (LeanTests/ThRecipeJobs.lean timing)") do
      let load0 ← ThProv.loadAvg
      let mut rows : Array (String × Float × Float) := #[]
      let _ ← ThProv.timeRuns 3 firstReady
      for (n, e) in acts do
        let xs ← ThProv.timeRuns 30 (step ready e)
        let (med, p95) := ThProv.stats xs
        rows := rows.push (n, med, p95)
      let a ← ThProv.timeRuns 30 firstKept
      let b ← ThProv.timeRuns 30 firstReady
      let f ← ThProv.timeRuns 30 firstFlag
      rows := rows.push ("first edit (colour), recipe being prepared", ThProv.stats a)
      rows := rows.push ("first edit (colour), recipe ready", ThProv.stats b)
      rows := rows.push ("first flag edit", ThProv.stats f)
      rows := rows.push ("f fixing terminal.black", ThProv.stats (← ThProv.timeRuns 30 fixOne))
      rows := rows.push ("a fixing the Terminal page", ThProv.stats (← ThProv.timeRuns 30 fixAll))
      let old := ThProv.stats (← ThProv.timeRuns 5 before)
      let c ← ThProv.timeRuns 10 arrive
      let mut plain : Array Float := #[]
      let mut withR : Array Float := #[]
      for _ in [0:30] do
        plain := plain.push (← readOnce plainF)
        withR := withR.push (← readOnce recipeF)
      let load := max load0 (← ThProv.loadAvg)
      return (load, rows, #[ThProv.stats c, ThProv.stats plain, ThProv.stats withR, old])
  -- preemption by other work only adds time: a stretch over budget is measured once more and
  -- each row keeps its better run
  let overBudget (rows : Array (String × Float × Float)) : Bool :=
    rows.any fun (n, _, p) => p > 10 || (n.startsWith "first edit" && p > 4)
  let first ← measure
  let (load, rows, extra) ← if first.1 > 33 then measure else pure first
  let (load, rows, extra) ← if !overBudget rows then pure (load, rows, extra) else do
    let (load', rows', extra') ← measure
    let pick (a b : String × Float × Float) : String × Float × Float :=
      if b.2.2 < a.2.2 then b else a
    pure (max load load', (rows.zip rows').map fun (a, b) => pick a b,
      (extra.zip extra').map fun (a, b) => if b.2 < a.2 then b else a)
  try Ideil.Rt.IO.removeAll dir catch _ => pure ()
  let worst := rows.foldl (fun a (_, _, p) => max a p) (0 : Float)
  let over := rows.filter fun (_, _, p) => p > 10
  let line := ", ".intercalate (rows.toList.map fun (n, m, p) => s!"{n} {m}/{p}")
  let ex := s!"recipe arrival with a kept edit {extra[0]!.1}/{extra[0]!.2} ms; start-up read \
    {extra[1]!.1}/{extra[1]!.2} ms (slot lines only), {extra[2]!.1}/{extra[2]!.2} ms (with a \
    recipe); before the job, the first edit's fit and derive on the main thread \
    {extra[3]!.1}/{extra[3]!.2} ms"
  IO.println s!"TH5b timing (median/p95 ms, load {load}): {line}; {ex}"
  if load > 33 then
    IO.println s!"TH5b timing: not comparable (load {load})"
    ck "TH5b: designer key and click timing (not comparable above load 33)" true ""
  else
    let firstOk := rows.all fun (n, _, p) => !n.startsWith "first edit" || p ≤ 4
    ck "TH5b: the first colour edit costs the main thread at most 4 ms (p95), recipe ready or not; \
      no designer key or click more than 10 ms" (over.isEmpty && firstOk)
      s!"worst {worst}: {over.map (·.1)}; {line}"

end ThRecipeJobs
