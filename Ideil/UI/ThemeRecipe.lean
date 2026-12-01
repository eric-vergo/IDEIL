/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeRules
import Std.Data.HashMap
import Std.Data.HashSet

/-!
# Theme recipes

A `ThemeRecipe` is a theme as a design. It has the seed colors, three controls (contrast, tint,
spread), overrides for each mode, pinned slots, and links between slots.

* `derive` evaluates the rule table (`Ideil/UI/ThemeRules.lean`) into a full `ThemeSpec`, in the
  dark or the light mode. Thus one recipe gives both modes.
* `fit` goes the other way. Any spec (a VS Code preset, the theme file of a user) becomes seeds plus
  the fewest overrides that make `derive` give it again exactly.

The parts of a recipe:

* **Seeds** (`Seeds`): the background for each mode, and eleven hues picked in the `native` mode of
  the recipe. In that mode, IDEiL uses a seed exactly as picked wherever it meets its target. In the
  other mode, IDEiL keeps its hue and chroma, and solves its lightness so that it keeps its own
  contrast.
* **Controls**: `contrast` (normal or high targets) and `tint` (the percent of the chroma of the
  background that the neutrals carry). Also `spread` (the percent of the distances of the ladder
  from the background).
* **Overrides** (one list for each mode): the whole style of a slot, which wins over its rule.
* **Pins**: slots whose value is frozen. They always have an override in both modes, Fix never moves
  them, and the new solve of the pair copies them.
* **Links**: a slot whose colors follow the colors of another slot.

## Main definitions

* `Seeds`, `ThemeRecipe`, `ThemeRecipe.ideil` (the default recipe).
* `ThemeRecipe.derive`: the spec of a recipe in a mode.
* `ThemeRecipe.fit`: a spec to a recipe. For each spec, `derive (fit sp m) m == sp.complete`.
* `ThemeRecipe.setOverride`, `reset`, `pin`, `unpin`, `link?`, `unlink`, `setSeed`: edits.
* `ThemeRecipe.fixOn`: the Fix of the designer for one measured pair. It changes the lightness only,
  on either side of the surface, on the channel that draws the ink.
* `ThemeRecipe.fixJointOn`: each measured pair of one ink fixed together (Fix all).
  `ThemeRecipe.fixJointIn`: each declared pair of one foreground fixed together (when IDEiL
  generates the other mode).
* `ThemeRecipe.pair`: the overrides of the other mode solved again from the overrides of this mode.
  `ThemeRecipe.pairUp`: the other mode generated (solved again, then each contrast target that this
  mode meets is also met there). This makes the recipe a pair.
* `ThemeRecipe.toLines`, `ThemeRecipe.ofLines`: the `#@` lines of `theme.conf`.
* `ThemeRules.feeds`, `ThemeRules.affects`: the slots to which a seed gives a color, and the slots
  that it can change.
* `ThemeSpec.ideilDark`, `ThemeSpec.ideilLight`, `ThemeSpec.presets`.
* `ThemeFollow`, `ThemeChoice`: the rule to follow the macOS appearance, and the theme for each
  appearance.

## Implementation notes

`derive` first evaluates each background (no background rule reads a foreground), then each
foreground. It follows links with fuel. The edit functions keep the lists in a recipe sorted by slot
(`index`) and free of duplicates. Thus two recipes that mean the same are equal (`==`).

`fit` takes the seeds from their anchor slots (`Seed.anchor`). It chooses the controls by a
coordinate search over a grid (fewest slots that are different). Ties keep the value of the base
recipe. Then it adds overrides:

* first for each slot whose background is different;
* then, along the links, for each slot whose foreground or flags are different, unless a link to an
  equal slot gives it again.

Take a recipe `r` in normal form. Its seeds meet their targets on their anchors in `r.native`. There
is no override on an anchor, and no override that a rule or a link already gives. Then
`fit (derive r r.native) r.native r == r`.
-/

namespace Ideil.UI

open Ideil.Term (Color Style)
open Ideil.Core.Color (Rgb Dir solveL Solved relLum)
open ThemeRules

/-- The seed colors of a recipe. -/
structure Seeds where
  /-- The background in the dark mode. -/
  bgDark : Rgb
  /-- The background in the light mode. -/
  bgLight : Rgb
  /-- The accent. -/
  accent : Rgb
  /-- Errors. -/
  error : Rgb
  /-- Warnings. -/
  warning : Rgb
  /-- Information. -/
  info : Rgb
  /-- Success. -/
  success : Rgb
  /-- Keywords. -/
  keyword : Rgb
  /-- Strings. -/
  string : Rgb
  /-- Numbers. -/
  number : Rgb
  /-- Function names. -/
  function : Rgb
  /-- Attributes. -/
  attr : Rgb
  /-- Variables. -/
  var : Rgb
deriving Repr, BEq, Inhabited

namespace Seeds

/-- `#RRGGBB` as a color (only for the literal table below). -/
private def h (v : Nat) : Rgb :=
  ⟨(v / 65536 % 256).toUInt8, (v / 256 % 256).toUInt8, (v % 256).toUInt8⟩

/-- The seeds of IDEiL: the hues of the Dark 2026 of VS Code, picked for the dark mode. The error
and the attribute are a little lighter, so that they keep 4.5 on the selection. -/
def ideil : Seeds :=
  { bgDark := h 0x14161A, bgLight := h 0xFCFCFD, accent := h 0x3994BC, error := h 0xFF6E69,
    warning := h 0xCCA700, info := h 0x59A4F9, success := h 0x73C991, keyword := h 0xFF7B72,
    string := h 0xA5D6FF, number := h 0xB5CEA8, function := h 0xD2A8FF, attr := h 0x70B7F2,
    var := h 0xC9D1D9 }

/-- The color of the seed. For the background, this is the background in mode `m`. -/
def get (ss : Seeds) (s : Seed) (m : ThemeMode) : Rgb :=
  match s with
  | .background => if m == .dark then ss.bgDark else ss.bgLight
  | .accent => ss.accent
  | .error => ss.error
  | .warning => ss.warning
  | .info => ss.info
  | .success => ss.success
  | .keyword => ss.keyword
  | .string => ss.string
  | .number => ss.number
  | .function => ss.function
  | .attribute => ss.attr
  | .variable => ss.var

/-- The seeds with seed `s` (the background of mode `m`) set to `c`. -/
def set (ss : Seeds) (s : Seed) (m : ThemeMode) (c : Rgb) : Seeds :=
  match s with
  | .background => if m == .dark then { ss with bgDark := c } else { ss with bgLight := c }
  | .accent => { ss with accent := c }
  | .error => { ss with error := c }
  | .warning => { ss with warning := c }
  | .info => { ss with info := c }
  | .success => { ss with success := c }
  | .keyword => { ss with keyword := c }
  | .string => { ss with string := c }
  | .number => { ss with number := c }
  | .function => { ss with function := c }
  | .attribute => { ss with attr := c }
  | .variable => { ss with var := c }

end Seeds

/-- A theme as a design: seeds, controls, overrides for each mode, pins and links (see the module
doc). -/
structure ThemeRecipe where
  /-- The name of the theme in the dark mode. -/
  nameDark : String := "IDEiL Dark"
  /-- The name of the theme in the light mode. -/
  nameLight : String := "IDEiL Light"
  /-- The GUI corner radius in points. -/
  radiusPx : Nat := 6
  /-- The mode in which the seeds were picked. -/
  native : ThemeMode := .dark
  /-- The mode that is shown and edited. -/
  mode : ThemeMode := .dark
  /-- The seed colors. -/
  seeds : Seeds := Seeds.ideil
  /-- The contrast control. -/
  contrast : Contrast := .normal
  /-- The percent of the chroma of the background that the neutrals carry. -/
  tint : Nat := 100
  /-- The percent of the contrast distances of the ladder from the background. -/
  spread : Nat := 100
  /-- The overrides of the dark mode, sorted by slot. -/
  overDark : Array (ThemeSlot × Style) := #[]
  /-- The overrides of the light mode, sorted by slot. -/
  overLight : Array (ThemeSlot × Style) := #[]
  /-- The pinned slots, sorted. -/
  pins : Array ThemeSlot := #[]
  /-- The links: a slot, and the slot whose colors it follows, sorted by the first. -/
  links : Array (ThemeSlot × ThemeSlot) := #[]
  /-- True if the recipe is a light and dark pair. Its other mode was generated from the shown mode
  (`pairUp`), or edited. Thus a switch of the mode never generates it again. -/
  paired : Bool := false
  /-- True if the theme follows the macOS appearance: the dark mode when the system is dark, and the
  light mode when it is light. -/
  follow : Bool := false
deriving Repr, BEq, Inhabited

namespace ThemeRecipe

/-- The own recipe of IDEiL: the default seeds and controls, with nothing overridden. -/
def ideil : ThemeRecipe := {}

/-- The name of the theme in mode `m`. -/
def name (r : ThemeRecipe) (m : ThemeMode) : String :=
  if m == .dark then r.nameDark else r.nameLight

/-- The recipe with the name of mode `m` set. -/
def setName (r : ThemeRecipe) (m : ThemeMode) (n : String) : ThemeRecipe :=
  if m == .dark then { r with nameDark := n } else { r with nameLight := n }

/-- The overrides of mode `m`. -/
def overrides (r : ThemeRecipe) (m : ThemeMode) : Array (ThemeSlot × Style) :=
  if m == .dark then r.overDark else r.overLight

/-- The recipe with the overrides of mode `m` replaced. -/
def withOverrides (r : ThemeRecipe) (m : ThemeMode) (xs : Array (ThemeSlot × Style)) :
    ThemeRecipe :=
  if m == .dark then { r with overDark := xs } else { r with overLight := xs }

/-- The override of the slot in mode `m`. -/
def override? (r : ThemeRecipe) (m : ThemeMode) (sl : ThemeSlot) : Option Style :=
  ((r.overrides m).find? (·.1 == sl)).map (·.2)

/-- The slot that a slot follows, if it is linked. -/
def linkOf? (r : ThemeRecipe) (sl : ThemeSlot) : Option ThemeSlot :=
  (r.links.find? (·.1 == sl)).map (·.2)

/-- True if the slot is pinned. -/
def isPinned (r : ThemeRecipe) (sl : ThemeSlot) : Bool := r.pins.contains sl

/-- The number of overrides in mode `m`. -/
def overrideCount (r : ThemeRecipe) (m : ThemeMode) : Nat := (r.overrides m).size

/-- `xs` with the entry of `sl` replaced by `v` (or added), sorted by slot. -/
def putSorted {α : Type} (xs : Array (ThemeSlot × α)) (sl : ThemeSlot) (v : α) :
    Array (ThemeSlot × α) :=
  let rest := xs.filter (·.1 != sl)
  let i := (rest.findIdx? (·.1.index > sl.index)).getD rest.size
  rest.insertIdxIfInBounds i (sl, v)

/-! ### Evaluation -/

/-- What `derive` evaluates in: the recipe, the mode, the colors of the ladder and the tinted
surfaces. -/
structure Env where
  /-- The recipe. -/
  r : ThemeRecipe
  /-- The mode. -/
  m : ThemeMode
  /-- The colors of the ladder, in the order of `Step.all`. -/
  steps : Array Rgb
  /-- For each slot whose background rule is a tint (by `index`): that tint, and a neutral. IDEiL
  solves text against that neutral when the slot shows the tint (`solveSurface`). -/
  tints : Array (Option (Rgb × Rgb))
deriving Repr, BEq, Inhabited

/-- The background of the mode (`S0`). -/
def Env.s0 (e : Env) : Rgb := e.r.seeds.get .background e.m

/-- The hue and chroma of the neutrals: the hue of the background, and `tint` percent of its chroma.
-/
def neutral (r : ThemeRecipe) (m : ThemeMode) : Float × Float :=
  let c := (r.seeds.get .background m).toOkLch
  (c.h, c.c * r.tint.toFloat / 100)

/-- The ratio of a step from `S0` under the spread control. -/
def ladderRatio (r : ThemeRecipe) (st : Step) : Float :=
  1 + (st.ratio - 1) * r.spread.toFloat / 100

/-- The other side. -/
def flip : Dir → Dir
  | .lighter => .darker
  | .darker => .lighter

/-- The color of `solveL`, or the extreme on that side when the target is out of reach. -/
def solveOrExtreme (h c : Float) (bg : Rgb) (target : Float) (dir : Dir) : Rgb :=
  match solveL h c bg target dir with
  | .ok _ x => x
  | .unreachable best _ => best

/-- A color of hue `h` and chroma `c` at ratio `ratio` from `s0`, away from it (`below`: on its own
side). -/
def atRatio (s0 : Rgb) (h c ratio : Float) (below : Bool) : Rgb :=
  if ratio ≤ 1 then s0 else
  let dir := if below then flip (Dir.toward s0) else Dir.toward s0
  solveOrExtreme h c s0 ratio dir

/-- The color of a ladder step. -/
def stepRgb (r : ThemeRecipe) (m : ThemeMode) (st : Step) : Rgb :=
  let s0 := r.seeds.get .background m
  if st == .s0 then s0 else
  let (h, c) := neutral r m
  atRatio s0 h c (ladderRatio r st) st.below

/-- The tint of a seed at a ladder step (`Rule.tint`). -/
def tintRgb (r : ThemeRecipe) (m : ThemeMode) (s : Seed) (pct : Nat) (st : Step) : Rgb :=
  let lch := (r.seeds.get s m).toOkLch
  atRatio (r.seeds.get .background m) lch.h (lch.c * pct.toFloat / 100) (ladderRatio r st) st.below

/-- How much harder than its ladder step IDEiL takes a tinted surface to be. A tint is solved to the
ratio of the step from `S0`, and lands inside an 8-bit step above it, well inside this margin. -/
def tintMargin : Float := 1.05

/-- The tint of a slot, and its stand-in to solve text, when its background rule is a tint. -/
def tintOf? (r : ThemeRecipe) (m : ThemeMode) (sl : ThemeSlot) : Option (Rgb × Rgb) :=
  match (rule sl).bg.inMode m with
  | .tint s p st =>
    let (h, c) := neutral r m
    some (tintRgb r m s p st,
      atRatio (r.seeds.get .background m) h c (ladderRatio r st * tintMargin) st.below)
  | _ => none

/-- The environment of mode `m`. -/
def env (r : ThemeRecipe) (m : ThemeMode) : Env :=
  ⟨r, m, Step.all.map (stepRgb r m), ThemeSlot.all.map (tintOf? r m)⟩

/-- The color of a step from the environment. -/
def Env.step (e : Env) (st : Step) : Rgb := e.steps.getD st.ctorIdx e.s0

/-- The share of the ratio of the extreme at which a color solved short of white or black aims. -/
def nearExtreme : Float := 0.97

/-- The color of hue `h` and chroma `c` that meets `design` on each surface, on the side of the
first surface with more room.

* Where `design` is out of reach but white (or black) meets `minimum`, this is the color immediately
  short of it (`nearExtreme`, never below `minimum`).
* Otherwise, the same on the other side.
* Otherwise, the extreme of the side with more room. -/
def solveOn (h c : Float) (surfaces : List Rgb) (design minimum : Float) : Rgb :=
  let first := surfaces.headD Rgb.black
  let dir := Dir.toward first
  -- the surface hardest to contrast with on a side: the lightest for lighter, the darkest for
  -- darker
  let hardest (d : Dir) : Rgb := surfaces.foldl (init := first) fun a b =>
    match d with
    | .lighter => if relLum b > relLum a then b else a
    | .darker => if relLum b < relLum a then b else a
  -- the design ratio on the roomier side; else that side's extreme if it meets the minimum;
  -- the same on the other side; else the roomier side's extreme
  let try? (d : Dir) : Option Rgb :=
    let b := hardest d
    match solveL h c b design d with
    | .ok _ x => some x
    | .unreachable best ratio =>
      if !Ideil.Core.Color.meets d b minimum best then none else
      -- as much contrast as keeps the hue: just short of the extreme, never below the minimum
      some (solveOrExtreme h c b (max minimum (ratio * nearExtreme)) d)
  (try? dir).getD <| (try? (flip dir)).getD dir.extreme

/-- A seed in a tier on the given surfaces (`Rule.seed`). -/
def seedRgb (r : ThemeRecipe) (m : ThemeMode) (s : Seed) (t : Tier) (surfaces : List Rgb) : Rgb :=
  let c := r.seeds.get s m
  let minT := t.minimum r.contrast
  let dir := Dir.toward (surfaces.headD Rgb.black)
  if t.asIs && m == r.native &&
      surfaces.all fun b => Ideil.Core.Color.meets dir b minT c then c else
  let own := Ideil.Core.Color.contrast c (r.seeds.get .background r.native)
  let lch := c.toOkLch
  solveOn lch.h lch.c surfaces (max (t.design r.contrast) (own * t.gain)) minT

/-- A solid fill of a seed that carries white text (`Rule.solid`). -/
def solidRgb (r : ThemeRecipe) (m : ThemeMode) (s : Seed) (hover : Bool) : Rgb :=
  let c := r.seeds.get s m
  let t := Tier.minimum r.contrast .text + (if hover then 0.75 else 0)
  if !hover && Ideil.Core.Color.meets .darker Rgb.white t c then c else
  let lch := c.toOkLch
  solveOrExtreme lch.h lch.c Rgb.white t .darker

/-- The color of a background rule. `rec` reads the background of another slot. `tint?` is the tint
of the slot when the environment holds it (`Env.tints`, the same color as `tintRgb`). Rules for the
foreground only give the default color (the table has none as a background). -/
def bgRule (e : Env) (rec : ThemeSlot → Color) (tint? : Option Rgb := none) : Rule → Color
  | .none => .default
  | .fixed c => ofRgb c
  | .step st => ofRgb (e.step st)
  | .solid s hv => ofRgb (solidRgb e.r e.m s hv)
  | .tint s p st => match tint? with
    | some t => ofRgb t
    | none => ofRgb (tintRgb e.r e.m s p st)
  | .link sl .bg => rec sl
  | .dual d l => if e.m == .dark then bgRule e rec tint? d else bgRule e rec tint? l
  | _ => .default

/-- The background of a slot in the environment (override, link, rule), with fuel for links. A tint
rule reads the tint of the slot from the environment (`Env.tints`). -/
def bgCh (e : Env) : Nat → ThemeSlot → Color
  | 0, _ => .default
  | n + 1, sl =>
    let tint? := (e.tints.getD sl.index none).map (·.1)
    match e.r.override? e.m sl with
    | some st => st.bg
    | none =>
      match e.r.linkOf? sl with
      | some t =>
        if sl.paints.usesBg then bgCh e n t else bgRule e (bgCh e n) tint? (rule sl).bg
      | none => bgRule e (bgCh e n) tint? (rule sl).bg

/-- The background of each slot, by `index`. -/
def bgTable (e : Env) : Array Color := ThemeSlot.all.map (bgCh e fuelSlots)

/-- The color against which IDEiL solves text for surface `su`: its background. When the surface
shows the tint of its rule, the neutral at the step ratio of the tint times `tintMargin` replaces
it. That neutral is at least as hard as any tint of that step. Thus text does not move when only the
hue of the tint moves. A default background counts as `S0`. -/
def solveSurface (e : Env) (bgs : Array Color) (su : ThemeSlot) : Rgb :=
  let actual := (rgbOf? (bgs.getD su.index .default)).getD e.s0
  match e.tints.getD su.index none with
  | some (t, stand) => if actual == t then stand else actual
  | none => actual

/-- The colors against which IDEiL solves text for slot `sl`: the colors of the surfaces on which it
is drawn (`ThemeRules.drawnOn`, `solveSurface`). -/
def surfacesOf (e : Env) (bgs : Array Color) (sl : ThemeSlot) : List Rgb :=
  match drawnOn (fun su => bgs.getD su.index .default) sl with
  | [] => [e.s0]
  | xs => xs.map (solveSurface e bgs)

/-- The color for which a `.text t` foreground rule solves on `surfaces`. -/
def textRgb (e : Env) (t : Tier) (surfaces : List Rgb) : Rgb :=
  let (h, c) := neutral e.r e.m
  solveOn h c surfaces (t.design e.r.contrast) (t.minimum e.r.contrast)

/-- The solved foreground colors of one derive (`memoOf`). This is what a `.text` or `.seed` rule
gives on a list of surfaces, by the code of the rule (`solveCode?`) and the surfaces. Many slots
solve the same rule on the same surfaces, and the memo solves each one time. -/
abbrev Memo := Std.HashMap (Nat × List Rgb) Rgb

/-- The number of tasks over which `memoOf` shares the solves of a derive. -/
def memoTasks : Nat := 4

/-- The code in the memo key of a foreground rule that solves (`.text`, `.seed`). -/
def solveCode? : Rule → Option Nat
  | .text t => some t.ctorIdx
  | .seed s t => some (64 + s.ctorIdx * 8 + t.ctorIdx)
  | _ => none

/-- The color of a foreground rule for slot `sl`. `rec` reads the foreground of another slot. IDEiL
reads a solved color from `memo` when the memo holds it (the same color, calculated one time). -/
def fgRule (e : Env) (bgs : Array Color) (sl : ThemeSlot) (rec : ThemeSlot → Color)
    (memo : Memo := {}) : Rule → Color
  | .none => .default
  | .fixed c => ofRgb c
  | .step st => ofRgb (e.step st)
  | .text t =>
    let sfs := surfacesOf e bgs sl
    match memo[(t.ctorIdx, sfs)]? with
    | some c => ofRgb c
    | none => ofRgb (textRgb e t sfs)
  | .seed s t =>
    let sfs := surfacesOf e bgs sl
    match memo[(64 + s.ctorIdx * 8 + t.ctorIdx, sfs)]? with
    | some c => ofRgb c
    | none => ofRgb (seedRgb e.r e.m s t sfs)
  | .solid s hv => ofRgb (solidRgb e.r e.m s hv)
  | .tint s p st => ofRgb (tintRgb e.r e.m s p st)
  | .link t .fg => rec t
  | .link t .bg => bgs.getD t.index .default
  | .dual d l => if e.m == .dark then fgRule e bgs sl rec memo d else fgRule e bgs sl rec memo l

/-- The memo of the solved foregrounds of the slots that `want` holds (by default each slot). Only
slots that follow their own rule count: no override, and no link that carries the foreground. The
distinct solves are independent pure calculations. From `memoTasks` of them on, they are shared over
that many tasks, which run on the thread pool of the runtime. The result is the same. -/
def memoOf (e : Env) (bgs : Array Color) (want : ThemeSlot → Bool := fun _ => true) : Memo :=
  Id.run do
  -- the distinct solves, in slot order
  let mut seen : Std.HashSet (Nat × List Rgb) := {}
  let mut jobs : Array ((Nat × List Rgb) × Rule) := #[]
  for sl in ThemeSlot.all do
    if !want sl || (e.r.override? e.m sl).isSome then continue
    if (e.r.linkOf? sl).isSome && sl.paints.usesFg then continue
    let ru := (rule sl).fg.inMode e.m
    let some code := solveCode? ru | continue
    let k := (code, surfacesOf e bgs sl)
    if seen.contains k then continue
    seen := seen.insert k
    jobs := jobs.push (k, ru)
  let solve (j : (Nat × List Rgb) × Rule) : Rgb :=
    match j.2 with
    | .text t => textRgb e t j.1.2
    | .seed s t => seedRgb e.r e.m s t j.1.2
    | _ => Rgb.black
  let n := memoTasks
  let solved : Array Rgb :=
    if jobs.size < 2 * n then jobs.map solve else
    -- job `j` in task `j % n`
    let parts := (Array.range n).map fun i =>
      Task.spawn fun _ => ((Array.range ((jobs.size + n - 1 - i) / n)).map fun q =>
        solve jobs[i + q * n]!)
    let got := parts.map Task.get
    (Array.range jobs.size).map fun j => (got[j % n]!)[j / n]!
  let mut m : Memo := {}
  for (j, c) in jobs.zip solved do m := m.insert j.1 c
  return m

/-- The foreground of a slot in the environment (override, link, rule), with fuel for links. Solved
colors come from `memo` where it holds them. -/
def fgCh (e : Env) (bgs : Array Color) (memo : Memo := {}) : Nat → ThemeSlot → Color
  | 0, _ => .default
  | n + 1, sl =>
    match e.r.override? e.m sl with
    | some st => st.fg
    | none =>
      match e.r.linkOf? sl with
      | some t =>
        if sl.paints.usesFg then fgCh e bgs memo n t
        else fgRule e bgs sl (fgCh e bgs memo n) memo (rule sl).fg
      | none => fgRule e bgs sl (fgCh e bgs memo n) memo (rule sl).fg

/-- The style of a slot in the environment. Solved colors come from `memo` where it holds them. -/
def styleIn (e : Env) (bgs : Array Color) (sl : ThemeSlot) (memo : Memo := {}) : Style :=
  match e.r.override? e.m sl with
  | some st => st
  | none =>
    (rule sl).style (fgCh e bgs memo fuelSlots sl) (bgs.getD sl.index .default)

/-- The spec of the recipe in mode `m` (by default the own mode of the recipe). Each slot gets its
style by its override, its link or its rule. -/
def derive (r : ThemeRecipe) (m : ThemeMode := r.mode) : ThemeSpec :=
  let e := env r m
  let bgs := bgTable e
  let memo := memoOf e bgs
  { name := r.name m, radiusPx := r.radiusPx,
    styles := ThemeSlot.all.map fun sl => (sl, styleIn e bgs sl memo) }

/-- The spec of the recipe in its mode (`derive`), with the environment in which it was evaluated.
-/
def deriveEnv (r : ThemeRecipe) : ThemeSpec × Env :=
  let e := env r r.mode
  let bgs := bgTable e
  let memo := memoOf e bgs
  ({ name := r.name r.mode, radiusPx := r.radiusPx,
     styles := ThemeSlot.all.map fun sl => (sl, styleIn e bgs sl memo) }, e)

/-- The style that the rule gives a slot in mode `m`, with its own override and link ignored. This
is what reset gives, with the other slots as they are. -/
def ruleStyle (r : ThemeRecipe) (m : ThemeMode) (sl : ThemeSlot) : Style :=
  let r' := { r with links := r.links.filter (·.1 != sl) }
  let r' := r'.withOverrides m ((r'.overrides m).filter (·.1 != sl))
  (r'.derive m).get sl

/-! ### Edits -/

/-- Sets the style of slot `sl` in mode `m` (an override). -/
def setOverride (r : ThemeRecipe) (m : ThemeMode) (sl : ThemeSlot) (st : Style) : ThemeRecipe :=
  r.withOverrides m (putSorted (r.overrides m) sl st)

/-- Resets slot `sl` to its rule in mode `m`. Its override goes away, and so does its pin. It is
possible that the rule gives the default color. -/
def reset (r : ThemeRecipe) (m : ThemeMode) (sl : ThemeSlot) : ThemeRecipe :=
  let r := r.withOverrides m ((r.overrides m).filter (·.1 != sl))
  { r with pins := r.pins.filter (· != sl) }

/-- Pins slot `sl`. Its current value in each mode becomes an override, and stays there. -/
def pin (r : ThemeRecipe) (sl : ThemeSlot) : ThemeRecipe :=
  if r.isPinned sl then r else
  let keep (r : ThemeRecipe) (m : ThemeMode) : ThemeRecipe :=
    if (r.override? m sl).isSome then r else r.setOverride m sl ((r.derive m).get sl)
  let r := keep (keep r .dark) .light
  let i := (r.pins.findIdx? (·.index > sl.index)).getD r.pins.size
  { r with pins := r.pins.insertIdxIfInBounds i sl }

/-- The slots from which the value of a slot is read. These are its link, the links of its rules and
the surfaces on which its text is solved. -/
def readsOf (r : ThemeRecipe) (sl : ThemeSlot) : List ThemeSlot :=
  (r.linkOf? sl).toList ++ ((rule sl).fg.links ++ (rule sl).bg.links).map (·.1) ++ sl.surfaces

/-- The slots on which the value of slot `sl` can depend (`readsOf`, followed), by `index`, with
`sl` included. -/
def dependsOn (r : ThemeRecipe) (sl : ThemeSlot) : Array Bool := Id.run do
  let mut set := ThemeSlot.all.map (· == sl)
  let mut todo := [sl]
  -- each slot enters the work list at most once
  for _ in [0:fuelSlots * fuelSlots] do
    match todo with
    | [] => break
    | x :: rest =>
      todo := rest
      for y in r.readsOf x do
        if !set.getD y.index false then
          set := set.set! y.index true
          todo := y :: todo
  return set

/-- The style of slot `sl` in mode `m`, as `derive` gives it, without the derive of the rest. It
uses the tints of the environment, the backgrounds only of the slots on which it depends
(`dependsOn`), and its own style. -/
def styleAt (r : ThemeRecipe) (m : ThemeMode) (sl : ThemeSlot) : Style :=
  let need := r.dependsOn sl
  let e : Env :=
    ⟨r, m, Step.all.map (stepRgb r m),
      ThemeSlot.all.map fun s => if need.getD s.index false then tintOf? r m s else none⟩
  let bgs := ThemeSlot.all.map fun s =>
    if need.getD s.index false then bgCh e fuelSlots s else .default
  styleIn e bgs sl

/-- `pin r sl`, for a recipe whose shown mode derives `sp`. The value of the shown mode is read from
`sp` instead of a whole `derive`, and the value of the other mode from `styleAt`. -/
def pinWith (r : ThemeRecipe) (sp : ThemeSpec) (sl : ThemeSlot) : ThemeRecipe :=
  if r.isPinned sl then r else
  let keep (r : ThemeRecipe) (m : ThemeMode) : ThemeRecipe :=
    if (r.override? m sl).isSome then r
    else r.setOverride m sl (if m == r.mode then sp.get sl else r.styleAt m sl)
  let r := keep (keep r .dark) .light
  let i := (r.pins.findIdx? (·.index > sl.index)).getD r.pins.size
  { r with pins := r.pins.insertIdxIfInBounds i sl }

/-- Unpins slot `sl` (its overrides stay). -/
def unpin (r : ThemeRecipe) (sl : ThemeSlot) : ThemeRecipe :=
  { r with pins := r.pins.filter (· != sl) }

/-- The slots from which the colors of slot `sl` are read: its link, or the links of its rules. -/
def follows (r : ThemeRecipe) (sl : ThemeSlot) : List ThemeSlot :=
  (r.linkOf? sl).toList ++ ((rule sl).fg.links ++ (rule sl).bg.links).map (·.1)

/-- The slot channel from which channel `c` of slot `t` takes its value in mode `m`, as `derive`
follows it. This is the slot to which it is linked (on the same channel, when `t` draws that
channel). Otherwise, it is the channel to which its rule links. The value is `none` when `t` has an
override in `m`, or its rule reads no other channel. -/
def readsCh (r : ThemeRecipe) (m : ThemeMode) (t : ThemeSlot) (c : Ch) : Option (ThemeSlot × Ch) :=
  if (r.override? m t).isSome then none else
  let uses := if c == .fg then t.paints.usesFg else t.paints.usesBg
  let ruleLink : Option (ThemeSlot × Ch) := match ((rule t).get c).inMode m with
    -- a background rule reads only backgrounds (`bgRule`)
    | .link u c' => if c == .bg && c' == .fg then none else some (u, c')
    | _ => none
  match r.linkOf? t with
  | some u => if uses then some (u, c) else ruleLink
  | none => ruleLink

/-- The slot channels whose value in mode `m` follows the value of one of `start`, with `start`
included. This goes through recipe links and the links of the rules (`readsCh`), transitively. They
are in slot order, with the foreground before the background. An edit of a channel in `start`
changes these with it. -/
def followers (r : ThemeRecipe) (m : ThemeMode) (start : Array (ThemeSlot × Ch)) :
    Array (ThemeSlot × Ch) := Id.run do
  -- channel `i` is slot `i / 2`'s foreground (even) or background (odd)
  let chs : Array (ThemeSlot × Ch) := ThemeSlot.all.flatMap fun t => #[(t, .fg), (t, .bg)]
  let reads := chs.map fun (t, c) => r.readsCh m t c
  let idx (t : ThemeSlot) (c : Ch) : Nat := 2 * t.index + (if c == .fg then 0 else 1)
  let mut set := chs.map start.contains
  -- each pass adds the channels one link further on; a chain is at most `fuelSlots` long
  for _ in [0:fuelSlots] do
    let mut more := false
    for i in [0:chs.size] do
      if set.getD i true then continue
      if let some (u, c') := reads.getD i none then
        if set.getD (idx u c') false then
          set := set.set! i true
          more := true
    if !more then break
  return (chs.zip set).filterMap fun (p, b) => if b then some p else none

/-- True if the links (of the recipe and of the rules), followed from `x`, reach `target`. -/
def reaches (r : ThemeRecipe) (target : ThemeSlot) : Nat → ThemeSlot → Bool
  | 0, _ => true  -- out of fuel: treat as a cycle
  | n + 1, x => x == target || (r.follows x).any (reaches r target n)

/-- Links slot `s` to slot `t` (its colors follow the colors of `t`). The value is `none` when that
will make a cycle. -/
def link? (r : ThemeRecipe) (s t : ThemeSlot) : Option ThemeRecipe :=
  if s == t || reaches r s fuelSlots t then none
  else some { r with links := putSorted r.links s t }

/-- Removes the link of slot `s`. -/
def unlink (r : ThemeRecipe) (s : ThemeSlot) : ThemeRecipe :=
  { r with links := r.links.filter (·.1 != s) }

/-- Sets a seed (the background of mode `m`). -/
def setSeed (r : ThemeRecipe) (s : Seed) (m : ThemeMode) (c : Rgb) : ThemeRecipe :=
  { r with seeds := r.seeds.set s m c }

/-- Where the value of slot `sl` comes from in mode `m`, for the source column of the designer. -/
def source (r : ThemeRecipe) (m : ThemeMode) (sl : ThemeSlot) : String :=
  if r.isPinned sl then "pinned" else
  if (r.override? m sl).isSome then "override" else
  match r.linkOf? sl with
  | some t => s!"linked to {t.key}"
  | none =>
    let sr := rule sl
    if sl.paints.usesFg then ((sr.fg.inMode m).describe) else (sr.bg.inMode m).describe

/-! ### Fix -/

/-- What Fix did to a pair, or why it left it as it is (`fixOn`, `fixJointOn`, `fixJointIn`). -/
inductive FixResult where
  /-- The foreground moved to lightness `l`, with hue and chroma kept. The color is the 8-bit,
  gamut-mapped color of the old hue and chroma at `l`. `flipped` means that it moved to the other
  side of the surface, because its own side cannot reach the target. -/
  | fixed (r : ThemeRecipe) (l : Float) (flipped : Bool)
  /-- The pair already meets its target. -/
  | meets
  /-- The slot of the foreground is pinned. Fix never moves a pin. -/
  | pinned
  /-- The foreground or the surface has no explicit color to measure. -/
  | notExplicit
  /-- No lightness of the hue of the foreground reaches the target on that surface. White reaches
  `white`, black reaches `black`, and both are below it. -/
  | unreachable (white black : Float)
deriving Repr, BEq, Inhabited

/-- The surface on which a pair is drawn, in `sp`. This is the background of slot `bg` (the
background of the editor when that is not an explicit color). With `onFg`, it is the drawn
foreground of slot `bg`. This is a cell whose surface is the foreground color of a slot, as a color
swatch is drawn. -/
def surfaceIn (sp : ThemeSpec) (bg : ThemeSlot) (onFg : Bool := false) : Option Rgb :=
  if onFg then drawnFg? sp bg
  else (rgbOf? (sp.get bg).bg).orElse fun _ => rgbOf? (sp.get .editor).bg

/-- Fixes each pair of the foreground of slot `fg` at one time, in lightness only. `surfaces` has,
for each pair, its surface slot, `true` if the surface is the foreground of that slot, and its
target.

* The result is the lightness nearest to the own lightness of the foreground that meets all targets
  together, on any side of each surface.
* The candidates are the lightnesses that `solveL` finds for each surface on each side (the edges of
  the lightnesses that meet it). Thus the nearest common lightness is among them.
* `flipped` means that the new color is on the other side of the worst surface.

A pinned slot, pairs that all meet their targets already, and pairs that no one lightness can fix
together are left as they are. For those, `unreachable` gives what white and black reach on the
worst surface. -/
def fixJointIn (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot)
    (surfaces : Array (ThemeSlot × Bool × Float)) : FixResult :=
  if r.isPinned fg then .pinned else
  let bs := surfaces.filterMap fun (b, onFg, t) => (surfaceIn sp b onFg).map (·, t)
  match drawnFg? sp fg, bs.isEmpty with
  | some f, false =>
    let meetsAll (x : Rgb) : Bool := bs.all fun (b, t) => Ideil.Core.Color.contrast x b ≥ t
    if meetsAll f then .meets else
    let lch := f.toOkLch
    let ratio (b : Rgb) := Ideil.Core.Color.contrast f b
    -- the worst surface: the lowest ratio against its target
    let worst := (bs.foldl (init := none) fun acc (b, t) =>
      match acc with
      | some (b', t') => if ratio b / t < ratio b' / t' then some (b, t) else acc
      | none => some (b, t)).getD (Rgb.black, 1)
    let cands := bs.flatMap fun (b, t) => #[Dir.lighter, Dir.darker].filterMap fun d =>
      match solveL lch.h lch.c b t d with
      | .ok l x => some (l, x)
      | .unreachable .. => none
    let best := (cands.filter fun (_, x) => meetsAll x).foldl (init := none) fun acc (l, x) =>
      match acc with
      | some (l', _) => if Float.abs (l - lch.l) < Float.abs (l' - lch.l) then some (l, x) else acc
      | none => some (l, x)
    match best with
    | some (l, x) =>
      let own := relLum f ≥ relLum worst.1
      .fixed (r.setOverride r.mode fg { sp.get fg with fg := ofRgb x }) l
        ((relLum x ≥ relLum worst.1) != own)
    | none =>
      .unreachable (Ideil.Core.Color.contrast Rgb.white worst.1)
        (Ideil.Core.Color.contrast Rgb.black worst.1)
  | _, _ => .notExplicit

/-- The color that slot `sl` draws as ink in `sp`. This is its foreground (`drawnFg?`). With
`inkBg`, it is its background, because a reversed cell draws the background as the ink. When that is
the default color, it is the background of the editor. The value is `none` when that is not an
explicit color. -/
def inkIn (sp : ThemeSpec) (sl : ThemeSlot) (inkBg : Bool := false) : Option Rgb :=
  if !inkBg then drawnFg? sp sl else
  match rgbOf? (sp.get sl).bg with
  | some c => some c
  | none => if (sp.get sl).bg == .default then rgbOf? (sp.get .editor).bg else none

/-- The recipe with the ink channel of slot `sl` (its foreground, or with `inkBg` its background)
set to `x` as an override. The rest of its style is as in `sp`. -/
def setInk (r : ThemeRecipe) (sp : ThemeSpec) (sl : ThemeSlot) (inkBg : Bool) (x : Rgb) :
    ThemeRecipe :=
  let st := sp.get sl
  r.setOverride r.mode sl (if inkBg then { st with bg := ofRgb x } else { st with fg := ofRgb x })

/-- Fixes one measured pair. The ink channel of slot `fg`, drawn as `f` on the surface color `b`,
moves in lightness only (with the hue and chroma of `f`).

* It moves to the lightness nearest the surface that meets `target`. This is on the side of the
  surface on which it is, and otherwise on the other side.
* The new value becomes an override of that channel. This is also so when the own value of the slot
  was the default color, and `f` is the color to which it fell back.

A pinned slot, a pair that already meets the target, and a pair that no lightness can fix are left
as they are. The answer tells which. -/
def fixOn (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot) (inkBg : Bool) (f b : Rgb)
    (target : Float) : FixResult :=
  if r.isPinned fg then .pinned else
  if Ideil.Core.Color.contrast f b ≥ target then .meets else
  let lch := f.toOkLch
  let own := if relLum f ≥ relLum b then Dir.lighter else Dir.darker
  match solveL lch.h lch.c b target own with
  | .ok l x => .fixed (r.setInk sp fg inkBg x) l false
  | .unreachable .. =>
    match solveL lch.h lch.c b target (flip own) with
    | .ok l x => .fixed (r.setInk sp fg inkBg x) l true
    | .unreachable .. =>
      .unreachable (Ideil.Core.Color.contrast Rgb.white b) (Ideil.Core.Color.contrast Rgb.black b)

/-- Fixes each measured pair of one ink at one time. The ink channel of slot `fg` (`inkBg`: its
background), drawn as `f`, moves against each surface color with its target (`surfaces`), in
lightness only.

* The result is the lightness nearest to the own lightness of `f` that meets all targets together,
  on any side of each surface. The candidates are the edges that `solveL` finds for each surface and
  side.
* `flipped` means that the new color is on the other side of the worst surface.

A pinned slot, surfaces that all meet their targets already, and surfaces that no one lightness
meets together are left as they are. For those, `unreachable` gives what white and black reach on
the worst surface. `fixJointIn` is this function on the own colors of the slots, for declared pairs.
-/
def fixJointOn (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot) (inkBg : Bool) (f : Rgb)
    (surfaces : Array (Rgb × Float)) : FixResult :=
  if r.isPinned fg then .pinned else
  if surfaces.isEmpty then .notExplicit else
  let meetsAll (x : Rgb) : Bool := surfaces.all fun (b, t) => Ideil.Core.Color.contrast x b ≥ t
  if meetsAll f then .meets else
  let lch := f.toOkLch
  let ratio (b : Rgb) := Ideil.Core.Color.contrast f b
  let worst := (surfaces.foldl (init := none) fun acc (b, t) =>
    match acc with
    | some (b', t') => if ratio b / t < ratio b' / t' then some (b, t) else acc
    | none => some (b, t)).getD (Rgb.black, 1)
  let cands := surfaces.flatMap fun (b, t) => #[Dir.lighter, Dir.darker].filterMap fun d =>
    match solveL lch.h lch.c b t d with
    | .ok l x => some (l, x)
    | .unreachable .. => none
  let best := (cands.filter fun (_, x) => meetsAll x).foldl (init := none) fun acc (l, x) =>
    match acc with
    | some (l', _) => if Float.abs (l - lch.l) < Float.abs (l' - lch.l) then some (l, x) else acc
    | none => some (l, x)
  match best with
  | some (l, x) =>
    let own := relLum f ≥ relLum worst.1
    .fixed (r.setInk sp fg inkBg x) l ((relLum x ≥ relLum worst.1) != own)
  | none =>
    .unreachable (Ideil.Core.Color.contrast Rgb.white worst.1)
      (Ideil.Core.Color.contrast Rgb.black worst.1)

/-! ### Fit -/

/-- The grid that `fit` searches for the tint control. -/
def tintGrid : List Nat := [0, 50, 100, 150, 200]

/-- The grid that `fit` searches for the spread control. -/
def spreadGrid : List Nat := [50, 75, 100, 125, 150, 175, 200]

/-- The number of slots whose style in `derive r m` is different from the style in `sp`. -/
def mismatches (r : ThemeRecipe) (sp : ThemeSpec) (m : ThemeMode) : Nat :=
  let d := r.derive m
  (ThemeSlot.all.filter fun sl => d.get sl != sp.get sl).size

/-- The value of `vals` whose candidate has the fewest mismatches. Among equal values, this is
`prefer` if it is one of them, and otherwise the first. -/
def best {α : Type} [BEq α] (sp : ThemeSpec) (m : ThemeMode) (prefer : α) (vals : List α)
    (cand : α → ThemeRecipe) : α :=
  let scored := vals.map fun v => (v, mismatches (cand v) sp m)
  let low := scored.foldl (fun a (_, k) => min a k) (scored.headD (prefer, 0)).2
  let ties := (scored.filter (·.2 == low)).map (·.1)
  if ties.contains prefer then prefer else ties.headD prefer

/-- The controls on which `fit` settles, by a coordinate search from the defaults (spread, then
tint, then contrast). Each is the grid value with the fewest mismatches, with the value of `base`
among equal values. The search reads no link, so it depends only on the seeds, the pins and `sp`. -/
def fitControls (r : ThemeRecipe) (base : ThemeRecipe) (sp : ThemeSpec) (m : ThemeMode)
    (keepContrast : Bool := false) : ThemeRecipe :=
  let r := { r with links := #[], spread := 100, tint := 100, contrast := .normal }
  let r := { r with spread := best sp m base.spread spreadGrid fun v => { r with spread := v } }
  let r := { r with tint := best sp m base.tint tintGrid fun v => { r with tint := v } }
  let c := best sp m base.contrast (if keepContrast then [base.contrast] else
    [Contrast.normal, .high]) fun v => { r with contrast := v }
  { r with contrast := c, links := base.links }

/-- A link that gives slot `sl` of `sp` again in mode `m`. This is an earlier slot with the same
colors on the channels that `sl` uses. The flags of `sl` must be the flags of its rule, and the link
must make no cycle. -/
def linkFor? (r : ThemeRecipe) (sp : ThemeSpec) (sl : ThemeSlot) : Option ThemeRecipe :=
  let st := sp.get sl
  let p := sl.paints
  if !p.usesFg || !(rule sl).flagsOf st then none else
  let same (t : ThemeSlot) : Bool :=
    t != sl && t.paints.usesFg && (sp.get t).fg == st.fg &&
      (!p.usesBg || (t.paints.usesBg && (sp.get t).bg == st.bg))
  (ThemeSlot.all.find? same).bind fun t => r.link? sl t

/-- The depth of a slot along the links of channel `ch` (of the recipe and of the rules), with a
limit by fuel. -/
def depth (r : ThemeRecipe) (ch : Ch) : Nat → ThemeSlot → Nat
  | 0, _ => 0
  | n + 1, sl =>
    let ruleLinks : List (ThemeSlot × Ch) := Rule.links ((ThemeRules.rule sl).get ch)
    let uses := if ch == .fg then sl.paints.usesFg else sl.paints.usesBg
    let next : List ThemeSlot := match r.linkOf? sl with
      | some t => if uses then [t] else []
      | none => (ruleLinks.filter fun p => p.2 == ch).map (·.1)
    next.foldl (fun a t => max a (depth r ch n t + 1)) 0

/-- The slots in the order of their depth along the links of channel `ch`, then by `index`. -/
def linkOrder (r : ThemeRecipe) (ch : Ch) : Array ThemeSlot :=
  ThemeSlot.all.qsort fun a b =>
    let (da, db) := (depth r ch fuelSlots a, depth r ch fuelSlots b)
    da < db || (da == db && a.index < b.index)

/-- Overrides (and, with `inferLinks`, links) that make mode `m` give `sp` again. First come
backgrounds, then foregrounds along the links, then any slot that is still different (none, unless a
surface moved). -/
def exactify (r : ThemeRecipe) (sp : ThemeSpec) (m : ThemeMode) (inferLinks : Bool) : ThemeRecipe :=
  let e := env r m
  let r := (linkOrder r .bg).foldl (init := r) fun r sl =>
    if bgCh { e with r } fuelSlots sl != (sp.get sl).bg then r.setOverride m sl (sp.get sl) else r
  let bgs := bgTable { e with r }
  let r := (linkOrder r .fg).foldl (init := r) fun r sl =>
    if (r.override? m sl).isSome then r else
    if styleIn { e with r } bgs sl == sp.get sl then r else
    match if inferLinks then linkFor? r sp sl else none with
    | some r' => r'
    | none => r.setOverride m sl (sp.get sl)
  -- a safety pass: anything still different becomes an override
  let d := r.derive m
  ThemeSlot.all.foldl (init := r) fun r sl =>
    if d.get sl != sp.get sl then r.setOverride m sl (sp.get sl) else r

/-- **Fit to theme**: a recipe whose mode `m` gives `sp` again exactly.

* The seeds come from their anchor slots where those are explicit colors (otherwise from `base`),
  picked in mode `m`.
* The controls come from a grid search.
* Then come the fewest overrides, with links where an equal slot gives a slot again (`inferLinks`).

The background and overrides of the other mode, the names of the other mode, the pins and the links
come from `base`. A pinned slot keeps an override. -/
def fit (sp : ThemeSpec) (m : ThemeMode) (base : ThemeRecipe := ideil) (inferLinks : Bool := true)
    (keepContrast : Bool := false) : ThemeRecipe :=
  let sp := sp.complete
  let seeds := Seed.all.foldl (init := base.seeds) fun ss s =>
    let (sl, ch) := s.anchor
    let st := sp.get sl
    match rgbOf? (if ch == .fg then st.fg else st.bg) with
    | some c => ss.set s m c
    | none => ss
  let r := { base with seeds, native := m, mode := m, radiusPx := sp.radiusPx }
  let r := (r.setName m sp.name).withOverrides m
    (base.pins.map fun sl => (sl, sp.get sl))
  exactify (fitControls r base sp m keepContrast) sp m inferLinks

/-- Links that will give slots of `sp` again to inside `tol` in ΔE OK. Each slot (that draws a
foreground) links to the first earlier slot whose explicit colors on the channels that it uses are
all that close. This is for an imported theme, where colors that are almost equal mean the same
role. -/
def inferLinks (sp : ThemeSpec) (tol : Float := 0.02) : Array (ThemeSlot × ThemeSlot) :=
  let near (a b : Color) : Bool :=
    match rgbOf? a, rgbOf? b with
    | some x, some y => Ideil.Core.Color.deltaEOK x.toOkLab y.toOkLab ≤ tol
    | _, _ => a == b
  ThemeSlot.all.filterMap fun sl =>
    let st := sp.get sl
    let p := sl.paints
    if !p.usesFg then none else
    let ok (t : ThemeSlot) : Bool :=
      t.index < sl.index && t.paints.usesFg && near (sp.get t).fg st.fg &&
        (!p.usesBg || (t.paints.usesBg && near (sp.get t).bg st.bg))
    (ThemeSlot.all.find? ok).map (sl, ·)

/-! ### The other mode -/

/-- The overrides of the other mode, solved again from the overrides of mode `src`:

* A pinned slot is copied as it is.
* An explicit background keeps its hue and chroma, at the ratio that it had from the background of
  `src`, now from the other background.
* An explicit foreground keeps its hue and chroma, at the ratio that it had on its surface, now on
  that surface in the other mode. -/
def pair (r : ThemeRecipe) (src : ThemeMode) : ThemeRecipe :=
  let dst := src.other
  let sSrc := r.derive src
  let bSrc := r.seeds.get .background src
  let bDst := r.seeds.get .background dst
  -- whether a colour lies on the background's own side (darker than a dark background)
  let below (x : Rgb) : Bool := (relLum x ≥ relLum bSrc) != (Dir.toward bSrc == .lighter)
  let mapBg (c : Color) : Color :=
    match rgbOf? c with
    | some x =>
      let l := x.toOkLch
      ofRgb (atRatio bDst l.h l.c (Ideil.Core.Color.contrast x bSrc) (below x))
    | none => c
  let ovs := r.overrides src
  -- backgrounds first, so that the foregrounds are solved on the other mode's surfaces
  let r1 := r.withOverrides dst <| ovs.map fun (sl, st) =>
    (sl, if r.isPinned sl then st else { st with bg := mapBg st.bg })
  let sDst := r1.derive dst
  let surf (sp : ThemeSpec) (sl : ThemeSlot) (dflt : Rgb) : Rgb :=
    ((sl.surface.bind fun su => rgbOf? (sp.get su).bg)).getD dflt
  let mapFg (sl : ThemeSlot) (c : Color) : Color :=
    match rgbOf? c with
    | some x =>
      let l := x.toOkLch
      let (a, b) := (surf sSrc sl bSrc, surf sDst sl bDst)
      let dir := if relLum x ≥ relLum a then Dir.toward b else flip (Dir.toward b)
      ofRgb (solveOrExtreme l.h l.c b (Ideil.Core.Color.contrast x a) dir)
    | none => c
  r1.withOverrides dst <| (r1.overrides dst).map fun (sl, st) =>
    (sl, if r.isPinned sl then st else { st with fg := mapFg sl st.fg })

/-- The declared pairs of `sp` (`declaredPairs`) that meet their targets, as (foreground, surface).
-/
def metPairs (sp : ThemeSpec) : Array (ThemeSlot × ThemeSlot) :=
  (declaredPairs sp).filterMap fun p => if p.fails then none else some (p.fg, p.surface)

/-- The name that the other mode of a theme named `n` in mode `src` gets when it is generated. This
is the name with `Dark` and `Light` swapped. That name can be in `taken` (the name of a built-in
theme), or the name can have neither word. Then the word of the other mode goes after the name in
parentheses. -/
def otherName (n : String) (src : ThemeMode) (taken : Array String := #[]) : String :=
  let (a, b) := if src == .dark then ("Dark", "Light") else ("Light", "Dark")
  let swapped := b.intercalate (n.splitOn a)
  if (n.splitOn a).length > 1 && !taken.contains swapped then swapped
  else s!"{n} ({b.toLower})"

/-- **Generate the other mode** from mode `src`:

1. The overrides are solved again (`pair`). Pinned slots are copied as they are.
2. Then each unpinned foreground of a declared pair that meets its target in `src`, but not in the
   other mode, moves in lightness only. It moves until all such pairs meet their targets together
   (`fixJointIn`). This takes some passes, because a moved foreground can carry slots linked to it.

The recipe becomes a pair (`paired`). When the name of the other mode is still the default name, it
is made from the name of `src` (`otherName`). It is never a name in `taken`. -/
def pairUp (r : ThemeRecipe) (src : ThemeMode) (taken : Array String := #[]) : ThemeRecipe :=
    Id.run do
  let dst := src.other
  let met := metPairs (r.derive src)
  let mut r' := { r.pair src with mode := dst }
  for _ in [0:4] do
    let sp := r'.derive dst
    let ps := declaredPairs sp
    -- the foregrounds with a pair met in `src` and failing here
    let bad := ps.filter fun p => p.fails && met.contains (p.fg, p.surface) && !r'.isPinned p.fg
    if bad.isEmpty then break
    let fgs := bad.foldl (init := (#[] : Array ThemeSlot)) fun a p =>
      if a.contains p.fg then a else a.push p.fg
    let mut moved := false
    for fg in fgs do
      let surfaces := (ps.filter fun p => p.fg == fg && met.contains (p.fg, p.surface)).map
        fun p => (p.surface, false, p.target)
      match r'.fixJointIn sp fg surfaces with
      | .fixed r2 _ _ => r' := r2; moved := true
      | _ => pure ()
    if !moved then break
  if r'.name dst == ideil.name dst && r.name src != ideil.name src then
    r' := r'.setName dst (otherName (r.name src) src taken)
  return { r' with mode := r.mode, paired := true }

/-! ### The `#@` lines -/

/-- The first recipe line. A file without it has no recipe. -/
def header : String := "#@ recipe 1"

/-- The recipe as `#@` lines, after the slot lines of `theme.conf`. A build that does not read
recipes skips them as comments. -/
def toLines (r : ThemeRecipe) : Array String :=
  let kv (k v : String) := s!"#@ {k} = {v}"
  #[header, kv "native" r.native.key, kv "mode" r.mode.key, kv "name.dark" r.nameDark,
    kv "name.light" r.nameLight, kv "radius" (toString r.radiusPx),
    kv "seed.background.dark" r.seeds.bgDark.hex, kv "seed.background.light" r.seeds.bgLight.hex] ++
  ((Seed.all.filter (· != .background)).map fun s =>
    kv s!"seed.{s.key}" (r.seeds.get s .dark).hex) ++
  #[kv "contrast" r.contrast.key, kv "tint" (toString r.tint), kv "spread" (toString r.spread)] ++
  -- a recipe of one mode prints as it always did
  (if r.paired then #[kv "pair" "on"] else #[]) ++
  (if r.follow then #[kv "follow" "on"] else #[]) ++
  (ThemeMode.all.flatMap fun m => (r.overrides m).map fun (sl, st) =>
    kv s!"override.{m.key}.{sl.key}" (ThemeSpec.styleStr st)) ++
  r.pins.map (fun sl => kv "pin" sl.key) ++
  r.links.map fun (s, t) => kv s!"link.{s.key}" t.key

/-- An explicit `#RRGGBB` color. -/
def rgb? (v : String) : Option Rgb :=
  match ThemeSpec.parseColor? v with
  | some (.rgb a b c) => some ⟨a, b, c⟩
  | _ => none

/-- `on` or `off` as a flag: `some true` for `on`, `some false` for `off`, and `none` for other
text. -/
def onOff? : String → Option Bool
  | "on" => some true
  | "off" => some false
  | _ => none

/-- The `key = value` of one recipe line, applied to `r`. The value is `none` when the line is not
understood. -/
def applyLine (r : ThemeRecipe) (k v : String) : Option ThemeRecipe :=
  match k.splitOn "." with
  | ["native"] => (ThemeMode.ofKey? v).map fun m => { r with native := m }
  | ["mode"] => (ThemeMode.ofKey? v).map fun m => { r with mode := m }
  | ["name", m] => (ThemeMode.ofKey? m).map fun m => r.setName m v
  | ["radius"] => v.toNat?.map fun n => { r with radiusPx := n }
  | ["seed", "background", m] => do r.setSeed .background (← ThemeMode.ofKey? m) (← rgb? v)
  | ["seed", s] => do
    let s ← Seed.ofKey? s
    if s == .background then none else r.setSeed s .dark (← rgb? v)
  | ["contrast"] => (Contrast.ofKey? v).map fun c => { r with contrast := c }
  | ["tint"] => v.toNat?.map fun n => { r with tint := n }
  | ["spread"] => v.toNat?.map fun n => { r with spread := n }
  | ["pair"] => (onOff? v).map fun b => { r with paired := b }
  | ["follow"] => (onOff? v).map fun b => { r with follow := b }
  | "override" :: m :: rest => do
    r.setOverride (← ThemeMode.ofKey? m) (← ThemeSlot.ofKey? (".".intercalate rest))
      (← ThemeSpec.parseStyle? v)
  | ["pin"] => (ThemeSlot.ofKey? v).map fun sl =>
    if r.isPinned sl then r else
    let i := (r.pins.findIdx? (·.index > sl.index)).getD r.pins.size
    { r with pins := r.pins.insertIdxIfInBounds i sl }
  | "link" :: rest => do r.link? (← ThemeSlot.ofKey? (".".intercalate rest)) (← ThemeSlot.ofKey? v)
  | _ => none

/-- The recipe of the lines of a theme file (only the `#@` lines are read), over `base`. Also the
(1-based) numbers of the `#@` lines that it did not understand. The value is `none` without the
header line. -/
def ofLines (ls : Array String) (base : ThemeRecipe := ideil) :
    Option ThemeRecipe × Array Nat :=
  let (r, seen, bad) := ls.zipIdx.foldl (init := (base, false, (#[] : Array Nat)))
    fun (r, seen, bad) (l, i) =>
      let l := l.trimAscii.toString
      if !l.startsWith "#@" then (r, seen, bad)
      else if l == header then (r, true, bad)
      else
        match Ideil.Core.KeyValue.splitKV? (String.ofList (l.toList.drop 2)) with
        | some (k, v) =>
          match applyLine r k v with
          | some r' => (r', seen, bad)
          | none => (r, seen, bad.push (i + 1))
        | none => (r, seen, bad.push (i + 1))
  (if seen then some r else none, bad)

/-! ### The recipe of a theme in the designer, and its edits as data -/

/-- The mode of a spec without a recipe: light when the editor background is an explicit light
color. -/
def modeOfSpec (sp : ThemeSpec) : ThemeMode :=
  match (sp.get .editor).bg with
  | .rgb r g b => if r.toNat + g.toNat + b.toNat > 384 then .light else .dark
  | _ => .dark

/-- An edit of the designer as data. Thus an edit made before the recipe of the designer arrives can
be kept, and applied in order when the recipe arrives. -/
inductive Edit where
  /-- Slot `sl` gets style `st` (an override). -/
  | override (sl : ThemeSlot) (st : Style)
  /-- Seed `sd` gets color `c` in the mode of the recipe. -/
  | seed (sd : Seed) (c : Rgb)
  /-- Slot `sl` goes back to its rule. -/
  | reset (sl : ThemeSlot)
  /-- Slot `sl` is pinned, or unpinned when it is pinned. -/
  | togglePin (sl : ThemeSlot)
  /-- Slot `sl` is unlinked when it is linked. Otherwise, it is linked to `to?` (the value that it
  followed when the key was pressed). Otherwise, it is linked to the first value that its rule
  reads. -/
  | toggleLink (sl : ThemeSlot) (to? : Option ThemeSlot)
  /-- Fixes measured pairs of the ink channel of slot `fg`, drawn as `ink`, on the surface colors
  with their targets. `inkBg` means its background, as a reversed cell draws it. One surface uses
  `fixOn`, and more than one together use `fixJointOn`. -/
  | fixOn (fg : ThemeSlot) (inkBg : Bool) (ink : Rgb) (surfaces : Array (Rgb × Float))
  /-- Show and edit mode `m` (the Mode switch), the other mode generated first when the recipe is
  not a pair yet (`pairUp`). -/
  | mode (m : ThemeMode)
  /-- Generate the other mode again from the shown one (`pairUp`). -/
  | generate
  /-- Follow the macOS appearance, or stop. -/
  | follow (on : Bool)
  /-- The contrast control (`ThemeRecipe.contrast`): the targets for which the rules solve, and
  against which the designer checks and fixes. -/
  | contrast (c : Contrast)
deriving Repr, BEq, Inhabited

/-- True if edit `b` replaces edit `a` when it comes immediately after it (a color dragged in the
picker). That is, both set the style of the same slot, or the color of the same seed. -/
def Edit.supersedes : Edit → Edit → Bool
  | .override a _, .override b _ => a == b
  | .seed a _, .seed b _ => a == b
  | .contrast _, .contrast _ => true
  | _, _ => false

end ThemeRecipe

/-! ### Features of the rule table that use a recipe -/

namespace ThemeRules

/-- The slots whose color carries seed `s` by the rule table. For a seed rule, this is its hue. For
the background, these are the neutrals and tints. These are the outlines of "what this seed feeds".
-/
def feeds (s : Seed) : Array ThemeSlot :=
  ThemeSlot.all.filter fun sl =>
    (carries fuelSlots sl .fg).contains s || (carries fuelSlots sl .bg).contains s

/-- The slots that seed `s` can change: `feeds s`, and the slots solved on surfaces that it feeds.
-/
def affects (s : Seed) : Array ThemeSlot :=
  ThemeSlot.all.filter fun sl =>
    (chanSeeds fuelSlots sl .fg).contains s || (chanSeeds fuelSlots sl .bg).contains s

end ThemeRules

namespace ThemeSpec

/-- IDEiL Dark: the own recipe of IDEiL in the dark mode. -/
def ideilDark : ThemeSpec := ThemeRecipe.ideil.derive .dark

/-- IDEiL Light: the same recipe in the light mode. -/
def ideilLight : ThemeSpec := ThemeRecipe.ideil.derive .light

/-- The built-in presets, Dark 2026 first: the exact presets of VS Code, then the own presets of
IDEiL. -/
def presets : Array ThemeSpec :=
  #[dark2026, darkModern, darkPlusGui, dark16, light, light2026, ideilDark, ideilLight]

/-- The recipe and mode of a preset that has a recipe (`none` for the others, which `fit` turns into
recipes). -/
def recipe? (sp : ThemeSpec) : Option (ThemeRecipe × ThemeMode) :=
  if sp == ideilDark then some (ThemeRecipe.ideil, .dark)
  else if sp == ideilLight then some ({ ThemeRecipe.ideil with mode := .light }, .light)
  else none

/-- The recipe that the theme designer edits for `sp`, named as `sp`. This is the own recipe of a
preset that has one (`recipe?`). Otherwise, it is `sp` fitted to seeds in its mode
(`ThemeRecipe.fit`, exact: the recipe derives `sp`). A `fit` costs about 150 ms, so the designer
runs this in a job. With `contrast?`, the recipe has that contrast control. It is fitted with that
control kept, unless the own recipe of the preset has it. -/
def designRecipe (sp : ThemeSpec) (contrast? : Option Contrast := none) : ThemeRecipe :=
  let fitted (c? : Option Contrast) : ThemeRecipe :=
    let m := ThemeRecipe.modeOfSpec sp
    let r := match c? with
      | some c =>
        ThemeRecipe.fit sp m { ThemeRecipe.ideil with contrast := c } (keepContrast := true)
      | none => ThemeRecipe.fit sp m
    { r.setName m sp.name with mode := m }
  match sp.recipe?, contrast? with
  | some (r, m), none => { r with mode := m }
  | some (r, m), some c => if r.contrast == c then { r with mode := m } else fitted (some c)
  | none, c? => fitted c?

end ThemeSpec

/-! ### The rule to follow the macOS appearance -/

/-- The theme for one appearance when the theme follows the macOS appearance. This is a theme as it
is, or a recipe shown in the mode of that appearance (a light and dark pair). -/
inductive ThemeChoice where
  /-- This theme. -/
  | spec (sp : ThemeSpec)
  /-- The recipe in the mode of the appearance. -/
  | recipe (r : ThemeRecipe)
deriving BEq, Inhabited

/-- The theme of a choice in mode `m`. -/
def ThemeChoice.specIn : ThemeChoice → ThemeMode → ThemeSpec
  | .spec sp, _ => sp
  | .recipe r, m => r.derive m

/-- The rule to follow the macOS appearance (the `window.autoDetectColorScheme` of VS Code). It
tells if the rule is on, and gives the theme for each appearance. These are
`workbench.preferredDarkColorTheme` and `workbench.preferredLightColorTheme`, Dark 2026 and Light
2026 until the user picks one. -/
structure ThemeFollow where
  /-- True if the theme follows the appearance of the system. -/
  on : Bool := false
  /-- The theme when the system is dark. -/
  dark : ThemeChoice := .spec .dark2026
  /-- The theme when the system is light. -/
  light : ThemeChoice := .spec .light2026
deriving BEq, Inhabited

namespace ThemeFollow

/-- The choice for mode `m`. -/
def get (f : ThemeFollow) : ThemeMode → ThemeChoice
  | .dark => f.dark
  | .light => f.light

/-- The follow with the choice of mode `m` set to `c`. -/
def set (f : ThemeFollow) (m : ThemeMode) (c : ThemeChoice) : ThemeFollow :=
  match m with
  | .dark => { f with dark := c }
  | .light => { f with light := c }

/-- The follow, on, with the two modes of recipe `r` for the two appearances. -/
def ofPair (r : ThemeRecipe) : ThemeFollow := { on := true, dark := .recipe r, light := .recipe r }

/-- The follow with each recipe choice replaced by recipe `r` (an edit of the pair). -/
def withRecipe (f : ThemeFollow) (r : ThemeRecipe) : ThemeFollow :=
  let up : ThemeChoice → ThemeChoice
    | .recipe _ => .recipe r
    | c => c
  { f with dark := up f.dark, light := up f.light }

/-- True if a choice of the follow is a recipe (the pair that the designer edits). -/
def ofRecipe (f : ThemeFollow) : Bool :=
  (f.dark matches .recipe _) || (f.light matches .recipe _)

/-- The themes by which a choice is remembered in the settings (`preferredDarkColorTheme`,
`preferredLightColorTheme`), by name. These are the presets of the Color Theme list as the GUI shows
them. -/
def named : Array ThemeSpec :=
  #[.dark2026, .darkModern, .darkPlusGui, .dark16, .light, .light2026, ThemeSpec.ideilDark,
    ThemeSpec.ideilLight]

/-- The name by which the theme of the theme file ("Custom (theme.conf)") is remembered. -/
def customName : String := "Custom (theme.conf)"

/-- The name by which choice `c` for mode `m` is remembered:

* the name of a preset (`named`, and the own pair of IDEiL by the theme of the mode);
* `customName` for the spec `custom?` of the theme file;
* `none` for any other theme (an edited theme, a pair of the designer that is not saved), which is
  then not remembered.

No recipe is derived. -/
def choiceName? (c : ThemeChoice) (m : ThemeMode) (custom? : Option ThemeSpec) : Option String :=
  match c with
  | .spec sp =>
    if let some p := named.find? (· == sp) then some p.name
    else if custom? == some sp then some customName else none
  | .recipe r =>
    if { r with mode := .dark } == ThemeRecipe.ideil then
      some (if m == .light then ThemeSpec.ideilLight.name else ThemeSpec.ideilDark.name)
    else none

/-- The choice for which a remembered name stands (`choiceName?`). The value is `none` for a name
that is not one, or for `customName` without a theme file. -/
def choiceOfName? (n : String) (custom? : Option ThemeSpec) : Option ThemeChoice :=
  if n == customName then custom?.map .spec else (named.find? (·.name == n)).map .spec

end ThemeFollow

/-! ### The heavier edits of the designer, done off the main thread -/

namespace ThemeRecipe

/-- What the work of the recipe job gives for one of the heavier edits of the designer (`work`). -/
structure Work where
  /-- The recipe after the work (made a pair, following or not), in the mode in which it was shown.
  -/
  recipe : ThemeRecipe
  /-- When the shown theme changes: the recipe from which the name of the edited theme is made, and
  the shown recipe. Also its spec and environment, derived whole. -/
  shown? : Option (ThemeRecipe × ThemeRecipe × ThemeSpec × Env) := none
deriving Repr, BEq, Inhabited

/-- True if edit `ed` of recipe `r` is one of the heavier edits that the recipe job does (`work`).
Each one derives the whole theme, or generates the other mode (more than one derive). These are the
heavier edits:

* a mode switch;
* the other mode generated;
* the rule to follow the macOS appearance (`light?`: the system is light), when that generates the
  other mode or switches it;
* a contrast level. -/
def heavy (r : ThemeRecipe) (light? : Option Bool) : Edit → Bool
  | .mode m => r.mode != m
  | .generate => true
  | .follow on =>
    on && (!r.paired || light?.any fun l => r.mode != (if l then .light else .dark))
  | .contrast c => r.contrast != c
  | _ => false

/-- The work of edit `ed` of recipe `r`, pure, as the recipe job does it. The other mode is
generated when the edit must have a pair (`pairUp`, with its name never one of `taken`). Then the
shown theme is derived whole (`deriveEnv`).

* A mode switch shows the other mode.
* The rule to follow the macOS appearance (`light?`: the system is light) shows the mode of the
  system.
* A contrast level derives the theme for its targets.
* Other edits give the recipe back. -/
def work (r : ThemeRecipe) (light? : Option Bool) (taken : Array String) : Edit → Work
  | .mode m =>
    if r.mode == m then { recipe := r } else
    let r1 := if r.paired then r else r.pairUp r.mode taken
    let r2 := { r1 with mode := m }
    let (sp, e) := r2.deriveEnv
    { recipe := r1, shown? := some (r1, r2, sp, e) }
  | .generate => { recipe := r.pairUp r.mode taken }
  | .follow on =>
    let r1 := { (if on && !r.paired then r.pairUp r.mode taken else r) with follow := on }
    match on, light? with
    | true, some l =>
      let m : ThemeMode := if l then .light else .dark
      if r1.mode == m then { recipe := r1 } else
      let r2 := { r1 with mode := m }
      let (sp, e) := r2.deriveEnv
      { recipe := r1, shown? := some (r1, r2, sp, e) }
    | _, _ => { recipe := r1 }
  | .contrast c =>
    if r.contrast == c then { recipe := r } else
    let r1 := { r with contrast := c }
    let (sp, e) := r1.deriveEnv
    { recipe := r, shown? := some (r, r1, sp, e) }
  | _ => { recipe := r }

end ThemeRecipe

end Ideil.UI
