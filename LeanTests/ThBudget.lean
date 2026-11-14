/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.ThCompose
import LeanTests.ThPair

/-!
# The theme designer's budgets at every size

The record's budgets (median; p95, compiled): a colour edit 4 ms added to the step, the probes on a
value-key change 10 ms, the selection's reach 4 ms, a live resize's frame 4 ms, the pixel ops a
pointer move adds 0.5 ms; measured at 1440 × 900 and 2560 × 1440 points.

`breakdown` (`IDEIL_TH18_BREAKDOWN=1`) prints what each part of a step costs.
-/

namespace ThBudget

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.ThemePreview
open LeanTests.Support (Check)
open ThDesigner (ted cacheOf)
open ThPixel (openAt feedG)

/-- The cost of each part of a seed nudge's step, printed (`IDEIL_TH18_BREAKDOWN=1`). -/
def breakdown (_ck : Check) : IO Unit := do
  if (← IO.getEnv "IDEIL_TH18_BREAKDOWN").isNone then return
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
      (reachOf port sp1 fr sel).size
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
    let (load, r) ← ThProv.withTimingLock (owner := "TH18 (LeanTests/ThBudget.lean breakdown)") do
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
    IO.println s!"TH18 breakdown {w} × {h} (median / p95 ms, load {load}, \
      {(c0.pairs.map (·.size)).getD 0} pairs, scene {fr.cols} × {fr.rows}, \
      {fr.chrome.size} ops):"
    for (n, (a, b)) in r do IO.println s!"  {n}: {a} / {b}"

end ThBudget
