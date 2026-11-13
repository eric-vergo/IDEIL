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

/-- A failure in words. -/
def failStr (f : ThemeCheck.Failure) : String :=
  s!"{ThemeEditor.ratioText f.ratio}<{ThemeEditor.ratioText f.target} {f.inkName} on \
    {f.surfaceName} · {f.place}"

/-- The designer opened on `sp` in front end `fe` (`px`: the pixel GUI at 1440 × 900), its jobs
answered. -/
def openIn (sp : ThemeSpec) (fe : String) : State :=
  if fe == "px" then ThPixel.openAt 1440 900 sp else
  let (s, cs) := openD (base 140 40 sp (gui := fe == "cells"))
  runJobs s cs

/-- Exploration: the Check list of each preset in each front end. -/
def explore (_ck : Check) : IO Unit := do
  for fe in ["term", "cells", "px"] do
    for (sp, k) in Paint.presetMatrix.zip Paint.presetKeys do
      let s := openIn sp fe
      let fs := (ThemeEditor.failuresNow? s).getD #[]
      IO.println s!"{k} {fe}: {fs.size} failures"
      if k == "dark2026" || k == "ideilDark" || k == "ideilLight" then
        for f in fs do IO.println s!"   {failStr f}"

end ThCheck
