/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.ThRecipeJobs
import LeanTests.ThPixel

/-!
# The theme designer's Check page

Run from `LeanTests/Gui.lean`'s `main`: the model's checks in the stub suite (`run`); the checks
that probe scenes as a unit of the stub suite's shards (with the designer's other suites alone:
`IDEIL_THEME_SUITES_ONLY=1`) or alone with `IDEIL_THEME_CHECK_ONLY=1` (`runAll`, `runTiming`), in
the terminal, the
GUI drawn in cells and the pixel GUI (1440 × 900):

1. the Check list equals the judged failing measured pairs, distinct and worst first, then the
   declared pairs of the slots no front end draws; each failure has its two rows;
2. `a` on every page of Dark 2026 leaves no failure there that Fix all could still fix, moves no
   pin, and every failure it leaves says why on the Check page;
3. Fix on a failure whose ink is a slot's default colour says first that it becomes an override,
   then makes one and raises the pair to its target;
4. Fix on a reversed cell's pair moves the background the cell draws as its ink, and the measured
   pair meets its target (on the parent, Fix moved the slot's foreground and the pair stayed);
5. depth: at 16 colours the terminal border swap is labelled "16-colour fallback"; in the pixel GUI
   `q` shows the terminal rendition with its caption, and no pair at reduced depth comes from a GUI
   frame;
6. IDEiL Dark and IDEiL Light have no failure in any front end; the VS Code presets are reported
   (their counts printed) and never changed;
7. `c` says the colour-blindness view is not available, and no simulation code exists in the
   Check page's modules;
8. the Check page by mouse in the pixel GUI: a row, its Fix, Fix all, the depth control;
9. (`runTiming`) the main thread's cost of the Check page's keys and of building its report.
-/

namespace ThCheck

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.ThemePreview
open LeanTests.Support (Check Span)
open ThDesigner (base openD feed key ted cacheOf)

/-! ## Helpers -/

/-- The designer's jobs among `cmds` run in place, the depth job's included, their answers fed back
(`rounds` times: an answer can issue another job). -/
def jobs (s : State) (cmds : Array Cmd) (rounds : Nat := 4) : State := Id.run do
  let mut s := s
  let mut cmds := cmds
  for _ in [0:rounds] do
    let mut next : Array Cmd := #[]
    for c in cmds do
      let r : Option (State × Array Cmd) := match c with
        | .io (.themeOwner sc size fe sp caps m k) =>
          let (shape, col) := runOwner sc size fe sp caps m
          some (update s (.app (.themeOwner k sc shape col)))
        | .io (.themeProbe ids size fe sp caps m keys) =>
          some (update s (.app (.themePairs keys (runProbe ids size fe sp caps m))))
        | .io (.themeReach sc size fe sp nsp m key) =>
          some (update s (.app (.themeReach key (runReach sc size fe sp nsp m))))
        | .io (.themeMap sc size fe sp m key) =>
          let (mp, shape) := runMap sc size fe sp m
          some (update s (.app (.themeMap key mp shape)))
        | .io (.themeRecipe sp _ k c?) =>
          some (update s (.app (.themeRecipe k (sp.designRecipe c?) #[])))
        | .io (.themeWork r ed l k) =>
          some (update s (.app (.themeWork k (r.work l ThemeEditor.takenNames ed))))
        | .io (.themeDepth ids size sp caps m term? k) =>
          some (update s (.app (.themeDepth k (ThemeCheck.runDepth ids size sp caps m term?))))
        | _ => none
      if let some (s', c') := r then
        s := s'
        next := next ++ c'
    if next.isEmpty then break
    cmds := next
  return s

/-- Events through the reducer, the jobs answered (and, with pixel chrome, the frame settled). -/
def go (s : State) (es : List Event) : State :=
  let (s, cs) := feed s es
  let s := jobs s cs
  if s.pxGeom.isNone then s else
  let s := PixelHitPath.settle s
  let (s, cs) := kick s
  let (s, cs2) := ThemeCheck.kick s
  jobs s (cs ++ cs2)

/-- The front ends the checks run in. -/
def fronts : List String := ["term", "cells", "px"]

/-- The designer opened on `sp` in front end `fe` (`px`: the pixel GUI at 1440 × 900), its jobs
answered. -/
def openIn (sp : ThemeSpec) (fe : String) : State :=
  if fe == "px" then
    let s := ThPixel.openAt 1440 900 sp
    let (s, cs) := ThemeCheck.kick s
    jobs s cs else
  let (s, cs) := openD (base 140 40 sp (gui := fe == "cells"))
  jobs s cs

/-- A failure in words. -/
def failStr (f : ThemeCheck.Failure) : String :=
  s!"{ThemeEditor.ratioText f.ratio}<{ThemeEditor.ratioText f.target} {f.inkName} on \
    {f.surfaceName} · {f.place}"

/-- The Check page's report. -/
def report? (s : State) : Option ThemeCheck.Report := (ted s).check?

/-- The Check page's rows. -/
def rowsOf (s : State) : Array ThemeEditor.Row := ThemeEditor.pageRows (ted s) .check

/-- The index of the first failure that satisfies `p`. -/
def findFailure? (s : State) (p : ThemeCheck.Failure → Bool) : Option Nat := do
  let rp ← report? s
  (Array.range rp.failures.size).find? fun i => p rp.failures[i]!

/-- A press and release at the centre of target `n`, the jobs answered (`none`: no target). -/
def clickAt? (s : State) (n : String) : Option State :=
  (PxTargets.find? s n).map fun r =>
    let (x, y) := r.centre
    let m := IdeilGui.remapMouse (VM.Hit.Map.of s)
      { kind := .press, button := .left, col := 0, row := 0, pt := some (x, y), clicks := 1 }
    go s [.mouse m, .mouse { m with kind := .release }]

/-- The texts among `ops`. -/
def texts (ops : Array ChromeOp) : Array String :=
  ops.filterMap fun | .text _ _ t .. => some t | _ => none

/-! ## 1. The list -/

/-- The Check list against the measured pairs, recomputed from them. -/
def listChecks (ck : Check) : IO Unit := do
  for fe in fronts do
    let s := go (openIn .dark2026 fe) [key (.char '9')]
    let c := cacheOf s
    match report? s, c.pairs with
    | some rp, some ps =>
      let sp := s.themeSpec
      -- the judged failing pairs, distinct by paints and role, worst first
      let mut seen : Array UInt64 := #[]
      let mut meas : Array (Paint.Pair × Float) := #[]
      for (p, r?) in c.scoredPairs do
        let some r := r? | continue
        if !failing p r? || ThemeCheck.kindOf p r? != .judged then continue
        let k := ThemeCheck.pairId p
        if seen.contains k then continue
        seen := seen.push k
        meas := meas.push (p, r)
      let sortedMeas := meas.qsort fun a b => a.2 < b.2
      let drawn := ThemeCheck.drawnSlots ps
      let decl := ((ThemeRules.failures sp).filter fun d =>
        !d.fg.drawn && !drawn.getD d.fg.index false && !ThemeCheck.shadows.contains d.fg).qsort
          fun a b => a.ratio < b.ratio
      let want := sortedMeas.map (fun (p, _) => ThemeCheck.pairId p) ++
        decl.map fun d => mixHash (hash d.fg.index) (hash d.surface.index)
      let got := rp.failures.map fun f => match f.pair?, f.ink?, f.surface? with
        | some p, _, _ => ThemeCheck.pairId p
        | none, some (k, _), some su => mixHash (hash k.index) (hash su.index)
        | _, _, _ => 0
      let rows := rowsOf s
      let twoRows := (List.range rp.failures.size).all fun i =>
        rows.contains (.check i) && rows.contains (.checkOn i)
      let sorted := (List.range (meas.size - min meas.size 1)).all fun i =>
        (rp.failures[i]!).ratio ≤ (rp.failures[i + 1]!).ratio
      ck s!"the Check list is the failing measured pairs worst first, then the declared ones \
          (Dark 2026, {fe})"
        (got == want && twoRows && sorted && rp.failures.size > 0)
        s!"{got.size} vs {want.size}: {(rp.failures.extract 0 4).map failStr}"
      ck s!"the Check pill counts the Check list (Dark 2026, {fe})"
        ((ThemeEditor.pills.pillText s .check true).endsWith s!"✗{rp.failures.size}")
        (ThemeEditor.pills.pillText s .check true)
    | _, _ => ck s!"the Check page has its report (Dark 2026, {fe})" false ""

/-! ## 2. Fix all -/

/-- `a` on every page, as it is and with the ink of the page's mildest failure pinned. -/
def fixAllChecks (ck : Check) : IO Unit := do
  for fe in fronts do
    let s := openIn .dark2026 fe
    let mut left : Array String := #[]
    let mut unexplained : Array String := #[]
    let mut moved : Array String := #[]
    let mut summary : Array String := #[]
    for (tb, withPin) in ThemeSlot.Tab.all.flatMap fun tb => #[(tb, false), (tb, true)] do
      if tb == .palette then continue
      let sp := go s [key (.char (Char.ofNat ('1'.toNat + ThemeEditor.pageIndex tb)))]
      let fs := ThemeEditor.failuresOn ((ThemeEditor.failuresNow? sp).getD #[]) tb
      if fs.isEmpty then continue
      let pinned? := if !withPin then none else fs.back?.bind (·.ink?.map (·.1))
      let sp := match pinned?, (ted sp).recipe? with
        | some k, some r => (sp.applyRecipe r (r.pinWith sp.themeSpec k) (.slot k)).1
        | _, _ => sp
      let style0 := pinned?.map sp.themeSpec.get
      let sa := go sp [key (.char 'a')]
      if pinned?.map sa.themeSpec.get != style0 then moved := moved.push tb.label
      let fs' := ThemeEditor.failuresOn ((ThemeEditor.failuresNow? sa).getD #[]) tb
      if !withPin then summary := summary.push s!"{tb.label} {fs.size}→{fs'.size}"
      -- Fix all would do nothing more there
      match (ted sa).recipe?, (cacheOf sa).pairs with
      | some r, some ps =>
        let pal := ThemeCheck.palFor sa.frontEnd sa.themeSpec
        let jobs := ThemeCheck.joint fs' (State.rescore ps sa.themeSpec pal) sa.themeSpec pal
        for (k, inkBg, ink, bs) in jobs do
          if let .fixed .. := r.fixJointOn sa.themeSpec k inkBg ink bs then
            left := left.push s!"{tb.label}: {ThemeCheck.chanName k inkBg}"
      | _, _ => left := left.push s!"{tb.label}: no recipe or pairs"
      -- every failure left says why on the Check page
      let sc := go sa [key (.char '9')]
      -- every failure's Fix worked out, as its row would when scrolled into view
      let all? := (report? sc).map fun rp => match (ted sc).recipe? with
        | some r => ThemeCheck.fill rp r sc.themeSpec (Array.range rp.failures.size)
        | none => rp
      match all? with
      | some rp =>
        for i in [0:rp.failures.size] do
          let f := rp.failures[i]!
          if f.page? != some tb && tb != .check then continue
          let why := ((rp.preview? i).bind fun pv => ThemeCheck.reason? pv.result).isSome ||
            rp.apartAt i
          if !why then unexplained := unexplained.push s!"{tb.label}: {failStr f}"
      | none => unexplained := unexplained.push s!"{tb.label}: no report"
    IO.println s!"  a on Dark 2026 ({fe}), failures per page before → after: {summary}"
    ck s!"a on every page of Dark 2026 leaves nothing Fix all could fix and moves no pin \
        ({fe})" (left.isEmpty && moved.isEmpty) s!"{left.toList.take 6} moved {moved}"
    ck s!"every failure a leaves on Dark 2026 says why on the Check page ({fe})"
      unexplained.isEmpty s!"{unexplained.toList.take 6}"

/-! ## 3. Fix on a default colour, 4. Fix on a reversed cell -/

/-- Fix on a failure whose ink is its slot's default colour. -/
def defaultChecks (ck : Check) : IO Unit := do
  let s := go (openIn .dark2026 "cells") [key (.char '9')]
  match report? s, findFailure? s fun f => !f.declared && (f.ink?.any fun (k, bg) =>
      ThemeCheck.isDefault s.themeSpec k bg) with
  | some rp, some i =>
    let f := rp.failures[i]!
    let (k, bg) := f.ink?.getD (.editor, false)
    -- selected: its row in view, its Fix worked out
    let s := go (s.selectCheck i) []
    let rows := rowsOf s
    let says := match rows.findIdx? (· == .checkOn i) with
      | some j => rows[j + 1]? == some (.note "↳ Fix gives it its own colour (an override)")
      | none => false
    let s1 := go s [key (.char 'f')]
    let r1 := (ted s1).recipe?
    let st := s1.themeSpec.get k
    let explicit := (if bg then st.bg else st.fg) matches .rgb ..
    let after := (cacheOf s1).scoredPairs.filter fun (p, _) =>
      ThemeCheck.inkSlot? p == some (k, bg) && f.pair?.any fun q => q.bg == p.bg && q.role == p.role
    ck "Fix on a default colour says first that it becomes an override, then makes one"
      (says && (r1.any fun r => (r.override? r.mode k).isSome) && explicit &&
        ((ted s1).hint.splitOn "an override").length > 1)
      s!"{failStr f}: {(ted s1).hint}"
    ck "Fix on a default colour raises the pair to its target"
      (!after.isEmpty && after.all fun (p, r?) => r?.any (· ≥ p.role.target - 0.005))
      s!"{after.map (·.2)}"
  | _, _ => ck "Dark 2026 has a failure whose ink is a default colour" false ""

/-- Fix on a reversed cell's pair, by the keys alone (select the slot's background, `f`), so that
the check runs on the parent too. -/
def reverseChecks (ck : Check) : IO Unit := do
  let s := openIn .darkPlusGui "px"
  -- a reversed cell: its ink is a slot's background
  let rev := (cacheOf s).scoredPairs.filter fun (p, r?) =>
    (p.fg.owner?.any (·.2 == .bg)) && failing p r?
  match rev[0]? with
  | none => ck "Dark+ GUI has a failing reversed pair" false ""
  | some (p, r0) =>
    let (k, _) := p.fg.owner?.getD (.editor, .bg)
    let s1 := go (s.select (.slot k .bg)) [key (.char 'f')]
    let after := (cacheOf s1).scoredPairs.filter fun (q, _) =>
      q.fg.owner? == some (k, .bg) && q.bg.owner? == p.bg.owner? && q.role == p.role
    ck "Fix on a reversed cell moves the colour it draws, and the measured pair meets its \
        target"
      (!after.isEmpty && after.all (fun (q, r?) => r?.any (· ≥ q.role.target - 0.005)) &&
        (s1.themeSpec.get k).bg != (s.themeSpec.get k).bg &&
        (s1.themeSpec.get k).fg == (s.themeSpec.get k).fg)
      s!"{k.key} bg {r0.map ThemeEditor.ratioText} → {after.map (·.2)}; {(ted s1).hint}"

/-! ## 5. Depth -/

/-- The 16-colour fallback in the terminal; the depth view in the pixel GUI. -/
def depthChecks (ck : Check) : IO Unit := do
  let s := go (openIn .dark2026 "term") [key (.char '9'), key (.char 'q'), key (.char 'q')]
  match report? s with
  | some rp =>
    let rows := rowsOf s
    let labelled := rows.any fun
      | .note t => t.startsWith "16-colour fallback: " && (t.splitOn "chrome.border").length > 1
      | _ => false
    ck "at 16 colours the Check page labels the terminal border swap \"16-colour fallback\""
      (rp.depth? == some Ansi.Caps.c16 && !rp.measuring && labelled && !rp.fallbacks.isEmpty)
      s!"{rp.fallbacks.size} {rows.size}"
  | none => ck "the Check page at 16 colours has a report" false ""
  -- the pixel GUI: q shows the terminal rendition with its caption; its pairs are the terminal's
  let g0 := openIn .dark2026 "px"
  let (g, cs) := feed g0 [key (.char '9'), key (.char 'q')]
  let issued := cs.filterMap fun
    | .io (.themeDepth _ size _ caps _ _ _) => some (size, caps)
    | _ => none
  let g := go (jobs g cs) []
  let cap := ThemeEditor.probeLine g
  let rg := g.themeRegions
  let scr := render g g.cols g.rows
  let rgbIn := (List.range rg.preview.h).any fun y => (List.range rg.preview.w).any fun x =>
    let c := scr.get (rg.preview.y + y) (rg.preview.x + x)
    c.style.fg matches .rgb .. || c.style.bg matches .rgb ..
  let rp? := report? g
  let cellsOnly := rp?.any fun rp => rp.failures.all fun f =>
    f.pair?.any fun p => p.role == .glyph || p.role == .line
  ck "in the pixel GUI q shows the terminal rendition at 256 colours with its caption"
    (cap.startsWith "as a 256-colour terminal shows it" && !rgbIn &&
      (ted g).depthFrame?.isSome) cap
  ck "in the pixel GUI the pairs at 256 colours come from the terminal rendition only"
    (issued == #[(Scene.refSize none, Ansi.Caps.c256)] && cellsOnly &&
      (rp?.any fun rp => rp.depth? == some Ansi.Caps.c256 && !rp.measuring))
    s!"{issued.size} {rp?.map (·.failures.size)}"
  let g2 := go g [key (.char 'q'), key (.char 'q')]
  ck "q steps 24-bit, 256, 16 and back to 24-bit in the designer"
    ((ted g2).depthCaps?.isNone && !(ThemeEditor.probeLine g2).startsWith "as a") ""

/-! ## 6. The presets -/

/-- IDEiL Dark and IDEiL Light pass everywhere; the VS Code presets are reported, never changed. -/
def presetChecks (ck : Check) : IO Unit := do
  let mut bad : Array String := #[]
  let mut sizes : Array String := #[]
  let mut changed : Array String := #[]
  for fe in fronts do
    for (sp, k) in Paint.presetMatrix.zip Paint.presetKeys do
      let s := go (openIn sp fe) [key (.char '9')]
      let fs? := ThemeEditor.failuresNow? s
      let fs := fs?.getD #[]
      if s.themeSpec != sp then changed := changed.push s!"{k} {fe}"
      if k == "ideilDark" || k == "ideilLight" then
        if fs?.isNone then bad := bad.push s!"{k} {fe}: not measured"
        for f in fs do bad := bad.push s!"{k} {fe}: {failStr f}"
      else sizes := sizes.push s!"{k} {fe} {fs.size}"
  IO.println s!"  Check list sizes of the VS Code presets: {sizes}"
  ck "IDEiL Dark and IDEiL Light have no contrast failure in any front end" bad.isEmpty
    s!"{bad.toList.take 6}"
  ck "the Check page reports a preset and never changes it" changed.isEmpty s!"{changed}"

/-! ## 8. By mouse -/

/-- The Check page by mouse in the pixel GUI. -/
def mouseChecks (ck : Check) : IO Unit := do
  let s := openIn .dark2026 "px"
  let some s := clickAt? s "theme.tab:9" | ck "the Check pill is a target" false ""
  ck "a press on the Check pill shows the Check page with its failures"
    ((ted s).page == .check && (report? s).any (·.failures.size > 1)) ""
  let some s := clickAt? s "theme.check:1" | ck "a failure's row is a target" false ""
  ck "a press on a failure selects it" ((ted s).checkSel == 1) s!"{(ted s).checkSel}"
  let i := ((report? s).bind fun rp =>
    (Array.range rp.failures.size).find? (ThemeEditor.fixable (ted s))).getD 0
  let before := s.themeSpec
  let some s := clickAt? s s!"theme.check.fix:{i}" |
    ck s!"failure {i}'s Fix button is a target" false ""
  ck "a press on Fix fixes that failure"
    (s.themeSpec != before && ((ted s).hint.startsWith "Fixed")) (ted s).hint
  let before := s.themeSpec
  let some s := clickAt? s "theme.check.button:fixall" | ck "Fix all is a target" false ""
  ck "a press on Fix all fixes the page"
    (s.themeSpec != before && ((ted s).hint.splitOn "fixed").length > 1) (ted s).hint
  let some s := clickAt? s "theme.check.button:depth" |
    ck "the depth control is a target" false ""
  ck "a press on the depth control shows the 256-colour terminal rendition"
    ((ted s).depthCaps? == some Ansi.Caps.c256 &&
      (ThemeEditor.probeLine s).startsWith "as a 256-colour terminal shows it") ""
  let tx := texts (PxThemeEd.ops s)
  ck "the Check page's pixel rows draw its controls"
    (tx.contains "q 256" && tx.contains "a Fix all" && tx.contains "F Fit") s!"{tx.size}"

/-! ## The model -/

/-- The checks that need no scene: the keys' words, the depth steps, no simulation code. -/
def run (ck : Check) : IO Unit := do
  let s := (openD (base 140 40 .dark2026)).1
  let (s1, _) := feed s [key (.char 'c')]
  ck "c says the colour-blindness view is not available"
    ((ted s1).hint == "c: the colour-blindness view is not available") (ted s1).hint
  let mut sim : Array String := #[]
  for f in ["Ideil/UI/ThemeCheck.lean", "Ideil/UI/ThemeCheck/Depth.lean",
      "Ideil/UI/ThemeEditor/Check.lean"] do
    let t := (← IO.FS.readFile f).toLower
    for w in ["simulat", "cvd", "protan", "deutan", "tritan", "machado"] do
      if (t.splitOn w).length > 1 then sim := sim.push s!"{f}: {w}"
  ck "the Check page's modules hold no colour-blindness simulation" sim.isEmpty s!"{sim}"
  ck "q steps 24-bit, 256, 16, 24-bit"
    (ThemeEditor.nextDepth none == some Ansi.Caps.c256 &&
      ThemeEditor.nextDepth (some Ansi.Caps.c256) == some Ansi.Caps.c16 &&
      ThemeEditor.nextDepth (some Ansi.Caps.c16) == none) ""
  let keys (tb : ThemeSlot.Tab) : String :=
    ThemeEditor.pageKeys (s.setThemeEd { (ted s) with page := tb })
  ck "the hint rows list a (fix all), F (fit) and q (depth)"
    ([ThemeSlot.Tab.editor, .syntax, .check].all fun tb =>
      let k := keys tb
      (k.splitOn "a fix all").length > 1 && (k.splitOn "F fit").length > 1 &&
        (k.splitOn "q depth").length > 1) (keys .check)
  -- the slot table the rules read: what `get` gives, on every slot of every named theme and of a
  -- spec that lists a slot twice (the first wins); and the declared pairs as `get` makes them
  let twice : ThemeSpec := { ThemeSpec.darkPlus with
    styles := #[(.editor, { fg := .rgb 1 2 3 }), (.editor, { fg := .rgb 4 5 6 })] ++
      ThemeSpec.darkPlus.styles }
  let specs := ThemeFollow.named.push twice
  let badT := specs.filter fun sp =>
    let t := sp.table
    !(ThemeSlot.all.all fun sl => ThemeSpec.Table.get t sl == sp.get sl)
  ck "theme rules: the slot table gives each slot's style as `get` does, the first one listed"
    badT.isEmpty s!"{badT.map (·.name)}"
  let refPairs (sp : ThemeSpec) : Array ThemeRules.Pair :=
    ThemeSlot.all.flatMap fun sl =>
      if !sl.paints.usesFg then #[] else
      match ThemeRules.drawnFg? sp sl with
      | none => #[]
      | some f => (ThemeRules.drawnOn (fun su => (sp.get su).bg) sl).toArray.filterMap fun su =>
        (ThemeRules.rgbOf? (sp.get su).bg).map fun b =>
          { fg := sl, surface := su, ratio := Ideil.Core.Color.contrast f b,
            target := ThemeRules.target sl false }
  let badP := specs.filter fun sp =>
    toString (repr (ThemeRules.declaredPairs sp)) != toString (repr (refPairs sp))
  ck "theme rules: the declared pairs read from the table are those read through `get`"
    badP.isEmpty s!"{badP.map (·.name)}"

/-- Every check that probes scenes (`IDEIL_THEME_SUITES_ONLY=1`, `IDEIL_THEME_CHECK_ONLY=1`). -/
def runAll (ck : Check) : IO Unit := do
  listChecks ck
  fixAllChecks ck
  defaultChecks ck
  reverseChecks ck
  depthChecks ck
  presetChecks ck
  mouseChecks ck

/-! ## 9. Timing -/

/-- The main thread's cost of the Check page's keys and of building its report, on Dark 2026 in
the GUI drawn in cells (140 × 40) and in the pixel GUI (1440 × 900), under the timing lock: no key
more than 10 ms in cells (p95, the designer's budget for a step, as measured here), `a` (every
failure of the theme fixed as one edit) 50 ms; the pixel GUI's figures and the report's build
printed. The stretch is measured twice, each row keeping its better run (a run over budget because
of other work is not held against it); not comparable above load 33. -/
def runTiming (ck : Check) : IO Unit := do
  let cells := go (openIn .dark2026 "cells") [key (.char '9')]
  let px := go (openIn .dark2026 "px") [key (.char '9')]
  let step (s : State) (es : List Event) (i : Nat) : Nat :=
    let (s1, _) := feed s es
    (ted s1).hint.length + i
  let build (s : State) (i : Nat) : Nat :=
    let c := cacheOf s
    match c.pairs with
    | some ps =>
      (ThemeCheck.build (UInt64.ofNat i) ps c.scoredPairs s.themeSpec
        (ThemeCheck.palFor s.frontEnd s.themeSpec)).failures.size
    | none => 0
  let acts : List (String × List Event) :=
    [("↓", [key .down]), ("f", [key (.char 'f')]), ("a", [key (.char 'a')]),
      ("q", [key (.char 'q')]), ("Enter", [key .enter])]
  let measure : IO (Float × Array (String × Span × Span)) :=
    ThProv.withTimingLock (owner := "LeanTests/ThCheck.lean timing") do
      let load0 ← ThProv.loadAvg
      let mut rows : Array (String × Span × Span) := #[]
      for (fe, s) in [("cells", cells), ("px", px)] do
        for (n, es) in acts do
          rows := rows.push (s!"{n} ({fe})", ThProv.stats (← ThProv.timeRuns 20 (step s es)))
        rows := rows.push (s!"report build ({fe})", ThProv.stats (← ThProv.timeRuns 20 (build s)))
      -- the same Fix outside the Check page, for comparison (the same measure)
      let black := (go (openIn .dark2026 "cells") []).select (.slot .ansiBlack .fg)
      rows := rows.push ("f on terminal.black, Terminal page (cells)",
        ThProv.stats (← ThProv.timeRuns 20 (step black [key (.char 'f')])))
      return (max load0 (← ThProv.loadAvg), rows)
  -- `a` on the Check page fixes every failure of the theme as one edit: 50 ms
  -- (the budget holds in the GUI drawn in cells, as above; the pixel GUI's figures are printed:
  -- there a move to another scene composes it in points, the compositor's cost)
  -- each key's p95 against its budget (the report and the pixel GUI's rows have none)
  let bounds (rows : Array (String × Span × Span)) : Array (String × Span × Span) :=
    (rows.filter fun (n, _, _) => !n.startsWith "report" && (n.splitOn "(px)").length == 1).map
      fun (n, _, p) => (n, p, Span.ofMs (if n.startsWith "a " then 50 else 10))
  let first ← measure
  let second ← measure
  let load := max first.1 second.1
  let rows := (first.2.zip second.2).map fun ((n, m1, p1), (_, m2, p2)) =>
    (n, Span.least #[m1, m2], Span.least #[p1, p2])
  let line := LeanTests.Support.Note.join ", " (rows.map fun (n, m, p) =>
    note!"{n} {m.msFloatText}/{p.msFloatText}")
  LeanTests.Support.say note!"timing (median/p95 ms, load {load}): {line}"
  if load > 33 then
    ck "Check page key timing (not comparable above load 33)" true ""
  else
    LeanTests.Support.boundCheckAll ck
        "no Check page key costs the main thread more than 10 ms in cells (p95; a, every \
      failure fixed as one edit, 50 ms)" (bounds rows) line

end ThCheck
