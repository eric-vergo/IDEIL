/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.ThemeFile
import LeanTests.Support.TempDir
import LeanTests.Support.Check

/-!
# Theme file tests: the recipe in `theme.conf`

Run from `LeanTests/Gui.lean`'s `main`. Checks of `Ideil/Project/ThemeFile.lean`'s reader and
writer of the recipe's `#@` lines:

1. a file of today (no `#@` lines, or `#@` lines without the header) reads as before: no recipe,
   no reported line, and writing a theme without a recipe gives today's text byte for byte;
2. print then parse is the identity on the recipe (IDEiL's own in both modes, a rich recipe, the
   Fit of every shipped preset), with nothing reported and nothing edited outside, and the reader
   without recipes (`ThemeSpec.ofTextReport`) reads such a file with no ignored line;
3. a slot line edited by hand wins: it becomes an override and its slot is listed as edited
   outside; the seeds stay;
4. hostile `#@` lines (oversized, control and direction-changing characters, truncated, wrong
   keys, past the line cap) are rejected by line number, the rest still loads, and the launch
   message counts them; names are cleaned so that they read back the same;
5. on disk: a file written and read through an explicit path; with the theme file off (the test
   executables) the designer's Save writes nothing;
6. the digest line says which side was edited by hand: a seed, contrast or tint line edited alone
   wins (the theme follows it, nothing becomes an override, at launch too); a slot line edited
   alone wins as an override; both edited: the slot lines win and the launch message says so; a
   file without the line reads as before; a line not understood, oversized or hostile is
   reported; a wrong digest only means edited.
-/

namespace ThFile

open Ideil.UI Ideil.UI.ThemeRules Ideil.Project
open LeanTests.Support (Check withRtTempDir)

/-- A recipe with every kind of line: a light override, a pin, a link, controls, a name with `=`,
shown in the light mode. -/
private def rich : ThemeRecipe :=
  let r := ((ThemeRecipe.ideil.setOverride .light .tokKeyword
      { fg := .rgb 1 2 3, bold := true }).pin .gutter |>.link? .codeLens .dim).getD
    ThemeRecipe.ideil
  { r with nameDark := "My = theme", contrast := .high, tint := 50, mode := .light }

/-- The file of a recipe in its shown mode. -/
private def fileOf (r : ThemeRecipe) : String :=
  ThemeFile.toText (r.derive r.mode) (some r)

/-- Whether the file of `r` reads back as `r` exactly, nothing reported, nothing edited. -/
private def back (r : ThemeRecipe) : Bool :=
  let c := ThemeFile.ofText (fileOf r)
  c.spec == (r.derive r.mode).complete && c.recipe == some r && c.editedOutside.isEmpty &&
    c.bad.isEmpty

/-- `t`'s lines with the line that starts with `k` replaced by `l`. -/
private def replaceLine (t k l : String) : String :=
  Ideil.Core.KeyValue.render ((Ideil.Core.KeyValue.lines t).filterMap fun x =>
    if x.isEmpty then none else some (if x.startsWith k then l else x))

/-- Files of today. -/
private def oldChecks (ck : Check) : IO Unit := do
  let specs := #[ThemeSpec.dark2026, ThemeSpec.light, ThemeSpec.dark16, ThemeSpec.ideilDark]
  let same := specs.all fun sp =>
    let t := sp.complete.toText
    let c := ThemeFile.ofText t
    ThemeFile.toText sp == t && c.spec == ThemeSpec.ofText t && c.recipe.isNone &&
      c.bad.isEmpty && c.editedOutside.isEmpty
  ck "TH4: a file without #@ lines reads as before, no recipe; saving without one is unchanged"
    same ""
  let t := ThemeSpec.light.toText ++ "#@ tint = 50\n#@ junk\n# a comment\n"
  let c := ThemeFile.ofText t
  ck "TH4: #@ lines without the header are comments: no recipe, no reported line"
    (c.recipe.isNone && c.bad.isEmpty && c.spec == ThemeSpec.ofText t) s!"{c.bad}"
  let hand := "name = Mine\nbogus line\ntoken.keyword = #010203\n"
  let c := ThemeFile.ofText hand
  ck "TH4: ignored slot lines are still reported (line 2)"
    (c.bad == #[2] && c.recipe.isNone) s!"{c.bad}"

/-- Print then parse. -/
private def roundChecks (ck : Check) : IO Unit := do
  let light := { ThemeRecipe.ideil with mode := .light }
  let fits := #[(ThemeSpec.dark2026, ThemeMode.dark), (.light2026, .light), (.light, .light),
    (.dark16, .dark)].map fun (sp, m) => ThemeRecipe.fit sp m
  let failed := (#[ThemeRecipe.ideil, light, rich] ++ fits).zipIdx.filterMap fun (r, i) =>
    if back r then none else some i
  ck "TH4: print then parse is the identity on the recipe (IDEiL, a rich recipe, preset Fits)"
    failed.isEmpty s!"cases {failed}"
  let t := fileOf rich
  let (sp, ignored) := ThemeSpec.ofTextReport t
  ck "TH4: the reader without recipes reads such a file with no ignored line"
    (ignored.isEmpty && sp == (rich.derive .light).complete) s!"{ignored}"
  let slotLines := (Ideil.Core.KeyValue.lines t).filter fun l =>
    !l.isEmpty && !l.startsWith "#@"
  ck "TH4: the slot lines are written in full, as without a recipe, then the recipe and its digest"
    (Ideil.Core.KeyValue.render slotLines == (rich.derive .light).complete.toText &&
      t.endsWith (Ideil.Core.KeyValue.render
        (rich.toLines.push (ThemeFile.digestLine (rich.derive .light) rich)))) ""
  ck "TH4: writing what was read gives the same text"
    (let c := ThemeFile.ofText t; ThemeFile.toText c.spec c.recipe == t) ""

/-- Slot lines edited by hand. -/
private def editChecks (ck : Check) : IO Unit := do
  let t := fileOf ThemeRecipe.ideil
  let t' := replaceLine t "token.keyword =" "token.keyword = #123456 italic"
  let c := ThemeFile.ofText t'
  let ok := match c.recipe with
    | some r => r.derive .dark == c.spec.complete && r.seeds == ThemeRecipe.ideil.seeds &&
      r.override? .dark .tokKeyword == some { fg := .rgb 0x12 0x34 0x56, italic := true } &&
      -- the slots that follow the keyword's colour keep the value their own lines give
      (r.overrides .dark).map (·.1) == #[.tokKeyword, .tokHashCommand, .tokInterp]
    | none => false
  ck "TH4: an edited slot line wins: it becomes an override, listed as edited outside"
    (ok && c.editedOutside == #[.tokKeyword] && c.bad.isEmpty)
    s!"{c.editedOutside.map (·.key)} {(c.recipe.map fun r => (r.overrides .dark).map (·.1.key))}"
  -- a surface edited by hand: every slot solved on it keeps the value its line gives
  let t2 := replaceLine t "editor.text =" "editor.text = #EEEEEE bg:#30102A"
  let c2 := ThemeFile.ofText t2
  ck "TH4: an edited surface: the recipe derives the file's slot lines exactly"
    (c2.recipe.map (·.derive .dark) == some c2.spec.complete && c2.editedOutside.contains .editor)
    s!"{c2.editedOutside.map (·.key)}"
  -- the name and the radius come from the slot lines
  let t3 := replaceLine (replaceLine t "name =" "name = Renamed") "radius =" "radius = 9"
  let c3 := ThemeFile.ofText t3
  ck "TH4: the name and radius lines win over the recipe's"
    (c3.recipe.map (fun r => (r.nameDark, r.radiusPx)) == some ("Renamed", 9) &&
      c3.editedOutside.isEmpty) ""

/-- `t`'s lines with the line that starts with `k` dropped. -/
private def dropLine (t k : String) : String :=
  Ideil.Core.KeyValue.render ((Ideil.Core.KeyValue.lines t).filter fun x =>
    !x.isEmpty && !x.startsWith k)

/-- Which side of a file was edited by hand: the digest line. -/
private def digestChecks (ck : Check) : IO Unit := do
  let r := ThemeRecipe.ideil
  let t := fileOf r
  let c := ThemeFile.ofText t
  ck "recipe digest: a file written with a recipe ends with its digest line; read back unedited"
    ((Ideil.Core.KeyValue.lines t).any (·.startsWith "#@ digest = ") && c.editedOutside.isEmpty &&
      !c.recipeEdited && !c.bothEdited && c.bad.isEmpty && c.recipe == some r) ""
  -- only a recipe line edited: the recipe wins, nothing becomes an override
  let mut bad : Array String := #[]
  for (k, l) in [("#@ seed.accent =", "#@ seed.accent = #E03030"),
      ("#@ seed.keyword =", "#@ seed.keyword = #00FF00"), ("#@ contrast =", "#@ contrast = high"),
      ("#@ tint =", "#@ tint = 40")] do
    let te := replaceLine t k l
    let ce := ThemeFile.ofText te
    let want := (ThemeFile.recipeOf (Ideil.Core.KeyValue.lines te)).1.map fun r => r.derive r.mode
    let ok := ce.recipeEdited && !ce.bothEdited && ce.editedOutside.isEmpty && ce.bad.isEmpty &&
      ce.recipe.any (fun r => (r.overrides .dark).isEmpty) &&
      want.map (·.styles) == some ce.spec.styles && ce.spec.styles != c.spec.styles &&
      ThemeFile.specOfText te == ce.spec && ThemeFile.launchNote "theme.conf" te == none
    if !ok then bad := bad.push s!"{k} {ce.editedOutside.size} {ce.recipeEdited}"
  ck "recipe digest: a hand-edited seed, contrast or tint line wins: no override, the theme follows"
    bad.isEmpty s!"{bad}"
  -- the keyword seed: the keyword's colour changed, at launch too
  let tk := replaceLine t "#@ seed.keyword =" "#@ seed.keyword = #00FF00"
  ck "recipe digest: the keyword seed edited by hand changes the keyword's colour at launch"
    ((ThemeFile.specOfText tk).get .tokKeyword != c.spec.get .tokKeyword &&
      (ThemeFile.atLaunchOf (some "/x/theme.conf") (some "/x/theme.conf") (some tk)).start?.map
        (·.get .tokKeyword) == some ((ThemeFile.specOfText tk).get .tokKeyword)) ""
  -- only a slot line edited: it wins, alone listed
  let ts := replaceLine t "token.keyword =" "token.keyword = #123456 italic"
  let cs := ThemeFile.ofText ts
  ck "recipe digest: a hand-edited slot line wins as an override, the only slot listed"
    (cs.editedOutside == #[.tokKeyword] && !cs.recipeEdited && !cs.bothEdited &&
      cs.spec.get .tokKeyword == { fg := .rgb 0x12 0x34 0x56, italic := true }) ""
  -- both edited: the slot lines win and the launch message says both were edited
  let tb := replaceLine ts "#@ seed.accent =" "#@ seed.accent = #E03030"
  let cb := ThemeFile.ofText tb
  ck "recipe digest: both sides edited: the slot lines win, and the launch message says both"
    (cb.bothEdited && !cb.recipeEdited && cb.editedOutside.contains .tokKeyword &&
      cb.spec == ThemeSpec.ofText tb && (ThemeFile.launchNote "theme.conf" tb).any
        fun m => (m.splitOn "were both edited by hand").length == 2)
    s!"{ThemeFile.launchNote "theme.conf" tb}"
  -- a file without the digest line (an older build's) behaves as before
  let to := dropLine (replaceLine t "#@ seed.accent =" "#@ seed.accent = #E03030") "#@ digest"
  let co := ThemeFile.ofText to
  ck "recipe digest: without the digest line a seed edit is taken as slot edits, as before"
    (!co.recipeEdited && !co.bothEdited && !co.editedOutside.isEmpty &&
      co.spec == ThemeSpec.ofText to && co.bad.isEmpty) ""
  -- a digest line not understood is an ignored line; a wrong one only means edited
  let tm := replaceLine t "#@ digest =" "#@ digest = 12345 nothex"
  let cm := ThemeFile.ofText tm
  ck "recipe digest: a digest line that is not understood is reported, the file reads as before"
    (cm.bad.size == 1 && cm.editedOutside.isEmpty && !cm.recipeEdited && cm.spec == c.spec) ""
  let tw := replaceLine t "#@ digest =" "#@ digest = 0123456789abcdef 0123456789abcdef"
  let cw := ThemeFile.ofText tw
  ck "recipe digest: a wrong digest only means edited: the slot lines win"
    (cw.spec == c.spec && !cw.recipeEdited && cw.bothEdited && cw.editedOutside.isEmpty) ""
  let th := replaceLine t "#@ digest =" ("#@ digest = " ++ String.ofList (List.replicate 600 'a'))
  let tbidi := replaceLine t "#@ digest =" "#@ digest = 0123456789abcdef‮ 0123456789abcdef"
  ck "recipe digest: an oversized or hostile digest line is rejected, the file reads as before"
    ((ThemeFile.ofText th).bad.size == 1 && (ThemeFile.ofText tbidi).bad.size == 1 &&
      (ThemeFile.ofText th).spec == c.spec && (ThemeFile.ofText tbidi).spec == c.spec) ""
  -- a second digest line is reported
  let t2 := t ++ (Ideil.Core.KeyValue.lines t).foldl (init := "") fun acc l =>
    if l.startsWith "#@ digest" then acc ++ l ++ "\n" else acc
  ck "recipe digest: a second digest line is reported" ((ThemeFile.ofText t2).bad.size == 1) ""
  -- save after a recipe edit: a fresh digest, read back unedited
  let resaved := ThemeFile.toText cb.spec cb.recipe
  let cr := ThemeFile.ofText resaved
  ck "recipe digest: saving what was read writes a fresh digest; it reads back unedited"
    (!cr.recipeEdited && !cr.bothEdited && cr.editedOutside.isEmpty) ""

/-- Hostile `#@` lines. -/
private def hostileChecks (ck : Check) : IO Unit := do
  let base := ThemeSpec.ideilDark.complete.toText
  let n0 := (Ideil.Core.KeyValue.lines base).size - 1  -- the slot lines (the last is empty)
  let lines := #[ThemeRecipe.header,
    "#@ name.dark = " ++ String.ofList (List.replicate 600 'x'),  -- oversized
    "#@ name.dark = evil\x1b[31m",  -- a control character
    "#@ name.light = abc\u202Edef",  -- a direction change
    "#@ seed.acc",  -- truncated
    "#@ seed.accent = #12",  -- truncated value
    "#@ shade = 3",  -- a wrong key
    "#@ override.dark.nowhere = #FFFFFF",  -- a wrong slot
    "#@\x00 tint = 50",  -- NUL
    "#@ tint = 50"]  -- a good line, still read
  let t := base ++ Ideil.Core.KeyValue.render lines
  let c := ThemeFile.ofText t
  let expect := (Array.range 8).map (n0 + 2 + ·)
  ck "TH4: hostile #@ lines are rejected line by line, the rest loads"
    (c.bad == expect && c.recipe.map (·.tint) == some 50 &&
      c.recipe.map (·.nameDark) == some "IDEiL Dark" &&
      c.recipe.map (·.nameLight) == some "IDEiL Light" &&
      c.spec == ThemeSpec.ofText t) s!"{c.bad} vs {expect}"
  ck "TH4: the launch message counts the rejected lines"
    (ThemeSpec.badLinesMessage "theme.conf" c.bad ==
      some s!"theme.conf: 8 lines ignored (first: line {n0 + 2})") ""
  -- past the cap: only the first `maxRecipeLines` `#@` lines are read
  let many := Array.replicate (ThemeFile.maxRecipeLines + 3) "#@ tint = 50"
  let cm := ThemeFile.recipeOf (#[ThemeRecipe.header] ++ many)
  ck "TH4: #@ lines past the cap are rejected"
    (cm.1.isSome && cm.2 == #[4097, 4098, 4099, 4100] &&
      ThemeFile.maxRecipeLines == 4096) s!"{cm.2}"
  -- names typed in the designer are cleaned so that they read back the same
  let named := { ThemeRecipe.ideil with nameLight := "  A\x1bB\u202EC " }
  let cn := ThemeFile.ofText (ThemeFile.toText (ThemeRecipe.ideil.derive .dark) (some named))
  ck "TH4: a name with control characters is cleaned on save and reads back the same"
    (cn.recipe.map (·.nameLight) == some "ABC" && cn.bad.isEmpty)
    s!"{cn.recipe.map (·.nameLight)}"
  -- garbage never crashes: every slice of a recipe file, cut anywhere
  let full := fileOf rich
  let cuts := (List.range 40).map fun i => (full.take (full.length * i / 40)).toString
  let total := cuts.all fun s => (ThemeFile.ofText s).spec.styles.size == ThemeSlot.all.size
  ck "TH4: a recipe file cut anywhere still loads" total ""

/-- On disk. -/
private def diskChecks (ck : Check) : IO Unit := do
  withRtTempDir fun dir => do
    let f := dir / "theme.conf"
    let ok ← ConfigDir.writeText f (fileOf rich)
    let c ← ThemeFile.readContents? f
    let (start, _) ← ThemeFile.choose (some f.toString) none
    ck "TH4: a theme file with a recipe on disk: written, read back, the start theme as before"
      (ok && (c.bind (·.recipe)) == some rich && start == some (rich.derive .light).complete) ""
  -- the test executables switch the theme file off: the designer's Save writes nowhere
  let (ok, f) ← ThemeFile.saveRecipe ThemeSpec.ideilDark ThemeRecipe.ideil
  let loaded ← ThemeFile.loadContents
  ck "TH4: with the theme file off, Save with a recipe writes nothing (QA9-602)"
    (!ok && f.isEmpty && loaded.isNone) s!"{ok} {f}"

/-- Run every check. -/
def run (ck : Check) : IO Unit := do
  oldChecks ck
  roundChecks ck
  editChecks ck
  digestChecks ck
  hostileChecks ck
  diskChecks ck
  let t0 ← IO.monoMsNow
  let c := ThemeFile.ofText (fileOf rich)
  let t1 ← IO.monoMsNow
  IO.println s!"  TH4 timing: a file with a recipe read in {t1 - t0} ms ({c.bad.size} bad)"

end ThFile
