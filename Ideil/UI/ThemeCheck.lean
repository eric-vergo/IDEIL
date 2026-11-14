/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemePreview.Cache
import Ideil.UI.Paint.Pairs
import Std.Data.HashSet

/-!
# The contrast check

What the theme designer's Check page lists, as pure data over the measured pairs
(`ThemePreview.Cache.pairs`, the foreground/background pairs the built-in scenes really draw):

- **Which pairs are judged** (`kindOf`). A measured pair is judged against its WCAG 2 target
  (`Paint.Role.target`: 4.5 for text, 3 for large text, icons, lines and a mark slot's ink in
  cells) unless the theme does not decide it: a side the terminal's program chose (its output's
  colours, the background swatches it writes: the program, not the theme, picks the pair), ink drawn
  in its own surface's colour (an outline in its fill's colour), a colour the drawing code computes
  (a blend, a tint, a translucent fill), a fixed colour that is not part of the theme, or the
  terminal's own colours, which IDEiL does not know unless the terminal reports them. Those are
  information, never counted and never fixed.
- **The list** (`failuresOf`): the judged pairs below their target, distinct, worst first; then the
  declared pairs (the slot table's `surfaces`) below their target of the slots no scene draws.
- **Fix** (`preview`): the one-click Fix of a failure, as `ThemeRecipe.fixOn` makes it: the ink's
  lightness only, on the channel actually drawn (a reversed cell's ink is its slot's background),
  starting from the colour measured; never a pin; a slot whose colour was the default becomes an
  override. The preview gives the ratio after, or why Fix leaves the pair alone.
- **Fix all** (`joint`): each failing ink once, against every judged pair it draws (failing or not)
  and the declared pairs of its slot, at one lightness (`ThemeRecipe.fixJointOn`).

## References

* `docs/decisions/WP7-TH7-check-page.md`: the Check page.
* `docs/decisions/WP7-TH14-provenance.md`: paint provenance.
-/

namespace Ideil.UI.ThemeCheck

open Ideil.Term (Color)
open Ideil.Core.Color (Rgb contrast)
open ThemePreview (paintSlot?)

/-- What a measured pair is for the Check page. -/
inductive Kind
  /-- Judged against its target; Fix acts on it. -/
  | judged
  /-- A side is the terminal's program's own colour (its output, a background swatch it writes). -/
  | program
  /-- The ink is drawn in its own surface's colour (an outline in its fill's colour). -/
  | ownColour
  /-- A side is a colour the drawing code computes (a blend, a tint, a translucent fill). -/
  | computed
  /-- A side is a fixed colour that is not part of the theme. -/
  | constant
  /-- A side is the terminal's own colour, unknown to IDEiL unless the terminal reports it. -/
  | terminal
deriving BEq, Repr, Inhabited

/-- Whether a paint is an ANSI palette colour (in the GUI the `terminal.ansi*` slot it is drawn
through; in the terminal the terminal's own entry). -/
def isAnsi (p : Paint.Paint) : Bool :=
  match p.drawn with
  | .ansi _ | .termAnsi _ => true
  | .slot k .fg => ThemePalette.ansiSlots.contains k
  | _ => false

/-- What a measured pair is (`r?`: its ratio under the edited theme). A surface in an ANSI colour
is a background the program wrote (the theme's ANSI colours as backgrounds appear nowhere else). -/
def kindOf (p : Paint.Pair) (r? : Option Float) : Kind :=
  let site (q : Paint.Paint) (s : Paint.KnownSite) : Bool := q.site? == some s
  if site p.fg .program || site p.bg .program || isAnsi p.bg then .program else
  let own := match p.fg.drawn with
    | .slot .. | .viaDefault .. => p.fg.drawn == p.bg.drawn
    | _ => false
  if own then .ownColour else
  let computed (q : Paint.Paint) : Bool := q.drawn matches .derived _
  if computed p.fg || computed p.bg then .computed else
  let constant (q : Paint.Paint) : Bool := q.drawn matches .fixed _
  if constant p.fg || constant p.bg then .constant else
  if r?.isNone then .terminal else .judged

/-- The slot and channel Fix moves for a measured pair's ink: its owner (the slot that takes the
element over when it is given a colour), else the slot whose value is drawn; with whether the ink
is that slot's background (a reversed cell). -/
def inkSlot? (p : Paint.Pair) : Option (ThemeSlot × Bool) :=
  (paintSlot? p.fg).map fun (k, ch) => (k, ch == .bg)

/-- The slot whose colour a surface is, for its name: its owner, else the slot drawn. -/
def surfaceSlot? (p : Paint.Pair) : Option ThemeSlot :=
  (paintSlot? p.bg).map (·.1) <|> match p.bg.drawn with
    | .viaDefault k _ => some k
    | _ => none

/-- A failing pair of the Check list. -/
structure Failure where
  /-- The measured pair; `none` for a declared one. -/
  pair? : Option Paint.Pair
  /-- The slot Fix moves and whether its background is the ink (a reversed cell); `none` when no
  slot holds the ink. -/
  ink? : Option (ThemeSlot × Bool)
  /-- The slot the surface's colour is, for its name. -/
  surface? : Option ThemeSlot
  /-- The ink's colour, as measured. -/
  inkRgb : Rgb
  /-- The surface's colour, as measured. -/
  surfRgb : Rgb
  /-- The ratio of the two. -/
  ratio : Float
  /-- The target. -/
  target : Float
  /-- At a reduced colour depth: the pair's colour comes from another source than at 24 bits
  (the 16-colour border swap). -/
  fallback : Bool := false
deriving Inhabited

/-- The page a failure is on: its ink slot's (where Fix acts). -/
def Failure.page? (f : Failure) : Option ThemeSlot.Tab := f.ink?.map (·.1.tab)

/-- Whether a failure is a declared pair (no scene draws its slot). -/
def Failure.declared (f : Failure) : Bool := f.pair?.isNone

/-- A pair's identity across scenes: its paints and role. -/
def pairId (p : Paint.Pair) : UInt64 := mixHash (mixHash p.fg.key p.bg.key) (hash p.role)

/-- The palette a front end resolves colours with: the GUI's palette of `sp`, none in the
terminal (which never resolves). -/
def palFor (fe : ThemeSlot.FrontEnd) (sp : ThemeSpec) : Array UInt32 :=
  if fe == .terminal then #[] else ThemePalette.ofTheme (Theme.ofSpec sp {})

/-- A measured pair's colours (ink, surface) under the styles `sts` (`Paint.stylesOf`) and the
palette `pal`, when both are known. -/
def coloursIn (p : Paint.Pair) (sts : Array Ideil.Term.Style) (pal : Array UInt32)
    (term? : Option (Array UInt32) := none) : Option (Rgb × Rgb) := do
  let f ← p.fg.drawn.rgb? sts pal term? .fg
  let b ← p.bg.drawn.rgb? sts pal term? .bg
  return (f, b)

/-- A measured pair's colours under `sp` (ink, surface), when both are known. -/
def colours? (p : Paint.Pair) (sp : ThemeSpec) (pal : Array UInt32)
    (term? : Option (Array UInt32) := none) : Option (Rgb × Rgb) := do
  let sts := Paint.stylesOf sp
  let f ← p.fg.drawn.rgb? sts pal term? .fg
  let b ← p.bg.drawn.rgb? sts pal term? .bg
  return (f, b)

/-- The judged measured pairs below their target, distinct, worst first (`scored`: the measured
pairs with their ratios under `sp`). -/
def measuredFailures (scored : Array (Paint.Pair × Option Float)) (sp : ThemeSpec)
    (pal : Array UInt32) (term? : Option (Array UInt32) := none) (high : Bool := false) :
    Array Failure := Id.run do
  let sts := Paint.stylesOf sp
  let mut seen : Std.HashSet UInt64 := {}
  let mut out : Array Failure := #[]
  for (p, r?) in scored do
    if p.role == .surface || kindOf p r? != .judged then continue
    let some r := r? | continue
    if r ≥ p.role.target high then continue
    let k := pairId p
    if seen.contains k then continue
    seen := seen.insert k
    let (f, b) := (coloursIn p sts pal term?).getD (⟨0, 0, 0⟩, ⟨0, 0, 0⟩)
    out := out.push { pair? := some p, ink? := inkSlot? p, surface? := surfaceSlot? p,
                      inkRgb := f, surfRgb := b, ratio := r, target := p.role.target high }
  return out.qsort fun a b => a.ratio < b.ratio

/-- The slots (by `ThemeSlot.index`) some measured pair draws or is owned by, on either side. -/
def drawnSlots (ps : Array Paint.Pair) : Array Bool := Id.run do
  let mut t := Array.replicate ThemeSlot.all.size false
  for p in ps do
    for q in #[p.fg, p.bg] do
      if let some (k, _) := q.owner? then t := t.setIfInBounds k.index true
      match q.drawn with
      | .slot k _ | .viaDefault k _ => t := t.setIfInBounds k.index true
      | _ => pure ()
  return t

/-- The shadows: a shadow lies on the dark side of what it is under, a cue of depth rather than a
mark to be read, so no contrast target applies to it. -/
def shadows : Array ThemeSlot := #[.scrollbarShadow, .widgetShadow]

/-- The declared pairs below their target (`ThemeRules.failures`) of the slots no front end draws
(`ThemeSlot.drawn`) and no measured pair shows (`drawn`: `drawnSlots`), shadows apart, worst
first. -/
def declaredFailures (sp : ThemeSpec) (drawn : Array Bool) (high : Bool := false) :
    Array Failure :=
  let fs := (ThemeRules.failures sp high).filter fun d =>
    !d.fg.drawn && !drawn.getD d.fg.index false && !shadows.contains d.fg
  (fs.filterMap fun d => do
    let f ← ThemeRules.drawnFg? sp d.fg
    let b ← ThemeRules.rgbOf? (sp.get d.surface).bg
    return { pair? := none, ink? := some (d.fg, false), surface? := some d.surface, inkRgb := f,
             surfRgb := b, ratio := d.ratio, target := d.target }).qsort
    fun a b => a.ratio < b.ratio

/-- The Check list: the judged measured pairs below their target, worst first, then the declared
ones of the slots no scene draws. -/
def failuresOf (ps : Array Paint.Pair) (scored : Array (Paint.Pair × Option Float))
    (sp : ThemeSpec) (pal : Array UInt32) (term? : Option (Array UInt32) := none)
    (high : Bool := false) : Array Failure :=
  measuredFailures scored sp pal term? high ++ declaredFailures sp (drawnSlots ps) high

/-- The failures on page `tb` (the Check page: all of them). -/
def failuresOn (fs : Array Failure) (tb : ThemeSlot.Tab) : Array Failure :=
  if tb == .check then fs else fs.filter (·.page? == some tb)

/-! ### What the list says besides the failures -/

/-- The measured pairs the Check page lists as information, by what they are: distinct pairs per
kind (`computed` pairs one by one, the others counted). -/
structure Notes where
  /-- The pairs with a computed side, distinct. -/
  computed : Array Paint.Pair := #[]
  /-- How many distinct pairs are the program's own colours. -/
  program : Nat := 0
  /-- How many distinct pairs draw ink in its surface's colour. -/
  ownColour : Nat := 0
  /-- How many distinct pairs have a fixed colour that is not part of the theme. -/
  constant : Nat := 0
  /-- How many distinct pairs use the terminal's own colours (measured when it reported them). -/
  terminal : Nat := 0
deriving Inhabited

/-- The information about the measured pairs that are not judged. -/
def notesOf (scored : Array (Paint.Pair × Option Float)) : Notes := Id.run do
  let mut seen : Std.HashSet UInt64 := {}
  let mut n : Notes := {}
  for (p, r?) in scored do
    if p.role == .surface then continue
    let k := pairId p
    if seen.contains k then continue
    seen := seen.insert k
    let term (q : Paint.Paint) : Bool := q.drawn matches .termDefault | .termAnsi _
    match kindOf p r? with
    | .judged => if term p.fg || term p.bg then n := { n with terminal := n.terminal + 1 }
    | .program => n := { n with program := n.program + 1 }
    | .ownColour => n := { n with ownColour := n.ownColour + 1 }
    | .computed => n := { n with computed := n.computed.push p }
    | .constant => n := { n with constant := n.constant + 1 }
    | .terminal => n := { n with terminal := n.terminal + 1 }
  return n

/-! ### Fix -/

/-- What Fix does to a failure, before it is applied. -/
structure Preview where
  /-- What `ThemeRecipe.fixOn` answers (the recipe inside is the one Fix would make). -/
  result : ThemeRecipe.FixResult
  /-- The ink's colour after Fix, when it moves it. -/
  after? : Option Rgb := none
  /-- Whether the ink's slot holds the default colour now, so that Fix gives it its own colour, an
  override. -/
  makesOverride : Bool := false
deriving Inhabited

/-- The ratio after Fix, when it moves the ink. -/
def Preview.ratio? (pv : Preview) (f : Failure) : Option Float :=
  pv.after?.map (contrast · f.surfRgb)

/-- Whether slot `sl`'s ink channel holds the default colour in `sp`. -/
def isDefault (sp : ThemeSpec) (sl : ThemeSlot) (inkBg : Bool) : Bool :=
  (if inkBg then (sp.get sl).bg else (sp.get sl).fg) == .default

/-- The ink colour recipe `r` gives slot `sl`'s channel (its override). -/
def inkOfRecipe? (r : ThemeRecipe) (sl : ThemeSlot) (inkBg : Bool) : Option Rgb :=
  (r.override? r.mode sl).bind fun st => ThemeRules.rgbOf? (if inkBg then st.bg else st.fg)

/-- The one-click Fix of failure `f` with recipe `r` on spec `sp`: `ThemeRecipe.fixOn` from the
measured colours; `notExplicit` when no slot holds the ink. -/
def preview (r : ThemeRecipe) (sp : ThemeSpec) (f : Failure) : Preview :=
  match f.ink? with
  | none => { result := .notExplicit }
  | some (k, inkBg) =>
    let res := r.fixOn sp k inkBg f.inkRgb f.surfRgb f.target
    let after? := match res with
      | .fixed r' _ _ => inkOfRecipe? r' k inkBg
      | _ => none
    { result := res, after?, makesOverride := isDefault sp k inkBg }

/-- The edit Fix makes for failure `f` (`none`: no slot holds the ink). -/
def edit? (f : Failure) : Option ThemeRecipe.Edit :=
  f.ink?.map fun (k, inkBg) => .fixOn k inkBg f.inkRgb #[(f.surfRgb, f.target)]

/-- Fix all, for the failures `fs` of a page: each failing ink once (slot and channel), with every
pair it draws to keep or reach: its judged measured pairs (failing or not, from `scored`) and its
failures. The ink's colour is the one measured on its worst failure. -/
def joint (fs : Array Failure) (scored : Array (Paint.Pair × Option Float)) (sp : ThemeSpec)
    (pal : Array UInt32) (term? : Option (Array UInt32) := none) (high : Bool := false) :
    Array (ThemeSlot × Bool × Rgb × Array (Rgb × Float)) := Id.run do
  let sts := Paint.stylesOf sp
  let inkKey (k : ThemeSlot) (inkBg : Bool) : Nat := 2 * k.index + (if inkBg then 1 else 0)
  -- the failing inks
  let mut want : Std.HashSet Nat := {}
  for f in fs do
    if let some (k, inkBg) := f.ink? then want := want.insert (inkKey k inkBg)
  -- the surfaces of each failing ink's judged pairs, in one pass
  let mut bySlot : Std.HashMap Nat (Array (Rgb × Float)) := {}
  for (p, r?) in scored do
    let some (k, inkBg) := inkSlot? p | continue
    if !want.contains (inkKey k inkBg) || p.role == .surface || kindOf p r? != .judged then
      continue
    if let some (_, b) := coloursIn p sts pal term? then
      let e := (b, p.role.target high)
      let cur := bySlot.getD (inkKey k inkBg) #[]
      unless cur.any (· == e) do bySlot := bySlot.insert (inkKey k inkBg) (cur.push e)
  let mut out : Array (ThemeSlot × Bool × Rgb × Array (Rgb × Float)) := #[]
  for f in fs do
    let some (k, inkBg) := f.ink? | continue
    if out.any fun (k', b', _) => k' == k && b' == inkBg then continue
    let mut surfaces : Array (Rgb × Float) := bySlot.getD (inkKey k inkBg) #[]
    for g in fs do
      if g.ink? == some (k, inkBg) then
        let e := (g.surfRgb, g.target)
        unless surfaces.any (· == e) do surfaces := surfaces.push e
    out := out.push (k, inkBg, f.inkRgb, surfaces)
  return out

/-- A ratio as the designer shows it: `4.52`. -/
def ratioStr (r : Float) : String :=
  let n := (r * 100 + 0.5).floor.toUInt64.toNat
  s!"{n / 100}.{if n % 100 < 10 then "0" else ""}{n % 100}"

/-- Why Fix leaves a failure alone, in words (`none`: it fixes it). -/
def reason? : ThemeRecipe.FixResult → Option String
  | .fixed .. => none
  | .meets => some "meets its target already"
  | .pinned => some "pinned: Fix never moves a pin (p unpins it)"
  | .notExplicit => some "no slot holds this colour, so there is nothing to move"
  | .unreachable w b =>
    some s!"no lightness of its hue reaches the target on this surface (white gives \
      {ratioStr w}, black {ratioStr b}): change the surface"

/-! ### Names -/

/-- A slot channel's name: the slot's key, with ` bg` for the background. -/
def chanName (k : ThemeSlot) (bg : Bool) : String := if bg then s!"{k.key} bg" else k.key

/-- A paint's short name: the slot that owns it, else the value drawn. -/
def paintName (p : Paint.Paint) : String :=
  match p.owner?, p.drawn with
  | some (k, ch), _ => chanName k (ch == .bg)
  | none, .slot k ch | none, .viaDefault k ch => chanName k (ch == .bg)
  | none, .ansi n => s!"ANSI colour {n}"
  | none, .termAnsi n => s!"terminal colour {n}"
  | none, .termDefault => "terminal default"
  | none, .derived s => s.label
  | none, .fixed _ => Paint.KnownSite.constant.label

/-- A failure's ink, in words. -/
def Failure.inkName (f : Failure) : String :=
  match f.pair?, f.ink? with
  | some p, _ => paintName p.fg
  | none, some (k, bg) => chanName k bg
  | none, none => "?"

/-- A failure's surface, in words. -/
def Failure.surfaceName (f : Failure) : String :=
  match f.pair?, f.surface? with
  | some p, _ => paintName p.bg
  | none, some k => k.key
  | none, none => "?"

/-- Where a failure is seen: its scene and region, or `declared` for a slot no scene draws. -/
def Failure.place (f : Failure) : String :=
  match f.pair? with
  | some p => if p.where_.isEmpty then p.scene.key else s!"{p.scene.key}: {p.where_}"
  | none => "declared, not drawn by any scene"

/-! ### Depth -/

/-- A pair as a terminal of reduced colour depth draws it: the pair's provenance (from the
truecolour terminal rendition, by position), its colours at that depth when both are known, and
whether a side's colour comes from another source than at 24 bits (the 16-colour border swap). -/
structure DepthPair where
  /-- The pair, attributed by position. -/
  pair : Paint.Pair
  /-- Its ink and surface colours at that depth (`none`: the terminal's own colours). -/
  colours? : Option (Rgb × Rgb)
  /-- A side's colour source changed at that depth (labelled "16-colour fallback"). -/
  fallback : Bool
deriving Inhabited, BEq, Repr

/-- The failures at a reduced depth: the judged pairs below their target, worst first. -/
def depthFailures (dps : Array DepthPair) (high : Bool := false) : Array Failure := Id.run do
  let mut out : Array Failure := #[]
  for d in dps do
    let p := d.pair
    let r? := d.colours?.map fun (f, b) => contrast f b
    if p.role == .surface || kindOf p r? != .judged then continue
    let some (f, b) := d.colours? | continue
    let r := contrast f b
    if r ≥ p.role.target high then continue
    out := out.push { pair? := some p, ink? := inkSlot? p, surface? := surfaceSlot? p,
                      inkRgb := f, surfRgb := b, ratio := r, target := p.role.target high,
                      fallback := d.fallback }
  return out.qsort fun a b => a.ratio < b.ratio

/-! ### The report the Check page shows -/

/-- What the Check page shows, built when it is shown and kept while its inputs are unchanged.
Each failure's Fix is worked out when its row comes into view (`fill`): a solve per failure costs
more than the rest of the report together. -/
structure Report where
  /-- What it was built from (`ThemePreview.specHash`, the probe keys, the recipe, the depth). -/
  key : UInt64
  /-- The Check list. -/
  failures : Array Failure
  /-- What Fix does to each failure, once its row has been in view (none at a reduced depth: Fix
  acts on the 24-bit colours; none while the recipe is prepared). -/
  previews : Array (Option Preview)
  /-- Per failure, once its row has been in view: Fix all cannot fix its ink together with the
  ink's other surfaces. -/
  apart : Array (Option Bool)
  /-- Fix all's work per failing ink (`joint`), for `apart`. -/
  jobs : Array (ThemeSlot × Bool × Rgb × Array (Rgb × Float)) := #[]
  /-- The measured pairs that are not judged. -/
  notes : Notes
  /-- The colour depth checked (`none`: 24 bits). -/
  depth? : Option Ideil.Term.Ansi.Caps := none
  /-- At a reduced depth: the pairs drawn with the 16-colour fallback, with their ratio there. -/
  fallbacks : Array (Paint.Pair × Option Float) := #[]
  /-- At a reduced depth: whether its pairs are still being measured. -/
  measuring : Bool := false
  /-- Whether the terminal's own colours were known (reported by the terminal). -/
  termKnown : Bool := false
  /-- The Fix previews and Fix all verdicts worked out so far, by what they depend on
  (`previewKey`, `jointKey`), carried into the next report so that an edit solves again only what
  it changed. -/
  memo : Std.HashMap UInt64 (Option Preview × Option Bool) := {}
deriving Inhabited

/-- An 8-bit colour's digest. -/
def rgbKey (c : Rgb) : UInt64 := hash (c.r.toNat * 65536 + c.g.toNat * 256 + c.b.toNat)

/-- What failure `f`'s Fix depends on: its ink's slot and channel, whether that slot is pinned and
holds the default colour, its colours and its target. -/
def previewKey (r : ThemeRecipe) (sp : ThemeSpec) (f : Failure) : UInt64 :=
  let ink := match f.ink? with
    | some (k, b) => mixHash (hash k.index) (mixHash (hash b)
        (mixHash (hash (r.isPinned k)) (hash (isDefault sp k b))))
    | none => 0
  mixHash 1 (mixHash ink (mixHash (rgbKey f.inkRgb)
    (mixHash (rgbKey f.surfRgb) (hash (f.target * 100).toUInt64))))

/-- What Fix all's verdict on failure `f`'s ink depends on: the ink, whether it is pinned, and its
job (its colour and every surface with its target). -/
def jointKey (r : ThemeRecipe) (jobs : Array (ThemeSlot × Bool × Rgb × Array (Rgb × Float)))
    (f : Failure) : UInt64 :=
  match f.ink? with
  | none => 2
  | some (k, b) =>
    let job := jobs.find? fun (k', b', _) => k' == k && b' == b
    let jh := match job with
      | some (_, _, ink, bs) => bs.foldl (init := rgbKey ink) fun h (c, t) =>
          mixHash h (mixHash (rgbKey c) (hash (t * 100).toUInt64))
      | none => 3
    mixHash 2 (mixHash (hash k.index) (mixHash (hash b) (mixHash (hash (r.isPinned k)) jh)))

/-- Failure `i`'s Fix, when it has been worked out. -/
def Report.preview? (rp : Report) (i : Nat) : Option Preview := rp.previews[i]?.join

/-- Whether Fix all leaves failure `i`, when it has been worked out. -/
def Report.apartAt (rp : Report) (i : Nat) : Bool := (rp.apart[i]?.join).getD false

/-- Whether Fix all leaves failure `f` (its ink, at one lightness, cannot meet all its surfaces
together, or it is pinned): `jobs` are `joint`'s. -/
def apartOf (r : ThemeRecipe) (sp : ThemeSpec)
    (jobs : Array (ThemeSlot × Bool × Rgb × Array (Rgb × Float))) (f : Failure) : Bool :=
  match f.ink? with
  | none => true
  | some (k, inkBg) =>
    match jobs.find? fun (k', b', _) => k' == k && b' == inkBg with
    | some (_, _, ink, bs) =>
      match r.fixJointOn sp k inkBg ink bs with
      | .fixed .. | .meets => false
      | _ => true
    | none => true

/-- The report at 24 bits: the Check list, Fix all's work and the notes; each failure's Fix is
`fill`ed in when its row comes into view. -/
def build (key : UInt64) (ps : Array Paint.Pair) (scored : Array (Paint.Pair × Option Float))
    (sp : ThemeSpec) (pal : Array UInt32) (term? : Option (Array UInt32) := none)
    (high : Bool := false) : Report :=
  let fs := failuresOf ps scored sp pal term? high
  { key, failures := fs, previews := fs.map fun _ => none, apart := fs.map fun _ => none,
    jobs := joint fs scored sp pal term? high, notes := notesOf scored, termKnown := term?.isSome }

/-- The report with the Fix of failures `ids` worked out (with recipe `r` on spec `sp`), and
whether Fix all leaves them (only where Fix alone fixes one: otherwise its row says why already;
each ink's joint solve shared by its failures). Nothing at a reduced depth. -/
def fill (rp : Report) (r : ThemeRecipe) (sp : ThemeSpec) (ids : Array Nat) : Report := Id.run do
  if rp.depth?.isSome then return rp
  let mut rp := rp
  for i in ids do
    let some f := rp.failures[i]? | continue
    if (rp.previews[i]?.join).isSome then continue
    let pk := previewKey r sp f
    let pv := match rp.memo[pk]? with
      | some (some pv, _) => pv
      | _ => preview r sp f
    rp := { rp with previews := rp.previews.setIfInBounds i (some pv),
                    memo := rp.memo.insert pk (some pv, none) }
    let mut apart := false
    if pv.result matches .fixed .. then
      let jk := jointKey r rp.jobs f
      match rp.memo[jk]? with
      | some (_, some v) => apart := v
      | _ =>
        apart := apartOf r sp rp.jobs f
        rp := { rp with memo := rp.memo.insert jk (none, some apart) }
    rp := { rp with apart := rp.apart.setIfInBounds i (some apart) }
  return rp

/-- The report at a reduced depth `caps` from the depth job's pairs (`none` while it runs). -/
def buildDepth (key : UInt64) (caps : Ideil.Term.Ansi.Caps) (dps? : Option (Array DepthPair))
    (term? : Option (Array UInt32) := none) (high : Bool := false) : Report :=
  match dps? with
  | none =>
    { key, failures := #[], previews := #[], apart := #[], notes := {}, depth? := some caps,
      measuring := true, termKnown := term?.isSome }
  | some dps =>
    let scored := dps.map fun d => (d.pair, d.colours?.map fun (f, b) => contrast f b)
    let fb := (dps.filter (·.fallback)).map fun d =>
      (d.pair, d.colours?.map fun (f, b) => contrast f b)
    { key, failures := depthFailures dps high, previews := #[], apart := #[],
      notes := notesOf scored,
      depth? := some caps, fallbacks := fb, termKnown := term?.isSome }

/-- The visible scene of the depth view, built once per scene and size, reached through a closure
over the built state (so that this type names no `State`): its terminal rendition drawn with a spec
at a colour depth. -/
structure DepthPort where
  /-- The scene. -/
  scene : Scene.Id
  /-- Its size. -/
  size : Scene.Size
  /-- The rendition drawn with a spec at a depth, every colour as that depth shows it. -/
  frame : ThemeSpec → Ideil.Term.Ansi.Caps → Ideil.Term.Screen

instance : Inhabited DepthPort :=
  ⟨{ scene := .workbench, size := .cells 0 0, frame := fun _ _ => Ideil.Term.Screen.blank 0 0 }⟩

end Ideil.UI.ThemeCheck
