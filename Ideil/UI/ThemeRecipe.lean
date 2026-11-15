/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeRules
import Std.Data.HashMap
import Std.Data.HashSet

/-!
# Theme recipes

A `ThemeRecipe` is a theme as a design: the seed colours, three controls (contrast, tint, spread),
per-mode overrides, pinned slots and links between slots. `derive` evaluates the rule table
(`Ideil/UI/ThemeRules.lean`) into a full `ThemeSpec`, in the dark or the light mode, so one recipe
gives both. `fit` goes the other way: any spec (a VS Code preset, a user's theme file) becomes seeds
plus the fewest overrides that make `derive` reproduce it exactly.

* **Seeds** (`Seeds`): the background per mode, and eleven hues picked in the recipe's `native`
  mode.
  In that mode a seed is used exactly as picked wherever it meets its target; in the other mode its
  hue and chroma are kept and its lightness is solved so that it keeps its own contrast.
* **Controls**: `contrast` (normal or high targets), `tint` (per cent of the background's chroma the
  neutrals carry), `spread` (per cent of the ladder's distances from the background).
* **Overrides** (one list per mode): a slot's whole style, which wins over its rule. **Pins**: slots
  whose value is frozen (they always have an override in both modes; Fix never moves them, and the
  pair re-solve copies them). **Links**: a slot whose colours follow another slot's.

## Main definitions

* `Seeds`, `ThemeRecipe`, `ThemeRecipe.ideil` (the default recipe).
* `ThemeRecipe.derive`: the spec of a recipe in a mode.
* `ThemeRecipe.fit`: a spec to a recipe; `derive (fit sp m) m == sp.complete` for every spec.
* `ThemeRecipe.setOverride`, `reset`, `pin`, `unpin`, `link?`, `unlink`, `setSeed`: edits.
* `ThemeRecipe.fixOn`: the designer's Fix of one measured pair, lightness only, on either side of
  the surface, on the channel that draws the ink; `ThemeRecipe.fixJointOn`: every measured pair of
  one ink fixed together (Fix all); `ThemeRecipe.fixJointIn`: every declared pair of one foreground
  fixed together (generating the other mode).
* `ThemeRecipe.pair`: the other mode's overrides re-solved from this mode's;
  `ThemeRecipe.pairUp`: the other mode generated (re-solved, then every contrast target this mode
  meets met there too), making the recipe a pair.
* `ThemeRecipe.toLines`, `ThemeRecipe.ofLines`: the `#@` lines of `theme.conf`.
* `ThemeRules.feeds`, `ThemeRules.affects`: the slots a seed colours, and those it can change.
* `ThemeSpec.ideilDark`, `ThemeSpec.ideilLight`, `ThemeSpec.presets`.
* `ThemeFollow`, `ThemeChoice`: following the macOS appearance, and the theme for each.

## Implementation notes

`derive` evaluates every background first (no background rule reads a foreground), then every
foreground; links are followed with fuel. Lists in a recipe are kept sorted by slot (`index`) and
free of duplicates by the edit functions, so two recipes that mean the same are equal (`==`).

`fit` takes the seeds from their anchor slots (`Seed.anchor`), chooses the controls by a coordinate
search over a grid (fewest slots that differ; ties keep the base recipe's value), then adds
overrides: first for every slot whose background differs, then, along the links, for every slot
whose foreground or flags differ, unless a link to an equal slot reproduces it.

For a recipe `r` in normal form (its seeds meet their targets on their anchors in `r.native`, no
override on an anchor, no override that a rule or a link already gives),
`fit (derive r r.native) r.native r == r`.
-/

namespace Ideil.UI

open Ideil.Term (Color Style)
open Ideil.Core.Color (Rgb Dir solveL Solved relLum)
open ThemeRules

/-- The seed colours of a recipe. -/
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

/-- `#RRGGBB` as a colour (only for the literal table below). -/
private def h (v : Nat) : Rgb :=
  ⟨(v / 65536 % 256).toUInt8, (v / 256 % 256).toUInt8, (v % 256).toUInt8⟩

/-- IDEiL's seeds: the hues of VS Code's Dark 2026, picked for the dark mode (the error and the
attribute a little lighter, so that they keep 4.5 on the selection). -/
def ideil : Seeds :=
  { bgDark := h 0x14161A, bgLight := h 0xFCFCFD, accent := h 0x3994BC, error := h 0xFF6E69,
    warning := h 0xCCA700, info := h 0x59A4F9, success := h 0x73C991, keyword := h 0xFF7B72,
    string := h 0xA5D6FF, number := h 0xB5CEA8, function := h 0xD2A8FF, attr := h 0x70B7F2,
    var := h 0xC9D1D9 }

/-- The seed's colour; the background's in mode `m`. -/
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

/-- A theme as a design: seeds, controls, overrides per mode, pins and links (module doc). -/
structure ThemeRecipe where
  /-- The theme's name in the dark mode. -/
  nameDark : String := "IDEiL Dark"
  /-- The theme's name in the light mode. -/
  nameLight : String := "IDEiL Light"
  /-- The GUI corner radius in points. -/
  radiusPx : Nat := 6
  /-- The mode the seeds were picked in. -/
  native : ThemeMode := .dark
  /-- The mode shown and edited. -/
  mode : ThemeMode := .dark
  /-- The seed colours. -/
  seeds : Seeds := Seeds.ideil
  /-- The contrast control. -/
  contrast : Contrast := .normal
  /-- Per cent of the background's chroma the neutrals carry. -/
  tint : Nat := 100
  /-- Per cent of the ladder's contrast distances from the background. -/
  spread : Nat := 100
  /-- The dark mode's overrides, sorted by slot. -/
  overDark : Array (ThemeSlot × Style) := #[]
  /-- The light mode's overrides, sorted by slot. -/
  overLight : Array (ThemeSlot × Style) := #[]
  /-- The pinned slots, sorted. -/
  pins : Array ThemeSlot := #[]
  /-- The links: a slot and the slot whose colours it follows, sorted by the first. -/
  links : Array (ThemeSlot × ThemeSlot) := #[]
  /-- Whether the recipe is a light and dark pair: its other mode was generated from the shown one
  (`pairUp`) or edited, so switching the mode never generates it again. -/
  paired : Bool := false
  /-- Whether the theme follows the macOS appearance: the dark mode while the system is dark, the
  light mode while it is light. -/
  follow : Bool := false
deriving Repr, BEq, Inhabited

namespace ThemeRecipe

/-- IDEiL's own recipe: the default seeds and controls, nothing overridden. -/
def ideil : ThemeRecipe := {}

/-- The theme's name in mode `m`. -/
def name (r : ThemeRecipe) (m : ThemeMode) : String :=
  if m == .dark then r.nameDark else r.nameLight

/-- The recipe with mode `m`'s name set. -/
def setName (r : ThemeRecipe) (m : ThemeMode) (n : String) : ThemeRecipe :=
  if m == .dark then { r with nameDark := n } else { r with nameLight := n }

/-- ThemeMode `m`'s overrides. -/
def overrides (r : ThemeRecipe) (m : ThemeMode) : Array (ThemeSlot × Style) :=
  if m == .dark then r.overDark else r.overLight

/-- The recipe with mode `m`'s overrides replaced. -/
def withOverrides (r : ThemeRecipe) (m : ThemeMode) (xs : Array (ThemeSlot × Style)) :
    ThemeRecipe :=
  if m == .dark then { r with overDark := xs } else { r with overLight := xs }

/-- The slot's override in mode `m`. -/
def override? (r : ThemeRecipe) (m : ThemeMode) (sl : ThemeSlot) : Option Style :=
  ((r.overrides m).find? (·.1 == sl)).map (·.2)

/-- The slot a slot follows, if linked. -/
def linkOf? (r : ThemeRecipe) (sl : ThemeSlot) : Option ThemeSlot :=
  (r.links.find? (·.1 == sl)).map (·.2)

/-- Whether the slot is pinned. -/
def isPinned (r : ThemeRecipe) (sl : ThemeSlot) : Bool := r.pins.contains sl

/-- The number of overrides in mode `m`. -/
def overrideCount (r : ThemeRecipe) (m : ThemeMode) : Nat := (r.overrides m).size

/-- `xs` with `sl`'s entry replaced by `v` (or added), sorted by slot. -/
def putSorted {α : Type} (xs : Array (ThemeSlot × α)) (sl : ThemeSlot) (v : α) :
    Array (ThemeSlot × α) :=
  let rest := xs.filter (·.1 != sl)
  let i := (rest.findIdx? (·.1.index > sl.index)).getD rest.size
  rest.insertIdxIfInBounds i (sl, v)

/-! ### Evaluation -/

/-- What `derive` evaluates in: the recipe, the mode, the ladder's colours and the tinted surfaces.
-/
structure Env where
  /-- The recipe. -/
  r : ThemeRecipe
  /-- The mode. -/
  m : ThemeMode
  /-- The ladder's colours, by `Step.all`'s order. -/
  steps : Array Rgb
  /-- For each slot whose background rule is a tint (by `index`): that tint, and the neutral text
  is solved against while the slot shows it (`solveSurface`). -/
  tints : Array (Option (Rgb × Rgb))
deriving Repr, BEq, Inhabited

/-- The background of the mode (`S0`). -/
def Env.s0 (e : Env) : Rgb := e.r.seeds.get .background e.m

/-- The neutrals' hue and chroma: the background's hue, `tint` per cent of its chroma. -/
def neutral (r : ThemeRecipe) (m : ThemeMode) : Float × Float :=
  let c := (r.seeds.get .background m).toOkLch
  (c.h, c.c * r.tint.toFloat / 100)

/-- A step's ratio from `S0` under the spread control. -/
def ladderRatio (r : ThemeRecipe) (st : Step) : Float :=
  1 + (st.ratio - 1) * r.spread.toFloat / 100

/-- The other side. -/
def flip : Dir → Dir
  | .lighter => .darker
  | .darker => .lighter

/-- `solveL`'s colour, or the extreme on that side when the target is out of reach. -/
def solveOrExtreme (h c : Float) (bg : Rgb) (target : Float) (dir : Dir) : Rgb :=
  match solveL h c bg target dir with
  | .ok _ x => x
  | .unreachable best _ => best

/-- A colour of hue `h` and chroma `c` at ratio `ratio` from `s0`, away from it (`below`: on its own
side). -/
def atRatio (s0 : Rgb) (h c ratio : Float) (below : Bool) : Rgb :=
  if ratio ≤ 1 then s0 else
  let dir := if below then flip (Dir.toward s0) else Dir.toward s0
  solveOrExtreme h c s0 ratio dir

/-- A ladder step's colour. -/
def stepRgb (r : ThemeRecipe) (m : ThemeMode) (st : Step) : Rgb :=
  let s0 := r.seeds.get .background m
  if st == .s0 then s0 else
  let (h, c) := neutral r m
  atRatio s0 h c (ladderRatio r st) st.below

/-- A seed's tint at a ladder step (`Rule.tint`). -/
def tintRgb (r : ThemeRecipe) (m : ThemeMode) (s : Seed) (pct : Nat) (st : Step) : Rgb :=
  let lch := (r.seeds.get s m).toOkLch
  atRatio (r.seeds.get .background m) lch.h (lch.c * pct.toFloat / 100) (ladderRatio r st) st.below

/-- How much harder than its ladder step a tinted surface is taken to be: a tint is solved to the
step's ratio from `S0` and lands within an 8-bit step above it, well inside this margin. -/
def tintMargin : Float := 1.05

/-- A slot's tint and its stand-in for solving text, when its background rule is a tint. -/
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

/-- A step's colour from the environment. -/
def Env.step (e : Env) (st : Step) : Rgb := e.steps.getD st.ctorIdx e.s0

/-- The share of the extreme's ratio a colour solved short of white or black aims at. -/
def nearExtreme : Float := 0.97

/-- The colour of hue `h` and chroma `c` that meets `design` on every surface, on the side of the
first surface with more room; where `design` is out of reach but white (or black) meets `minimum`,
the colour just short of it (`nearExtreme`, never below `minimum`); else the same on the other side;
else the roomier side's extreme. -/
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

/-- A background rule's colour; `rec` reads another slot's background; `tint?` is the slot's tint
when the environment holds it (`Env.tints`, the same colour as `tintRgb`). Foreground-only rules
give the default colour (the table has none as a background). -/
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

/-- A slot's background in the environment (override, link, rule), with fuel for links; a tint
rule reads the slot's tint from the environment (`Env.tints`). -/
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

/-- Every slot's background, by `index`. -/
def bgTable (e : Env) : Array Color := ThemeSlot.all.map (bgCh e fuelSlots)

/-- The colour text is solved against for surface `su`: its background, except that while it
shows its rule's tint it is replaced by the neutral at the tint's step ratio times `tintMargin` (at
least as hard as any tint of that step), so that text does not move when only the tint's hue does;
a default background counts as `S0`. -/
def solveSurface (e : Env) (bgs : Array Color) (su : ThemeSlot) : Rgb :=
  let actual := (rgbOf? (bgs.getD su.index .default)).getD e.s0
  match e.tints.getD su.index none with
  | some (t, stand) => if actual == t then stand else actual
  | none => actual

/-- The colours text is solved against for slot `sl`: those of the surfaces it is drawn on
(`ThemeRules.drawnOn`, `solveSurface`). -/
def surfacesOf (e : Env) (bgs : Array Color) (sl : ThemeSlot) : List Rgb :=
  match drawnOn (fun su => bgs.getD su.index .default) sl with
  | [] => [e.s0]
  | xs => xs.map (solveSurface e bgs)

/-- The colour a `.text t` foreground rule solves for on `surfaces`. -/
def textRgb (e : Env) (t : Tier) (surfaces : List Rgb) : Rgb :=
  let (h, c) := neutral e.r e.m
  solveOn h c surfaces (t.design e.r.contrast) (t.minimum e.r.contrast)

/-- The solved foreground colours of one derive (`memoOf`): what a `.text` or `.seed` rule gives
on a list of surfaces, keyed by the rule's code (`solveCode?`) and the surfaces. Many slots solve
the same rule on the same surfaces; the memo solves each once. -/
abbrev Memo := Std.HashMap (Nat × List Rgb) Rgb

/-- The number of tasks `memoOf` shares the solves of a derive out over. -/
def memoTasks : Nat := 4

/-- The memo key's code of a foreground rule that solves (`.text`, `.seed`). -/
def solveCode? : Rule → Option Nat
  | .text t => some t.ctorIdx
  | .seed s t => some (64 + s.ctorIdx * 8 + t.ctorIdx)
  | _ => none

/-- A foreground rule's colour for slot `sl`; `rec` reads another slot's foreground; a solved
colour is read from `memo` when it holds it (the same colour, computed once). -/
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

/-- The memo of the solved foregrounds of the slots `want` holds (every slot by default) that
follow their own rule (no override; no link that carries the foreground). The distinct solves are
independent pure computations; from `memoTasks` of them on they are shared out over that many
tasks, which run on the runtime's thread pool (the result is the same). -/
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

/-- A slot's foreground in the environment (override, link, rule), with fuel for links; solved
colours from `memo` where it holds them. -/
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

/-- A slot's style in the environment; solved colours from `memo` where it holds them. -/
def styleIn (e : Env) (bgs : Array Color) (sl : ThemeSlot) (memo : Memo := {}) : Style :=
  match e.r.override? e.m sl with
  | some st => st
  | none =>
    (rule sl).style (fgCh e bgs memo fuelSlots sl) (bgs.getD sl.index .default)

/-- The spec of the recipe in mode `m` (the recipe's own mode by default): every slot's style by
its override, its link or its rule. -/
def derive (r : ThemeRecipe) (m : ThemeMode := r.mode) : ThemeSpec :=
  let e := env r m
  let bgs := bgTable e
  let memo := memoOf e bgs
  { name := r.name m, radiusPx := r.radiusPx,
    styles := ThemeSlot.all.map fun sl => (sl, styleIn e bgs sl memo) }

/-- The spec of the recipe in its mode (`derive`) with the environment it was evaluated in. -/
def deriveEnv (r : ThemeRecipe) : ThemeSpec × Env :=
  let e := env r r.mode
  let bgs := bgTable e
  let memo := memoOf e bgs
  ({ name := r.name r.mode, radiusPx := r.radiusPx,
     styles := ThemeSlot.all.map fun sl => (sl, styleIn e bgs sl memo) }, e)

/-- The rule's style of a slot in mode `m`, ignoring its own override and link (what reset gives,
with the other slots as they are). -/
def ruleStyle (r : ThemeRecipe) (m : ThemeMode) (sl : ThemeSlot) : Style :=
  let r' := { r with links := r.links.filter (·.1 != sl) }
  let r' := r'.withOverrides m ((r'.overrides m).filter (·.1 != sl))
  (r'.derive m).get sl

/-! ### Edits -/

/-- Set slot `sl`'s style in mode `m` (an override). -/
def setOverride (r : ThemeRecipe) (m : ThemeMode) (sl : ThemeSlot) (st : Style) : ThemeRecipe :=
  r.withOverrides m (putSorted (r.overrides m) sl st)

/-- Reset slot `sl` to its rule in mode `m`: its override goes, and so does its pin. The rule may
give the default colour. -/
def reset (r : ThemeRecipe) (m : ThemeMode) (sl : ThemeSlot) : ThemeRecipe :=
  let r := r.withOverrides m ((r.overrides m).filter (·.1 != sl))
  { r with pins := r.pins.filter (· != sl) }

/-- Pin slot `sl`: its present value in each mode becomes an override, and it stays there. -/
def pin (r : ThemeRecipe) (sl : ThemeSlot) : ThemeRecipe :=
  if r.isPinned sl then r else
  let keep (r : ThemeRecipe) (m : ThemeMode) : ThemeRecipe :=
    if (r.override? m sl).isSome then r else r.setOverride m sl ((r.derive m).get sl)
  let r := keep (keep r .dark) .light
  let i := (r.pins.findIdx? (·.index > sl.index)).getD r.pins.size
  { r with pins := r.pins.insertIdxIfInBounds i sl }

/-- The slots a slot's value is read from: its link, its rules' links and the surfaces its text is
solved on. -/
def readsOf (r : ThemeRecipe) (sl : ThemeSlot) : List ThemeSlot :=
  (r.linkOf? sl).toList ++ ((rule sl).fg.links ++ (rule sl).bg.links).map (·.1) ++ sl.surfaces

/-- The slots slot `sl`'s value can depend on (`readsOf`, followed), by `index`, `sl` included. -/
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

/-- Slot `sl`'s style in mode `m`, as `derive` gives it, without deriving the rest: the
environment's tints and the backgrounds only of the slots it depends on (`dependsOn`), and its own
style. -/
def styleAt (r : ThemeRecipe) (m : ThemeMode) (sl : ThemeSlot) : Style :=
  let need := r.dependsOn sl
  let e : Env :=
    ⟨r, m, Step.all.map (stepRgb r m),
      ThemeSlot.all.map fun s => if need.getD s.index false then tintOf? r m s else none⟩
  let bgs := ThemeSlot.all.map fun s =>
    if need.getD s.index false then bgCh e fuelSlots s else .default
  styleIn e bgs sl

/-- `pin r sl`, for a recipe whose shown mode derives `sp`: the shown mode's value is read from
`sp` instead of a whole `derive`, the other mode's from `styleAt`. -/
def pinWith (r : ThemeRecipe) (sp : ThemeSpec) (sl : ThemeSlot) : ThemeRecipe :=
  if r.isPinned sl then r else
  let keep (r : ThemeRecipe) (m : ThemeMode) : ThemeRecipe :=
    if (r.override? m sl).isSome then r
    else r.setOverride m sl (if m == r.mode then sp.get sl else r.styleAt m sl)
  let r := keep (keep r .dark) .light
  let i := (r.pins.findIdx? (·.index > sl.index)).getD r.pins.size
  { r with pins := r.pins.insertIdxIfInBounds i sl }

/-- Unpin slot `sl` (its overrides stay). -/
def unpin (r : ThemeRecipe) (sl : ThemeSlot) : ThemeRecipe :=
  { r with pins := r.pins.filter (· != sl) }

/-- The slots slot `sl`'s colours are read from: its link, or the links of its rules. -/
def follows (r : ThemeRecipe) (sl : ThemeSlot) : List ThemeSlot :=
  (r.linkOf? sl).toList ++ ((rule sl).fg.links ++ (rule sl).bg.links).map (·.1)

/-- The slot channel that channel `c` of slot `t` takes its value from in mode `m`, as `derive`
follows it: the slot it is linked to (on the same channel, when `t` draws that channel), else the
channel its rule links to; `none` when `t` has an override in `m` or its rule reads no other
channel. -/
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

/-- The slot channels whose value in mode `m` follows one of `start`'s, through recipe links and
the rules' links (`readsCh`), transitively, `start` included; in slot order, the foreground before
the background. An edit of a channel in `start` changes these with it. -/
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

/-- Whether following links (the recipe's and the rules') from `x` reaches `target`. -/
def reaches (r : ThemeRecipe) (target : ThemeSlot) : Nat → ThemeSlot → Bool
  | 0, _ => true  -- out of fuel: treat as a cycle
  | n + 1, x => x == target || (r.follows x).any (reaches r target n)

/-- Link slot `s` to slot `t` (its colours follow `t`'s); `none` when that would make a cycle. -/
def link? (r : ThemeRecipe) (s t : ThemeSlot) : Option ThemeRecipe :=
  if s == t || reaches r s fuelSlots t then none
  else some { r with links := putSorted r.links s t }

/-- Remove slot `s`'s link. -/
def unlink (r : ThemeRecipe) (s : ThemeSlot) : ThemeRecipe :=
  { r with links := r.links.filter (·.1 != s) }

/-- Set a seed (the background of mode `m`). -/
def setSeed (r : ThemeRecipe) (s : Seed) (m : ThemeMode) (c : Rgb) : ThemeRecipe :=
  { r with seeds := r.seeds.set s m c }

/-- Where slot `sl`'s value comes from in mode `m`, for the designer's source column. -/
def source (r : ThemeRecipe) (m : ThemeMode) (sl : ThemeSlot) : String :=
  if r.isPinned sl then "pinned" else
  if (r.override? m sl).isSome then "override" else
  match r.linkOf? sl with
  | some t => s!"linked to {t.key}"
  | none =>
    let sr := rule sl
    if sl.paints.usesFg then ((sr.fg.inMode m).describe) else (sr.bg.inMode m).describe

/-! ### Fix -/

/-- What Fix did to a pair, or why it left it alone (`fixOn`, `fixJointOn`, `fixJointIn`). -/
inductive FixResult where
  /-- The foreground was moved to lightness `l` (hue and chroma kept: the colour is the 8-bit,
  gamut-mapped colour of the old hue and chroma at `l`); `flipped`: to the other side of the
  surface, because its own side could not reach the target. -/
  | fixed (r : ThemeRecipe) (l : Float) (flipped : Bool)
  /-- The pair already meets its target. -/
  | meets
  /-- The foreground's slot is pinned: Fix never moves a pin. -/
  | pinned
  /-- The foreground or the surface has no explicit colour to measure. -/
  | notExplicit
  /-- No lightness of the foreground's hue reaches the target on that surface: white reaches
  `white`, black reaches `black`, both below it. -/
  | unreachable (white black : Float)
deriving Repr, BEq, Inhabited

/-- The surface a pair is drawn on, in `sp`: slot `bg`'s background (the editor's when that is not
an explicit colour), or, with `onFg`, slot `bg`'s drawn foreground (a cell whose surface is a
slot's foreground colour, as a colour swatch is drawn). -/
def surfaceIn (sp : ThemeSpec) (bg : ThemeSlot) (onFg : Bool := false) : Option Rgb :=
  if onFg then drawnFg? sp bg
  else (rgbOf? (sp.get bg).bg).orElse fun _ => rgbOf? (sp.get .editor).bg

/-- Fix every pair of slot `fg`'s foreground at once (`surfaces`: each pair's surface slot,
whether the surface is that slot's foreground, and its target), in lightness only: the lightness
nearest the foreground's own that meets every target together, on whichever side of each surface.
The candidates are the lightnesses `solveL` finds for each surface on each side (the edges of the
lightnesses that meet it), so the nearest common one is among them. `flipped` when the new colour
is on the other side of the worst surface. A pinned slot, pairs that all meet their targets already
and pairs no one lightness can fix together are left alone; for those, `unreachable` gives what
white and black reach on the worst surface. -/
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

/-- The colour slot `sl` draws as ink in `sp`: its foreground (`drawnFg?`), or with `inkBg` its
background (a reversed cell draws the background as the ink; the editor's background when it is
the default colour); `none` when that is not an explicit colour. -/
def inkIn (sp : ThemeSpec) (sl : ThemeSlot) (inkBg : Bool := false) : Option Rgb :=
  if !inkBg then drawnFg? sp sl else
  match rgbOf? (sp.get sl).bg with
  | some c => some c
  | none => if (sp.get sl).bg == .default then rgbOf? (sp.get .editor).bg else none

/-- The recipe with slot `sl`'s ink channel (its foreground, or with `inkBg` its background) set
to `x` as an override; the rest of its style as in `sp`. -/
def setInk (r : ThemeRecipe) (sp : ThemeSpec) (sl : ThemeSlot) (inkBg : Bool) (x : Rgb) :
    ThemeRecipe :=
  let st := sp.get sl
  r.setOverride r.mode sl (if inkBg then { st with bg := ofRgb x } else { st with fg := ofRgb x })

/-- Fix one measured pair: slot `fg`'s ink channel, drawn as `f` on the surface colour `b`, moved
in lightness only (hue and chroma of `f`) to the lightness nearest the surface that meets
`target`, on the side of the surface it is on, else on the other side; the new value becomes an
override of that channel (also when the slot's own value was the default colour and `f` is the
colour it fell back to). A pinned slot, a pair that already meets the target and one no lightness
can fix are left alone, and the answer says which. -/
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

/-- Fix every measured pair of one ink at once: slot `fg`'s ink channel (`inkBg`: its
background), drawn as `f`, against each surface colour with its target (`surfaces`), in lightness
only: the lightness nearest `f`'s own that meets every target together, on whichever side of each
surface (the candidates are the edges `solveL` finds per surface and side). `flipped` when the new
colour is on the other side of the worst surface. A pinned slot, surfaces that all meet their
targets already and surfaces no one lightness meets together are left alone; for those,
`unreachable` gives what white and black reach on the worst surface. `fixJointIn` is this on the
slots' own colours, for declared pairs. -/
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

/-- The grid `fit` searches for the tint control. -/
def tintGrid : List Nat := [0, 50, 100, 150, 200]

/-- The grid `fit` searches for the spread control. -/
def spreadGrid : List Nat := [50, 75, 100, 125, 150, 175, 200]

/-- The number of slots whose style in `derive r m` differs from `sp`'s. -/
def mismatches (r : ThemeRecipe) (sp : ThemeSpec) (m : ThemeMode) : Nat :=
  let d := r.derive m
  (ThemeSlot.all.filter fun sl => d.get sl != sp.get sl).size

/-- The value of `vals` whose candidate has the fewest mismatches; among equals `prefer` if it is
one of them, else the first. -/
def best {α : Type} [BEq α] (sp : ThemeSpec) (m : ThemeMode) (prefer : α) (vals : List α)
    (cand : α → ThemeRecipe) : α :=
  let scored := vals.map fun v => (v, mismatches (cand v) sp m)
  let low := scored.foldl (fun a (_, k) => min a k) (scored.headD (prefer, 0)).2
  let ties := (scored.filter (·.2 == low)).map (·.1)
  if ties.contains prefer then prefer else ties.headD prefer

/-- The controls `fit` settles on, by a coordinate search from the defaults (spread, then tint,
then contrast), each the grid value with the fewest mismatches, `base`'s value among equals. The
search reads no link, so it depends only on the seeds, the pins and `sp`. -/
def fitControls (r : ThemeRecipe) (base : ThemeRecipe) (sp : ThemeSpec) (m : ThemeMode)
    (keepContrast : Bool := false) : ThemeRecipe :=
  let r := { r with links := #[], spread := 100, tint := 100, contrast := .normal }
  let r := { r with spread := best sp m base.spread spreadGrid fun v => { r with spread := v } }
  let r := { r with tint := best sp m base.tint tintGrid fun v => { r with tint := v } }
  let c := best sp m base.contrast (if keepContrast then [base.contrast] else
    [Contrast.normal, .high]) fun v => { r with contrast := v }
  { r with contrast := c, links := base.links }

/-- A link that reproduces slot `sl` of `sp` in mode `m`: an earlier slot with the same colours on
the channels `sl` uses, when `sl`'s flags are its rule's and the link makes no cycle. -/
def linkFor? (r : ThemeRecipe) (sp : ThemeSpec) (sl : ThemeSlot) : Option ThemeRecipe :=
  let st := sp.get sl
  let p := sl.paints
  if !p.usesFg || !(rule sl).flagsOf st then none else
  let same (t : ThemeSlot) : Bool :=
    t != sl && t.paints.usesFg && (sp.get t).fg == st.fg &&
      (!p.usesBg || (t.paints.usesBg && (sp.get t).bg == st.bg))
  (ThemeSlot.all.find? same).bind fun t => r.link? sl t

/-- The fuel-bounded depth of a slot along the links of channel `ch` (the recipe's and the rules').
-/
def depth (r : ThemeRecipe) (ch : Ch) : Nat → ThemeSlot → Nat
  | 0, _ => 0
  | n + 1, sl =>
    let ruleLinks : List (ThemeSlot × Ch) := Rule.links ((ThemeRules.rule sl).get ch)
    let uses := if ch == .fg then sl.paints.usesFg else sl.paints.usesBg
    let next : List ThemeSlot := match r.linkOf? sl with
      | some t => if uses then [t] else []
      | none => (ruleLinks.filter fun p => p.2 == ch).map (·.1)
    next.foldl (fun a t => max a (depth r ch n t + 1)) 0

/-- The slots in the order of their depth along channel `ch`'s links, then by `index`. -/
def linkOrder (r : ThemeRecipe) (ch : Ch) : Array ThemeSlot :=
  ThemeSlot.all.qsort fun a b =>
    let (da, db) := (depth r ch fuelSlots a, depth r ch fuelSlots b)
    da < db || (da == db && a.index < b.index)

/-- Overrides (and, with `inferLinks`, links) that make mode `m` reproduce `sp`: backgrounds first,
then foregrounds along the links, then any slot still different (none, unless a surface moved). -/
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

/-- **Fit to theme**: a recipe whose mode `m` reproduces `sp` exactly. The seeds come from their
anchor slots where those are explicit colours (else `base`'s), picked in mode `m`; the controls
from a grid search; then the fewest overrides, with links where an equal slot reproduces a slot
(`inferLinks`). The other mode's background and overrides, the names of the other mode, the pins and
the links come from `base`; a pinned slot keeps an override. -/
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

/-- Links that would reproduce slots of `sp` to within `tol` in ΔE OK: each slot (that draws a
foreground) with the first earlier slot whose explicit colours on the channels it uses are all that
close. For an imported theme, where near-equal colours mean the same role. -/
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

/-- The other mode's overrides re-solved from mode `src`'s: a pinned slot is copied as it is; an
explicit background keeps its hue and chroma at the ratio it had from `src`'s background, now from
the other background; an explicit foreground keeps its hue and chroma at the ratio it had on its
surface, now on that surface in the other mode. -/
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

/-- The name the other mode of a theme named `n` in mode `src` gets when it is generated: `Dark`
and `Light` swapped in the name, unless that gives a name in `taken` (a built-in theme's) or the
name has neither word; then the other mode's word in parentheses after it. -/
def otherName (n : String) (src : ThemeMode) (taken : Array String := #[]) : String :=
  let (a, b) := if src == .dark then ("Dark", "Light") else ("Light", "Dark")
  let swapped := b.intercalate (n.splitOn a)
  if (n.splitOn a).length > 1 && !taken.contains swapped then swapped
  else s!"{n} ({b.toLower})"

/-- **Generate the other mode** from mode `src`: its overrides re-solved (`pair`; pinned slots
copied as they are), then, in lightness only, every unpinned foreground of a declared pair that
meets its target in `src` but not in the other mode moved until all its such pairs meet theirs
together (`fixJointIn`, a few passes, since a moved foreground can carry slots linked to it). The
recipe becomes a pair (`paired`); the other mode's name is made from `src`'s (`otherName`) while it
is still the default one, never to a name in `taken`. -/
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

/-- The first recipe line; a file without it has no recipe. -/
def header : String := "#@ recipe 1"

/-- The recipe as `#@` lines (after the slot lines of `theme.conf`; older builds skip them as
comments). -/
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

/-- An explicit `#RRGGBB` colour. -/
def rgb? (v : String) : Option Rgb :=
  match ThemeSpec.parseColor? v with
  | some (.rgb a b c) => some ⟨a, b, c⟩
  | _ => none

/-- `on` or `off` as a flag. -/
def onOff? : String → Option Bool
  | "on" => some true
  | "off" => some false
  | _ => none

/-- One recipe line's `key = value` applied to `r`; `none` when the line is not understood. -/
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

/-- The recipe of a theme file's lines (only the `#@` lines are read), over `base`, with the
(1-based) numbers of the `#@` lines it did not understand; `none` without the header line. -/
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

/-! ### The designer's recipe of a theme, and its edits as data -/

/-- The mode of a spec without a recipe: light when the editor background is an explicit light
colour. -/
def modeOfSpec (sp : ThemeSpec) : ThemeMode :=
  match (sp.get .editor).bg with
  | .rgb r g b => if r.toNat + g.toNat + b.toNat > 384 then .light else .dark
  | _ => .dark

/-- An edit of the designer as data, so that one made before the designer's recipe arrives can be
kept and applied, in order, when it does. -/
inductive Edit where
  /-- Slot `sl` gets style `st` (an override). -/
  | override (sl : ThemeSlot) (st : Style)
  /-- Seed `sd` gets colour `c` in the recipe's mode. -/
  | seed (sd : Seed) (c : Rgb)
  /-- Slot `sl` goes back to its rule. -/
  | reset (sl : ThemeSlot)
  /-- Slot `sl` is pinned, or unpinned when it is. -/
  | togglePin (sl : ThemeSlot)
  /-- Slot `sl` is unlinked when it is linked, else linked to `to?` (the value it was seen to
  follow when the key was pressed), else to the first value its rule reads. -/
  | toggleLink (sl : ThemeSlot) (to? : Option ThemeSlot)
  /-- Fix measured pairs of slot `fg`'s ink channel (`inkBg`: its background, as a reversed cell
  draws it), drawn as `ink`, on the surface colours with their targets: one surface with `fixOn`,
  several together with `fixJointOn`. -/
  | fixOn (fg : ThemeSlot) (inkBg : Bool) (ink : Rgb) (surfaces : Array (Rgb × Float))
  /-- Show and edit mode `m` (the Mode switch), the other mode generated first when the recipe is
  not a pair yet (`pairUp`). -/
  | mode (m : ThemeMode)
  /-- Generate the other mode again from the shown one (`pairUp`). -/
  | generate
  /-- Follow the macOS appearance, or stop. -/
  | follow (on : Bool)
  /-- The contrast control (`ThemeRecipe.contrast`): the targets the rules solve for and the
  designer checks and fixes against. -/
  | contrast (c : Contrast)
deriving Repr, BEq, Inhabited

/-- Whether edit `b` replaces edit `a` when it comes straight after it (a colour dragged in the
picker): the same slot's style, or the same seed's colour. -/
def Edit.supersedes : Edit → Edit → Bool
  | .override a _, .override b _ => a == b
  | .seed a _, .seed b _ => a == b
  | .contrast _, .contrast _ => true
  | _, _ => false

end ThemeRecipe

/-! ### Features of the rule table that need a recipe -/

namespace ThemeRules

/-- The slots whose colour carries seed `s` by the rule table (its hue for a seed rule; the
neutrals and tints for the background): the outlines of "what this seed feeds". -/
def feeds (s : Seed) : Array ThemeSlot :=
  ThemeSlot.all.filter fun sl =>
    (carries fuelSlots sl .fg).contains s || (carries fuelSlots sl .bg).contains s

/-- The slots seed `s` can change: `feeds s` and the slots solved on surfaces it feeds. -/
def affects (s : Seed) : Array ThemeSlot :=
  ThemeSlot.all.filter fun sl =>
    (chanSeeds fuelSlots sl .fg).contains s || (chanSeeds fuelSlots sl .bg).contains s

end ThemeRules

namespace ThemeSpec

/-- IDEiL Dark: IDEiL's own recipe in the dark mode. -/
def ideilDark : ThemeSpec := ThemeRecipe.ideil.derive .dark

/-- IDEiL Light: the same recipe in the light mode. -/
def ideilLight : ThemeSpec := ThemeRecipe.ideil.derive .light

/-- The built-in presets, Dark 2026 first: VS Code's, exact, then IDEiL's own. -/
def presets : Array ThemeSpec :=
  #[dark2026, darkModern, darkPlusGui, dark16, light, light2026, ideilDark, ideilLight]

/-- The recipe and mode of a recipe-native preset (`none` for the others, which `fit` turns into
recipes). -/
def recipe? (sp : ThemeSpec) : Option (ThemeRecipe × ThemeMode) :=
  if sp == ideilDark then some (ThemeRecipe.ideil, .dark)
  else if sp == ideilLight then some ({ ThemeRecipe.ideil with mode := .light }, .light)
  else none

/-- The recipe the theme designer edits for `sp`: a recipe-native preset's own (`recipe?`), else
`sp` fitted to seeds in its mode (`ThemeRecipe.fit`, exact: the recipe derives `sp`), named as `sp`.
A `fit` costs about 150 ms, so the designer runs this in a job. With `contrast?` the recipe has
that contrast control (fitted with it kept, unless the preset's own has it). -/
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

/-! ### Following the macOS appearance -/

/-- The theme for one appearance while following the macOS appearance: a theme as it is, or a
recipe shown in that appearance's mode (a light and dark pair). -/
inductive ThemeChoice where
  /-- This theme. -/
  | spec (sp : ThemeSpec)
  /-- The recipe in the appearance's mode. -/
  | recipe (r : ThemeRecipe)
deriving BEq, Inhabited

/-- The theme of a choice in mode `m`. -/
def ThemeChoice.specIn : ThemeChoice → ThemeMode → ThemeSpec
  | .spec sp, _ => sp
  | .recipe r, m => r.derive m

/-- Following the macOS appearance (VS Code's `window.autoDetectColorScheme`): whether it is on,
and the theme for each appearance (`workbench.preferredDarkColorTheme` and
`workbench.preferredLightColorTheme`, Dark 2026 and Light 2026 until one is picked). -/
structure ThemeFollow where
  /-- Whether the theme follows the system's appearance. -/
  on : Bool := false
  /-- The theme while the system is dark. -/
  dark : ThemeChoice := .spec .dark2026
  /-- The theme while the system is light. -/
  light : ThemeChoice := .spec .light2026
deriving BEq, Inhabited

namespace ThemeFollow

/-- The choice for mode `m`. -/
def get (f : ThemeFollow) : ThemeMode → ThemeChoice
  | .dark => f.dark
  | .light => f.light

/-- The follow with mode `m`'s choice set to `c`. -/
def set (f : ThemeFollow) (m : ThemeMode) (c : ThemeChoice) : ThemeFollow :=
  match m with
  | .dark => { f with dark := c }
  | .light => { f with light := c }

/-- Following on with recipe `r`'s two modes for the two appearances. -/
def ofPair (r : ThemeRecipe) : ThemeFollow := { on := true, dark := .recipe r, light := .recipe r }

/-- The follow with every recipe choice replaced by recipe `r` (an edit of the pair). -/
def withRecipe (f : ThemeFollow) (r : ThemeRecipe) : ThemeFollow :=
  let up : ThemeChoice → ThemeChoice
    | .recipe _ => .recipe r
    | c => c
  { f with dark := up f.dark, light := up f.light }

/-- Whether a choice of the follow is a recipe (the pair the designer edits). -/
def ofRecipe (f : ThemeFollow) : Bool :=
  (f.dark matches .recipe _) || (f.light matches .recipe _)

/-- The themes a choice is remembered by in the settings (`preferredDarkColorTheme`,
`preferredLightColorTheme`), by name: the Color Theme list's presets as the GUI shows them. -/
def named : Array ThemeSpec :=
  #[.dark2026, .darkModern, .darkPlusGui, .dark16, .light, .light2026, ThemeSpec.ideilDark,
    ThemeSpec.ideilLight]

/-- The name the theme file's theme ("Custom (theme.conf)") is remembered by. -/
def customName : String := "Custom (theme.conf)"

/-- The name choice `c` for mode `m` is remembered by: a preset's name (`named`; IDEiL's own pair
by the mode's theme), `customName` for the theme file's spec `custom?`; `none` for any other theme
(an edited one, a designer's pair not saved), which is then not remembered. No recipe is derived. -/
def choiceName? (c : ThemeChoice) (m : ThemeMode) (custom? : Option ThemeSpec) : Option String :=
  match c with
  | .spec sp =>
    if let some p := named.find? (· == sp) then some p.name
    else if custom? == some sp then some customName else none
  | .recipe r =>
    if { r with mode := .dark } == ThemeRecipe.ideil then
      some (if m == .light then ThemeSpec.ideilLight.name else ThemeSpec.ideilDark.name)
    else none

/-- The choice a remembered name stands for (`choiceName?`); `none` for a name that is not one,
or `customName` without a theme file. -/
def choiceOfName? (n : String) (custom? : Option ThemeSpec) : Option ThemeChoice :=
  if n == customName then custom?.map .spec else (named.find? (·.name == n)).map .spec

end ThemeFollow

/-! ### The designer's heavier edits, worked off the main thread -/

namespace ThemeRecipe

/-- What the recipe job's work gives for one of the designer's heavier edits (`work`). -/
structure Work where
  /-- The recipe after the work (made a pair, following or not), in the mode it was shown in. -/
  recipe : ThemeRecipe
  /-- When the theme shown changes: the recipe the edited theme's name is made from, the recipe
  shown, and its spec and environment, derived whole. -/
  shown? : Option (ThemeRecipe × ThemeRecipe × ThemeSpec × Env) := none
deriving Repr, BEq, Inhabited

/-- Whether edit `ed` of recipe `r` is one of the heavier edits the recipe job works (`work`): a
mode switch, the other mode generated, following the macOS appearance (`light?`: the system is
light) when that generates the other mode or switches it, and a contrast level; each derives the
whole theme or generates the other mode (several derives). -/
def heavy (r : ThemeRecipe) (light? : Option Bool) : Edit → Bool
  | .mode m => r.mode != m
  | .generate => true
  | .follow on =>
    on && (!r.paired || light?.any fun l => r.mode != (if l then .light else .dark))
  | .contrast c => r.contrast != c
  | _ => false

/-- The work of edit `ed` of recipe `r`, pure, as the recipe job does it: the other mode generated
when the edit needs a pair (`pairUp`, its name never one of `taken`), and the theme then shown
derived whole (`deriveEnv`). A mode switch shows the other mode; following the macOS appearance
(`light?`: the system is light) shows the system's mode; a contrast level derives the theme for
its targets. Other edits give the recipe back. -/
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
