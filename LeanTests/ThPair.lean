/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.ThemeFile
import LeanTests.Support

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
   other mode for that mode's theme; a file of one mode is written and read as before.
-/

namespace ThPair

open Ideil.UI Ideil.UI.ThemeRules Ideil.Project
open LeanTests.Support (Check)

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
    (ThemeRecipe.otherName "Dark 2026" .dark == "Light 2026" &&
      ThemeRecipe.otherName "Mine" .light == "Mine Dark") ""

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

/-- Every check of this module that runs in the stub suite. -/
def run (ck : Check) : IO Unit := do
  contrastChecks ck
  lineChecks ck
  fileChecks ck

/-- The checks on the scenes (the th-only stage). -/
def runAll (_ck : Check) : IO Unit := pure ()

/-- The timing of the Pair view (the th-only stage). -/
def runTiming (_ck : Check) : IO Unit := pure ()

end ThPair
