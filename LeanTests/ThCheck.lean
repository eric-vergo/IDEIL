/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.ThRecipeJobs
import LeanTests.ThPixel

/-!
# The theme designer's Check page

Run from `LeanTests/Gui.lean`'s `main` with `IDEIL_TH7_ONLY=1`.
-/

namespace ThCheck

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.ThemePreview
open LeanTests.Support (Check)
open ThDesigner (base openD feed key runJobs ted cacheOf)

/-- A source in words. -/
def srcStr : Paint.Source → String
  | .slot k ch => s!"{k.key}.{ch.key}"
  | .viaDefault k ch => s!"dflt({k.key}.{ch.key})"
  | .ansi n => s!"ansi{n}"
  | .termDefault => "termDefault"
  | .termAnsi n => s!"termAnsi{n}"
  | .derived s => s!"derived({s.label})"
  | .fixed _ => "fixed"

/-- A paint in words. -/
def paintStr (p : Paint.Paint) : String :=
  let o := match p.owner with
    | .slot k ch => s!"{k.key}.{ch.key}"
    | .site s => s!"site({s.label})"
    | .pending => "pending"
    | .none => "none"
  s!"{srcStr p.drawn}/{o}"

/-- Exploration: what the measured pairs of each preset are. -/
def explore (_ck : Check) : IO Unit := do
  for gui in [false, true] do
    for (sp, k) in Paint.presetMatrix.zip Paint.presetKeys do
      let (s, cs) := openD (base 140 40 sp (gui := gui))
      let s := runJobs s cs
      let c := cacheOf s
      let sc := c.scoredPairs
      let fs := (ThemeEditor.failures c).getD #[]
      let unm := sc.filter fun (p, r?) => r?.isNone && p.role != .surface
      let prog := fs.filter fun (p, _) => p.bg.site? == some .program || p.fg.site? == some .program
      let rev := sc.filter fun (p, _) => p.fg.drawn matches .slot _ .bg
      IO.println s!"{k} gui={gui}: pairs {sc.size} failing {fs.size} unmeasurable {unm.size} \
        program-failing {prog.size} reverse {rev.size}"
      if k == "dark2026" || k == "ideilDark" || k == "ideilLight" then
        for (p, r) in fs.toList.take 40 do
          IO.println s!"   {ThemeEditor.ratioText r} {paintStr p.fg} on {paintStr p.bg} \
            {reprStr p.role} {p.scene.key} {p.where_}"
      for (p, r?) in rev.toList.take 6 do
        IO.println s!"   rev {r?.map ThemeEditor.ratioText} {paintStr p.fg} on {paintStr p.bg} \
          {p.scene.key} {p.where_}"

/-- Exploration: the pixel GUI's failing pairs of each preset. -/
def explorePx (_ck : Check) : IO Unit := do
  for (sp, k) in Paint.presetMatrix.zip Paint.presetKeys do
    let s := ThPixel.openAt 1440 900 sp
    let c := cacheOf s
    let sc := c.scoredPairs
    let fs := (ThemeEditor.failures c).getD #[]
    let unm := sc.filter fun (p, r?) => r?.isNone && p.role != .surface
    let prog := fs.filter fun (p, _) => p.bg.site? == some .program || p.fg.site? == some .program
    let rev := sc.filter fun (p, _) => p.fg.drawn matches .slot _ .bg
    let der := sc.filter fun (p, _) => p.fg.site?.isSome || p.bg.site?.isSome
    IO.println s!"{k} px: pairs {sc.size} failing {fs.size} unmeasurable {unm.size} \
      program-failing {prog.size} reverse {rev.size} site {der.size}"
    if k == "dark2026" || k == "ideilDark" || k == "ideilLight" then
      for (p, r) in fs do
        IO.println s!"   {ThemeEditor.ratioText r} {paintStr p.fg} on {paintStr p.bg} \
          {reprStr p.role} {p.scene.key} {p.where_}"
    for (p, r?) in rev.toList.take 6 do
      IO.println s!"   rev {r?.map ThemeEditor.ratioText} {paintStr p.fg} on {paintStr p.bg} \
        {p.scene.key} {p.where_}"
    if k == "dark2026" then
      for (p, r?) in der.toList.take 30 do
        IO.println s!"   site {r?.map ThemeEditor.ratioText} {paintStr p.fg} on {paintStr p.bg} \
          {p.scene.key} {p.where_}"

end ThCheck
