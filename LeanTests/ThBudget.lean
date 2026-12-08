/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.ThCompose
import LeanTests.ThPair
import LeanTests.ThCheck

/-!
# The theme designer's budgets at every size

The record's budgets (median; p95, compiled): a colour edit 4 ms added to the step, the probes on a
value-key change 10 ms, the selection's reach 4 ms, a live resize's frame 4 ms, the pixel ops a
pointer move adds 0.5 ms; measured at 1440 × 900 and 2560 × 1440 points.

`breakdown` (`IDEIL_THEME_BUDGET_BREAKDOWN=1`) prints what each part of a step costs.
-/

namespace ThBudget

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.ThemePreview
open LeanTests.Support (Check Span)
open ThDesigner (ted cacheOf)
open ThPixel (openAt feedG)

/-- The cost of each part of a seed nudge's step, printed (`IDEIL_THEME_BUDGET_BREAKDOWN=1`). -/
def breakdown (_ck : Check) : IO Unit := do
  if (← IO.getEnv "IDEIL_THEME_BUDGET_BREAKDOWN").isNone then return
  for (w, h) in #[(1440, 900), (2560, 1440)] do
    let s0 := openAt w h .ideilDark
    let s0 := ThDesigner.withRecipe s0
    let s0 := feedG (s0.select (.seed .keyword)) [.focus true]
    let two := feedG s0 [.key (.char 'P')]
    let c0 := cacheOf s0
    let kw := ThemeRecipe.ideil.seeds.get .keyword .dark
    let edited (i : Nat) : State :=
      (s0.setSeedColor .keyword ⟨kw.r, kw.g, kw.b - (i % 5).toUInt8 - 1⟩).1
    let edit (i : Nat) : Nat := (edited i).themeSpec.styles.size
    let sp1 := (edited 0).themeSpec
    let s1 := edited 0
    let some port := (ted s0).port | IO.println "no port"; return
    let keys (i : Nat) : Nat :=
      (specHash sp1 + Paint.valueKey sp1 {} + Paint.ownerKey sp1 {} + i.toUInt64).toNat % 7 + 1
    let psize (i : Nat) : Nat := match previewSize { s1 with cols := s1.cols + i % 1 } with
      | .px g => g.winW | .cells c _ => c
    let frame (i : Nat) : Nat :=
      (port.frame (if i % 2 == 0 then sp1 else s0.themeSpec)).cols
    let themedOnly (i : Nat) : Nat :=
      let st := Scene.themed (buildFor .workbench .gui (previewSize s0) s0.uiMetrics)
        (if i % 2 == 0 then sp1 else s0.themeSpec) {}
      st.cols
    let st0 := Scene.themed (buildFor (ted s0).scene .gui (previewSize s0) s0.uiMetrics) sp1 {}
    let renderOnly (i : Nat) : Nat :=
      (render { st0 with cols := st0.cols + i % 1 } st0.cols st0.rows).cols
    let scr0 := render st0 st0.cols st0.rows
    let pxOnly (i : Nat) : Nat :=
      (PxFrame.screen { st0 with cols := st0.cols + i % 1 } scr0).chrome.size
    let fr := port.frame sp1
    let pal (i : Nat) : Nat := (port.pal (if i % 2 == 0 then sp1 else s0.themeSpec)).size
    let pl := port.pal sp1
    let resolve (i : Nat) : Nat := (fr.resolve (pl.set! 0 i.toUInt32)).cols
    let rescore (i : Nat) : Nat := match c0.pairs with
      | some ps => (score ps (if i % 2 == 0 then sp1 else s0.themeSpec) .gui).size
      | none => 0
    let kickOnly (i : Nat) : Nat :=
      let s := edited (i % 5)
      (kick s).1.cols
    let other (i : Nat) : Nat :=
      let (s, _) := two.setSeedColor .keyword ⟨kw.r, kw.g, kw.b - (i % 5).toUInt8 - 1⟩
      let te := s.cur.themeEd
      match te.preview with
      | some c => ((otherStep s te c.key).other?.map (·.shown.cols)).getD 0
      | none => 0
    let setThemeOnly (i : Nat) : Nat :=
      (s0.setTheme (if i % 2 == 0 then sp1 else s0.themeSpec)).theme.editor.bold.toNat + 1
    let vprobe (i : Nat) : Nat :=
      let (vsp, _) := Paint.valueProbe (if i % 2 == 0 then sp1 else s0.themeSpec)
      (port.frame vsp).cols
    let (vsp1, vb1) := Paint.valueProbe sp1
    let vfr := port.frame vsp1
    let vpal := port.pal vsp1
    let decode (i : Nat) : Nat :=
      match Paint.decode fr vfr vb1 (pl.set! 0 (pl[0]! + (i % 1).toUInt32)) vpal port.placement with
      | .ok mp => mp.paints.size
      | .error _ => 0
    let reach (i : Nat) : Nat :=
      let sel : Selection := if i % 2 == 0 then .slot .editor .fg else .slot .tokKeyword .fg
      (reachOf port sp1 fr (reachChannels (ted s0).recipe? sel)).size
    let live (i : Nat) : Nat :=
      let s := PxFrame.sized s0 (w - 40 - i % 7) h
      let (s, _) := kick s (live := true)
      (cacheOf s).shown.cols
    let livePort (i : Nat) : Nat :=
      let s := PxFrame.sized s0 (w - 40 - i % 7) h
      (portOf .workbench (previewSize s) .gui s.uiMetrics).regions.size
    let lightBg := ThPair.go s0 [ThPair.k 'm']
    let bg := ThemeRecipe.ideil.seeds.get .background .light
    let bgEdit (i : Nat) : Nat :=
      (lightBg.setSeedColor .background ⟨bg.r - (i % 5).toUInt8 - 1, bg.g, bg.b⟩).1.cols
    let r0 := (ted lightBg).recipe?.getD default
    let rr (i : Nat) := r0.setSeed .background .light ⟨bg.r - (i % 5).toUInt8 - 1, bg.g, bg.b⟩
    let envOnly (i : Nat) : Nat := (ThemeRecipe.env (rr i) .light).steps.size
    let bgOnly (i : Nat) : Nat :=
      (ThemeRecipe.bgTable (ThemeRecipe.env (rr i) .light)).size
    let memoOnly (i : Nat) : Nat :=
      let e := ThemeRecipe.env (rr i) .light
      (ThemeRecipe.memoOf e (ThemeRecipe.bgTable e)).size
    let solves (i : Nat) : Nat := Id.run do
      let mut n := 0
      for j in [0:100] do
        match Ideil.Core.Color.solveL 250 0.01 ⟨30, 30, (30 + i % 3).toUInt8⟩
            (4 + (j % 50).toFloat / 10) .lighter with
        | .ok _ x => n := n + x.r.toNat
        | _ => n := n + 1
      return n + 1
    let gms (i : Nat) : Nat := Id.run do
      let mut n := 0
      for j in [0:100] do
        n := n + (Ideil.Core.Color.Rgb.ofOkLch ⟨0.5 + (j + i % 3).toFloat / 400, 0.01, 250⟩).r.toNat
      return n + 1
    let lums (i : Nat) : Nat := Id.run do
      let mut n := 0.0
      for j in [0:100] do
        n := n + Ideil.Core.Color.relLum ⟨(j + i % 3).toUInt8, 3, 4⟩
      return n.toUInt64.toNat + 1
    let deriveAll (i : Nat) : Nat :=
      (ThemeEditor.deriveAll (r0.setSeed .background .light
        ⟨bg.r - (i % 5).toUInt8 - 1, bg.g, bg.b⟩)).1.styles.size
    let (load, r) ← ThProv.withTimingLock (owner := "LeanTests/ThBudget.lean breakdown") do
      let _ ← ThProv.timeRuns 5 kickOnly
      let parts : Array (String × (Nat → Nat)) := #[("edit (rederive + setTheme)", edit),
        ("setTheme alone", setThemeOnly), ("keys (specHash, valueKey, ownerKey)", keys),
        ("previewSize", psize), ("port.frame", frame), ("  themed", themedOnly),
        ("  render", renderOnly), ("  PxFrame.screen", pxOnly), ("port.pal", pal),
        ("resolve", resolve), ("rescore all pairs", rescore), ("kick after the edit", kickOnly),
        ("Pair view: setSeedColor + otherStep", other), ("value probe frame", vprobe),
        ("decode", decode), ("reach", reach), ("live (kick live)", live),
        ("  live: portOf", livePort), ("light bg edit (setSeedColor)", bgEdit),
        ("  deriveAll", deriveAll), ("  env", envOnly), ("  bgTable", bgOnly),
        ("  memo", memoOnly), ("100 neutral solveL", solves), ("100 gamutMap", gms),
        ("100 relLum", lums)]
      let mut out := #[]
      for (n, f) in parts do
        out := out.push (n, ThProv.stats (← ThProv.timeRuns 30 f))
      return (← ThProv.loadAvg, out)
    let e1 := ThemeRecipe.env (rr 0) .light
    let b1 := ThemeRecipe.bgTable e1
    let m1 := ThemeRecipe.memoOf e1 b1
    let codes := ThemeSlot.all.filterMap fun sl =>
      ThemeRecipe.solveCode? ((ThemeRules.rule sl).fg.inMode .light)
    let seeds := m1.toList.filter (·.1.1 ≥ 64)
    let sfOnly (i : Nat) : Nat := ThemeSlot.all.foldl (init := i % 1) fun n sl =>
      n + (ThemeRecipe.surfacesOf e1 b1 sl).length
    let seedOnly (i : Nat) : Nat := seeds.foldl (init := i % 1) fun n ((code, sfs), _) =>
      let sd := ThemeRules.Seed.all[(code - 64) / 8]!
      let tiers := #[ThemeRules.Tier.text, .strong, .muted, .comment, .mark, .syntax, .bright]
      let t := tiers[(code - 64) % 8]!
      n + (ThemeRecipe.seedRgb e1.r e1.m sd t sfs).r.toNat
    let st1 ← ThProv.timeRuns 20 sfOnly
    let st2 ← ThProv.timeRuns 20 seedOnly
    LeanTests.Support.say
      note!"memo {m1.size} entries ({seeds.length} seeds) for {codes.size} solving slots; \
      surfacesOf all {ThProv.statsText st1}; seed solves {ThProv.statsText st2}"
    IO.println s!"breakdown {w} × {h} (median / p95 ms, load {load}, \
      {(c0.pairs.map (·.size)).getD 0} pairs, scene {fr.cols} × {fr.rows}, \
      {fr.chrome.size} ops):"
    for (n, (a, b)) in r do LeanTests.Support.say note!"  {n}: {a.msFloatText} / {b.msFloatText}"

end ThBudget

namespace ThBudget

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.ThemePreview
open LeanTests.Support (Check Span)
open ThDesigner (ted cacheOf feed)

/-- The cost of each part of the Check page's `↓` and `f` in pixels at 1440 × 900, printed
(`IDEIL_THEME_BUDGET_BREAKDOWN=1`). -/
def checkBreakdown (_ck : Check) : IO Unit := do
  if (← IO.getEnv "IDEIL_THEME_BUDGET_BREAKDOWN").isNone then return
  let px := ThCheck.go (ThCheck.openIn .dark2026 "px") [.key (.char '9')]
  let te := ted px
  let fs := (te.check?.map (·.failures)).getD #[]
  let scenes := (fs.extract 0 6).map fun f => (f.pair?.map (·.scene.key)).getD "-"
  IO.println s!"check: {fs.size} failures, scenes of the first: {scenes}, shown {te.scene.key}"
  let down0 := px.cur.themeEd
  let sel := px.selectCheck 1
  let (afterUpd, _) := update px (.key .down)
  let upd (i : Nat) : Nat := ((update px (.key .down)).1.cur.themeEd.hint.length + i)
  let selOnly (i : Nat) : Nat := (px.selectCheck (1 + i % 1)).cur.themeEd.checkSel
  let kickSel (i : Nat) : Nat := ((kick { sel with cols := sel.cols + i % 1 }).1.cols)
  let (k1, _) := kick sel
  let checkKick (i : Nat) : Nat := ((ThemeCheck.kick { k1 with cols := k1.cols + i % 1 }).1.cols)
  let fUpd (i : Nat) : Nat := ((update px (.key (.char 'f'))).1.cur.themeEd.hint.length + i)
  let fx := match ThemeEditor.failureAt? down0 0 with
    | some (f, _, _) => (px.selectCheck 0).fixFailure f
    | none => (px, #[])
  let fixOnly (i : Nat) : Nat := match ThemeEditor.failureAt? down0 0 with
    | some (f, _, _) => ((px.selectCheck (i % 1)).fixFailure f).1.cols
    | none => 0
  let (fk, _) := kick fx.1
  let fKick (i : Nat) : Nat := ((kick { fx.1 with cols := fx.1.cols + i % 1 }).1.cols)
  let fCheck (i : Nat) : Nat := ((ThemeCheck.kick { fk with cols := fk.cols + i % 1 }).1.cols)
  let c := cacheOf fk
  let build (i : Nat) : Nat := match c.pairs with
    | some ps => (ThemeCheck.build (UInt64.ofNat i) ps c.scoredPairs fk.themeSpec
        (ThemeCheck.palFor fk.frontEnd fk.themeSpec)).failures.size
    | none => 0
  let (load, r) ← ThProv.withTimingLock (owner := "LeanTests/ThBudget.lean breakdown") do
    let parts : Array (String × (Nat → Nat)) := #[("↓ update", upd), ("  selectCheck", selOnly),
      ("  ThemePreview.kick after ↓", kickSel), ("  ThemeCheck.kick after ↓", checkKick),
      ("f update", fUpd), ("  fixFailure", fixOnly), ("  ThemePreview.kick after f", fKick),
      ("  ThemeCheck.kick after f", fCheck), ("    build", build)]
    let mut out := #[]
    for (n, f) in parts do
      out := out.push (n, ThProv.stats (← ThProv.timeRuns 20 f))
    return (← ThProv.loadAvg, out)
  IO.println s!"check breakdown 1440 × 900 (median / p95 ms, load {load}; ↓ to scene \
    {(ted afterUpd).scene.key}, reach changed \
    {((cacheOf afterUpd).reach.map (·.1.sel)) != ((cacheOf px).reach.map (·.1.sel))}):"
  for (n, (a, b)) in r do LeanTests.Support.say note!"  {n}: {a.msFloatText} / {b.msFloatText}"

end ThBudget

namespace ThBudget

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.ThemePreview
open LeanTests.Support (Check Span)
open ThDesigner (ted cacheOf feed)
open ThPixel (openAt feedG)

/-- One measured row: its name, its budget (p95) and the samples. -/
structure Row where
  /-- What is measured. -/
  name : String
  /-- The budget of its p95. -/
  budget : LeanTests.Support.Span
  /-- The samples. -/
  samples : Array LeanTests.Support.Span

/-- The differences `f i - g i` in ms of `n` pairs, each pair timed back to back (`f` first on even
`i`, `g` first on odd `i`, so neither always runs on a warmer cache): a cost that `f` adds to `g`,
measured so that the machine's load drifting between two separate series does not enter it. A
negative difference counts as 0. -/
def pairedDiffs (n : Nat) (f g : Nat → Nat) : IO (Array LeanTests.Support.Span) := do
  let mut out : Array LeanTests.Support.Span := #[]
  let mut sink := 0
  for i in [0:n] do
    let time (h : Nat → Nat) : IO (LeanTests.Support.Span × Nat) := do
      let (v, t) ← LeanTests.Support.timeOfPure fun _ => h i
      return (t, v)
    let ((a, va), (b, vb)) ← if i % 2 == 0 then do let a ← time f; let b ← time g; pure (a, b)
      else do let b ← time g; let a ← time f; pure (a, b)
    sink := sink + va + vb
    -- (a span less a longer one is no time: a negative difference counts as 0)
    out := out.push (a - b)
  if sink == 0xFFFFFFFFFFFF then IO.println ""
  return out

/-- The answer of the job `pick` finds among the commands of the step that feeds `es` to `s`
(the job's work done here, as the job does it off the main thread), and the state after that step;
`none` when the step asks no such job. -/
def askedJob (s : State) (es : List Event) (pick : Cmd → Option Event) : State × Option Event :=
  let (s1, cs) := feed s es
  (s1, cs.findSome? pick)

/-- The recipe job's answer (`AppJob.themeWork`) to a command. -/
def workAnswer : Cmd → Option Event
  | .io (.themeWork r ed l key) =>
    some (.app (.themeWork key (r.work l ThemeEditor.takenNames ed)))
  | _ => none

/-- The map job's answer (`AppJob.themeMap`) to a command. -/
def mapAnswer : Cmd → Option Event
  | .io (.themeMap sc size fe sp m key) =>
    let (mp, shape) := runMap sc size fe sp m
    some (.app (.themeMap key mp shape))
  | _ => none

/-- The step that takes the answer of the job `pick` finds after the step that feeds `es` to `s`,
ready to time (`i` keeps each run apart); the job's work and the first step done before. -/
def answerStep (s : State) (es : List Event) (pick : Cmd → Option Event) : IO (Nat → Nat) := do
  let (s1, ev?) ← pure (askedJob s es pick)
  let some ev := ev? | return fun i => i
  if s1.cols == 0 then IO.println ""
  return fun i => (ted (update s1 ev).1).hint.length + i

/-- The step that takes the map job's answer after the recipe job's answer to the step that feeds
`es` to `s` (a mode switch: the theme shown changes, then its scene's map is decoded again). -/
def mapAfterWork (s : State) (es : List Event) : IO (Nat → Nat) := do
  let (s1, ev?) ← pure (askedJob s es workAnswer)
  let some ev := ev? | return fun i => i
  let (s2, cs) ← pure (update s1 ev)
  let some mev := cs.findSome? mapAnswer | return fun i => i
  if s2.cols == 0 then IO.println ""
  return fun i => (ted (update s2 mev).1).hint.length + i

/-- The designer's budgets at 1440 × 900 and 2560 × 1440 points, compiled, under the timing lock
with the load (the record's section 10): a colour edit (a seed nudge, with one preview and with
the Pair view; the light mode's own background, which derives every slot) 4 ms; the probes when
the value key changes 10 ms; the selection's reach 4 ms; a live resize's frame 4 ms; what the
embedded preview adds to a pointer move's frame 0.5 ms (the median of paired differences,
`pairedDiffs`); on the Check page a move to a
failure and Fix in a scene shown before 4 ms, a move to a scene not shown yet 10 ms (its probes);
the keys whose work the recipe and map jobs do (`m` making the other mode, `z` after it, `o`, `C`,
`M`, `s` to a scene not shown yet): the key's step and the step of each job's answer 4 ms.
Every p95 within its budget is a check; the timing stage reports a failure above load 8 as not
comparable (`capTimingLoad`: these steps of 2-4 ms move by a millisecond at loads well below the
core count, when work lands on the efficiency cores). -/
def timing (ck : Check) : IO Unit := do
  LeanTests.Support.capTimingLoad 8
  let mut rows : Array (Nat × Nat × Row) := #[]
  let mut load := 0.0
  for (w, h) in #[(1440, 900), (2560, 1440)] do
    let s0 := ThDesigner.withRecipe (openAt w h .ideilDark)
    let s0 := feedG (s0.select (.seed .keyword)) [.focus true]
    let two := feedG s0 [.key (.char 'P')]
    let kw := ThemeRecipe.ideil.seeds.get .keyword .dark
    let nudge (s : State) (i : Nat) : Nat :=
      let (s, _) := s.setSeedColor .keyword ⟨kw.r, kw.g, kw.b - (i % 5).toUInt8 - 1⟩
      let (s, _) := kick s
      (cacheOf s).shown.cols + ((ted s).other?.map (·.shown.cols)).getD 0
    let lightOne := ThPair.go s0 [ThPair.k 'm']
    let lightTwo := ThPair.go two [ThPair.k 'm']
    let bg := ThemeRecipe.ideil.seeds.get .background .light
    let bgEdit (s : State) (i : Nat) : Nat :=
      let (s, _) := s.setSeedColor .background ⟨bg.r - (i % 5).toUInt8 - 1, bg.g, bg.b⟩
      let (s, _) := kick s
      (cacheOf s).shown.cols + ((ted s).other?.map (·.shown.cols)).getD 0
    let c0 := cacheOf s0
    let probes (i : Nat) : Nat :=
      let te := ted s0
      let c := { c0 with mapKeys := ((i + 1).toUInt64, c0.mapKeys.2) }
      let (s, _) := kick (s0.setThemeEd { te with preview := some c })
      (cacheOf s).map.paints.size
    let reach (i : Nat) : Nat :=
      match (ted s0).port with
      | some p =>
        let sel : Selection := if i % 2 == 0 then .slot .editor .fg else .slot .tokKeyword .fg
        (reachOf p s0.themeSpec c0.frame (reachChannels (ted s0).recipe? sel)).size
      | none => 0
    let live (s : State) (i : Nat) : Nat :=
      let s := PxFrame.sized s (w - 40 - i % 7) h
      let (s, _) := kick s (live := true)
      (cacheOf s).shown.cols + ((ted s).other?.map (·.shown.cols)).getD 0
    let pr := (ThemeEditor.previewPt? s0).getD ⟨0, 0, 1, 1⟩
    let at_ (i : Nat) : State :=
      { s0 with hoverPt := some (pr.x + (i * 37) % pr.w, pr.y + (i * 23) % pr.h) }
    let frame (i : Nat) : Nat := (Draw.frame (at_ i)).chrome.size
    let bare (i : Nat) : Nat :=
      let s := at_ i
      (PxFrame.screen s (render s s.cols s.rows)).chrome.size
    -- the Check page: failures 0 and 1 in two scenes, both shown once (parked)
    let ck0 := ThCheck.go (ThDesigner.withRecipe (openAt w h .dark2026)) [.key (.char '9')]
    let warm := ThCheck.go (ThCheck.go (ck0.selectCheck 0) []) [.key .down]
    let at0 := ThCheck.go (warm.selectCheck 0) []
    let step (s : State) (es : List Event) (i : Nat) : Nat :=
      let (s1, _) := feed s es
      (ted s1).hint.length + i
    -- a scene not shown yet: from a designer that has shown none but its first
    let fresh := ThCheck.go ck0 []
    -- the keys the recipe and map jobs work for: from IDEiL Dark, not a pair yet, the system dark
    let k0 := { s0 with sysLight? := some false }
    let afterM := feedG k0 [.key (.char 'm')]
    let key (c : Char) : List Event := [.key (.char c)]
    let mWork ← answerStep k0 (key 'm') workAnswer
    let mMap ← mapAfterWork k0 (key 'm')
    let oWork ← answerStep afterM (key 'o') workAnswer
    let cWork ← answerStep k0 (key 'C') workAnswer
    let fWork ← answerStep k0 (key 'M') workAnswer
    let sMap ← answerStep k0 (key 's') mapAnswer
    let zMap ← answerStep afterM (key 'z') mapAnswer
    let (load', r) ← ThProv.withTimingLock (owner := "LeanTests/ThBudget.lean timing") do
      let _ ← ThProv.timeRuns 5 (nudge s0)
      let mut out : Array Row := #[]
      out := out.push ⟨"seed nudge, one preview", .ofMs 4, ← ThProv.timeRuns 40 (nudge s0)⟩
      out := out.push ⟨"seed nudge, Pair view", .ofMs 4, ← ThProv.timeRuns 30 (nudge two)⟩
      out := out.push ⟨"light background, one preview", .ofMs 4,
        ← ThProv.timeRuns 30 (bgEdit lightOne)⟩
      out := out.push ⟨"light background, Pair view", .ofMs 4,
        ← ThProv.timeRuns 30 (bgEdit lightTwo)⟩
      out := out.push ⟨"probes on a value-key change (the step: the map job decodes)", .ofMs 4,
        ← ThProv.timeRuns 30 probes⟩
      out := out.push ⟨"reach", .ofMs 4, ← ThProv.timeRuns 40 reach⟩
      out := out.push ⟨"live resize, one preview", .ofMs 4, ← ThProv.timeRuns 30 (live s0)⟩
      out := out.push ⟨"live resize, Pair view", .ofMs 4, ← ThProv.timeRuns 30 (live two)⟩
      -- the pointer move: the frame with the preview less the one without, each pair taken back
      -- to back at the same pointer (so a burst of load meets both), the median of 160 pairs
      out := out.push ⟨"embed added to a pointer move (median)", .ofUs 500,
        #[(ThProv.stats (← pairedDiffs 160 frame bare)).1]⟩
      out := out.push ⟨"Check ↓ to a scene shown before", .ofMs 4,
        ← ThProv.timeRuns 20 (step at0 [.key .down])⟩
      out := out.push ⟨"Check f in a scene shown before", .ofMs 4,
        ← ThProv.timeRuns 20 (step at0 [.key (.char 'f')])⟩
      out := out.push ⟨"Check ↓ to a scene not shown yet", .ofMs 10,
        ← ThProv.timeRuns 20 (step (fresh.selectCheck 0) [.key .down])⟩
      out := out.push ⟨"m (the other mode made): the key", .ofMs 4,
        ← ThProv.timeRuns 20 (step k0 (key 'm'))⟩
      out := out.push ⟨"m: the recipe job's answer", .ofMs 4, ← ThProv.timeRuns 20 mWork⟩
      out := out.push ⟨"m: the map job's answer", .ofMs 4, ← ThProv.timeRuns 20 mMap⟩
      out := out.push ⟨"z after m", .ofMs 4, ← ThProv.timeRuns 20 (step afterM (key 'z'))⟩
      out := out.push ⟨"z after m: the map job's answer", .ofMs 4, ← ThProv.timeRuns 20 zMap⟩
      out := out.push ⟨"o: the key", .ofMs 4, ← ThProv.timeRuns 20 (step afterM (key 'o'))⟩
      out := out.push ⟨"o: the recipe job's answer", .ofMs 4, ← ThProv.timeRuns 20 oWork⟩
      out := out.push ⟨"C: the key", .ofMs 4, ← ThProv.timeRuns 20 (step k0 (key 'C'))⟩
      out := out.push ⟨"C: the recipe job's answer", .ofMs 4, ← ThProv.timeRuns 20 cWork⟩
      out := out.push ⟨"M: the key", .ofMs 4, ← ThProv.timeRuns 20 (step k0 (key 'M'))⟩
      out := out.push ⟨"M: the recipe job's answer", .ofMs 4, ← ThProv.timeRuns 20 fWork⟩
      out := out.push ⟨"s to a scene not shown yet", .ofMs 4,
        ← ThProv.timeRuns 20 (step k0 (key 's'))⟩
      out := out.push ⟨"s: the map job's answer", .ofMs 4, ← ThProv.timeRuns 20 sMap⟩
      return (← ThProv.loadAvg, out)
    load := max load load'
    rows := rows ++ r.map fun x => (w, h, x)
  -- each row's p95 against its budget
  let mut bounds := #[]
  for (w, h, x) in rows do
    let (m, p) := ThProv.stats x.samples
    LeanTests.Support.say
      note!"timing {w} × {h}: {x.name} {m.msFloatText} / {p.msFloatText} ms (budget \
      {x.budget.msFloatText})"
    bounds := bounds.push (s!"{x.name} at {w} × {h}", p, x.budget)
  IO.println s!"timing: load {load}{if load > 8 then " (above 8: measure \
    on a quiet machine)" else ""}"
  LeanTests.Support.boundCheckAll ck
      "every designer budget is met at 1440 × 900 and 2560 × 1440 (p95)" bounds s!"load {load}"

end ThBudget
